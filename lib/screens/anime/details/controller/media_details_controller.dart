import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart' show VoidCallback;
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/services/jikan.dart';
import 'package:anymex/controllers/source/cloudflare_challenge.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/source/source_mapper.dart';
import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/core/metadata/models/episode_metadata.dart';
import 'package:anymex/core/metadata/episode_metadata_service.dart';
import 'package:anymex/models/animethemes/anime_theme.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comment_preloader.dart';
import 'package:anymex/utils/anime_themes_api.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/common/cloudflare_webview.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    as d;
import 'package:get/get.dart';

class MediaDetailsController extends GetxController {
  final Media initialMedia;
  final String tag;
  final d.Source? initialSource;
  final int initialTabIndex;
  final bool isLibraryEntry;

  MediaDetailsController({
    required this.initialMedia,
    required this.tag,
    this.initialSource,
    this.initialTabIndex = 0,
    this.isLibraryEntry = false,
  });

  late OfflineStorageController offlineStorage;
  late AnilistAuth anilist;

  late Rx<Media> media;
  final Rxn<OfflineMedia> offlineMedia = Rxn<OfflineMedia>();
  final Rxn<TrackedMedia> trackedMedia = Rxn<TrackedMedia>();

  final RxList<Episode> episodeList = <Episode>[].obs;
  final RxList<Episode> rawEpisodes = <Episode>[].obs;
  final RxList<Episode> anifyEpisodes = <Episode>[].obs;
  final RxList<d.XSeason> seasons = <d.XSeason>[].obs;
  final Rxn<d.XSeason> selectedSeason = Rxn<d.XSeason>();
  final RxBool isSeasonLoading = false.obs;
  final Map<String, List<Episode>> _seasonEpisodesCache = {};
  final RxList<Chapter> chapterList = <Chapter>[].obs;
  final RxInt selectedScanlatorIndex = 0.obs;

  List<String> get scanlatorsList {
    final Set<String> scanlatorsSet = {};
    for (final ch in chapterList) {
      if (ch.scanlator?.isNotEmpty == true) {
        scanlatorsSet.add(ch.scanlator!);
      }
    }
    return scanlatorsSet.toList();
  }

  String? get currentSelectedScanlator {
    final list = scanlatorsList;
    final index = selectedScanlatorIndex.value;
    if (index == 0 || list.isEmpty || index - 1 >= list.length) {
      return null;
    }
    return list[index - 1];
  }

  List<Chapter> get currentScanlatorChapters {
    final scanlator = currentSelectedScanlator;
    if (scanlator == null || scanlator.isEmpty) {
      return chapterList;
    }
    return chapterList.where((c) => c.scanlator == scanlator).toList();
  }

  final RxBool isLoading = true.obs;
  final RxBool isSyncing = false.obs;
  final RxBool episodeError = false.obs;
  final RxString errorMessage = ''.obs;
  final RxString errorType = ''.obs;
  final RxString searchedTitle = ''.obs;
  final RxBool isAnilistLoading = false.obs;
  final RxBool isSecondaryLoading = false.obs;
  final RxList<AnimeTheme> animeThemes = <AnimeTheme>[].obs;
  final RxBool isThemesLoading = false.obs;
  final RxBool showAllOpenings = false.obs;
  final RxBool showAllEndings = false.obs;

  Future<void> fetchAnimeThemes() async {
    if (!isAnime) return;
    final current = media.value;
    final id = current.id.isNotEmpty ? current.id : initialMedia.id.toString();
    if (id.isEmpty) return;
    final rawTitle = current.romajiTitle.isNotEmpty &&
            current.romajiTitle != '?' &&
            current.romajiTitle != '??'
        ? current.romajiTitle
        : current.title;
    isThemesLoading.value = true;
    try {
      final list = await AnimeThemesAPI.searchAnimeThemes(
        id,
        serviceType: current.serviceType,
        idMal: current.idMal,
        fallbackTitle: rawTitle,
      );
      if (!isClosed) {
        animeThemes.assignAll(list);
      }
    } catch (_) {
    } finally {
      if (!isClosed) {
        isThemesLoading.value = false;
      }
    }
  }

  void retryFetch() {
    _fetchContentFromSource();
  }

  final Rxn<d.Source> activeSource = Rxn<d.Source>();
  late RxInt selectedPage;

  final RxDouble mediaScore = 0.0.obs;
  final RxInt mediaProgress = 0.obs;
  final RxString mediaStatus = "".obs;
  final RxBool isListedMedia = false.obs;

  final RxInt timeLeft = 0.obs;
  Timer? countdownTimer;
  VoidCallback? _offlineStorageListener;

  final Rxn<List<Comment>> comments = Rxn();
  final Map<String, bool> fillerEpisodes = {};

  final RxBool isAnify = true.obs;
  final RxBool showAnify = true.obs;
  final RxBool disableAnifyForCurrentSource = false.obs;
  final RxBool isRefreshingMetadata = false.obs;
  final RxString selectedEpisodeStyle = 'compact'.obs;
  final RxBool isInCustomList = false.obs;

  int _sourceRequestVersion = 0;
  Worker? _activeSourceWorker;
  Worker? _isAnifyWorker;
  Worker? _loginWorker;
  Worker? _alAnimeWorker;
  Worker? _alMangaWorker;
  Worker? _malAnimeWorker;
  Worker? _malMangaWorker;
  Worker? _simklAnimeWorker;
  Worker? _simklMangaWorker;
  Worker? _serviceTypeWorker;
  Worker? _contentTabWorker;
  bool _isInitialFetchDone = false;

  /// Index of the Watch/Read (episode/chapter) tab in
  /// `MediaDetailsPage` (0 = info, 1 = episodes/chapters, 2 = comments).
  static const int contentTabIndex = 1;

  /// Whether the episode/chapter fetch (including the auto-fallback
  /// across extensions) has started yet. It only starts once the user
  /// opens the episode/chapter tab, so browsing the info/comments tabs
  /// never searches any extension.
  bool _contentFetchStarted = false;

  bool get isAnime => initialMedia.mediaType == d.ItemType.anime;
  bool get isManga => initialMedia.mediaType == d.ItemType.manga;
  bool get isNovel => initialMedia.mediaType == d.ItemType.novel;

  int _beginSourceRequest() {
    SourceMapper.interruptMapping();
    sourceController.cancelInProgress('search');
    sourceController.cancelInProgress('detail');
    sourceController.cancelInProgress('manga_search');
    sourceController.cancelInProgress('manga_detail');
    sourceController.cancelInProgress('novel_search');
    sourceController.cancelInProgress('novel_detail');
    return ++_sourceRequestVersion;
  }

  bool _isStaleSourceRequest(int reqId) => reqId != _sourceRequestVersion;

  @override
  void onInit() {
    super.onInit();
    if (initialMedia.format.toUpperCase() == 'NOVEL' &&
        initialMedia.mediaType != d.ItemType.novel) {
      initialMedia.mediaType = d.ItemType.novel;
    } else if (initialMedia.mediaType == d.ItemType.anime) {
      if (initialMedia.type == 'MANGA' ||
          ['MANGA', 'ONE_SHOT', 'MANHWA', 'MANHUA']
              .contains(initialMedia.format.toUpperCase())) {
        initialMedia.mediaType = d.ItemType.manga;
      }
    }
    offlineStorage = Get.find<OfflineStorageController>();
    anilist = Get.find<AnilistAuth>();

    selectedPage = initialTabIndex.obs;
    final cached = Get.find<CacheController>()
        .getCacheById(initialMedia.id, initialMedia.serviceType);
    media = Rx<Media>(cached ?? initialMedia);
    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateMediaPresence(media: media.value);
    }
    final hasSecondaryCached = cached != null &&
        (cached.relations != null && cached.relations!.isNotEmpty);
    isAnilistLoading.value = cached == null;
    isSecondaryLoading.value = !hasSecondaryCached;

    final isLocalInitial = LocalLibraryPaths.isLocalMediaId(initialMedia.id);
    if (isLocalInitial) {
      isAnilistLoading.value = false;
      isSecondaryLoading.value = false;
    }

    final isDirectInitial =
        initialMedia.serviceType == ServicesType.extensions &&
            initialMedia.id.isNotEmpty &&
            initialMedia.id != '0';
    searchedTitle.value = isDirectInitial
        ? (initialMedia.title.isNotEmpty && initialMedia.title != '?'
            ? Get.context!.l10n.loadingItemEllipsis(initialMedia.title)
            : Get.context!.l10n.loadingDetailsEllipsis)
        : Get.context!.l10n.searchingItemEllipsis(initialMedia.title);
    selectedEpisodeStyle.value =
        PlayerUiKeys.episodeStyle.get<String>('compact');

    _restorePreferredSource();
    _initActiveSource();
    _bindSourceWorker();
    _bindContentTabWorker();
    _bindAnifyWorker();
    _bindTrackingWorkers();
    _initOfflineAndTrackedData();
    checkIfInCustomList();

    _offlineStorageListener = () {
      refreshProgress();
    };
    offlineStorage.addListener(_offlineStorageListener!);

    Future.delayed(const Duration(milliseconds: 260), () {
      if (isClosed) return;
      _fetchFullDetails().then((_) {
        if (!isClosed) {
          _fetchSecondaryAnilistData();
        }
      });
      Future.delayed(const Duration(milliseconds: 120), () {
        if (!isClosed) {
          // Only actually starts the episode/chapter fetch when the
          // page was opened directly on the episode/chapter tab; when
          // it opens on info/comments, opening that tab starts it
          // (see [_bindContentTabWorker]).
          _maybeStartContentFetch();
          fetchAnimeThemes();
        }
      });
    });
  }

  @override
  void onClose() {
    countdownTimer?.cancel();
    _activeSourceWorker?.dispose();
    _contentTabWorker?.dispose();
    _isAnifyWorker?.dispose();
    _loginWorker?.dispose();
    _serviceTypeWorker?.dispose();
    _alAnimeWorker?.dispose();
    _alMangaWorker?.dispose();
    _malAnimeWorker?.dispose();
    _malMangaWorker?.dispose();
    _simklAnimeWorker?.dispose();
    _simklMangaWorker?.dispose();
    SourceMapper.interruptMapping();
    sourceController.cancelInProgress('search');
    sourceController.cancelInProgress('detail');
    sourceController.cancelInProgress('manga_search');
    sourceController.cancelInProgress('manga_detail');
    sourceController.cancelInProgress('novel_search');
    sourceController.cancelInProgress('novel_detail');
    if (_offlineStorageListener != null) {
      offlineStorage.removeListener(_offlineStorageListener!);
    }
    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateBrowsingPresence();
    }
    super.onClose();
  }

  void setEpisodeStyle(String styleId) {
    selectedEpisodeStyle.value = styleId;
    PlayerUiKeys.episodeStyle.set(styleId);
  }

  void _restorePreferredSource() {
    final titleId = media.value.id.toString();
    final savedSourceId = sourceController.getPreferredSource(titleId);
    if (savedSourceId != null) {
      final savedSource =
          sourceController.getSavedSource(titleId, media.value.mediaType);
      if (savedSource != null) {
        sourceController.setActiveSource(savedSource, mediaId: titleId);
        activeSource.value = savedSource;
      }
    }
  }

  void _initActiveSource() {
    if (initialSource != null) {
      activeSource.value = initialSource;
      return;
    }

    final sourceIdentifier = initialMedia.sourceId ?? initialMedia.sourceName;
    if (sourceIdentifier != null && sourceIdentifier.isNotEmpty) {
      final matchedSource = isAnime
          ? sourceController.getExtensionByValue(sourceIdentifier)
          : (isManga
              ? sourceController.getMangaExtensionByName(sourceIdentifier)
              : sourceController.getNovelExtensionByName(sourceIdentifier));
      if (matchedSource != null) {
        activeSource.value = matchedSource;
        return;
      }
    }

    if (activeSource.value != null) return;

    if (isAnime) {
      if (sourceController.activeSource.value == null &&
          sourceController.installedExtensions.isNotEmpty) {
        sourceController.setActiveSource(sourceController.installedExtensions.first);
      }
      activeSource.value = sourceController.activeSource.value ??
          (sourceController.installedExtensions.isNotEmpty
              ? sourceController.installedExtensions.first
              : null);
    } else if (isManga) {
      if (sourceController.activeMangaSource.value == null &&
          sourceController.installedMangaExtensions.isNotEmpty) {
        sourceController.setActiveSource(sourceController.installedMangaExtensions.first);
      }
      activeSource.value = sourceController.activeMangaSource.value ??
          (sourceController.installedMangaExtensions.isNotEmpty
              ? sourceController.installedMangaExtensions.first
              : null);
    } else {
      activeSource.value = sourceController.activeNovelSource.value ??
          (sourceController.installedNovelExtensions.isNotEmpty
              ? sourceController.installedNovelExtensions.first
              : null);
    }
  }

  void _bindSourceWorker() {
    final targetRx = isAnime
        ? sourceController.activeSource
        : (isManga
            ? sourceController.activeMangaSource
            : sourceController.activeNovelSource);

    _activeSourceWorker = ever<d.Source?>(targetRx, (newSource) {
      if (LocalLibraryPaths.isLocalMediaId(media.value.id)) return;
      if (newSource != null &&
          newSource.id != activeSource.value?.id &&
          _isInitialFetchDone) {
        switchSource(newSource);
      }
    });
  }

  void _bindContentTabWorker() {
    _contentTabWorker = ever(selectedPage, (page) {
      if (page == contentTabIndex) _maybeStartContentFetch();
    });
  }

  /// Starts the episode/chapter fetch (with the auto-fallback across
  /// extensions) the first time the user opens the episode/chapter
  /// tab. Until then no extension is searched at all. Manual entry
  /// points ([retryFetch], [switchSource],
  /// [fetchSourceDetailsFromMedia]) mark the fetch as started
  /// themselves, so this deferred start can never cancel them.
  void _maybeStartContentFetch() {
    if (_contentFetchStarted || isClosed) return;
    if (selectedPage.value != contentTabIndex) return;
    _contentFetchStarted = true;
    _fetchContentFromSource();
  }

  void _bindAnifyWorker() {
    _isAnifyWorker = ever<bool>(isAnify, (useAnify) {
      if (!isAnime || rawEpisodes.isEmpty) return;

      if (useAnify) {
        if (anifyEpisodes.isNotEmpty) {
          episodeList
              .assignAll(_renewEpisodeData(List<Episode>.from(anifyEpisodes)));
          _fetchFillerInfo();
        } else {
          _applyAnifyCovers(reqId: _sourceRequestVersion);
        }
      } else {
        episodeList
            .assignAll(_renewEpisodeData(List<Episode>.from(rawEpisodes)));
        _fetchFillerInfo();
      }
    });
  }

  void _bindTrackingWorkers() {
    _loginWorker =
        ever(serviceHandler.isLoggedIn, (_) => _initOfflineAndTrackedData());
    _serviceTypeWorker =
        ever(serviceHandler.serviceType, (_) => _initOfflineAndTrackedData());
    _alAnimeWorker = ever(serviceHandler.anilistService.animeList,
        (_) => _initOfflineAndTrackedData());
    _alMangaWorker = ever(serviceHandler.anilistService.mangaList,
        (_) => _initOfflineAndTrackedData());
    _malAnimeWorker = ever(serviceHandler.malService.animeList,
        (_) => _initOfflineAndTrackedData());
    _malMangaWorker = ever(serviceHandler.malService.mangaList,
        (_) => _initOfflineAndTrackedData());
    _simklAnimeWorker = ever(serviceHandler.simklService.animeList,
        (_) => _initOfflineAndTrackedData());
    _simklMangaWorker = ever(serviceHandler.simklService.mangaList,
        (_) => _initOfflineAndTrackedData());
  }

  void _initOfflineAndTrackedData() {
    final targetId = media.value.id.isNotEmpty && media.value.id != '0'
        ? media.value.id
        : initialMedia.id;
    if (isAnime) {
      offlineMedia.value = offlineStorage.getAnimeById(targetId);
    } else if (isManga) {
      offlineMedia.value = offlineStorage.getMangaById(targetId);
    } else {
      offlineMedia.value = offlineStorage.getNovelById(targetId);
    }

    int trackerProgress = 0;
    final isLocal = LocalLibraryPaths.isLocalMediaId(targetId);
    final isOnlineMedia =
        !isLocal && media.value.serviceType != ServicesType.extensions;

    if (!isOnlineMedia) {
      trackedMedia.value = null;
      isListedMedia.value = false;
      mediaStatus.value = '';
    } else if (serviceHandler.isLoggedIn.value &&
        serviceHandler.serviceType.value != ServicesType.extensions) {
      final list = isAnime
          ? serviceHandler.onlineService.animeList
          : serviceHandler.onlineService.mangaList;
      final targetIdStr = targetId.toString();
      final found = list.firstWhereOrNull((e) =>
          e.id?.toString() == targetIdStr ||
          (e.idMal != null && e.idMal.toString() == targetIdStr));
      if (found != null) {
        trackedMedia.value = found;
        isListedMedia.value = true;
        mediaScore.value = double.tryParse(found.score ?? '0') ?? 0.0;
        trackerProgress =
            double.tryParse(found.episodeCount ?? '0')?.toInt() ?? 0;
        mediaStatus.value = found.watchingStatus ?? '';
      }
      if (isLibraryEntry && Get.isRegistered<TrackBindingController>()) {
        Get.find<TrackBindingController>().seedOriginBindings(media.value);
      }
    }

    int localProgress = 0;
    final offline = offlineMedia.value;
    if (offline != null) {
      if (isAnime) {
        final currentEp = offline.currentEpisode;
        if (currentEp != null) {
          final epNum = double.tryParse(currentEp.number.toString())?.toInt() ?? 0;
          final ts = currentEp.timeStampInMilliseconds ?? 0;
          final dur = currentEp.durationInMilliseconds ?? 0;
          final markAsCompleted = Get.isRegistered<Settings>()
              ? Get.find<Settings>().markAsCompleted
              : 85.0;
          if (dur > 0 && (ts / dur) * 100 >= markAsCompleted) {
            localProgress = epNum;
          } else {
            localProgress = max(0, epNum - 1);
          }
        }
      } else if (isNovel) {
        final currentCh = offline.currentChapter;
        final currentNum = currentCh != null
            ? (double.tryParse(currentCh.number.toString())?.toInt() ?? 0)
            : 0;
        int maxRead = 0;
        final readList = offline.readChapters ?? <Chapter>[];
        for (final c in readList) {
          final num = double.tryParse(c.number.toString())?.toInt() ?? 0;
          if (num > maxRead) {
            maxRead = num;
          }
        }
        localProgress = max(maxRead, currentNum);
      } else {
        final currentCh = offline.currentChapter;
        if (currentCh != null) {
          final chNum = double.tryParse(currentCh.number.toString())?.toInt() ?? 0;
          final page = currentCh.pageNumber;
          final total = currentCh.totalPages;
          final isComplete = page != null &&
              total != null &&
              total > 0 &&
              (page >= total || page >= total - 1 || (page / total) >= 0.95);
          if (isComplete) {
            localProgress = chNum;
          } else {
            localProgress = max(0, chNum - 1);
          }
        }
      }
    }

    mediaProgress.value =
        trackerProgress > localProgress ? trackerProgress : localProgress;
  }

  void refreshProgress() {
    _initOfflineAndTrackedData();
  }

  Future<void> _fetchFullDetails() async {
    isAnilistLoading.value = true;
    try {
      if (initialMedia.serviceType == ServicesType.extensions) {
        return;
      }
      final fullMedia = await initialMedia.serviceType.service.fetchDetails(
        FetchDetailsParams(
          id: initialMedia.id.toString(),
          type: initialMedia.mediaType,
        ),
      );
      final prevAlt = media.value.altMediaContent;
      final prevStaff = media.value.staff;
      final prevFriends = media.value.friendsWatching;
      final prevRelations = media.value.relations;
      final prevRecs = media.value.recommendations;
      final prevTrailer = media.value.trailer;
      media.value = fullMedia;
      if (prevAlt != null && media.value.altMediaContent == null) {
        media.value.altMediaContent = prevAlt;
      }
      if (prevStaff != null && media.value.staff == null) {
        media.value.staff = prevStaff;
      }
      if (prevFriends != null && media.value.friendsWatching == null) {
        media.value.friendsWatching = prevFriends;
      }
      if (prevRelations != null &&
          (media.value.relations == null || media.value.relations!.isEmpty)) {
        media.value.relations = prevRelations;
      }
      if (prevRecs.isNotEmpty && media.value.recommendations.isEmpty) {
        media.value.recommendations = prevRecs;
      }
      if (prevTrailer != null && media.value.trailer == null) {
        media.value.trailer = prevTrailer;
      }
      if (fullMedia.nextAiringEpisode != null) {
        startCountdown(fullMedia.nextAiringEpisode!.airingAt);
      }
    } catch (e) {
      Logger.e('Error fetching full media details: $e');
    } finally {
      isAnilistLoading.value = false;
    }
  }

  Future<void> _fetchSecondaryAnilistData() async {
    if (initialMedia.serviceType != ServicesType.anilist) {
      isSecondaryLoading.value = false;
      return;
    }
    final hasSecondary = media.value.relations != null &&
        media.value.relations!.isNotEmpty &&
        media.value.recommendations.isNotEmpty;
    if (hasSecondary) {
      isSecondaryLoading.value = false;
      return;
    }
    isSecondaryLoading.value = true;
    try {
      final parsedId = int.tryParse(initialMedia.id);
      if (parsedId != null) {
        await Get.find<AnilistData>()
            .fetchSecondaryDetails(initialMedia.id, media.value);
        media.refresh();
      }
    } catch (e) {
      Logger.e('Error fetching secondary AniList details: $e');
    } finally {
      isSecondaryLoading.value = false;
    }
  }

  List<String> _formatTitles(Media media) {
    String sanitize(String value) {
      final trimmed = value.trim();
      if (trimmed.isEmpty || trimmed == '?' || trimmed == '??') return '';
      return trimmed;
    }

    final englishTitle = sanitize(media.title);
    final romajiTitle = sanitize(media.romajiTitle);

    final first = englishTitle.isNotEmpty
        ? englishTitle
        : (romajiTitle.isNotEmpty ? romajiTitle : 'Unknown Title');
    final second = romajiTitle.isNotEmpty ? romajiTitle : first;

    return ['$first*ANIME', second];
  }

  void _updateAnifyAvailabilityForSource() {
    final src = activeSource.value;
    final shouldDisable = src is d.CloudStreamSource;
    disableAnifyForCurrentSource.value = shouldDisable;

    if (shouldDisable) {
      showAnify.value = false;
      isAnify.value = false;
    }
  }

  Future<d.XMedia> _fetchDetailForSource(
    d.Source source,
    String mappedId,
    int reqId,
  ) async {
    final detailToken =
        "detail_${DateTime.now().millisecondsSinceEpoch}_$reqId";
    sourceController.updateToken(
        isNovel
            ? 'novel_detail'
            : isManga
                ? 'manga_detail'
                : 'detail',
        detailToken,
        source: source);

    return await source.methods
        .getDetail(
          d.XMedia.withUrl(mappedId),
          parameters: d.SourceParams(cancelToken: detailToken),
        )
        .timeout(const Duration(seconds: 30));
  }

  /// Applies a fetched detail payload to the episode/chapter lists.
  /// Returns true when it actually contains episodes/chapters.
  bool _applyFetchedDetail({
    required Media mappedData,
    required d.XMedia data,
  }) {
    final bool hasContent;
    if (isAnime) {
      final foundTitle = (data.title != null && data.title!.isNotEmpty)
          ? data.title!
          : mappedData.title;
      _applyFetchedSeasons(data.seasons);
      final converted = _applySeasonFallbackThumbnail(
        _convertEpisodes(
          (data.episodes ?? []).reversed.toList(),
          foundTitle,
        ),
        selectedSeason.value,
      );
      final renewed = _renewEpisodeData(converted);
      if (selectedSeason.value != null) {
        _seasonEpisodesCache[_seasonKey(selectedSeason.value!)] = renewed;
      }
      rawEpisodes.assignAll(converted);
      episodeList.assignAll(renewed);
      searchedTitle.value = "Found: $foundTitle";
      hasContent = episodeList.isNotEmpty;
    } else {
      final fetched = Media.fromDManga(data, media.value.mediaType);
      chapterList.assignAll(fetched.altMediaContent ?? []);
      final foundTitle = (data.title != null && data.title!.isNotEmpty)
          ? data.title!
          : mappedData.title;
      searchedTitle.value = "Found: $foundTitle";
      if (chapterList.isNotEmpty) {
        media.value.totalChapters = chapterList.length.toString();
        media.value.altMediaContent = chapterList.toList();
        refreshProgress();
      }
      hasContent = chapterList.isNotEmpty;
    }

    if (media.value.serviceType == ServicesType.extensions) {
      if (data.description != null &&
          data.description!.isNotEmpty &&
          data.description != '??') {
        media.value.description = data.description!;
      }
      if (data.cover != null && data.cover!.isNotEmpty) {
        media.value.poster = data.cover!;
        media.value.cover = data.cover;
      }
      if (data.genre != null && data.genre!.isNotEmpty) {
        media.value.genres = data.genre!;
      }
      if (chapterList.isNotEmpty) {
        media.value.totalChapters = chapterList.length.toString();
        media.value.altMediaContent = chapterList.toList();
      }
      media.refresh();
    }

    CommentPreloader.to.preloadComments(media.value);
    return hasContent;
  }

  Future<void> _fetchContentFromSource({int? requestId}) async {
    // Any fetch started through here (deferred initial load, retry, or
    // manual source switch) counts as started, so the deferred
    // initial start on the episode/chapter tab never re-runs it.
    _contentFetchStarted = true;
    final reqId = requestId ?? _beginSourceRequest();
    episodeError.value = false;
    errorMessage.value = '';
    errorType.value = '';
    isLoading.value = true;
    episodeList.clear();
    rawEpisodes.clear();
    anifyEpisodes.clear();
    chapterList.clear();

    if (LocalLibraryPaths.isLocalMediaId(media.value.id)) {
      await _loadLocalMediaContent(reqId);
      return;
    }

    final preferredSource = activeSource.value;
    if (preferredSource == null) {
      isLoading.value = false;
      episodeError.value = true;
      errorType.value = 'no_source';
      errorMessage.value =
          Get.context!.l10n.noSourceSelectedInstall;
      searchedTitle.value = "No Source Selected";
      _isInitialFetchDone = true;
      return;
    }

    // Snapshot the Anify flags: trying a CloudStream candidate must not
    // permanently disable Anify when a later candidate (or the restored
    // preferred source) is not CloudStream.
    final snapshotIsAnify = isAnify.value;
    final snapshotShowAnify = showAnify.value;
    _updateAnifyAvailabilityForSource();

    final isDirectSourceMedia =
        media.value.serviceType == ServicesType.extensions &&
            media.value.id.isNotEmpty &&
            media.value.id != '0' &&
            (media.value.sourceId == preferredSource.id ||
                media.value.sourceName == preferredSource.name ||
                initialSource?.id == preferredSource.id ||
                (media.value.sourceId == null && initialSource != null));

    // Auto-fallback: try the preferred/sticky extension first, then every
    // other installed extension for this type, until one of them fetches
    // the title with episodes/chapters. Stop at the first success.
    final candidates = sourceController.getSourceFallbackCandidates(
      media.value.mediaType,
      preferred: preferredSource,
      mediaId: media.value.id.toString(),
    );
    final titles = _formatTitles(media.value);

    d.Source? winningSource;
    SourceMappingResult? bestFallback;
    String? lastSearchError;
    String? lastDetailError;
    var failure = 'no_match';
    d.Source? lastTriedSource;
    // Set when the chain stops at a Cloudflare-blocked extension (prompt
    // dismissed, blocked again after a completed bypass, or the blocked
    // extension is known to have the title and its retry came back
    // empty): no further extensions and no low-confidence last resort
    // are tried after this.
    d.Source? cloudflareSource;
    var stopFallbackForCloudflare = false;

    void persistWinner(d.Source winner) {
      isAnify.value = snapshotIsAnify;
      showAnify.value = snapshotShowAnify;
      activeSource.value = winner;
      sourceController.setActiveSource(winner,
          mediaId: media.value.id.toString());
      _updateAnifyAvailabilityForSource();
    }

    /// Pauses the fallback chain and opens the Cloudflare bypass prompt
    /// for [source]. Returns true only when the user completed the
    /// challenge; the caller then starts the chain again at that source.
    /// The interceptor's recorded hit is consumed either way so it
    /// cannot re-trigger for the next candidate.
    Future<bool> pauseForCloudflareBypass(
        d.Source source, String? fallbackUrl) async {
      searchedTitle.value =
          Get.context!.l10n.cloudflareChallengeOnSource(source.name ?? '');
      final completed = await promptCloudflareBypass(
        baseUrl: source.baseUrl,
        fallbackUrl: fallbackUrl,
      );
      CloudflareChallengeStore.instance.clear();
      return completed;
    }

    for (final candidate in candidates) {
      if (_isStaleSourceRequest(reqId)) return;
      lastTriedSource = candidate;
      activeSource.value = candidate;
      disableAnifyForCurrentSource.value = candidate is d.CloudStreamSource;

      Media? mappedData;
      // One Cloudflare prompt per candidate per run, shared by the
      // search and detail phases below: after a completed bypass the
      // same candidate is retried once, and a second block (or a
      // dismissed prompt) stops the whole chain.
      var cloudflarePrompted = false;
      // Whether this candidate is already known to have the title
      // (direct-from-extension URL or a confident search match).
      var candidateHasTitle = false;

      if (isDirectSourceMedia && identical(candidate, preferredSource)) {
        searchedTitle.value =
            media.value.title.isNotEmpty && media.value.title != '?'
                ? Get.context!.l10n.loadingItemEllipsis(media.value.title)
                : Get.context!.l10n.loadingDetailsEllipsis;
        mappedData = media.value;
        candidateHasTitle = true;
      } else {
        final key =
            '${candidate.id}-${media.value.id}-${media.value.serviceType.index}';
        final savedTitle =
            DynamicKeys.mappedMediaTitle.get<String?>(key, null);

        // Search phase, retried once from this candidate when the user
        // completes a Cloudflare bypass for it.
        var searchAttemptStart = DateTime.now();
        while (true) {
          final result = await SourceMapper.mapMediaWithSource(
            candidate,
            titles,
            searchedTitle,
            mediaId: media.value.id.toString(),
            type: media.value.mediaType,
            savedTitle: savedTitle,
            synonyms: media.value.synonyms,
          );

          if (result.interrupted || _isStaleSourceRequest(reqId)) return;

          final blocked = result.cloudflareBlocked ||
              isCloudflareBlockedAttempt(result.error,
                  attemptStart: searchAttemptStart);
          if (blocked) {
            cloudflareSource = candidate;
            candidateHasTitle =
                result.cloudflareHasTitle || result.media != null;
            if (cloudflarePrompted) {
              failure = 'cloudflare';
              stopFallbackForCloudflare = true;
              break;
            }
            cloudflarePrompted = true;
            final completed = await pauseForCloudflareBypass(
                candidate, result.media?.id);
            if (_isStaleSourceRequest(reqId)) return;
            if (!completed) {
              failure = 'cloudflare';
              stopFallbackForCloudflare = true;
              break;
            }
            if (result.media != null) {
              // Known to have the title: skip straight to retrying
              // this extension's detail fetch below.
              mappedData = result.media;
              candidateHasTitle = true;
              break;
            }
            // Start the chain again at this extension.
            searchAttemptStart = DateTime.now();
            continue;
          }

          if (result.error != null) {
            Logger.e(
                'Search failed on ${candidate.name}: ${result.error}');
            lastSearchError = result.error;
            failure = 'search';
            break;
          }

          if (!result.isConfident || result.media!.id.isEmpty) {
            if (result.fallbackMedia != null &&
                (bestFallback == null || result.score > bestFallback.score)) {
              bestFallback = result;
            }
            failure = 'no_match';
            break;
          }

          mappedData = result.media;
          candidateHasTitle = true;
          break;
        }
      }

      if (stopFallbackForCloudflare) break;
      if (mappedData == null) continue;

      // Detail phase. A Cloudflare block here means the candidate is
      // already known to have the title (confident search match, a
      // match carried through a search-phase bypass, or the media's
      // own URL), so the fallback stops at this extension: after a
      // completed bypass only its detail fetch is retried.
      var detailAttemptStart = DateTime.now();
      while (true) {
        try {
          final data =
              await _fetchDetailForSource(candidate, mappedData.id, reqId);

          if (_isStaleSourceRequest(reqId)) return;

          if (!_applyFetchedDetail(mappedData: mappedData, data: data)) {
            failure = 'empty';
            if (cloudflarePrompted && candidateHasTitle) {
              // Bypassed for this extension, it has the title, but the
              // retry came back empty: stop the fallback here instead
              // of trying other extensions.
              stopFallbackForCloudflare = true;
            }
            break;
          }

          winningSource = candidate;
          break;
        } catch (e) {
          if (_isStaleSourceRequest(reqId)) return;
          if (isCloudflareBlockedAttempt(e,
              attemptStart: detailAttemptStart)) {
            cloudflareSource = candidate;
            candidateHasTitle = true;
            if (!cloudflarePrompted) {
              cloudflarePrompted = true;
              final completed =
                  await pauseForCloudflareBypass(candidate, mappedData.id);
              if (_isStaleSourceRequest(reqId)) return;
              if (completed) {
                detailAttemptStart = DateTime.now();
                continue; // retry this extension's detail fetch
              }
            }
            failure = 'cloudflare';
            stopFallbackForCloudflare = true;
            break;
          }
          Logger.e(
              'Failed to fetch details from ${candidate.name}: $e');
          lastDetailError = e.toString();
          failure = 'detail';
          break;
        }
      }

      if (winningSource != null || stopFallbackForCloudflare) break;
    }

    // Last resort: no extension confidently matched, or every confident
    // match came back empty. Give the best below-threshold search result
    // (highest score across all tried extensions) one detail fetch — this
    // preserves the old single-extension behaviour for titles whose only
    // result scores under the confidence threshold.
    if (winningSource == null &&
        !stopFallbackForCloudflare &&
        bestFallback?.fallbackMedia != null &&
        !_isStaleSourceRequest(reqId)) {
      final candidate = bestFallback!.source!;
      final mappedData = bestFallback.fallbackMedia!;
      lastTriedSource = candidate;
      activeSource.value = candidate;
      disableAnifyForCurrentSource.value = candidate is d.CloudStreamSource;

      var detailAttemptStart = DateTime.now();
      var cloudflarePrompted = false;
      while (true) {
        try {
          final data =
              await _fetchDetailForSource(candidate, mappedData.id, reqId);

          if (_isStaleSourceRequest(reqId)) return;

          if (_applyFetchedDetail(mappedData: mappedData, data: data)) {
            winningSource = candidate;
          } else {
            failure = 'empty';
          }
          break;
        } catch (e) {
          if (_isStaleSourceRequest(reqId)) return;
          if (isCloudflareBlockedAttempt(e,
              attemptStart: detailAttemptStart)) {
            cloudflareSource = candidate;
            if (!cloudflarePrompted) {
              cloudflarePrompted = true;
              final completed = await pauseForCloudflareBypass(
                  candidate, mappedData.id);
              if (_isStaleSourceRequest(reqId)) return;
              if (completed) {
                detailAttemptStart = DateTime.now();
                continue; // retry this extension's detail fetch
              }
            }
            failure = 'cloudflare';
            stopFallbackForCloudflare = true;
            break;
          }
          Logger.e(
              'Failed to fetch details from ${candidate.name}: $e');
          lastDetailError = e.toString();
          failure = 'detail';
          break;
        }
      }
    }

    if (_isStaleSourceRequest(reqId)) return;

    if (winningSource != null) {
      persistWinner(winningSource);
      episodeError.value = false;
      errorType.value = '';
      errorMessage.value = '';
      isLoading.value = false;
      _isInitialFetchDone = true;

      if (isAnime) {
        _fetchFillerInfo();
        if (isAnify.value && !disableAnifyForCurrentSource.value) {
          _applyAnifyCovers(reqId: reqId);
        }
      }
      return;
    }

    // Every extension failed: restore the user's preferred source locally
    // (the global active source was never mutated during the attempts)
    // and surface the last failure kind. A Cloudflare stop instead
    // keeps the blocked extension selected, so its bypass button /
    // Retry re-runs the chain from the extension that needs solving.
    isAnify.value = snapshotIsAnify;
    showAnify.value = snapshotShowAnify;
    activeSource.value = failure == 'cloudflare'
        ? (cloudflareSource ?? preferredSource)
        : preferredSource;
    _updateAnifyAvailabilityForSource();

    episodeError.value = true;
    isLoading.value = false;
    _isInitialFetchDone = true;
    final failedSourceName =
        lastTriedSource?.name ?? preferredSource.name ?? '';
    switch (failure) {
      case 'search':
        errorType.value = 'search';
        errorMessage.value = lastSearchError ?? '';
        searchedTitle.value = Get.context!.l10n.searchError;
        break;
      case 'detail':
        errorType.value = 'detail';
        errorMessage.value = lastDetailError ?? '';
        searchedTitle.value = Get.context!.l10n.detailsError;
        break;
      case 'cloudflare':
        errorType.value = 'cloudflare';
        errorMessage.value = Get.context!.l10n
            .cloudflareBlockedOnSourceRetry(failedSourceName);
        searchedTitle.value =
            Get.context!.l10n.cloudflareChallengeOnSource(failedSourceName);
        break;
      case 'empty':
        errorType.value = 'empty';
        errorMessage.value = isAnime
            ? Get.context!.l10n.noEpisodesFoundInSource(failedSourceName)
            : Get.context!.l10n.noChaptersFoundInSource(failedSourceName);
        searchedTitle.value =
            isAnime ? "No Episodes Found" : "No Chapters Found";
        break;
      default:
        errorType.value = 'no_match';
        errorMessage.value = Get.context!.l10n.noMatchFoundForInSource(
            media.value.title, preferredSource.name ?? '');
        searchedTitle.value = Get.context!.l10n.noMatchFound;
    }
  }

  Future<void> _loadLocalMediaContent(int reqId) async {
    try {
      final scanned = await LocalLibraryController.to.findOrScanById(
        media.value.id,
        media.value.mediaType,
      );
      if (_isStaleSourceRequest(reqId)) return;

      final localEntry = scanned ?? offlineMedia.value;
      if (localEntry != null) {
        if ((localEntry.poster?.isNotEmpty ?? false) &&
            (media.value.poster.isEmpty || media.value.poster == '?')) {
          media.value.poster = localEntry.poster!;
          media.value.cover = localEntry.cover ?? localEntry.poster;
        }
        if ((localEntry.description?.isNotEmpty ?? false) &&
            (media.value.description.isEmpty ||
                media.value.description == '?')) {
          media.value.description = localEntry.description!;
        }
      }

      if (isAnime) {
        final eps = List<Episode>.from(localEntry?.episodes ?? const []);
        rawEpisodes.assignAll(eps);
        episodeList.assignAll(_renewEpisodeData(eps));
        searchedTitle.value = 'Local Folder (${episodeList.length} eps)';
        if (episodeList.isEmpty) {
          episodeError.value = true;
          errorType.value = 'empty';
          errorMessage.value =
              'No local video files found for this entry. Try rescanning.';
        } else {
          media.value.totalEpisodes = episodeList.length.toString();
        }
      } else {
        final chs = List<Chapter>.from(localEntry?.chapters ?? const []);
        chapterList.assignAll(chs);
        searchedTitle.value = 'Local Folder (${chapterList.length} chs)';
        if (chapterList.isNotEmpty) {
          media.value.totalChapters = chapterList.length.toString();
          media.value.altMediaContent = chapterList.toList();
          refreshProgress();
        } else {
          episodeError.value = true;
          errorType.value = 'empty';
          errorMessage.value =
              'No local chapters found for this entry. Try rescanning.';
        }
      }
      media.refresh();
    } catch (e) {
      Logger.e('Failed to load local media content: $e');
      episodeError.value = true;
      errorType.value = 'detail';
      errorMessage.value = e.toString();
    } finally {
      isLoading.value = false;
      _isInitialFetchDone = true;
    }
  }

  Future<void> fetchSourceDetailsFromMedia(Media mappedMedia) async {
    _contentFetchStarted = true;
    final reqId = _beginSourceRequest();
    episodeError.value = false;
    errorMessage.value = '';
    errorType.value = '';
    isLoading.value = true;
    searchedTitle.value = Get.context!.l10n.searchingItemEllipsis(mappedMedia.title);

    try {
      final source = activeSource.value;
      if (source == null) {
        isLoading.value = false;
        episodeError.value = true;
        errorType.value = 'no_source';
        errorMessage.value = Get.context!.l10n.noSourceSelected;
        searchedTitle.value = "No Source Selected";
        return;
      }

      final detailToken =
          "detail_${DateTime.now().millisecondsSinceEpoch}_$reqId";
      sourceController.updateToken(
          isNovel
              ? 'novel_detail'
              : isManga
                  ? 'manga_detail'
                  : 'detail',
          detailToken,
          source: source);

      final data = await source.methods.getDetail(
        d.XMedia.withUrl(mappedMedia.id),
        parameters: d.SourceParams(cancelToken: detailToken),
      );

      if (_isStaleSourceRequest(reqId)) return;

      if (isAnime) {
        _applyFetchedSeasons(data.seasons);
        final converted = _applySeasonFallbackThumbnail(
          _convertEpisodes(
            (data.episodes ?? []).reversed.toList(),
            mappedMedia.title,
          ),
          selectedSeason.value,
        );
        final renewed = _renewEpisodeData(converted);
        if (selectedSeason.value != null) {
          _seasonEpisodesCache[_seasonKey(selectedSeason.value!)] = renewed;
        }
        rawEpisodes.assignAll(converted);
        episodeList.assignAll(renewed);
        searchedTitle.value = "Found: ${mappedMedia.title}";
        if (episodeList.isEmpty) {
          episodeError.value = true;
          errorType.value = 'empty';
          errorMessage.value = Get.context!.l10n.noEpisodesFoundInSource(source.name ?? '');
          searchedTitle.value = "No Episodes Found";
        }
        isLoading.value = false;

        _fetchFillerInfo();
        if (isAnify.value && !disableAnifyForCurrentSource.value) {
          _applyAnifyCovers(reqId: reqId);
        }
      } else {
        final fetched = Media.fromDManga(data, media.value.mediaType);
        if (media.value.serviceType == ServicesType.extensions) {
          Media.applyXMediaMetadata(media.value, data);
        }
        chapterList.assignAll(fetched.altMediaContent ?? []);
        searchedTitle.value = "Found: ${mappedMedia.title}";
        if (chapterList.isNotEmpty) {
          media.value.totalChapters = chapterList.length.toString();
          media.value.altMediaContent = chapterList.toList();
          refreshProgress();
        } else {
          episodeError.value = true;
          errorType.value = 'empty';
          errorMessage.value = Get.context!.l10n.noChaptersFoundInSource(source.name ?? '');
          searchedTitle.value = "No Chapters Found";
        }
        if (media.value.serviceType == ServicesType.extensions) {
          media.refresh();
        }
        isLoading.value = false;
      }

      final mappingKey =
          '${source.id}-${media.value.id}-${media.value.serviceType.index}';
      DynamicKeys.mappedMediaTitle.set(mappingKey, mappedMedia.title);
    } catch (e) {
      if (_isStaleSourceRequest(reqId)) return;
      Logger.e('Failed to fetch source details from mapped media: $e');
      episodeError.value = true;
      errorType.value = 'detail';
      errorMessage.value = e.toString();
      searchedTitle.value = Get.context!.l10n.detailsError;
      isLoading.value = false;
    }
  }

  String _seasonKey(d.XSeason season) =>
      '${season.url ?? ''}|${season.seasonNumber ?? ''}|${season.title ?? ''}';

  void _applyFetchedSeasons(List<d.XSeason>? fetchedSeasons) {
    _seasonEpisodesCache.clear();
    final list = fetchedSeasons ?? const <d.XSeason>[];
    seasons.assignAll(list);
    selectedSeason.value = list.isNotEmpty ? list.first : null;
  }

  List<Episode> _applySeasonFallbackThumbnail(
      List<Episode> episodes, d.XSeason? season) {
    final cover = season?.cover;
    if (cover == null || cover.isEmpty) return episodes;
    for (final ep in episodes) {
      if (ep.thumbnail == null || ep.thumbnail!.isEmpty) {
        ep.thumbnail = cover;
      }
    }
    return episodes;
  }

  Future<void> selectSeason(d.XSeason season) async {
    final source = sourceController.activeSource.value;
    if (source == null || !isAnime) return;
    selectedSeason.value = season;
    final key = _seasonKey(season);
    final cached = _seasonEpisodesCache[key];
    if (cached != null) {
      rawEpisodes.assignAll(cached);
      episodeList.assignAll(cached);
      episodeError.value = cached.isEmpty;
      return;
    }
    isSeasonLoading.value = true;
    episodeError.value = false;
    try {
      final rawEps = await source.methods.getSeasonEpisodes(season);
      final title = media.value.title;
      final converted = _applySeasonFallbackThumbnail(
        _convertEpisodes(rawEps.reversed.toList(), title),
        season,
      );
      final renewed = _renewEpisodeData(converted);
      _seasonEpisodesCache[key] = renewed;
      rawEpisodes.assignAll(converted);
      episodeList.assignAll(renewed);
      if (renewed.isEmpty) {
        episodeError.value = true;
        errorType.value = 'empty';
        errorMessage.value =
            Get.context!.l10n.noEpisodesFoundInSource(source.name ?? '');
      }
    } catch (e) {
      Logger.e('Failed to fetch season episodes: $e');
      episodeError.value = true;
      errorType.value = 'detail';
      errorMessage.value = e.toString();
    } finally {
      isSeasonLoading.value = false;
    }
  }

  List<Episode> _convertEpisodes(List<dynamic> episodes, String title) {
    final data = episodes.map((ep) => XEpisodeToEpisode(ep)).toList();
    if (data.isEmpty) return data;
    return data;
  }

  List<Episode> _renewEpisodeData(List<Episode> episodes) {
    for (final episode in episodes) {
      if (episode.title?.toLowerCase().contains('[filler]') ?? false) {
        episode.filler = true;
      }
      final info = parseEpisodeInfo(episode.number, episode.title);
      if (info.number.isNotEmpty && info.number != episode.number) {
        episode.number = info.number;
      }
      if (info.season != null && episode.sortMap['season'] == null && episode.sortMap['Season'] == null) {
        final map = Map<String, String>.from(episode.sortMap);
        map['season'] = info.season!;
        episode.headers = map;
      }
    }
    if (episodes.any((episode) => episode.sortMap.isNotEmpty)) {
      return episodes;
    }
    if (episodes.length >= 3 &&
        (int.tryParse(episodes[0].number) ?? 0) > 3 &&
        (int.tryParse(episodes[1].number) ?? 0) > 3 &&
        (int.tryParse(episodes[2].number) ?? 0) > 3) {
      for (int i = 0; i < episodes.length; i++) {
        episodes[i].number = (i + 1).toString();
      }
      return episodes;
    }
    Set<String> seenNumbers = {};
    return episodes.map((episode) {
      if (seenNumbers.contains(episode.number)) {
        episode.number = (seenNumbers.length + 1).toString();
      }
      seenNumbers.add(episode.number);
      return episode;
    }).toList();
  }

  Future<void> refreshEpisodeMetadata() async {
    if (!isAnime ||
        rawEpisodes.isEmpty ||
        disableAnifyForCurrentSource.value) {
      return;
    }
    if (!isAnify.value) {
      isAnify.value = true;
    }
    if (isRefreshingMetadata.value) return;
    isRefreshingMetadata.value = true;
    try {
      await _applyAnifyCovers(
        reqId: _sourceRequestVersion,
        forceRefresh: true,
      );
    } finally {
      isRefreshingMetadata.value = false;
    }
  }

  Future<void> _applyAnifyCovers({int? reqId, bool forceRefresh = false}) async {
    if (rawEpisodes.isEmpty ||
        !isAnify.value ||
        disableAnifyForCurrentSource.value) {
      return;
    }
    try {
      if (forceRefresh) {
        anifyEpisodes.clear();
      }
      final metaTargets = MetadataTargetIds.fromMedia(media.value);
      final metaService = EpisodeMetadataService.instance;

      if (!metaTargets.hasAnyId) {
        final baseList = rawEpisodes.map((e) => e.clone()).toList();
        final newEps = await AnilistData.fetchEpisodesFromAnify(
          media.value.id,
          baseList,
        );
        if (reqId != null && _isStaleSourceRequest(reqId)) return;
        if (newEps.isNotEmpty) {
          anifyEpisodes.assignAll(newEps);
          if (isAnify.value) {
            episodeList.assignAll(_renewEpisodeData(newEps));
            _fetchFillerInfo();
          }
        }
        return;
      }

      await for (final metaMap in metaService.streamMetadata(
        metaTargets,
        forceRefresh: forceRefresh,
      )) {
        if (reqId != null && _isStaleSourceRequest(reqId)) return;
        if (!isAnify.value) break;

        final updatedList = rawEpisodes.map((e) => e.clone()).toList();
        for (final ep in updatedList) {
          final epNum = ep.number.toString();
          final meta = metaMap[epNum];
          if (meta != null) {
            if (meta.title != null && meta.title!.isNotEmpty) {
              ep.title = meta.title!;
            }
            if (meta.thumbnail != null && meta.thumbnail!.isNotEmpty) {
              ep.thumbnail = meta.thumbnail!;
            }
            if (meta.description != null && meta.description!.isNotEmpty) {
              ep.desc = meta.description!;
            }
            if (meta.isFiller != null) {
              ep.filler = meta.isFiller!;
            }
            if (meta.airDate != null && meta.airDate!.isNotEmpty) {
              ep.dateUpload = meta.airDate!;
            }
            if (meta.runtimeMinutes != null && meta.runtimeMinutes! > 0) {
              ep.runtimeMinutes = meta.runtimeMinutes!;
            }
            if (meta.rating != null && meta.rating! > 0) {
              ep.rating = meta.rating!;
            }
            if (meta.isRecap != null) {
              ep.isRecap = meta.isRecap!;
            }
            if (ep.title?.toLowerCase().contains('[filler]') ?? false) {
              ep.filler = true;
            }
          }
        }

        anifyEpisodes.assignAll(updatedList.map((e) => e.clone()).toList());
        if (isAnify.value) {
          episodeList.assignAll(_renewEpisodeData(updatedList));
        }
      }

      _fetchFillerInfo();
    } catch (_) {}
  }

  Future<void> _fetchFillerInfo() async {
    if (!isAnime || episodeList.isEmpty) return;
    final malId = media.value.idMal;
    if (malId.isEmpty) return;

    try {
      final fillerMap = await JikanService.getFillerEpisodes(malId);
      if (fillerMap.isNotEmpty) {
        for (var ep in episodeList) {
          if (fillerMap.containsKey(ep.number)) {
            ep.filler = true;
          }
        }
        episodeList.refresh();
      }
    } catch (_) {}
  }

  void startCountdown(int arrivingAt) {
    countdownTimer?.cancel();
    int currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    int difference = arrivingAt - currentTime;
    timeLeft.value = difference > 0 ? difference : 0;

    countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (timeLeft.value > 0) {
        timeLeft.value--;
      } else {
        timer.cancel();
      }
    });
  }

  String formatCountdownTime(int seconds) {
    if (seconds <= 0) return '0';
    int days = seconds ~/ (24 * 3600);
    seconds %= 24 * 3600;
    int hours = seconds ~/ 3600;
    seconds %= 3600;
    int minutes = seconds ~/ 60;
    return '${days}d ${hours}h ${minutes}m';
  }

  Future<void> switchSource(d.Source newSource) async {
    final reqId = _beginSourceRequest();
    activeSource.value = newSource;
    sourceController.setActiveSource(newSource,
        mediaId: media.value.id.toString());
    await _fetchContentFromSource(requestId: reqId);
  }

  Future<void> syncDetails() async {
    isSyncing.value = true;
    try {
      await _fetchFullDetails();
    } catch (e) {
      errorSnackBar(Get.context!.l10n.syncFailed);
    } finally {
      isSyncing.value = false;
    }
  }

  Future<void> updateListEntry({
    required String status,
    required int progress,
    required double score,
    int? season,
    DateTime? startedAt,
    DateTime? completedAt,
    bool? isPrivate,
  }) async {
    if (!serviceHandler.isLoggedIn.value) return;
    try {
      final malId = (media.value.idMal.isNotEmpty && media.value.idMal != '0')
          ? media.value.idMal
          : trackedMedia.value?.idMal;
      await serviceHandler.onlineService.updateListEntry(
        UpdateListEntryParams(
          listId: media.value.id,
          syncIds: malId != null && malId.isNotEmpty ? [malId] : null,
          status: status,
          progress: progress,
          score: score,
          isAnime: isAnime,
          season: season,
          startedAt: startedAt,
          completedAt: completedAt,
          isPrivate: isPrivate,
        ),
      );
      mediaStatus.value = status;
      mediaProgress.value = progress;
      mediaScore.value = score;
      isListedMedia.value = true;
      final list = isAnime
          ? serviceHandler.onlineService.animeList
          : serviceHandler.onlineService.mangaList;
      final targetIdStr = media.value.id.toString();
      final updated = list.firstWhereOrNull((e) =>
          e.id?.toString() == targetIdStr ||
          (e.idMal != null && e.idMal.toString() == targetIdStr));
      if (updated != null) {
        updated.startedAt = startedAt ?? updated.startedAt;
        updated.completedAt = completedAt ?? updated.completedAt;
        trackedMedia.value = updated;
      } else if (trackedMedia.value != null) {
        trackedMedia.value!.startedAt = startedAt;
        trackedMedia.value!.completedAt = completedAt;
        trackedMedia.value!.watchingStatus = status;
        trackedMedia.value!.episodeCount = progress.toString();
        trackedMedia.value!.score = score.toString();
        trackedMedia.refresh();
      }
      snackBar(Get.context!.l10n.listEntryUpdatedSuccessfully);
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToUpdateListEntry);
    }
  }

  Future<void> deleteListEntry() async {
    if (!serviceHandler.isLoggedIn.value) return;
    try {
      final listId = trackedMedia.value?.mediaListId ??
          trackedMedia.value?.id ??
          media.value.id;
      if (listId.isEmpty) return;
      await serviceHandler.onlineService.deleteListEntry(
        listId,
        isAnime: isAnime,
      );
      mediaStatus.value = '';
      mediaProgress.value = 0;
      mediaScore.value = 0.0;
      isListedMedia.value = false;
      trackedMedia.value = null;
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToDeleteListEntry);
    }
  }

  Episode? getContinueEpisode() {
    if (episodeList.isEmpty) return null;
    final offline = offlineMedia.value;
    final currentEp = offline?.currentEpisode;

    if (currentEp != null) {
      final index = episodeList.indexWhere((e) => e.isSameEpisode(currentEp));
      if (index != -1) {
        final ts = currentEp.timeStampInMilliseconds ?? 0;
        final dur = currentEp.durationInMilliseconds ?? 0;
        final isComplete = dur > 0 && (ts / dur) * 100 >= 90;
        if (isComplete && index + 1 < episodeList.length) {
          return episodeList[index + 1];
        }
        return episodeList[index];
      }
    }

    final progress = mediaProgress.value;
    final nextNumber = progress + 1;
    final nextEp = episodeList.firstWhereOrNull((e) =>
        int.tryParse(e.number) == nextNumber ||
        e.number == nextNumber.toString());
    if (nextEp != null) return nextEp;
    final currEp = episodeList.firstWhereOrNull((e) =>
        int.tryParse(e.number) == progress || e.number == progress.toString());
    if (currEp != null) return currEp;
    return episodeList.first;
  }

  Chapter? getContinueChapter() {
    final chapters = currentScanlatorChapters;
    if (chapters.isEmpty) return null;

    final offline = offlineMedia.value;
    final currentCh = offline?.currentChapter;

    if (currentCh != null) {
      final index = chapters.indexWhere((c) =>
          (c.link != null && c.link == currentCh.link) ||
          (c.number != null && c.number == currentCh.number));

      if (index != -1) {
        final page = currentCh.pageNumber;
        final total = currentCh.totalPages;
        final isMangaComplete = page != null &&
            total != null &&
            total > 0 &&
            (page >= total || page >= total - 1 || (page / total) >= 0.95);
        final isNovelComplete = isNovel &&
            ((offline?.readChapters ?? []).any((c) =>
                (c.link != null && c.link!.isNotEmpty && c.link == currentCh.link) ||
                (c.number != null && c.number == currentCh.number)) ||
             (currentCh.maxOffset != null &&
                 currentCh.maxOffset! > 0 &&
                 (currentCh.currentOffset ?? 0) / currentCh.maxOffset! >= 0.95));
        final isComplete = isNovel ? isNovelComplete : isMangaComplete;

        if (isComplete) {
          final sortedChapters = List<Chapter>.from(chapters)
            ..sort((a, b) => (a.number ?? 0).compareTo(b.number ?? 0));

          final sortedIndex = sortedChapters.indexWhere((c) =>
              (c.link != null && c.link == currentCh.link) ||
              (c.number != null && c.number == currentCh.number));

          if (sortedIndex != -1 && sortedIndex + 1 < sortedChapters.length) {
            final nextCh = sortedChapters[sortedIndex + 1];
            return chapters.firstWhereOrNull((c) =>
                    (c.link != null && c.link == nextCh.link) ||
                    (c.number != null && c.number == nextCh.number)) ??
                nextCh;
          }
        }
        return chapters[index];
      } else {
        if (currentSelectedScanlator != null) {
          return null;
        }
      }
    }

    final progress = mediaProgress.value;
    if (progress > 0) {
      final nextNumber = progress + 1;
      final nextCh =
          chapters.firstWhereOrNull((c) => c.number?.toInt() == nextNumber);
      if (nextCh != null) return nextCh;
      final currCh =
          chapters.firstWhereOrNull((c) => c.number?.toInt() == progress);
      if (currCh != null) return currCh;

      if (currentSelectedScanlator != null) {
        return null;
      }
    }

    if (currentSelectedScanlator != null &&
        (currentCh != null || progress > 0)) {
      return null;
    }

    return chapters.first;
  }

  double getEpisodeProgress(Episode episode) {
    final offline = offlineMedia.value;
    if (offline == null) return 0.0;
    final savedEP = (offline.watchedEpisodes ?? [])
        .firstWhereOrNull((e) => e.isSameEpisode(episode));
    if (savedEP != null &&
        savedEP.timeStampInMilliseconds != null &&
        savedEP.durationInMilliseconds != null &&
        savedEP.durationInMilliseconds! > 0) {
      return savedEP.timeStampInMilliseconds! / savedEP.durationInMilliseconds!;
    }
    final currentEP = offline.currentEpisode;
    if (currentEP != null &&
        currentEP.isSameEpisode(episode) &&
        currentEP.timeStampInMilliseconds != null &&
        currentEP.durationInMilliseconds != null &&
        currentEP.durationInMilliseconds! > 0) {
      return currentEP.timeStampInMilliseconds! /
          currentEP.durationInMilliseconds!;
    }
    return 0.0;
  }

  double getChapterProgress(Chapter chapter) {
    final offline = offlineMedia.value;
    if (offline == null) return 0.0;

    bool matches(Chapter c) =>
        (c.link != null && c.link!.isNotEmpty && c.link == chapter.link) ||
        (c.number != null && c.number == chapter.number);

    final current = offline.currentChapter;
    final currentMatch = (current != null && matches(current)) ? current : null;
    final readChaptersList = offline.readChapters ?? <Chapter>[];
    final savedMatch = readChaptersList.firstWhereOrNull(matches);
    final candidate = currentMatch ?? savedMatch ?? chapter;

    final totalPages = candidate.totalPages ?? 0;
    final currentPage = candidate.pageNumber ?? 0;
    if (totalPages > 0 && currentPage > 0) {
      return (currentPage / totalPages).clamp(0.0, 1.0);
    }

    final maxOffset = candidate.maxOffset ?? 0.0;
    final currentOffset = candidate.currentOffset ?? 0.0;
    if (maxOffset > 0 && currentOffset > 0) {
      return (currentOffset / maxOffset).clamp(0.0, 1.0);
    }

    if (savedMatch != null) return 1.0;
    return 0.0;
  }

  Future<void> checkIfInCustomList() async {
    final type = initialMedia.mediaType;
    final idStr = media.value.id.toString();
    final lists = await offlineStorage.getCustomListsFromType(type);
    isInCustomList.value =
        lists.any((list) => list.mediaIds?.contains(idStr) ?? false);
  }
}
