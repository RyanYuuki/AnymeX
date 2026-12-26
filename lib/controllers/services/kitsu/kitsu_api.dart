import 'dart:async';
import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_auth.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_models.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class _KitsuCacheEntry {
  final Map<String, dynamic> data;
  final DateTime expiresAt;
  const _KitsuCacheEntry(this.data, this.expiresAt);
}

class KitsuApi {
  static const String baseUrl = 'https://kitsu.io/api/edge';
  static const Duration _publicCacheTtl = Duration(minutes: 10);

  final KitsuAuth auth;
  final Map<String, _KitsuCacheEntry> _cache = {};

  KitsuApi(this.auth);

  http.Client get _client => NetworkManager.instance.compatibleClient;

  Map<String, String> _headers({bool includeAuth = false, bool hasBody = false}) {
    final headers = <String, String>{
      'Accept': 'application/vnd.api+json',
      if (hasBody) 'Content-Type': 'application/vnd.api+json',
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
    Map<String, String>? queryParameters,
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
      final headers = _headers(
        includeAuth: requiresAuth,
        hasBody: body != null,
      );
      http.Response response;
      switch (method) {
        case 'POST':
          response = await _client.post(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          );
          break;
        case 'PATCH':
          response = await _client.patch(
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
            int.tryParse(response.headers['retry-after'] ?? '') ?? 5;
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
        if (response.body.isEmpty) return {'ok': true};
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (useCache && method == 'GET' && !requiresAuth) {
          _cache[cacheKey] =
              _KitsuCacheEntry(decoded, DateTime.now().add(_publicCacheTtl));
        }
        return decoded;
      }

      Logger.e(
        'Kitsu API $method $uri failed (${response.statusCode}): ${response.body}',
      );
      return null;
    } catch (e) {
      Logger.e('Kitsu API $method $uri error: $e');
      return null;
    }
  }

  Future<List<Media>> fetchTrending(String resourceType, {int limit = 18}) async {
    final json = await _request(
      'GET',
      '/trending/$resourceType',
      queryParameters: {'limit': limit.toString()},
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(KitsuModels.resourceToMedia)
        .toList();
  }

  Future<List<Media>> searchCatalog({
    required String resourceType,
    String? query,
    String? subtype,
    String? status,
    String? sort,
    int page = 1,
    int limit = 20,
    bool useCache = true,
  }) async {
    final offset = (page - 1) * limit;
    final qp = <String, String>{
      'page[limit]': limit.toString(),
      'page[offset]': offset.toString(),
      if (query != null && query.trim().isNotEmpty) 'filter[text]': query.trim(),
      if (subtype != null && subtype.isNotEmpty) 'filter[subtype]': subtype,
      if (status != null && status.isNotEmpty) 'filter[status]': status,
      if (sort != null && sort.isNotEmpty) 'sort': sort,
    };

    final json = await _request(
      'GET',
      '/$resourceType',
      queryParameters: qp,
      useCache: useCache,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(KitsuModels.resourceToMedia)
        .toList();
  }

  Future<Media?> fetchDetails(String resourceType, String id) async {
    final json = await _request(
      'GET',
      '/$resourceType/$id',
      useCache: true,
    );
    final data = json?['data'] as Map<String, dynamic>?;
    if (data == null) return null;
    return KitsuModels.resourceToMedia(data);
  }

  Future<Profile?> fetchMyProfile() async {
    final json = await _request(
      'GET',
      '/users',
      queryParameters: {'filter[self]': 'true'},
      requiresAuth: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null || data.isEmpty) return null;
    final user = data.first as Map<String, dynamic>;
    final profile = KitsuModels.profileFromUserResource(user);
    if (profile.id != null && profile.id!.isNotEmpty) {
      auth.saveUserId(profile.id!);
    }
    return profile;
  }

  Future<List<TrackedMedia>> fetchLibrary(
    String userId, {
    required String kind,
    String? userName,
    String? userAvatar,
    int limit = 100,
    int maxPages = 5,
  }) async {
    final results = <TrackedMedia>[];
    String? nextUrl;
    int pageCount = 0;

    do {
      final json = await _request(
        'GET',
        nextUrl ?? '/users/$userId/library-entries',
        queryParameters: nextUrl == null
            ? {
                'filter[kind]': kind,
                'include': kind,
                'page[limit]': limit.toString(),
                'sort': '-updated_at',
              }
            : null,
        requiresAuth: true,
      );
      final data = json?['data'] as List<dynamic>?;
      if (data == null || data.isEmpty) break;

      final includedMap = <String, Map<String, dynamic>>{};
      final included = json?['included'] as List<dynamic>?;
      if (included != null) {
        for (final inc in included) {
          if (inc is Map<String, dynamic>) {
            final incId = inc['id']?.toString() ?? '';
            final incType = inc['type']?.toString() ?? '';
            if (incId.isNotEmpty) {
              includedMap['$incType:$incId'] = inc;
            }
          }
        }
      }

      for (final item in data) {
        if (item is! Map<String, dynamic>) continue;
        final rel = item['relationships']?[kind]?['data'];
        Map<String, dynamic>? mediaResource;
        if (rel is Map<String, dynamic>) {
          final key = '${rel['type']}:${rel['id']}';
          mediaResource = includedMap[key];
        }
        results.add(KitsuModels.libraryEntryToTrackedMedia(
          item,
          mediaResource,
          userName: userName,
          userAvatar: userAvatar,
        ));
      }

      final links = json?['links'] as Map<String, dynamic>?;
      nextUrl = links?['next']?.toString();
      pageCount++;
    } while (nextUrl != null && nextUrl.isNotEmpty && pageCount < maxPages);

    return results;
  }

  Future<bool> createLibraryEntry({
    required String userId,
    required String mediaId,
    required bool isAnime,
    required String status,
    int? progress,
    double? score,
    bool? isPrivate,
  }) async {
    final kind = isAnime ? 'anime' : 'manga';
    final body = {
      'data': {
        'type': 'libraryEntries',
        'attributes': {
          'status': KitsuModels.mapAppStatusToLibrary(status),
          if (progress != null) 'progress': progress,
          if (score != null && score > 0)
            'ratingTwenty': (score * 2).round().clamp(2, 20),
          if (isPrivate != null) 'private': isPrivate,
        },
        'relationships': {
          kind: {
            'data': {'type': kind, 'id': mediaId},
          },
          'user': {
            'data': {'type': 'users', 'id': userId},
          },
        },
      },
    };
    final res = await _request(
      'POST',
      '/library-entries',
      body: body,
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> updateLibraryEntry({
    required String entryId,
    String? status,
    int? progress,
    double? score,
    bool? isPrivate,
    int? repeat,
    String? notes,
  }) async {
    final attrs = <String, dynamic>{
      if (status != null) 'status': KitsuModels.mapAppStatusToLibrary(status),
      if (progress != null) 'progress': progress,
      if (score != null)
        'ratingTwenty': score <= 0 ? null : (score * 2).round().clamp(2, 20),
      if (isPrivate != null) 'private': isPrivate,
      if (repeat != null) 'reconsumeCount': repeat,
      if (notes != null) 'notes': notes,
    };
    final res = await _request(
      'PATCH',
      '/library-entries/$entryId',
      body: {
        'data': {
          'type': 'libraryEntries',
          'id': entryId,
          'attributes': attrs,
        },
      },
      requiresAuth: true,
    );
    return res != null;
  }

  Future<bool> deleteLibraryEntry(String entryId) async {
    final res = await _request(
      'DELETE',
      '/library-entries/$entryId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Profile?> fetchUserById(String userId) async {
    final json = await _request(
      'GET',
      '/users/$userId',
      useCache: true,
    );
    final data = json?['data'] as Map<String, dynamic>?;
    if (data == null) return null;
    return KitsuModels.profileFromUserResource(data);
  }

  Future<List<Map<String, dynamic>>> fetchUserStats(String userId) async {
    final json = await _request(
      'GET',
      '/users/$userId/stats',
      useCache: true,
    );
    final data = json?['data'] as List<dynamic>?;
    if (data == null) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  Future<Map<String, dynamic>?> fetchUserFavorites(
    String userId, {
    int limit = 20,
    int offset = 0,
  }) async {
    return await _request(
      'GET',
      '/favorites',
      queryParameters: {
        'filter[userId]': userId,
        'include': 'item',
        'page[limit]': '$limit',
        'page[offset]': '$offset',
      },
      useCache: true,
    );
  }

  Future<Map<String, dynamic>?> fetchUserPosts(
    String userId, {
    int limit = 20,
    int offset = 0,
  }) async {
    return await _request(
      'GET',
      '/posts',
      queryParameters: {
        'filter[userId]': userId,
        'include': 'user,targetUser,media',
        'sort': '-createdAt',
        'page[limit]': '$limit',
        'page[offset]': '$offset',
      },
    );
  }

  Future<Map<String, dynamic>?> createPost({
    required String userId,
    required String content,
    bool nsfw = false,
    bool spoiler = false,
  }) async {
    return await _request(
      'POST',
      '/posts',
      body: {
        'data': {
          'type': 'posts',
          'attributes': {
            'content': content,
            'nsfw': nsfw,
            'spoiler': spoiler,
          },
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': userId},
            },
          },
        },
      },
      requiresAuth: true,
    );
  }

  Future<bool> deletePost(String postId) async {
    final res = await _request(
      'DELETE',
      '/posts/$postId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Map<String, dynamic>?> fetchPostComments(
    String postId, {
    int limit = 20,
    int offset = 0,
  }) async {
    return await _request(
      'GET',
      '/comments',
      queryParameters: {
        'filter[postId]': postId,
        'include': 'user',
        'page[limit]': '$limit',
        'page[offset]': '$offset',
      },
    );
  }

  Future<Map<String, dynamic>?> createComment({
    required String userId,
    required String postId,
    required String content,
  }) async {
    return await _request(
      'POST',
      '/comments',
      body: {
        'data': {
          'type': 'comments',
          'attributes': {'content': content},
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': userId},
            },
            'post': {
              'data': {'type': 'posts', 'id': postId},
            },
          },
        },
      },
      requiresAuth: true,
    );
  }

  Future<bool> deleteComment(String commentId) async {
    final res = await _request(
      'DELETE',
      '/comments/$commentId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<String?> likePost({
    required String userId,
    required String postId,
  }) async {
    final res = await _request(
      'POST',
      '/post-likes',
      body: {
        'data': {
          'type': 'postLikes',
          'attributes': {},
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': userId},
            },
            'post': {
              'data': {'type': 'posts', 'id': postId},
            },
          },
        },
      },
      requiresAuth: true,
    );
    return (res?['data'] as Map<String, dynamic>?)?['id']?.toString();
  }

  Future<bool> unlikePost(String postLikeId) async {
    final res = await _request(
      'DELETE',
      '/post-likes/$postLikeId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<String?> likeComment({
    required String userId,
    required String commentId,
  }) async {
    final res = await _request(
      'POST',
      '/comment-likes',
      body: {
        'data': {
          'type': 'commentLikes',
          'attributes': {},
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': userId},
            },
            'comment': {
              'data': {'type': 'comments', 'id': commentId},
            },
          },
        },
      },
      requiresAuth: true,
    );
    return (res?['data'] as Map<String, dynamic>?)?['id']?.toString();
  }

  Future<bool> unlikeComment(String commentLikeId) async {
    final res = await _request(
      'DELETE',
      '/comment-likes/$commentLikeId',
      requiresAuth: true,
    );
    return res != null;
  }

  Future<Map<String, dynamic>?> fetchFollows(
    String userId, {
    required bool byFollower,
    int limit = 20,
    int offset = 0,
  }) async {
    return await _request(
      'GET',
      '/follows',
      queryParameters: {
        if (byFollower) 'filter[follower]': userId else 'filter[followed]': userId,
        'include': byFollower ? 'followed' : 'follower',
        'page[limit]': '$limit',
        'page[offset]': '$offset',
      },
    );
  }

  Future<String?> followUser({
    required String currentUserId,
    required String targetUserId,
  }) async {
    final res = await _request(
      'POST',
      '/follows',
      body: {
        'data': {
          'type': 'follows',
          'attributes': {},
          'relationships': {
            'follower': {
              'data': {'type': 'users', 'id': currentUserId},
            },
            'followed': {
              'data': {'type': 'users', 'id': targetUserId},
            },
          },
        },
      },
      requiresAuth: true,
    );
    return (res?['data'] as Map<String, dynamic>?)?['id']?.toString();
  }

  Future<bool> unfollowUser(String followId) async {
    final res = await _request(
      'DELETE',
      '/follows/$followId',
      requiresAuth: true,
    );
    return res != null;
  }

  void clearCache() {
    _cache.clear();
  }
}
