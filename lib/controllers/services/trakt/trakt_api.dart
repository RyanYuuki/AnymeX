import 'dart:async';
import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/trakt/trakt_auth.dart';
import 'package:anymex/controllers/services/trakt/trakt_models.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class _TraktCacheEntry {
  final dynamic data;
  final DateTime expiresAt;
  const _TraktCacheEntry(this.data, this.expiresAt);
}

class TraktApi {
  static const String baseUrl = 'https://api.trakt.tv';
  static const Duration _publicCacheTtl = Duration(minutes: 10);

  final TraktAuth auth;
  final Map<String, _TraktCacheEntry> _cache = {};

  TraktApi(this.auth);

  http.Client get _client => NetworkManager.instance.compatibleClient;

  Map<String, String> _headers({bool includeAuth = false}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'trakt-api-version': '2',
      'trakt-api-key': TraktAuth.clientId,
    };
    if (includeAuth) {
      final token = auth.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
    bool requiresAuth = false,
    bool useCache = false,
    bool isRetry = false,
  }) async {
    if (requiresAuth && auth.isTokenExpiringSoon) {
      await auth.refreshSession();
    }

    var uri = Uri.parse('$baseUrl$path');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParameters);
    }

    final cacheKey = uri.toString();
    if (useCache && method == 'GET' && !requiresAuth) {
      final cached = _cache[cacheKey];
      if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
        return cached.data;
      }
    }

    try {
      final headers = _headers(includeAuth: requiresAuth);
      http.Response response;
      switch (method) {
        case 'POST':
          response = await _client.post(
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
            path,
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
            int.tryParse(response.headers['retry-after'] ?? '') ?? 5;
        await Future.delayed(Duration(seconds: retryAfterSec.clamp(1, 15)));
        return _request(
          method,
          path,
          queryParameters: queryParameters,
          body: body,
          requiresAuth: requiresAuth,
          useCache: useCache,
          isRetry: true,
        );
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return {'ok': true};
        final decoded = jsonDecode(response.body);
        if (useCache && method == 'GET' && !requiresAuth) {
          _cache[cacheKey] =
              _TraktCacheEntry(decoded, DateTime.now().add(_publicCacheTtl));
        }
        return decoded;
      }

      Logger.e(
        'Trakt API $method $uri failed (${response.statusCode}): ${response.body}',
      );
      return null;
    } catch (e) {
      Logger.e('Trakt API $method $uri error: $e');
      return null;
    }
  }

  Future<List<Media>> fetchList(
    String path, {
    required bool isMovie,
    int limit = 18,
  }) async {
    final json = await _request(
      'GET',
      path,
      queryParameters: {
        'limit': limit.toString(),
        'extended': 'full,images',
      },
      useCache: true,
    );
    if (json is! List) return [];
    return json
        .whereType<Map<String, dynamic>>()
        .map((e) => TraktModels.itemToMedia(e, forceIsMovie: isMovie))
        .toList();
  }

  Future<List<Media>> search(
    String query, {
    int page = 1,
    int limit = 20,
  }) async {
    if (query.trim().isEmpty) {
      return fetchList('/movies/popular', isMovie: true, limit: limit);
    }
    final json = await _request(
      'GET',
      '/search/movie,show',
      queryParameters: {
        'query': query.trim(),
        'page': page.toString(),
        'limit': limit.toString(),
        'extended': 'full,images',
      },
      useCache: true,
    );
    if (json is! List) return [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(TraktModels.itemToMedia)
        .toList();
  }

  Future<Media?> fetchDetails(String id, {required bool isMovie}) async {
    final kind = isMovie ? 'movies' : 'shows';
    final json = await _request(
      'GET',
      '/$kind/$id',
      queryParameters: {'extended': 'full,images'},
      useCache: true,
    );
    if (json is! Map<String, dynamic>) return null;
    return TraktModels.itemToMedia(json, forceIsMovie: isMovie);
  }

  Future<Profile?> fetchMyProfile() async {
    final json = await _request('GET', '/users/settings', requiresAuth: true);
    if (json is! Map<String, dynamic>) return null;
    return TraktModels.profileFromJson(json);
  }

  Future<List<TrackedMedia>> fetchWatchlist({
    required bool isMovie,
    String? userName,
    String? userAvatar,
  }) async {
    final kind = isMovie ? 'movies' : 'shows';
    final json = await _request(
      'GET',
      '/sync/watchlist/$kind',
      queryParameters: {'extended': 'full,images'},
      requiresAuth: true,
    );
    if (json is! List) return [];
    final items = json
        .whereType<Map<String, dynamic>>()
        .map((e) => TraktModels.trackedFromWatchlistItem(
              e,
              isMovie: isMovie,
              watchingStatus: 'PLANNING',
              userName: userName,
              userAvatar: userAvatar,
            ))
        .toList();
    return _hydrateMissingPosters(items, isMovie: isMovie);
  }

  Future<List<TrackedMedia>> fetchWatched({
    required bool isMovie,
    String? userName,
    String? userAvatar,
  }) async {
    final kind = isMovie ? 'movies' : 'shows';
    final json = await _request(
      'GET',
      '/sync/watched/$kind',
      queryParameters: {'extended': 'full,images'},
      requiresAuth: true,
    );
    if (json is! List) return [];
    final items = json
        .whereType<Map<String, dynamic>>()
        .map((e) => TraktModels.trackedFromWatchlistItem(
              e,
              isMovie: isMovie,
              watchingStatus: isMovie ? 'COMPLETED' : 'CURRENT',
              userName: userName,
              userAvatar: userAvatar,
              progress: _extractWatchedProgress(e, isMovie: isMovie),
            ))
        .toList();
    return _hydrateMissingPosters(items, isMovie: isMovie);
  }

  int _extractWatchedProgress(
    Map<String, dynamic> item, {
    required bool isMovie,
  }) {
    if (isMovie) {
      final plays = (item['plays'] as num?)?.toInt() ?? 1;
      return plays > 0 ? 1 : 0;
    }
    final seasons = item['seasons'];
    if (seasons is List && seasons.isNotEmpty) {
      int regularCount = 0;
      int specialsCount = 0;
      for (final s in seasons) {
        if (s is! Map) continue;
        final seasonNum = (s['number'] as num?)?.toInt();
        final episodes = s['episodes'];
        final count = episodes is List ? episodes.length : 0;
        if (seasonNum == 0) {
          specialsCount += count;
        } else {
          regularCount += count;
        }
      }
      if (regularCount > 0) return regularCount;
      if (specialsCount > 0) return specialsCount;
    }
    return (item['plays'] as num?)?.toInt() ?? 0;
  }

  Future<List<TrackedMedia>> _hydrateMissingPosters(
    List<TrackedMedia> items, {
    required bool isMovie,
  }) async {
    final missingIndices = <int>[];
    for (int i = 0; i < items.length; i++) {
      final poster = items[i].poster ?? '';
      final id = items[i].id ?? '';
      if (poster.isEmpty && id.isNotEmpty) {
        missingIndices.add(i);
      }
    }
    if (missingIndices.isEmpty) return items;

    const batchSize = 6;
    for (int i = 0; i < missingIndices.length; i += batchSize) {
      final batch = missingIndices.sublist(
        i,
        (i + batchSize).clamp(0, missingIndices.length),
      );
      await Future.wait(batch.map((idx) async {
        final item = items[idx];
        final details = await fetchDetails(item.id!, isMovie: isMovie);
        if (details != null && details.poster.isNotEmpty) {
          item.poster = details.poster;
        }
      }));
    }
    return items;
  }

  Future<bool> syncWatchlist({
    required String traktId,
    required bool isMovie,
    required bool add,
  }) async {
    final idNum = int.tryParse(traktId);
    if (idNum == null) return false;
    final key = isMovie ? 'movies' : 'shows';
    final res = await _request(
      'POST',
      add ? '/sync/watchlist' : '/sync/watchlist/remove',
      body: {
        key: [
          {
            'ids': {'trakt': idNum},
          },
        ],
      },
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> syncHistory({
    required String traktId,
    required bool isMovie,
    required bool add,
  }) async {
    final idNum = int.tryParse(traktId);
    if (idNum == null) return false;
    final key = isMovie ? 'movies' : 'shows';
    final res = await _request(
      'POST',
      add ? '/sync/history' : '/sync/history/remove',
      body: {
        key: [
          {
            'ids': {'trakt': idNum},
          },
        ],
      },
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Map<String, dynamic>?> fetchUserProfile(String idOrSlug) async {
    final json = await _request(
      'GET',
      '/users/$idOrSlug',
      queryParameters: {'extended': 'full'},
      requiresAuth: idOrSlug == 'me',
      useCache: idOrSlug != 'me',
    );
    return json is Map<String, dynamic> ? json : null;
  }

  Future<Map<String, dynamic>?> fetchUserStats(String idOrSlug) async {
    final json = await _request(
      'GET',
      '/users/$idOrSlug/stats',
      requiresAuth: idOrSlug == 'me',
      useCache: idOrSlug != 'me',
    );
    return json is Map<String, dynamic> ? json : null;
  }

  Future<List<Map<String, dynamic>>> fetchUserFavorites(
    String idOrSlug, {
    required bool isMovie,
    int page = 1,
    int limit = 20,
  }) async {
    final kind = isMovie ? 'movies' : 'shows';
    final json = await _request(
      'GET',
      '/users/$idOrSlug/favorites/$kind',
      queryParameters: {
        'extended': 'full,images',
        'page': '$page',
        'limit': '$limit',
      },
      requiresAuth: idOrSlug == 'me',
    );
    if (json is! List) return const [];
    return json.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchUserHistory(
    String idOrSlug, {
    required bool isMovie,
    int page = 1,
    int limit = 25,
  }) async {
    final kind = isMovie ? 'movies' : 'shows';
    final json = await _request(
      'GET',
      '/users/$idOrSlug/history/$kind',
      queryParameters: {
        'extended': 'full,images',
        'page': '$page',
        'limit': '$limit',
      },
      requiresAuth: idOrSlug == 'me',
    );
    if (json is! List) return const [];
    return json.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchSocialList(
    String idOrSlug, {
    required String relation,
  }) async {
    final json = await _request(
      'GET',
      '/users/$idOrSlug/$relation',
      queryParameters: {'extended': 'full'},
      requiresAuth: idOrSlug == 'me',
    );
    if (json is! List) return const [];
    return json.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final json = await _request(
      'GET',
      '/users/requests',
      queryParameters: {'extended': 'full'},
      requiresAuth: true,
    );
    if (json is! List) return const [];
    return json.whereType<Map<String, dynamic>>().toList();
  }

  Future<bool> followUser(String idOrSlug) async {
    final res = await _request(
      'POST',
      '/users/$idOrSlug/follow',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> unfollowUser(String idOrSlug) async {
    final res = await _request(
      'DELETE',
      '/users/$idOrSlug/follow',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> setCommentLike(int commentId, {required bool like}) async {
    final res = await _request(
      like ? 'POST' : 'DELETE',
      '/comments/$commentId/like',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> setListLike(String listId, {required bool like}) async {
    final res = await _request(
      like ? 'POST' : 'DELETE',
      '/lists/$listId/like',
      requiresAuth: true,
    );
    return res != null;
  }

  void clearCache() {
    _cache.clear();
  }
}
