import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/database/comments/model/commentum_role.dart';
import 'package:anymex/database/comments/model/discord_badge.dart';
import 'package:anymex/database/comments/model/user_points.dart';
import 'package:anymex/database/comments/model/leaderboard_entry.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/notification/announcement.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/notification.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class CommentsPageResult {
  final List<Comment> comments;
  final int total;
  final int totalPages;
  final int page;
  final int limit;

  const CommentsPageResult({
    required this.comments,
    required this.total,
    required this.totalPages,
    required this.page,
    required this.limit,
  });

  bool get hasMore => page < totalPages;

  factory CommentsPageResult.empty({int page = 1, int limit = 50}) =>
      CommentsPageResult(
        comments: const [],
        total: 0,
        totalPages: 0,
        page: page,
        limit: limit,
      );
}

class CommentumService extends GetxController {
  String get _baseUrl {
    final envBase = (dotenv.env['COMMENTS_BASE_URL'] ?? '').trim();
    if (envBase.isEmpty) {
      throw StateError('COMMENTS_BASE_URL is missing in .env');
    }
    return envBase.endsWith('/')
        ? envBase.substring(0, envBase.length - 1)
        : envBase;
  }

  String get baseUrl => _baseUrl;

  final RxString currentUserRole = 'user'.obs;
  final RxInt unreadNotificationCount = 0.obs;

  // Local render preferences (user-controlled, persisted via Isar KvHelper)
  final RxBool renderAvatarDecorations = true.obs;
  final RxBool renderNameplates = true.obs;
  final RxBool renderProfileEffects = true.obs;
  final RxBool renderBanners = true.obs;

  final RxString currentUserDecoration = ''.obs;
  final RxString currentUserBanner = ''.obs;
  final RxString currentUserBannerTheme = ''.obs;
  final RxString currentUserNameplateTheme = ''.obs;
  final RxString currentUserProfileEffect = ''.obs;
  final RxList<String> unlockedCustomizations = <String>[].obs;
  final RxList<String> wishlistCustomizations = <String>[].obs;
  final Rxn<UserPoints> currentUserPoints = Rxn<UserPoints>();
  final Rx<Map<String, dynamic>> currentUserLinkedAccounts =
      Rx<Map<String, dynamic>>({});
  final Set<String> _registeredClientTypes = {};

  Profile? get currentUser => serviceHandler.profileData.value;
  String? get currentUserId => currentUser?.id?.toString();
  String? get currentUsername => currentUser?.name;
  String? get currentUserAvatar => currentUser?.avatar;

  Future<UserPoints?> fetchCurrentUserPoints() async {
    final uid = currentUserId;
    if (uid == null) return null;
    final points = await getUserPoints(targetUserId: uid);
    if (points != null) {
      currentUserPoints.value = points;
    }
    return points;
  }

  @override
  void onInit() {
    super.onInit();
    _loadLocalRenderPrefs();
    ever(serviceHandler.serviceType, (_) {
      _tryRegisterFcm();
      getUserRole();
      fetchUserCustomizations();
      fetchCurrentUserPoints();
    });
    ever(serviceHandler.profileData, (_) {
      _tryRegisterFcm();
      refreshUnreadCount();
      getUserRole();
      fetchUserCustomizations();
      fetchCurrentUserPoints();
    });
    Future.delayed(const Duration(seconds: 1), () {
      _tryRegisterFcm();
      refreshUnreadCount();
      getUserRole();
      fetchUserCustomizations();
      fetchCurrentUserPoints();
    });
  }

  void _loadLocalRenderPrefs() {
    renderAvatarDecorations.value =
        CommentKeys.renderAvatarDecorations.get<bool>(true);
    renderNameplates.value = CommentKeys.renderNameplates.get<bool>(true);
    renderProfileEffects.value =
        CommentKeys.renderProfileEffects.get<bool>(true);
    renderBanners.value = CommentKeys.renderBanners.get<bool>(true);
  }

  void saveRenderPref(CommentKeys key, bool value) {
    key.set(value);
    switch (key) {
      case CommentKeys.renderAvatarDecorations:
        renderAvatarDecorations.value = value;
        break;
      case CommentKeys.renderNameplates:
        renderNameplates.value = value;
        break;
      case CommentKeys.renderProfileEffects:
        renderProfileEffects.value = value;
        break;
      case CommentKeys.renderBanners:
        renderBanners.value = value;
        break;
    }
  }

  Future<void> _tryRegisterFcm() async {
    final clientType = _clientType;
    final userId = currentUserId;
    if (userId == null) return;
    if (_registeredClientTypes.contains(clientType)) return;
    if (!Get.isRegistered<NotificationService>()) return;

    final ns = Get.find<NotificationService>();
    final token = ns.getToken();
    if (token == null) return;

    final success = await registerFcmToken(token);
    if (success) {
      _registeredClientTypes.add(clientType);
    }
  }

  Future<String?> get _authToken async {
    final service = serviceHandler.serviceType.value;
    switch (service) {
      case ServicesType.simkl:
        return AuthKeys.simklAuthToken.get<String?>();
      case ServicesType.mal:
        return AuthKeys.malAuthToken.get<String?>();
      case ServicesType.trakt:
        return serviceHandler.traktService.auth.accessToken;
      case ServicesType.mangabaka:
        return serviceHandler.mangabakaService.auth.accessToken;
      case ServicesType.mangaupdates:
        return serviceHandler.mangaupdatesService.auth.sessionToken;
      case ServicesType.kitsu:
        return serviceHandler.kitsuService.auth.accessToken;
      default:
        return AuthKeys.authToken.get<String?>();
    }
  }

  String? get _anilistToken => AuthKeys.authToken.get<String?>();

  String? getTokenForService(String serviceType) {
    final lower = serviceType.toLowerCase();
    if (lower == 'anilist') {
      return AuthKeys.authToken.get<String?>();
    } else if (lower == 'mal' || lower == 'myanimelist') {
      return AuthKeys.malAuthToken.get<String?>();
    } else if (lower == 'simkl') {
      return AuthKeys.simklAuthToken.get<String?>();
    } else if (lower == 'trakt') {
      return serviceHandler.traktService.auth.accessToken;
    } else if (lower == 'mangabaka') {
      return serviceHandler.mangabakaService.auth.accessToken;
    } else if (lower == 'mangaupdates') {
      return serviceHandler.mangaupdatesService.auth.sessionToken;
    } else if (lower == 'kitsu') {
      return serviceHandler.kitsuService.auth.accessToken;
    }
    return null;
  }

  String get _clientType => serviceHandler.serviceType.value.name;

  Future<CommentsPageResult> fetchCommentsPage(String mediaId,
      {int page = 1, int limit = 50, String sort = 'newest', String? tag}) async {
    try {
      final tagParam =
          tag != null && tag.isNotEmpty ? '&tag=${Uri.encodeQueryComponent(tag)}' : '';
      final response = await http.get(
        Uri.parse(
            '$_baseUrl/media?media_id=$mediaId&client_type=$_clientType&page=$page&limit=$limit&sort=$sort$tagParam'),
        headers: {
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final commentsList = data['comments'] as List<dynamic>? ?? [];
        final pagination = data['pagination'] as Map<String, dynamic>? ?? {};

        final comments = commentsList
            .map((commentData) => _mapCommentumToAnymeXComment(commentData))
            .toList();

        final total = (pagination['total'] as num?)?.toInt() ?? comments.length;
        final totalPages = (pagination['totalPages'] as num?)?.toInt() ??
            (limit > 0 ? (total / limit).ceil() : 1);
        final currentPage = (pagination['page'] as num?)?.toInt() ?? page;

        return CommentsPageResult(
          comments: comments,
          total: total,
          totalPages: totalPages,
          page: currentPage,
          limit: limit,
        );
      } else {
        Logger.i('Failed to fetch comments: ${response.statusCode}');
        return CommentsPageResult.empty(page: page, limit: limit);
      }
    } catch (e) {
      Logger.i('Error fetching comments: $e');
      return CommentsPageResult.empty(page: page, limit: limit);
    }
  }

  Future<List<Comment>> fetchComments(String mediaId,
      {int page = 1, int limit = 50, String sort = 'newest', String? tag}) async {
    final pageResult = await fetchCommentsPage(mediaId,
        page: page, limit: limit, sort: sort, tag: tag);
    return pageResult.comments;
  }

  Future<Comment?> createComment({
    required String mediaId,
    required Media media,
    required String tag,
    required String content,
    int? parentId,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return null;
    }

    try {
      int? parseYear(dynamic airedValue) {
        if (airedValue == null) return 2069;

        final airedStr = airedValue.toString();

        final year = int.tryParse(airedStr);
        if (year != null) return year;

        if (airedStr.contains('-')) {
          final yearStr = airedStr.split('-')[0];
          return int.tryParse(yearStr);
        }

        return 2069;
      }

      final token = await _authToken;

      final requestBody = {
        'action': 'create',
        'client_type': _clientType,
        'content': content,
        if (token != null) 'access_token': token,
        if (token != null) 'token': token,
        if (_anilistToken != null && _anilistToken!.isNotEmpty)
          'anilist_token': _anilistToken,
        'user_info': {
          "user_id": currentUserId,
          "username": currentUsername,
          if (currentUserAvatar != null) "avatar": currentUserAvatar,
          if (currentUserDecoration.value.isNotEmpty)
            "avatar_decoration": currentUserDecoration.value,
          if (currentUserBanner.value.isNotEmpty)
            "banner_url": currentUserBanner.value,
        },
        'media_info': {
          "media_id": mediaId,
          "type": serviceHandler.serviceType.value.isSimkl
              ? media.id.split('*').last
              : media.mediaType.name,
          "title": media.title,
          "year": parseYear(media.aired),
          "poster": media.poster,
        },
        'tag': tag,
        if (parentId != null) 'parent_id': parentId,
      };

      Logger.i('Creating comment with body: ${json.encode(requestBody)}');

      final response = await http.post(
        Uri.parse('$_baseUrl/comments'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(requestBody),
      );

      Logger.i('Comment creation response status: ${response.statusCode}');

      if (response.statusCode == 201) {
        final data = json.decode(response.body);
        final commentData = data['comment'];
        return _mapCommentumToAnymeXComment(commentData);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to create comment: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error creating comment: $e');
      return null;
    }
  }

  Future<Comment?> editComment({
    required int commentId,
    required String content,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return null;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return null;
    }

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/comments'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': 'edit',
          'comment_id': commentId,
          'client_type': _clientType,
          'user_info': {
            "user_id": currentUserId,
            "username": currentUsername,
            if (currentUserAvatar != null) "avatar": currentUserAvatar,
          },
          'access_token': token,
          'token': token,
          if (_anilistToken != null && _anilistToken!.isNotEmpty)
            'anilist_token': _anilistToken,
          'content': content,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final commentData = data['comment'];
        return _mapCommentumToAnymeXComment(commentData);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to edit comment: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error editing comment: $e');
      return null;
    }
  }

  Future<bool> deleteComment({
    required int commentId,
    String? userId,
  }) async {
    final targetUserId = userId ?? currentUserId;
    if (targetUserId == null) {
      Logger.i('User not logged in');
      return false;
    }

    final isModDelete = userId != null && userId != currentUserId;
    final token = await _authToken;

    if (isModDelete && token == null) {
      Logger.i('Admin token required for deleting others\' comments');
      return false;
    }

    try {
      Map<String, dynamic> body;
      if (isModDelete) {
        body = {
          'action': 'mod_delete',
          'comment_id': commentId,
          'client_type': _clientType,
          'access_token': token,
          'token': token,
          if (_anilistToken != null && _anilistToken!.isNotEmpty)
            'anilist_token': _anilistToken,
        };
      } else {
        body = {
          'action': 'delete',
          'comment_id': commentId,
          'user_info': {
            "user_id": targetUserId,
            "username": currentUsername,
            "avatar": currentUserAvatar,
          },
          if (token != null) 'access_token': token,
          if (token != null) 'token': token,
          if (_anilistToken != null && _anilistToken!.isNotEmpty)
            'anilist_token': _anilistToken,
        };
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/comments'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to delete comment: ${error['error'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      Logger.i('Error deleting comment: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> voteComment({
    required int commentId,
    required String voteType,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return null;
    }

    final token = await _authToken;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/votes'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'comment_id': commentId,
          'user_info': {
            "user_id": currentUserId,
            "username": currentUsername,
            if (currentUserAvatar != null) "avatar": currentUserAvatar,
          },
          'vote_type': voteType,
          if (token != null) 'access_token': token,
          if (token != null) 'token': token,
          if (_anilistToken != null && _anilistToken!.isNotEmpty)
            'anilist_token': _anilistToken,
        }),
      );

      Logger.i('Response of upvote: ${response.body}');
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return {
          'upvotes': data['upvotes'],
          'downvotes': data['downvotes'],
          'voteScore': data['voteScore'],
          'userVote': data['userVote'],
        };
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to vote on comment: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error voting on comment: $e');
      return null;
    }
  }

  Future<bool> reportComment({
    required int commentId,
    required String reason,
    String? notes,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return false;
    }

    final token = await _authToken;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/reports'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': 'create',
          'comment_id': commentId,
          'reporter_info': {
            'user_id': currentUserId,
            'username': currentUsername,
          },
          'reason': reason,
          'notes': notes,
          if (token != null) 'access_token': token,
          if (token != null) 'token': token,
          if (_anilistToken != null && _anilistToken!.isNotEmpty)
            'anilist_token': _anilistToken,
        }),
      );

      if (response.statusCode == 201) {
        return true;
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to report comment: ${error['error'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      Logger.i('Error reporting comment: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getReportsQueue() async {
    if (currentUserId == null) {
      return [];
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return [];
    }

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/reports'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': 'get_queue',
          'client_type': _clientType,
          'access_token': token,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return List<Map<String, dynamic>>.from(data['reports'] ?? []);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get reports queue: ${error['error'] ?? 'Unknown error'}');
        return [];
      }
    } catch (e) {
      Logger.i('Error getting reports queue: $e');
      return [];
    }
  }

  Future<bool> resolveReport({
    required int commentId,
    String? reporterId,
    required String resolution,
    String? reviewNotes,
    bool deleteComment = false,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return false;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return false;
    }

    try {
      final body = <String, dynamic>{
        'action': 'resolve',
        'comment_id': commentId,
        'client_type': _clientType,
        'access_token': token,
        'resolution': resolution,
        if (reporterId != null && reporterId.isNotEmpty)
          'reporter_info': {'user_id': reporterId},
        if (reviewNotes != null) 'review_notes': reviewNotes,
        if (deleteComment) 'delete_comment': true,
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/reports'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to resolve report: ${error['error'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      Logger.i('Error resolving report: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> getUserInfo({
    required String targetUserId,
    String? targetClientType,
  }) async {
    if (currentUserId == null) {
      return null;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return null;
    }

    try {
      final body = <String, dynamic>{
        'action': 'get_user_info',
        'target_user_id': targetUserId,
        'client_type': _clientType,
        'access_token': token,
      };
      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get user info: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error getting user info: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getUserHistory({
    required String targetUserId,
    String? targetClientType,
  }) async {
    if (currentUserId == null) {
      return null;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return null;
    }

    try {
      final body = <String, dynamic>{
        'action': 'get_user_history',
        'target_user_id': targetUserId,
        'client_type': _clientType,
        'access_token': token,
      };
      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get user history: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error getting user history: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> listUsers({
    String? targetClientType,
    String? role,
    bool? banned,
    bool? muted,
    bool? shadowBanned,
    int page = 1,
    int limit = 50,
  }) async {
    if (currentUserId == null) return null;
    final token = await _authToken;
    if (token == null) return null;

    try {
      final body = <String, dynamic>{
        'action': 'list_users',
        'client_type': _clientType,
        'access_token': token,
        'page': page,
        'limit': limit,
      };
      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      }
      if (role != null) body['role'] = role;
      if (banned != null) body['banned'] = banned;
      if (muted != null) body['muted'] = muted;
      if (shadowBanned != null) body['shadow_banned'] = shadowBanned;

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        final error = json.decode(response.body);
        Logger.i('Failed to list users: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error listing users: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> searchUsers({
    required String username,
    String? targetClientType,
  }) async {
    if (currentUserId == null) return null;
    final token = await _authToken;
    if (token == null) return null;

    try {
      final body = <String, dynamic>{
        'action': 'search_users',
        'client_type': _clientType,
        'access_token': token,
        'username': username.trim(),
      };
      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to search users: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error searching users: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> searchUsersPublic({
    required String username,
  }) async {
    if (currentUserId == null) return [];
    final token = await _authToken;
    if (token == null) return [];

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'search_users_public',
          'client_type': _clientType,
          'access_token': token,
          'username': username.trim(),
          'target_client_type': _clientType,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return List<Map<String, dynamic>>.from(data['users'] ?? []);
      } else {
        return [];
      }
    } catch (e) {
      Logger.i('Error searching users publicly: $e');
      return [];
    }
  }

  Future<bool> moderateComment({
    required String action,
    required int commentId,
    required String reason,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return false;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/moderation'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': action,
          'comment_id': commentId,
          'client_type': _clientType,
          'access_token': token,
          'reason': reason,
        }),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to moderate comment: ${error['error'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      Logger.i('Error moderating comment: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> getUserStats({
    String? targetClientType,
  }) async {
    if (currentUserId == null) {
      return null;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return null;
    }

    try {
      final body = <String, dynamic>{
        'action': 'get_user_stats',
        'client_type': _clientType,
        'access_token': token,
      };
      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get user stats: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error getting user stats: $e');
      return null;
    }
  }

  Future<bool> manageUser({
    required String action,
    required String targetUserId,
    required String reason,
    String? severity,
    int? duration,
    bool shadowBan = false,
    String? targetClientType,
    String? role,
  }) async {
    if (currentUserId == null) {
      Logger.i('User not logged in');
      return false;
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return false;
    }

    try {
      final body = <String, dynamic>{
        'action': action,
        'target_user_id': targetUserId,
        'client_type': _clientType,
        'access_token': token,
        'reason': reason,
      };

      if (targetClientType != null) {
        body['target_client_type'] = targetClientType;
      } else {
        body['target_client_type'] = _clientType;
      }
      if (role != null) body['role'] = role;
      if (severity != null) body['severity'] = severity;
      if (duration != null) body['duration'] = duration;
      if (shadowBan) body['shadow_ban'] = shadowBan;

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        final error = json.decode(response.body);
        Logger.i('Failed to manage user: ${error['error'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      Logger.i('Error managing user: $e');
      return false;
    }
  }

  /// Alias for manageUser — used by user_management_page for warn/mute actions
  Future<bool> moderateUser({
    required String action,
    required String targetUserId,
    required String reason,
    int? duration,
    bool shadowBan = false,
  }) async {
    return await manageUser(
      action: action,
      targetUserId: targetUserId,
      reason: reason,
      duration: duration,
      shadowBan: shadowBan,
    );
  }

  /// Promote user role — admin+ only
  Future<bool> promoteUser({
    required String targetUserId,
    required String newRole,
    required String reason,
  }) async {
    return await manageUser(
      action: 'promote_user',
      targetUserId: targetUserId,
      reason: reason,
    );
  }

  /// Demote user role — admin+ only
  Future<bool> demoteUser({
    required String targetUserId,
    required String newRole,
    required String reason,
  }) async {
    return await manageUser(
      action: 'demote_user',
      targetUserId: targetUserId,
      reason: reason,
    );
  }

  Future<UserPoints?> getUserPoints({
    required String targetUserId,
    String? targetClientType,
  }) async {
    try {
      final effectiveClientType = targetClientType ?? _clientType;
      final body = <String, dynamic>{
        'action': 'get_user_points',
        'target_user_id': targetUserId,
        'target_client_type': effectiveClientType,
        // Send requester info so backend can determine privacy level
        if (currentUserId != null) 'requester_user_id': currentUserId,
        if (currentUserId != null) 'requester_client_type': _clientType,
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/points'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        // Backend wraps in { success: true, data: {...} }
        final pointsData = data['data'] as Map? ?? data;
        return UserPoints.fromMap(pointsData);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get user points: ${error['error'] ?? 'Unknown error'}');
        return null;
      }
    } catch (e) {
      Logger.i('Error getting user points: $e');
      return null;
    }
  }

  Future<Map<String, UserPoints>> getBatchUserPoints({
    required List<String> userIds,
    String? targetClientType,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': 'get_batch_user_points',
        'user_ids': userIds,
        'client_type': targetClientType ?? _clientType,
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/points'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final pointsMap = <String, UserPoints>{};
        // Backend returns { success: true, users: {...} }
        final entries = data['users'] as Map? ?? {};
        entries.forEach((key, value) {
          pointsMap[key.toString()] = UserPoints.fromMap(value as Map);
        });
        return pointsMap;
      } else {
        Logger.i('Failed to get batch user points');
        return {};
      }
    } catch (e) {
      Logger.i('Error getting batch user points: $e');
      return {};
    }
  }

  /// Bulk-fetch avatar decorations / banners / linked accounts for up to 100
  /// users in one request. Results are merged into [_publicProfileCache] so
  /// every [getCachedDecoration] reader picks them up with no extra calls.
  Future<Map<String, Map<String, dynamic>>> getBatchCustomizations({
    required List<String> userIds,
    String? targetClientType,
  }) async {
    final ids = userIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .take(100)
        .toList();
    if (ids.isEmpty || currentUserId == null) return {};
    final token = await _authToken;
    if (token == null) return {};

    try {
      final clientType = targetClientType ?? _clientType;
      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'get_batch_customizations',
          'client_type': _clientType,
          'target_client_type': clientType,
          'access_token': token,
          'user_ids': ids,
        }),
      );

      if (response.statusCode != 200) return {};
      final data = json.decode(response.body);
      final customs = data['customizations'] as Map? ?? {};
      final out = <String, Map<String, dynamic>>{};
      customs.forEach((key, value) {
        if (value is Map) {
          final id = key.toString();
          final map = Map<String, dynamic>.from(value);
          out[id] = map;
          // Seed the profile cache so getCachedDecoration works instantly.
          final cacheKey = '$clientType:$id';
          _publicProfileCache[cacheKey] = {
            ...?_publicProfileCache[cacheKey],
            'avatar_decoration': map['avatar_decoration'],
            'banner_url': map['banner_url'],
            'banner_theme': map['banner_theme'],
            'nameplate_theme': map['nameplate_theme'],
            if (map['linked_accounts'] is Map)
              'linked_accounts': map['linked_accounts'],
          };
        }
      });
      return out;
    } catch (e) {
      Logger.i('Error getting batch customizations: $e');
      return {};
    }
  }

  /// Prefetch decorations for ids missing from the cache. Fire-and-forget
  /// safe: skips cached ids, guests, and empty lists.
  Future<void> prefetchCustomizations(
    Iterable<String?> userIds, {
    String? targetClientType,
  }) async {
    final clientType = targetClientType ?? _clientType;
    final missing = <String>{};
    for (final raw in userIds) {
      final id = (raw ?? '').trim();
      if (id.isEmpty || id == 'null') continue;
      if (getCachedDecoration(id, clientType: clientType) != null) continue;
      if (_publicProfileCache.containsKey('$clientType:$id')) continue;
      missing.add(id);
    }
    if (missing.isEmpty) return;
    await getBatchCustomizations(
      userIds: missing.toList(),
      targetClientType: clientType,
    );
  }

  Future<Map<String, dynamic>> getLeaderboard({
    String? targetClientType,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': 'get_leaderboard',
        'target_client_type': targetClientType ?? _clientType,
        'page': page,
        'limit': limit,
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/points'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final entries =
            (data['leaderboard'] as List? ?? []).asMap().entries.map((entry) {
          return LeaderboardEntry.fromMap(
            entry.value as Map,
            rank: entry.key + 1 + ((page - 1) * limit),
          );
        }).toList();
        final pagination = data['pagination'] as Map<String, dynamic>?;
        return {
          'entries': entries,
          'pagination': pagination,
        };
      } else {
        Logger.i('Failed to get leaderboard');
        return {'entries': <LeaderboardEntry>[], 'pagination': null};
      }
    } catch (e) {
      Logger.i('Error getting leaderboard: $e');
      return {'entries': <LeaderboardEntry>[], 'pagination': null};
    }
  }

  Future<Map<String, dynamic>?> getPointsConfig({
    String? targetClientType,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': 'get_points_config',
        'client_type': targetClientType ?? _clientType,
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/points'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        Logger.i('Failed to get points config');
        return null;
      }
    } catch (e) {
      Logger.i('Error getting points config: $e');
      return null;
    }
  }

  Comment _mapCommentumToAnymeXComment(Map<String, dynamic> commentData) {
    final userVotesData = commentData['user_votes'];
    Map<String, dynamic> userVotes = {};

    if (userVotesData is String) {
      try {
        userVotes = json.decode(userVotesData) as Map<String, dynamic>? ?? {};
      } catch (_) {
        userVotes = {};
      }
    } else if (userVotesData is Map) {
      userVotes = Map<String, dynamic>.from(userVotesData);
    }

    final currentUserVote = userVotes[currentUserId] ?? '0';

    int userVoteValue = 0;
    if (currentUserVote == 'upvote') {
      userVoteValue = 1;
    } else if (currentUserVote == 'downvote') {
      userVoteValue = -1;
    }

    String tagValue = 'General';
    final tagsData = commentData['tags'];
    if (tagsData is List && tagsData.isNotEmpty) {
      tagValue = tagsData.first.toString();
    } else if (tagsData is String && tagsData.isNotEmpty) {
      try {
        final parsed = json.decode(tagsData);
        if (parsed is List && parsed.isNotEmpty) {
          tagValue = parsed.first.toString();
        } else {
          tagValue = tagsData;
        }
      } catch (_) {
        tagValue = tagsData;
      }
    }

    List<Comment>? replies;
    final repliesData = commentData['replies'];
    if (repliesData is List && repliesData.isNotEmpty) {
      replies = repliesData
          .map((r) => _mapCommentumToAnymeXComment(r as Map<String, dynamic>))
          .toList();
    }

    return Comment(
      id: commentData['id'].toString(),
      contentId: int.tryParse(commentData['media_id'].toString()) ?? 0,
      userId: commentData['user_id'].toString(),
      username: commentData['username']?.toString() ?? 'Unknown',
      avatarUrl: commentData['user_avatar']?.toString(),
      commentText: commentData['content']?.toString() ?? '',
      likes: commentData['upvotes'] as int? ?? 0,
      dislikes: commentData['downvotes'] as int? ?? 0,
      userVote: userVoteValue,
      tag: tagValue,
      createdAt: commentData['created_at']?.toString() ??
          DateTime.now().toIso8601String(),
      updatedAt: commentData['updated_at']?.toString() ??
          DateTime.now().toIso8601String(),
      deleted: commentData['deleted'] as bool? ?? false,
      parentId: commentData['parent_id'] as int?,
      pinned: commentData['pinned'] as bool?,
      locked: commentData['locked'] as bool?,
      edited: commentData['edited'] as bool?,
      editCount: commentData['edit_count'] as int?,
      moderated: commentData['moderated'] as bool?,
      moderatedBy: commentData['moderated_by']?.toString(),
      moderationReason: commentData['moderation_reason']?.toString(),
      moderationAction: commentData['moderation_action']?.toString(),
      reported: commentData['reported'] as bool?,
      reportCount: commentData['report_count'] as int?,
      reportStatus: commentData['report_status']?.toString(),
      userRole: commentData['user_role']?.toString(),
      userTier: commentData['user_tier']?.toString(),
      userPoints: commentData['user_points'] as int?,
      avatarDecoration: commentData['avatar_decoration']?.toString(),
      bannerUrl: commentData['banner_url']?.toString(),
      bannerTheme: commentData['banner_theme']?.toString(),
      nameplateTheme: commentData['nameplate_theme']?.toString(),
      linkedAccounts: commentData['linked_accounts'] is Map
          ? Map<String, dynamic>.from(commentData['linked_accounts'])
          : null,
      badges: commentData['badges'] != null
          ? (commentData['badges'] as List)
              .map((b) => DiscordBadge.fromMap(b as Map))
              .toList()
          : null,
      replies: replies,
    );
  }

  Future<String> getUserRole() async {
    if (currentUserId == null) return 'user';

    try {
      final token = await _authToken;
      if (token == null) return 'user';

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': 'get_user_info',
          'target_user_id': currentUserId,
          'client_type': _clientType,
          'access_token': token,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final role = data['role'] ?? data['moderator']?['role'];
        if (role != null) {
          currentUserRole.value = role;
          return role;
        }
      }

      currentUserRole.value = 'user';
      return 'user';
    } catch (e) {
      Logger.i('Error getting user role: $e');
      currentUserRole.value = 'user';
      return 'user';
    }
  }

  Future<void> fetchUserCustomizations() async {
    if (currentUserId == null) return;
    try {
      final token = await _authToken;
      if (token == null) return;

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'get_profile',
          'client_type': _clientType,
          'access_token': token,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final user = data['user'];
        if (user != null) {
          currentUserDecoration.value =
              user['avatar_decoration']?.toString() ?? '';
          currentUserBanner.value = user['banner_url']?.toString() ?? '';
          currentUserBannerTheme.value = user['banner_theme']?.toString() ?? '';
          currentUserNameplateTheme.value =
              user['nameplate_theme']?.toString() ?? '';
          currentUserProfileEffect.value =
              user['profile_effect_url']?.toString() ?? '';
          if (user['unlocked_customizations'] is List) {
            unlockedCustomizations.value =
                List<String>.from(user['unlocked_customizations']);
          }
          if (user['wishlist_customizations'] is List) {
            wishlistCustomizations.value =
                List<String>.from(user['wishlist_customizations']);
          }
          if (user['linked_accounts'] is Map) {
            currentUserLinkedAccounts.value =
                Map<String, dynamic>.from(user['linked_accounts']);
          }
        }
      }
    } catch (e) {
      Logger.i('Error fetching user customizations: $e');
    }
  }

  final Map<String, Map<String, dynamic>> _publicProfileCache = {};

  String? getCachedDecoration(String userId, {String clientType = 'anilist'}) {
    final cacheKey = '$clientType:$userId';
    return _publicProfileCache[cacheKey]?['avatar_decoration'] as String?;
  }

  String? getCachedBanner(String userId, {String clientType = 'anilist'}) {
    final cacheKey = '$clientType:$userId';
    return _publicProfileCache[cacheKey]?['banner_url'] as String?;
  }

  Future<Map<String, dynamic>?> fetchUserProfile(
    String userId, {
    String clientType = 'anilist',
    bool forceRefresh = false,
  }) async {
    if (currentUserId == null) return null;
    final cacheKey = '$clientType:$userId';
    if (!forceRefresh && _publicProfileCache.containsKey(cacheKey)) {
      return _publicProfileCache[cacheKey];
    }

    try {
      final res =
          await getUserInfo(targetUserId: userId, targetClientType: clientType);
      if (res != null &&
          res['users'] is List &&
          (res['users'] as List).isNotEmpty) {
        final user = Map<String, dynamic>.from((res['users'] as List).first);
        _publicProfileCache[cacheKey] = user;
        return user;
      }
    } catch (e) {
      Logger.i('Error fetching public user profile for $userId: $e');
    }
    return null;
  }

  Future<bool> updateCustomizations({
    String? avatarDecoration,
    String? bannerUrl,
    String? bannerTheme,
    String? nameplateTheme,
    String? profileEffectUrl,
  }) async {
    if (currentUserId == null) return false;
    try {
      final token = await _authToken;
      if (token == null) return false;

      final body = <String, dynamic>{
        'action': 'update_customizations',
        'client_type': _clientType,
        'access_token': token,
      };

      if (avatarDecoration != null) {
        body['avatar_decoration'] = avatarDecoration;
      }
      if (bannerUrl != null) body['banner_url'] = bannerUrl;
      if (bannerTheme != null) body['banner_theme'] = bannerTheme;
      if (nameplateTheme != null) body['nameplate_theme'] = nameplateTheme;
      if (profileEffectUrl != null) {
        body['profile_effect_url'] = profileEffectUrl;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        if (avatarDecoration != null) {
          currentUserDecoration.value = avatarDecoration;
        }
        if (bannerUrl != null) currentUserBanner.value = bannerUrl;
        if (bannerTheme != null) currentUserBannerTheme.value = bannerTheme;
        if (nameplateTheme != null) {
          currentUserNameplateTheme.value = nameplateTheme;
        }
        if (profileEffectUrl != null) {
          currentUserProfileEffect.value = profileEffectUrl;
        }
        return true;
      }
      return false;
    } catch (e) {
      Logger.i('Error updating customizations: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> unlockCustomization(
      String customizationId) async {
    if (currentUserId == null) {
      return {'success': false, 'error': 'Not logged in'};
    }
    try {
      final token = await _authToken;
      if (token == null) return {'success': false, 'error': 'No auth token'};

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'unlock_customization',
          'client_type': _clientType,
          'access_token': token,
          'customization_id': customizationId,
        }),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        if (!unlockedCustomizations.contains(customizationId)) {
          unlockedCustomizations.add(customizationId);
        }
        fetchCurrentUserPoints();
        return Map<String, dynamic>.from(data);
      } else {
        return {'success': false, 'error': data['error'] ?? 'Unlock failed'};
      }
    } catch (e) {
      Logger.i('Error unlocking customization: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<bool> toggleCustomizationInWishlist(String customizationId) async {
    if (currentUserId == null) return false;
    try {
      final token = await _authToken;
      if (token == null) return false;

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'toggle_wishlist',
          'client_type': _clientType,
          'access_token': token,
          'customization_id': customizationId,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          if (data['is_wishlisted'] == true) {
            if (!wishlistCustomizations.contains(customizationId)) {
              wishlistCustomizations.add(customizationId);
            }
          } else {
            wishlistCustomizations.remove(customizationId);
          }
          return true;
        }
        return false;
      }
      return false;
    } catch (e) {
      Logger.i('Error toggling wishlist customization: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> linkAccount({
    required String targetClientType,
    required String targetAccessToken,
  }) async {
    if (currentUserId == null) return null;
    try {
      final token = await _authToken;
      if (token == null) return null;

      final body = <String, dynamic>{
        'action': 'link_account',
        'client_type': _clientType,
        'access_token': token,
        'target_client_type': targetClientType,
        'target_access_token': targetAccessToken,
      };
      if (targetClientType == 'discord') {
        final profileJson = DiscordKeys.profile.get<String?>(null);
        if (profileJson != null) {
          try {
            final profile = json.decode(profileJson) as Map<String, dynamic>;
            final discordId = profile['id']?.toString();
            if (discordId != null && discordId.isNotEmpty) {
              body['target_discord_id'] = discordId;
              body['target_discord_username'] = profile['username']?.toString();
            }
          } catch (_) {}
        }
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['linked_accounts'] is Map) {
          currentUserLinkedAccounts.value =
              Map<String, dynamic>.from(data['linked_accounts']);
        }
        return data;
      } else {
        final err = json.decode(response.body);
        throw Exception(err['error'] ?? 'Failed to link account');
      }
    } catch (e) {
      Logger.i('Error linking account: $e');
      rethrow;
    }
  }

  Future<bool> unlinkAccount(String serviceToUnlink) async {
    if (currentUserId == null) return false;
    try {
      final token = await _authToken;
      if (token == null) return false;

      final response = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'unlink_account',
          'client_type': _clientType,
          'access_token': token,
          'service_to_unlink': serviceToUnlink,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['linked_accounts'] is Map) {
          currentUserLinkedAccounts.value =
              Map<String, dynamic>.from(data['linked_accounts']);
        }
        return true;
      }
      return false;
    } catch (e) {
      Logger.i('Error unlinking account: $e');
      return false;
    }
  }

  Future<bool> isModerator() async => isModeratorRole(await getUserRole());

  Future<bool> isAdmin() async => isAdminRole(await getUserRole());

  Future<bool> isSuperAdmin() async => isSuperAdminRole(await getUserRole());

  Future<bool> isOwner() async => isOwnerRole(await getUserRole());

  Future<List<Map<String, dynamic>>> getModerationQueue() async {
    if (currentUserId == null) {
      return [];
    }

    final token = await _authToken;
    if (token == null) {
      Logger.i('No auth token available');
      return [];
    }

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/moderation'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'action': 'get_queue',
          'client_type': _clientType,
          'access_token': token,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return List<Map<String, dynamic>>.from(data['comments'] ?? []);
      } else {
        final error = json.decode(response.body);
        Logger.i(
            'Failed to get moderation queue: ${error['error'] ?? 'Unknown error'}');
        return [];
      }
    } catch (e) {
      Logger.i('Error getting moderation queue: $e');
      return [];
    }
  }

  Future<bool> registerFcmToken(String fcmToken) async {
    if (currentUserId == null) return false;

    try {
      String appVersion = 'unknown';
      try {
        final pkg = await PackageInfo.fromPlatform();
        appVersion = pkg.version;
      } catch (_) {}

      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'register_token',
          'client_type': _clientType,
          'user_id': currentUserId,
          'fcm_token': fcmToken,
          'platform': Platform.isAndroid
              ? 'android'
              : Platform.isIOS
                  ? 'ios'
                  : 'other',
          'app_version': appVersion,
        }),
      );

      if (response.statusCode == 200) {
        Logger.i('FCM token registered successfully');
        return true;
      }
      Logger.i('Failed to register FCM token: ${response.body}');
      return false;
    } catch (e) {
      Logger.i('Error registering FCM token: $e');
      return false;
    }
  }

  Future<bool> unregisterFcmToken(String fcmToken) async {
    if (currentUserId == null) return false;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'unregister_token',
          'client_type': _clientType,
          'user_id': currentUserId,
          'fcm_token': fcmToken,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error unregistering FCM token: $e');
      return false;
    }
  }

  Future<Map<String, bool>> getNotificationPreferences() async {
    if (currentUserId == null) return {};

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'get_preferences',
          'client_type': _clientType,
          'user_id': currentUserId,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return Map<String, bool>.from(data['preferences'] ?? {});
      }
      return {};
    } catch (e) {
      Logger.i('Error getting notification preferences: $e');
      return {};
    }
  }

  Future<bool> updateNotificationPreferences(
      Map<String, bool> preferences) async {
    if (currentUserId == null) return false;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'update_preferences',
          'client_type': _clientType,
          'user_id': currentUserId,
          'preferences': preferences,
        }),
      );

      if (response.statusCode == 200) {
        Logger.i('Notification preferences updated');
        return true;
      }
      return false;
    } catch (e) {
      Logger.i('Error updating notification preferences: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchNotificationHistory({
    int page = 1,
    int limit = 30,
    String? type,
    bool unreadOnly = false,
  }) async {
    if (currentUserId == null) {
      return {'notifications': [], 'total': 0, 'unread_count': 0};
    }

    try {
      if (type == 'announcement') {
        // Announcements are app-level notifications stored under 'anymex'
        return await _fetchNotificationHistoryForClient(
          clientType: 'anymex',
          page: page,
          limit: limit,
          type: 'announcement',
          unreadOnly: unreadOnly,
        );
      }

      if (type != null) {
        // Specific category (comment, mention, vote, report, moderation)
        return await _fetchNotificationHistoryForClient(
          clientType: _clientType,
          page: page,
          limit: limit,
          type: type,
          unreadOnly: unreadOnly,
        );
      }

      // 'all' category: fetch both service notifications and anymex announcements
      final results = await Future.wait([
        _fetchNotificationHistoryForClient(
          clientType: _clientType,
          page: page,
          limit: limit,
          unreadOnly: unreadOnly,
        ),
        _fetchNotificationHistoryForClient(
          clientType: 'anymex',
          page: page,
          limit: limit,
          unreadOnly: unreadOnly,
        ),
      ]);

      final clientResult = results[0];
      final anymexResult = results[1];

      final List<dynamic> combinedNotifs = [
        ...clientResult['notifications'] as List? ?? [],
        ...anymexResult['notifications'] as List? ?? [],
      ];

      // Deduplicate by ID
      final seenIds = <dynamic>{};
      final deduped = <dynamic>[];
      for (final item in combinedNotifs) {
        final id = item['id'];
        if (id != null && seenIds.add(id)) {
          deduped.add(item);
        }
      }

      // Sort newest first
      deduped.sort((a, b) {
        final dateA = DateTime.tryParse(a['created_at']?.toString() ?? '') ??
            DateTime(1970);
        final dateB = DateTime.tryParse(b['created_at']?.toString() ?? '') ??
            DateTime(1970);
        return dateB.compareTo(dateA);
      });

      final totalUnread = (clientResult['unread_count'] as int? ?? 0) +
          (anymexResult['unread_count'] as int? ?? 0);
      final totalItems = (clientResult['total'] as int? ?? 0) +
          (anymexResult['total'] as int? ?? 0);

      return {
        'notifications': deduped,
        'total': totalItems,
        'unread_count': totalUnread,
      };
    } catch (e) {
      Logger.i('Error fetching notification history: $e');
      return {'notifications': [], 'total': 0, 'unread_count': 0};
    }
  }

  Future<Map<String, dynamic>> _fetchNotificationHistoryForClient({
    required String clientType,
    int page = 1,
    int limit = 30,
    String? type,
    bool unreadOnly = false,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': 'get_history',
        'client_type': clientType,
        'user_id': currentUserId,
        'page': page,
        'limit': limit,
      };
      if (type != null) body['type'] = type;
      if (unreadOnly) body['unreadOnly'] = true;

      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return {
          'notifications':
              (data['notifications'] as List?)?.map((n) => n).toList() ?? [],
          'total': data['total'] ?? 0,
          'unread_count': data['unread_count'] ?? 0,
        };
      }
      return {'notifications': [], 'total': 0, 'unread_count': 0};
    } catch (e) {
      Logger.i('Error fetching notification history for $clientType: $e');
      return {'notifications': [], 'total': 0, 'unread_count': 0};
    }
  }

  Future<bool> markNotificationRead(int notificationId,
      {String? clientType}) async {
    if (currentUserId == null) return false;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'action': 'mark_read',
          'client_type': clientType ?? _clientType,
          'user_id': currentUserId,
          'notification_id': notificationId,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error marking notification as read: $e');
      return false;
    }
  }

  Future<bool> markAllNotificationsRead({String? type}) async {
    if (currentUserId == null) return false;

    try {
      if (type == 'announcement') {
        final response = await http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'mark_all_read',
            'client_type': 'anymex',
            'user_id': currentUserId,
            'type': 'announcement',
          }),
        );
        return response.statusCode == 200;
      }

      if (type != null) {
        final response = await http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'mark_all_read',
            'client_type': _clientType,
            'user_id': currentUserId,
            'type': type,
          }),
        );
        return response.statusCode == 200;
      }

      final responses = await Future.wait([
        http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'mark_all_read',
            'client_type': _clientType,
            'user_id': currentUserId,
          }),
        ),
        http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'mark_all_read',
            'client_type': 'anymex',
            'user_id': currentUserId,
          }),
        ),
      ]);

      return responses.any((r) => r.statusCode == 200);
    } catch (e) {
      Logger.i('Error marking all notifications as read: $e');
      return false;
    }
  }

  /// Fetches the full announcement (title, markdown content, category,
  /// author, dates) for the announcement bottom sheet.
  Future<Announcement?> fetchAnnouncement(String announcementId) async {
    try {
      final params = <String, String>{};
      if (currentUserId != null) {
        params['user_id'] = currentUserId!;
        params['app_id'] = 'anymex';
      }
      final query = params.isEmpty
          ? ''
          : '?${params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';

      final response = await http.get(
        Uri.parse('$_baseUrl/announcements/$announcementId$query'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final announcement = data['announcement'] as Map<String, dynamic>?;
        if (announcement != null) {
          return Announcement.fromJson(announcement);
        }
      }
      Logger.i(
          'Failed to fetch announcement $announcementId: ${response.statusCode}');
      return null;
    } catch (e) {
      Logger.i('Error fetching announcement: $e');
      return null;
    }
  }

  /// Fire-and-forget read receipt for the announcement (dashboard read stats).
  Future<void> markAnnouncementRead(String announcementId, String appId) async {
    if (currentUserId == null) return;
    try {
      await http.post(
        Uri.parse('$_baseUrl/announcements/$announcementId/read'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_id': currentUserId,
          'app_id': appId,
        }),
      );
    } catch (_) {}
  }

  Future<int> getUnreadNotificationCount() async {
    if (currentUserId == null) return 0;

    try {
      final futures = await Future.wait([
        http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'get_unread_count',
            'client_type': _clientType,
            'user_id': currentUserId,
          }),
        ),
        http.post(
          Uri.parse('$_baseUrl/notifications'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'action': 'get_unread_count',
            'client_type': 'anymex',
            'user_id': currentUserId,
          }),
        ),
      ]);

      int total = 0;
      for (final res in futures) {
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          total += (data['unread_count'] as int? ?? 0);
        }
      }

      unreadNotificationCount.value = total;
      return total;
    } catch (e) {
      Logger.i('Error getting unread count: $e');
      return 0;
    }
  }

  Future<void> refreshUnreadCount() async {
    if (currentUserId == null) {
      unreadNotificationCount.value = 0;
      return;
    }
    final count = await getUnreadNotificationCount();
    unreadNotificationCount.value = count;
  }
}
