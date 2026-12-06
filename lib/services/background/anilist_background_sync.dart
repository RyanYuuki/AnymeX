import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Locale;

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/l10n/app_localizations.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/media_details_page.dart';
import 'package:anymex/screens/notifications/notification_screen.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const String kAnilistPollTask = 'anymex_anilist_poll';

const _kToken = 'al_bg_token';
const _kSettings = 'al_bg_settings';
const _kLastSeen = 'al_bg_last_seen';
const _kLock = 'al_bg_poll_lock';

const int kAnilistAlarmId = 7421;

const String kUseAlarmKey = 'anilist_use_alarm_manager';
const String kAlarmIntervalKey = 'anilist_alarm_interval_minutes';
const String kSeparateNotificationsKey = 'anilist_separate_notifications';
const int kDefaultAlarmInterval = 5;

class _Store {
  const _Store();

  Future<SharedPreferences> get _prefs async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return p;
  }

  Future<String?> read({required String key}) async =>
      (await _prefs).getString(key);

  Future<void> write({required String key, required String value}) async {
    await (await _prefs).setString(key, value);
  }

  Future<void> delete({required String key}) async {
    await (await _prefs).remove(key);
  }
}

const _Store _store = _Store();

@pragma('vm:entry-point')
void anilistCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await AnilistBackgroundSync._runPoll();
    } catch (e) {
      debugPrint('AniList background poll failed: $e');
    }
    return true;
  });
}

@pragma('vm:entry-point')
Future<void> anilistAlarmCallback() async {
  try {
    await AnilistBackgroundSync._runPoll();
  } catch (e) {
    debugPrint('AniList alarm poll failed: $e');
  }
  try {
    await AnilistBackgroundSync._rescheduleAlarmFromStore();
  } catch (e) {
    debugPrint('AniList alarm reschedule failed: $e');
  }
}

class AnilistBackgroundSync {
  AnilistBackgroundSync._();

  static String? _pendingPayload;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<void> init() async {
    if (!supported) return;
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_anymex'),
        ),
        onDidReceiveNotificationResponse: (resp) {
          _handleNotificationPayload(resp.payload);
        },
      );
      final launchDetails = await plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        _pendingPayload = launchDetails?.notificationResponse?.payload;
      }
    } catch (e) {
      debugPrint('Notification tap init failed: $e');
    }
    try {
      await Workmanager().initialize(anilistCallbackDispatcher);
    } catch (e) {
      debugPrint('Workmanager init failed: $e');
    }
    try {
      await AndroidAlarmManager.initialize();
    } catch (e) {
      debugPrint('AlarmManager init failed: $e');
    }
  }

  static bool get useAlarm =>
      supported && KvHelper.get<bool>(kUseAlarmKey, defaultVal: false);

  static bool get separateNotifications =>
      KvHelper.get<bool>(kSeparateNotificationsKey, defaultVal: true);

  static int get alarmInterval =>
      KvHelper.get<int>(kAlarmIntervalKey, defaultVal: kDefaultAlarmInterval);

  static int get effectiveIntervalMinutes => useAlarm
      ? alarmInterval
      : KvHelper.get<int>('anilist_polling_interval_minutes',
          defaultVal: 30);

  static Future<void> schedule({required int intervalMinutes}) async {
    if (!supported) return;
    try {
      final token = AuthKeys.authToken.get<String?>();
      if (token == null || token.isEmpty) {
        await cancel();
        return;
      }
      await _store.write(key: _kToken, value: token);
      await syncSettings();

      await Workmanager().cancelByUniqueName(kAnilistPollTask);
      if (useAlarm) {
        await _scheduleAlarm(alarmInterval);
      } else {
        await AndroidAlarmManager.cancel(kAnilistAlarmId);
        await Workmanager().registerPeriodicTask(
          kAnilistPollTask,
          kAnilistPollTask,
          frequency: Duration(minutes: max(15, intervalMinutes)),
          constraints: Constraints(networkType: NetworkType.connected),
        );
      }
    } catch (e) {
      debugPrint('Failed to schedule AniList background poll: $e');
    }
  }

  static Future<void> cancel() async {
    if (!supported) return;
    try {
      await Workmanager().cancelByUniqueName(kAnilistPollTask);
      await AndroidAlarmManager.cancel(kAnilistAlarmId);
      await _store.delete(key: _kToken);
      await _store.delete(key: _kSettings);
    } catch (e) {
      debugPrint('Failed to cancel AniList background poll: $e');
    }
  }

  static Future<void> syncSettings() async {
    if (!supported) return;
    try {
      await _store.write(
        key: _kSettings,
        value: jsonEncode({
          'enabled': KvHelper.get<bool>('anilist_notifications_enabled',
              defaultVal: true),
          'airing':
              KvHelper.get<bool>('anilist_notif_airing', defaultVal: true),
          'social':
              KvHelper.get<bool>('anilist_notif_social', defaultVal: true),
          'activity':
              KvHelper.get<bool>('anilist_notif_activity', defaultVal: true),
          'lang': General.appLanguageCode.get<String>('en'),
          'country': General.appCountryCode.get<String>('US'),
          'useAlarm': useAlarm,
          'alarmInterval': alarmInterval,
          'separate': separateNotifications,
        }),
      );
    } catch (e) {
      debugPrint('Failed to sync AniList notification settings: $e');
    }
  }

  static Future<int> getLastSeen() async {
    if (!supported) return 0;
    try {
      return int.tryParse(await _store.read(key: _kLastSeen) ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setLastSeen(int timestamp) async {
    if (!supported) return;
    try {
      await _store.write(key: _kLastSeen, value: '$timestamp');
    } catch (_) {}
  }

  static const String _query = r'''
    query ($page: Int, $perPage: Int, $resetCount: Boolean, $typeIn: [NotificationType]) {
      Viewer {
        unreadNotificationCount
      }
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          perPage
          currentPage
          lastPage
          hasNextPage
        }
        notifications(resetNotificationCount: $resetCount, type_in: $typeIn) {
          ... on AiringNotification {
            id
            type
            animeId
            episode
            contexts
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on FollowingNotification {
            id
            type
            userId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityLikeNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplyNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityMentionNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityMessageNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplySubscribedNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplyLikeNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentMentionNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentReplyNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentSubscribedNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentLikeNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadLikeNotification {
            id
            type
            userId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on RelatedMediaAdditionNotification {
            id
            type
            mediaId
            context
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaDataChangeNotification {
            id
            type
            mediaId
            context
            reason
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaMergeNotification {
            id
            type
            mediaId
            deletedMediaTitles
            context
            reason
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaDeletionNotification {
            id
            type
            deletedMediaTitle
            context
            reason
            createdAt
          }
        }
      }
    }
    ''';

  static Future<void> _scheduleAlarm(int minutes) async {
    await AndroidAlarmManager.oneShot(
      Duration(minutes: max(1, minutes)),
      kAnilistAlarmId,
      anilistAlarmCallback,
      exact: true,
      wakeup: true,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
  }

  static Future<void> _rescheduleAlarmFromStore() async {
    final token = await _store.read(key: _kToken);
    if (token == null || token.isEmpty) return;
    final settings = jsonDecode(await _store.read(key: _kSettings) ?? '{}')
        as Map<String, dynamic>;
    if (settings['enabled'] == false || settings['useAlarm'] != true) return;
    final mins = (settings['alarmInterval'] as int?) ?? kDefaultAlarmInterval;
    await _scheduleAlarm(mins);
  }

  static AppLocalizations _l10nFrom(Map<String, dynamic> settings) {
    final lang = settings['lang'] as String? ?? 'en';
    final country = settings['country'] as String?;
    try {
      return lookupAppLocalizations(
          Locale(lang, country == null || country.isEmpty ? null : country));
    } catch (_) {
      return lookupAppLocalizations(const Locale('en'));
    }
  }

  static Future<bool> _acquireLock() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final held = int.tryParse(await _store.read(key: _kLock) ?? '') ?? 0;
    if (now - held < 20000) return false;
    await _store.write(key: _kLock, value: '$now');
    return true;
  }

  static Future<void> _runPoll() async {
    if (!await _acquireLock()) return;
    final token = await _store.read(key: _kToken);
    if (token == null || token.isEmpty) return;

    final settings = jsonDecode(await _store.read(key: _kSettings) ?? '{}')
        as Map<String, dynamic>;
    if (settings['enabled'] == false) return;
    final l10n = _l10nFrom(settings);
    final allowAiring = settings['airing'] != false;
    final allowSocial = settings['social'] != false;
    final allowActivity = settings['activity'] != false;

    final res = await http.post(
      Uri.parse('https://graphql.anilist.co'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'query': _query,
        'variables': {'page': 1, 'perPage': 30, 'resetCount': false},
      }),
    );
    if (res.statusCode != 200) return;

    final raw = jsonDecode(res.body)['data']?['Page']?['notifications'];
    if (raw is! List) return;
    final items = raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => e['createdAt'] is int)
        .toList();
    if (items.isEmpty) return;

    final newest = items.map((e) => e['createdAt'] as int).reduce(max);
    final lastSeen = await getLastSeen();
    if (lastSeen == 0) {
      await setLastSeen(newest);
      return;
    }

    final fresh = items.where((e) => (e['createdAt'] as int) > lastSeen);
    final eligible = fresh.where((e) {
      final type = (e['type'] as String?) ?? '';
      if (type.contains('AIRING')) return allowAiring;
      if (type.contains('FOLLOWING')) return allowSocial;
      if (type.contains('ACTIVITY') || type.contains('THREAD')) {
        return allowActivity;
      }
      return true;
    }).toList();

    if (fresh.isNotEmpty) {
      await setLastSeen(fresh.map((e) => e['createdAt'] as int).reduce(max));
    }
    if (eligible.isEmpty) return;

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_anymex'),
    ));
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(AndroidNotificationChannel(
      'anilist_airing',
      l10n.airingAnime,
      importance: Importance.high,
    ));
    await android?.createNotificationChannel(AndroidNotificationChannel(
      'anilist_social',
      l10n.socialAndActivity,
      importance: Importance.defaultImportance,
    ));

    final separate = settings['separate'] != false;
    if (separate || eligible.length <= 3) {
      for (final item in eligible) {
        await _show(plugin, l10n, item);
      }
    } else {
      final summary = eligible.take(3).map((e) => '• ${_body(l10n, e)}').join('\n');
      await plugin.show(
        999001,
        l10n.newAnilistUpdates(eligible.length.toString()),
        l10n.nMore(summary, (eligible.length - 3).toString()),
        _details(l10n, 'anilist_social'),
        payload: jsonEncode({'source': 'anilist', 'kind': 'digest'}),
      );
    }
  }

  static NotificationDetails _details(AppLocalizations l10n, String channel) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          channel == 'anilist_airing' ? l10n.airingAnime : l10n.socialAndActivity,
          importance: channel == 'anilist_airing'
              ? Importance.high
              : Importance.defaultImportance,
          priority:
              channel == 'anilist_airing' ? Priority.high : Priority.defaultPriority,
          icon: '@drawable/ic_stat_anymex',
        ),
      );

  static String? _mediaTitle(Map<String, dynamic> n) {
    final t = (n['media'] as Map?)?['title'] as Map?;
    return (t?['userPreferred'] ?? t?['english'] ?? t?['romaji']) as String?;
  }

  static String _body(AppLocalizations l10n, Map<String, dynamic> n) {
    final type = (n['type'] as String?) ?? '';
    final user = (n['user'] as Map?)?['name'] as String?;
    if (type.contains('AIRING')) {
      final episode = n['episode'];
      final title = _mediaTitle(n);
      if (episode != null && title != null) {
        return l10n.notifEpisodeAired(episode.toString(), title);
      }
      final contexts = n['contexts'];
      if (contexts is List && contexts.isNotEmpty) return contexts.join('');
      return l10n.notifNewEpisodeAired;
    }
    final ctx = n['context'] as String?;
    if (ctx != null && ctx.isNotEmpty) {
      return user != null && !ctx.startsWith(user) ? '$user $ctx' : ctx;
    }
    final who = user ?? l10n.someone;
    if (type.contains('FOLLOWING')) return l10n.notifFollowedYou(who);
    if (type.contains('LIKE')) return l10n.notifLikedActivity(who);
    if (type.contains('REPLY')) return l10n.notifRepliedActivity(who);
    if (type.contains('MENTION')) return l10n.notifMentionedYou(who);
    if (type.contains('MESSAGE')) return l10n.notifSentMessage(who);
    return l10n.notifNewUpdate;
  }

  static void consumePendingNotification() {
    final payload = _pendingPayload;
    if (payload == null) return;
    _pendingPayload = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleNotificationPayload(payload);
    });
  }

  static void _handleNotificationPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      if (data['source'] != 'anilist') return;
      if (Get.context == null) {
        _pendingPayload = payload;
        return;
      }
      final mediaId = data['media_id'];
      final userId = data['user_id'];
      if (mediaId != null) {
        navigate(() => MediaDetailsPage(
              media: Media(
                id: mediaId.toString(),
                title: 'Anime',
                poster: '',
                serviceType: ServicesType.anilist,
              ),
              tag: 'notif_$mediaId',
            ));
      } else if (userId != null) {
        final parsedUserId =
            userId is int ? userId : int.tryParse(userId.toString());
        if (parsedUserId != null) {
          navigate(() => UserProfilePage(userId: parsedUserId));
          return;
        }
        navigate(() => const NotificationScreen());
      } else {
        navigate(() => const NotificationScreen());
      }
    } catch (e) {
      debugPrint('Failed to handle notification payload: $e');
    }
  }

  static Future<void> _show(FlutterLocalNotificationsPlugin plugin,
      AppLocalizations l10n, Map<String, dynamic> n) async {
    final type = (n['type'] as String?) ?? '';
    final airing = type.contains('AIRING');
    final title = airing
        ? (_mediaTitle(n) ?? l10n.notifAnimeAiring)
        : ((n['user'] as Map?)?['name'] as String? ?? l10n.notifSocialAlert);
    await plugin.show(
      (n['id'] as int?) ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      _body(l10n, n),
      _details(l10n, airing ? 'anilist_airing' : 'anilist_social'),
      payload: jsonEncode({
        'source': 'anilist',
        'kind': airing
            ? 'airing'
            : (type.contains('FOLLOWING') ? 'social' : 'activity'),
        'media_id': n['animeId'],
        'user_id': n['userId'],
        'activity_id': n['activityId'],
      }),
    );
  }
}
