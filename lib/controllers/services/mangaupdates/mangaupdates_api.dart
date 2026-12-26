import 'dart:async';
import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_auth.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_models.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class _MuCacheEntry {
  final Map<String, dynamic> data;
  final DateTime expiresAt;
  const _MuCacheEntry(this.data, this.expiresAt);
}

class MangaUpdatesApi {
  static const String baseUrl = 'https://api.mangaupdates.com/v1';
  static const Duration _publicCacheTtl = Duration(minutes: 10);

  final MangaUpdatesAuth auth;
  final Map<String, _MuCacheEntry> _cache = {};

  MangaUpdatesApi(this.auth);

  http.Client get _client => NetworkManager.instance.compatibleClient;

  Map<String, String> _headers({bool includeAuth = false, bool hasBody = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': MangaUpdatesAuth.userAgent,
      if (hasBody) 'Content-Type': 'application/json',
    };
    if (includeAuth) {
      final token = auth.sessionToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<Map<String, dynamic>?> _request(
    String method,
    String path, {
    dynamic body,
    bool requiresAuth = false,
    bool useCache = false,
    bool isRetry = false,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final bodyJson = body != null ? jsonEncode(body) : null;
    final cacheKey = '$method|$uri|${bodyJson ?? ''}';

    if (useCache && !requiresAuth) {
      final cached = _cache[cacheKey];
      if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
        return cached.data;
      }
    }

    try {
      final headers = _headers(
        includeAuth: requiresAuth,
        hasBody: bodyJson != null,
      );
      http.Response response;
      switch (method) {
        case 'POST':
          response = await _client.post(uri, headers: headers, body: bodyJson);
          break;
        case 'GET':
        default:
          response = await _client.get(uri, headers: headers);
          break;
      }

      if (response.statusCode == 429 && !isRetry) {
        final retryAfterSec =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 3;
        await Future.delayed(Duration(seconds: retryAfterSec.clamp(1, 15)));
        return _request(
          method,
          path,
          body: body,
          requiresAuth: requiresAuth,
          useCache: useCache,
          isRetry: true,
        );
      }

      if (response.statusCode == 401 && requiresAuth) {
        auth.clearTokens();
        return null;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return {'status': 'success'};
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (useCache && !requiresAuth) {
          _cache[cacheKey] =
              _MuCacheEntry(decoded, DateTime.now().add(_publicCacheTtl));
        }
        return decoded;
      }

      Logger.e(
        'MangaUpdates API $method $uri failed (${response.statusCode}): ${response.body}',
      );
      return null;
    } catch (e) {
      Logger.e('MangaUpdates API $method $uri error: $e');
      return null;
    }
  }

  Future<List<Media>> searchSeries({
    String? query,
    List<String>? types,
    String? orderby,
    int page = 1,
    int perpage = 20,
    bool useCache = true,
  }) async {
    final body = <String, dynamic>{
      if (query != null && query.trim().isNotEmpty) 'search': query.trim(),
      if (types != null && types.isNotEmpty) 'type': types,
      if (orderby != null && orderby.isNotEmpty) 'orderby': orderby,
      'page': page,
      'perpage': perpage,
    };

    final json = await _request(
      'POST',
      '/series/search',
      body: body,
      useCache: useCache,
    );
    final results = json?['results'] as List<dynamic>?;
    if (results == null) return [];
    return results
        .whereType<Map<String, dynamic>>()
        .map(MangaUpdatesModels.seriesToMedia)
        .toList();
  }

  Future<Media?> fetchSeriesDetails(String id) async {
    final json = await _request('GET', '/series/$id', useCache: true);
    if (json == null) return null;
    return MangaUpdatesModels.seriesToMedia(json);
  }

  Future<Profile?> fetchMyProfile() async {
    final json = await _request('GET', '/account/profile', requiresAuth: true);
    if (json == null) return null;
    final profile = MangaUpdatesModels.profileFromJson(json);
    if (profile.id != null && profile.id!.isNotEmpty) {
      auth.saveUserId(profile.id!);
    }
    return profile;
  }

  Future<Profile?> fetchMemberProfile(String userId) async {
    final json = await _request('GET', '/members/$userId', useCache: true);
    if (json == null) return null;
    return MangaUpdatesModels.profileFromJson(json);
  }

  Future<Map<String, dynamic>?> fetchPublicListStats(String userId) async {
    return await _request('GET', '/lists/public/$userId/stats', useCache: true);
  }

  Future<List<TrackedMedia>> fetchAllLists({
    String? userName,
    String? userAvatar,
  }) async {
    const listIds = [
      MangaUpdatesModels.listReading,
      MangaUpdatesModels.listWish,
      MangaUpdatesModels.listComplete,
      MangaUpdatesModels.listUnfinished,
      MangaUpdatesModels.listOnHold,
    ];
    final results = await Future.wait(
      listIds.map((listId) => _fetchList(
            listId,
            userName: userName,
            userAvatar: userAvatar,
          )),
    );
    return [for (final batch in results) ...batch];
  }

  Future<List<TrackedMedia>> _fetchList(
    int listId, {
    String? userName,
    String? userAvatar,
  }) async {
    final json = await _request(
      'POST',
      '/lists/$listId/search',
      body: const {'page': 1, 'perpage': 100, 'orderby': 'title'},
      requiresAuth: true,
    );
    final results = json?['results'] as List<dynamic>?;
    if (results == null) return [];
    return results
        .whereType<Map<String, dynamic>>()
        .map((item) => MangaUpdatesModels.listItemToTrackedMedia(
              item,
              listId,
              userName: userName,
              userAvatar: userAvatar,
            ))
        .toList();
  }

  Future<bool> upsertListEntry({
    required String seriesId,
    required String status,
    int? progress,
    bool isExisting = false,
  }) async {
    final parsedId = int.tryParse(seriesId);
    if (parsedId == null) return false;
    final listId = MangaUpdatesModels.statusToListId(status);
    final payload = [
      {
        'series': {'id': parsedId},
        'list_id': listId,
        if (progress != null) 'status': {'chapter': progress},
      },
    ];
    final path = isExisting ? '/lists/series/update' : '/lists/series';
    final res = await _request(
      'POST',
      path,
      body: payload,
      requiresAuth: true,
    );
    if (res != null) return true;
    final fallback = await _request(
      'POST',
      isExisting ? '/lists/series' : '/lists/series/update',
      body: payload,
      requiresAuth: true,
    );
    return fallback != null;
  }

  Future<bool> deleteListEntry(String seriesId) async {
    final parsedId = int.tryParse(seriesId);
    if (parsedId == null) return false;
    final res = await _request(
      'POST',
      '/lists/series/delete',
      body: [parsedId],
      requiresAuth: true,
    );
    return res != null;
  }

  void clearCache() {
    _cache.clear();
  }
}
