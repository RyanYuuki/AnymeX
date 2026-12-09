import 'package:anymex/controllers/service_handler/service_handler.dart';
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

class LocalLibraryController extends GetxController {
  static LocalLibraryController get to => Get.isRegistered<LocalLibraryController>()
      ? Get.find<LocalLibraryController>()
      : Get.put(LocalLibraryController(), permanent: true);

  final RxList<OfflineMedia> animeEntries = <OfflineMedia>[].obs;
  final RxList<OfflineMedia> mangaEntries = <OfflineMedia>[].obs;
  final RxList<OfflineMedia> novelEntries = <OfflineMedia>[].obs;

  final RxBool isScanning = false.obs;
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
    _loadDefaultNoMediaPrefs();
    _loadCustomFolders();
    _initPaths();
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
    try {
      defaultRootPath.value = await LocalLibraryPaths.resolveDefaultRootPath();
      hasPermission.value = await LocalLibraryPaths.hasStoragePermission();
      if (hasPermission.value) {
        await LocalLibraryPaths.ensureDefaultFolders();
      }

      final anime = await LocalLibraryScanner.scanType(ItemType.anime);
      final manga = await LocalLibraryScanner.scanType(ItemType.manga);
      final novel = await LocalLibraryScanner.scanType(ItemType.novel);

      animeEntries.assignAll(anime);
      mangaEntries.assignAll(manga);
      novelEntries.assignAll(novel);
      _hasScannedOnce = true;

      await _syncScannedEntriesWithIsar([...anime, ...manga, ...novel]);
    } catch (e) {
      Logger.e('LocalLibraryController scanAll error: $e');
    } finally {
      isScanning.value = false;
    }
  }

  Future<void> scanType(ItemType type) async {
    if (isScanning.value) return;
    isScanning.value = true;
    try {
      if (hasPermission.value) {
        await LocalLibraryPaths.ensureDefaultFolders();
      }
      final scanned = await LocalLibraryScanner.scanType(type);
      entriesForType(type).assignAll(scanned);
      await _syncScannedEntriesWithIsar(scanned);
    } catch (e) {
      Logger.e('LocalLibraryController scanType error: $e');
    } finally {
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
