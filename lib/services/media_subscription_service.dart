import 'dart:async';

import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/services/background/media_update_background_sync.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/notification.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';

class MediaSubscription {
  final String key;
  final String serviceType; // extensions / anilist / mal / simkl
  final String? sourceId;
  final String? sourceName;
  final String mediaId;
  final String? mediaUrl;
  final String mediaType; // anime / manga / novel
  final String title;
  final String cover;
  final bool enabled;
  final int lastKnownCount;
  final List<String> lastKnownKeys;
  final int? lastCheckedAt;
  final int? lastNotifiedAt;
  final String? lastError;

  const MediaSubscription({
    required this.key,
    required this.serviceType,
    required this.sourceId,
    required this.sourceName,
    required this.mediaId,
    required this.mediaUrl,
    required this.mediaType,
    required this.title,
    required this.cover,
    required this.enabled,
    required this.lastKnownCount,
    required this.lastKnownKeys,
    required this.lastCheckedAt,
    required this.lastNotifiedAt,
    required this.lastError,
  });

  static String makeKey({
    required String serviceType,
    String? sourceId,
    required String mediaId,
    required String mediaType,
  }) {
    return '$serviceType|${sourceId ?? ''}|$mediaType|$mediaId';
  }

  MediaSubscription copyWith({
    bool? enabled,
    int? lastKnownCount,
    List<String>? lastKnownKeys,
    int? lastCheckedAt,
    int? lastNotifiedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return MediaSubscription(
      key: key,
      serviceType: serviceType,
      sourceId: sourceId,
      sourceName: sourceName,
      mediaId: mediaId,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      title: title,
      cover: cover,
      enabled: enabled ?? this.enabled,
      lastKnownCount: lastKnownCount ?? this.lastKnownCount,
      lastKnownKeys: lastKnownKeys ?? this.lastKnownKeys,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      lastNotifiedAt: lastNotifiedAt ?? this.lastNotifiedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'serviceType': serviceType,
        'sourceId': sourceId,
        'sourceName': sourceName,
        'mediaId': mediaId,
        'mediaUrl': mediaUrl,
        'mediaType': mediaType,
        'title': title,
        'cover': cover,
        'enabled': enabled,
        'lastKnownCount': lastKnownCount,
        'lastKnownKeys': lastKnownKeys,
        'lastCheckedAt': lastCheckedAt,
        'lastNotifiedAt': lastNotifiedAt,
        'lastError': lastError,
      };

  factory MediaSubscription.fromJson(Map<String, dynamic> json) {
    return MediaSubscription(
      key: json['key']?.toString() ?? '',
      serviceType: json['serviceType']?.toString() ?? 'extensions',
      sourceId: json['sourceId']?.toString(),
      sourceName: json['sourceName']?.toString(),
      mediaId: json['mediaId']?.toString() ?? '',
      mediaUrl: json['mediaUrl']?.toString(),
      mediaType: json['mediaType']?.toString() ?? 'anime',
      title: json['title']?.toString() ?? '',
      cover: json['cover']?.toString() ?? '',
      enabled: json['enabled'] == true,
      lastKnownCount: (json['lastKnownCount'] as num?)?.toInt() ?? 0,
      lastKnownKeys: (json['lastKnownKeys'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          <String>[],
      lastCheckedAt: (json['lastCheckedAt'] as num?)?.toInt(),
      lastNotifiedAt: (json['lastNotifiedAt'] as num?)?.toInt(),
      lastError: json['lastError']?.toString(),
    );
  }
}

class MediaUpdateSettings {
  final bool enabled;
  final int intervalHours; // 0 = off/manual
  final bool wifiOnly;
  final bool anime;
  final bool manga;
  final bool novel;
  final int? lastCheckedAt;
  final bool useAlarm;

  const MediaUpdateSettings({
    this.enabled = true,
    this.intervalHours = 12,
    this.wifiOnly = false,
    this.anime = true,
    this.manga = true,
    this.novel = true,
    this.lastCheckedAt,
    this.useAlarm = false,
  });

  MediaUpdateSettings copyWith({
    bool? enabled,
    int? intervalHours,
    bool? wifiOnly,
    bool? anime,
    bool? manga,
    bool? novel,
    int? lastCheckedAt,
    bool? useAlarm,
  }) {
    return MediaUpdateSettings(
      enabled: enabled ?? this.enabled,
      intervalHours: intervalHours ?? this.intervalHours,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      anime: anime ?? this.anime,
      manga: manga ?? this.manga,
      novel: novel ?? this.novel,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      useAlarm: useAlarm ?? this.useAlarm,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'intervalHours': intervalHours,
        'wifiOnly': wifiOnly,
        'anime': anime,
        'manga': manga,
        'novel': novel,
        'lastCheckedAt': lastCheckedAt,
        'useAlarm': useAlarm,
      };

  factory MediaUpdateSettings.fromJson(Map<String, dynamic> json) {
    return MediaUpdateSettings(
      enabled: json['enabled'] != false,
      intervalHours: (json['intervalHours'] as num?)?.toInt() ?? 12,
      wifiOnly: json['wifiOnly'] == true,
      anime: json['anime'] != false,
      manga: json['manga'] != false,
      novel: json['novel'] != false,
      lastCheckedAt: (json['lastCheckedAt'] as num?)?.toInt(),
      useAlarm: json['useAlarm'] == true,
    );
  }
}

class MediaSubscriptionService extends GetxController {
  final RxList<MediaSubscription> subscriptions = <MediaSubscription>[].obs;
  final Rx<MediaUpdateSettings> settings =
      const MediaUpdateSettings().obs;
  final RxBool isChecking = false.obs;

  @override
  void onInit() {
    super.onInit();
    _load();
    _mergeSnapshotFromBackground();
    _maybeRunScheduledCheck();
    _syncBackground();
  }

  void _maybeRunScheduledCheck() {
    final s = settings.value;
    if (!s.enabled || s.intervalHours <= 0) return;
    final last = s.lastCheckedAt;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (last == null || now - last >= s.intervalHours * 60 * 60 * 1000) {
      // fire and forget
      checkNow();
    }
  }

  void _load() {
    final rawSubs = General.mediaSubscriptions.get<List<dynamic>>([]);
    subscriptions.value = rawSubs
        .whereType<Map>()
        .map((e) => MediaSubscription.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.key.isNotEmpty && e.mediaId.isNotEmpty)
        .toList();

    final rawSettings = General.mediaUpdateSettings.get<dynamic>({});
    if (rawSettings is Map) {
      settings.value =
          MediaUpdateSettings.fromJson(Map<String, dynamic>.from(rawSettings));
    }
  }

  Future<void> _mergeSnapshotFromBackground() async {
    try {
      final snapSubs = await MediaUpdateBackgroundSync.readSubscriptionsSnapshot();
      final snapSettings = await MediaUpdateBackgroundSync.readSettingsSnapshot();
      bool changed = false;

      if (snapSubs != null && snapSubs.isNotEmpty) {
        final byKey = {for (final s in subscriptions) s.key: s};
        for (final raw in snapSubs) {
          final key = raw['key']?.toString();
          if (key == null || !byKey.containsKey(key)) continue;
          final local = byKey[key]!;
          final snapChecked = (raw['lastCheckedAt'] as num?)?.toInt();
          final localChecked = local.lastCheckedAt;
          if (snapChecked != null && (localChecked == null || snapChecked > localChecked)) {
            byKey[key] = local.copyWith(
              lastKnownKeys: (raw['lastKnownKeys'] as List?)?.map((e) => e.toString()).toList() ?? local.lastKnownKeys,
              lastKnownCount: (raw['lastKnownCount'] as num?)?.toInt() ?? local.lastKnownCount,
              lastCheckedAt: snapChecked,
              lastNotifiedAt: (raw['lastNotifiedAt'] as num?)?.toInt() ?? local.lastNotifiedAt,
              lastError: raw['lastError']?.toString(),
              clearError: raw['lastError'] == null,
            );
            changed = true;
          }
        }
        if (changed) {
          subscriptions.value = subscriptions.map((s) => byKey[s.key] ?? s).toList();
          _saveSubs();
        }
      }

      if (snapSettings != null) {
        final snapChecked = (snapSettings['lastCheckedAt'] as num?)?.toInt();
        final localChecked = settings.value.lastCheckedAt;
        if (snapChecked != null && (localChecked == null || snapChecked > localChecked)) {
          settings.value = settings.value.copyWith(lastCheckedAt: snapChecked);
          _saveSettings();
        }
      }

      // Keep snapshot in sync with canonical foreground data.
      await _syncSnapshot();
    } catch (e) {
      Logger.i('Media update snapshot merge failed: $e');
    }
  }

  Future<void> _syncSnapshot() async {
    await MediaUpdateBackgroundSync.syncSnapshot(
      subscriptions: subscriptions.map((e) => e.toJson()).toList(),
      settings: {
        ...settings.value.toJson(),
        'useAlarm': MediaUpdateBackgroundSync.useAlarm,
      },
    );
  }

  Future<void> _syncBackground() async {
    await _syncSnapshot();
    final s = settings.value;
    final hasEnabled = s.enabled && subscriptions.any((e) => e.enabled);
    if (!hasEnabled || s.intervalHours <= 0) {
      await MediaUpdateBackgroundSync.cancel();
      return;
    }
    await MediaUpdateBackgroundSync.schedule(intervalHours: s.intervalHours);
  }

  void _saveSubs() {
    General.mediaSubscriptions.set(subscriptions.map((e) => e.toJson()).toList());
    _syncSnapshot();
    _syncBackground();
  }

  void _saveSettings() {
    General.mediaUpdateSettings.set(settings.value.toJson());
    // persist alarm/interval keys for background isolate
    KvHelper.set(kMediaAlarmIntervalKey, settings.value.intervalHours);
    _syncSnapshot();
    _syncBackground();
  }

  void updateSettings(MediaUpdateSettings next) {
    settings.value = next;
    _saveSettings();
  }

  bool isSubscribed({
    required String serviceType,
    String? sourceId,
    required String mediaId,
    required String mediaType,
  }) {
    final key = MediaSubscription.makeKey(
      serviceType: serviceType,
      sourceId: sourceId,
      mediaId: mediaId,
      mediaType: mediaType,
    );
    return subscriptions.any((e) => e.key == key && e.enabled);
  }

  Future<void> toggleSubscription({
    required String serviceType,
    String? sourceId,
    String? sourceName,
    required String mediaId,
    String? mediaUrl,
    required String mediaType,
    required String title,
    required String cover,
  }) async {
    final key = MediaSubscription.makeKey(
      serviceType: serviceType,
      sourceId: sourceId,
      mediaId: mediaId,
      mediaType: mediaType,
    );
    final idx = subscriptions.indexWhere((e) => e.key == key);
    if (idx >= 0) {
      subscriptions.removeAt(idx);
      _saveSubs();
      snackBar('Removed from alerts');
      return;
    }

    final sub = MediaSubscription(
      key: key,
      serviceType: serviceType,
      sourceId: sourceId,
      sourceName: sourceName,
      mediaId: mediaId,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      title: title,
      cover: cover,
      enabled: true,
      lastKnownCount: 0,
      lastKnownKeys: const [],
      lastCheckedAt: null,
      lastNotifiedAt: null,
      lastError: null,
    );

    // baseline: fetch current episodes/chapters so we don't notify old ones
    MediaSubscription baseline = sub;
    if (serviceType == 'extensions' && sourceId != null) {
      try {
        final keys = await _fetchKeysForSubscription(sub);
        if (keys != null) {
          baseline = sub.copyWith(
            lastKnownKeys: keys,
            lastKnownCount: keys.length,
            lastCheckedAt: DateTime.now().millisecondsSinceEpoch,
            clearError: true,
          );
        }
      } catch (e) {
        Logger.i('Subscription baseline failed: $e');
      }
    }

    subscriptions.add(baseline);
    _saveSubs();
    snackBar('Added to alerts');
  }

  void removeByKey(String key) {
    subscriptions.removeWhere((e) => e.key == key);
    _saveSubs();
  }

  void removeForSource(String sourceId) {
    subscriptions.removeWhere((e) => e.sourceId == sourceId);
    _saveSubs();
  }

  void removeAll() {
    subscriptions.clear();
    _saveSubs();
  }

  Map<String, List<MediaSubscription>> groupedBySource() {
    final map = <String, List<MediaSubscription>>{};
    for (final sub in subscriptions) {
      final key = sub.sourceName?.isNotEmpty == true
          ? sub.sourceName!
          : (sub.sourceId?.isNotEmpty == true ? sub.sourceId! : sub.serviceType);
      map.putIfAbsent(key, () => []).add(sub);
    }
    return map;
  }

  Future<void> checkNow() async {
    if (isChecking.value) return;
    isChecking.value = true;
    try {
      final enabledSubs = subscriptions.where((e) => e.enabled).toList();
      for (final sub in enabledSubs) {
        await _checkOne(sub);
      }
      settings.value = settings.value.copyWith(
        lastCheckedAt: DateTime.now().millisecondsSinceEpoch,
      );
      _saveSettings();
      _saveSubs();
      snackBar('Checked for updates');
    } finally {
      isChecking.value = false;
    }
  }

  Future<void> _checkOne(MediaSubscription sub) async {
    if (sub.serviceType != 'extensions') return;
    final sourceId = sub.sourceId;
    if (sourceId == null || sourceId.isEmpty) return;

    final s = settings.value;
    if (!s.enabled) return;
    if (sub.mediaType == 'anime' && !s.anime) return;
    if (sub.mediaType == 'manga' && !s.manga) return;
    if (sub.mediaType == 'novel' && !s.novel) return;

    try {
      final keys = await _fetchKeysForSubscription(sub);
      if (keys == null) return;
      final idx = subscriptions.indexWhere((e) => e.key == sub.key);
      if (idx < 0) return;
      final current = subscriptions[idx];

      if (current.lastKnownKeys.isEmpty && current.lastKnownCount == 0) {
        subscriptions[idx] = current.copyWith(
          lastKnownKeys: keys,
          lastKnownCount: keys.length,
          lastCheckedAt: DateTime.now().millisecondsSinceEpoch,
          clearError: true,
        );
        return;
      }

      final old = current.lastKnownKeys.toSet();
      final newKeys = keys.where((k) => !old.contains(k)).toList();
      subscriptions[idx] = current.copyWith(
        lastKnownKeys: keys,
        lastKnownCount: keys.length,
        lastCheckedAt: DateTime.now().millisecondsSinceEpoch,
        lastNotifiedAt: newKeys.isNotEmpty
            ? DateTime.now().millisecondsSinceEpoch
            : current.lastNotifiedAt,
        clearError: true,
      );

      if (newKeys.isNotEmpty) {
        _notifyNewItems(current, newKeys.length);
      }
    } catch (e) {
      final idx = subscriptions.indexWhere((e) => e.key == sub.key);
      if (idx >= 0) {
        subscriptions[idx] = subscriptions[idx].copyWith(
          lastCheckedAt: DateTime.now().millisecondsSinceEpoch,
          lastError: e.toString(),
        );
      }
      Logger.i('Media subscription check failed for ${sub.title}: $e');
    }
  }

  Future<List<String>?> _fetchKeysForSubscription(MediaSubscription sub) async {
    final source = _resolveSource(sub);
    if (source == null) return null;

    final media = DMedia(
      title: sub.title,
      url: sub.mediaUrl ?? sub.mediaId,
      cover: sub.cover,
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
      final k = url.isNotEmpty ? url : (number.isNotEmpty ? '$number|$name' : name);
      if (k.isNotEmpty) keys.add(k);
    }
    return keys;
  }

  Source? _resolveSource(MediaSubscription sub) {
    if (!Get.isRegistered<SourceController>()) return null;
    final sc = Get.find<SourceController>();
    final type = sub.mediaType == 'manga'
        ? ItemType.manga
        : sub.mediaType == 'novel'
            ? ItemType.novel
            : ItemType.anime;
    final id = sub.sourceId;
    if (id == null) return null;
    final byId = sc.findSourceById(id, type);
    if (byId != null) return byId;

    final name = sub.sourceName ?? id;
    if (type == ItemType.anime) return sc.getExtensionByValue(name);
    if (type == ItemType.manga) return sc.getMangaExtensionByName(name);
    return sc.getNovelExtensionByName(name);
  }

  void _notifyNewItems(MediaSubscription sub, int count) {
    if (!Get.isRegistered<NotificationService>()) return;
    final ns = Get.find<NotificationService>();
    final typeLabel = sub.mediaType == 'manga'
        ? (count == 1 ? 'new chapter' : 'new chapters')
        : (count == 1 ? 'new episode' : 'new episodes');
    ns.showMediaUpdateNotification(
      title: sub.title,
      body: '$count $typeLabel available',
      payload: {
        'type': 'media_update',
        'serviceType': sub.serviceType,
        'sourceId': sub.sourceId ?? '',
        'sourceName': sub.sourceName ?? '',
        'mediaId': sub.mediaId,
        'mediaUrl': sub.mediaUrl ?? '',
        'mediaType': sub.mediaType,
        'title': sub.title,
        'cover': sub.cover,
      },
    );
  }
}
