import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/database/isar_models/custom_list.dart';
import 'package:anymex/database/isar_models/daily_activity.dart';
import 'package:anymex/database/isar_models/key_value.dart';
import 'package:anymex/database/isar_models/media_stats.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/database/database.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    hide isar;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const String kMediaUpdatePollTask = 'anymex_media_update_poll';
const int kMediaUpdateAlarmId = 7422;

const String kMediaUseAlarmKey = 'media_updates_use_alarm';
const String kMediaAlarmIntervalKey = 'media_updates_alarm_interval_hours';
const int kDefaultMediaAlarmIntervalHours = 12;

const _kSubs = 'mu_bg_subs';
const _kSettings = 'mu_bg_settings';
const _kLock = 'mu_bg_lock';

class _Store {
  const _Store();

  Future<SharedPreferences> get _prefs async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return p;
  }

  Future<String?> read(String key) async => (await _prefs).getString(key);

  Future<void> write(String key, String value) async {
    await (await _prefs).setString(key, value);
  }

  Future<void> delete(String key) async {
    await (await _prefs).remove(key);
  }
}

const _store = _Store();

@pragma('vm:entry-point')
void mediaUpdateCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await MediaUpdateBackgroundSync._runCheck();
    } catch (e) {
      debugPrint('Media update background check failed: $e');
    }
    return true;
  });
}

@pragma('vm:entry-point')
Future<void> mediaUpdateAlarmCallback() async {
  try {
    await MediaUpdateBackgroundSync._runCheck();
  } catch (e) {
    debugPrint('Media update alarm check failed: $e');
  }
  try {
    await MediaUpdateBackgroundSync._rescheduleAlarmFromStore();
  } catch (e) {
    debugPrint('Media update alarm reschedule failed: $e');
  }
}

class MediaUpdateBackgroundSync {
  MediaUpdateBackgroundSync._();

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<void> init() async {
    if (!supported) return;
    try {
      await Workmanager().initialize(mediaUpdateCallbackDispatcher);
    } catch (e) {
      debugPrint('Workmanager init (media updates) failed: $e');
    }
    try {
      await AndroidAlarmManager.initialize();
    } catch (e) {
      debugPrint('AlarmManager init (media updates) failed: $e');
    }
  }

  static bool get useAlarm =>
      supported && KvHelper.get<bool>(kMediaUseAlarmKey, defaultVal: false);

  static int get alarmIntervalHours =>
      KvHelper.get<int>(kMediaAlarmIntervalKey,
          defaultVal: kDefaultMediaAlarmIntervalHours);

  static Future<void> syncSnapshot({
    required List<Map<String, dynamic>> subscriptions,
    required Map<String, dynamic> settings,
  }) async {
    if (!supported) return;
    try {
      await _store.write(_kSubs, jsonEncode(subscriptions));
      await _store.write(_kSettings, jsonEncode(settings));
    } catch (e) {
      debugPrint('Failed to sync media update snapshot: $e');
    }
  }

  static Future<List<Map<String, dynamic>>?> readSubscriptionsSnapshot() async {
    if (!supported) return null;
    try {
      final raw = await _store.read(_kSubs);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> readSettingsSnapshot() async {
    if (!supported) return null;
    try {
      final raw = await _store.read(_kSettings);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> schedule({required int intervalHours}) async {
    if (!supported) return;
    try {
      final subs = await readSubscriptionsSnapshot() ?? const [];
      final hasEnabled = subs.any((e) => e['enabled'] == true);
      if (!hasEnabled) {
        await cancel();
        return;
      }

      await Workmanager().cancelByUniqueName(kMediaUpdatePollTask);
      if (useAlarm) {
        await _scheduleAlarm(intervalHours);
      } else {
        await AndroidAlarmManager.cancel(kMediaUpdateAlarmId);
        // Workmanager minimum periodic interval is 15 minutes.
        final minutes = (intervalHours <= 0 ? 12 : intervalHours) * 60;
        await Workmanager().registerPeriodicTask(
          kMediaUpdatePollTask,
          kMediaUpdatePollTask,
          frequency: Duration(minutes: minutes < 15 ? 15 : minutes),
          constraints: Constraints(networkType: NetworkType.connected),
        );
      }
    } catch (e) {
      debugPrint('Failed to schedule media update background check: $e');
    }
  }

  static Future<void> cancel() async {
    if (!supported) return;
    try {
      await Workmanager().cancelByUniqueName(kMediaUpdatePollTask);
      await AndroidAlarmManager.cancel(kMediaUpdateAlarmId);
    } catch (e) {
      debugPrint('Failed to cancel media update background check: $e');
    }
  }

  static Future<void> _scheduleAlarm(int hours) async {
    final h = hours <= 0 ? kDefaultMediaAlarmIntervalHours : hours;
    await AndroidAlarmManager.oneShot(
      Duration(hours: h),
      kMediaUpdateAlarmId,
      mediaUpdateAlarmCallback,
      exact: true,
      wakeup: true,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
  }

  static Future<void> _rescheduleAlarmFromStore() async {
    final settings = await readSettingsSnapshot();
    if (settings == null) return;
    if (settings['enabled'] == false) return;
    final useAlarmFlag = settings['useAlarm'] == true;
    if (!useAlarmFlag) return;
    final hours = (settings['intervalHours'] as num?)?.toInt() ??
        kDefaultMediaAlarmIntervalHours;
    await _scheduleAlarm(hours);
  }

  static Future<bool> _acquireLock() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final held = int.tryParse(await _store.read(_kLock) ?? '') ?? 0;
    if (now - held < 30000) return false;
    await _store.write(_kLock, '$now');
    return true;
  }

  static Future<void> _releaseLock() async {
    await _store.delete(_kLock);
  }

  static Future<void> _runCheck() async {
    if (!await _acquireLock()) return;
    try {
      final settings = await readSettingsSnapshot() ?? <String, dynamic>{};
      if (settings['enabled'] == false) return;

      final subs = await readSubscriptionsSnapshot() ?? <Map<String, dynamic>>[];
      final enabledSubs = subs.where((e) => e['enabled'] == true).toList();
      if (enabledSubs.isEmpty) return;

      final allowAnime = settings['anime'] != false;
      final allowManga = settings['manga'] != false;
      final allowNovel = settings['novel'] != false;

      final em = await _tryInitBridgeAndManager();
      if (em == null) return;

      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_anymex'),
      ));
      final android = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'media_updates',
        'New episodes & chapters',
        importance: Importance.high,
      ));

      bool changed = false;
      final now = DateTime.now().millisecondsSinceEpoch;

      for (int i = 0; i < subs.length; i++) {
        final sub = Map<String, dynamic>.from(subs[i]);
        if (sub['enabled'] != true) continue;
        if (sub['serviceType']?.toString() != 'extensions') continue;

        final mediaType = sub['mediaType']?.toString() ?? 'anime';
        if (mediaType == 'anime' && !allowAnime) continue;
        if (mediaType == 'manga' && !allowManga) continue;
        if (mediaType == 'novel' && !allowNovel) continue;

        final sourceId = sub['sourceId']?.toString();
        final sourceName = sub['sourceName']?.toString();
        if (sourceId == null || sourceId.isEmpty) continue;

        final source = _resolveSource(em, sourceId, sourceName, mediaType);
        if (source == null) continue;

        try {
          final keys = await _fetchKeys(source, sub);
          if (keys == null) continue;

          final lastKnownKeys = (sub['lastKnownKeys'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              <String>[];
          final lastKnownCount = (sub['lastKnownCount'] as num?)?.toInt() ?? 0;

          if (lastKnownKeys.isEmpty && lastKnownCount == 0) {
            sub['lastKnownKeys'] = keys;
            sub['lastKnownCount'] = keys.length;
            sub['lastCheckedAt'] = now;
            sub['lastError'] = null;
            subs[i] = sub;
            changed = true;
            continue;
          }

          final old = lastKnownKeys.toSet();
          final newKeys = keys.where((k) => !old.contains(k)).toList();
          sub['lastKnownKeys'] = keys;
          sub['lastKnownCount'] = keys.length;
          sub['lastCheckedAt'] = now;
          sub['lastError'] = null;
          if (newKeys.isNotEmpty) {
            sub['lastNotifiedAt'] = now;
            await _notify(plugin, sub, newKeys.length);
          }
          subs[i] = sub;
          changed = true;
        } catch (e) {
          sub['lastCheckedAt'] = now;
          sub['lastError'] = e.toString();
          subs[i] = sub;
          changed = true;
          debugPrint('Media update check failed for ${sub['title']}: $e');
        }
      }

      if (changed) {
        settings['lastCheckedAt'] = now;
        await _store.write(_kSubs, jsonEncode(subs));
        await _store.write(_kSettings, jsonEncode(settings));
      }
    } finally {
      await _releaseLock();
    }
  }

  static Future<ExtensionManager?> _tryInitBridgeAndManager() async {
    try {
      final dir = await Database().getDatabaseDirectory();
      if (dir == null) return null;
      final existing = Isar.getInstance('AnymeX');
      final isar = existing ??
          Isar.openSync(
            [
              ...AnymeXExtensionBridge.isarSchema,
              KeyValueSchema,
              OfflineMediaSchema,
              CustomListSchema,
              DailyActivitySchema,
              MediaStatsSchema,
            ],
            directory: dir.path,
            name: 'AnymeX',
            inspector: false,
          );

      await AnymeXExtensionBridge.init(
        isarInstance: isar,
        getDirectory: ({
          String? subPath,
          bool useCustomPath = false,
          bool useSystemPath = false,
        }) async {
          final d = Directory('${dir.path}/${subPath ?? ''}');
          if (!await d.exists()) {
            await d.create(recursive: true);
          }
          return d;
        },
      );

      final em = Get.isRegistered<ExtensionManager>()
          ? Get.find<ExtensionManager>()
          : Get.put(ExtensionManager());

      // ExtensionManager.onInit starts async initialization; wait for it to settle.
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(deadline)) {
        final hasAny = em.installedAnimeExtensions.isNotEmpty ||
            em.installedMangaExtensions.isNotEmpty ||
            em.installedNovelExtensions.isNotEmpty ||
            em.managers.isNotEmpty;
        if (hasAny) {
          // Give it a moment to populate installed lists.
          await Future.delayed(const Duration(seconds: 2));
          break;
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }

      // Ensure installed lists are loaded.
      try {
        await em.refreshExtensions();
      } catch (_) {}

      return em;
    } catch (e) {
      debugPrint('Media update bridge init failed: $e');
      return null;
    }
  }

  static Source? _resolveSource(
    ExtensionManager em,
    String sourceId,
    String? sourceName,
    String mediaType,
  ) {
    final type = mediaType == 'manga'
        ? ItemType.manga
        : mediaType == 'novel'
            ? ItemType.novel
            : ItemType.anime;

    final list = switch (type) {
      ItemType.anime => em.installedAnimeExtensions,
      ItemType.manga => em.installedMangaExtensions,
      ItemType.novel => em.installedNovelExtensions,
    };

    for (final s in list) {
      if (s.id?.toString() == sourceId) return s;
    }
    final name = sourceName ?? sourceId;
    for (final s in list) {
      if (s.name == name) return s;
    }
    return null;
  }

  static Future<List<String>?> _fetchKeys(
      Source source, Map<String, dynamic> sub) async {
    final media = DMedia(
      title: sub['title']?.toString() ?? '',
      url: sub['mediaUrl']?.toString() ?? sub['mediaId']?.toString(),
      cover: sub['cover']?.toString(),
    );
    final detail = await (source.methods as dynamic).getDetail(media);
    if (detail == null) return null;
    final episodes = (detail as dynamic).episodes as List<dynamic>?;
    if (episodes == null) return <String>[];

    final keys = <String>[];
    for (final ep in episodes) {
      final url = (ep as dynamic).url?.toString() ?? '';
      final number = (ep as dynamic).episodeNumber?.toString() ?? '';
      final name = (ep as dynamic).name?.toString() ?? '';
      final k =
          url.isNotEmpty ? url : (number.isNotEmpty ? '$number|$name' : name);
      if (k.isNotEmpty) keys.add(k);
    }
    return keys;
  }

  static Future<void> _notify(
    FlutterLocalNotificationsPlugin plugin,
    Map<String, dynamic> sub,
    int count,
  ) async {
    final mediaType = sub['mediaType']?.toString() ?? 'anime';
    final typeLabel = mediaType == 'manga'
        ? (count == 1 ? 'new chapter' : 'new chapters')
        : (count == 1 ? 'new episode' : 'new episodes');
    final title = sub['title']?.toString() ?? 'Media update';
    final body = '$count $typeLabel available';

    final id = (sub['key']?.toString().hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000).abs() % 2147483647;

    await plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'media_updates',
          'New episodes & chapters',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_stat_anymex',
        ),
      ),
      payload: jsonEncode({
        'type': 'media_update',
        'serviceType': sub['serviceType'] ?? 'extensions',
        'sourceId': sub['sourceId'] ?? '',
        'sourceName': sub['sourceName'] ?? '',
        'mediaId': sub['mediaId'] ?? '',
        'mediaUrl': sub['mediaUrl'] ?? '',
        'mediaType': mediaType,
        'title': title,
        'cover': sub['cover'] ?? '',
      }),
    );
  }
}
