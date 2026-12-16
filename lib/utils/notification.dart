import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/media_details_page.dart';
import 'package:anymex/screens/anime/widgets/comments/media_comments_page.dart';
import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/screens/notifications/announcement_sheet.dart';
import 'package:anymex/screens/notifications/notification_screen.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/deeplink.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/notification_image_helper.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/l10n_extension.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  final data = message.data;
  final title =
      data['title'] as String? ?? Get.context?.l10n.notificationLabel ?? 'Notification';
  final body = data['body'] as String? ?? '';
  final actorAvatar = data['actor_avatar'] as String?;
  final channelId = data['channel_id'] as String? ?? 'comments';

  final localNotifications = FlutterLocalNotificationsPlugin();

  const androidSettings =
      AndroidInitializationSettings('@drawable/ic_stat_anymex');
  const iosSettings = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );
  const settings = InitializationSettings(
    android: androidSettings,
    iOS: iosSettings,
  );
  await localNotifications.initialize(settings);

  ByteArrayAndroidBitmap? avatarBitmap;
  if (actorAvatar != null && actorAvatar.isNotEmpty) {
    try {
      final httpClient = HttpClient();
      final request = await httpClient.getUrl(Uri.parse(actorAvatar));
      final response = await request.close();
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
      }
      final uint8list = Uint8List.fromList(bytes);
      httpClient.close();
      avatarBitmap = ByteArrayAndroidBitmap(uint8list);
    } catch (_) {}
  }

  final androidDetails = AndroidNotificationDetails(
    channelId,
    _getChannelName(channelId),
    importance: _getChannelImportance(channelId),
    priority: Priority.high,
    icon: '@drawable/ic_stat_anymex',
    largeIcon: avatarBitmap,
    playSound: true,
    enableVibration: true,
  );

  await localNotifications.show(
    message.hashCode,
    title,
    body,
    NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    ),
    payload: jsonEncode(data),
  );
}

String _getChannelName(String channelId) {
  switch (channelId) {
    case 'votes':
      return 'Votes';
    case 'moderation':
      return 'Moderation';
    case 'reports':
      return Get.context?.l10n.reportsLabel ?? 'Reports';
    case 'announcements':
      return 'Announcements';
    case 'mentions':
      return 'Mentions';
    case 'anilist_airing':
      return Get.context?.l10n.airingAnime ?? 'Airing Anime';
    case 'anilist_social':
      return Get.context?.l10n.socialAndActivity ?? 'Social & Activity';
    case 'downloads':
      return 'Downloads';
    case 'media_updates':
      return 'New episodes & chapters';
    default:
      return 'Comments';
  }
}

Importance _getChannelImportance(String channelId) {
  switch (channelId) {
    case 'comments':
    case 'moderation':
    case 'announcements':
    case 'mentions':
    case 'anilist_airing':
      return Importance.high;
    default:
      return Importance.defaultImportance;
  }
}

class NotificationService extends GetxController {
  static NotificationService get instance => Get.find<NotificationService>();

  FirebaseMessaging? _firebaseMessaging;
  FlutterLocalNotificationsPlugin? _localNotifications;

  final RxnString fcmToken = RxnString(null);
  final RxBool notificationsEnabled = true.obs;

  VoidCallback? onNotificationTap;

  @override
  void onInit() {
    super.onInit();
    _init();
  }

  Future<void> _init() async {
    try {
      if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) {
        return;
      }
      if (Firebase.apps.isEmpty) {
        Logger.i('NotificationService: Firebase not initialized, skipping');
        return;
      }

      _firebaseMessaging = FirebaseMessaging.instance;
      _localNotifications = FlutterLocalNotificationsPlugin();

      await _setupLocalNotifications();
      await _setupFirebaseMessaging();
      await _requestPermission();
    } catch (e) {
      Logger.e('NotificationService init error: $e');
    }
  }

  Future<void> _setupLocalNotifications() async {
    final local = _localNotifications;
    if (local == null) return;

    const androidSettings =
        AndroidInitializationSettings('@drawable/ic_stat_anymex');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await local.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    final launchDetails = await local.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true &&
        launchDetails?.notificationResponse != null) {
      _onNotificationTapped(launchDetails!.notificationResponse!);
    }

    if (Platform.isAndroid) {
      final androidPlugin = local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin == null) return;

      final l10n = Get.context?.l10n;
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'comments',
        'Comments',
        description: l10n?.newCommentsRepliesAndEdits ??
            'New comments, replies, and edits',
        importance: Importance.high,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'votes',
        'Votes',
        description: l10n?.upvotesAndDownvotesOnYourComments ??
            'Upvotes and downvotes on your comments',
        importance: Importance.defaultImportance,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'moderation',
        'Moderation',
        description: l10n?.warningsMutesBansAndModerationActions ??
            'Warnings, mutes, bans, and moderation actions',
        importance: Importance.high,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'reports',
        l10n?.reportsLabel ?? 'Reports',
        description: l10n?.reportFiledResolvedDismissed ??
            'Report filed, resolved, or dismissed',
        importance: Importance.defaultImportance,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'announcements',
        'Announcements',
        description: l10n?.officialAnnouncements ?? 'Official announcements',
        importance: Importance.high,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'mentions',
        'Mentions',
        description: l10n?.whenSomeoneMentionsYouInA ??
            'When someone mentions you in a comment',
        importance: Importance.high,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'anilist_airing',
        l10n?.airingAnime ?? 'Airing Anime',
        description: l10n?.notificationsForNewAnimeEpisodeReleases ??
            'Notifications for new anime episode releases',
        importance: Importance.high,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'anilist_social',
        l10n?.socialAndActivity ?? 'Social & Activity',
        description: l10n?.notificationsForFollowsMentionsAndLikes ??
            'Notifications for follows, mentions, and likes',
        importance: Importance.defaultImportance,
      ));
      await androidPlugin
          .createNotificationChannel(AndroidNotificationChannel(
        'downloads',
        'Downloads',
        description: l10n?.notificationsForCompletedEpisodeAndChapter ??
            'Notifications for completed episode and chapter downloads',
        importance: Importance.defaultImportance,
      ));
    }
  }

  Future<void> _setupFirebaseMessaging() async {
    final fm = _firebaseMessaging;
    if (fm == null) return;

    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);

    try {
      final initialMessage = await fm.getInitialMessage();
      if (initialMessage != null) {
        _handleMessageOpenedApp(initialMessage);
      }
    } catch (e) {
      Logger.e('Error getting initial message: $e');
    }

    fm.onTokenRefresh.listen((newToken) {
      Logger.i('FCM token refreshed');
      fcmToken.value = newToken;
      _registerTokenWithBackend(newToken);
    });
  }

  Future<void> _requestPermission() async {
    final fm = _firebaseMessaging;
    if (fm == null) return;

    try {
      final settings = await fm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized;
      final provisional =
          settings.authorizationStatus == AuthorizationStatus.provisional;
      notificationsEnabled.value = authorized || provisional;

      if (notificationsEnabled.value) {
        final token = await fm.getToken();
        if (token != null) {
          fcmToken.value = token;
          Logger.i('FCM token obtained: ${token.substring(0, 20)}...');
          _registerTokenWithBackend(token);
        }
      }
    } catch (e) {
      Logger.e('Error requesting notification permission: $e');
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    // Foreground visuals are owned by the in-app top banner (FcmService).
    // Posting a system notification here as well would show every push
    // twice (banner + heads-up). Background/killed pushes still arrive
    // through the OS tray via the `notification` payload in the message.
    refreshUnreadCount();
  }

  /// Entry point for in-app banner taps and FCM opened-app events.
  void navigateFromPush(Map<String, dynamic> data) {
    onNotificationTap?.call();
    _navigateFromNotification(data);
  }

  void _handleMessageOpenedApp(RemoteMessage message) {
    Logger.i('Notification tapped: ${message.data}');
    onNotificationTap?.call();
    final data = Map<String, dynamic>.from(message.data);
    if (!data.containsKey('url') && message.notification?.android?.link != null) {
      data['url'] = message.notification!.android!.link;
    }
    _navigateFromNotification(data);
  }

  ServicesType? _serviceTypeFromClientType(String clientType) {
    switch (clientType.toLowerCase()) {
      case 'anilist':
        return ServicesType.anilist;
      case 'mal':
      case 'myanimelist':
        return ServicesType.mal;
      case 'simkl':
        return ServicesType.simkl;
      default:
        return null;
    }
  }

  bool _ensureNavReadyOrRetry(Map<String, dynamic> data, int attempts) {
    if (Get.isRegistered<ServiceHandler>() && Get.context != null) {
      return true;
    }
    if (attempts >= 300) {
      Logger.i('Notification nav timed out after 60s');
      return false;
    }
    Future.delayed(const Duration(milliseconds: 200), () {
      _navigateFromNotification(data, attempts: attempts + 1);
    });
    return false;
  }

  void _openMediaUpdateNotification(Map<String, dynamic> data, int attempts) {
    if (!_ensureNavReadyOrRetry(data, attempts)) return;
    final serviceTypeStr = data['serviceType']?.toString() ?? 'extensions';
    final mediaTypeStr = data['mediaType']?.toString() ?? 'anime';
    final mediaId = data['mediaId']?.toString() ?? data['media_id']?.toString() ?? '';
    // final mediaUrl = data['mediaUrl']?.toString() ?? '';
    final title = data['title']?.toString() ?? '';
    final cover = data['cover']?.toString() ?? '';
    final sourceId = data['sourceId']?.toString() ?? '';

    final isManga = mediaTypeStr == 'manga' || mediaTypeStr == 'novel';
    final itemType = mediaTypeStr == 'manga'
        ? ItemType.manga
        : mediaTypeStr == 'novel'
            ? ItemType.novel
            : ItemType.anime;

    ServicesType serviceType = ServicesType.extensions;
    if (serviceTypeStr == 'anilist') serviceType = ServicesType.anilist;
    if (serviceTypeStr == 'mal') serviceType = ServicesType.mal;
    if (serviceTypeStr == 'simkl') serviceType = ServicesType.simkl;

    final media = Media(
      id: mediaId,
      title: title,
      poster: cover,
      serviceType: serviceType,
      mediaType: isManga ? ItemType.manga : ItemType.anime,
    );

    Source? source;
    if (serviceType == ServicesType.extensions && sourceId.isNotEmpty) {
      try {
        if (Get.isRegistered<SourceController>()) {
          source = Get.find<SourceController>().findSourceById(sourceId, itemType);
        }
      } catch (_) {}
    }

    navigate(() => MediaDetailsPage(
          media: media,
          tag: 'media_update_$mediaId',
          source: source,
        ));
  }

  void _navigateFromNotification(Map<String, dynamic> data,
      {int attempts = 0}) {
    final rawUrl = data['url']?.toString() ??
        data['link']?.toString() ??
        data['deeplink']?.toString() ??
        data['uri']?.toString();
    final clickAction = data['click_action']?.toString();
    final effectiveUrl = (rawUrl != null && rawUrl.trim().isNotEmpty)
        ? rawUrl.trim()
        : (clickAction != null &&
                clickAction.isNotEmpty &&
                clickAction != 'FLUTTER_NOTIFICATION_CLICK')
            ? clickAction.trim()
            : null;

    if (effectiveUrl != null && effectiveUrl.isNotEmpty) {
      Deeplink.openUrlOrDeepLink(effectiveUrl);
      return;
    }

    if (data['source'] == 'anilist') {
      if (!_ensureNavReadyOrRetry(data, attempts)) return;

      final mediaId = data['media_id']?.toString();
      final isManga = data['is_manga'] == true ||
          data['media_type']?.toString().toLowerCase() == 'manga';
      if (mediaId != null && mediaId.isNotEmpty) {
        final media = Media(
          id: mediaId,
          serviceType: ServicesType.anilist,
          mediaType: isManga ? ItemType.manga : ItemType.anime,
        );
        navigate(() => MediaDetailsPage(
              media: media,
              tag: 'notification_$mediaId',
            ));
        return;
      }
      final rawUserId = data['user_id'];
      final parsedUserId = rawUserId is int
          ? rawUserId
          : int.tryParse(rawUserId?.toString() ?? '');
      if (parsedUserId != null) {
        navigate(() => UserProfilePage(userId: parsedUserId));
        return;
      }
      navigate(() => const NotificationScreen());
      return;
    }

    if (data['type'] == 'download_complete') {
      navigate(() => const DownloadScreen());
      return;
    }

    if (data['type'] == 'media_update') {
      _openMediaUpdateNotification(data, attempts);
      return;
    }

    // Announcements open their dedicated bottom sheet (full info + markdown),
    // NOT the comment/media navigation flow.
    final notificationType = data['type']?.toString();
    final announcementId = data['announcement_id']?.toString() ?? '';
    if (notificationType == 'announcement_published' ||
        announcementId.isNotEmpty) {
      _openAnnouncementSheet(data, attempts: attempts);
      return;
    }

    final mediaId = data['media_id']?.toString();
    final mediaType = data['media_type']?.toString();
    final commentId = data['comment_id']?.toString();
    final clientType = data['client_type']?.toString() ?? 'anilist';

    if (mediaId == null || mediaId.isEmpty || mediaType == null) {
      final clickAction = data['click_action'] as String?;
      if (clickAction != null &&
          clickAction.isNotEmpty &&
          clickAction.startsWith('anymex://')) {
        Logger.i('Navigating via click_action (fallback): $clickAction');
      }
      Logger.i('Notification has no navigable media info');
      return;
    }

    if (!_ensureNavReadyOrRetry(data, attempts)) return;

    final type = mediaType.toLowerCase();
    final isManga = type == 'manga' || type == 'novel';
    final handler = Get.find<ServiceHandler>();

    final serviceType =
        _serviceTypeFromClientType(clientType) ?? handler.serviceType.value;

    if (handler.serviceType.value != serviceType) {
      handler.changeService(serviceType);
    }

    final media = Media(
      id: mediaId,
      serviceType: serviceType,
      mediaType: isManga ? ItemType.manga : ItemType.anime,
    );

    Logger.i(
        'Navigating to comments page for media: $mediaId ($type) on $serviceType');

    // Open the standalone comments page directly. The details page's comments
    // tab auto-pushes this exact page, so going straight here skips a full
    // details-page load. Reply targets are handled inside CommentSection,
    // which opens the replies sheet for the target thread.
    navigate(() => MediaCommentsPage(
          media: media,
          scrollToCommentId: commentId,
        ));
  }

  void _openAnnouncementSheet(Map<String, dynamic> data, {int attempts = 0}) {
    final context = Get.context;
    if (context == null) {
      if (attempts >= 150) {
        Logger.i('Announcement sheet nav timed out: no navigator context');
        return;
      }
      Future.delayed(const Duration(milliseconds: 200), () {
        _openAnnouncementSheet(data, attempts: attempts + 1);
      });
      return;
    }

    final announcementId = data['announcement_id']?.toString() ?? '';
    Logger.i('Opening announcement sheet: id=$announcementId (from push tap)');

    AnnouncementSheet.show(
      context,
      announcementId: announcementId,
      fallbackTitle: data['title']?.toString(),
      fallbackBody: data['body']?.toString(),
    );
  }

  Future<void> refreshUnreadCount() async {
    try {
      if (Get.isRegistered<CommentumService>()) {
        final service = Get.find<CommentumService>();
        await service.getUnreadNotificationCount();
        Logger.i('Unread notification count refreshed');
      }
    } catch (e) {
      Logger.i('Error refreshing unread count: $e');
    }
  }

  Future<void> _registerTokenWithBackend(String token) async {
    try {
      if (Get.isRegistered<CommentumService>()) {
        final service = Get.find<CommentumService>();
        await service.registerFcmToken(token);
        Logger.i('FCM token registered with backend');
      } else {
        Logger.i(
            'CommentumService not yet registered, token will be registered later');
      }
    } catch (e) {
      Logger.e('Failed to register FCM token: $e');
    }
  }

  String? getToken() => fcmToken.value;

  Future<bool> registerToken({
    required String token,
    required String clientType,
    required String userId,
  }) async {
    try {
      Logger.i('FCM token registered for user $userId ($clientType)');
      return true;
    } catch (e) {
      Logger.e('Failed to register token: $e');
      return false;
    }
  }

  Future<bool> unregisterToken({
    required String token,
    required String clientType,
    required String userId,
  }) async {
    try {
      Logger.i('FCM token unregistered for user $userId');
      return true;
    } catch (e) {
      Logger.e('Failed to unregister token: $e');
      return false;
    }
  }

  Future<void> showMediaUpdateNotification({
    required String title,
    required String body,
    required Map<String, dynamic> payload,
  }) async {
    await showRichNotification(
      title: title,
      body: body,
      imageUrl: payload['cover']?.toString(),
      channelId: 'media_updates',
      payload: jsonEncode(payload),
      isLargePicture: true,
    );
  }

  Future<void> showRichNotification({
    required String title,
    required String body,
    String? imageUrl,
    String channelId = 'anilist_airing',
    String? payload,
    int? id,
    bool isLargePicture = false,
  }) async {
    final local = _localNotifications;
    if (local == null) return;

    final imagePath =
        await NotificationImageHelper.getCachedImagePath(imageUrl);

    StyleInformation? styleInfo;
    FilePathAndroidBitmap? largeIconBitmap;

    if (imagePath != null && imagePath.isNotEmpty) {
      largeIconBitmap = FilePathAndroidBitmap(imagePath);
      if (isLargePicture) {
        styleInfo = BigPictureStyleInformation(
          largeIconBitmap,
          largeIcon: largeIconBitmap,
          contentTitle: title,
          summaryText: body,
        );
      } else {
        styleInfo = BigTextStyleInformation(
          body,
          contentTitle: title,
        );
      }
    } else {
      styleInfo = BigTextStyleInformation(
        body,
        contentTitle: title,
      );
    }

    final androidDetails = AndroidNotificationDetails(
      channelId,
      _getChannelName(channelId),
      importance: _getChannelImportance(channelId),
      priority: channelId == 'anilist_airing'
          ? Priority.high
          : Priority.defaultPriority,
      icon: '@drawable/ic_stat_anymex',
      largeIcon: largeIconBitmap,
      styleInformation: styleInfo,
      playSound: true,
      enableVibration: true,
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      attachments: imagePath != null
          ? [DarwinNotificationAttachment(imagePath)]
          : null,
    );

    final notificationId =
        id ?? (DateTime.now().millisecondsSinceEpoch.remainder(100000));

    await local.show(
      notificationId,
      title,
      body,
      NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: payload,
    );
  }

  void _onNotificationTapped(NotificationResponse response) {
    Logger.i('Local notification tapped: ${response.payload}');
    onNotificationTap?.call();
    if (response.payload != null) {
      try {
        final data = jsonDecode(response.payload!) as Map<String, dynamic>;
        _navigateFromNotification(data);
      } catch (e) {
        Logger.e('Error parsing notification payload: $e');
      }
    }
  }
}
