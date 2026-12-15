import 'dart:async';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/source/cloudflare_challenge.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comment_preloader.dart';
import 'package:anymex/screens/novel/reader/novel_reader.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/cloudflare_webview.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';

/// Control-flow marker: the fallback chain must stop at the current
/// extension because it hit a Cloudflare challenge that was not (or
/// could no longer be) bypassed, or because that extension is known
/// to have the title and its post-bypass retry came back empty.
class _StopFallbackForCloudflare implements Exception {
  const _StopFallbackForCloudflare();
}

class NovelDetailsController extends GetxController {
  final Source? initialSource;
  final Media initialMedia;

  NovelDetailsController({
    required this.initialSource,
    required this.initialMedia,
  });

  late final SourceController sourceController;

  Rx<Media> media = Rx(Media(
      serviceType: ServicesType.extensions, mediaType: ItemType.novel));
  Rx<OfflineMedia?> offlineMedia = Rx(OfflineMedia());
  RxList<Chapter> chapters = RxList<Chapter>([]);
  Rx<bool> isLoading = Rx(true);
  RxBool isChaptersLoading = false.obs;
  Rxn<Source> activeSource = Rxn<Source>();
  RxBool isSyncing = false.obs;
  RxString searchedTitle = ''.obs;

  Media? _cachedSourceMedia;

  bool get hasInitialSource => initialSource != null;

  final offlineStorage = Get.find<OfflineStorageController>();

  @override
  void onInit() {
    super.onInit();
    initialMedia.mediaType = ItemType.novel;
    sourceController = Get.find<SourceController>();
    activeSource.value = initialSource ??
        sourceController.activeNovelSource.value ??
        (sourceController.installedNovelExtensions.isNotEmpty
            ? sourceController.installedNovelExtensions.first
            : null);

    media.value = Media(
      id: initialMedia.id,
      idMal: initialMedia.idMal,
      title: initialMedia.title,
      romajiTitle: initialMedia.romajiTitle,
      description: initialMedia.description,
      poster: initialMedia.poster,
      cover: initialMedia.cover,
      rating: initialMedia.rating,
      status: initialMedia.status,
      format: initialMedia.format,
      genres: initialMedia.genres,
      studios: initialMedia.studios,
      aired: initialMedia.aired,
      totalChapters: initialMedia.totalChapters,
      mediaType: ItemType.novel,
      serviceType: initialMedia.serviceType,
      recommendations: initialMedia.recommendations,
      season: activeSource.value?.name ?? '',
    );

    getOfflineMedia();
    if (initialMedia.serviceType == ServicesType.extensions) {
      _fetchInitialWithFallback();
    } else if (initialMedia.serviceType != ServicesType.offline &&
        activeSource.value != null) {
      switchSource(activeSource.value!);
    } else {
      _fetchChaptersOnly(url: initialMedia.id);
    }
    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateMediaPresence(media: media.value);
    }
  }

  @override
  void onClose() {
    if (Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateBrowsingPresence();
    }
    super.onClose();
  }

  void getOfflineMedia() async {
    offlineMedia.value = offlineStorage.getNovelById(initialMedia.id);
  }

  Future<Media> _fetchMediaFromSource(Source source, String url) async {
    final data = await source.methods
        .getDetail(XMedia(url: url))
        .timeout(const Duration(seconds: 30));
    final fetched = Media.fromDManga(data, ItemType.novel);
    if (fetched.id.isEmpty || fetched.id == '0') {
      fetched.id = url;
    }
    fetched.mediaType = ItemType.novel;
    fetched.season = source.name ?? '';
    if (fetched.title.isEmpty ||
        fetched.title == '?' ||
        fetched.title == 'Unknown Title') {
      fetched.title = initialMedia.title;
    }
    if (fetched.romajiTitle.isEmpty ||
        fetched.romajiTitle == '?' ||
        fetched.romajiTitle == 'Unknown Title') {
      fetched.romajiTitle = initialMedia.romajiTitle.isNotEmpty
          ? initialMedia.romajiTitle
          : initialMedia.title;
    }
    if (fetched.poster.isEmpty) {
      fetched.poster = initialMedia.poster;
    }
    return fetched;
  }

  void _applyFetchedChapters(Media fetched) {
    chapters.value = fetched.altMediaContent ?? [];
    _cachedSourceMedia = fetched;
    media.value = fetched;
    CommentPreloader.to.preloadComments(media.value);
  }

  /// Pauses the fallback chain and opens the Cloudflare bypass prompt
  /// for [source]. Returns true only when the user completed the
  /// challenge; the caller then starts the chain again at that source.
  /// The interceptor's recorded hit is consumed either way so it
  /// cannot re-trigger for the next candidate.
  Future<bool> _pauseForCloudflare(Source source, {String? fallbackUrl}) async {
    searchedTitle.value =
        Get.context!.l10n.cloudflareChallengeOnSource(source.name ?? '');
    final completed = await promptCloudflareBypass(
      baseUrl: source.baseUrl,
      fallbackUrl: fallbackUrl,
    );
    CloudflareChallengeStore.instance.clear();
    return completed;
  }

  /// Tries one fallback candidate: its own URL when [ownUrl] is given,
  /// otherwise a title search ([urlFallback] is used when that search
  /// finds nothing). Returns the fetched media (chapters may be empty)
  /// or null when the caller should simply move to the next candidate.
  ///
  /// A Cloudflare block on search or detail pauses the chain for the
  /// bypass prompt (once per candidate); after a completed bypass the
  /// same candidate is tried again. Dismissing the prompt, being
  /// blocked again after it, or an empty retry from an extension known
  /// to have the title throws [_StopFallbackForCloudflare] so the chain
  /// stops at this extension instead of falling back further.
  Future<({Media fetched, String? matchTitle})?>
      _fetchCandidateWithCloudflarePause(
    Source candidate, {
    String? ownUrl,
    String? urlFallback,
    required bool requireConfirmedSearch,
  }) async {
    var prompted = false;
    var attemptStart = DateTime.now();
    String? lastUrl = ownUrl ?? urlFallback;
    while (true) {
      XMedia? match;
      try {
        final String? url;
        if (ownUrl != null) {
          url = ownUrl;
        } else {
          searchedTitle.value =
              'Searching on ${candidate.name ?? ''}: ${initialMedia.title}';
          match = await _searchBestMatch(
            candidate,
            initialMedia.title,
            requireConfirmed: requireConfirmedSearch,
          );
          url = match?.url ?? urlFallback;
        }
        if (url != null && url.isNotEmpty) lastUrl = url;
        if (url == null || url.isEmpty) return null;

        final fetched = await _fetchMediaFromSource(candidate, url);
        final hasTitle = ownUrl != null || match != null;
        if (prompted &&
            hasTitle &&
            (fetched.altMediaContent ?? []).isEmpty) {
          throw const _StopFallbackForCloudflare();
        }
        return (fetched: fetched, matchTitle: match?.title);
      } catch (e) {
        if (e is _StopFallbackForCloudflare) rethrow;
        if (isCloudflareBlockedAttempt(e, attemptStart: attemptStart)) {
          if (prompted) throw const _StopFallbackForCloudflare();
          prompted = true;
          final completed =
              await _pauseForCloudflare(candidate, fallbackUrl: lastUrl);
          if (!completed) throw const _StopFallbackForCloudflare();
          attemptStart = DateTime.now();
          continue; // start the chain again at this extension
        }
        return null;
      }
    }
  }

  Future<void> _fetchChaptersOnly({required String url}) async {
    final source = activeSource.value;
    if (source == null) {
      isLoading.value = false;
      isChaptersLoading.value = false;
      return;
    }
    try {
      _applyFetchedChapters(await _fetchMediaFromSource(source, url));
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToFetchChapters);
    } finally {
      isLoading.value = false;
      isChaptersLoading.value = false;
    }
  }

  /// Initial load with auto-fallback: try the active extension with the
  /// novel's own URL first; if that fails or has no chapters, search the
  /// title on each next installed novel extension until one returns
  /// chapters, then stop.
  Future<void> _fetchInitialWithFallback() async {
    final preferred = activeSource.value;
    if (preferred == null) {
      isLoading.value = false;
      isChaptersLoading.value = false;
      return;
    }

    final candidates = sourceController.getSourceFallbackCandidates(
      ItemType.novel,
      preferred: preferred,
    );

    var stoppedForCloudflare = false;
    try {
      for (final candidate in candidates) {
        // Show the extension currently being tried (locally only; the
        // global active source is persisted on a winner below) so the
        // selector animates as the fallback moves between extensions.
        activeSource.value = candidate;
        try {
          final result = await _fetchCandidateWithCloudflarePause(
            candidate,
            ownUrl: identical(candidate, preferred) ? initialMedia.id : null,
            requireConfirmedSearch: true,
          );
          if (result == null ||
              (result.fetched.altMediaContent ?? []).isEmpty) {
            continue;
          }

          activeSource.value = candidate;
          sourceController.activeNovelSource.value = candidate;
          searchedTitle.value = 'Found: ${result.fetched.title}';
          _applyFetchedChapters(result.fetched);
          return;
        } on _StopFallbackForCloudflare {
          // Chain stopped at the Cloudflare-blocked extension: keep it
          // selected so its bypass button / a manual retry can resume.
          stoppedForCloudflare = true;
          activeSource.value = candidate;
          searchedTitle.value = Get.context!.l10n
              .cloudflareChallengeOnSource(candidate.name ?? '');
          break;
        }
      }
      if (!stoppedForCloudflare) {
        // Nothing worked: restore the preferred extension locally.
        activeSource.value = preferred;
      }
      errorSnackBar(Get.context!.l10n.failedToFetchChapters);
    } finally {
      isLoading.value = false;
      isChaptersLoading.value = false;
    }
  }

  Future<XMedia?> _searchBestMatch(
    Source source,
    String query, {
    bool requireConfirmed = false,
  }) async {
    final searchStart = DateTime.now();
    try {
      final results = (await source.methods
              .search(query, 1, [])
              .timeout(const Duration(seconds: 20)))
          .list;
      if (results.isEmpty) return null;
      final valid = results.whereType<XMedia>().toList();
      if (valid.isEmpty) return null;
      final lQuery = query.toLowerCase().trim();
      final exact = valid.firstWhereOrNull(
          (m) => (m.title ?? '').toLowerCase().trim() == lQuery);
      if (exact != null) return exact;
      final contains = valid.firstWhereOrNull((m) {
        final t = (m.title ?? '').toLowerCase().trim();
        return t.contains(lQuery) || lQuery.contains(t);
      });
      if (contains != null) return contains;
      // Auto-fallback candidates must actually match; only the user's
      // explicitly picked source may fall back to its first result.
      return requireConfirmed ? null : valid.first;
    } catch (e) {
      // A Cloudflare block must not be swallowed as "no match": the
      // fallback chain stops at this extension and prompts the bypass.
      if (isCloudflareBlockedAttempt(e, attemptStart: searchStart)) {
        throw CloudflareChallengeException(
          url: CloudflareChallengeStore.instance.lastUrl,
          cause: e,
        );
      }
      return null;
    }
  }

  Future<void> switchSource(Source newSource) async {
    chapters.clear();
    _cachedSourceMedia = null;
    searchedTitle.value = '';
    isChaptersLoading.value = true;

    // Try the picked extension first (preserving the old behaviour of
    // falling back to the novel's own URL on it), then automatically move
    // to the next installed novel extensions until one returns chapters.
    final candidates = sourceController.getSourceFallbackCandidates(
      ItemType.novel,
      preferred: newSource,
    );

    try {
      var isFirst = true;
      var stoppedForCloudflare = false;
      for (final candidate in candidates) {
        final first = isFirst;
        isFirst = false;
        // Show the extension currently being tried (see
        // [_fetchInitialWithFallback]).
        activeSource.value = candidate;
        try {
          final result = await _fetchCandidateWithCloudflarePause(
            candidate,
            requireConfirmedSearch: !first,
            urlFallback: first ? initialMedia.id : null,
          );
          if (result == null ||
              (result.fetched.altMediaContent ?? []).isEmpty) {
            continue;
          }

          activeSource.value = candidate;
          sourceController.activeNovelSource.value = candidate;
          searchedTitle.value =
              'Found: ${result.matchTitle ?? result.fetched.title}';
          _applyFetchedChapters(result.fetched);
          return;
        } on _StopFallbackForCloudflare {
          // Chain stopped at the Cloudflare-blocked extension: keep it
          // selected (below) so its bypass button can resume the load.
          stoppedForCloudflare = true;
          activeSource.value = candidate;
          sourceController.activeNovelSource.value = candidate;
          searchedTitle.value = Get.context!.l10n
              .cloudflareChallengeOnSource(candidate.name ?? '');
          break;
        }
      }

      if (!stoppedForCloudflare) {
        activeSource.value = newSource;
        sourceController.activeNovelSource.value = newSource;
      }
      errorSnackBar(Get.context!.l10n.failedToFetchChapters);
    } finally {
      isLoading.value = false;
      isChaptersLoading.value = false;
    }
  }

  Future<void> getDetailsFromSource(Media selectedMedia) async {
    isChaptersLoading.value = true;
    final source = activeSource.value;
    if (source == null) {
      isChaptersLoading.value = false;
      return;
    }
    try {
      final data =
          await source.methods.getDetail(XMedia(url: selectedMedia.id));
      final fetched = Media.fromDManga(data, ItemType.novel);
      chapters.value = fetched.altMediaContent ?? [];
      searchedTitle.value = 'Found: ${selectedMedia.title}';
      fetched.title = initialMedia.title;
      fetched.poster = initialMedia.poster;
      fetched.season = source.name ?? '';
      _cachedSourceMedia = fetched;
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToFetchChapters);
    } finally {
      isChaptersLoading.value = false;
    }
  }

  // Replaces media metadata with source data.
  // Reuses cache — never re-fetches if chapters are already loaded.
  Future<void> syncDetails() async {
    if (!hasInitialSource) return;
    if (_cachedSourceMedia != null && chapters.isNotEmpty) {
      media.value = _cachedSourceMedia!;
      CommentPreloader.to.preloadComments(media.value);
      return;
    }
    isSyncing.value = true;
    try {
      await _fetchChaptersOnly(url: initialMedia.id);
      if (_cachedSourceMedia != null) {
        media.value = _cachedSourceMedia!;
        CommentPreloader.to.preloadComments(media.value);
      }
    } catch (e) {
      errorSnackBar(Get.context!.l10n.syncFailed);
    } finally {
      isSyncing.value = false;
    }
  }

  void goToReader(
    Chapter chapter, {
    List<Chapter>? filteredChapters,
  }) {
    final source = activeSource.value;
    if (source == null) {
      errorSnackBar(Get.context!.l10n.noSourceSelected);
      return;
    }
    final chaps = filteredChapters ?? chapters;
    navigate(() => NovelReader(
          chapter: chapter,
          media: media.value..title = initialMedia.title,
          chapters: chaps,
          source: source,
        ));
  }
}
