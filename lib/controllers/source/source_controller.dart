import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:io';

import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/screens/search/source_search_page.dart';
import 'package:anymex/screens/settings/sub_settings/settings_extension_manager.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/common/search_bar.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/screens/extensions/widgets/plugin_manager.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    hide isar;
import 'package:anymex_extension_runtime_bridge/Services/Aniyomi/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';

import '../../main.dart';

SourceController get sourceController => Get.find<SourceController>();

class SourceController extends GetxController implements BaseService {
  ExtensionManager get _bridge => Get.find<ExtensionManager>();

  RxList<Source> get availableExtensions => _bridge.availableAnimeExtensions;
  RxList<Source> get availableMangaExtensions =>
      _bridge.availableMangaExtensions;
  RxList<Source> get availableNovelExtensions =>
      _bridge.availableNovelExtensions;

  RxList<Source> get installedExtensions => _bridge.installedAnimeExtensions;
  RxList<Source> get installedMangaExtensions =>
      _bridge.installedMangaExtensions;
  RxList<Source> get installedNovelExtensions =>
      _bridge.installedNovelExtensions;

  final activeSource = Rxn<Source>();
  final activeMangaSource = Rxn<Source>();
  final activeNovelSource = Rxn<Source>();
  final lastUpdatedSource = ''.obs;
  final RxInt extensionUpdatesCount = 0.obs;
  final RxSet<String> updatingSourceIds = <String>{}.obs;

  final Map<String, String> _activeTokens = {};
  final Map<String, Source> _activeTokenSources = {};

  Source? _sourceForTokenKey(String key) => switch (key) {
        'search' || 'detail' => activeSource.value,
        'manga_search' || 'manga_detail' => activeMangaSource.value,
        'novel_search' || 'novel_detail' => activeNovelSource.value,
        _ => null,
      };

  void cancelInProgress(String key) {
    if (_activeTokens.containsKey(key)) {
      final token = _activeTokens[key]!;
      // Cancel on the source that actually issued the token. During
      // auto-fallback the global active source may not be the one being
      // tried, so the recorded owner wins over the active-source routing.
      final source = _activeTokenSources.remove(key) ?? _sourceForTokenKey(key);
      source?.cancelRequest(token);
      _activeTokens.remove(key);
    }
  }

  void updateToken(String key, String token, {Source? source}) {
    cancelInProgress(key);
    _activeTokens[key] = token;
    final owner = source ?? _sourceForTokenKey(key);
    if (owner != null) {
      _activeTokenSources[key] = owner;
    }
  }

  final _animeSections = <Widget>[].obs;
  final _homeSections = <Widget>[].obs;
  final _mangaSections = <Widget>[].obs;
  final novelSections = <Widget>[].obs;

  final _widgetCache = <ItemType, Map<int, Widget>>{
    ItemType.anime: {},
    ItemType.manga: {},
    ItemType.novel: {},
  };

  final isExtensionsServiceAllowed = false.obs;
  final shouldShowExtensions = false.obs;

  final _pendingRebuilds = <ItemType>{};
  final _bridgeWorkers = <Worker>[];
  Timer? _rebuildTimer;
  Future<void>? _repoRefreshTask;
  bool _homeReady = false;

  final _extensionOrders = <ItemType, List<String>>{
    ItemType.anime: [],
    ItemType.manga: [],
    ItemType.novel: [],
  };

  void _refreshVisibility() {
    shouldShowExtensions.value = installedExtensions.isNotEmpty ||
        installedMangaExtensions.isNotEmpty ||
        installedNovelExtensions.isNotEmpty;
  }

  void saveRepoSettings() => _refreshVisibility();

  List<String> getExtensionOrder(ItemType type) =>
      List.unmodifiable(_extensionOrders[type] ?? []);

  void saveExtensionOrder(ItemType type, List<String> orderedIds) {
    _extensionOrders[type] = List.from(orderedIds);
    final key = _orderKeyFor(type);
    KvHelper.set(key.name, orderedIds);
    _applyOrderToInstalledList(type, orderedIds);
    _rebuildSectionsOrder(type, orderedIds);
  }

  void _applyOrderToInstalledList(ItemType type, List<String> orderedIds) {
    final list = _installedFor(type);
    final current = list.toList();
    if (current.isEmpty || orderedIds.isEmpty) return;

    final orderMap = <String, int>{};
    for (var i = 0; i < orderedIds.length; i++) {
      orderMap[orderedIds[i]] = i;
    }

    bool isSorted = true;
    for (int i = 0; i < current.length - 1; i++) {
      final aIdx =
          orderMap[current[i].id?.toString() ?? ''] ?? orderedIds.length;
      final bIdx =
          orderMap[current[i + 1].id?.toString() ?? ''] ?? orderedIds.length;
      if (aIdx > bIdx) {
        isSorted = false;
        break;
      }
    }

    if (isSorted) return;

    final sorted = List<Source>.from(current)
      ..sort((a, b) {
        final aIdx = orderMap[a.id?.toString() ?? ''] ?? orderedIds.length;
        final bIdx = orderMap[b.id?.toString() ?? ''] ?? orderedIds.length;
        return aIdx.compareTo(bIdx);
      });

    list.assignAll(sorted);
  }

  void _rebuildSectionsOrder(ItemType type, List<String> orderedIds) {
    final cache = _widgetCache[type]!;
    if (cache.isEmpty) return;

    final sections = _sectionsFor(type);
    final orderMap = <String, int>{};
    for (var i = 0; i < orderedIds.length; i++) {
      orderMap[orderedIds[i]] = i;
    }

    final sortedEntries = cache.entries.toList()
      ..sort((a, b) {
        final aIdx = orderMap[a.key.toString()] ?? orderedIds.length;
        final bIdx = orderMap[b.key.toString()] ?? orderedIds.length;
        return aIdx.compareTo(bIdx);
      });

    sections.value = [
      if (cache.isNotEmpty && type != ItemType.novel)
        CustomSearchBar(
          disableIcons: true,
          onSubmitted: (v) => SourceSearchPage(initialTerm: v, type: type).go(),
        ),
      ...sortedEntries.map((e) => e.value),
    ];
  }

  SourceKeys _orderKeyFor(ItemType type) => switch (type) {
        ItemType.anime => SourceKeys.animeExtensionOrder,
        ItemType.manga => SourceKeys.mangaExtensionOrder,
        ItemType.novel => SourceKeys.novelExtensionOrder,
      };

  void _loadExtensionOrders() {
    for (final type in ItemType.values) {
      final key = _orderKeyFor(type);
      final stored = KvHelper.get<List<dynamic>>(key.name, defaultVal: []);
      _extensionOrders[type] = stored.map((e) => e.toString()).toList();
    }
  }

  List<Source> applyCustomOrder(ItemType type, List<Source> sources) {
    final order = _extensionOrders[type] ?? [];
    if (order.isEmpty) return sources;

    final orderMap = <String, int>{};
    for (var i = 0; i < order.length; i++) {
      orderMap[order[i]] = i;
    }

    final sorted = List<Source>.from(sources);
    sorted.sort((a, b) {
      final aIdx = orderMap[a.id?.toString() ?? ''] ?? order.length;
      final bIdx = orderMap[b.id?.toString() ?? ''] ?? order.length;
      return aIdx.compareTo(bIdx);
    });
    return sorted;
  }

  @override
  void onInit() {
    super.onInit();
    _loadExtensionOrders();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (!isClosed) {
          _initialize();
        }
      });
    });
  }

  @override
  void onClose() {
    _rebuildTimer?.cancel();
    for (final worker in _bridgeWorkers) {
      worker.dispose();
    }
    _bridgeWorkers.clear();
    super.onClose();
  }

  Future<void> _initialize() async {
    _bridgeWorkers.addAll([
      ever(installedExtensions, (_) {
        _applyOrderToInstalledList(
            ItemType.anime, _extensionOrders[ItemType.anime] ?? []);
        _scheduleRebuild(ItemType.anime);
      }),
      ever(installedMangaExtensions, (_) {
        _applyOrderToInstalledList(
            ItemType.manga, _extensionOrders[ItemType.manga] ?? []);
        _scheduleRebuild(ItemType.manga);
      }),
      ever(installedNovelExtensions, (_) {
        _applyOrderToInstalledList(
            ItemType.novel, _extensionOrders[ItemType.novel] ?? []);
        _scheduleRebuild(ItemType.novel);
      }),
    ]);

    await initExtensions();
    if (Get.find<ServiceHandler>().serviceType.value ==
        ServicesType.extensions) {
      fetchHomePage();
    }
    Future.delayed(const Duration(seconds: 8), () {
      if (isClosed) return;
      unawaited(checkForUpdates());
      unawaited(checkBridgeUpdate());
    });
  }

  void _scheduleRebuild(ItemType type) {
    _refreshVisibility();
    if (!_homeReady) return;

    _pendingRebuilds.add(type);
    _rebuildTimer?.cancel();
    _rebuildTimer = Timer(const Duration(milliseconds: 150), () {
      for (final t in _pendingRebuilds) {
        _syncSections(t);
      }
      _pendingRebuilds.clear();
    });
  }

  RxList<Source> _installedFor(ItemType t) => switch (t) {
        ItemType.anime => installedExtensions,
        ItemType.manga => installedMangaExtensions,
        ItemType.novel => installedNovelExtensions,
      };

  RxList<Source> _availableFor(ItemType t) => switch (t) {
        ItemType.anime => availableExtensions,
        ItemType.manga => availableMangaExtensions,
        ItemType.novel => availableNovelExtensions,
      };

  RxList<Widget> _sectionsFor(ItemType t) => switch (t) {
        ItemType.anime => _animeSections,
        ItemType.manga => _mangaSections,
        ItemType.novel => novelSections,
      };

  List<Source> getInstalledExtensions(ItemType type) => _installedFor(type);
  List<Source> getAvailableExtensions(ItemType type) => _availableFor(type);

  Future<void> initExtensions({bool refresh = true}) async {
    try {
      _loadExtensionOrders();
      _restoreActiveSources();
      _refreshVisibility();
      unawaited(checkForUpdates());
    } catch (e) {
      Logger.i('Error initializing extensions: $e');
    }
  }

  void _restoreActiveSources() {
    activeSource.value =
        _restore(installedExtensions, SourceKeys.activeSourceId);
    activeMangaSource.value =
        _restore(installedMangaExtensions, SourceKeys.activeMangaSourceId);
    activeNovelSource.value =
        _restore(installedNovelExtensions, SourceKeys.activeNovelSourceId);
  }

  Source? findSourceById(String id, ItemType type) {
    final list = _installedFor(type);
    for (final s in list) {
      if (s.id?.toString() == id) return s;
      if (s is ASource && s.langs != null) {
        final sub = s.langs!
            .firstWhereOrNull((subSource) => subSource.id?.toString() == id);
        if (sub != null) return sub;
      }
    }
    return null;
  }

  Source? _restore(RxList<Source> list, SourceKeys key) {
    final id = KvHelper.get<String>(key.name, defaultVal: '');
    if (id.isEmpty) return list.firstOrNull;

    final itemType = list.firstOrNull?.itemType;
    if (itemType != null) {
      final restored = findSourceById(id, itemType);
      if (restored != null) return restored;
    }
    return list.firstWhereOrNull((s) => s.id?.toString() == id) ??
        list.firstOrNull;
  }

  void setActiveSource(Source source, {String? mediaId}) {
    final (rx, key, tag) = switch (source.itemType) {
      ItemType.anime => (activeSource, SourceKeys.activeSourceId, 'ANIME'),
      ItemType.manga => (
          activeMangaSource,
          SourceKeys.activeMangaSourceId,
          'MANGA'
        ),
      ItemType.novel => (
          activeNovelSource,
          SourceKeys.activeNovelSourceId,
          'NOVEL'
        ),
      _ => (activeSource, SourceKeys.activeSourceId, 'ANIME'),
    };

    if (rx.value?.id != source.id) {
      final (searchKey, detailKey) = switch (tag) {
        'ANIME' => ('search', 'detail'),
        'NOVEL' => ('novel_search', 'novel_detail'),
        _ => ('manga_search', 'manga_detail'),
      };
      cancelInProgress(searchKey);
      cancelInProgress(detailKey);
    }

    rx.value = source;
    KvHelper.set(key.name, source.id.toString());
    if (mediaId != null) {
      DynamicKeys.stickySource.set(mediaId, source.id.toString());
    }
    lastUpdatedSource.value = tag;
  }

  Source? getSavedSource(String mediaId, ItemType type) {
    final savedId = DynamicKeys.stickySource.get<String?>(mediaId);
    if (savedId == null) return null;

    return findSourceById(savedId, type);
  }

  Source? getActiveSourceForType(ItemType type) => switch (type) {
        ItemType.anime => activeSource.value,
        ItemType.manga => activeMangaSource.value,
        ItemType.novel => activeNovelSource.value,
      };

  /// Ordered, de-duplicated list of extensions to try for [type] when the
  /// details page auto-falls-back: sticky saved source for this title first,
  /// then [preferred], then the active source, then every installed
  /// extension (already in the user's custom order). `ASource` parents with
  /// language sub-sources are expanded into their sub-sources.
  ///
  /// When the user has turned auto-fallback off (Service Settings →
  /// Service Overrides), only the single chosen extension ([preferred],
  /// else the sticky/active source) is returned.
  List<Source> getSourceFallbackCandidates(
    ItemType type, {
    Source? preferred,
    String? mediaId,
  }) =>
      buildSourceFallbackOrder(
        installed: _installedFor(type),
        sticky: mediaId == null ? null : getSavedSource(mediaId, type),
        preferred: preferred,
        active: getActiveSourceForType(type),
        fallbackEnabled: General.autoFallbackAcrossExtensions.get<bool>(true),
      );

  static List<Source> buildSourceFallbackOrder({
    required List<Source> installed,
    Source? sticky,
    Source? preferred,
    Source? active,
    bool fallbackEnabled = true,
  }) {
    if (!fallbackEnabled) {
      final single = preferred ?? sticky ?? active;
      return single == null ? <Source>[] : [single];
    }

    final ordered = <Source>[];

    bool isSameSource(Source a, Source b) =>
        identical(a, b) ||
        (a.id != null &&
            a.id!.isNotEmpty &&
            a.id == b.id &&
            a.runtimeType == b.runtimeType &&
            a.managerId == b.managerId);

    void add(Source? source) {
      if (source == null) return;
      if (ordered.any((existing) => isSameSource(existing, source))) return;
      ordered.add(source);
    }

    void addExpanded(Source source) {
      if (source is ASource && (source.langs?.isNotEmpty ?? false)) {
        source.langs!.forEach(add);
      } else {
        add(source);
      }
    }

    add(sticky);
    add(preferred);
    add(active);
    installed.forEach(addExpanded);
    return ordered;
  }

  void savePreferredSource(String titleId, String sourceId) {
    DynamicKeys.stickySource.set(titleId, sourceId);
  }

  String? getPreferredSource(String titleId) {
    return DynamicKeys.stickySource.get<String?>(titleId);
  }

  Source? getExtensionByValue(String value, {String? mediaId}) =>
      _activateByName(installedExtensions, value, activeSource,
          SourceKeys.activeSourceId, 'ANIME',
          mediaId: mediaId);

  Source? getMangaExtensionByName(String name, {String? mediaId}) =>
      _activateByName(installedMangaExtensions, name, activeMangaSource,
          SourceKeys.activeMangaSourceId, 'MANGA',
          mediaId: mediaId);

  Source? getNovelExtensionByName(String name, {String? mediaId}) =>
      _activateByName(installedNovelExtensions, name, activeNovelSource,
          SourceKeys.activeNovelSourceId, 'NOVEL',
          mediaId: mediaId);

  Source? _activateByName(
    List<Source> sources,
    String name,
    Rxn<Source> rx,
    SourceKeys key,
    String tag, {
    String? mediaId,
  }) {
    print('Activating extension by name: $name');
    Source? match = sources.firstWhereOrNull(
      (s) =>
          s.id?.toString() == name ||
          '${s.name}-${s.lang?.toUpperCase()}-${s.runtimeType}' == name ||
          s.name == name,
    );

    if (match == null) {
      for (final s in sources) {
        if (s is ASource && s.langs != null) {
          final sub = s.langs!.firstWhereOrNull((subSource) =>
              subSource.id?.toString() == name ||
              '${subSource.name}-${subSource.lang?.toUpperCase()}-${subSource.runtimeType}' ==
                  name ||
              subSource.name == name);
          if (sub != null) {
            match = sub;
            break;
          }
        }
      }
    }

    if (match != null) {
      if (rx.value?.id != match.id) {
        final (searchKey, detailKey) = switch (tag) {
          'ANIME' => ('search', 'detail'),
          'NOVEL' => ('novel_search', 'novel_detail'),
          _ => ('manga_search', 'manga_detail'),
        };
        cancelInProgress(searchKey);
        cancelInProgress(detailKey);
      }
      rx.value = match;
      KvHelper.set(key.name, match.id.toString());
      if (mediaId != null) {
        DynamicKeys.stickySource.set(mediaId, match.id.toString());
      }
      lastUpdatedSource.value = tag;
      return match;
    }
    return null;
  }

  Future<void> fetchRepos() async {
    final activeTask = _repoRefreshTask;
    if (activeTask != null) {
      await activeTask;
      return;
    }

    final task = _refreshRepos();
    _repoRefreshTask = task;

    try {
      await task;
    } finally {
      if (identical(_repoRefreshTask, task)) {
        _repoRefreshTask = null;
      }
    }
  }

  Future<void> _refreshRepos() async {
    await _bridge.refreshExtensions(refreshAvailableSource: true);
    await initExtensions();
  }

  Future<void> refreshSourceState(Source source) async {
    final type = source.itemType;
    if (type == null) return;

    final managerId = getSourceManager(source).id;
    await _bridge.refreshManagerType(managerId, type,
        refreshAvailableSource: false);
    await initExtensions();
  }

  @override
  RxList<Widget> animeWidgets(BuildContext context) =>
      [Obx(() => Column(children: _animeSections))].obs;

  @override
  RxList<Widget> homeWidgets(BuildContext context) => [
        Obx(() => Column(children: _homeSections.value))
      ].obs;

  @override
  RxList<Widget> mangaWidgets(BuildContext context) => [
        Obx(() => Column(children: [..._mangaSections, ...novelSections]))
      ].obs;

  @override
  RxList<Widget> novelWidgets(BuildContext context) =>
      [Obx(() => Column(children: novelSections))].obs;

  @override
  bool get isDataLoaded => _homeReady;

  @override
  void clearState() {
    novelSections.clear();
    _animeSections.clear();
    _mangaSections.clear();
    _homeSections.clear();
  }

  @override
  Future<void> fetchHomePage() async {
    try {
      _buildOfflineSections();
      _homeReady = true;
    } catch (e) {
      Logger.i('Error in fetchHomePage: $e');
      errorSnackBar(Get.context!.l10n.failedToFetchDataFromSources);
    }
  }

  void _buildOfflineSections() {
    final idx = ServicesType.extensions.index;
    final animeLibrary = isar.offlineMedias
        .filter()
        .serviceIndexEqualTo(idx)
        .mediaTypeIndexEqualTo(1)
        .findAllSync()
        .where((e) => !LocalLibraryPaths.isLocalMediaId(e.mediaId))
        .toList();
    final mangaLibrary = isar.offlineMedias
        .filter()
        .serviceIndexEqualTo(idx)
        .mediaTypeIndexEqualTo(0)
        .findAllSync()
        .where((e) => !LocalLibraryPaths.isLocalMediaId(e.mediaId))
        .toList();

    _homeSections.value = [
      buildSection(
        'Continue Watching',
        animeLibrary,
        variant: DataVariant.offline,
      ),
      buildSection(
        'Continue Reading',
        mangaLibrary,
        variant: DataVariant.offline,
        type: ItemType.manga,
      ),
    ];
  }

  void _syncSections(ItemType type) {
    return;
  }

  Future<void> initNovelExtensions() async {
    if (_widgetCache[ItemType.novel]!.isNotEmpty) return;
    _syncSections(ItemType.novel);
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final isAnime = lastUpdatedSource.value == 'ANIME';
    final source = isAnime ? activeSource.value! : activeMangaSource.value!;
    final data = await source.methods.getDetail(XMedia.withUrl(params.id));

    final map = data.toJson();
    map['id'] = params.id;
    cacheController.addCache(map, ServicesType.extensions);
    return Media.froXMedia(data, isAnime ? ItemType.anime : ItemType.manga)
      ..sourceId = source.id;
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final source =
        params.isManga ? activeMangaSource.value : activeSource.value;
    final type = params.isManga ? ItemType.manga : ItemType.anime;
    return (await source!.methods.search(params.query, params.page, []))
        .list
        .map((e) => Media.froXMedia(e, type)..sourceId = source.id)
        .toList();
  }

  bool isExtensionNewerVersion(String? installed, String? latest) {
    if (installed == null || latest == null) return false;
    if (installed.isEmpty || latest.isEmpty) return false;

    String clean(String v) =>
        v.toLowerCase().replaceAll(RegExp(r'[^0-9.]'), '');
    final installedClean = clean(installed);
    final latestClean = clean(latest);

    if (installedClean.isEmpty || latestClean.isEmpty) return false;

    final installedParts =
        installedClean.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final latestParts =
        latestClean.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final maxLength = installedParts.length > latestParts.length
        ? installedParts.length
        : latestParts.length;

    for (var index = 0; index < maxLength; index++) {
      final installedPart =
          index < installedParts.length ? installedParts[index] : 0;
      final latestPart = index < latestParts.length ? latestParts[index] : 0;

      if (latestPart > installedPart) return true;
      if (latestPart < installedPart) return false;
    }
    return false;
  }

  bool extensionHasUpdate(Source source) {
    if (source.hasUpdate == true) return true;
    final type = source.itemType;
    if (type == null) return false;
    final availableList = getAvailableExtensions(type);
    final pkgName = source is ASource ? source.pkgName : null;
    final available = availableList.firstWhereOrNull((s) {
      if (s.runtimeType != source.runtimeType) return false;
      if (pkgName != null &&
          pkgName.isNotEmpty &&
          s is ASource &&
          s.pkgName == pkgName) {
        return true;
      }
      if (s.id?.toString() == source.id?.toString() &&
          s.id != null &&
          s.id!.isNotEmpty) {
        return true;
      }
      return s.name != null && s.name!.isNotEmpty && s.name == source.name;
    });
    if (available == null) return false;
    return isExtensionNewerVersion(source.version, available.version);
  }

  Future<void> checkBridgeUpdate() async {
    try {
      if (Platform.isAndroid &&
          await AnymeXRuntimeBridge.isLoadedFromStorage()) {
        return;
      }
      final manager = PluginManager();
      final latestRelease = await manager.fetchLatestRelease();
      if (latestRelease != null) {
        final installed = manager.installedVersion;
        if (installed.isNotEmpty &&
            manager.isNewerVersion(installed, latestRelease.tagName)) {
          infoSnackBar(
            Get.context!.l10n.extensionBridgeUpdateAvailable(latestRelease.tagName),
            title: Get.context!.l10n.bridgeUpdateAvailable,
            onTap: () {
              navigate(() => const SettingsExtensionManager());
            },
          );
        }
      }
    } catch (e) {
      Logger.e('Error checking for bridge updates on startup: $e');
    }
  }

  Future<void> checkForUpdates() async {
    try {
      final updatesCount = [
        ...installedExtensions,
        ...installedMangaExtensions,
        ...installedNovelExtensions
      ].where((s) => extensionHasUpdate(s)).length;

      extensionUpdatesCount.value = updatesCount;
    } catch (e) {
      Logger.e('Error checking for updates: $e');
    }
  }
}
