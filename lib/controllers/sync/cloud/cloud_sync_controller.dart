import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/custom_list.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/database/isar_models/key_value.dart';
import 'package:anymex/database/isar_models/daily_activity.dart';
import 'package:anymex/database/isar_models/media_stats.dart';
import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/main.dart';
import 'package:anymex/screens/library/controller/library_controller.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:crypto/crypto.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'cloud_sync_provider.dart';
import 'webdav_provider.dart';
import 'gist_cloud_sync_provider.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';


const _librarySectionKeys = [
  'anime',
  'manga',
  'novel',
  'customLists',
  'sourceMappings',
];
const _settingsSectionKeys = ['settings'];
const _statsSectionKeys = ['dailyActivities', 'mediaStats'];

dynamic _canonicalizeJson(dynamic value) {
  if (value is Map) {
    final sortedKeys = value.keys.toList()
      ..sort((a, b) => a.toString().compareTo(b.toString()));
    return {for (final k in sortedKeys) k.toString(): _canonicalizeJson(value[k])};
  }
  if (value is List) return value.map(_canonicalizeJson).toList();
  return value;
}

String _dayKeyOf(dynamic raw) {
  final s = raw?.toString() ?? '';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

List<dynamic> _normalizeSection(
    String key, List<dynamic> list, Set<String> excludedSettingKeys) {
  String keyOf(dynamic e, List<String> fields) => e is Map
      ? fields.map((f) => e[f]?.toString() ?? '').join('_')
      : '';

  var items = list.map(_canonicalizeJson).toList();
  switch (key) {
    case 'anime':
    case 'manga':
    case 'novel':
      items.sort((a, b) =>
          keyOf(a, const ['id']).compareTo(keyOf(b, const ['id'])));
      break;
    case 'customLists':
      for (final e in items) {
        if (e is Map && e['mediaIds'] is List) {
          e['mediaIds'] = (e['mediaIds'] as List).map((x) => x.toString()).toList()
            ..sort();
        }
      }
      items.sort((a, b) => keyOf(a, const ['listName', 'mediaTypeIndex'])
          .compareTo(keyOf(b, const ['listName', 'mediaTypeIndex'])));
      break;
    case 'settings':
      items = items
          .where((e) =>
              e is! Map || !excludedSettingKeys.contains(e['key']?.toString()))
          .toList();
      items.sort((a, b) =>
          keyOf(a, const ['key']).compareTo(keyOf(b, const ['key'])));
      break;
    case 'sourceMappings':
      items.sort((a, b) =>
          keyOf(a, const ['key']).compareTo(keyOf(b, const ['key'])));
      break;
    case 'dailyActivities':
      for (final e in items) {
        if (e is Map) {
          e['date'] = _dayKeyOf(e['date']);
          if (e['activeMediaIds'] is List) {
            e['activeMediaIds'] =
                (e['activeMediaIds'] as List).map((x) => x.toString()).toList()
                  ..sort();
          }
        }
      }
      items.sort((a, b) =>
          keyOf(a, const ['date']).compareTo(keyOf(b, const ['date'])));
      break;
    case 'mediaStats':
      items.sort((a, b) =>
          keyOf(a, const ['mediaId']).compareTo(keyOf(b, const ['mediaId'])));
      break;
  }
  return items;
}

/// Hashes only the synced *content* sections (whitelist), so wrapper/metadata
/// fields that differ between providers (schemaVersion, progress, timestamp,
/// lastUpdated, appVersion, platform...) can never change the hash.
/// Runs in a background isolate.
String _hashPayloadInIsolate(Map<String, dynamic> args) {
  final payload = Map<String, dynamic>.from(args['payload'] as Map);
  final keys = (args['keys'] as List).cast<String>();
  final excluded = (args['excluded'] as List).cast<String>().toSet();
  final normalized = <String, dynamic>{
    for (final k in keys)
      k: _normalizeSection(
          k, payload[k] is List ? payload[k] as List : const [], excluded),
  };
  return sha256.convert(utf8.encode(jsonEncode(normalized))).toString();
}

enum CloudSyncStatus { idle, syncing, success, error }

class CloudSyncController extends GetxController with WidgetsBindingObserver {
  static const String syncFileName = 'anymex_cloud_sync.json.gz';
  static const int syncSchemaVersion = 1;
  static const Duration autoSyncDebounceDuration = Duration(seconds: 15);

  static final Set<String> _excludedSyncSettingKeys = {
    CloudSyncKeys.provider.name,
    CloudSyncKeys.webdavUrl.name,
    CloudSyncKeys.webdavUsername.name,
    CloudSyncKeys.webdavPassword.name,
    CloudSyncKeys.lastSyncTime.name,
    CloudSyncKeys.lastSyncSuccess.name,
    CloudSyncKeys.lastSyncError.name,
    CloudSyncKeys.lastPayloadHash.name,
    CloudSyncKeys.lastRemoteVersion.name,
  };

  final selectedProvider = 'webdav'.obs;

  // WebDAV credentials
  final webdavUrl = ''.obs;
  final webdavUsername = ''.obs;
  final webdavPassword = ''.obs;

  // Sync state
  final isConnected = false.obs;
  final syncStatus = CloudSyncStatus.idle.obs;
  final isBusy = false.obs;
  final statusMessage = ''.obs;
  final lastSyncTime = Rx<DateTime?>(null);

  // Sync settings
  final autoSyncOnLaunch = true.obs;
  final autoSyncOnExit = true.obs;
  final syncLibrary = true.obs;
  final syncHistory = true.obs;
  final syncSettings = true.obs;
  final syncStats = false.obs;

  CloudSyncProvider? _activeProvider;
  Timer? _autoSyncDebounceTimer;
  Timer? _launchSyncTimer;
  DateTime? _lastAutoSyncAt;

  List<String> get _activeSectionKeys => [
        if (syncLibrary.value) ..._librarySectionKeys,
        if (syncSettings.value) ..._settingsSectionKeys,
        if (syncStats.value) ..._statsSectionKeys,
      ];

  bool get _allSectionsEnabled =>
      syncLibrary.value && syncSettings.value && syncStats.value;

  /// Prevents a section the user turned off locally from being wiped on the
  /// remote by an upload that carries empty lists for it.
  Map<String, dynamic> _withRemoteForDisabledSections(
      Map<String, dynamic> local, Map<String, dynamic> remote) {
    final active = _activeSectionKeys.toSet();
    final out = Map<String, dynamic>.from(local);
    for (final key in [
      ..._librarySectionKeys,
      ..._settingsSectionKeys,
      ..._statsSectionKeys,
    ]) {
      if (!active.contains(key) && remote[key] != null) out[key] = remote[key];
    }
    return out;
  }

  Future<String> _hashPayload(Map<String, dynamic> payload) {
    final keys = _activeSectionKeys;
    return compute(_hashPayloadInIsolate, {
      'payload': {for (final k in keys) k: payload[k]},
      'keys': keys,
      'excluded': _excludedSyncSettingKeys.toList(),
    });
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _loadPreferences();

    // Auto-sync on launch in background without blocking app startup
    _launchSyncTimer = Timer(const Duration(seconds: 3), () {
      if (!isClosed &&
          isConnected.value &&
          autoSyncOnLaunch.value &&
          !isBusy.value) {
        syncNow(userInitiated: false);
      }
    });
  }

  @override
  void onClose() {
    _launchSyncTimer?.cancel();
    _autoSyncDebounceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  /// Debounces frequent automatic sync triggers (e.g. closing players/readers)
  /// into a single sync after [delay], unless flushed earlier on app pause/exit.
  void scheduleAutoSync({Duration delay = autoSyncDebounceDuration}) {
    if (!isConnected.value || !autoSyncOnExit.value) return;
    _autoSyncDebounceTimer?.cancel();
    _autoSyncDebounceTimer = Timer(delay, () {
      _autoSyncDebounceTimer = null;
      if (!isClosed &&
          isConnected.value &&
          autoSyncOnExit.value &&
          !isBusy.value) {
        syncNow(userInitiated: false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (isConnected.value && autoSyncOnExit.value && !isBusy.value) {
        final hasPendingDebounce = _autoSyncDebounceTimer?.isActive ?? false;
        final elapsedSinceLast = _lastAutoSyncAt == null
            ? autoSyncDebounceDuration
            : DateTime.now().difference(_lastAutoSyncAt!);
        if (hasPendingDebounce || elapsedSinceLast >= autoSyncDebounceDuration) {
          _autoSyncDebounceTimer?.cancel();
          _autoSyncDebounceTimer = null;
          syncNow(userInitiated: false);
        }
      }
    }
  }

  void _loadPreferences() {
    try {
      selectedProvider.value =
          CloudSyncKeys.provider.get<String>('gist');

      webdavUrl.value =
          CloudSyncKeys.webdavUrl.get<String>('');
      webdavUsername.value =
          CloudSyncKeys.webdavUsername.get<String>('');
      webdavPassword.value =
          CloudSyncKeys.webdavPassword.get<String>('');

      autoSyncOnLaunch.value =
          CloudSyncKeys.autoSyncOnLaunch.get<bool>(true);
      autoSyncOnExit.value =
          CloudSyncKeys.autoSyncOnExit.get<bool>(true);

      syncLibrary.value =
          CloudSyncKeys.syncLibrary.get<bool>(true);
      syncHistory.value =
          CloudSyncKeys.syncHistory.get<bool>(true);
      syncSettings.value =
          CloudSyncKeys.syncSettings.get<bool>(true);
      syncStats.value =
          CloudSyncKeys.syncStats.get<bool>(false);

      final lastTimeStr =
          CloudSyncKeys.lastSyncTime.get<String>('');
      if (lastTimeStr.isNotEmpty) {
        lastSyncTime.value = DateTime.tryParse(lastTimeStr);
      }

      if (selectedProvider.value == 'gist') {
        final token = SyncKeys.gistGithubToken.get<String>('');
        if (token.isNotEmpty) {
          _rebuildProvider();
          isConnected.value = true;
        }
      } else if (selectedProvider.value == 'webdav') {
        if (webdavUrl.value.isNotEmpty &&
            webdavUsername.value.isNotEmpty &&
            webdavPassword.value.isNotEmpty) {
          _rebuildProvider();
          isConnected.value = true;
        }
      }
    } catch (e) {
      Logger.w('CloudSyncController: failed to load preferences: $e');
    }
  }

  void _rebuildProvider() {
    if (selectedProvider.value == 'gist') {
      _activeProvider = GistCloudSyncProvider();
    } else if (selectedProvider.value == 'webdav') {
      _activeProvider = WebDavProvider(
        serverUrl: webdavUrl.value,
        username: webdavUsername.value,
        password: webdavPassword.value,
      );
    }
  }

  Future<bool> connectGist({String? token}) async {
    isBusy.value = true;
    statusMessage.value = 'Connecting to GitHub Gist...';

    if (token != null && token.trim().isNotEmpty) {
      SyncKeys.gistGithubToken.set(token.trim());
    }

    final tempProvider = GistCloudSyncProvider();
    final success = await tempProvider.testConnection();
    isBusy.value = false;

    if (success) {
      _autoSyncDebounceTimer?.cancel();
      _autoSyncDebounceTimer = null;
      _lastAutoSyncAt = null;
      CloudSyncKeys.lastPayloadHash.set('');
      CloudSyncKeys.lastRemoteVersion.set('');
      selectedProvider.value = 'gist';
      CloudSyncKeys.provider.set('gist');
      _activeProvider = tempProvider;
      isConnected.value = true;
      statusMessage.value = 'Connected to GitHub Gist';
      snackBar('GitHub Gist connected successfully!');
      return true;
    } else {
      statusMessage.value = 'Failed to connect to GitHub Gist.';
      errorSnackBar('GitHub Gist connection failed. Check your GitHub login.');
      return false;
    }
  }

  Future<bool> saveWebDavConfig({
    required String url,
    required String username,
    required String password,
  }) async {
    isBusy.value = true;
    statusMessage.value = 'Connecting to WebDAV...';

    final tempProvider = WebDavProvider(
      serverUrl: url,
      username: username,
      password: password,
    );

    final success = await tempProvider.testConnection();
    isBusy.value = false;

    if (success) {
      webdavUrl.value = url;
      webdavUsername.value = username;
      webdavPassword.value = password;
      selectedProvider.value = 'webdav';
      _activeProvider = tempProvider;
      isConnected.value = true;

      CloudSyncKeys.webdavUrl.set(url);
      CloudSyncKeys.webdavUsername.set(username);
      CloudSyncKeys.webdavPassword.set(password);
      CloudSyncKeys.provider.set('webdav');
      CloudSyncKeys.lastPayloadHash.set('');
      CloudSyncKeys.lastRemoteVersion.set('');
      _autoSyncDebounceTimer?.cancel();
      _autoSyncDebounceTimer = null;
      _lastAutoSyncAt = null;

      statusMessage.value = 'Connected successfully';
      snackBar('WebDAV connected successfully!');
      return true;
    } else {
      statusMessage.value = 'Failed to connect. Check URL & credentials.';
      errorSnackBar('WebDAV connection failed. Please verify credentials.');
      return false;
    }
  }

  Future<void> disconnect() async {
    _launchSyncTimer?.cancel();
    _launchSyncTimer = null;
    _autoSyncDebounceTimer?.cancel();
    _autoSyncDebounceTimer = null;
    _lastAutoSyncAt = null;
    _activeProvider = null;
    isConnected.value = false;
    if (selectedProvider.value == 'webdav') {
      webdavUrl.value = '';
      webdavUsername.value = '';
      webdavPassword.value = '';
      CloudSyncKeys.webdavUrl.set('');
      CloudSyncKeys.webdavUsername.set('');
      CloudSyncKeys.webdavPassword.set('');
    } else if (selectedProvider.value == 'gist') {
      SyncKeys.gistGithubToken.delete();
      SyncKeys.gistGithubUsername.delete();
      if (Get.isRegistered<GistSyncController>()) {
        await Get.find<GistSyncController>().logout();
      }
    }
    selectedProvider.value = '';
    CloudSyncKeys.provider.set('');
    CloudSyncKeys.lastPayloadHash.set('');
    CloudSyncKeys.lastRemoteVersion.set('');
    statusMessage.value = 'Disconnected';
    snackBar('Cloud sync disconnected');
  }

  Future<bool> testCurrentConnection() async {
    if (_activeProvider == null) {
      _rebuildProvider();
    }
    if (_activeProvider == null) {
      errorSnackBar('No provider configured');
      return false;
    }

    isBusy.value = true;
    statusMessage.value = 'Testing connection...';
    final success = await _activeProvider!.testConnection();
    isBusy.value = false;

    isConnected.value = success;
    if (success) {
      statusMessage.value = 'Connection healthy';
      snackBar('Connection verified!');
    } else {
      statusMessage.value = 'Connection failed';
      errorSnackBar('Could not reach cloud storage');
    }
    return success;
  }

  Future<void> syncNow({bool userInitiated = true}) async {
    if (!isConnected.value || _activeProvider == null) {
      _rebuildProvider();
      if (_activeProvider == null) {
        if (userInitiated) errorSnackBar('Configure cloud sync first');
        return;
      }
    }

    if (isBusy.value) return;

    _autoSyncDebounceTimer?.cancel();
    _autoSyncDebounceTimer = null;

    try {
      isBusy.value = true;
      syncStatus.value = CloudSyncStatus.syncing;
      statusMessage.value = 'Syncing with cloud...';

      final provider = _activeProvider!;
      final lastPayloadHash = CloudSyncKeys.lastPayloadHash.get<String>('');
      final lastRemoteVersion = CloudSyncKeys.lastRemoteVersion.get<String>('');
      final sectionsSig = _activeSectionKeys.join(',');

      // 1. Cheap probe first (ETag / modified+size). A failed probe just means
      // "unknown" and falls through to the full path below.
      CloudFileMetadata? meta;
      try {
        meta = await provider.getMetadata();
      } catch (e) {
        Logger.w('CloudSync: metadata probe failed: $e');
      }
      final remoteVersion = meta?.version;
      final remoteUnchanged = remoteVersion != null &&
          lastPayloadHash.isNotEmpty &&
          lastRemoteVersion == '$sectionsSig|$remoteVersion';

      // 2. Local state and its canonical, section-scoped hash (isolate)
      final localData = await _buildLocalPayload();
      final localHash = await _hashPayload(localData);

      var mergedRemote = false;
      String? versionToStore;

      Future<String?> uploadAndGetVersion(Map<String, dynamic> data) async {
        await provider.uploadData(data);
        try {
          return (await provider.getMetadata())?.version;
        } catch (_) {
          return null;
        }
      }

      if (remoteUnchanged && localHash == lastPayloadHash) {
        // Nothing changed on either side: no download, no upload.
        Logger.d('CloudSync: remote and local unchanged, nothing to do');
        versionToStore = remoteVersion;
      } else if (remoteUnchanged && _allSectionsEnabled) {
        // Remote untouched since our last sync and local already contains it,
        // so a plain upload is safe and needs no download.
        versionToStore = await uploadAndGetVersion(localData);
        CloudSyncKeys.lastPayloadHash.set(localHash);
      } else {
        final remoteData = await provider.downloadData();

        if (remoteData == null) {
          // First time sync: upload local state
          versionToStore = await uploadAndGetVersion(localData);
          CloudSyncKeys.lastPayloadHash.set(localHash);
        } else {
          final remoteHash = await _hashPayload(remoteData);
          if (remoteHash == localHash) {
            Logger.d(
                'CloudSync: local and remote payloads match ($localHash), skipping upload');
            versionToStore = remoteVersion;
            CloudSyncKeys.lastPayloadHash.set(localHash);
          } else {
            // Smart merge remote into local Isar
            await _mergeRemoteIntoLocal(remoteData);
            mergedRemote = true;

            // Upload only if the merged state still differs from remote
            final mergedData = await _buildLocalPayload();
            final mergedHash = await _hashPayload(mergedData);
            if (mergedHash != remoteHash) {
              versionToStore = await uploadAndGetVersion(
                  _withRemoteForDisabledSections(mergedData, remoteData));
            } else {
              Logger.d(
                  'CloudSync: merged payload matches remote ($mergedHash), skipping upload');
              versionToStore = remoteVersion;
            }
            CloudSyncKeys.lastPayloadHash.set(mergedHash);
          }
        }
      }

      CloudSyncKeys.lastRemoteVersion.set(
          versionToStore == null ? '' : '$sectionsSig|$versionToStore');

      final now = DateTime.now();
      _lastAutoSyncAt = now;
      lastSyncTime.value = now;
      CloudSyncKeys.lastSyncTime.set(now.toIso8601String());

      syncStatus.value = CloudSyncStatus.success;
      statusMessage.value = 'Synced at ${_formatTime(now)}';

      if (userInitiated) {
        snackBar('Cloud sync completed successfully!');
      }

      // Refresh UI controllers only if remote data was merged locally
      if (mergedRemote && Get.isRegistered<LibraryController>()) {
        await Get.find<LibraryController>().refreshFromDatabase();
      }
    } catch (e, stack) {
      Logger.e('CloudSync error: $e\n$stack');
      syncStatus.value = CloudSyncStatus.error;
      statusMessage.value = 'Sync error: $e';
      if (userInitiated) {
        errorSnackBar('Sync failed: ${e.toString().split('\n').first}');
      }
    } finally {
      isBusy.value = false;
    }
  }

  Future<Map<String, dynamic>> _buildLocalPayload() async {
    final animeList = syncLibrary.value
        ? await isar.offlineMedias
            .filter()
            .mediaTypeIndexEqualTo(1)
            .findAll()
        : <OfflineMedia>[];

    final mangaList = syncLibrary.value
        ? await isar.offlineMedias
            .filter()
            .mediaTypeIndexEqualTo(0)
            .findAll()
        : <OfflineMedia>[];

    final novelList = syncLibrary.value
        ? await isar.offlineMedias
            .filter()
            .mediaTypeIndexEqualTo(2)
            .findAll()
        : <OfflineMedia>[];

    final customLists = syncLibrary.value
        ? await isar.customLists.where().findAll()
        : <CustomList>[];

    final needsKv = syncSettings.value || syncLibrary.value;
    final allKv = needsKv
        ? await isar.collection<KeyValue>().where().findAll()
        : <KeyValue>[];

    // Safely gather settings (excluding any auth tokens or sessions)
    final settingsList = syncSettings.value
        ? allKv
            .where((e) {
              final lower = e.key.toLowerCase();
              return !e.key.startsWith('AuthKeys_') &&
                  !_excludedSyncSettingKeys.contains(e.key) &&
                  !lower.contains('token') &&
                  !lower.contains('auth') &&
                  !lower.contains('session');
            })
            .map((e) => {'key': e.key, 'value': e.value})
            .toList()
        : <Map<String, dynamic>>[];

    // Source mappings (sticky source, sticky server, mapped media title)
    final sourceMappings = syncLibrary.value
        ? allKv
            .where((e) =>
                e.key.startsWith('stickySource_') ||
                e.key.startsWith('stickyServer_') ||
                e.key.startsWith('mappedMediaTitle_') ||
                e.key.startsWith('trackBindings_'))
            .map((e) => {'key': e.key, 'value': e.value})
            .toList()
        : <Map<String, dynamic>>[];

    // Gather daily activity and stats. Days are exported as date-only
    // (yyyy-MM-dd, UTC) so devices in different time zones agree on the day.
    final dailyActivities = syncStats.value
        ? (await isar.dailyActivitys.where().findAll())
            .map((e) => {
                  'date': _dayKeyOf(e.date.toUtc().toIso8601String()),
                  'watchTimeMinutes': e.watchTimeMinutes,
                  'readTimeMinutes': e.readTimeMinutes,
                  'episodesWatched': e.episodesWatched,
                  'chaptersRead': e.chaptersRead,
                  'activeMediaIds': e.activeMediaIds,
                })
            .toList()
        : <Map<String, dynamic>>[];

    final mediaStats = syncStats.value
        ? (await isar.mediaStats.where().findAll())
            .map((e) => {
                  'mediaId': e.mediaId,
                  'title': e.title,
                  'type': e.type,
                  'poster': e.poster,
                  'cover': e.cover,
                  'totalTimeMinutes': e.totalTimeMinutes,
                  'totalUnitsConsumed': e.totalUnitsConsumed,
                  'lastInteracted': e.lastInteracted.toIso8601String(),
                  'interactionCount': e.interactionCount,
                })
            .toList()
        : <Map<String, dynamic>>[];

    final packageInfo = await PackageInfo.fromPlatform();

    return {
      'schemaVersion': syncSchemaVersion,
      'appVersion': packageInfo.version,
      'platform': Platform.operatingSystem,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'anime': animeList.map((e) => e.toJson()).toList(),
      'manga': mangaList.map((e) => e.toJson()).toList(),
      'novel': novelList.map((e) => e.toJson()).toList(),
      'customLists': customLists.map((e) => e.toJson()).toList(),
      'sourceMappings': sourceMappings,
      'settings': settingsList,
      'dailyActivities': dailyActivities,
      'mediaStats': mediaStats,
    };
  }

  Future<void> _mergeRemoteIntoLocal(Map<String, dynamic> remoteData) async {
    await isar.writeTxn(() async {
      // 1. Merge Anime
      if (remoteData['anime'] is List && syncLibrary.value) {
        await _mergeMediaList(
          (remoteData['anime'] as List)
              .map((e) => OfflineMedia.fromJson(
                  (Map<String, dynamic>.from(e as Map))..['mediaTypeIndex'] = 1))
              .toList(),
          1,
        );
      }

      // 2. Merge Manga
      if (remoteData['manga'] is List && syncLibrary.value) {
        await _mergeMediaList(
          (remoteData['manga'] as List)
              .map((e) => OfflineMedia.fromJson(
                  (Map<String, dynamic>.from(e as Map))..['mediaTypeIndex'] = 0))
              .toList(),
          0,
        );
      }

      // 3. Merge Novel
      if (remoteData['novel'] is List && syncLibrary.value) {
        await _mergeMediaList(
          (remoteData['novel'] as List)
              .map((e) => OfflineMedia.fromJson(
                  (Map<String, dynamic>.from(e as Map))..['mediaTypeIndex'] = 2))
              .toList(),
          2,
        );
      }

      // 4. Merge Custom Lists
      if (remoteData['customLists'] is List && syncLibrary.value) {
        final remoteLists = (remoteData['customLists'] as List)
            .map((e) => CustomList.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

        final localLists = await isar.customLists.where().findAll();
        final localMap = {
          for (final l in localLists) '${l.listName}_${l.mediaTypeIndex}': l
        };

        for (final rList in remoteLists) {
          final key = '${rList.listName}_${rList.mediaTypeIndex}';
          final existing = localMap[key];
          if (existing != null) {
            final merged = <String>{
              ...?existing.mediaIds,
              ...?rList.mediaIds,
            }.toList();
            existing.mediaIds = merged;
            await isar.customLists.put(existing);
          } else {
            await isar.customLists.put(rList);
          }
        }
      }

      var kvUpdated = false;

      // 4b. Merge Source Mappings
      if (remoteData['sourceMappings'] is List && syncLibrary.value) {
        final mappings = remoteData['sourceMappings'] as List;
        for (final item in mappings) {
          if (item is Map && item['key'] != null && item['value'] != null) {
            final kv = KeyValue()
              ..key = item['key'] as String
              ..value = item['value'] as String;
            await isar.collection<KeyValue>().put(kv);
            kvUpdated = true;
          }
        }
      }

      // 5. Merge Settings
      if (remoteData['settings'] is List && syncSettings.value) {
        final remoteSettings = remoteData['settings'] as List;
        for (final item in remoteSettings) {
          if (item is Map) {
            final key = item['key'] as String?;
            final val = item['value'] as String?;
            if (key != null && val != null) {
              final lower = key.toLowerCase();
              if (!key.startsWith('AuthKeys_') &&
                  !_excludedSyncSettingKeys.contains(key) &&
                  !lower.contains('token') &&
                  !lower.contains('auth') &&
                  !lower.contains('session')) {
                final kv = KeyValue()
                  ..key = key
                  ..value = val;
                await isar.collection<KeyValue>().put(kv);
                kvUpdated = true;
              }
            }
          }
        }
      }

      if (kvUpdated) {
        KvHelper.clearCache();
      }

      // 6. Merge Stats (per-day / per-media, never blind overwrite)
      if (remoteData['dailyActivities'] is List && syncStats.value) {
        for (final item in remoteData['dailyActivities'] as List) {
          if (item is! Map) continue;
          final parts = _dayKeyOf(item['date']).split('-');
          if (parts.length != 3) continue;
          final y = int.tryParse(parts[0]);
          final m = int.tryParse(parts[1]);
          final d = int.tryParse(parts[2]);
          if (y == null || m == null || d == null) continue;
          // Same normalization StatsTracker uses for its unique `date` index.
          final day = DateTime.utc(y, m, d);

          final existing =
              await isar.dailyActivitys.where().dateEqualTo(day).findFirst();
          final act = existing ?? (DailyActivity()..date = day);
          var changed = existing == null;

          int remoteInt(String k) => (item[k] as num?)?.toInt() ?? 0;
          // Both devices accumulate the same day, so take the max instead of
          // summing (summing would double-count on every sync).
          void maxInto(int current, int remote, void Function(int) set) {
            if (remote > current) {
              set(remote);
              changed = true;
            }
          }

          maxInto(act.watchTimeMinutes, remoteInt('watchTimeMinutes'),
              (v) => act.watchTimeMinutes = v);
          maxInto(act.readTimeMinutes, remoteInt('readTimeMinutes'),
              (v) => act.readTimeMinutes = v);
          maxInto(act.episodesWatched, remoteInt('episodesWatched'),
              (v) => act.episodesWatched = v);
          maxInto(act.chaptersRead, remoteInt('chaptersRead'),
              (v) => act.chaptersRead = v);

          final remoteIds = (item['activeMediaIds'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const <String>[];
          final ids = List<String>.from(act.activeMediaIds);
          for (final id in remoteIds) {
            if (!ids.contains(id)) {
              ids.add(id);
              changed = true;
            }
          }
          act.activeMediaIds = ids;

          if (changed) await isar.dailyActivitys.put(act);
        }
      }

      if (remoteData['mediaStats'] is List && syncStats.value) {
        for (final item in remoteData['mediaStats'] as List) {
          if (item is! Map) continue;
          final mediaId = item['mediaId']?.toString();
          if (mediaId == null || mediaId.isEmpty) continue;

          final remoteLast = DateTime.tryParse(
                  item['lastInteracted']?.toString() ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
          final rTime = (item['totalTimeMinutes'] as num?)?.toInt() ?? 0;
          final rUnits = (item['totalUnitsConsumed'] as num?)?.toInt() ?? 0;
          final rCount = (item['interactionCount'] as num?)?.toInt() ?? 0;

          final existing =
              await isar.mediaStats.where().mediaIdEqualTo(mediaId).findFirst();
          if (existing == null) {
            await isar.mediaStats.put(MediaStats()
              ..mediaId = mediaId
              ..title = item['title']?.toString() ?? ''
              ..type = item['type']?.toString() ?? ''
              ..poster = item['poster']?.toString()
              ..cover = item['cover']?.toString()
              ..totalTimeMinutes = rTime
              ..totalUnitsConsumed = rUnits
              ..lastInteracted = remoteLast
              ..interactionCount = rCount);
            continue;
          }

          var changed = false;
          if (rTime > existing.totalTimeMinutes) {
            existing.totalTimeMinutes = rTime;
            changed = true;
          }
          if (rUnits > existing.totalUnitsConsumed) {
            existing.totalUnitsConsumed = rUnits;
            changed = true;
          }
          if (rCount > existing.interactionCount) {
            existing.interactionCount = rCount;
            changed = true;
          }
          if (remoteLast.isAfter(existing.lastInteracted)) {
            existing.lastInteracted = remoteLast;
            final t = item['title']?.toString();
            if (t != null && t.isNotEmpty) existing.title = t;
            existing.poster = item['poster']?.toString() ?? existing.poster;
            existing.cover = item['cover']?.toString() ?? existing.cover;
            changed = true;
          }
          if (changed) await isar.mediaStats.put(existing);
        }
      }
    });
  }

  Map<String, int> _loadClearedHistoryMap() {
    final raw = CloudSyncKeys.clearedHistoryIds.get<String>('');
    final map = <String, int>{};
    if (raw.isEmpty) return map;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          final ts = v is num ? v.toInt() : int.tryParse(v.toString());
          if (ts != null) map[k.toString()] = ts;
        });
      }
    } catch (_) {}
    return map;
  }

  Future<void> _mergeMediaList(
      List<OfflineMedia> remoteList, int mediaTypeIndex) async {
    final localList = await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(mediaTypeIndex)
        .findAll();

    final localMap = {for (final m in localList) m.mediaId: m};
    final clearedHistory = _loadClearedHistoryMap();

    for (final remoteMedia in remoteList) {
      final key = remoteMedia.mediaId;
      if (key == null) continue;
      final clearedAt = clearedHistory['$mediaTypeIndex:$key'];
      final remoteEpTime = remoteMedia.currentEpisode?.lastWatchedTime ?? 0;
      final remoteChTime = remoteMedia.currentChapter?.lastReadTime ?? 0;
      final skipRemoteHistory =
          clearedAt != null && remoteEpTime <= clearedAt && remoteChTime <= clearedAt;

      if (!localMap.containsKey(key)) {
        if (skipRemoteHistory) continue;
        await isar.offlineMedias.put(remoteMedia);
      } else {
        final local = localMap[key]!;
        bool modified = false;

        if (!skipRemoteHistory && remoteMedia.currentEpisode != null) {
          final remoteWatched = remoteEpTime;
          final localWatched = local.currentEpisode?.lastWatchedTime ?? 0;

          if (remoteWatched > localWatched) {
            local.currentEpisode = remoteMedia.currentEpisode;
            modified = true;
          }
        }

        if (!skipRemoteHistory && remoteMedia.currentChapter != null) {
          final remoteChapterTime = remoteChTime;
          final localChapterTime =
              local.currentChapter?.lastReadTime ?? 0;

          if (remoteChapterTime > localChapterTime) {
            local.currentChapter = remoteMedia.currentChapter;
            modified = true;
          }
        }

        // Combine episodes list
        if (remoteMedia.episodes != null && remoteMedia.episodes!.isNotEmpty) {
          final existingEpNumbers =
              local.episodes?.map((e) => e.number).toSet() ?? <String>{};
          final newEps = remoteMedia.episodes!
              .where((e) => !existingEpNumbers.contains(e.number))
              .toList();
          if (newEps.isNotEmpty) {
            local.episodes = [...(local.episodes ?? []), ...newEps];
            modified = true;
          }
        }

        // Combine chapters list
        if (remoteMedia.chapters != null && remoteMedia.chapters!.isNotEmpty) {
          final existingChapNumbers =
              local.chapters?.map((c) => c.number).toSet() ?? <String>{};
          final newChaps = remoteMedia.chapters!
              .where((c) => !existingChapNumbers.contains(c.number))
              .toList();
          if (newChaps.isNotEmpty) {
            local.chapters = [...(local.chapters ?? []), ...newChaps];
            modified = true;
          }
        }

        if (!skipRemoteHistory &&
            remoteMedia.watchedEpisodes != null &&
            remoteMedia.watchedEpisodes!.isNotEmpty) {
          final existingWatchedNumbers =
              local.watchedEpisodes?.map((e) => e.number).toSet() ?? <String>{};
          final newWatched = remoteMedia.watchedEpisodes!
              .where((e) => !existingWatchedNumbers.contains(e.number))
              .toList();
          if (newWatched.isNotEmpty) {
            local.watchedEpisodes = [
              ...(local.watchedEpisodes ?? []),
              ...newWatched
            ];
            modified = true;
          }
        }

        if (!skipRemoteHistory &&
            remoteMedia.readChapters != null &&
            remoteMedia.readChapters!.isNotEmpty) {
          final existingReadNumbers =
              local.readChapters?.map((c) => c.number).toSet() ?? <String>{};
          final newRead = remoteMedia.readChapters!
              .where((c) => !existingReadNumbers.contains(c.number))
              .toList();
          if (newRead.isNotEmpty) {
            local.readChapters = [
              ...(local.readChapters ?? []),
              ...newRead
            ];
            modified = true;
          }
        }

        if (modified) {
          await isar.offlineMedias.put(local);
        }
      }
    }
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
