import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/stats/stats_tracker.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/controllers/sync/cloud/cloud_sync_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/rate_and_complete_dialog.dart';
import 'package:anymex/services/local_library/local_archive_service.dart';
import 'package:anymex/services/volume_key_handler.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_toast.dart';
import 'package:anymex/widgets/subsampling_scale_image_view/subsampling_image_provider.dart';
import 'package:anymex/utils/shaders.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'package:anymex/services/upscale/page_upscale_service.dart';
import 'package:anymex/services/upscale/mode_chains.dart';
import 'package:photo_view/photo_view.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../models/reader/tap_zones.dart';
import '../../../repositories/tap_zone_repository.dart';

enum LoadingState { loading, loaded, error }

enum MangaPageViewMode {
  continuous,
  paged,
}

enum MangaPageViewDirection {
  up,
  down,
  left,
  right;

  Axis get axis {
    return switch (this) {
      MangaPageViewDirection.up => Axis.vertical,
      MangaPageViewDirection.down => Axis.vertical,
      MangaPageViewDirection.left => Axis.horizontal,
      MangaPageViewDirection.right => Axis.horizontal,
    };
  }

  bool get reversed => switch (this) {
        MangaPageViewDirection.up => true,
        MangaPageViewDirection.down => false,
        MangaPageViewDirection.left => true,
        MangaPageViewDirection.right => false,
      };
}

enum DualPageMode {
  off,
  auto,
  force;

  @override
  String toString() => switch (this) {
        DualPageMode.off => 'Off',
        DualPageMode.auto => Get.context!.l10n.orientationAutoLandscape,
        DualPageMode.force => Get.context!.l10n.forceAlways,
      };
}

class ReaderPage {
  final PageUrl? page1;
  final PageUrl? page2;
  final Chapter? chapter;
  final bool isTransition;
  final bool isNextTransition;

  bool get isSpread => page2 != null;
  int get pageCount => isTransition ? 0 : (isSpread ? 2 : 1);

  ReaderPage({
    this.page1,
    this.page2,
    this.chapter,
    this.isTransition = false,
    this.isNextTransition = true,
  });
}

class ReaderController extends GetxController with WidgetsBindingObserver {
  late Media media;
  late List<Chapter> chapterList;
  final Rxn<Chapter> currentChapter = Rxn();
  final Rxn<Chapter> savedChapter = Rxn();
  final RxList<PageUrl> pageList = RxList();
  final RxString activeMusicKey = ''.obs;
  final RxList<ReaderPage> spreads = RxList();
  late ServicesType serviceHandler;
  final bool shouldTrack;
  final bool isPreview;

  ReaderController({
    required this.shouldTrack,
    this.isPreview = false,
  });

  factory ReaderController.preview() {
    final c = ReaderController(shouldTrack: false, isPreview: true);
    c.media = Media(
      id: '0',
      title: Get.context!.l10n.attackOnTitan,
      poster: '',
      serviceType: ServicesType.anilist,
    );
    c.chapterList = [Chapter(number: 138), Chapter(number: 139, title: Get.context!.l10n.freedom, totalPages: 24)];
    c.currentChapter.value = c.chapterList.last;
    c.pageList.value = List.generate(24, (_) => PageUrl(''));
    c.currentPageIndex.value = 6;
    c.showControls.value = true;
    c.loadingState.value = LoadingState.loaded;
    return c;
  }

  final SourceController sourceController = Get.find<SourceController>();
  final OfflineStorageController offlineStorageController =
      Get.find<OfflineStorageController>();
  final RxInt currentPageIndex = 1.obs;
  final RxInt currentSpreadIndex = 0.obs;
  final RxDouble pageWidthMultiplier = 1.0.obs;
  final RxDouble scrollSpeedMultiplier = 1.0.obs;
  final Map<String, double> pageAspectRatios = {};

  void updatePageAspectRatio(String url, double width, double height) {
    if (width > 0 && height > 0) {
      pageAspectRatios[url] = width / height;
    }
  }

  ItemScrollController? itemScrollController;
  ScrollOffsetController? scrollOffsetController;
  ItemPositionsListener? itemPositionsListener;
  final TapZoneRepository _tapRepo = TapZoneRepository();
  final Rx<TapZoneLayout> pagedProfile = TapZoneLayout.defaultPaged.obs;
  final Rx<TapZoneLayout> pagedVerticalProfile =
      TapZoneLayout.defaultPagedVertical.obs;
  final Rx<TapZoneLayout> webtoonHorizontalProfile =
      TapZoneLayout.defaultWebtoonHorizontal.obs;
  final Rx<TapZoneLayout> webtoonProfile = TapZoneLayout.defaultWebtoon.obs;
  final RxBool tapZonesEnabled = true.obs;
  final RxBool activeTapIsWebtoon = false.obs;
  final RxBool activeTapIsVertical = false.obs;
  ScrollOffsetListener? scrollOffsetListener;
  PhotoViewController? photoViewController;
  PageController? pageController;
  final RxBool spacedPages = false.obs;
  final RxBool overscrollToChapter = true.obs;
  final defaultWidth = 400.obs;
  final defaultSpeed = 300.obs;
  RxInt preloadPages = 5.obs;
  RxBool showPageIndicator = false.obs;
  RxBool showCommentsButton = true.obs;
  final RxDouble bottomControlsHeight = 0.0.obs;
  final Rx<MangaPageViewMode> readingLayout = MangaPageViewMode.continuous.obs;
  final Rx<MangaPageViewDirection> readingDirection =
      MangaPageViewDirection.down.obs;
  final Rx<DualPageMode> dualPageMode = DualPageMode.off.obs;
  final RxBool cropImages = false.obs;
  final RxBool fitToScreen = false.obs;
  final RxBool volumeKeysEnabled = false.obs;
  final RxBool invertVolumeKeys = false.obs;
  final RxBool autoScrollEnabled = false.obs;
  final RxBool showAutoScrollControls = false.obs;
  final RxDouble autoScrollSpeed = 3.0.obs;
  Timer? _autoScrollTimer;
  Timer? _autoScrollResumeTimer;
  Timer? _positionDebounceTimer;
  static const Duration _autoScrollResumeDebounce = Duration(milliseconds: 300);
  final RxBool showControls = true.obs;
  final RxBool showChapters = false.obs;
  final RxBool showSettings = false.obs;
  final RxBool showComments = false.obs;
  final RxBool preferChaptersSheet = false.obs;
  final RxBool preferSettingsSheet = false.obs;
  final Rx<LoadingState> loadingState = LoadingState.loading.obs;
  final RxString errorMessage = ''.obs;
  final Map<int, double> imageHeights = {};
  final totalOffset = 0.0.obs;
  final RxBool customBrightnessEnabled = false.obs;
  final RxInt customBrightnessValue = 0.obs;
  final RxBool colorFilterEnabled = false.obs;
  final RxInt colorFilterValue = 0x00000000.obs;
  final RxInt colorFilterMode = 0.obs;
  final RxBool enhanceColorsEnabled = false.obs;
  final RxString enhanceColorsProfile = 'manhwa'.obs;
  final RxBool grayscaleEnabled = false.obs;
  final RxBool invertColorsEnabled = false.obs;
  final RxInt readerTheme = 1.obs;
  final RxBool keepScreenOn = true.obs;
  final RxBool alwaysShowChapterTransition = false.obs;
  final RxBool longPressPageActionsEnabled = true.obs;
  final RxBool autoWebtoonMode = false.obs;
  final RxBool navigateByNumber = false.obs;
  final RxBool skipReadChapters = false.obs;
  final RxBool skipDuplicateChapters = false.obs;
  bool _wasAlreadyCompletedAndRated = false;
  final Set<int> _trackedCompletedChapters = {};
  Future<dynamic>? _routeCompleted;

  void attachRouteCompletion(Future<dynamic>? routeCompleted) {
    _routeCompleted = routeCompleted;
  }
  final RxBool displayRefreshEnabled = false.obs;
  final RxInt displayRefreshDurationMs = 200.obs;
  final RxInt displayRefreshInterval = 1.obs;
  final RxString displayRefreshColor = 'black'.obs;
  final RxInt imageFilterQuality = 2.obs;
  final RxBool upscalingEnabled = false.obs;
  final RxString selectedUpscalerShader = 'Manga: Crisp Lines'.obs;
  final RxString upscalerProfile = 'MID-END'.obs;
  final RxDouble upscalerSharpness = 1.0.obs;
  final RxBool upscalerDenoise = true.obs;
  final RxList<String> customGlslShaders = <String>[].obs;
  final RxBool showingTransition = false.obs;
  final RxBool transitionIsNext = true.obs;
  final Rx<Chapter?> transitionTargetChapter = Rx<Chapter?>(null);

  bool get isDualPage {
    switch (dualPageMode.value) {
      case DualPageMode.off:
        return false;
      case DualPageMode.force:
        return true;
      case DualPageMode.auto:
        if (readingLayout.value == MangaPageViewMode.continuous) return false;
        final size = MediaQuery.sizeOf(Get.context!);
        return size.width > 600;
    }
  }

  void toggleDualPageMode(DualPageMode mode) {
    dualPageMode.value = mode;
    savePreferences();
    _computeSpreads();
  }

  void _computeSpreads() {
    if (pageList.isEmpty) return;

    final current = currentChapter.value;
    if (current == null) return;

    final List<ReaderPage> newSpreads = [];

    if (overscrollToChapter.value && canGoPrev.value) {
      newSpreads.add(ReaderPage(
        page1: null,
        isTransition: true,
        isNextTransition: false,
        chapter: current,
      ));
    }

    if (!isDualPage) {
      for (var page in pageList) {
        newSpreads.add(ReaderPage(page1: page, chapter: current));
      }
    } else {
      for (int i = 0; i < pageList.length; i += 2) {
        final page1 = pageList[i];
        final page2 = (i + 1 < pageList.length) ? pageList[i + 1] : null;
        newSpreads
            .add(ReaderPage(page1: page1, page2: page2, chapter: current));
      }
    }

    if (overscrollToChapter.value) {
      newSpreads.add(ReaderPage(
        page1: null,
        isTransition: true,
        isNextTransition: true,
        chapter: current,
      ));
    }

    spreads.assignAll(newSpreads);
    _syncPageToSpread();
  }

  String _getChapterKey(Chapter? chapter) {
    if (chapter == null) return '';
    if (chapter.link != null && chapter.link!.isNotEmpty) {
      return chapter.link!;
    }
    if (chapter.localPath != null && chapter.localPath!.isNotEmpty) {
      return chapter.localPath!;
    }
    return chapter.number?.toString() ?? '';
  }

  bool _hasLocalChapterSource(Chapter? chapter) {
    final localPath = chapter?.localPath;
    if (localPath == null || localPath.isEmpty) return false;
    return Directory(localPath).existsSync() ||
        (File(localPath).existsSync() &&
            LocalArchiveService.isMangaArchive(localPath));
  }

  Future<List<PageUrl>> _fetchChapterPages(Chapter chapter) async {
    final localPath = chapter.localPath;
    if (localPath != null && localPath.isNotEmpty) {
      if (Directory(localPath).existsSync()) {
        final paths =
            LocalArchiveService.listSortedImagesInDirectory(localPath);
        return paths.map((imgPath) => PageUrl(imgPath)).toList();
      }
      if (File(localPath).existsSync() &&
          LocalArchiveService.isMangaArchive(localPath)) {
        final extracted =
            await LocalArchiveService.extractMangaArchiveToTemp(localPath);
        return extracted.map((imgPath) => PageUrl(imgPath)).toList();
      }
    }
    final activeSource = sourceController.activeMangaSource.value;
    if (chapter.link != null &&
        chapter.link!.isNotEmpty &&
        activeSource != null) {
      return await activeSource.methods
          .getPageList(XEpisode(episodeNumber: '1', url: chapter.link!));
    }
    return [];
  }

  final RxSet<String> loadingChapterLinks = <String>{}.obs;
  DateTime? _lastInlineLoadTime;

  Future<void> loadNextChapterInline() async {
    if (!overscrollToChapter.value || _isNavigating) return;

    final now = DateTime.now();
    if (_lastInlineLoadTime != null &&
        now.difference(_lastInlineLoadTime!) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastInlineLoadTime = now;

    final lastLoaded =
        loadedChapters.isNotEmpty ? loadedChapters.last : currentChapter.value;
    if (lastLoaded == null) return;

    final curIdx = _findChapterIndex(lastLoaded);
    if (curIdx == -1) return;

    final nextIdx = getNextChapterIndex(curIdx);
    if (nextIdx == -1) return;

    final nextChapterObj = chapterList[nextIdx];
    final nextChapterKey = _getChapterKey(nextChapterObj);
    if (loadedChapters.contains(nextChapterObj) ||
        (nextChapterKey.isNotEmpty && loadingChapterLinks.contains(nextChapterKey))) {
      return;
    }

    if (nextChapterKey.isNotEmpty) {
      loadingChapterLinks.add(nextChapterKey);
    }

    try {
      final nextPages = await _fetchChapterPages(nextChapterObj);
      if (nextPages.isEmpty) {
        if (nextChapterKey.isNotEmpty) {
          loadingChapterLinks.remove(nextChapterKey);
        }
        return;
      }

      loadedChapterPages[nextChapterKey] = nextPages;

      final List<ReaderPage> newSpreads = [];
      if (!isDualPage) {
        for (var page in nextPages) {
          newSpreads.add(ReaderPage(page1: page, chapter: nextChapterObj));
        }
      } else {
        for (int i = 0; i < nextPages.length; i += 2) {
          final page1 = nextPages[i];
          final page2 = (i + 1 < nextPages.length) ? nextPages[i + 1] : null;
          newSpreads.add(
              ReaderPage(page1: page1, page2: page2, chapter: nextChapterObj));
        }
      }

      newSpreads.add(ReaderPage(
        page1: null,
        isTransition: true,
        isNextTransition: true,
        chapter: nextChapterObj,
      ));

      spreads.addAll(newSpreads);
      loadedChapters.add(nextChapterObj);
      _preloadPagesList(nextPages, 0, preloadPages.value,
          precacheOriginIndex: 0);
    } catch (e) {
      if (kDebugMode) {
        print("Error loading next chapter inline: $e");
      }
    } finally {
      if (nextChapterKey.isNotEmpty) {
        loadingChapterLinks.remove(nextChapterKey);
      }
    }
  }

  Future<void> loadPreviousChapterInline() async {
    return;
  }

  void _syncPageToSpread() {
    if (readingLayout.value == MangaPageViewMode.paged &&
        pageController != null &&
        pageController!.hasClients) {
      int spreadIndex = 0;
      int accumulatedPages = 0;

      for (int i = 0; i < spreads.length; i++) {
        if (spreads[i].isTransition) continue;
        accumulatedPages += spreads[i].pageCount;
        if (accumulatedPages >= currentPageIndex.value) {
          spreadIndex = i;
          break;
        }
      }

      pageController!.jumpToPage(spreadIndex);
    }
  }

  RxBool canGoNext = false.obs;
  RxBool canGoPrev = false.obs;
  final RxBool isOverscrolling = false.obs;
  final RxDouble overscrollProgress = 0.0.obs;
  final RxBool isOverscrollingNext = true.obs;
  bool _isNavigating = false;
  final RxList<Chapter> loadedChapters = RxList();
  final Map<String, List<PageUrl>> loadedChapterPages = {};

  late Worker _rpcWorker;
  late Worker _pageRpcWorker;
  Timer? _rpcPageDebounceTimer;
  final VolumeKeyHandler _volumeKeyHandler = VolumeKeyHandler();
  StreamSubscription? _volumeSubscription;
  Timer? _statsTimer;

  void _startStatsTimer() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (media.mediaType == ItemType.manga || media.mediaType == ItemType.novel) {
        Get.find<StatsTracker>().logRead(
          media.id,
          media.title,
          1,
          chaptersCompleted: 0,
          type: media.mediaType == ItemType.novel ? 'novel' : 'manga',
          poster: media.poster,
          cover: media.cover,
        );
      }
    });
  }

  void _stopStatsTimer() {
    _statsTimer?.cancel();
    _statsTimer = null;
  }

  @override
  void onInit() {
    super.onInit();
    if (isPreview) {
      showControls.value = true;
      return;
    }
    WakelockPlus.enable();
    WidgetsBinding.instance.addObserver(this);
    _performSave(reason: 'Page opened');
    _startStatsTimer();

    _rpcWorker = ever(currentChapter, (chapter) {
      if (chapter == null || !Get.isRegistered<DiscordRPCController>()) return;
      DiscordRPCController.instance.updateMangaPresence(
          manga: media,
          chapter: chapter,
          totalChapters: chapterList.length.toString(),
          currentPage: 1,
          totalPages: chapter.totalPages ?? 1);
    });

    _pageRpcWorker = ever(currentPageIndex, (index) {
      _rpcPageDebounceTimer?.cancel();
      _rpcPageDebounceTimer = Timer(const Duration(seconds: 10), () {
        if (isClosed || currentChapter.value == null) return;
        if (!Get.isRegistered<DiscordRPCController>()) return;
        final totalPages = pageList.isNotEmpty
            ? pageList.length
            : (currentChapter.value!.totalPages ?? 1);
        DiscordRPCController.instance.updateMangaPresence(
          manga: media,
          chapter: currentChapter.value!,
          totalChapters: chapterList.length.toString(),
          currentPage: index + 1,
          totalPages: totalPages,
        );
      });
    });

    ever(readingLayout, (_) => _computeSpreads());
    ever(currentPageIndex, (_) => _syncActiveMusicKey());
    _loadTapZones();
  }

  void _loadTapZones() {
    pagedProfile.value = _tapRepo.getPagedLayout();
    pagedVerticalProfile.value = _tapRepo.getPagedVerticalLayout();
    webtoonProfile.value = _tapRepo.getWebtoonLayout();
    webtoonHorizontalProfile.value = _tapRepo.getWebtoonHorizontalLayout();
    tapZonesEnabled.value = _tapRepo.getTapZonesEnabled();
    activeTapIsWebtoon.value = _tapRepo.getActiveIsWebtoon();
    activeTapIsVertical.value = _tapRepo.getActiveIsVertical();
  }

  void _enableVolumeKeys() {
    _volumeKeyHandler.enableInterception();
    _volumeSubscription?.cancel();
    _volumeSubscription = _volumeKeyHandler.volumeEvents.listen((event) {
      _handleVolumeEvent(event);
    });
  }

  void _handleVolumeEvent(String event) {
    if (Get.isBottomSheetOpen == true ||
        Get.isDialogOpen == true ||
        Get.isOverlaysOpen == true) {
      return;
    }

    if (showControls.value) {
      toggleControls();
      return;
    }

    if (event == 'up') {
      if (invertVolumeKeys.value) {
        navigateForward();
      } else {
        navigateBackward();
      }
    } else if (event == 'down') {
      if (invertVolumeKeys.value) {
        navigateBackward();
      } else {
        navigateForward();
      }
    }
  }

  void _disableVolumeKeys() {
    _volumeKeyHandler.disableInterception();
    _volumeSubscription?.cancel();
    _volumeSubscription = null;
  }

  void navigateForward() {
    final isReversed = readingDirection.value.reversed;

    if (readingLayout.value == MangaPageViewMode.continuous) {
      final double offset = (Get.height * 0.7) * scrollSpeedMultiplier.value;

      scrollOffsetController?.animateScroll(
        offset: isReversed ? -offset : offset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      if (isReversed) {
        pageController?.previousPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      } else {
        pageController?.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  void navigateBackward() {
    final isReversed = readingDirection.value.reversed;

    if (readingLayout.value == MangaPageViewMode.continuous) {
      final double offset = (Get.height * 0.7) * scrollSpeedMultiplier.value;

      scrollOffsetController?.animateScroll(
        offset: isReversed ? offset : -offset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      if (isReversed) {
        pageController?.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      } else {
        pageController?.previousPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  void toggleVolumeKeys() {
    volumeKeysEnabled.value = !volumeKeysEnabled.value;
    if (volumeKeysEnabled.value) {
      _enableVolumeKeys();
    } else {
      _disableVolumeKeys();
    }
    savePreferences();
  }

  void pauseVolumeKeys() {
    _disableVolumeKeys();
  }

  void resumeVolumeKeys() {
    if (volumeKeysEnabled.value) {
      _enableVolumeKeys();
    }
  }

  @override
  void onClose() {
    if (isPreview) {
      super.onClose();
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    PageUpscaleService.instance.cancelAll();

    _performFinalSave();

    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateMediaPresence(
        media: media,
      );
    }

    _rpcPageDebounceTimer?.cancel();
    _pageRpcWorker.dispose();
    _rpcWorker.dispose();
    WakelockPlus.disable();
    _disableVolumeKeys();

    pageController?.dispose();
    _autoScrollResumeTimer?.cancel();
    _stopAutoScroll(fromClose: true);
    _stopStatsTimer();
    _positionDebounceTimer?.cancel();
    _mouseResetTimer?.cancel();
    super.onClose();
}

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.paused:
        Logger.i('App paused - saving reading progress');
        _performSave(reason: 'App paused');
        _stopStatsTimer();
        break;
      case AppLifecycleState.detached:
        Logger.i('App detached - performing final save');
        _performFinalSave();
        _stopStatsTimer();
        break;
      case AppLifecycleState.resumed:
        Logger.i('App resumed');
        if (volumeKeysEnabled.value) {
          _enableVolumeKeys();
        }
        _startStatsTimer();
        break;
      case AppLifecycleState.inactive:
        _performSave(reason: "App inactive");
        Logger.i('App inactive');
        _stopStatsTimer();
        break;
      case AppLifecycleState.hidden:
        Logger.i('App hidden - saving progress');
        _performSave(reason: 'App hidden');
        _disableVolumeKeys();
        _stopStatsTimer();
        break;
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();

    if (dualPageMode.value == DualPageMode.auto) {
      Future.delayed(const Duration(milliseconds: 200), () {
        _computeSpreads();
      });
    }
  }

  void _performSave(
      {required String reason, Chapter? manualChapter, int? manualPage}) {
    try {
      if (!_canSaveProgress(
          manualChapter: manualChapter, manualPage: manualPage)) {
        Logger.i('Cannot save progress - invalid state ($reason)');
        return;
      }

      Logger.i('Saving reading progress - reason: $reason');
      _saveTracking(manualChapter: manualChapter, manualPage: manualPage);
    } catch (e) {
      Logger.i('Error during save ($reason): ${e.toString()}');
    }
  }

  void _performFinalSave() {
    try {
      if (!_canSaveProgress()) {
        Logger.i('Cannot perform final save - invalid state');
        return;
      }

      Logger.i('Performing final save');
      _saveTracking(syncToCloud: false);
      final chapter = currentChapter.value;
      if (chapter == null) return;

      unawaited(_syncCloudProgressOnExit(chapter));

      if (!shouldTrack) return;
      final completed = _syncOnlineChapterProgress(chapter);
      if (completed && chapter.number != null) {
        final currNum = chapter.number!;
        final hasNextChapter = chapterList
            .any((item) => item.number != null && item.number! > currNum);
        _maybePromptCompletionRating(currNum.toInt(), hasNextChapter);
      }
    } catch (e) {
      Logger.i('Error during final save: ${e.toString()}');
    }
  }

  bool _syncOnlineChapterProgress(
    Chapter chapter, {
    int? pageOverride,
    int? totalPagesOverride,
  }) {
    if (!shouldTrack) return false;
    final currNum = chapter.number;
    if (currNum == null) return false;

    final chapterKey = _getChapterKey(chapter);
    final totalPgs = totalPagesOverride ??
        chapter.totalPages ??
        loadedChapterPages[chapterKey]?.length ??
        (currentChapter.value == chapter ? pageList.length : null) ??
        0;
    final pageNum = pageOverride ?? chapter.pageNumber;
    if (pageNum == null || totalPgs <= 0) return false;

    final isChapterComplete = pageNum >= totalPgs ||
        pageNum >= totalPgs - 1 ||
        (pageNum / totalPgs) >= 0.95;
    if (!isChapterComplete) return false;

    final int newProgress = currNum.toInt();
    if (!_trackedCompletedChapters.add(newProgress)) {
      return true;
    }

    final hasNextChapter = chapterList
        .any((item) => item.number != null && item.number! > currNum);

    final isExtension = media.serviceType == ServicesType.extensions;
    if (isExtension) {
      if (Get.isRegistered<TrackBindingController>() &&
          Get.find<TrackBindingController>().hasAnyBinding(media.id)) {
        unawaited(Get.find<TrackBindingController>()
            .pushProgress(
              media.id,
              newProgress,
              isAnime: false,
              canMarkComplete: true,
              hasNextItem: hasNextChapter,
              mediaStatus: media.status,
            )
            .catchError(
                (e) => Logger.i('Extension manga tracking failed: $e')));
      }
      return true;
    }

    final auth = Get.find<ServiceHandler>();
    final currentItem = auth.mangaList.firstWhereOrNull(
        (m) => m.id == media.id || m.mediaListId == media.id);
    final currentStatus =
        (auth.onlineService.currentMedia.value.watchingStatus ??
                currentItem?.watchingStatus)
            ?.toUpperCase();
    final isPlanning =
        currentStatus == 'PLANNING' || currentStatus == 'PLAN_TO_READ';
    final targetStatus = resolveTrackedListStatus(
      currentListStatus: currentStatus,
      progress: newProgress,
      totalCountRaw: media.totalChapters,
      fallbackTotalCountRaw: currentItem?.totalEpisodes,
      mediaStatus: media.status,
      hasNextItem: hasNextChapter,
      canMarkComplete: true,
    );
    final int currentOnlineProgress = int.tryParse(
            auth.onlineService.currentMedia.value.episodeCount ??
                currentItem?.episodeCount ??
                '0') ??
        0;
    if (newProgress > currentOnlineProgress ||
        (isPlanning && newProgress >= 1) ||
        (targetStatus == 'COMPLETED' && currentStatus != 'COMPLETED')) {
      auth.onlineService.updateListEntry(UpdateListEntryParams(
          listId: media.id,
          status: targetStatus,
          progress: newProgress,
          syncIds: [media.idMal],
          isAnime: false));
      if (auth.onlineService.currentMedia.value.id == media.id) {
        auth.onlineService.currentMedia.value.episodeCount =
            newProgress.toString();
        auth.onlineService.currentMedia.value.watchingStatus = targetStatus;
        auth.onlineService.currentMedia.refresh();
      }
      if (Get.isRegistered<TrackBindingController>()) {
        unawaited(Get.find<TrackBindingController>()
            .pushExtraBindings(
              media,
              newProgress,
              isAnime: false,
              status: targetStatus == 'COMPLETED' ? 'COMPLETED' : null,
              canMarkComplete: true,
              hasNextItem: hasNextChapter,
              mediaStatus: media.status,
            )
            .catchError((e) => Logger.i('Extra manga tracking failed: $e')));
      }
    }
    return true;
  }

  void _markTransitionChapterComplete(ReaderPage spread) {
    if (!spread.isTransition || !spread.isNextTransition) return;
    final chapter = spread.chapter ?? currentChapter.value;
    if (chapter == null) return;
    final key = _getChapterKey(chapter);
    final total = chapter.totalPages ??
        loadedChapterPages[key]?.length ??
        pageList.length;
    if (total <= 0) return;
    chapter.totalPages = total;
    chapter.pageNumber = total;
    if (currentChapter.value == chapter && currentPageIndex.value < total) {
      currentPageIndex.value = total;
    }
    _syncOnlineChapterProgress(
      chapter,
      pageOverride: total,
      totalPagesOverride: total,
    );
  }

  void _maybePromptCompletionRating(int progress, bool hasNextChapter) {
    if (isPreview) return;
    RateAndCompleteDialog.maybeScheduleAfterExit(
      media: media,
      progress: progress,
      isAnime: false,
      hasNextItem: hasNextChapter,
      alreadyCompletedAndRated: _wasAlreadyCompletedAndRated,
      routeCompleted: _routeCompleted,
    );
  }

  Future<void> _syncCloudProgressOnExit(Chapter chapter) async {
    final syncCtrl = Get.isRegistered<GistSyncController>()
        ? Get.find<GistSyncController>()
        : null;
    if (syncCtrl == null) {
      return;
    }

    final shouldRemove = syncCtrl.autoDeleteCompletedOnExit.value &&
        _hasFinishedCurrentMedia(chapter);

    await syncCtrl.syncChapterProgressOnExit(
      mediaId: media.id,
      malId: media.idMal,
      mediaType: media.mediaType == ItemType.novel ? 'novel' : 'manga',
      chapter: chapter,
      isCompleted: shouldRemove,
    );

    final cloudSync = Get.isRegistered<CloudSyncController>()
        ? Get.find<CloudSyncController>()
        : null;
    if (cloudSync != null &&
        cloudSync.isConnected.value &&
        cloudSync.autoSyncOnExit.value) {
      cloudSync.scheduleAutoSync();
    }
  }

  bool _hasFinishedCurrentMedia(Chapter chapter) {
    final chapterNumber = chapter.number;
    final pageNumber = chapter.pageNumber;
    final totalPages = chapter.totalPages;

    if (chapterNumber == null ||
        pageNumber == null ||
        totalPages == null ||
        totalPages <= 0) {
      return false;
    }

    final isChapterComplete = pageNumber >= totalPages ||
        pageNumber >= totalPages - 1 ||
        (pageNumber / totalPages) >= 0.95;

    if (!isChapterComplete) return false;

    final totalChapters = double.tryParse(media.totalChapters ?? '');
    if (totalChapters != null && totalChapters > 0) {
      return chapterNumber >= totalChapters;
    }

    for (final item in chapterList) {
      final itemNumber = item.number;
      if (itemNumber != null && itemNumber > chapterNumber) {
        return false;
      }
    }
    return chapterList.isNotEmpty;
  }

  bool _canSaveProgress({Chapter? manualChapter, int? manualPage}) {
    final chapter = manualChapter ?? currentChapter.value;
    final page = manualPage ?? currentPageIndex.value;
    return chapter != null && _isValidPageNumber(page) && pageList.isNotEmpty;
  }

  void _saveTracking({
    Chapter? manualChapter,
    int? manualPage,
    bool syncToCloud = true,
  }) {
    final chapter = manualChapter ?? currentChapter.value;
    if (chapter == null) return;

    if (chapter.title == null || chapter.title!.isEmpty) {
      final matched = chapterList.firstWhereOrNull((c) =>
          (c.localPath != null && c.localPath!.isNotEmpty && c.localPath == chapter.localPath) ||
          (c.link != null && c.link!.isNotEmpty && c.link == chapter.link) ||
          (c.number != null && c.number == chapter.number));
      if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
        chapter.title = matched.title;
      }
    }

    final page = manualPage ?? currentPageIndex.value;

    if (_isValidPageNumber(page)) {
      chapter.pageNumber = page;
    }

    offlineStorageController.addOrUpdateManga(media, chapterList, chapter);
    offlineStorageController.addOrUpdateReadChapter(
      media.id,
      chapter,
      syncToCloud: syncToCloud,
    );
  }

  void toggleChapters() {
    showChapters.value = !showChapters.value;
  }

  void toggleSettings() {
    final next = !showSettings.value;
    showSettings.value = next;
    if (next) showComments.value = false;
  }

  void toggleComments() {
    final next = !showComments.value;
    showComments.value = next;
    if (next) showSettings.value = false;
  }

  void startAutoScrollMode() {
    showAutoScrollControls.value = true;
    if (!autoScrollEnabled.value) {
      autoScrollEnabled.value = true;
      _startAutoScroll();
      savePreferences();
    }
  }

  void stopAutoScrollMode() {
    showAutoScrollControls.value = false;
    if (autoScrollEnabled.value) {
      autoScrollEnabled.value = false;
      _stopAutoScroll();
      savePreferences();
    }
  }

  void toggleAutoScroll() {
    autoScrollEnabled.value = !autoScrollEnabled.value;
    if (autoScrollEnabled.value) {
      showAutoScrollControls.value = true;
      _startAutoScroll();
    } else {
      _stopAutoScroll();
    }
    savePreferences();
  }

  void setAutoScrollSpeed(double speed) {
    autoScrollSpeed.value = speed;
    if (autoScrollEnabled.value) {
      _stopAutoScroll();
      _startAutoScroll();
    }
    savePreferences();
  }

  void _startAutoScroll() {
    _stopAutoScroll();
    if (readingLayout.value == MangaPageViewMode.continuous) {
      final pixelsPerSecond = Get.height / autoScrollSpeed.value;
      const double maxOffset = 500000.0;
      final durationMs = (maxOffset / pixelsPerSecond * 1000).toInt();

      final isReversed = readingDirection.value.reversed;
      scrollOffsetController?.animateScroll(
        offset: isReversed ? -maxOffset : maxOffset,
        duration: Duration(milliseconds: durationMs),
        curve: Curves.linear,
      );

      _autoScrollTimer = Timer(Duration(milliseconds: durationMs), () {
        if (autoScrollEnabled.value) {
          _startAutoScroll();
        }
      });
    } else {
      _autoScrollTimer = Timer.periodic(
        Duration(milliseconds: (autoScrollSpeed.value * 1000).toInt()),
        (_) {
          if (!autoScrollEnabled.value) {
            _stopAutoScroll();
            return;
          }
          navigateForward();
        },
      );
    }
  }

  void _stopAutoScroll({bool fromClose = false}) {
    if (_autoScrollTimer != null) {
      _autoScrollTimer!.cancel();
      _autoScrollTimer = null;
      if (!fromClose &&
          !isClosed &&
          readingLayout.value == MangaPageViewMode.continuous &&
          itemScrollController?.isAttached == true) {
        try {
          scrollOffsetController?.animateScroll(
            offset: 0,
            duration: const Duration(milliseconds: 10),
            curve: Curves.linear,
          );
        } catch (_) {}
      }
    }
  }

  void navigateToChapter(int index,
      {bool initialAtBottom = false, bool restoreSavedPage = true}) async {
    if (index < 0 || index >= chapterList.length) return;

    _positionDebounceTimer?.cancel();
    _mouseResetTimer?.cancel();
    _isNavigating = true;
    _resetOverscroll();

    final oldChapter = currentChapter.value;
    final oldPage = currentPageIndex.value;
    final oldTotal = oldChapter?.totalPages ??
        loadedChapterPages[_getChapterKey(oldChapter)]?.length ??
        pageList.length;

    Future.microtask(() {
      _performSave(
          reason: 'Chapter navigation',
          manualChapter: oldChapter,
          manualPage: oldPage);
      if (oldChapter != null) {
        _syncOnlineChapterProgress(
          oldChapter,
          pageOverride: oldPage,
          totalPagesOverride: oldTotal,
        );
      }
    });

    currentChapter.value = chapterList[index];
    currentPageIndex.value = initialAtBottom ? 999999 : 1;

    final chapter = currentChapter.value;
    final hasLocal = _hasLocalChapterSource(chapter);
    final hasLink = chapter?.link != null && chapter!.link!.isNotEmpty;
    if (chapter != null && (hasLocal || hasLink)) {
      await fetchImages(
        chapter.link ?? chapter.localPath ?? '',
        initialAtBottom: initialAtBottom,
        restoreSavedPage: restoreSavedPage,
      );
    } else {
      _isNavigating = false;
    }
  }

  void forceSave() {
    _performSave(reason: 'Manual save');
  }

  bool _isValidPageNumber(int pageNumber) {
    return pageNumber > 0 && pageNumber <= pageList.length;
  }

  void _safelyUpdateChapterPageNumber(int pageNumber) {
    final chapter = currentChapter.value;
    if (chapter != null && _isValidPageNumber(pageNumber)) {
      chapter.pageNumber = pageNumber;
    }
  }

  void _safelyUpdateTotalPages(int totalPages) {
    final chapter = currentChapter.value;
    if (chapter != null && totalPages > 0) {
      chapter.totalPages = totalPages;
    }
  }

  void _initializeControllers() {
    itemScrollController = ItemScrollController();
    scrollOffsetController = ScrollOffsetController();
    itemPositionsListener = ItemPositionsListener.create();
    scrollOffsetListener = ScrollOffsetListener.create();
    pageController = PageController(initialPage: 0);
    _setupPositionListener();
    _setupScrollListener();
  }

  void _syncActiveMusicKey() {
    final idx = currentPageIndex.value - 1;
    if (idx >= 0 && idx < pageList.length) {
      final key = pageList[idx].musicKey ?? '';
      if (activeMusicKey.value != key) {
        activeMusicKey.value = key;
      }
    } else if (activeMusicKey.value.isNotEmpty) {
      activeMusicKey.value = '';
    }
  }

  void _applySourceReadingMode() {
    final mode = media.readingMode?.trim().toLowerCase();
    if (mode == null || mode.isEmpty) return;
    if (mode.contains('webtoon') ||
        mode.contains('continuous') ||
        mode.contains('vertical')) {
      readingLayout.value = MangaPageViewMode.continuous;
      readingDirection.value = MangaPageViewDirection.down;
    } else if (mode.contains('right_to_left') ||
        mode.contains('rtl') ||
        mode == 'manga') {
      readingLayout.value = MangaPageViewMode.paged;
      readingDirection.value = MangaPageViewDirection.left;
    } else if (mode.contains('left_to_right') ||
        mode.contains('ltr') ||
        mode.contains('single')) {
      readingLayout.value = MangaPageViewMode.paged;
      readingDirection.value = MangaPageViewDirection.right;
    }
  }

  void _getPreferences() {
    readingLayout.value =
        MangaPageViewMode.values[ReaderKeys.readingLayout.get<int>(0)];
    readingDirection.value =
        MangaPageViewDirection.values[ReaderKeys.readingDirection.get<int>(1)];
    pageWidthMultiplier.value = ReaderKeys.imageWidth.get<double>(1);
    scrollSpeedMultiplier.value = ReaderKeys.scrollSpeed.get<double>(1);
    spacedPages.value = ReaderKeys.spacedPages.get<bool>(false);
    overscrollToChapter.value = ReaderKeys.overscrollToChapter.get<bool>(true);
    preloadPages.value = ReaderKeys.preloadPages.get<int>(3);
    showPageIndicator.value = ReaderKeys.showPageIndicator.get<bool>(false);
    showCommentsButton.value = ReaderKeys.showCommentsButton.get<bool>(true);
    autoScrollEnabled.value = false;
    showAutoScrollControls.value = false;
    autoScrollSpeed.value = ReaderKeys.autoScrollSpeed.get<double>(3.0);
    cropImages.value = ReaderKeys.cropImages.get<bool>(false);
    fitToScreen.value = ReaderKeys.fitToScreen.get<bool>(false);
    volumeKeysEnabled.value = ReaderKeys.volumeKeysEnabled.get<bool>(false);
    invertVolumeKeys.value = ReaderKeys.invertVolumeKeys.get<bool>(false);

    final dualPageVal = ReaderKeys.dualPageMode.get<int?>();
    if (dualPageVal != null) {
      dualPageMode.value = DualPageMode.values[dualPageVal];
    }

    final modeIndex = ReaderKeys.readingLayout.get<int?>();
    if (modeIndex != null) {
      readingLayout.value = MangaPageViewMode.values[modeIndex];
    } else {
      _applySourceReadingMode();
    }

    customBrightnessEnabled.value =
        ReaderKeys.customBrightnessEnabled.get<bool>(false);
    customBrightnessValue.value = ReaderKeys.customBrightnessValue.get<int>(0);
    colorFilterEnabled.value = ReaderKeys.colorFilterEnabled.get<bool>(false);
    colorFilterValue.value = ReaderKeys.colorFilterValue.get<int>(0);
    colorFilterMode.value = ReaderKeys.colorFilterMode.get<int>(0);
    enhanceColorsEnabled.value =
        ReaderKeys.enhanceColorsEnabled.get<bool>(false);
    enhanceColorsProfile.value =
        ReaderKeys.enhanceColorsProfile.get<String>('manhwa');
    grayscaleEnabled.value = ReaderKeys.grayscaleEnabled.get<bool>(false);
    invertColorsEnabled.value = ReaderKeys.invertColorsEnabled.get<bool>(false);
    readerTheme.value = ReaderKeys.readerTheme.get<int>(1);
    keepScreenOn.value = ReaderKeys.keepScreenOn.get<bool>(true);
    alwaysShowChapterTransition.value =
        ReaderKeys.alwaysShowChapterTransition.get<bool>(false);
    longPressPageActionsEnabled.value =
        ReaderKeys.longPressPageActionsEnabled.get<bool>(true);
    autoWebtoonMode.value = ReaderKeys.autoWebtoonMode.get<bool>(false);
    navigateByNumber.value = ReaderKeys.navigateByNumber.get<bool>(false);
    skipReadChapters.value = ReaderKeys.skipReadChapters.get<bool>(false);
    skipDuplicateChapters.value =
        ReaderKeys.skipDuplicateChapters.get<bool>(false);
    displayRefreshEnabled.value =
        ReaderKeys.displayRefreshEnabled.get<bool>(false);
    displayRefreshDurationMs.value =
        ReaderKeys.displayRefreshDurationMs.get<int>(200);
    displayRefreshInterval.value =
        ReaderKeys.displayRefreshInterval.get<int>(1);
    displayRefreshColor.value =
        ReaderKeys.displayRefreshColor.get<String>('black');
    imageFilterQuality.value = ReaderKeys.imageFilterQuality.get<int>(2);
    upscalingEnabled.value = ReaderKeys.upscalingEnabled.get<bool>(false);
    final savedShader =
        ReaderKeys.upscalerShader.get<String>('Manga: Crisp Lines');
    selectedUpscalerShader.value = (savedShader.contains('Anime4K') ||
            !superResolutionPresets.any((p) => p.id == savedShader))
        ? 'Manga: Crisp Lines'
        : savedShader;
    upscalerProfile.value =
        ReaderKeys.upscalerProfile.get<String>('MID-END');
    upscalerSharpness.value =
        ReaderKeys.upscalerSharpness.get<double>(1.0);
    upscalerDenoise.value =
        ReaderKeys.upscalerDenoise.get<bool>(true);
    final customList = ReaderKeys.customGlslShaders.get<List<String>?>();
    if (customList != null) {
      customGlslShaders.assignAll(customList);
    }

    if (!keepScreenOn.value) WakelockPlus.disable();

    if (volumeKeysEnabled.value) {
      _enableVolumeKeys();
    }
  }

  void _savePreferences() {
    if (!(autoWebtoonMode.value && _isWebtoon)) {
      ReaderKeys.readingLayout.set(readingLayout.value.index);
      ReaderKeys.readingDirection.set(readingDirection.value.index);
    }
    ReaderKeys.imageWidth.set(pageWidthMultiplier.value);
    ReaderKeys.scrollSpeed.set(scrollSpeedMultiplier.value);
    ReaderKeys.spacedPages.set(spacedPages.value);
    ReaderKeys.overscrollToChapter.set(overscrollToChapter.value);
    ReaderKeys.preloadPages.set(preloadPages.value);
    ReaderKeys.showPageIndicator.set(showPageIndicator.value);
    ReaderKeys.showCommentsButton.set(showCommentsButton.value);
    ReaderKeys.autoScrollEnabled.set(false);
    ReaderKeys.autoScrollSpeed.set(autoScrollSpeed.value);
    ReaderKeys.cropImages.set(cropImages.value);
    ReaderKeys.fitToScreen.set(fitToScreen.value);
    ReaderKeys.volumeKeysEnabled.set(volumeKeysEnabled.value);
    ReaderKeys.invertVolumeKeys.set(invertVolumeKeys.value);
    ReaderKeys.dualPageMode.set(dualPageMode.value.index);
    ReaderKeys.customBrightnessEnabled.set(customBrightnessEnabled.value);
    ReaderKeys.customBrightnessValue.set(customBrightnessValue.value);
    ReaderKeys.colorFilterEnabled.set(colorFilterEnabled.value);
    ReaderKeys.colorFilterValue.set(colorFilterValue.value);
    ReaderKeys.colorFilterMode.set(colorFilterMode.value);
    ReaderKeys.enhanceColorsEnabled.set(enhanceColorsEnabled.value);
    ReaderKeys.enhanceColorsProfile.set(enhanceColorsProfile.value);
    ReaderKeys.grayscaleEnabled.set(grayscaleEnabled.value);
    ReaderKeys.invertColorsEnabled.set(invertColorsEnabled.value);
    ReaderKeys.readerTheme.set(readerTheme.value);
    ReaderKeys.keepScreenOn.set(keepScreenOn.value);
    ReaderKeys.alwaysShowChapterTransition
        .set(alwaysShowChapterTransition.value);
    ReaderKeys.longPressPageActionsEnabled
        .set(longPressPageActionsEnabled.value);
    ReaderKeys.autoWebtoonMode.set(autoWebtoonMode.value);
    ReaderKeys.navigateByNumber.set(navigateByNumber.value);
    ReaderKeys.skipReadChapters.set(skipReadChapters.value);
    ReaderKeys.skipDuplicateChapters.set(skipDuplicateChapters.value);
    ReaderKeys.displayRefreshEnabled.set(displayRefreshEnabled.value);
    ReaderKeys.displayRefreshDurationMs.set(displayRefreshDurationMs.value);
    ReaderKeys.displayRefreshInterval.set(displayRefreshInterval.value);
    ReaderKeys.displayRefreshColor.set(displayRefreshColor.value);
    ReaderKeys.imageFilterQuality.set(imageFilterQuality.value);
    ReaderKeys.upscalingEnabled.set(upscalingEnabled.value);
    ReaderKeys.upscalerShader.set(selectedUpscalerShader.value);
    ReaderKeys.upscalerProfile.set(upscalerProfile.value);
    ReaderKeys.upscalerSharpness.set(upscalerSharpness.value);
    ReaderKeys.upscalerDenoise.set(upscalerDenoise.value);
    ReaderKeys.customGlslShaders.set(customGlslShaders.toList());
  }

  void _setupPositionListener() {
    if (itemPositionsListener != null) {
      itemPositionsListener!.itemPositions.removeListener(_onPositionChanged);
      itemPositionsListener!.itemPositions.addListener(_onPositionChanged);
    }
  }

  void _setupScrollListener() {
    if (scrollOffsetListener != null) {
      scrollOffsetListener!.changes.listen(_onScrollChanged);
    }
  }

  bool onScrollNotification(ScrollNotification notification) {
    if (!overscrollToChapter.value || _isNavigating) {
      return false;
    }

    final metrics = notification.metrics;

    if (metrics.pixels > metrics.maxScrollExtent) {
      final delta = metrics.pixels - metrics.maxScrollExtent;
      if (delta > 40) {
        final lastLoaded = loadedChapters.isNotEmpty
            ? loadedChapters.last
            : currentChapter.value;
        if (lastLoaded != null) {
          final curIdx = _findChapterIndex(lastLoaded);
          if (curIdx == -1 || getNextChapterIndex(curIdx) == -1) {
            _isNavigating = true;
            snackBar(
              title: Get.context!.l10n.lastChapter,
              Get.context!.l10n.noMoreChapters,
            );
            Future.delayed(
                const Duration(seconds: 2), () => _isNavigating = false);
          }
        }
      }
      return false;
    } else if (metrics.pixels < metrics.minScrollExtent) {
      final delta = (metrics.pixels - metrics.minScrollExtent).abs();
      if (delta > 40) {
        final firstLoaded = loadedChapters.isNotEmpty
            ? loadedChapters.first
            : currentChapter.value;
        if (firstLoaded != null) {
          final curIdx = _findChapterIndex(firstLoaded);
          if (curIdx == -1 || getPrevChapterIndex(curIdx) == -1) {
            _isNavigating = true;
            snackBar(
              title: Get.context!.l10n.firstChapter,
              Get.context!.l10n.thisIsFirstChapter,
            );
            Future.delayed(
                const Duration(seconds: 2), () => _isNavigating = false);
          }
        }
      }
      return false;
    }

    return false;
  }

  void onPointerDown(PointerDownEvent event) {
    _resetOverscroll();
    if (autoScrollEnabled.value) {
      _autoScrollResumeTimer?.cancel();
      _stopAutoScroll();
    }
  }

  void onPointerUp(PointerUpEvent event) {
    _resetOverscroll();
    if (autoScrollEnabled.value) {
      _scheduleAutoScrollResume();
    }
  }

  void onPointerCancel(PointerCancelEvent event) {
    _resetOverscroll();
    if (autoScrollEnabled.value) {
      _scheduleAutoScrollResume();
    }
  }

  void _scheduleAutoScrollResume() {
    _autoScrollResumeTimer?.cancel();
    _autoScrollResumeTimer = Timer(_autoScrollResumeDebounce, () {
      if (autoScrollEnabled.value) {
        _startAutoScroll();
      }
    });
  }

  void _onScrollChanged(double offset) {}

  Timer? _mouseResetTimer;
  double _mouseWheelAccumulator = 0.0;
  int _lastMouseTurnTime = 0;

  void handleMouseScroll(double delta, {bool isTrackpad = false}) {
    if (!overscrollToChapter.value || _isNavigating) return;

    final isNext = delta > 0;

    bool atEdge = false;
    if (readingLayout.value == MangaPageViewMode.continuous) {
      final positions = itemPositionsListener?.itemPositions.value;
      if (positions != null && positions.isNotEmpty) {
        if (isNext) {
          final last = positions
              .where((p) => p.index == spreads.length - 1)
              .fold<ItemPosition?>(null, (prev, curr) => curr);
          if (last != null && last.itemTrailingEdge <= 1.0) {
            atEdge = true;
          }
        } else {
          final first = positions
              .where((p) => p.index == 0)
              .fold<ItemPosition?>(null, (prev, curr) => curr);
          if (first != null && first.itemLeadingEdge >= 0.0) {
            atEdge = true;
          }
        }
      }
    } else {
      if (isNext) {
        if (pageController != null && pageController!.hasClients) {
          if (pageController!.page! >= spreads.length - 1) {
            atEdge = true;
          }
        }
      } else {
        if (pageController != null && pageController!.hasClients) {
          if (pageController!.page! <= 0) {
            atEdge = true;
          }
        }
      }
    }

    if (!atEdge) {
      if (readingLayout.value == MangaPageViewMode.continuous) {
        if (readingDirection.value.axis == Axis.horizontal) {
          scrollOffsetController?.animateScroll(
              offset: delta * scrollSpeedMultiplier.value * 2.2,
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut);
        }
      } else {
        _mouseWheelAccumulator += delta;

        const double threshold = 40.0;

        if (_mouseWheelAccumulator.abs() > threshold) {
          final now = DateTime.now().millisecondsSinceEpoch;

          if (now - _lastMouseTurnTime > 100) {
            if (_mouseWheelAccumulator > 0) {
              navigateForward();
            } else {
              navigateBackward();
            }
            _lastMouseTurnTime = now;
          }
          _mouseWheelAccumulator = 0.0;
        }
      }
      return;
    }

    _mouseResetTimer?.cancel();

    if (!isOverscrolling.value) {
      isOverscrolling.value = true;
      isOverscrollingNext.value = isNext;
      if (showControls.value) showControls.value = false;
      HapticFeedback.selectionClick();
    }

    final sensitivity = isTrackpad ? 0.005 : 0.002;
    final add = (delta.abs() * sensitivity).clamp(0.0, 1.0);
    double newProgress = overscrollProgress.value + add;

    if (newProgress >= 1.0) {
      newProgress = 1.0;

      if (overscrollProgress.value < 1.0) {
        triggerHapticFeedback();
      }

      if (!isTrackpad) {
        if (isNext) {
          if (canGoNext.value) chapterNavigator(true);
        } else {
          if (canGoPrev.value) chapterNavigator(false);
        }
        _resetOverscroll();
      }
    }

    overscrollProgress.value = newProgress;

    if (!isTrackpad) {
      _mouseResetTimer = Timer(const Duration(milliseconds: 800), () {
        _resetOverscroll();
      });
    }
  }

  void handleOverscrollEnd() {
    if (overscrollProgress.value >= 1.0) {
      if (isOverscrollingNext.value) {
        chapterNavigator(true);
      } else {
        chapterNavigator(false);
      }
    }
    _resetOverscroll();
  }

  void _resetOverscroll() {
    isOverscrolling.value = false;
    overscrollProgress.value = 0.0;
    _mouseResetTimer?.cancel();
  }

  void _onPositionChanged() {
    if (itemPositionsListener == null || spreads.isEmpty || _isNavigating) {
      return;
    }

    _positionDebounceTimer?.cancel();
    _positionDebounceTimer = Timer(const Duration(milliseconds: 50), () {
      if (_isNavigating || itemPositionsListener == null || spreads.isEmpty) {
        return;
      }

      final positions = itemPositionsListener!.itemPositions.value;
      if (positions.isEmpty) return;

      ItemPosition? mostVisibleItem;
      double maxVisibleExtent = 0.0;

      final lastItemPosition = positions.firstWhere(
        (pos) => pos.index == spreads.length - 1,
        orElse: () => positions.first,
      );

      final isAtEnd = lastItemPosition.index == spreads.length - 1 &&
          lastItemPosition.itemTrailingEdge <= 1.0;

      for (final position in positions) {
        final leadingEdge = position.itemLeadingEdge;
        final trailingEdge = position.itemTrailingEdge;
        final visibleExtent =
            (math.min(1.0, trailingEdge) - math.max(0.0, leadingEdge))
                .clamp(0.0, 1.0);

        if (isAtEnd && position.index == spreads.length - 1) {
          if (visibleExtent > 0.3) {
            mostVisibleItem = position;
            break;
          }
        }
        if (visibleExtent > maxVisibleExtent) {
          maxVisibleExtent = visibleExtent;
          mostVisibleItem = position;
        }
      }

      if (mostVisibleItem == null) return;

      final index = mostVisibleItem.index;
      if (index < 0 || index >= spreads.length) return;
      currentSpreadIndex.value = index;

      if (index >= spreads.length - 2) {
        loadNextChapterInline();
      } else if (index == 0) {
        final spread = spreads[0];
        if (spread.isTransition && !spread.isNextTransition && !_isNavigating) {
          final curChapter = currentChapter.value;
          if (curChapter != null) {
            final curIdx = _findChapterIndex(curChapter);
            if (curIdx != -1) {
              final prevIdx = getPrevChapterIndex(curIdx);
              if (prevIdx != -1) {
                _isNavigating = true;
                navigateToChapter(prevIdx, initialAtBottom: true);
              }
            }
          }
        }
      }

      final spread = spreads[index];
      if (spread.isTransition) {
        _markTransitionChapterComplete(spread);
        return;
      }

      final activeChapter = spread.chapter;
      if (activeChapter == null) return;

      _updatePageStateForSpread(index, activeChapter);
    });
  }

  void _updatePageStateForSpread(int index, Chapter activeChapter) {
    final activeKey = _getChapterKey(activeChapter);
    final activePages = loadedChapterPages[activeKey] ?? [];
    final activeTotalPages =
        activePages.isEmpty ? pageList.length : activePages.length;

    int startIdx = spreads
        .indexWhere((s) => s.chapter == activeChapter && !s.isTransition);
    int chapterPageIndex = 1;
    if (startIdx != -1 && index >= startIdx) {
      int acc = 0;
      for (int i = startIdx; i <= index; i++) {
        if (spreads[i].chapter == activeChapter && !spreads[i].isTransition) {
          acc += spreads[i].pageCount;
        }
      }
      chapterPageIndex = acc > 0 ? acc : 1;
    }

    if (currentChapter.value != activeChapter) {
      final oldChapter = currentChapter.value;
      if (oldChapter != null) {
        final oldTotal = oldChapter.totalPages ??
            loadedChapterPages[_getChapterKey(oldChapter)]?.length ??
            pageList.length;
        _saveTracking(
          manualChapter: oldChapter,
          manualPage: oldTotal,
          syncToCloud: false,
        );
        _syncOnlineChapterProgress(
          oldChapter,
          pageOverride: oldTotal,
          totalPagesOverride: oldTotal,
        );
      }
      currentChapter.value = activeChapter;
      _syncAvailability();
      _initTracking();
      final totalPages = pageList.isNotEmpty
          ? pageList.length
          : (activeChapter.totalPages ?? 1);
      if (Get.isRegistered<DiscordRPCController>()) {
        DiscordRPCController.instance.updateMangaPresence(
            manga: media,
            chapter: activeChapter,
            totalChapters: chapterList.length.toString(),
            currentPage: currentPageIndex.value + 1,
            totalPages: totalPages);
      }
    }

    if (activePages.isNotEmpty &&
        (pageList.length != activePages.length ||
            (pageList.isNotEmpty &&
                pageList.first.url != activePages.first.url))) {
      pageList.assignAll(activePages);
    }

    if (chapterPageIndex != currentPageIndex.value) {
      currentPageIndex.value = chapterPageIndex;
    }
    _safelyUpdateChapterPageNumber(chapterPageIndex);
    _safelyUpdateTotalPages(activeTotalPages);
    _syncOnlineChapterProgress(
      activeChapter,
      pageOverride: chapterPageIndex,
      totalPagesOverride: activeTotalPages,
    );
  }

  void onPageChanged(int index) {
    if (index < 0 || index >= spreads.length) return;
    currentSpreadIndex.value = index;

    if (index >= spreads.length - 2) {
      loadNextChapterInline();
    } else if (index <= 1) {
      loadPreviousChapterInline();
    }

    final spread = spreads[index];
    if (spread.isTransition) {
      _markTransitionChapterComplete(spread);
      return;
    }

    final activeChapter = spread.chapter;
    if (activeChapter == null) return;

    _updatePageStateForSpread(index, activeChapter);
    prefetchVisiblePages();
  }

  static const int _maxPrecacheAhead = 3;

  void _preloadPagesList(List<PageUrl> pages, int startIndex, int count,
      {int? precacheOriginIndex}) {
    if (count <= 0 || pages.isEmpty) return;
    final shouldPrecache =
        readingLayout.value != MangaPageViewMode.continuous;
    final origin = precacheOriginIndex ?? startIndex;
    final endIndex = (startIndex + count).clamp(0, pages.length);
    for (int i = startIndex.clamp(0, pages.length); i < endIndex; i++) {
      final page = pages[i];
      final url = page.url;
      final withinPrecacheWindow = shouldPrecache &&
          i >= origin - 1 &&
          i <= origin + _maxPrecacheAhead;
      if (url.startsWith('http')) {
        final cached = SubsamplingImageProvider.getCachedFile(url);
        if (cached != null) {
          if (withinPrecacheWindow) {
            final ctx = Get.context;
            if (ctx != null && ctx.mounted) {
              precacheImage(FileImage(cached, scale: 1.0), ctx)
                  .then((_) {}, onError: (_) {});
            }
          }
          continue;
        }
        final headers = getPageImageHeaders(page.headers);
        AnymeXCacheManager.instance
            .getSingleFile(url, headers: headers)
            .then((file) {
          SubsamplingImageProvider.cacheResolvedFile(url, file);
          if (withinPrecacheWindow) {
            final ctx = Get.context;
            if (ctx != null && ctx.mounted) {
              precacheImage(FileImage(file, scale: 1.0), ctx)
                  .then((_) {}, onError: (_) {});
            }
          }
        }, onError: (_) {});
      } else if (withinPrecacheWindow) {
        final file = File(url);
        if (file.existsSync()) {
          final ctx = Get.context;
          if (ctx != null && ctx.mounted) {
            precacheImage(FileImage(file, scale: 1.0), ctx)
                .then((_) {}, onError: (_) {});
          }
        }
      }
    }
  }

  void preloadNextPages(int currentIndex) {
    final limit = preloadPages.value;
    if (limit <= 0 || pageList.isEmpty) return;
    final startIndex = (currentIndex - 1).clamp(0, pageList.length - 1);
    final count = (currentIndex - startIndex) + limit + 1;
    _preloadPagesList(pageList, startIndex, count,
        precacheOriginIndex: currentIndex);
  }

  Future<void> init(Media data, List<Chapter> chList, Chapter curCh) async {
    media = data;
    _wasAlreadyCompletedAndRated = shouldTrack
        ? RateAndCompleteDialog.isAlreadyCompletedAndRated(
            data,
            isAnime: false,
          )
        : false;
    final sortedList = List<Chapter>.from(chList);
    sortedList.sort((a, b) {
      final aNum = a.number ?? 0.0;
      final bNum = b.number ?? 0.0;
      return aNum.compareTo(bNum);
    });
    chapterList = sortedList;
    currentChapter.value = curCh;
    serviceHandler = data.serviceType;
    _initializeControllers();
    _getPreferences();
    _applyAutoWebtoonMode();

    ever(currentPageIndex, (indexVal) {
      preloadNextPages(indexVal - 1);
    });

    pagedProfile.value = _tapRepo.getPagedLayout();
    pagedVerticalProfile.value = _tapRepo.getPagedVerticalLayout();
    webtoonHorizontalProfile.value = _tapRepo.getWebtoonHorizontalLayout();
    webtoonProfile.value = _tapRepo.getWebtoonLayout();
    tapZonesEnabled.value = _tapRepo.getTapZonesEnabled();
    activeTapIsWebtoon.value = _tapRepo.getActiveIsWebtoon();
    activeTapIsVertical.value = _tapRepo.getActiveIsVertical();

    final totalPages = pageList.isNotEmpty
        ? pageList.length
        : (currentChapter.value?.totalPages ?? 1);
    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateMangaPresence(
          manga: media,
          chapter: currentChapter.value!,
          totalChapters: chapterList.length.toString(),
          currentPage: currentPageIndex.value + 1,
          totalPages: totalPages);
    }

    final hasLocal = _hasLocalChapterSource(curCh);
    final hasLink = curCh.link != null && curCh.link!.isNotEmpty;
    if (hasLocal || hasLink) {
      fetchImages(curCh.link ?? curCh.localPath ?? '');
    }
  }

  void _initTracking() async {
    final chapter = currentChapter.value;
    if (chapter == null || chapter.number == null) return;

    if (chapter.title == null || chapter.title!.isEmpty) {
      final matched = chapterList.firstWhereOrNull((c) =>
          (c.localPath != null && c.localPath!.isNotEmpty && c.localPath == chapter.localPath) ||
          (c.link != null && c.link!.isNotEmpty && c.link == chapter.link) ||
          c.number == chapter.number);
      if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
        chapter.title = matched.title;
      }
    }

    savedChapter.value =
        offlineStorageController.getReadChapter(media.id, chapter.number!);

    if (savedChapter.value == null) {
      offlineStorageController.addOrUpdateManga(media, chapterList, chapter);
    }

    _resumeFromCloudIfNewer();

    if (!shouldTrack) return;

    final chapterNumber = chapter.number?.toInt();
    if (chapterNumber != null) {
      final int newProgress = chapterNumber - 1;

      final isExtension = media.serviceType == ServicesType.extensions;
      if (isExtension) {
        if (Get.isRegistered<TrackBindingController>() &&
            Get.find<TrackBindingController>().hasAnyBinding(media.id)) {
          unawaited(Get.find<TrackBindingController>()
              .pushProgress(media.id, newProgress, isAnime: false)
              .catchError((e) =>
                  Logger.i('Extension manga tracking failed: $e')));
        }
        return;
      }

      final auth = Get.find<ServiceHandler>();
      final currentItem = auth.mangaList.firstWhereOrNull(
          (m) => m.id == media.id || m.mediaListId == media.id);
      final currentStatus = (auth
                  .onlineService.currentMedia.value.watchingStatus ??
              currentItem?.watchingStatus)
          ?.toUpperCase();
      final isPlanning =
          currentStatus == 'PLANNING' || currentStatus == 'PLAN_TO_READ';
      final isRepeating = currentStatus == 'REPEATING';
      final targetStatus = isRepeating ? 'REPEATING' : 'CURRENT';
      final int currentOnlineProgress = int.tryParse(
              auth.onlineService.currentMedia.value.episodeCount ??
                  currentItem?.episodeCount ??
                  '0') ??
          0;

      if (newProgress > currentOnlineProgress ||
          (isPlanning && newProgress >= 1)) {
        auth.onlineService.updateListEntry(UpdateListEntryParams(
            listId: media.id,
            status: targetStatus,
            progress: newProgress,
            syncIds: [media.idMal],
            isAnime: false));
        if (Get.isRegistered<TrackBindingController>()) {
          unawaited(Get.find<TrackBindingController>()
              .pushExtraBindings(media, newProgress, isAnime: false)
              .catchError(
                  (e) => Logger.i('Extra manga tracking failed: $e')));
        }
      }
    }
  }

  Future<void> _resumeFromCloudIfNewer() async {
    final ctrl = Get.isRegistered<GistSyncController>()
        ? Get.find<GistSyncController>()
        : null;
    if (ctrl == null || !ctrl.isLoggedIn.value || !ctrl.syncEnabled.value) {
      return;
    }
    try {
      final chapter = currentChapter.value;
      if (chapter == null || chapter.number == null) return;
      final localUpdated = chapter.lastReadTime ?? 0;

      final entry = await ctrl
          .fetchNewerChapterProgress(
            mediaId: media.id,
            malId: media.idMal.toString(),
            mediaType: 'manga',
            chapterNumber: chapter.number!,
            localUpdatedAt: localUpdated,
          )
          .timeout(const Duration(seconds: 4), onTimeout: () => null);

      if (entry != null && entry.pageNumber != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (entry.pageNumber! > 0 && entry.pageNumber! <= pageList.length) {
            navigateToPage(entry.pageNumber! - 1);
          }
        });
      }
    } catch (e) {
      Logger.i('[MangaReader] Failed to resume progress from cloud: $e');
    }
  }

  void toggleControls() {
    showControls.value = !showControls.value;

    final isShow = showControls.value;
    Future.microtask(() {
      if (!isShow) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    });
  }

  void togglePageIndicator() {
    showPageIndicator.value = !showPageIndicator.value;
    savePreferences();
  }

  void toggleCommentsButton() {
    showCommentsButton.value = !showCommentsButton.value;
    if (!showCommentsButton.value) {
      showComments.value = false;
    }
    savePreferences();
  }

  void toggleSpacedPages() {
    spacedPages.value = !spacedPages.value;
    savePreferences();
  }

  void toggleOverscrollToChapter() {
    overscrollToChapter.value = !overscrollToChapter.value;
    savePreferences();
  }

  void toggleCropImages() {
    cropImages.value = !cropImages.value;
    savePreferences();
  }

  void toggleFitToScreen() {
    fitToScreen.value = !fitToScreen.value;
    savePreferences();
  }

  void toggleCustomBrightness() {
    customBrightnessEnabled.value = !customBrightnessEnabled.value;
    savePreferences();
  }

  void toggleColorFilter() {
    colorFilterEnabled.value = !colorFilterEnabled.value;
    savePreferences();
  }

  void toggleEnhanceColors() {
    enhanceColorsEnabled.value = !enhanceColorsEnabled.value;
    savePreferences();
  }

  void setEnhanceColorsProfile(String profile) {
    enhanceColorsProfile.value = profile;
    savePreferences();
  }

  void setColorFilterChannel(String channel, int value) {
    final cur = colorFilterValue.value;
    colorFilterValue.value = switch (channel) {
      'r' => (cur & 0xFF00FFFF) | ((value & 0xFF) << 16),
      'g' => (cur & 0xFFFF00FF) | ((value & 0xFF) << 8),
      'b' => (cur & 0xFFFFFF00) | (value & 0xFF),
      'a' => (cur & 0x00FFFFFF) | ((value & 0xFF) << 24),
      _ => cur,
    };
  }

  void toggleGrayscale() {
    grayscaleEnabled.value = !grayscaleEnabled.value;
    savePreferences();
  }

  UpscaleConfig get currentUpscaleConfig => UpscaleConfig(
        mode: selectedUpscalerShader.value,
        profile: upscalerProfile.value,
        sharpness: upscalerSharpness.value,
        denoise: upscalerDenoise.value,
      );

  void prefetchVisiblePages() {
    if (!upscalingEnabled.value || pageList.isEmpty) return;
    final context = Get.context;
    final targetW = context != null
        ? (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round()
        : 1080;
    final curIdx = currentPageIndex.value;
    final nextPages = pageList.skip(curIdx).take(3).toList();
    PageUpscaleService.instance.prefetch(
      nextPages,
      currentUpscaleConfig,
      targetWidthPx: targetW,
    );
  }

  void toggleUpscaling() {
    upscalingEnabled.value = !upscalingEnabled.value;
    savePreferences();
    PageUpscaleService.instance.cancelAll();
    prefetchVisiblePages();
  }

  void setUpscalerShader(String shader) {
    selectedUpscalerShader.value = shader;
    savePreferences();
    PageUpscaleService.instance.cancelAll();
    prefetchVisiblePages();
  }

  void setUpscalerProfile(String profile) {
    upscalerProfile.value = profile;
    savePreferences();
    PageUpscaleService.instance.cancelAll();
    prefetchVisiblePages();
  }

  void setUpscalerSharpness(double value) {
    upscalerSharpness.value = value;
    savePreferences();
    PageUpscaleService.instance.cancelAll();
    prefetchVisiblePages();
  }

  void toggleUpscalerDenoise() {
    upscalerDenoise.value = !upscalerDenoise.value;
    savePreferences();
    PageUpscaleService.instance.cancelAll();
    prefetchVisiblePages();
  }

  Future<void> pickCustomGlslShader() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['glsl'],
        allowMultiple: false,
      );
      if (result != null &&
          result.files.isNotEmpty &&
          result.files.single.path != null) {
        final filePath = result.files.single.path!;
        final fileName = p.basename(filePath);
        try {
          final basePath = await PlayerShaders.getShaderBasePath();
          final targetFile = File('$basePath$fileName');
          final sourceFile = File(filePath);
          if (await sourceFile.exists()) {
            await targetFile.writeAsBytes(await sourceFile.readAsBytes());
          }
        } catch (_) {}
        if (!customGlslShaders.contains(fileName)) {
          customGlslShaders.add(fileName);
        }
        selectedUpscalerShader.value = fileName;
        savePreferences();
        AnymeXToast.show(message: Get.context!.l10n.shaderAdded(fileName.toString()));
      }
    } catch (e) {
      AnymeXToast.show(message: Get.context!.l10n.errorImportingShader(e.toString()));
    }
  }

  void removeCustomGlslShader(String name) {
    customGlslShaders.remove(name);
    if (selectedUpscalerShader.value == name) {
      selectedUpscalerShader.value = 'Manga: Crisp Lines';
    }
    savePreferences();
  }

  void toggleInvertColors() {
    invertColorsEnabled.value = !invertColorsEnabled.value;
    savePreferences();
  }

  void toggleKeepScreenOn() {
    keepScreenOn.value = !keepScreenOn.value;
    if (keepScreenOn.value) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
    savePreferences();
  }

  void toggleAlwaysShowChapterTransition() {
    alwaysShowChapterTransition.value = !alwaysShowChapterTransition.value;
    savePreferences();
  }

  void toggleLongPressPageActions() {
    longPressPageActionsEnabled.value = !longPressPageActionsEnabled.value;
    savePreferences();
  }

  void toggleAutoWebtoonMode() {
    autoWebtoonMode.value = !autoWebtoonMode.value;
    if (autoWebtoonMode.value) {
      _applyAutoWebtoonMode();
    }
    savePreferences();
  }

  void toggleNavigateByNumber() {
    navigateByNumber.value = !navigateByNumber.value;
    savePreferences();
    _syncAvailability();
  }

  void toggleSkipReadChapters() {
    skipReadChapters.value = !skipReadChapters.value;
    savePreferences();
    _syncAvailability();
  }

  void toggleSkipDuplicateChapters() {
    skipDuplicateChapters.value = !skipDuplicateChapters.value;
    savePreferences();
    _syncAvailability();
  }

  void toggleDisplayRefresh() {
    displayRefreshEnabled.value = !displayRefreshEnabled.value;
    savePreferences();
  }

  void setImageFilterQuality(int value) {
    imageFilterQuality.value = value;
    savePreferences();
  }

  int _findChapterIndex(Chapter? chapter) {
    if (chapter == null) return -1;
    if (chapter.localPath != null && chapter.localPath!.isNotEmpty) {
      final index = chapterList.indexWhere((c) => c.localPath == chapter.localPath);
      if (index != -1) return index;
    }
    if (chapter.link != null && chapter.link!.isNotEmpty) {
      final index = chapterList.indexWhere((c) => c.link == chapter.link);
      if (index != -1) return index;
    }
    return chapterList.indexWhere((c) => c.number == chapter.number);
  }

  void maybeShowChapterTransition(bool next) {
    final current = currentChapter.value;
    if (current == null) return;

    final curIdx = _findChapterIndex(current);
    if (curIdx == -1) return;

    final targetIdx = next ? curIdx + 1 : curIdx - 1;
    final target = (targetIdx >= 0 && targetIdx < chapterList.length)
        ? chapterList[targetIdx]
        : null;

    final gap = (target?.number != null && current.number != null)
        ? (next
                ? (target!.number! - current.number! - 1)
                : (current.number! - target!.number! - 1))
            .toInt()
        : 0;

    final shouldShow = alwaysShowChapterTransition.value || gap > 0;

    if (shouldShow) {
      transitionIsNext.value = next;
      transitionTargetChapter.value = target;
      showingTransition.value = true;
    } else {
      chapterNavigator(next);
    }
  }

  void dismissTransition() {
    showingTransition.value = false;
    chapterNavigator(transitionIsNext.value);
  }

  void navigateToPage(int index) async {
    final activeChapter = currentChapter.value;
    if (activeChapter == null) return;

    final activeKey = _getChapterKey(activeChapter);
    final activePages = loadedChapterPages[activeKey] ?? pageList;
    if (index < 0 || index >= activePages.length) return;

    final pageNumber = index + 1;
    currentPageIndex.value = pageNumber;
    _safelyUpdateChapterPageNumber(pageNumber);

    int startIdx = spreads
        .indexWhere((s) => s.chapter == activeChapter && !s.isTransition);
    if (startIdx == -1) return;

    int spreadIndex = startIdx;
    int accumulatedPages = 0;
    for (int i = startIdx; i < spreads.length; i++) {
      if (spreads[i].chapter != activeChapter) break;
      if (spreads[i].isTransition) continue;
      accumulatedPages += spreads[i].pageCount;
      if (accumulatedPages >= pageNumber) {
        spreadIndex = i;
        break;
      }
    }

    if (readingLayout.value == MangaPageViewMode.continuous) {
      itemScrollController?.jumpTo(index: spreadIndex);
    } else {
      pageController?.jumpToPage(spreadIndex);
    }
  }

  List<Chapter> _readChaptersSnapshot() {
    final offline = offlineStorageController.getMangaById(media.id);
    final read = offline?.readChapters;
    if (read == null || read.isEmpty) return const [];
    return read;
  }

  bool _isChapterMarkedRead(Chapter chapter, List<Chapter> readChapters) {
    if (readChapters.isEmpty) return false;
    final chapterLink = chapter.link;
    final chapterNumber = chapter.number;

    for (final read in readChapters) {
      final readLink = read.link;
      if (chapterLink != null &&
          chapterLink.isNotEmpty &&
          readLink != null &&
          readLink.isNotEmpty &&
          readLink == chapterLink) {
        return true;
      }
      if (chapterNumber != null && read.number != null && read.number == chapterNumber) {
        return true;
      }
    }
    return false;
  }

  bool _shouldSkipChapter(
    Chapter chapter, {
    required List<Chapter> readChapters,
    required double? currentChapterNumber,
  }) {
    if (skipDuplicateChapters.value &&
        currentChapterNumber != null &&
        chapter.number != null &&
        chapter.number == currentChapterNumber) {
      return true;
    }
    if (skipReadChapters.value && _isChapterMarkedRead(chapter, readChapters)) {
      return true;
    }
    return false;
  }

  int getNextChapterIndex(int currentIndex) {
    if (currentIndex == -1) return -1;
    final current = chapterList[currentIndex];
    final currentNum = current.number;
    final readChapters = _readChaptersSnapshot();

    for (int i = currentIndex + 1; i < chapterList.length; i++) {
      final candidate = chapterList[i];
      if (navigateByNumber.value &&
          currentNum != null &&
          candidate.number == currentNum) {
        continue;
      }
      if (_shouldSkipChapter(
        candidate,
        readChapters: readChapters,
        currentChapterNumber: currentNum,
      )) {
        continue;
      }
      return i;
    }
    return -1;
  }

  int getPrevChapterIndex(int currentIndex) {
    if (currentIndex == -1) return -1;
    final current = chapterList[currentIndex];
    final currentNum = current.number;
    final readChapters = _readChaptersSnapshot();

    for (int i = currentIndex - 1; i >= 0; i--) {
      final candidate = chapterList[i];
      if (navigateByNumber.value &&
          currentNum != null &&
          candidate.number == currentNum) {
        continue;
      }
      if (_shouldSkipChapter(
        candidate,
        readChapters: readChapters,
        currentChapterNumber: currentNum,
      )) {
        continue;
      }
      return i;
    }
    return -1;
  }

  void chapterNavigator(bool next) async {
    final current = currentChapter.value;
    if (current == null) return;

    _performSave(reason: "Saving before chapter is changed");

    final index = _findChapterIndex(current);
    if (index == -1) return;

    final newIndex = next ? getNextChapterIndex(index) : getPrevChapterIndex(index);

    if (newIndex != -1) {
      navigateToChapter(newIndex, restoreSavedPage: !next);
    } else {
      if (next) {
        snackBar(
          title: Get.context!.l10n.lastChapter,
          Get.context!.l10n.noMoreChapters,
        );
      } else {
        snackBar(
          title: Get.context!.l10n.firstChapter,
          Get.context!.l10n.thisIsFirstChapter,
        );
      }
    }
  }

  void _syncAvailability() {
    final chapter = currentChapter.value;
    if (chapter == null) {
      canGoPrev.value = false;
      canGoNext.value = false;
      return;
    }

    final index = _findChapterIndex(chapter);
    if (index == -1) {
      canGoPrev.value = false;
      canGoNext.value = false;
      return;
    }

    canGoPrev.value = getPrevChapterIndex(index) != -1;
    canGoNext.value = getNextChapterIndex(index) != -1;
  }

  Future<void> fetchImages(String url,
      {bool initialAtBottom = false, bool restoreSavedPage = true}) async {
    final curChapter = currentChapter.value;
    _positionDebounceTimer?.cancel();
    _mouseResetTimer?.cancel();
    _isNavigating = true;
    _resetOverscroll();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initTracking());
    currentPageIndex.value = initialAtBottom ? 999999 : 1;
    _syncAvailability();

    try {
      loadingState.value = LoadingState.loading;
      pageList.clear();
      errorMessage.value = '';

      List<PageUrl> data = [];

      if (_hasLocalChapterSource(curChapter)) {
        data = await _fetchChapterPages(curChapter!);
      } else {
        final activeSource = sourceController.activeMangaSource.value;
        if (activeSource == null) {
          final localPath = curChapter?.localPath;
          throw Exception(
            localPath != null && localPath.isNotEmpty
                ? 'Local chapter file not found: $localPath'
                : 'No active manga source selected',
          );
        }
        data = await activeSource.methods
            .getPageList(XEpisode(episodeNumber: '1', url: url));
      }
      if (data.isNotEmpty) {
        pageList.assignAll(data);
        loadingState.value = LoadingState.loaded;

        loadedChapters.clear();
        loadedChapterPages.clear();
        if (currentChapter.value != null) {
          final curKey = _getChapterKey(currentChapter.value);
          if (curKey.isNotEmpty) {
            loadedChapters.add(currentChapter.value!);
            loadedChapterPages[curKey] = data;
          }
        }

        _syncAvailability();
        _computeSpreads();
        final initialPage = initialAtBottom ? data.length : 1;
        currentPageIndex.value = initialPage;
        _safelyUpdateTotalPages(pageList.length);

        _initTracking();
        preloadNextPages(currentPageIndex.value - 1);

        if (!initialAtBottom) {
          final saved = savedChapter.value;
          final shouldRestoreSaved = restoreSavedPage &&
              saved != null &&
              saved.pageNumber != null &&
              _isValidPageNumber(saved.pageNumber!) &&
              saved.pageNumber! > 1;
          if (shouldRestoreSaved) {
            _safelyUpdateTotalPages(pageList.length);
            currentPageIndex.value = saved.pageNumber!;
            await Future.delayed(const Duration(milliseconds: 150));
            navigateToPage(saved.pageNumber! - 1);
          } else {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final hasClients =
                  readingLayout.value == MangaPageViewMode.continuous
                      ? (itemScrollController?.isAttached ?? false)
                      : (pageController?.hasClients ?? false);
              if (hasClients) {
                navigateToPage(0);
              } else {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  navigateToPage(0);
                });
              }
            });
          }
        }
      } else {
        throw Exception('No pages found for this chapter');
      }
    } catch (e) {
      Logger.i('Error fetching images: ${e.toString()}');
      loadingState.value = LoadingState.error;
      errorMessage.value = e.toString();
    } finally {
      Future.delayed(const Duration(milliseconds: 200), () {
        _isNavigating = false;
        _syncAvailability();
      });
    }
  }

  void retryFetchImages() {
    final chapter = currentChapter.value;
    if (chapter != null) {
      final key = _getChapterKey(chapter);
      if (key.isNotEmpty) {
        fetchImages(key);
      }
    }
  }

  void changeReadingLayout(MangaPageViewMode mode) async {
    if (autoScrollEnabled.value) {
      autoScrollEnabled.value = false;
      _stopAutoScroll();
    }
    readingLayout.value = mode;

    await Future.delayed(const Duration(milliseconds: 300), () {
      navigateToPage(currentPageIndex.value - 1);
    });
    savePreferences();
  }

  void changeReadingDirection(MangaPageViewDirection direction) async {
    if (autoScrollEnabled.value) {
      autoScrollEnabled.value = false;
      _stopAutoScroll();
    }
    readingDirection.value = direction;
    savePreferences();
  }

  void savePreferences() => _savePreferences();

  Future<void> triggerHapticFeedback() async {
    try {
      await HapticFeedback.heavyImpact();

      if (await Vibration.hasVibrator()) {
        Vibration.vibrate(duration: 50, amplitude: 128);
      }
    } catch (_) {}
  }

  void toggleTapZones(bool value) {
    tapZonesEnabled.value = value;
    _tapRepo.saveTapZonesEnabled(value);
  }

  void handleTap(Offset position) {
    if (showControls.value) {
      toggleControls();
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      toggleControls();
      return;
    }

    if (!tapZonesEnabled.value) {
      toggleControls();
      return;
    }

    final size = Get.size;
    if (size.isEmpty) return;

    final normalized = Offset((position.dx / size.width).clamp(0.0, 1.0),
        (position.dy / size.height).clamp(0.0, 1.0));

    TapZoneLayout layout;
    if (!activeTapIsWebtoon.value) {
      if (activeTapIsVertical.value) {
        layout = pagedVerticalProfile.value;
      } else {
        layout = pagedProfile.value;
      }
    } else {
      if (activeTapIsVertical.value) {
        layout = webtoonProfile.value;
      } else {
        layout = webtoonHorizontalProfile.value;
      }
    }

    final action = layout.getAction(normalized);
    executeAction(action);
  }

  void executeAction(ReaderAction action) {
    switch (action) {
      case ReaderAction.nextPage:
        _navNextPage();
        break;
      case ReaderAction.prevPage:
        _navPrevPage();
        break;
      case ReaderAction.toggleMenu:
        toggleControls();
        break;
      case ReaderAction.scrollUp:
        _scrollUp();
        break;
      case ReaderAction.scrollDown:
        _scrollDown();
        break;
      case ReaderAction.nextChapter:
        _navNextChapter();
        break;
      case ReaderAction.prevChapter:
        _navPrevChapter();
        break;
      case ReaderAction.none:
        break;
    }
  }

  void _navNextChapter() => chapterNavigator(true);
  void _navPrevChapter() => chapterNavigator(false);

  void _navNextPage() {
    if (readingLayout.value == MangaPageViewMode.continuous) {
      final curPage = currentPageIndex.value;
      if (curPage >= pageList.length) {
        chapterNavigator(true);
      } else {
        _scrollDown();
      }
    } else {
      final activeChapter = currentChapter.value;
      final activePages = activeChapter != null
          ? (loadedChapterPages[_getChapterKey(activeChapter)] ?? pageList)
          : pageList;
      if (currentPageIndex.value >= activePages.length) {
        chapterNavigator(true);
      } else {
        navigateToPage(currentPageIndex.value);
      }
    }
  }

  void _navPrevPage() {
    if (readingLayout.value == MangaPageViewMode.continuous) {
      final curPage = currentPageIndex.value;
      if (curPage <= 1) {
        chapterNavigator(false);
      } else {
        _scrollUp();
      }
    } else {
      if (currentPageIndex.value <= 1) {
        chapterNavigator(false);
      } else {
        navigateToPage(currentPageIndex.value - 2);
      }
    }
  }

  void _scrollUp() {
    final dist = readingDirection.value.axis == Axis.horizontal
        ? -Get.width * 0.75
        : -Get.height * 0.75;
    scrollOffsetController?.animateScroll(
      offset: dist,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
    );
  }

  void _scrollDown() {
    final dist = readingDirection.value.axis == Axis.horizontal
        ? Get.width * 0.75
        : Get.height * 0.75;
    scrollOffsetController?.animateScroll(
      offset: dist,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
    );
  }

  bool get _isWebtoon {
    final lowerFormat = media.format.toLowerCase();
    if (lowerFormat.contains('webtoon')) return true;

    for (final genre in media.genres) {
      final lg = genre.toLowerCase();
      if (lg.contains('webtoon') ||
          lg.contains('manhwa') ||
          lg.contains('long strip') ||
          lg.contains('long-strip')) {
        return true;
      }
    }
    for (final tag in media.tags) {
      final lt = tag.name.toLowerCase();
      if (lt.contains('webtoon') ||
          lt.contains('manhwa') ||
          lt.contains('long strip') ||
          lt.contains('long-strip')) {
        return true;
      }
    }
    return false;
  }

  void _applyAutoWebtoonMode() {
    if (autoWebtoonMode.value) {
      if (_isWebtoon) {
        readingLayout.value = MangaPageViewMode.continuous;
        readingDirection.value = MangaPageViewDirection.down;
      } else {
        final savedLayout = ReaderKeys.readingLayout.get<int>(0);
        final savedDir = ReaderKeys.readingDirection.get<int>(1);
        readingLayout.value = MangaPageViewMode.values[
            savedLayout.clamp(0, MangaPageViewMode.values.length - 1)];
        readingDirection.value = MangaPageViewDirection.values[
            savedDir.clamp(0, MangaPageViewDirection.values.length - 1)];
      }
    }
  }
}
