import 'dart:convert';
import 'dart:io';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/main.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/local_library/local_library_scanner.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as p;

class SavedStreamEntry {
  final String url;
  final String title;
  final Map<String, String> headers;
  final int lastPlayedAt;

  const SavedStreamEntry({
    required this.url,
    required this.title,
    required this.headers,
    required this.lastPlayedAt,
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'title': title,
        'headers': headers,
        'lastPlayedAt': lastPlayedAt,
      };

  factory SavedStreamEntry.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final parsedHeaders = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) {
        final key = k.toString().trim();
        final val = v.toString();
        if (key.isNotEmpty) parsedHeaders[key] = val;
      });
    }
    return SavedStreamEntry(
      url: (json['url'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      headers: parsedHeaders,
      lastPlayedAt: (json['lastPlayedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class LocalLibraryController extends GetxController {
  static LocalLibraryController get to => Get.isRegistered<LocalLibraryController>()
      ? Get.find<LocalLibraryController>()
      : Get.put(LocalLibraryController(), permanent: true);

  final RxList<OfflineMedia> animeEntries = <OfflineMedia>[].obs;
  final RxList<OfflineMedia> mangaEntries = <OfflineMedia>[].obs;
  final RxList<OfflineMedia> novelEntries = <OfflineMedia>[].obs;

  final RxList<LocalFolderGroup> animeFolders = <LocalFolderGroup>[].obs;
  final RxList<LocalFolderGroup> mangaFolders = <LocalFolderGroup>[].obs;
  final RxList<LocalFolderGroup> novelFolders = <LocalFolderGroup>[].obs;

  final RxBool isAllFoldersMode = false.obs;
  final RxList<SavedStreamEntry> streamHistory = <SavedStreamEntry>[].obs;

  final RxBool isScanning = false.obs;
  final RxDouble scanProgress = 0.0.obs;
  final RxString scanStatusFolder = ''.obs;
  final RxBool hasPermission = true.obs;
  final RxString defaultRootPath = ''.obs;
  final RxString searchQuery = ''.obs;

  final RxList<String> customAnimeFolders = <String>[].obs;
  final RxList<String> customMangaFolders = <String>[].obs;
  final RxList<String> customNovelFolders = <String>[].obs;

  final RxMap<ItemType, bool> defaultHiddenFromGallery = <ItemType, bool>{
    ItemType.anime: true,
    ItemType.manga: true,
    ItemType.novel: true,
  }.obs;
  final RxMap<String, bool> customFolderNoMedia = <String, bool>{}.obs;

  bool _hasScannedOnce = false;

  @override
  void onInit() {
    super.onInit();
    isAllFoldersMode.value = LocalLibraryPaths.isAllFoldersMode();
    _cleanupLegacyAutoFolders();
    _loadStreamHistory();
    _loadCachedSnapshot();
    _loadDefaultNoMediaPrefs();
    _loadCustomFolders();
    _initPaths();
  }

  void _cleanupLegacyAutoFolders() {
    final raw = LocalLibraryKeys.cachedScanSnapshot.get<String>('');
    var isV3 = false;
    if (raw.isNotEmpty) {
      try {
        final decoded = json.decode(raw);
        if (decoded is Map && decoded['version'] == 3) {
          isV3 = true;
        }
      } catch (_) {}
    }
    if (isV3) return;
    LocalLibraryPaths.setCustomFolders(ItemType.manga, const []);
    LocalLibraryPaths.setCustomFolders(ItemType.novel, const []);
    LocalLibraryKeys.cachedScanSnapshot.set('');
  }

  void _loadCachedSnapshot() {
    final raw = LocalLibraryKeys.cachedScanSnapshot.get<String>('');
    if (raw.isEmpty) return;
    try {
      final decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['version'] != 3) return;

      void restoreType(ItemType type, String key) {
        final section = decoded[key];
        if (section is! Map) return;
        final rawEntries = section['entries'] as List<dynamic>? ?? const [];
        final parsedEntries = <OfflineMedia>[];
        for (final item in rawEntries) {
          if (item is Map) {
            parsedEntries.add(
              OfflineMedia.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
        entriesForType(type).assignAll(parsedEntries);

        final rawFolders = section['folders'] as List<dynamic>? ?? const [];
        final parsedFolders = <LocalFolderGroup>[];
        for (final f in rawFolders) {
          if (f is! Map) continue;
          final fEntries = <OfflineMedia>[];
          for (final item in (f['entries'] as List<dynamic>? ?? const [])) {
            if (item is Map) {
              fEntries.add(
                OfflineMedia.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
          parsedFolders.add(LocalFolderGroup(
            path: (f['path'] ?? '').toString(),
            name: (f['name'] ?? '').toString(),
            type: type,
            entries: fEntries,
            isDefault: f['isDefault'] == true,
            isSelected: f['isSelected'] != false,
          ));
        }
        foldersForType(type).assignAll(parsedFolders);
      }

      restoreType(ItemType.anime, 'anime');
      restoreType(ItemType.manga, 'manga');
      restoreType(ItemType.novel, 'novel');
    } catch (_) {}
  }

  void _saveCachedSnapshot() {
    try {
      Map<String, dynamic> encodeType(ItemType type) => {
            'entries': entriesForType(type).map((e) => e.toJson()).toList(),
            'folders': foldersForType(type)
                .map((g) => {
                      'path': g.path,
                      'name': g.name,
                      'isDefault': g.isDefault,
                      'isSelected': g.isSelected,
                      'entries': g.entries.map((e) => e.toJson()).toList(),
                    })
                .toList(),
          };
      LocalLibraryKeys.cachedScanSnapshot.set(json.encode({
        'version': 3,
        'anime': encodeType(ItemType.anime),
        'manga': encodeType(ItemType.manga),
        'novel': encodeType(ItemType.novel),
      }));
    } catch (_) {}
  }

  void _loadStreamHistory() {
    final raw = LocalLibraryKeys.streamHistory.get<List<dynamic>>(<dynamic>[]);
    final loaded = <SavedStreamEntry>[];
    for (final item in raw) {
      try {
        if (item is String) {
          final decoded = json.decode(item);
          if (decoded is Map<String, dynamic>) {
            loaded.add(SavedStreamEntry.fromJson(decoded));
          }
        } else if (item is Map) {
          loaded.add(SavedStreamEntry.fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (_) {}
    }
    loaded.sort((a, b) => b.lastPlayedAt.compareTo(a.lastPlayedAt));
    streamHistory.assignAll(loaded);
  }

  void _persistStreamHistory() {
    LocalLibraryKeys.streamHistory
        .set(streamHistory.map((e) => json.encode(e.toJson())).toList());
  }

  void saveStreamToHistory({
    required String url,
    required String title,
    required Map<String, String> headers,
  }) {
    final cleanedUrl = url.trim();
    if (cleanedUrl.isEmpty) return;
    final updated = streamHistory.where((e) => e.url != cleanedUrl).toList();
    updated.insert(
      0,
      SavedStreamEntry(
        url: cleanedUrl,
        title: title.trim(),
        headers: Map<String, String>.from(headers),
        lastPlayedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (updated.length > 30) {
      updated.removeRange(30, updated.length);
    }
    streamHistory.assignAll(updated);
    _persistStreamHistory();
  }

  void removeStreamHistoryEntry(String url) {
    streamHistory.removeWhere((e) => e.url == url);
    _persistStreamHistory();
  }

  Future<void> _initPaths() async {
    defaultRootPath.value = await LocalLibraryPaths.resolveDefaultRootPath();
    hasPermission.value = await LocalLibraryPaths.hasStoragePermission();
    await refreshNoMediaStates();
  }

  void _loadDefaultNoMediaPrefs() {
    for (final type in ItemType.values) {
      defaultHiddenFromGallery[type] =
          LocalLibraryPaths.isDefaultHiddenFromGallery(type);
    }
  }

  Future<void> refreshNoMediaStates() async {
    _loadDefaultNoMediaPrefs();
    final updated = <String, bool>{};
    for (final type in ItemType.values) {
      for (final folder in customFoldersForType(type)) {
        final key = p.normalize(folder);
        updated[key] = await LocalLibraryPaths.hasNoMediaFile(key);
      }
    }
    customFolderNoMedia.assignAll(updated);
  }

  bool isDefaultHiddenFromGallery(ItemType type) =>
      defaultHiddenFromGallery[type] ??
      LocalLibraryPaths.isDefaultHiddenFromGallery(type);

  bool isCustomFolderHiddenFromGallery(String folder) =>
      customFolderNoMedia[p.normalize(folder)] ?? false;

  Future<void> setDefaultHiddenFromGallery(ItemType type, bool hide) async {
    LocalLibraryPaths.setDefaultHiddenFromGallery(type, hide);
    defaultHiddenFromGallery[type] = hide;
    final folder = await LocalLibraryPaths.resolveTypeSubfolder(type);
    await LocalLibraryPaths.setFolderNoMedia(
      folder,
      hide,
      createDirIfMissing: true,
    );
  }

  Future<void> setCustomFolderNoMedia(String folder, bool hide) async {
    final normalized = p.normalize(folder);
    final actualState =
        await LocalLibraryPaths.setFolderNoMedia(normalized, hide);
    customFolderNoMedia[normalized] = actualState;
  }

  void _loadCustomFolders() {
    customAnimeFolders
        .assignAll(LocalLibraryPaths.getCustomFolders(ItemType.anime));
    customMangaFolders
        .assignAll(LocalLibraryPaths.getCustomFolders(ItemType.manga));
    customNovelFolders
        .assignAll(LocalLibraryPaths.getCustomFolders(ItemType.novel));
  }

  RxList<LocalFolderGroup> foldersForType(ItemType type) => switch (type) {
        ItemType.anime => animeFolders,
        ItemType.manga => mangaFolders,
        ItemType.novel => novelFolders,
      };

  List<LocalFolderGroup> filteredFolders(ItemType type) {
    final list = foldersForType(type);
    final query = searchQuery.value.trim().toLowerCase();
    if (query.isEmpty) return list.toList();
    return list
        .where((g) =>
            g.name.toLowerCase().contains(query) ||
            g.entries.any((e) => (e.name ?? '').toLowerCase().contains(query)))
        .toList();
  }

  Future<void> setFolderScanMode(bool allFolders) async {
    if (isAllFoldersMode.value == allFolders) return;
    isAllFoldersMode.value = allFolders;
    LocalLibraryPaths.setAllFoldersMode(allFolders);
    if (allFolders && !hasPermission.value) {
      await requestPermissionAndScan();
      return;
    }
    await scanAll();
  }

  Future<void> selectAllFolders(ItemType type) async {
    final groups = foldersForType(type);
    final merged = List<String>.from(customFoldersForType(type));
    for (final group in groups) {
      if (!group.isDefault && !merged.contains(group.path)) {
        merged.add(group.path);
      }
    }
    LocalLibraryPaths.setCustomFolders(type, merged);
    _loadCustomFolders();
    await refreshNoMediaStates();
    await scanType(type);
  }

  Future<void> deselectAllCustomFolders(ItemType type) async {
    LocalLibraryPaths.setCustomFolders(type, const []);
    _loadCustomFolders();
    await refreshNoMediaStates();
    await scanType(type);
  }

  RxList<OfflineMedia> entriesForType(ItemType type) => switch (type) {
        ItemType.anime => animeEntries,
        ItemType.manga => mangaEntries,
        ItemType.novel => novelEntries,
      };

  RxList<String> customFoldersForType(ItemType type) => switch (type) {
        ItemType.anime => customAnimeFolders,
        ItemType.manga => customMangaFolders,
        ItemType.novel => customNovelFolders,
      };

  List<OfflineMedia> filteredEntries(ItemType type) {
    final list = entriesForType(type);
    final query = searchQuery.value.trim().toLowerCase();
    if (query.isEmpty) return list.toList();
    return list
        .where((e) => (e.name ?? '').toLowerCase().contains(query))
        .toList();
  }

  Future<void> requestPermissionAndScan() async {
    final granted = await LocalLibraryPaths.requestStoragePermission();
    hasPermission.value = granted;
    if (granted) {
      await LocalLibraryPaths.ensureDefaultFolders();
      await scanAll();
    }
  }

  Future<void> ensureInitializedScan() async {
    if (_hasScannedOnce) return;
    await scanAll();
  }

  Future<void> scanAll() async {
    if (isScanning.value) return;
    isScanning.value = true;
    scanProgress.value = 0.0;
    scanStatusFolder.value = '';
    try {
      defaultRootPath.value = await LocalLibraryPaths.resolveDefaultRootPath();
      hasPermission.value = await LocalLibraryPaths.hasStoragePermission();
      if (hasPermission.value) {
        await LocalLibraryPaths.ensureDefaultFolders();
      }

      final allMode = isAllFoldersMode.value;
      final anime = await LocalLibraryScanner.scanGrouped(
        ItemType.anime,
        allFolders: allMode,
        onProgress: (progress, folder) {
          scanProgress.value = (progress * 0.6).clamp(0.0, 1.0);
          scanStatusFolder.value = folder;
        },
      );
      final manga = await LocalLibraryScanner.scanGrouped(
        ItemType.manga,
        allFolders: false,
        onProgress: (progress, folder) {
          scanProgress.value = (0.6 + progress * 0.2).clamp(0.0, 1.0);
          scanStatusFolder.value = folder;
        },
      );
      final novel = await LocalLibraryScanner.scanGrouped(
        ItemType.novel,
        allFolders: false,
        onProgress: (progress, folder) {
          scanProgress.value = (0.8 + progress * 0.2).clamp(0.0, 1.0);
          scanStatusFolder.value = folder;
        },
      );

      animeEntries.assignAll(anime.entries);
      mangaEntries.assignAll(manga.entries);
      novelEntries.assignAll(novel.entries);
      animeFolders.assignAll(anime.folders);
      mangaFolders.assignAll(manga.folders);
      novelFolders.assignAll(novel.folders);
      _hasScannedOnce = true;
      _saveCachedSnapshot();

      await _syncScannedEntriesWithIsar([
        ...anime.entries,
        ...manga.entries,
        ...novel.entries,
      ]);
    } catch (e) {
      Logger.e('LocalLibraryController scanAll error: $e');
    } finally {
      scanProgress.value = 1.0;
      scanStatusFolder.value = '';
      isScanning.value = false;
    }
  }

  Future<void> scanType(ItemType type) async {
    if (isScanning.value) return;
    isScanning.value = true;
    scanProgress.value = 0.0;
    scanStatusFolder.value = '';
    try {
      if (hasPermission.value) {
        await LocalLibraryPaths.ensureDefaultFolders();
      }
      final scanned = await LocalLibraryScanner.scanGrouped(
        type,
        allFolders: type == ItemType.anime && isAllFoldersMode.value,
        onProgress: (progress, folder) {
          scanProgress.value = progress;
          scanStatusFolder.value = folder;
        },
      );
      final scannedIds = scanned.entries.map((e) => e.mediaId).toSet();
      final preservedPicked = entriesForType(type)
          .where((e) =>
              (e.mediaId?.contains('#') ?? false) &&
              !scannedIds.contains(e.mediaId))
          .toList();
      entriesForType(type).assignAll([...preservedPicked, ...scanned.entries]);
      foldersForType(type).assignAll(scanned.folders);
      _saveCachedSnapshot();
      await _syncScannedEntriesWithIsar(scanned.entries);
    } catch (e) {
      Logger.e('LocalLibraryController scanType error: $e');
    } finally {
      scanProgress.value = 1.0;
      scanStatusFolder.value = '';
      isScanning.value = false;
    }
  }

  Future<void> addCustomFolder(ItemType type, String path) async {
    final list = List<String>.from(customFoldersForType(type));
    if (!list.contains(path)) {
      list.add(path);
      LocalLibraryPaths.setCustomFolders(type, list);
      _loadCustomFolders();
      await refreshNoMediaStates();
      await scanType(type);
    }
  }

  Future<void> removeCustomFolder(ItemType type, String path) async {
    final list = List<String>.from(customFoldersForType(type))..remove(path);
    LocalLibraryPaths.setCustomFolders(type, list);
    _loadCustomFolders();
    await refreshNoMediaStates();
    await scanType(type);
  }

  OfflineMedia? findById(String mediaId) {
    for (final list in [animeEntries, mangaEntries, novelEntries]) {
      for (final item in list) {
        if (item.mediaId == mediaId) return item;
      }
    }
    return null;
  }

  Future<OfflineMedia?> findOrScanById(String mediaId, ItemType type) async {
    final existing = findById(mediaId);
    if (existing != null) return existing;
    await scanType(type);
    return findById(mediaId);
  }

  Future<void> syncSingleEntryWithIsar(OfflineMedia entry) async {
    await _syncScannedEntriesWithIsar([entry]);
  }

  Future<bool> deleteLocalEntry(OfflineMedia entry, ItemType type) async {
    final id = entry.mediaId ?? '';
    try {
      final roots = await LocalLibraryPaths.getAllScanFolders(type);
      final normalizedRoots = roots.map(p.normalize).toSet();

      Directory? targetDir;
      String? filePath;
      if (type == ItemType.anime) {
        filePath = entry.episodes?.firstOrNull?.link;
      } else {
        filePath = entry.chapters?.firstOrNull?.localPath ??
            entry.chapters?.firstOrNull?.link;
      }

      if (filePath != null && filePath.isNotEmpty) {
        final parentDir = Directory(p.dirname(filePath));
        final normParent = p.normalize(parentDir.path);
        if (!normalizedRoots.contains(normParent) &&
            await File(p.join(normParent, 'metadata.json')).exists()) {
          targetDir = parentDir;
        } else if (!normalizedRoots.contains(normParent)) {
          final grandParent = p.normalize(p.dirname(normParent));
          if (normalizedRoots.contains(grandParent)) {
            targetDir = parentDir;
          }
        }
      }

      if (targetDir == null) {
        final defaultSub =
            await LocalLibraryPaths.resolveTypeSubfolder(type);
        final rawTitle = id.contains('::') ? id.split('::').last : (entry.name ?? '');
        final cleanedTitle =
            rawTitle.trim().replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
        if (cleanedTitle.isNotEmpty) {
          final candidate = Directory(p.join(defaultSub, cleanedTitle));
          if (await candidate.exists()) {
            targetDir = candidate;
          }
        }
      }

      if (targetDir != null && await targetDir.exists()) {
        await targetDir.delete(recursive: true);
      }

      entriesForType(type).removeWhere((e) => e.mediaId == id);
      final updatedFolders = <LocalFolderGroup>[];
      for (final g in foldersForType(type)) {
        final remaining = g.entries.where((e) => e.mediaId != id).toList();
        if (remaining.isNotEmpty) {
          updatedFolders.add(LocalFolderGroup(
            path: g.path,
            name: g.name,
            type: g.type,
            entries: remaining,
            isDefault: g.isDefault,
            isSelected: g.isSelected,
          ));
        }
      }
      foldersForType(type).assignAll(updatedFolders);
      _saveCachedSnapshot();

      if (id.isNotEmpty) {
        await isar.writeTxn(() async {
          await isar.offlineMedias.filter().mediaIdEqualTo(id).deleteAll();
        });
      }
      return true;
    } catch (e) {
      Logger.e('LocalLibraryController deleteLocalEntry error: $e');
      return false;
    }
  }

  /// Refreshes any `local::...` entries already saved in the user's Library
  /// without touching their current progress or watched/read history.
  Future<void> _syncScannedEntriesWithIsar(List<OfflineMedia> scanned) async {
    if (scanned.isEmpty) return;
    try {
      await isar.writeTxn(() async {
        for (final entry in scanned) {
          final id = entry.mediaId;
          if (id == null) continue;
          final stored = await isar.offlineMedias
              .filter()
              .mediaIdEqualTo(id)
              .findFirst();
          if (stored == null) continue;

          stored
            ..name = entry.name
            ..english = entry.english
            ..jname = entry.jname
            ..poster =
                (entry.poster?.isNotEmpty ?? false) ? entry.poster : stored.poster
            ..cover = entry.cover ?? stored.cover
            ..totalEpisodes = entry.totalEpisodes ?? stored.totalEpisodes
            ..totalChapters = entry.totalChapters ?? stored.totalChapters
            ..episodes = entry.episodes ?? stored.episodes
            ..chapters = entry.chapters ?? stored.chapters
            ..serviceIndex = ServicesType.extensions.index;
          await isar.offlineMedias.put(stored);
        }
      });
    } catch (e) {
      Logger.w('LocalLibraryController sync Isar error: $e');
    }
  }
}
