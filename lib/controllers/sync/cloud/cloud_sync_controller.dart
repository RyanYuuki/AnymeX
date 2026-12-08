import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

import 'package:flutter/widgets.dart';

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
      } else {
        // Fallback: Check if GitHub token exists
        final token = SyncKeys.gistGithubToken.get<String>('');
        if (token.isNotEmpty) {
          selectedProvider.value = 'gist';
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
    }
    CloudSyncKeys.provider.set('');
    CloudSyncKeys.lastPayloadHash.set('');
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

      // 1. Gather local state and its canonical payload hash
      final localData = await _buildLocalPayload();
      final localHash = _computePayloadHash(localData);
      final lastPayloadHash = CloudSyncKeys.lastPayloadHash.get<String>('');

      // 2. Fetch remote state via active provider
      final remoteData = await _activeProvider!.downloadData();
      var mergedRemote = false;

      if (remoteData == null) {
        // First time sync: upload local state
        await _activeProvider!.uploadData(localData);
        CloudSyncKeys.lastPayloadHash.set(localHash);
      } else {
        final remoteHash = _computePayloadHash(remoteData);
        if (remoteHash == localHash) {
          if (lastPayloadHash != localHash) {
            CloudSyncKeys.lastPayloadHash.set(localHash);
          }
          Logger.d(
              'CloudSync: local and remote payloads match ($localHash), skipping upload');
        } else {
          // Smart merge remote into local Isar
          await _mergeRemoteIntoLocal(remoteData);
          mergedRemote = true;

          // Build updated merged payload and upload only if it differs from remote
          final mergedData = await _buildLocalPayload();
          final mergedHash = _computePayloadHash(mergedData);
          if (mergedHash != remoteHash) {
            await _activeProvider!.uploadData(mergedData);
          } else {
            Logger.d(
                'CloudSync: merged payload matches remote ($mergedHash), skipping upload');
          }
          if (lastPayloadHash != mergedHash) {
            CloudSyncKeys.lastPayloadHash.set(mergedHash);
          }
        }
      }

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
        Get.delete<LibraryController>();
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

  /// Computes a deterministic SHA-256 hash over synced data fields, ignoring
  /// volatile metadata such as `timestamp`, `appVersion`, and `platform`.
  String _computePayloadHash(Map<String, dynamic> payload) {
    final normalized = <String, dynamic>{};
    for (final entry in payload.entries) {
      if (entry.key == 'timestamp' ||
          entry.key == 'appVersion' ||
          entry.key == 'platform') {
        continue;
      }
      if (entry.key == 'settings' && entry.value is List) {
        final filteredSettings = (entry.value as List)
            .where((item) =>
                item is! Map ||
                !_excludedSyncSettingKeys.contains(item['key']?.toString()))
            .toList();
        normalized[entry.key] = _canonicalizeJson(filteredSettings);
      } else {
        normalized[entry.key] = _canonicalizeJson(entry.value);
      }
    }
    final encoded = jsonEncode(_canonicalizeJson(normalized));
    return sha256.convert(utf8.encode(encoded)).toString();
  }

  dynamic _canonicalizeJson(dynamic value) {
    if (value is Map) {
      final sortedKeys = value.keys.toList()
        ..sort((a, b) => a.toString().compareTo(b.toString()));
      final result = <String, dynamic>{};
      for (final key in sortedKeys) {
        result[key.toString()] = _canonicalizeJson(value[key]);
      }
      return result;
    }
    if (value is List) {
      return value.map(_canonicalizeJson).toList();
    }
    return value;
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

    // Safely gather settings (excluding any auth tokens or sessions)
    final settingsList = syncSettings.value
        ? isar
            .collection<KeyValue>()
            .where()
            .findAllSync()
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
        ? isar
            .collection<KeyValue>()
            .where()
            .findAllSync()
            .where((e) =>
                e.key.startsWith('stickySource_') ||
                e.key.startsWith('stickyServer_') ||
                e.key.startsWith('mappedMediaTitle_') ||
                e.key.startsWith('trackBindings_'))
            .map((e) => {'key': e.key, 'value': e.value})
            .toList()
        : <Map<String, dynamic>>[];

    // Gather daily activity and stats
    final dailyActivities = syncStats.value
        ? isar.dailyActivitys.where().findAllSync().map((e) => {
              'date': e.date.toIso8601String(),
              'watchTimeMinutes': e.watchTimeMinutes,
              'readTimeMinutes': e.readTimeMinutes,
              'episodesWatched': e.episodesWatched,
              'chaptersRead': e.chaptersRead,
              'activeMediaIds': e.activeMediaIds,
            }).toList()
        : <Map<String, dynamic>>[];

    final mediaStats = syncStats.value
        ? isar.mediaStats.where().findAllSync().map((e) => {
              'mediaId': e.mediaId,
              'title': e.title,
              'type': e.type,
              'poster': e.poster,
              'cover': e.cover,
              'totalTimeMinutes': e.totalTimeMinutes,
              'totalUnitsConsumed': e.totalUnitsConsumed,
              'lastInteracted': e.lastInteracted.toIso8601String(),
              'interactionCount': e.interactionCount,
            }).toList()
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

      // 4b. Merge Source Mappings
      if (remoteData['sourceMappings'] is List && syncLibrary.value) {
        final mappings = remoteData['sourceMappings'] as List;
        for (final item in mappings) {
          if (item is Map && item['key'] != null && item['value'] != null) {
            final kv = KeyValue()
              ..key = item['key'] as String
              ..value = item['value'] as String;
            await isar.collection<KeyValue>().put(kv);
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
                  !lower.contains('token') &&
                  !lower.contains('auth')) {
                final kv = KeyValue()
                  ..key = key
                  ..value = val;
                await isar.collection<KeyValue>().put(kv);
              }
            }
          }
        }
      }

      // 6. Merge Stats
      if (remoteData['dailyActivities'] is List && syncStats.value) {
        final remoteActivities = remoteData['dailyActivities'] as List;
        for (final item in remoteActivities) {
          if (item is Map) {
            final dtStr = item['date'] as String?;
            if (dtStr != null) {
              final dt = DateTime.tryParse(dtStr);
              if (dt != null) {
                final act = DailyActivity()
                  ..date = dt
                  ..watchTimeMinutes = item['watchTimeMinutes'] as int? ?? 0
                  ..readTimeMinutes = item['readTimeMinutes'] as int? ?? 0
                  ..episodesWatched = item['episodesWatched'] as int? ?? 0
                  ..chaptersRead = item['chaptersRead'] as int? ?? 0
                  ..activeMediaIds =
                      (item['activeMediaIds'] as List?)?.cast<String>() ?? [];
                await isar.dailyActivitys.put(act);
              }
            }
          }
        }
      }
    });
  }

  Future<void> _mergeMediaList(
      List<OfflineMedia> remoteList, int mediaTypeIndex) async {
    final localList = await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(mediaTypeIndex)
        .findAll();

    final localMap = {for (final m in localList) m.mediaId: m};

    for (final remoteMedia in remoteList) {
      final key = remoteMedia.mediaId;
      if (key == null) continue;

      if (!localMap.containsKey(key)) {
        // Item exists on remote but not locally -> Add to local library
        await isar.offlineMedias.put(remoteMedia);
      } else {
        // Item exists in both -> Merge history / progress
        final local = localMap[key]!;
        bool modified = false;

        // Episode progress comparison
        if (remoteMedia.currentEpisode != null) {
          final remoteWatched =
              remoteMedia.currentEpisode?.lastWatchedTime ?? 0;
          final localWatched = local.currentEpisode?.lastWatchedTime ?? 0;

          if (remoteWatched > localWatched) {
            local.currentEpisode = remoteMedia.currentEpisode;
            modified = true;
          }
        }

        // Chapter progress comparison
        if (remoteMedia.currentChapter != null) {
          final remoteChapterTime =
              remoteMedia.currentChapter?.lastReadTime ?? 0;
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

        // Merge watched episodes (checkmarks)
        if (remoteMedia.watchedEpisodes != null &&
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

        // Merge read chapters (checkmarks)
        if (remoteMedia.readChapters != null &&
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
