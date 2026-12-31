import 'dart:async';
import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_auth.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_models.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class _CacheEntry {
  final dynamic data;
  final DateTime expiresAt;
  const _CacheEntry(this.data, this.expiresAt);
}

class MangaBakaApi {
  static const String baseUrl = 'https://api.mangabaka.org';
  static const Duration _publicCacheTtl = Duration(minutes: 10);

  final MangaBakaAuth auth;
  final Map<String, _CacheEntry> _cache = {};

  MangaBakaApi(this.auth);

  http.Client get _client => NetworkManager.instance.compatibleClient;

  Map<String, String> _headers({bool includeAuth = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'AnymeX/1.0',
    };
    if (includeAuth) {
      final token = auth.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<Map<String, dynamic>?> _request(
    String method,
    String pathOrUrl, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? body,
    bool requiresAuth = false,
    bool useCache = false,
    bool isRetry = false,
  }) async {
    if (requiresAuth && auth.isTokenExpiringSoon) {
      await auth.refreshSession();
    }

    Uri uri = pathOrUrl.startsWith('http')
        ? Uri.parse(pathOrUrl)
        : Uri.parse('$baseUrl$pathOrUrl');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final qp = <String, dynamic>{};
      queryParameters.forEach((key, value) {
        if (value == null) return;
        if (value is String && value.isEmpty) return;
        if (value is List && value.isEmpty) return;
        qp[key] = value is List
            ? value.map((e) => e.toString()).toList()
            : value.toString();
      });
      uri = uri.replace(queryParameters: qp);
    }

    final cacheKey = uri.toString();
    if (useCache && method == 'GET' && !requiresAuth) {
      final cached = _cache[cacheKey];
      if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
        return cached.data as Map<String, dynamic>;
      }
    }

    try {
      final headers = _headers(includeAuth: requiresAuth);
      http.Response response;
      switch (method) {
        case 'POST':
          headers['Content-Type'] = 'application/json';
          response = await _client.post(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          );
          break;
        case 'PATCH':
          headers['Content-Type'] = 'application/json';
          response = await _client.patch(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          );
          break;
        case 'PUT':
          headers['Content-Type'] = 'application/json';
          response = await _client.put(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          );
          break;
        case 'DELETE':
          response = await _client.delete(uri, headers: headers);
          break;
        case 'GET':
        default:
          response = await _client.get(uri, headers: headers);
          break;
      }

      if (response.statusCode == 401 && requiresAuth && !isRetry) {
        final refreshed = await auth.refreshSession();
        if (refreshed) {
          return _request(
            method,
            pathOrUrl,
            queryParameters: queryParameters,
            body: body,
            requiresAuth: requiresAuth,
            useCache: useCache,
            isRetry: true,
          );
        }
        return null;
      }

      if (response.statusCode == 429 && !isRetry) {
        final retryAfterSec =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 10;
        await Future.delayed(Duration(seconds: retryAfterSec.clamp(1, 15)));
        return _request(
          method,
          pathOrUrl,
          queryParameters: queryParameters,
          body: body,
          requiresAuth: requiresAuth,
          useCache: useCache,
          isRetry: true,
        );
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return {'status': response.statusCode};
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (useCache && method == 'GET' && !requiresAuth) {
          _cache[cacheKey] =
              _CacheEntry(decoded, DateTime.now().add(_publicCacheTtl));
        }
        return decoded;
      }

      Logger.e(
        'MangaBaka API $method $uri failed (${response.statusCode}): ${response.body}',
      );
      return null;
    } catch (e) {
      Logger.e('MangaBaka API $method $uri error: $e');
      return null;
    }
  }

  List<String> _resolveContentRatings(List<String>? override) {
    if (override != null && override.isNotEmpty) return override;
    final setting = auth.contentRatingFilter;
    switch (setting) {
      case 'all':
        return const ['safe', 'suggestive', 'erotica', 'pornographic'];
      case 'erotica':
        return const ['safe', 'suggestive', 'erotica'];
      case 'suggestive':
        return const ['safe', 'suggestive'];
      case 'safe':
      default:
        return const ['safe'];
    }
  }

  Future<List<Media>> searchSeries({
    String? query,
    List<String>? types,
    List<String>? statuses,
    List<String>? genres,
    List<String>? contentRatings,
    String sortBy = 'relevance_desc',
    int page = 1,
    int limit = 20,
    bool useCache = true,
  }) async {
    final json = await _request(
      'GET',
      '/v1/series/search',
      queryParameters: {
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        if (types != null && types.isNotEmpty) 'type': types,
        if (statuses != null && statuses.isNotEmpty) 'status': statuses,
        if (genres != null && genres.isNotEmpty) 'genre': genres,
        'content_rating': _resolveContentRatings(contentRatings),
        'sort_by': sortBy,
        'page': page,
        'limit': limit,
      },
      useCache: useCache,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(MangaBakaModels.seriesToMedia)
        .toList();
  }

  Future<Media?> fetchSeriesDetails(String id) async {
    final results = await Future.wait([
      _request('GET', '/v1/series/$id', useCache: true),
      fetchSimilarSeries(id, limit: 12),
    ]);
    final detailJson = results[0] as Map<String, dynamic>?;
    final similar = results[1] as List<Media>;
    final data = detailJson?['data'] as Map<String, dynamic>?;
    if (data == null) return null;
    return MangaBakaModels.seriesToMedia(data, recommendations: similar);
  }

  Future<List<Media>> fetchSimilarSeries(String id, {int limit = 12}) async {
    final json = await _request(
      'GET',
      '/v1/series/$id/similar',
      queryParameters: {
        'limit': limit,
        'content_rating': _resolveContentRatings(null),
      },
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((item) => item['series'])
        .whereType<Map<String, dynamic>>()
        .map(MangaBakaModels.seriesToMedia)
        .toList();
  }

  Future<List<Media>> fetchReadersAlsoLike(String id, {int limit = 12}) async {
    final json = await _request(
      'GET',
      '/v1/series/$id/readers-also-like',
      queryParameters: {
        'limit': limit,
        'content_rating': _resolveContentRatings(null),
      },
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((item) => item['series'])
        .whereType<Map<String, dynamic>>()
        .map(MangaBakaModels.seriesToMedia)
        .toList();
  }

  Future<List<Map<String, String>>> fetchGenres() async {
    final json = await _request('GET', '/v1/genres', useCache: true);
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((e) => {
              'label': e['label']?.toString() ?? '',
              'value': e['value']?.toString() ?? '',
            })
        .where((e) => e['value']!.isNotEmpty)
        .toList();
  }

  Future<Profile?> fetchMyProfile() async {
    final json = await _request('GET', '/v1/my/profile', requiresAuth: true);
    final data = json?['data'] as Map<String, dynamic>?;
    if (data == null) return null;
    final profile = MangaBakaModels.profileFromJson(data);
    if (profile.id != null && profile.id!.isNotEmpty) {
      auth.saveUserId(profile.id!);
    }
    return profile;
  }

  Future<List<TrackedMedia>> fetchMyLibrary({
    String? userName,
    String? userAvatar,
    int limit = 50,
    int maxPages = 10,
  }) async {
    final all = <TrackedMedia>[];
    String? nextUrl;
    int pageCount = 0;

    do {
      final json = await _request(
        'GET',
        nextUrl ?? '/v2/my/library',
        queryParameters: nextUrl == null
            ? {
                'limit': limit,
                'page': 1,
                'sort_by': 'updated_at_desc',
              }
            : null,
        requiresAuth: true,
      );
      final data = json?['data'] as List<dynamic>?;
      if (data == null || data.isEmpty) break;
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          all.add(MangaBakaModels.libraryEntryToTrackedMedia(
            item,
            userName: userName,
            userAvatar: userAvatar,
          ));
        }
      }
      final pagination = json?['pagination'] as Map<String, dynamic>?;
      nextUrl = pagination?['next']?.toString();
      pageCount++;
    } while (nextUrl != null && nextUrl.isNotEmpty && pageCount < maxPages);

    return all;
  }

  Future<bool> upsertLibraryEntry({
    required String seriesId,
    required String status,
    int? progress,
    double? score,
    bool? isPrivate,
    bool isExisting = false,
  }) async {
    final body = <String, dynamic>{
      'state': MangaBakaModels.mapStatusToLibraryState(status),
      if (progress != null) 'progress_chapter': progress,
      if (score != null) 'rating': score <= 0 ? null : score.round(),
      if (isPrivate != null) 'is_private': isPrivate,
    };

    if (isExisting) {
      final res = await _request(
        'PATCH',
        '/v1/my/library/$seriesId',
        body: body,
        requiresAuth: true,
      );
      return res != null;
    }

    final created = await _request(
      'POST',
      '/v1/my/library/$seriesId',
      body: body,
      requiresAuth: true,
    );
    if (created != null) return true;

    final patched = await _request(
      'PATCH',
      '/v1/my/library/$seriesId',
      body: body,
      requiresAuth: true,
    );
    return patched != null;
  }

  Future<bool> deleteLibraryEntry(String seriesId) async {
    final res = await _request(
      'DELETE',
      '/v1/my/library/$seriesId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Map<String, dynamic>?> fetchMyProfileV2() async {
    final json = await _request('GET', '/v2/my/profile', requiresAuth: true);
    return json?['data'] as Map<String, dynamic>?;
  }

  Future<Map<String, dynamic>?> updateMyProfileV2(
    Map<String, dynamic> body,
  ) async {
    final json = await _request(
      'PATCH',
      '/v2/my/profile',
      body: body,
      requiresAuth: true,
    );
    return json?['data'] as Map<String, dynamic>?;
  }

  Future<bool> deleteMyBannerV2() async {
    final res = await _request(
      'DELETE',
      '/v2/my/profile/banner',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Map<String, dynamic>?> fetchPublicProfileV2(String username) async {
    final json = await _request(
      'GET',
      '/v2/users/$username/profile',
      useCache: true,
    );
    return json?['data'] as Map<String, dynamic>?;
  }

  Future<List<Map<String, dynamic>>> fetchMyActivityV2() async {
    final json = await _request('GET', '/v2/my/activity', requiresAuth: true);
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchUserActivityV2(
    String username,
  ) async {
    final json = await _request(
      'GET',
      '/v2/users/$username/activity',
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchMyTopGenres() async {
    final json = await _request(
      'GET',
      '/v1/my/series/discover/top-genres',
      requiresAuth: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchBadgesV2() async {
    final json = await _request('GET', '/v2/badges', useCache: true);
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchMyStacksV2() async {
    final json = await _request('GET', '/v2/my/stacks', requiresAuth: true);
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchUserStacksV2(String username) async {
    final json = await _request(
      'GET',
      '/v2/users/$username/stacks',
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<bool> setStackFollowedV2(String stackId, {required bool follow}) async {
    final res = await _request(
      follow ? 'PUT' : 'DELETE',
      '/v2/my/stacks/followed/$stackId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> setStackSavedV2(String stackId, {required bool save}) async {
    final res = await _request(
      save ? 'PUT' : 'DELETE',
      '/v2/my/stacks/saved/$stackId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> setStackVoteV2(String stackId, {required bool vote}) async {
    final res = await _request(
      vote ? 'PUT' : 'DELETE',
      '/v2/my/stacks/votes/$stackId',
      requiresAuth: true,
    );
    return res != null;
  }

  void clearCache() {
    _cache.clear();
  }
}
