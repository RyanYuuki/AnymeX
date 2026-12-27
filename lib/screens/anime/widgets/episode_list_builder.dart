import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controller/server_preference_helper.dart';
import 'package:anymex/screens/anime/watch/watch_view.dart';
import 'package:anymex/screens/anime/widgets/episode/episode_style_registry.dart';
import 'package:anymex/screens/anime/widgets/episode_jump_controls.dart';
import 'package:anymex/screens/anime/widgets/episode_range.dart';
import 'package:anymex/screens/anime/widgets/track_dialog.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/downloads/widgets/download_server_selector.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_batch_download_dialog.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_downloads_panel.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/screens/downloads/widgets/downloaded_watch_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/source_selector.dart';
import 'package:anymex_extension_runtime_bridge/Services/Aniyomi/Models/Source.dart';
import 'package:anymex/widgets/animation/widget_animations.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:file_picker/file_picker.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

typedef _BatchOption = ({
  String title,
  String subtitle,
  IconData icon,
  bool enabled,
  VoidCallback onTap,
});

class EpisodeListBuilder extends StatefulWidget {
  const EpisodeListBuilder({
    super.key,
    required this.episodeList,
    required this.anilistData,
    this.isSliverMode = false,
    this.seasons = const [],
    this.selectedSeason,
    this.isSeasonLoading = false,
    this.onSeasonSelected,
    this.onSettingsTap,
    this.onEpisodeOpened,
    this.jumpController,
  });

  final List<Episode> episodeList;
  final Media? anilistData;
  final bool isSliverMode;
  final List<XSeason> seasons;
  final XSeason? selectedSeason;
  final bool isSeasonLoading;
  final ValueChanged<XSeason>? onSeasonSelected;
  final VoidCallback? onSettingsTap;

  /// Called when the user opens an episode (tap/select/downloaded play),
  /// so the details page can keep the current episode number in sync.
  final ValueChanged<Episode>? onEpisodeOpened;
  final EpisodeJumpController? jumpController;

  static Future<void> showServerSheet(
    BuildContext context, {
    required Episode episode,
    required List<Episode> episodeList,
    required Media anilistData,
    bool bypassDialog = false,
  }) async {
    if ((episode.source == 'local' ||
            LocalLibraryPaths.isLocalMediaId(anilistData.id)) &&
        (episode.link?.isNotEmpty ?? false)) {
      final localTrack =
          (episode.videoTracks != null && episode.videoTracks!.isNotEmpty)
              ? episode.videoTracks!.first
              : hive.Video(
                  url: episode.link!,
                  quality: 'Local File',
                  originalUrl: episode.link!,
                );
      final shouldTrack = await TrackBindingController.resolveShouldTrack(
        media: anilistData,
      );
      if (!context.mounted) return;
      await navigate(() => WatchScreen(
            episodeSrc: localTrack,
            currentEpisode: episode,
            episodeList: episodeList,
            anilistData: anilistData,
            episodeTracks: [localTrack],
            shouldTrack: shouldTrack ?? false,
          ));
      return;
    }

    final colors = context.colors;
    await AnymeXSheet(
      showDragHandle: true,
      headerIcon: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            Icons.play_arrow_rounded,
            size: 22,
            color: colors.primary,
          ),
        ),
      ),
      heroTitle: 'Episode ${episode.number}',
      heroSubtitle: (episode.title != null && episode.title!.isNotEmpty)
          ? episode.title!
          : 'Select streaming server quality to watch',
      customWidget: ServerSheetContent(
        episode: episode,
        episodeList: episodeList,
        anilistData: anilistData,
        bypassDialog: bypassDialog,
      ),
    ).show(context);
  }

  @override
  State<EpisodeListBuilder> createState() => _EpisodeListBuilderState();
}

class _EpisodeListBuilderState extends State<EpisodeListBuilder>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final selectedChunkIndex = 1.obs;
  final isDescending = false.obs;
  final RxMap<String, String> selectedSortValues = <String, String>{}.obs;
  final selectedViewTab = 0.obs;
  final sourceController = Get.find<SourceController>();
  final auth = Get.find<ServiceHandler>();
  final offlineStorage = Get.find<OfflineStorageController>();
  late final DownloadController downloadController;

  final RxBool isLogged = false.obs;
  final RxInt userProgress = 0.obs;

  final Rx<Episode> selectedEpisode = Episode(number: "1").obs;
  final Rx<Episode> continueEpisode = Episode(number: "1").obs;
  final Rx<Episode> savedEpisode = Episode(number: "1").obs;

  List<Episode> offlineWatchedEpisodes = [];
  Worker? _authLoginWorker;
  Worker? _userProgressWorker;
  Worker? _currentMediaWorker;
  VoidCallback? _offlineStorageListener;
  bool get _isLocalMedia {
    final media = widget.anilistData;
    if (media != null &&
        (LocalLibraryPaths.isLocalMediaId(media.id) ||
            media.serviceType == ServicesType.offline)) {
      return true;
    }
    return widget.episodeList.isNotEmpty &&
        widget.episodeList.every((e) => e.source == 'local');
  }

  bool _isUpdatingChunk = false;
  GlobalKey _selectedEpisodeKey = GlobalKey();
  GlobalKey _jumpTargetKey = GlobalKey();
  Episode? _jumpTargetEpisode;
  Episode? _highlightedEpisode;
  Timer? _highlightTimer;
  int _scrollToEpGeneration = 0;
  String? _autoScrolledEpisodeSig;
  List<EpisodeSortSection> _cachedSortSections = const [];
  List<Episode> _cachedEpisodesToShow = const [];
  List<List<Episode>> _cachedChunkedEpisodes = const [];

  @override
  void initState() {
    super.initState();
    print("Episode pinged");
    downloadController = Get.isRegistered<DownloadController>()
        ? Get.find<DownloadController>()
        : Get.put(DownloadController());
    final mediaTitle = widget.anilistData?.title ??
        (widget.episodeList.isNotEmpty
            ? widget.episodeList.first.title ?? ''
            : '');
    final extName = sourceController.activeSource.value?.name ?? '';
    if (extName.isNotEmpty && mediaTitle.isNotEmpty) {
      downloadController.ensureMediaMetaLoaded(extName, mediaTitle);
    }
    _initUserProgress();
    _initEpisodes();
    _recomputeAllEpisodeData();

    _authLoginWorker = ever(auth.isLoggedIn, (_) => _initUserProgress());
    _userProgressWorker = ever(userProgress, (_) {
      _initEpisodes();
      _updateChunkIndex();
      _maybeAutoScrollToContinueEpisode();
    });
    _currentMediaWorker = ever(auth.currentMedia, (_) {
      _initUserProgress();
      _initEpisodes();
      _updateChunkIndex();
      _maybeAutoScrollToContinueEpisode();
    });

    _offlineStorageListener = () {
      final savedData =
          offlineStorage.getAnimeById(widget.anilistData?.id ?? '');
      if (savedData?.currentEpisode != null) {
        savedEpisode.value = savedData!.currentEpisode!;
        offlineWatchedEpisodes = savedData.watchedEpisodes ?? [];
        _initUserProgress();
        _initEpisodes();
        _recomputeAllEpisodeData();
        if (mounted) setState(() {});
      }
    };
    offlineStorage.addListener(_offlineStorageListener!);
    widget.jumpController?.attach(
      openGoToDialog: _openGoToEpisodeDialog,
      available: widget.episodeList.length > 1,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateChunkIndex();
        _maybeAutoScrollToContinueEpisode();
      }
    });
  }

  void _maybeAutoScrollToContinueEpisode() {
    if (!mounted || !widget.isSliverMode) return;
    if (!TickerMode.of(context)) return;
    if (widget.episodeList.isEmpty) return;

    final epNum = continueEpisode.value.number.trim();
    final safeChunk = _cachedChunkedEpisodes.isNotEmpty
        ? selectedChunkIndex.value.clamp(0, _cachedChunkedEpisodes.length - 1)
        : 0;
    final visible = _cachedChunkedEpisodes.isNotEmpty
        ? _cachedChunkedEpisodes[safeChunk]
        : _cachedEpisodesToShow;
    final targetIdx = visible.indexWhere(
      (e) => _areEpisodesEquivalent(continueEpisode.value, e),
    );
    if (targetIdx < 2) return;

    final sig = '${widget.anilistData?.id}|$epNum|$safeChunk|${visible.length}';
    if (_autoScrolledEpisodeSig == sig) return;
    _autoScrolledEpisodeSig = sig;
    _selectedEpisodeKey = GlobalKey();
    _scheduleScrollToSelectedEpisode(animate: true);
  }

  bool _episodesChanged(List<Episode> oldList, List<Episode> newList) {
    if (identical(oldList, newList)) return false;
    if (oldList.length != newList.length) return true;
    for (int i = 0; i < oldList.length; i++) {
      final a = oldList[i];
      final b = newList[i];
      if (a.number != b.number ||
          a.title != b.title ||
          a.thumbnail != b.thumbnail ||
          a.desc != b.desc ||
          a.filler != b.filler) {
        return true;
      }
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant EpisodeListBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jumpController != widget.jumpController) {
      oldWidget.jumpController?.detach(_openGoToEpisodeDialog);
      widget.jumpController?.attach(
        openGoToDialog: _openGoToEpisodeDialog,
        available: widget.episodeList.length > 1,
      );
    } else {
      widget.jumpController?.updateAvailability(widget.episodeList.length > 1);
    }
    if (_episodesChanged(oldWidget.episodeList, widget.episodeList)) {
      _initEpisodes();
      _recomputeAllEpisodeData();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeAutoScrollToContinueEpisode();
      });
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    widget.jumpController?.detach(_openGoToEpisodeDialog);
    _authLoginWorker?.dispose();
    _userProgressWorker?.dispose();
    _currentMediaWorker?.dispose();
    if (_offlineStorageListener != null) {
      offlineStorage.removeListener(_offlineStorageListener!);
    }
    super.dispose();
  }

  void _recomputeAllEpisodeData({bool preserveChunk = true}) {
    _cachedSortSections = buildEpisodeSortSections(widget.episodeList);
    _initSortGrouping();
    _cachedEpisodesToShow = _episodesForSelectedSortKey();
    _cachedChunkedEpisodes = chunkEpisodes(
      _cachedEpisodesToShow,
      calculateChunkSize(_cachedEpisodesToShow),
    );
    if (!preserveChunk && selectedChunkIndex.value != 1) {
      selectedChunkIndex.value = 1;
    }
    _updateChunkIndex();
  }

  void _updateChunkIndex() {
    try {
      if (!mounted || _isUpdatingChunk) return;
      _isUpdatingChunk = true;
      try {
        final chunkedEpisodes = _cachedChunkedEpisodes;

        if (chunkedEpisodes.length > 1) {
          final progress =
              double.tryParse(continueEpisode.value.number)?.toInt() ?? 0;
          final chunkIndex =
              findChunkIndexFromProgress(progress, chunkedEpisodes);
          final maxIndex = chunkedEpisodes.length - 1;
          final nextIndex = maxIndex < 1 ? 0 : chunkIndex.clamp(1, maxIndex);
          if (selectedChunkIndex.value != nextIndex) {
            selectedChunkIndex.value = nextIndex;
          }
        } else {
          if (selectedChunkIndex.value != 0) {
            selectedChunkIndex.value = 0;
          }
        }
      } finally {
        _isUpdatingChunk = false;
      }
    } catch (e) {
      Logger.e(e.toString(), stackTrace: StackTrace.current);
    }
  }

  void _initUserProgress() {
    final isExtensions = auth.serviceType.value == ServicesType.extensions;
    isLogged.value = isExtensions ? false : auth.isLoggedIn.value;

    int trackerProgress = 0;
    if (isLogged.value && widget.anilistData != null) {
      final trackedMedia = auth.onlineService.animeList
          .firstWhereOrNull((e) => e.id == widget.anilistData!.id);
      trackerProgress =
          double.tryParse(trackedMedia?.episodeCount ?? '')?.toInt() ?? 0;
    }

    final savedAnime =
        offlineStorage.getAnimeById(widget.anilistData?.id ?? '');
    offlineWatchedEpisodes = savedAnime?.watchedEpisodes ?? [];

    int localProgress = 0;
    final currentEp = savedAnime?.currentEpisode;
    if (currentEp != null) {
      final epNum = currentEp.number.toInt();
      final ts = currentEp.timeStampInMilliseconds ?? 0;
      final dur = currentEp.durationInMilliseconds ?? 0;
      if (dur > 0 && (ts / dur) * 100 >= settingsController.markAsCompleted) {
        localProgress = epNum;
      } else {
        localProgress = max(0, epNum - 1);
      }
    }

    final combinedProgress = max(trackerProgress, localProgress);
    if (userProgress.value != combinedProgress) {
      userProgress.value = combinedProgress;
    }
  }

  void _initEpisodes() {
    if (widget.episodeList.isEmpty) {
      final fallback = Episode(number: "1", title: context.l10n.episode1);
      savedEpisode.value = fallback;
      selectedEpisode.value = fallback;
      continueEpisode.value = fallback;
      return;
    }

    final savedData = offlineStorage.getAnimeById(widget.anilistData?.id ?? '');
    final nextEpisode = widget.episodeList
        .firstWhereOrNull((e) => e.number.toInt() == (userProgress.value + 1));
    final fallbackEP = widget.episodeList
        .firstWhereOrNull((e) => e.number.toInt() == userProgress.value);
    final saved = savedData?.currentEpisode;
    final nextSaved = saved ?? widget.episodeList[0];

    if (!savedEpisode.value.isSameEpisode(nextSaved)) {
      savedEpisode.value = nextSaved;
    }

    Episode nextSelected;
    final savedEpNum = saved?.number.toInt() ?? 0;
    final savedIsBehindTracker = userProgress.value > 0 &&
        saved != null &&
        savedEpNum > 0 &&
        savedEpNum < userProgress.value;
    if (saved != null && !savedIsBehindTracker) {
      final idx = widget.episodeList.indexWhere((e) => e.isSameEpisode(saved));
      if (idx != -1) {
        final ts = saved.timeStampInMilliseconds ?? 0;
        final dur = saved.durationInMilliseconds ?? 0;
        final isComplete =
            dur > 0 && (ts / dur) * 100 >= settingsController.markAsCompleted;
        if (isComplete && idx + 1 < widget.episodeList.length) {
          nextSelected = widget.episodeList[idx + 1];
        } else {
          nextSelected = widget.episodeList[idx];
        }
      } else {
        nextSelected = saved;
      }
    } else {
      nextSelected = nextEpisode ?? fallbackEP ?? savedEpisode.value;
    }

    if (!selectedEpisode.value.isSameEpisode(nextSelected)) {
      selectedEpisode.value = nextSelected;
    }
    if (!continueEpisode.value.isSameEpisode(nextSelected)) {
      continueEpisode.value = nextSelected;
    }
  }

  Future<void> _openGoToEpisodeDialog() async {
    if (!mounted || widget.episodeList.isEmpty) return;
    final target = await showGoToEpisodeDialog(
      context,
      episodes: _cachedEpisodesToShow.isNotEmpty
          ? _cachedEpisodesToShow
          : widget.episodeList,
      fallbackEpisodes: widget.episodeList,
    );
    if (!mounted || target == null) return;
    _jumpToEpisode(target, animate: !MediaQuery.disableAnimationsOf(context));
  }

  void _jumpToEpisode(Episode target, {bool animate = true}) {
    if (selectedViewTab.value != 0) {
      selectedViewTab.value = 0;
    }

    final inFiltered =
        _cachedEpisodesToShow.any((e) => _areEpisodesEquivalent(e, target));
    if (!inFiltered && _cachedSortSections.isNotEmpty) {
      final nextSelection = Map<String, String>.from(selectedSortValues);
      for (final section in _cachedSortSections) {
        final targetVal = target.sortMap[section.key]?.trim();
        if (targetVal != null && targetVal.isNotEmpty) {
          nextSelection[section.key] = targetVal;
        }
      }
      selectedSortValues.assignAll(nextSelection);
      _recomputeAllEpisodeData(preserveChunk: false);
    }

    final chunkedEpisodes = _cachedChunkedEpisodes;
    if (chunkedEpisodes.length > 1 && selectedChunkIndex.value != 0) {
      final matchingChunk = chunkedEpisodes.indexWhere(
        (chunk) => chunk.any((e) => _areEpisodesEquivalent(e, target)),
      );
      if (matchingChunk >= 1 && selectedChunkIndex.value != matchingChunk) {
        selectedChunkIndex.value = matchingChunk;
      }
    }

    _highlightTimer?.cancel();
    _jumpTargetEpisode = target;
    _highlightedEpisode = target;
    _jumpTargetKey = GlobalKey();
    if (mounted) {
      setState(() {});
    }

    _highlightTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted && _highlightedEpisode != null) {
        setState(() {
          _highlightedEpisode = null;
        });
      }
    });

    _scheduleScrollToSelectedEpisode(
      animate: animate,
      targetEpisode: target,
      targetKey: _jumpTargetKey,
    );
  }

  void _jumpToContinueEpisode({bool animate = true}) {
    final chunkedEpisodes = _cachedChunkedEpisodes;
    if (chunkedEpisodes.length > 1) {
      final progress =
          double.tryParse(continueEpisode.value.number)?.toInt() ?? 0;
      final chunkIndex = findChunkIndexFromProgress(progress, chunkedEpisodes);
      final maxIndex = chunkedEpisodes.length - 1;
      final nextIndex = maxIndex < 1 ? 0 : chunkIndex.clamp(1, maxIndex);
      if (selectedChunkIndex.value != nextIndex) {
        selectedChunkIndex.value = nextIndex;
      }
    }
    _jumpTargetEpisode = null;
    _selectedEpisodeKey = GlobalKey();
    _scheduleScrollToSelectedEpisode(
      animate: animate && !MediaQuery.disableAnimationsOf(context),
    );
  }

  void _scheduleScrollToSelectedEpisode({
    required bool animate,
    int attempt = 0,
    int? generation,
    Episode? targetEpisode,
    GlobalKey? targetKey,
  }) {
    final activeGen = generation ?? ++_scrollToEpGeneration;
    final resolvedTarget = targetEpisode ?? continueEpisode.value;
    final resolvedKey = targetKey ?? _selectedEpisodeKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || activeGen != _scrollToEpGeneration) return;
      final targetCtx = resolvedKey.currentContext;
      if (targetCtx != null && targetCtx.mounted) {
        Scrollable.ensureVisible(
          targetCtx,
          alignment: 0.3,
          duration:
              animate ? const Duration(milliseconds: 300) : Duration.zero,
          curve: Curves.easeOutCubic,
        );
        return;
      }

      final scrollable = Scrollable.maybeOf(context);
      if (scrollable == null) return;
      final chunkedEpisodes = _cachedChunkedEpisodes;
      final safeChunk = chunkedEpisodes.isNotEmpty
          ? selectedChunkIndex.value.clamp(0, chunkedEpisodes.length - 1)
          : 0;
      final visibleEpisodes = chunkedEpisodes.isNotEmpty
          ? chunkedEpisodes[safeChunk]
          : _cachedEpisodesToShow;
      final targetIdx = visibleEpisodes.indexWhere(
        (e) => _areEpisodesEquivalent(resolvedTarget, e),
      );
      if (targetIdx < 0) return;

      final position = scrollable.position;
      if (!position.hasContentDimensions) {
        if (attempt < 5) {
          _scheduleScrollToSelectedEpisode(
            animate: animate,
            attempt: attempt + 1,
            generation: activeGen,
            targetEpisode: resolvedTarget,
            targetKey: resolvedKey,
          );
        }
        return;
      }

      final viewport = position.viewportDimension;
      final approxItemHeight =
          EpisodeStyleRegistry.activeStyle.id == 'minimal' ? 86.0 : 170.0;
      double estimatedOffset;
      if (attempt == 0) {
        estimatedOffset = 520.0 + targetIdx * approxItemHeight - viewport * 0.3;
      } else {
        final listFraction =
            visibleEpisodes.isEmpty ? 0.0 : (targetIdx / visibleEpisodes.length);
        final listStart = 480.0.clamp(0.0, position.maxScrollExtent);
        estimatedOffset = listStart +
            (position.maxScrollExtent - listStart) * listFraction -
            viewport * 0.2;
      }
      position.jumpTo(estimatedOffset.clamp(0.0, position.maxScrollExtent));

      if (attempt < 5) {
        _scheduleScrollToSelectedEpisode(
          animate: false,
          attempt: attempt + 1,
          generation: activeGen,
          targetEpisode: resolvedTarget,
          targetKey: resolvedKey,
        );
      }
    });
  }

  bool _isEpisodeWatched(Episode episode) {
    final inOfflineWatched =
        offlineWatchedEpisodes.any((e) => e.isSameEpisode(episode));
    if (inOfflineWatched) return true;

    final ts = episode.timeStampInMilliseconds ?? 0;
    final dur = episode.durationInMilliseconds ?? 0;
    if (dur > 0 && (ts / dur) * 100 >= settingsController.markAsCompleted) {
      return true;
    }

    final hasSortSections = _cachedSortSections.isNotEmpty;
    if (!hasSortSections) {
      final epNum = episode.number.toInt();
      if (epNum > 0 && epNum <= userProgress.value) return true;
    }

    return false;
  }

  double _calculateEpisodeProgress(Episode episode) {
    final savedEP = offlineWatchedEpisodes.cast<Episode?>().firstWhere(
          (e) => e?.isSameEpisode(episode) ?? false,
          orElse: () => null,
        );

    final target = savedEP ??
        (savedEpisode.value.isSameEpisode(episode) ? savedEpisode.value : null);
    if (target?.timeStampInMilliseconds != null &&
        target?.durationInMilliseconds != null &&
        target!.durationInMilliseconds! > 0) {
      return target.timeStampInMilliseconds! / target.durationInMilliseconds!;
    }

    return 0.0;
  }

  void _initSortGrouping() {
    final savedData = offlineStorage.getAnimeById(widget.anilistData?.id ?? '');
    final savedSortMap = savedData?.currentEpisode?.sortMap ?? {};
    final sections = _cachedSortSections.isNotEmpty
        ? _cachedSortSections
        : buildEpisodeSortSections(widget.episodeList);
    final nextSelection = <String, String>{};

    for (final section in sections) {
      final availableValues = _availableValuesForKey(
        section.key,
        sections: sections,
        activeSelection: selectedSortValues,
      );
      if (availableValues.isEmpty) continue;

      final currentValue =
          selectedSortValues[section.key] ?? savedSortMap[section.key];
      nextSelection[section.key] =
          (currentValue != null && availableValues.contains(currentValue))
              ? currentValue
              : availableValues.first;
    }

    if (selectedSortValues.length != nextSelection.length ||
        nextSelection.entries
            .any((e) => selectedSortValues[e.key] != e.value)) {
      selectedSortValues.assignAll(nextSelection);
    }
  }

  List<Episode> _episodesForSelectedSortKey() {
    final filteredEpisodes = widget.episodeList.where((episode) {
      final sortMap = episode.sortMap;
      return selectedSortValues.entries.every(
        (entry) => sortMap[entry.key]?.trim() == entry.value,
      );
    }).toList();

    filteredEpisodes.sort(_compareEpisodesByNumber);
    return filteredEpisodes;
  }

  void _handleEpisodeSelection(Episode episode) {
    selectedEpisode.value = episode;
    fetchServers(episode);
  }

  List<String> _availableValuesForKey(
    String key, {
    List<EpisodeSortSection>? sections,
    Map<String, String>? activeSelection,
  }) {
    final effectiveSelection = activeSelection ?? selectedSortValues;
    final values = widget.episodeList
        .where((episode) {
          final sortMap = episode.sortMap;
          return effectiveSelection.entries.every((entry) {
            if (entry.key == key) return true;
            return sortMap[entry.key]?.trim() == entry.value;
          });
        })
        .map((episode) => episode.sortMap[key]?.trim())
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList()
      ..sort(compareEpisodeSortValues);

    if (values.isNotEmpty) return values;

    final fallbackSection = (sections ??
            (_cachedSortSections.isNotEmpty
                ? _cachedSortSections
                : buildEpisodeSortSections(widget.episodeList)))
        .firstWhereOrNull((section) => section.key == key);
    return fallbackSection?.values ?? const [];
  }

  bool _areEpisodesEquivalent(Episode first, Episode second) {
    return first.isSameEpisode(second);
  }

  int _compareEpisodesByNumber(Episode first, Episode second) {
    final firstNumber = double.tryParse(first.number.trim());
    final secondNumber = double.tryParse(second.number.trim());

    if (firstNumber != null && secondNumber != null) {
      final numberComparison = firstNumber.compareTo(secondNumber);
      if (numberComparison != 0) return numberComparison;
    } else if (firstNumber != null) {
      return -1;
    } else if (secondNumber != null) {
      return 1;
    }

    return first.number.compareTo(second.number);
  }

  Future<void> fetchServers(Episode ep, {bool bypassDialog = false}) async {
    widget.onEpisodeOpened?.call(ep);
    final mediaData =
        widget.anilistData ?? Media(serviceType: ServicesType.extensions);
    await EpisodeListBuilder.showServerSheet(
      context,
      episode: ep,
      episodeList: widget.episodeList,
      anilistData: mediaData,
      bypassDialog: bypassDialog,
    );
    _initUserProgress();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.episodeList.isEmpty) {
      if (widget.isSliverMode) {
        return const SliverToBoxAdapter(
          child: SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Obx(() {
      if (_cachedChunkedEpisodes.isEmpty && widget.episodeList.isNotEmpty) {
        _recomputeAllEpisodeData();
      }
      final sortSections = _cachedSortSections;
      final currentStyle = EpisodeStyleRegistry.activeStyle;
      final mediaTitle = widget.anilistData?.title ??
          (widget.episodeList.isNotEmpty
              ? widget.episodeList.first.title ?? ''
              : '');
      final extName = sourceController.activeSource.value?.name ?? '';
      final builtInDownloaded =
          downloadController.getDownloadedEpisodes(extName, mediaTitle);
      final downloadedEpisodes = <DownloadedEpisodeMeta>[
        ...builtInDownloaded,
      ];
      if (Platform.isWindows) {
        final ytDlpSvc = YtDlpDownloaderService.to;
        ytDlpSvc.downloadedScanRevision.value;
        final ytDownloaded = ytDlpSvc.getYtDlpDownloadedEpisodes(
          mediaTitle,
          knownEpisodes: widget.episodeList,
        );
        final existingPaths = downloadedEpisodes
            .map((e) => e.filePath.toLowerCase())
            .toSet();
        for (final ytItem in ytDownloaded) {
          if (!existingPaths.contains(ytItem.filePath.toLowerCase())) {
            downloadedEpisodes.add(ytItem);
          }
        }
        downloadedEpisodes.sort((a, b) {
          final an = double.tryParse(a.episode.number) ?? 999999;
          final bn = double.tryParse(b.episode.number) ?? 999999;
          return an.compareTo(bn);
        });
      }
      final isDownloadedTab = !_isLocalMedia && selectedViewTab.value == 1;

      final chunkedEpisodes = _cachedChunkedEpisodes;
      final safeChunkIndex = chunkedEpisodes.isEmpty
          ? 0
          : selectedChunkIndex.value.clamp(0, chunkedEpisodes.length - 1);
      final rawSelectedEpisodes = chunkedEpisodes.isNotEmpty
          ? chunkedEpisodes[safeChunkIndex]
          : <Episode>[];
      final selectedEpisodes = isDescending.value
          ? rawSelectedEpisodes.reversed.toList()
          : rawSelectedEpisodes;

      if (widget.isSliverMode) {
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: _buildHeaderCard(
                context,
                sortSections: sortSections,
                chunkedEpisodes: chunkedEpisodes,
                downloadedCount: downloadedEpisodes.length,
                isDownloadedTab: isDownloadedTab,
                extName: extName,
                mediaTitle: mediaTitle,
              ),
            ),
            if (isDownloadedTab)
              if (downloadedEpisodes.isEmpty)
                SliverToBoxAdapter(
                  child: _buildDownloadedEmptyState(context, mediaTitle),
                )
              else ...[
                if (Platform.isWindows)
                  SliverToBoxAdapter(
                    child: _buildLinkedFolderBar(context, mediaTitle),
                  ),
                if (currentStyle.isGrid)
                  SliverGrid.builder(
                  gridDelegate: buildMediaEntryGridDelegate(context),
                  itemCount: downloadedEpisodes.length,
                  itemBuilder: (context, index) {
                    final item = downloadedEpisodes[index];
                    final episode = item.episode;
                    final isSelected =
                        _areEpisodesEquivalent(selectedEpisode.value, episode);
                    final isWatched = _isEpisodeWatched(episode);
                    final prog = _calculateEpisodeProgress(episode);

                    return currentStyle
                        .builder(
                          context,
                          episode,
                          isSelected,
                          isWatched,
                          prog,
                          widget.anilistData,
                          () => _playDownloadedEpisode(
                              item, downloadedEpisodes, extName, mediaTitle),
                          () => _playDownloadedEpisode(
                              item, downloadedEpisodes, extName, mediaTitle),
                          downloadButton: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: context.colors.error,
                              size: 20,
                            ),
                            onPressed: () => _confirmDeleteEpisode(
                                context, item, extName, mediaTitle),
                          ),
                        )
                        .animatePop(index: index, slideX: 0.0, slideY: 1.0);
                  },
                )
              else
                SliverList.builder(
                  itemCount: downloadedEpisodes.length,
                  itemBuilder: (context, index) {
                    final item = downloadedEpisodes[index];
                    final episode = item.episode;
                    final isSelected =
                        _areEpisodesEquivalent(selectedEpisode.value, episode);
                    final isWatched = _isEpisodeWatched(episode);
                    final prog = _calculateEpisodeProgress(episode);

                    final isLast = index == downloadedEpisodes.length - 1;
                    return Padding(
                      padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
                      child: currentStyle.builder(
                        context,
                        episode,
                        isSelected,
                        isWatched,
                        prog,
                        widget.anilistData,
                        () => _playDownloadedEpisode(
                            item, downloadedEpisodes, extName, mediaTitle),
                        () => _playDownloadedEpisode(
                            item, downloadedEpisodes, extName, mediaTitle),
                        isFirst: index == 0,
                        isLast: isLast,
                        downloadButton: IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: context.colors.error,
                            size: 20,
                          ),
                          onPressed: () => _confirmDeleteEpisode(
                              context, item, extName, mediaTitle),
                        ),
                      ),
                    ).animatePop(index: index);
                  },
                ),
              ]
            else if (currentStyle.isGrid)
              SliverGrid.builder(
                gridDelegate: buildMediaEntryGridDelegate(context),
                itemCount: selectedEpisodes.length,
                itemBuilder: (context, index) {
                  final episode = selectedEpisodes[index];
                  final isSelected =
                      _areEpisodesEquivalent(selectedEpisode.value, episode);
                  final isJumpTarget = _jumpTargetEpisode != null &&
                      _areEpisodesEquivalent(_jumpTargetEpisode!, episode);
                  final isHighlighted = _highlightedEpisode != null &&
                      _areEpisodesEquivalent(_highlightedEpisode!, episode);
                  final isWatched = _isEpisodeWatched(episode);
                  final prog = _calculateEpisodeProgress(episode);

                  Widget tile = currentStyle.builder(
                    context,
                    episode,
                    isSelected,
                    isWatched,
                    prog,
                    widget.anilistData,
                    () => _handleEpisodeSelection(episode),
                    () {
                      selectedEpisode.value = episode;
                      fetchServers(episode, bypassDialog: true);
                    },
                    downloadButton: _isLocalMedia
                        ? null
                        : _buildEpisodeDownloadButton(
                            context,
                            episode,
                            extName,
                            mediaTitle,
                          ),
                  ).animatePop(index: index);
                  if (isHighlighted) {
                    tile = _wrapEpisodeHighlight(context, tile);
                  }
                  if (isJumpTarget) {
                    return KeyedSubtree(key: _jumpTargetKey, child: tile);
                  }
                  if (isSelected) {
                    return KeyedSubtree(key: _selectedEpisodeKey, child: tile);
                  }
                  return tile;
                },
              )
            else
              SliverList.builder(
                itemCount: selectedEpisodes.length,
                itemBuilder: (context, index) {
                  final episode = selectedEpisodes[index];
                  final isSelected =
                      _areEpisodesEquivalent(selectedEpisode.value, episode);
                  final isJumpTarget = _jumpTargetEpisode != null &&
                      _areEpisodesEquivalent(_jumpTargetEpisode!, episode);
                  final isHighlighted = _highlightedEpisode != null &&
                      _areEpisodesEquivalent(_highlightedEpisode!, episode);
                  final isWatched = _isEpisodeWatched(episode);
                  final prog = _calculateEpisodeProgress(episode);

                  final isLast = index == selectedEpisodes.length - 1;
                  Widget card = currentStyle.builder(
                    context,
                    episode,
                    isSelected,
                    isWatched,
                    prog,
                    widget.anilistData,
                    () => _handleEpisodeSelection(episode),
                    () {
                      selectedEpisode.value = episode;
                      fetchServers(episode, bypassDialog: true);
                    },
                    isFirst: index == 0,
                    isLast: isLast,
                    downloadButton: _isLocalMedia
                        ? null
                        : _buildEpisodeDownloadButton(
                            context,
                            episode,
                            extName,
                            mediaTitle,
                          ),
                  );
                  if (isHighlighted) {
                    card = _wrapEpisodeHighlight(context, card);
                  }
                  final tile = Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
                    child: card,
                  ).animatePop(index: index);
                  if (isJumpTarget) {
                    return KeyedSubtree(key: _jumpTargetKey, child: tile);
                  }
                  if (isSelected) {
                    return KeyedSubtree(key: _selectedEpisodeKey, child: tile);
                  }
                  return tile;
                },
              ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderCard(
            context,
            sortSections: sortSections,
            chunkedEpisodes: chunkedEpisodes,
            downloadedCount: downloadedEpisodes.length,
            isDownloadedTab: isDownloadedTab,
            extName: extName,
            mediaTitle: mediaTitle,
          ),
          if (isDownloadedTab)
            if (downloadedEpisodes.isEmpty)
              _buildDownloadedEmptyState(context, mediaTitle)
            else ...[
              if (Platform.isWindows)
                _buildLinkedFolderBar(context, mediaTitle),
              ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: downloadedEpisodes.length,
                itemBuilder: (context, index) {
                  final item = downloadedEpisodes[index];
                  final episode = item.episode;
                  final isSelected =
                      _areEpisodesEquivalent(selectedEpisode.value, episode);
                  final isWatched = _isEpisodeWatched(episode);
                  final prog = _calculateEpisodeProgress(episode);

                  final isLast = index == downloadedEpisodes.length - 1;
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
                    child: currentStyle.builder(
                      context,
                      episode,
                      isSelected,
                      isWatched,
                      prog,
                      widget.anilistData,
                      () => _playDownloadedEpisode(
                          item, downloadedEpisodes, extName, mediaTitle),
                      () => _playDownloadedEpisode(
                          item, downloadedEpisodes, extName, mediaTitle),
                      isFirst: index == 0,
                      isLast: isLast,
                      downloadButton: IconButton(
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: context.colors.error,
                          size: 20,
                        ),
                        onPressed: () => _confirmDeleteEpisode(
                            context, item, extName, mediaTitle),
                      ),
                    ),
                  ).animatePop(index: index);
                },
              ),
            ]
          else
            ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: selectedEpisodes.length,
              itemBuilder: (context, index) {
                final episode = selectedEpisodes[index];
                final isSelected =
                    _areEpisodesEquivalent(selectedEpisode.value, episode);
                final isWatched = _isEpisodeWatched(episode);
                final prog = _calculateEpisodeProgress(episode);

                final isLast = index == selectedEpisodes.length - 1;
                return Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
                  child: currentStyle.builder(
                    context,
                    episode,
                    isSelected,
                    isWatched,
                    prog,
                    widget.anilistData,
                    () => _handleEpisodeSelection(episode),
                    () {
                      selectedEpisode.value = episode;
                      fetchServers(episode, bypassDialog: true);
                    },
                    isFirst: index == 0,
                    isLast: isLast,
                    downloadButton: _isLocalMedia
                        ? null
                        : _buildEpisodeDownloadButton(
                            context,
                            episode,
                            extName,
                            mediaTitle,
                          ),
                  ),
                ).animatePop(index: index);
              },
            ),
        ],
      );
    });
  }

  Widget _buildDropdownPill({
    required BuildContext context,
    required String label,
    Widget? leading,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    return Container(
      height: 36,
      padding: EdgeInsets.only(left: leading != null ? 8 : 14, right: 14),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.outline.opaque(0.12, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: 8),
          ],
          AnymeXText(
            label,
            size: 12.5,
            variant: TextVariant.semiBold,
            color: colors.onSurface,
          ),
          const SizedBox(width: 5),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: colors.onSurface.opaque(0.7, iReallyMeanIt: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs({
    required BuildContext context,
    required int onlineCount,
    required int downloadedCount,
    required bool isDownloadedTab,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    final activeTabBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.15)!
        .opaque(0.65, iReallyMeanIt: true);

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outline.opaque(0.12, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => selectedViewTab.value = 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: !isDownloadedTab ? activeTabBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: AnymeXText(
                  context.l10n.onlineCount(onlineCount),
                  size: 12,
                  variant:
                      !isDownloadedTab ? TextVariant.bold : TextVariant.regular,
                  color: !isDownloadedTab
                      ? colors.onSurface
                      : colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => selectedViewTab.value = 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDownloadedTab ? activeTabBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: AnymeXText(
                  context.l10n.downloadedCount(downloadedCount),
                  size: 12,
                  variant:
                      isDownloadedTab ? TextVariant.bold : TextVariant.regular,
                  color: isDownloadedTab
                      ? colors.onSurface
                      : colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderActionButton({
    required BuildContext context,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          width: 38,
          decoration: BoxDecoration(
            color: containerBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.outline.opaque(0.12, iReallyMeanIt: true),
            ),
          ),
          child: Icon(
            icon,
            size: 18,
            color: colors.onSurface.opaque(0.85, iReallyMeanIt: true),
          ),
        ),
      ),
    );
  }

  Widget _buildSeasonDropdown(BuildContext context) {
    final currentSeason = widget.selectedSeason ?? widget.seasons.first;
    final currentLabel = formatSeasonDisplayLabel(
      title: currentSeason.title,
      seasonNumber: currentSeason.seasonNumber,
    );
    final currentCover = currentSeason.cover;
    final Widget? pillLeading = widget.isSeasonLoading
        ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.colors.primary,
            ),
          )
        : (currentCover != null && currentCover.isNotEmpty)
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AnymeXImage(
                  imageUrl: currentCover,
                  width: 22,
                  height: 22,
                  radius: 10,
                ),
              )
            : null;

    return AnymeXPopupMenuButton<XSeason>(
      title: 'Seasons',
      theme: Theme.of(context),
      items: widget.seasons.map((season) {
        final isSelected = season.url == currentSeason.url &&
            season.title == currentSeason.title &&
            season.seasonNumber == currentSeason.seasonNumber;
        final label = formatSeasonDisplayLabel(
          title: season.title,
          seasonNumber: season.seasonNumber,
        );
        final cover = season.cover;
        final sub = formatSeasonSubtitle(
          displayLabel: label,
          seasonNumber: season.seasonNumber,
        );

        return AnymeXMenuItem<XSeason>(
          title: label,
          subtitle: sub,
          value: season,
          leading: (cover != null && cover.isNotEmpty)
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: AnymeXImage(
                    imageUrl: cover,
                    width: 30,
                    height: 42,
                    radius: 6,
                  ),
                )
              : null,
          trailing: isSelected
              ? Icon(Icons.check_rounded,
                  size: 16, color: context.colors.primary)
              : null,
          color: isSelected ? context.colors.primary : null,
          onTap: () {
            if (!isSelected) {
              widget.onSeasonSelected?.call(season);
            }
          },
        );
      }).toList(),
      child: _buildDropdownPill(
        context: context,
        label: currentLabel,
        leading: pillLeading,
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context, {
    required List<EpisodeSortSection> sortSections,
    required List<List<Episode>> chunkedEpisodes,
    required int downloadedCount,
    required bool isDownloadedTab,
    required String extName,
    required String mediaTitle,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_isLocalMedia || widget.onSettingsTap != null) ...[
            Row(
              children: [
                if (!_isLocalMedia) ...[
                  Expanded(
                    child: _buildSegmentedTabs(
                      context: context,
                      onlineCount: widget.episodeList.length,
                      downloadedCount: downloadedCount,
                      isDownloadedTab: isDownloadedTab,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildHeaderActionButton(
                    context: context,
                    icon: Icons.file_download_outlined,
                    onTap: () =>
                        _showBatchDownloadSheet(context, extName, mediaTitle),
                  ),
                ] else
                  const Spacer(),
                if (widget.onSettingsTap != null) ...[
                  const SizedBox(width: 8),
                  _buildHeaderActionButton(
                    context: context,
                    icon: Icons.tune_rounded,
                    onTap: widget.onSettingsTap!,
                  ),
                ],
              ],
            ),
          ],
          if (!isDownloadedTab) ...[
            if (!_isLocalMedia || widget.onSettingsTap != null)
              const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.seasons.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _buildSeasonDropdown(context),
                          ),
                        ...sortSections.map((section) {
                          if (widget.seasons.isNotEmpty &&
                              section.key == 'season') {
                            return const SizedBox.shrink();
                          }
                          final values = _availableValuesForKey(section.key,
                              sections: sortSections);
                          if (values.length <= 1) {
                            return const SizedBox.shrink();
                          }

                          final currentValue =
                              selectedSortValues[section.key] ?? values.first;
                          final currentLabel = formatEpisodeSortLabel(
                            section.labelPrefix,
                            currentValue,
                          );

                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AnymeXPopupMenuButton<String>(
                              title: section.title,
                              theme: Theme.of(context),
                              items: values.map((val) {
                                final isSelected =
                                    selectedSortValues[section.key] == val;
                                final displayLabel = formatEpisodeSortLabel(
                                  section.labelPrefix,
                                  val,
                                );
                                return AnymeXMenuItem<String>(
                                  title: displayLabel,
                                  value: val,
                                  trailing: isSelected
                                      ? Icon(Icons.check_rounded,
                                          size: 16,
                                          color: context.colors.primary)
                                      : null,
                                  color: isSelected
                                      ? context.colors.primary
                                      : null,
                                  onTap: () {
                                    if (selectedSortValues[section.key] !=
                                        val) {
                                      selectedSortValues[section.key] = val;
                                      _recomputeAllEpisodeData(
                                          preserveChunk: false);
                                    }
                                  },
                                );
                              }).toList(),
                              child: _buildDropdownPill(
                                context: context,
                                label: currentLabel,
                              ),
                            ),
                          );
                        }),
                        if (chunkedEpisodes.isNotEmpty) ...[
                          Builder(builder: (context) {
                            final safeChunkIndex = selectedChunkIndex.value
                                .clamp(0, chunkedEpisodes.length - 1);
                            final chunkLabel = safeChunkIndex == 0
                                ? 'All'
                                : context.l10n.epRange(
                                    formatEpisodeNumberLabel(
                                        chunkedEpisodes[safeChunkIndex]
                                            .first
                                            .number),
                                    formatEpisodeNumberLabel(
                                        chunkedEpisodes[safeChunkIndex]
                                            .last
                                            .number),
                                  );

                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: AnymeXPopupMenuButton<int>(
                                title: context.l10n.episodeRange,
                                theme: Theme.of(context),
                                items: List.generate(chunkedEpisodes.length,
                                    (index) {
                                  final isSelected = safeChunkIndex == index;
                                  final label = index == 0
                                      ? context.l10n.allWithCount(
                                          '${_cachedEpisodesToShow.length}')
                                      : context.l10n.epRangeWithCount(
                                          formatEpisodeNumberLabel(
                                              chunkedEpisodes[index]
                                                  .first
                                                  .number),
                                          formatEpisodeNumberLabel(
                                              chunkedEpisodes[index]
                                                  .last
                                                  .number),
                                          '${chunkedEpisodes[index].length}',
                                        );
                                  return AnymeXMenuItem<int>(
                                    title: label,
                                    value: index,
                                    trailing: isSelected
                                        ? Icon(Icons.check_rounded,
                                            size: 16,
                                            color: context.colors.primary)
                                        : null,
                                    color: isSelected
                                        ? context.colors.primary
                                        : null,
                                    onTap: () {
                                      if (selectedChunkIndex.value != index) {
                                        selectedChunkIndex.value = index;
                                      }
                                    },
                                  );
                                }),
                                child: _buildDropdownPill(
                                  context: context,
                                  label: chunkLabel,
                                ),
                              ),
                            );
                          }),
                        ],
                        Obx(() {
                          final desc = isDescending.value;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AnymeXPopupMenuButton<bool>(
                              title: 'Order',
                              theme: Theme.of(context),
                              items: [
                                AnymeXMenuItem<bool>(
                                  title: 'Ascending',
                                  value: false,
                                  leadingIcon: Icons.arrow_upward_rounded,
                                  trailing: !desc
                                      ? Icon(Icons.check_rounded,
                                          size: 16,
                                          color: context.colors.primary)
                                      : null,
                                  color: !desc ? context.colors.primary : null,
                                  onTap: () => isDescending.value = false,
                                ),
                                AnymeXMenuItem<bool>(
                                  title: 'Descending',
                                  value: true,
                                  leadingIcon: Icons.arrow_downward_rounded,
                                  trailing: desc
                                      ? Icon(Icons.check_rounded,
                                          size: 16,
                                          color: context.colors.primary)
                                      : null,
                                  color: desc ? context.colors.primary : null,
                                  onTap: () => isDescending.value = true,
                                ),
                              ],
                              child: _buildDropdownPill(
                                context: context,
                                label: desc ? 'Descending' : 'Ascending',
                              ),
                            ),
                          );
                        }),
                        Obx(() {
                          final activeTheme = MediaEntryTileTheme.fromId(
                            EpisodeStyleRegistry.currentStyleId.value,
                          );
                          final activeMode = MediaEntryTileMode.fromId(
                            settingsController.entryTileMode,
                          );
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (activeTheme != MediaEntryTileTheme.grid) ...[
                                AnymeXPopupMenuButton<MediaEntryTileMode>(
                                  title: 'Detail Mode',
                                  theme: Theme.of(context),
                                  items: MediaEntryTileMode.values.map((mode) {
                                    final isSelected = activeMode == mode;
                                    return AnymeXMenuItem<MediaEntryTileMode>(
                                      title: mode.displayName,
                                      value: mode,
                                      trailing: isSelected
                                          ? Icon(Icons.check_rounded,
                                              size: 16,
                                              color: context.colors.primary)
                                          : null,
                                      color: isSelected
                                          ? context.colors.primary
                                          : null,
                                      onTap: () {
                                        settingsController.entryTileMode =
                                            mode.name;
                                      },
                                    );
                                  }).toList(),
                                  child: _buildDropdownPill(
                                    context: context,
                                    label: activeMode.displayName,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              AnymeXPopupMenuButton<MediaEntryTileTheme>(
                                title: context.l10n.layoutStyle,
                                theme: Theme.of(context),
                                items: MediaEntryTileTheme.values.map((theme) {
                                  final isSelected = activeTheme == theme;
                                  return AnymeXMenuItem<MediaEntryTileTheme>(
                                    title: theme.displayName,
                                    value: theme,
                                    trailing: isSelected
                                        ? Icon(Icons.check_rounded,
                                            size: 16,
                                            color: context.colors.primary)
                                        : null,
                                    color: isSelected
                                        ? context.colors.primary
                                        : null,
                                    onTap: () {
                                      EpisodeStyleRegistry.setStyle(theme.name);
                                    },
                                  );
                                }).toList(),
                                child: _buildDropdownPill(
                                  context: context,
                                  label: activeTheme.displayName,
                                ),
                              ),
                            ],
                          );
                        }),
                        if (_cachedEpisodesToShow.length > 10) ...[
                          const SizedBox(width: 8),
                          Obx(() {
                            final epLabel = formatEpisodeNumberLabel(
                                continueEpisode.value.number);
                            return InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _jumpToContinueEpisode(animate: true),
                              child: Container(
                                height: 36,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: context.colors.primary
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: context.colors.primary
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.my_location_rounded,
                                      size: 14,
                                      color: context.colors.primary,
                                    ),
                                    const SizedBox(width: 5),
                                    AnymeXText(
                                      'EP $epLabel',
                                      size: 12,
                                      variant: TextVariant.semiBold,
                                      color: context.colors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                        if (_cachedEpisodesToShow.length > 5) ...[
                          const SizedBox(width: 8),
                          Tooltip(
                            message: 'Jump to episode number',
                            waitDuration: const Duration(milliseconds: 350),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: _openGoToEpisodeDialog,
                              child: Container(
                                height: 36,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: Color.lerp(
                                    context.colors.surfaceContainerHighest,
                                    context.colors.primaryContainer,
                                    0.1,
                                  )!
                                      .opaque(0.3, iReallyMeanIt: true),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: context.colors.outline
                                        .opaque(0.12, iReallyMeanIt: true),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.tag_rounded,
                                      size: 14,
                                      color: context.colors.onSurface
                                          .opaque(0.85, iReallyMeanIt: true),
                                    ),
                                    const SizedBox(width: 4),
                                    AnymeXText(
                                      'Go to EP',
                                      size: 12,
                                      variant: TextVariant.semiBold,
                                      color: context.colors.onSurface,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnymeXText(
                  '${_cachedEpisodesToShow.length} episodes',
                  size: 12,
                  variant: TextVariant.regular,
                  color:
                      context.colors.primary.opaque(0.85, iReallyMeanIt: true),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _wrapEpisodeHighlight(BuildContext context, Widget child) {
    final primary = context.colors.primary;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primary, width: 2),
        color: primary.withValues(alpha: 0.08),
      ),
      child: child,
    );
  }

  Future<void> _pickAndLinkLocalFolder(
    BuildContext context,
    String mediaTitle,
  ) async {
    final svc = YtDlpDownloaderService.to;
    final current = svc.getLinkedFolderForAnime(mediaTitle) ??
        DownloadKeys.ytDlpDownloadsPath.get<String>('').trim();
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Point to Local Folder for $mediaTitle',
      initialDirectory: current.isNotEmpty ? current : null,
    );
    if (picked != null && picked.trim().isNotEmpty) {
      svc.setLinkedFolderForAnime(mediaTitle, picked.trim());
    }
  }

  Widget _buildLinkedFolderBar(BuildContext context, String mediaTitle) {
    final svc = YtDlpDownloaderService.to;
    final linked = svc.getLinkedFolderForAnime(mediaTitle);
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            linked != null ? Icons.folder_rounded : Icons.folder_open_outlined,
            size: 15,
            color: colors.onSurface.opaque(0.6),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: AnymeXText(
              linked ?? 'Auto-matched from downloads folder',
              size: 11.5,
              color: colors.onSurface.opaque(0.6),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => _pickAndLinkLocalFolder(context, mediaTitle),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(linked != null ? 'Change Folder' : 'Link Folder'),
          ),
          if (linked != null)
            IconButton(
              tooltip: 'Unlink folder (use auto-match)',
              visualDensity: VisualDensity.compact,
              onPressed: () => svc.unlinkFolderForAnime(mediaTitle),
              icon: Icon(
                Icons.link_off_rounded,
                size: 16,
                color: colors.onSurface.opaque(0.6),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDownloadedEmptyState(BuildContext context, String mediaTitle) {
    final linked = Platform.isWindows
        ? YtDlpDownloaderService.to.getLinkedFolderForAnime(mediaTitle)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_download_outlined,
              size: 48,
              color: context.colors.onSurface.opaque(0.4),
            ),
            const SizedBox(height: 12),
            AnymeXText(
              linked != null
                  ? 'No .mkv or .mp4 files found in:\n$linked'
                  : context.l10n.noDownloadedEpisodesFoundForThis,
              size: 14,
              variant: TextVariant.semiBold,
              textAlign: TextAlign.center,
              color: context.colors.onSurface.opaque(0.7),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (Platform.isWindows)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _pickAndLinkLocalFolder(context, mediaTitle),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.colors.primary,
                      side: BorderSide(
                        color: context.colors.primary.opaque(0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: Text(
                      linked != null ? 'Change Folder' : 'Link Local Folder',
                    ),
                  ),
                if (linked != null && Platform.isWindows)
                  TextButton.icon(
                    onPressed: () => YtDlpDownloaderService.to
                        .unlinkFolderForAnime(mediaTitle),
                    icon: const Icon(Icons.link_off_rounded, size: 16),
                    label: const Text('Unlink'),
                  ),
                AnymeXContainerButton(
                  onTap: () => selectedViewTab.value = 0,
                  radius: 12,
                  color: context.colors.primary,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: AnymeXText(
                      context.l10n.switchToOnline,
                      color: context.colors.onPrimary,
                      variant: TextVariant.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  OfflineMedia _getOfflineMedia(String mediaTitle) {
    return widget.anilistData?.toOfflineMedia() ??
        OfflineMedia(mediaId: mediaTitle, name: mediaTitle, poster: null);
  }

  Widget _buildEpisodeDownloadButton(
    BuildContext context,
    Episode episode,
    String extName,
    String mediaTitle,
  ) {
    if (extName.isEmpty || mediaTitle.isEmpty) {
      return const SizedBox.shrink();
    }
    return Obx(() {
      final state = downloadController.getEpisodeState(
        extName,
        mediaTitle,
        episode.number,
        episode.sortMap,
      );
      final colors = context.colors;

      switch (state.status) {
        case DownloadItemStatus.downloaded:
          return Tooltip(
            message: context.l10n.downloaded2,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  snackBar(context.l10n.episodeIsDownloaded(episode.number.toString()));
                },
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  width: 32,
                  height: 32,
                  decoration: AnymeXBorder.decoration(
                    context,
                    color: colors.primary.opaque(0.15, iReallyMeanIt: true),
                    radius: 10,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: colors.primary,
                    size: 16,
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.downloading:
          return Tooltip(
            message: context.l10n.downloading2(((state.progress * 100).toInt()).toString()),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (state.taskId != null) {
                    downloadController.pauseDownload(state.taskId!);
                  }
                },
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  width: 32,
                  height: 32,
                  decoration: AnymeXBorder.decoration(
                    context,
                    color: colors.primary.opaque(0.1, iReallyMeanIt: true),
                    radius: 10,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          value: state.progress > 0 ? state.progress : null,
                          strokeWidth: 2,
                          color: colors.primary,
                        ),
                      ),
                      Icon(
                        Icons.pause_rounded,
                        size: 12,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.queued:
          return Tooltip(
            message: context.l10n.queuedForDownload,
            child: Container(
              clipBehavior: Clip.antiAlias,
              width: 32,
              height: 32,
              decoration: AnymeXBorder.decoration(
                context,
                color: colors.surfaceContainerHighest
                    .opaque(0.3, iReallyMeanIt: true),
                radius: 10,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: colors.primary.opaque(0.6),
                    ),
                  ),
                  Icon(
                    Icons.access_time_rounded,
                    size: 11,
                    color: colors.primary.opaque(0.6),
                  ),
                ],
              ),
            ),
          );
        case DownloadItemStatus.failed:
          return Tooltip(
            message: context.l10n.downloadFailedTapToRetry,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  final activeSrc = sourceController.activeSource.value;
                  if (activeSrc != null) {
                    DownloadServerSelector.show(
                      context,
                      episodes: [episode],
                      source: activeSrc,
                      media: _getOfflineMedia(mediaTitle),
                    );
                  }
                },
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  width: 32,
                  height: 32,
                  decoration: AnymeXBorder.decoration(
                    context,
                    color: colors.error.opaque(0.15, iReallyMeanIt: true),
                    radius: 10,
                  ),
                  child: Icon(
                    Icons.refresh_rounded,
                    color: colors.error,
                    size: 16,
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.notDownloaded:
          final builtInButton = Tooltip(
            message: context.l10n.downloadEpisode,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  final activeSrc = sourceController.activeSource.value;
                  if (activeSrc != null) {
                    DownloadServerSelector.show(
                      context,
                      episodes: [episode],
                      source: activeSrc,
                      media: _getOfflineMedia(mediaTitle),
                    );
                  }
                },
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  width: 32,
                  height: 32,
                  decoration: AnymeXBorder.decoration(
                    context,
                    color: colors.surfaceContainerHighest
                        .opaque(0.3, iReallyMeanIt: true),
                    radius: 10,
                  ),
                  child: Icon(
                    Icons.download_rounded,
                    color: colors.onSurface.opaque(0.7),
                    size: 16,
                  ),
                ),
              ),
            ),
          );
          if (!Platform.isWindows) return builtInButton;
          final ytDlpTask =
              YtDlpDownloaderService.to.findTaskForEpisode(mediaTitle, episode.number);
          final ytWidget = ytDlpTask == null
              ? Tooltip(
                  message: 'AnymeX Downloader (MKV)',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        final activeSrc = sourceController.activeSource.value;
                        if (activeSrc != null) {
                          DownloadServerSelector.show(
                            context,
                            episodes: [episode],
                            source: activeSrc,
                            media: _getOfflineMedia(mediaTitle),
                          );
                        }
                      },
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        width: 32,
                        height: 32,
                        decoration: AnymeXBorder.decoration(
                          context,
                          color: colors.primary.opaque(0.14, iReallyMeanIt: true),
                          radius: 10,
                        ),
                        child: Icon(
                          Icons.bolt_rounded,
                          color: colors.primary,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                )
              : Obx(() {
                  final st = ytDlpTask.status.value;
                  final pct = ytDlpTask.progress.value;
                  if (st == YtDlpTaskStatus.downloading) {
                    return Tooltip(
                      message:
                          'AnymeX Downloader: ${pct.toStringAsFixed(1)}% (tap to view)',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => YtDlpDownloadsPanel.show(context),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: AnymeXBorder.decoration(
                            context,
                            color: colors.primary.opaque(0.16, iReallyMeanIt: true),
                            radius: 10,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  value: pct > 0 ? pct / 100.0 : null,
                                  strokeWidth: 2,
                                  color: colors.primary,
                                ),
                              ),
                              Text(
                                '${pct.toInt()}',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  if (st == YtDlpTaskStatus.completed) {
                    return Tooltip(
                      message: 'Downloaded via AnymeX Downloader (tap to view)',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => YtDlpDownloadsPanel.show(context),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: AnymeXBorder.decoration(
                            context,
                            color: Colors.greenAccent.withValues(alpha: 0.16),
                            radius: 10,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: Colors.greenAccent,
                            size: 16,
                          ),
                        ),
                      ),
                    );
                  }
                  return Tooltip(
                    message: 'AnymeX Downloader failed (tap to retry / view)',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => YtDlpDownloadsPanel.show(context),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: AnymeXBorder.decoration(
                          context,
                          color: colors.error.opaque(0.16, iReallyMeanIt: true),
                          radius: 10,
                        ),
                        child: Icon(
                          Icons.refresh_rounded,
                          color: colors.error,
                          size: 16,
                        ),
                      ),
                    ),
                  );
                });
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ytWidget,
              const SizedBox(width: 6),
              builtInButton,
            ],
          );
      }
    });
  }

  Future<void> _playDownloadedEpisode(
    DownloadedEpisodeMeta item,
    List<DownloadedEpisodeMeta> downloadedEpisodes,
    String extName,
    String mediaTitle,
  ) async {
    widget.onEpisodeOpened?.call(item.episode);
    final meta =
        await downloadController.ensureMediaMetaLoaded(extName, mediaTitle) ??
            await downloadController.getMediaMeta(extName, mediaTitle) ??
            DownloadedMediaMeta(
              episodes: downloadedEpisodes,
              media: widget.anilistData?.toOfflineMedia(),
            );
    final summary = downloadController.downloadedMedia.firstWhereOrNull(
          (s) =>
              (s.extensionName.toLowerCase() == extName.toLowerCase() ||
                  s.extensionName.toLowerCase() == 'anymex') &&
              (s.folderName.toLowerCase() == mediaTitle.toLowerCase() ||
                  s.title.toLowerCase() == mediaTitle.toLowerCase()),
        ) ??
        DownloadedMediaSummary(
          title: (widget.anilistData?.title.isNotEmpty == true)
              ? widget.anilistData!.title
              : mediaTitle,
          poster: (widget.anilistData?.poster.isNotEmpty == true)
              ? widget.anilistData!.poster
              : widget.anilistData?.cover,
          extensionName: 'AnymeX',
          folderName: mediaTitle,
          mediaType: 'Anime',
        );
    await navigate(() => DownloadedWatchPage(
          episode: item,
          allEpisodes: downloadedEpisodes,
          meta: meta,
          summary: summary,
        ));
    _initUserProgress();
    if (mounted) setState(() {});
  }

  Future<void> _confirmDeleteEpisode(
    BuildContext context,
    DownloadedEpisodeMeta epMeta,
    String extName,
    String mediaTitle,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: AnymeXText(context.l10n.deleteEpisode, variant: TextVariant.bold),
        content: AnymeXText(
            context.l10n.confirmDeleteEpisode(epMeta.episode.number)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: AnymeXText(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: AnymeXText(context.l10n.delete, color: ctx.colors.error),
          ),
        ],
      ),
    );
    if (confirm == true) {
      if (YtDlpDownloaderService.isAnymeXDownloaderQuality(epMeta.quality)) {
        await YtDlpDownloaderService.to.deleteLocalYtDlpFile(epMeta.filePath);
      } else {
        await downloadController.deleteEpisode(
          extName,
          mediaTitle,
          epMeta.episode.number,
          epMeta.episode.sortMap,
        );
      }
    }
  }

  void _showBatchDownloadSheet(
    BuildContext context,
    String extName,
    String mediaTitle,
  ) {
    final activeSrc = sourceController.activeSource.value;
    if (activeSrc == null) {
      snackBar(context.l10n.noActiveSourceSelected);
      return;
    }
    final episodesToShow = _cachedEpisodesToShow.isNotEmpty
        ? _cachedEpisodesToShow
        : _episodesForSelectedSortKey();
    final chunkedEpisodes = _cachedChunkedEpisodes.isNotEmpty
        ? _cachedChunkedEpisodes
        : chunkEpisodes(episodesToShow, calculateChunkSize(episodesToShow));
    final safeChunkIndex = chunkedEpisodes.isEmpty
        ? 0
        : selectedChunkIndex.value.clamp(0, chunkedEpisodes.length - 1);
    final currentChunk = chunkedEpisodes.isNotEmpty
        ? chunkedEpisodes[safeChunkIndex]
        : <Episode>[];

    final unwatched = widget.episodeList.where((e) {
      final isWatched = _isEpisodeWatched(e);
      final isDownloaded = downloadController.isEpisodeDownloaded(
          extName, mediaTitle, e.number, e.sortMap);
      return !isWatched && !isDownloaded;
    }).toList();

    final chunkNotDownloaded = currentChunk.where((e) {
      return !downloadController.isEpisodeDownloaded(
          extName, mediaTitle, e.number, e.sortMap);
    }).toList();

    final allNotDownloaded = widget.episodeList.where((e) {
      return !downloadController.isEpisodeDownloaded(
          extName, mediaTitle, e.number, e.sortMap);
    }).toList();

    final options = <_BatchOption>[
      if (Platform.isWindows)
        (
          title: 'Season / Range Slider (AnymeX Downloader)',
          subtitle:
              'Pick EP range, Sub/Dub, Sep/Soft/Hard subs, MKV/MP4 & -N speed (${widget.episodeList.length} eps)',
          icon: Icons.bolt_rounded,
          enabled: widget.episodeList.isNotEmpty,
          onTap: () {
            final meta = widget.anilistData;
            final poster = meta == null
                ? null
                : (meta.largePoster != '?' && meta.largePoster.isNotEmpty
                    ? meta.largePoster
                    : meta.poster);
            YtDlpBatchDownloadDialog.show(
              context,
              animeTitle: mediaTitle,
              episodes: widget.episodeList,
              source: activeSrc,
              posterUrl: poster,
              mediaId: meta?.id,
              idMal: meta?.idMal,
              serviceType: meta?.serviceType.name,
            );
          },
        ),
      (
        title: context.l10n.downloadUnwatchedEpisodes,
        subtitle: context.l10n.episodes2(unwatched.length.toString()),
        icon: Icons.playlist_play_rounded,
        enabled: unwatched.isNotEmpty,
        onTap: () {
          DownloadServerSelector.show(
            context,
            episodes: unwatched,
            source: activeSrc,
            media: _getOfflineMedia(mediaTitle),
          );
        },
      ),
      (
        title: context.l10n.downloadCurrentSection,
        subtitle: context.l10n.episodes2(chunkNotDownloaded.length.toString()),
        icon: Icons.view_carousel_outlined,
        enabled: chunkNotDownloaded.isNotEmpty,
        onTap: () {
          DownloadServerSelector.show(
            context,
            episodes: chunkNotDownloaded,
            source: activeSrc,
            media: _getOfflineMedia(mediaTitle),
          );
        },
      ),
      (
        title: context.l10n.downloadAllEpisodes,
        subtitle: context.l10n.episodes2(allNotDownloaded.length.toString()),
        icon: Icons.file_download_outlined,
        enabled: allNotDownloaded.isNotEmpty,
        onTap: () {
          DownloadServerSelector.show(
            context,
            episodes: allNotDownloaded,
            source: activeSrc,
            media: _getOfflineMedia(mediaTitle),
          );
        },
      ),
    ];

    AnymeXSheet(
      title: context.l10n.batchDownload,
      message: mediaTitle,
      showDragHandle: true,
      contentWidget: AnymeXTileBuilder<_BatchOption>(
        items: options,
        isSelection: false,
        isEnabled: (item) => item.enabled,
        getTitle: (item) => item.title,
        getSubtitle: (item) => item.subtitle,
        getIcon: (item) => item.icon,
        showChevron: (item) => item.enabled,
        onItemPressed: (item) {
          if (item.enabled) {
            Navigator.pop(context);
            item.onTap();
          }
        },
      ),
    ).show(context);
  }
}

class ContinueEpisodeButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String backgroundImage;
  final double height;
  final double borderRadius;
  final Color textColor;
  final TextStyle? textStyle;
  final Episode episode;
  final Episode progressEpisode;
  final Media data;

  const ContinueEpisodeButton({
    super.key,
    required this.onPressed,
    required this.backgroundImage,
    this.height = 60,
    this.borderRadius = 18,
    this.textColor = Colors.white,
    this.textStyle,
    required this.episode,
    required this.progressEpisode,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rawTitle = episode.title?.trim();
        final isGenericMovie = rawTitle == null ||
            rawTitle.isEmpty ||
            rawTitle.toLowerCase() == 'movie' ||
            rawTitle.toLowerCase() == 'full movie';
        final isMovieMedia =
            data.id.endsWith('*MOVIE') || data.mediaType == ItemType.anime;
        final resolvedTitle = (isGenericMovie || isMovieMedia)
            ? (data.title.isNotEmpty ? data.title : "Episode ${episode.number}")
            : rawTitle;
        final episodeLabel = context.l10n
            .episodeNumberTitle(episode.number, resolvedTitle);
        final double progressPercentage;
        if (progressEpisode.number != episode.number ||
            progressEpisode.timeStampInMilliseconds == null ||
            progressEpisode.durationInMilliseconds == null ||
            progressEpisode.durationInMilliseconds! <= 0 ||
            progressEpisode.timeStampInMilliseconds! <= 0) {
          progressPercentage = 0.0;
        } else {
          progressPercentage = (progressEpisode.timeStampInMilliseconds! /
                  progressEpisode.durationInMilliseconds!)
              .clamp(0.0, 0.99);
        }

        return Container(
          width: double.infinity,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(borderRadius),
                  child: AnymeXImage(
                    height: height,
                    width: double.infinity,
                    imageUrl: backgroundImage,
                    alignment: Alignment.topCenter,
                    radius: 0,
                    errorImage: data.cover ?? data.poster,
                  ),
                ),
              ),
              Positioned.fill(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.black.opaque(0.5, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(borderRadius),
                  ),
                ),
              ),
              Positioned.fill(
                child: GestureDetector(
                  onTap: onPressed,
                  child: Center(
                    child: SizedBox(
                      width: getResponsiveValue(context,
                          mobileValue: (Get.width * 0.8), desktopValue: null),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnymeXText(
                            episodeLabel.toUpperCase(),
                            variant: TextVariant.semiBold,
                            color: textColor,
                            textAlign: TextAlign.center,
                            isMarquee: true,
                          ),
                          PlatformBuilder(
                            androidBuilder: const SizedBox.shrink(),
                            desktopBuilder: Column(
                              children: [
                                const SizedBox(height: 3),
                                Container(
                                  color: context.colors.primary,
                                  height: 2,
                                  width: 6 * episodeLabel.length.toDouble(),
                                )
                              ],
                            ),
                          )
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (progressPercentage > 0)
                Positioned(
                  height: 3,
                  bottom: 0,
                  left: 0,
                  child: Container(
                    height: 3,
                    width: constraints.maxWidth * progressPercentage,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: context.colors.primary,
                      borderRadius: BorderRadius.circular(borderRadius),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ServerSheetContent extends StatefulWidget {
  final Episode episode;
  final List<Episode> episodeList;
  final Media anilistData;
  final bool bypassDialog;

  const ServerSheetContent({
    super.key,
    required this.episode,
    required this.episodeList,
    required this.anilistData,
    this.bypassDialog = false,
  });

  @override
  State<ServerSheetContent> createState() => _ServerSheetContentState();
}

class _ServerSheetContentState extends State<ServerSheetContent> {
  final RxList<hive.Video> streamList = <hive.Video>[].obs;
  final RxBool isServerStreamLoading = false.obs;
  final sourceController = Get.find<SourceController>();
  final RxnString streamError = RxnString();
  late final RxBool rememberServer;
  late final RxnString defaultServerQuality;
  late final RxnString backupServerQuality;
  late final RxBool useLegacyFetcher;
  StreamSubscription? streamSubscription;
  String? scrapeToken;
  bool _handedOffStream = false;
  bool _hasAutoSelected = false;

  bool get _isAniyomiSource {
    final source = sourceController.activeSource.value;
    if (source == null) return false;
    return source is ASource ||
        source.extensionType.toLowerCase().contains('aniyomi') ||
        sourceTypeName(source).toLowerCase().contains('aniyomi');
  }

  String get _activeSourceKey =>
      sourceController.activeSource.value?.id?.toString() ??
      sourceController.activeSource.value?.name ??
      'default';

  @override
  void initState() {
    super.initState();
    rememberServer = ServerPreferenceHelper.rememberEnabled.obs;
    defaultServerQuality = RxnString(ServerPreferenceHelper.defaultQuality);
    backupServerQuality = RxnString(ServerPreferenceHelper.backupQuality);
    useLegacyFetcher =
        DynamicKeys.legacyVideoFetcher.get<bool>(_activeSourceKey, false).obs;
    fetchServers();
  }

  @override
  void dispose() {
    if (!_handedOffStream) {
      streamSubscription?.cancel();
      if (scrapeToken != null) {
        sourceController.activeSource.value?.cancelRequest(scrapeToken!);
      }
    }
    super.dispose();
  }

  void _checkAndAutoSelect({required bool isStreamCompleted}) {
    if (_hasAutoSelected || !mounted) return;

    final result = ServerPreferenceHelper.resolveAutoSelect(
      tracks: streamList,
      rememberEnabled: rememberServer.value,
      defaultLabel: defaultServerQuality.value,
      backupLabel: backupServerQuality.value,
      isStreamCompleted: isStreamCompleted,
    );
    if (result == null) return;

    _hasAutoSelected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (result.source == AutoSelectSource.backupServer) {
        snackBar(
          'Default server unavailable. Using backup: ${result.video.quality ?? 'Auto'}',
        );
      }
      _handleServerSelected(result.video, fromAutoSelect: true);
    });
  }

  Future<void> fetchServers() async {
    await streamSubscription?.cancel();
    streamSubscription = null;
    if (scrapeToken != null) {
      sourceController.activeSource.value?.cancelRequest(scrapeToken!);
    }
    streamError.value = null;
    streamList.clear();
    isServerStreamLoading.value = true;
    final ep = widget.episode;
    final sourceEpisode = XEpisode(
      episodeNumber: ep.number,
      url: ep.link,
      sortMap: ep.sortMap.isEmpty ? null : ep.sortMap,
    );

    scrapeToken =
        "scrape_${DateTime.now().millisecondsSinceEpoch}_${ep.number}_${Random().nextInt(10000)}";

    final activeSource = sourceController.activeSource.value;
    if (activeSource == null) {
      isServerStreamLoading.value = false;
      errorSnackBar(context.l10n.noActiveSourceSelected);
      return;
    }

    final methods = activeSource.methods;
    final useLegacy = _isAniyomiSource && useLegacyFetcher.value;
    final videoStream = useLegacy
        ? null
        : methods.getVideoListStream(
            sourceEpisode,
            parameters: SourceParams(cancelToken: scrapeToken),
          );
    final videoFuture = videoStream == null
        ? methods.getVideoList(
            sourceEpisode,
            parameters: SourceParams(cancelToken: scrapeToken),
          )
        : null;

    if (videoStream != null) {
      streamSubscription = videoStream.listen(
        (data) {
          final nextVideo = hive.Video.fromVideo(data);
          final alreadyExists = streamList.any((video) =>
              video.quality == nextVideo.quality &&
              video.originalUrl == nextVideo.originalUrl);
          if (!alreadyExists) {
            streamList.add(nextVideo);
            _checkAndAutoSelect(isStreamCompleted: false);
          }
        },
        onError: (e) {
          streamError.value = e.toString();
          isServerStreamLoading.value = false;
        },
        onDone: () {
          isServerStreamLoading.value = false;
          _checkAndAutoSelect(isStreamCompleted: true);
        },
      );
    } else if (videoFuture != null) {
      videoFuture.then((vids) {
        isServerStreamLoading.value = false;
        streamList.value = vids.map((e) => hive.Video.fromVideo(e)).toList();
        _checkAndAutoSelect(isStreamCompleted: true);
      }).catchError((e) {
        isServerStreamLoading.value = false;
        streamError.value = e.toString();
      });
    }
  }

  Future<void> _handleServerSelected(
    hive.Video video, {
    bool fromAutoSelect = false,
  }) async {
    if (!fromAutoSelect &&
        rememberServer.value &&
        (defaultServerQuality.value == null ||
            defaultServerQuality.value!.isEmpty)) {
      final label = ServerPreferenceHelper.savedValueFor(video);
      if (label.isNotEmpty) {
        ServerPreferenceHelper.defaultQuality = label;
        defaultServerQuality.value = label;
      }
    }
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    final mediaData = widget.anilistData;
    final shouldTrack = await TrackBindingController.resolveShouldTrack(
      media: mediaData,
      context: context,
      bypassSaved: widget.bypassDialog,
      askDialog: (ctx, id) => showTrackingDialog(ctx, dbId: id),
    );

    if (shouldTrack != null) {
      ActiveServerStream? activeStream;
      if (streamSubscription != null && isServerStreamLoading.value) {
        _handedOffStream = true;
        activeStream = ActiveServerStream(
          tracks: streamList,
          isLoading: isServerStreamLoading,
          subscription: streamSubscription,
          source: sourceController.activeSource.value,
          cancelToken: scrapeToken,
        );
      }
      await navigate(() => WatchScreen(
            episodeSrc: video,
            episodeList: widget.episodeList,
            anilistData: mediaData,
            currentEpisode: widget.episode,
            episodeTracks: streamList,
            shouldTrack: shouldTrack,
            activeServerStream: activeStream,
          ));
    }
  }

  Widget _buildScrapingLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ExpressiveLoadingIndicator(),
            const SizedBox(height: 16),
            AnymeXText(
              context.l10n.scanningForVideoStreams,
              size: 16,
              variant: TextVariant.semiBold,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            AnymeXText(
              context.l10n.thisMayTakeAFewSeconds,
              size: 12,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String errorMessage) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        AnymeXText(
          context.l10n.errorOccurred,
          variant: TextVariant.bold,
          size: 18,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.red.opaque(0.1, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(8),
          ),
          child: AnymeXText(
            errorMessage,
            variant: TextVariant.regular,
            size: 14,
            textAlign: TextAlign.center,
            color: Colors.red.opaque(0.8, iReallyMeanIt: true),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return SizedBox(
      height: 200,
      child: Center(
        child: AnymeXText(
          context.l10n.noServersAvailable,
          variant: TextVariant.bold,
          size: 16,
        ),
      ),
    );
  }

  String _preferenceSummary(String? defaultLabel, String? backupLabel) {
    if (!rememberServer.value) {
      return 'Ask every time you open an episode';
    }
    final parts = <String>[];
    if (defaultLabel != null && defaultLabel.isNotEmpty) {
      parts.add('Default: $defaultLabel');
    } else {
      parts.add('First choice is saved globally');
    }
    if (backupLabel != null && backupLabel.isNotEmpty) {
      parts.add('Backup: $backupLabel');
    }
    return parts.join(' | ');
  }

  Widget _buildServerList(Media mediaData, {bool showBottomLoader = false}) {
    final theme = context.colors;
    final defaultQuality = defaultServerQuality.value;
    final backupQuality = backupServerQuality.value;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AnymeXTileBuilder<hive.Video>(
          lazy: true,
          style: TileStyle.modern,
          items: streamList,
          isSelection: false,
          getTitle: (video) => video.quality?.toUpperCase() ?? "UNKNOWN",
          getSubtitleWidget: (video) {
            final subsCount = video.subtitles?.length ?? 0;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: theme.secondary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.closed_caption_rounded,
                    color: theme.onSecondary,
                    size: 16,
                  ),
                  2.width(),
                  AnymeXText(
                    subsCount.toString(),
                    size: 10,
                    variant: TextVariant.semiBold,
                    color: theme.onSecondary,
                  ),
                ],
              ),
            );
          },
          maxLines: 9999,
          getLeading: (video) => Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: theme.primaryContainer.opaque(0.3, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              size: 20,
              color: theme.primary,
            ),
          ),
          getTrailing: (video) {
            final isDefault = defaultQuality != null &&
                ServerPreferenceHelper.matchesLabel(video, defaultQuality);
            final isBackup = backupQuality != null &&
                ServerPreferenceHelper.matchesLabel(video, backupQuality);
            final label = ServerPreferenceHelper.savedValueFor(video);

            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isDefault) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.primary.opaque(0.15, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: AnymeXText(
                      context.l10n.defaultLabel,
                      size: 11,
                      variant: TextVariant.bold,
                      color: theme.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                if (isBackup) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.secondary.opaque(0.15, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: AnymeXText(
                      'Backup',
                      size: 11,
                      variant: TextVariant.bold,
                      color: theme.secondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                PopupMenuButton<String>(
                  tooltip: 'Server default options',
                  color: theme.surfaceContainerHigh,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: theme.onSurface.opaque(0.65, iReallyMeanIt: true),
                  ),
                  onSelected: (action) {
                    switch (action) {
                      case 'set_default':
                        ServerPreferenceHelper.defaultQuality = label;
                        defaultServerQuality.value = label;
                        break;
                      case 'clear_default':
                        ServerPreferenceHelper.defaultQuality = null;
                        defaultServerQuality.value = null;
                        break;
                      case 'set_backup':
                        ServerPreferenceHelper.backupQuality = label;
                        backupServerQuality.value = label;
                        break;
                      case 'clear_backup':
                        ServerPreferenceHelper.backupQuality = null;
                        backupServerQuality.value = null;
                        break;
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      value: isDefault ? 'clear_default' : 'set_default',
                      child: Row(
                        children: [
                          Icon(
                            isDefault
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 18,
                            color: isDefault ? theme.primary : theme.onSurface,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            isDefault ? 'Clear default' : 'Set as default',
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: isBackup ? 'clear_backup' : 'set_backup',
                      child: Row(
                        children: [
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 18,
                            color:
                                isBackup ? theme.secondary : theme.onSurface,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            isBackup ? 'Clear backup' : 'Set as backup',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
          headerChildren: [
            AnymeXTile.checkbox(
              style: TileStyle.modern,
              icon: Icons.bookmark_outline_rounded,
              title: 'Remember default',
              subtitle: _preferenceSummary(defaultQuality, backupQuality),
              value: rememberServer.value,
              onChanged: (val) {
                rememberServer.value = val;
                ServerPreferenceHelper.rememberEnabled = val;
              },
            ),
          ],
          onItemPressed: (video) => _handleServerSelected(video),
          footerChildren: [
            if (showBottomLoader)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: ExpressiveLoadingIndicator(),
                    ),
                    const SizedBox(width: 8),
                    AnymeXText(
                      context.l10n.scanningForMoreServers,
                      size: 12,
                      color: theme.onSurface.opaque(0.5, iReallyMeanIt: true),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (isServerStreamLoading.value && streamList.isEmpty) {
        return _buildScrapingLoadingState();
      } else if (streamError.value != null) {
        return _buildErrorState(streamError.value!);
      } else if (streamList.isEmpty && !isServerStreamLoading.value) {
        return _buildEmptyState();
      } else {
        return _buildServerList(
          widget.anilistData,
          showBottomLoader: isServerStreamLoading.value,
        );
      }
    });
  }
}
