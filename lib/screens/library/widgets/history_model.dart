import 'dart:async';
import 'dart:math';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/screens/anime/widgets/track_dialog.dart' as anime_track;
import 'package:anymex/screens/manga/widgets/track_dialog.dart' as manga_track;
import 'package:anymex/database/isar_models/video.dart' as local_video;
import 'package:anymex/screens/anime/watch/watch_view.dart';
import 'package:anymex/screens/manga/reading_page.dart';
import 'package:anymex/screens/novel/reader/novel_reader.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/m3u8_parser.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';

typedef _LogFn = void Function(String message);

class HistoryModel {
  OfflineMedia? media;
  String? title;
  String cover;
  String poster;
  String? sourceName;
  String? formattedEpisodeTitle;
  num? progress;
  num? totalProgress;
  String? progressTitle;
  bool? isManga;
  double? calculatedProgress;
  VoidCallback? onTap;
  VoidCallback? onCoverTap;
  String? progressText;
  String? date;

  HistoryModel(
      {this.media,
      this.title,
      required this.cover,
      required this.poster,
      this.formattedEpisodeTitle,
      this.sourceName,
      this.progress,
      this.totalProgress,
      this.progressTitle,
      this.isManga,
      this.calculatedProgress,
      this.onTap,
      this.onCoverTap,
      this.progressText,
      this.date});

  factory HistoryModel.fromOfflineMedia(OfflineMedia media, ItemType type) {
    final onTap = _buildHistoryTapHandler(media, type);
    final onCoverTap = _buildHistoryCoverTapHandler(media, type);

    final isManga = !type.isAnime;
    return HistoryModel(
        media: media,
        title: media.name,
        cover: media.currentEpisode?.thumbnail ?? media.cover ?? media.poster!,
        poster: media.poster!,
        formattedEpisodeTitle: formatEpChapTitle(
            isManga
                ? media.currentChapter?.number
                : media.currentEpisode?.number,
            isManga),
        sourceName: isManga
            ? media.currentChapter?.sourceName
            : media.currentEpisode?.source,
        progress: isManga
            ? media.currentChapter?.pageNumber
            : media.currentEpisode?.timeStampInMilliseconds,
        totalProgress: isManga
            ? media.currentChapter?.totalPages
            : media.currentEpisode?.durationInMilliseconds,
        progressTitle:
            isManga ? media.currentChapter?.title : media.currentEpisode?.title,
        isManga: isManga,
        calculatedProgress: isManga
            ? calculateProgress(media.currentChapter?.pageNumber,
                media.currentChapter?.totalPages)
            : calculateProgress(
                media.currentEpisode?.timeStampInMilliseconds,
                media.currentEpisode?.durationInMilliseconds,
              ),
        onTap: onTap,
        onCoverTap: onCoverTap,
        date: formattedDate(isManga
            ? media.currentChapter?.lastReadTime ?? 0
            : media.currentEpisode?.lastWatchedTime ?? 0),
        progressText: formatProgressText(media, isManga));
  }
  @override
  String toString() {
    return '''
HistoryModel(
  title: $title,
  cover: $cover,
  poster: $poster,
  sourceName: $sourceName,
  formattedEpisodeTitle: $formattedEpisodeTitle,
  progress: $progress,
  totalProgress: $totalProgress,
  progressTitle: $progressTitle,
  isManga: $isManga,
  calculatedProgress: $calculatedProgress,
  progressText: $progressText,
  date: $date
)
  ''';
  }
}

VoidCallback _buildHistoryCoverTapHandler(OfflineMedia media, ItemType type) {
  return () {
    final tag = '${media.id}_history_${DateTime.now().millisecondsSinceEpoch}';
    final mediaModel = Media.fromOfflineMedia(media, type);
    if (type.isAnime) {
      navigateWithAnimation(() =>
          AnimeDetailsPage(media: mediaModel, tag: tag, isLibraryEntry: true));
    } else if (type.isManga) {
      navigateWithAnimation(() =>
          MangaDetailsPage(media: mediaModel, tag: tag, isLibraryEntry: true));
    } else {
      final sourceName = media.season ?? '';
      final source = sourceName.isNotEmpty
          ? sourceController.getNovelExtensionByName(sourceName)
          : null;
      navigateWithAnimation(() => NovelDetailsPage(
            source: source,
            media: mediaModel,
            tag: tag,
            isLibraryEntry: true,
          ));
    }
  };
}

VoidCallback _buildHistoryTapHandler(OfflineMedia media, ItemType type) {
  return () async {
    await _handleHistoryTap(media, type);
  };
}

Future<void> _handleHistoryTap(OfflineMedia media, ItemType type) async {
  switch (type) {
    case ItemType.anime:
      await _handleAnimeTap(media);
      return;
    case ItemType.manga:
      await _handleMangaTap(media);
      return;
    case ItemType.novel:
      await _handleNovelTap(media);
      return;
  }
}

Future<void> _handleMangaTap(OfflineMedia media) async {
  final chapter = media.currentChapter;
  if (chapter == null) {
    snackBar(
      Get.context!.l10n.errorMissingRequiredMediaItSeems,
      maxLines: 3,
    );
    return;
  }

  final sourceName = chapter.sourceName;
  final isLocal =
      LocalLibraryPaths.isLocalMediaId(media.mediaId) || sourceName == 'local';
  if (!isLocal && (sourceName == null || sourceName.isEmpty)) {
    snackBar(Get.context!.l10n.cantPlaySinceUserClosedThe);
    return;
  }

  final source = isLocal
      ? null
      : Get.find<SourceController>().getMangaExtensionByName(sourceName!);
  if (!isLocal && source == null) {
    snackBar(Get.context!.l10n.installFirstThenClick(sourceName.toString()));
    return;
  }

  var chapters = media.chapters ?? [];
  if (!isLocal && chapters.length <= 1 && source != null) {
    Get.dialog(
      const Center(child: AnymeXProgressIndicator()),
      barrierDismissible: false,
    );
    try {
      final mediaModel = convertOfflineToMedia(media);
      final details = await source.methods
          .getDetail(XMedia.withUrl(mediaModel.id.toString()));
      if (details.episodes != null && details.episodes!.isNotEmpty) {
        chapters = XEpisodeToChapter(
          details.episodes!.reversed.toList(),
          details.title ?? media.name ?? '',
        );
      }
    } catch (e) {
      Logger.i("Error fetching chapters: $e");
    } finally {
      if (Get.isDialogOpen == true) {
        Get.back();
      }
    }
  }

  final mediaModel = convertOfflineToMedia(media);
  final shouldTrack = await TrackBindingController.resolveShouldTrack(
    media: mediaModel,
    context: Get.context,
    requireOnlineAuth: false,
    askDialog: (ctx, id) => manga_track.showTrackingDialog(ctx, dbId: id),
  );

  if (shouldTrack == null) return;

  navigate(() => ReadingPage(
        anilistData: mediaModel,
        chapterList: chapters,
        currentChapter: chapter,
        shouldTrack: shouldTrack,
      ));
}

Future<void> _handleNovelTap(OfflineMedia media) async {
  final chapter = media.currentChapter;
  if (chapter == null || media.chapters == null) {
    snackBar(
      Get.context!.l10n.errorMissingRequiredMediaItSeems,
      maxLines: 3,
    );
    return;
  }

  final sourceName = chapter.sourceName;
  final isLocal =
      LocalLibraryPaths.isLocalMediaId(media.mediaId) || sourceName == 'local';
  if (!isLocal && (sourceName == null || sourceName.isEmpty)) {
    snackBar(Get.context!.l10n.cantReadSinceUserClosedThe);
    return;
  }

  final source = isLocal
      ? null
      : Get.find<SourceController>().getNovelExtensionByName(sourceName!);
  if (!isLocal && source == null) {
    snackBar(Get.context!.l10n.installFirstThenClick(sourceName.toString()));
    return;
  }

  navigate(() => NovelReader(
        chapter: chapter,
        chapters: media.chapters ?? [],
        media: convertOfflineToMedia(media),
        source: source,
      ));
}

Future<void> _handleAnimeTap(OfflineMedia media) async {
  final currentEpisode = media.currentEpisode;
  final episodeList = media.episodes;
  if (currentEpisode == null ||
      currentEpisode.currentTrack == null ||
      episodeList == null) {
    snackBar(
      Get.context!.l10n.errorMissingRequiredMediaItSeemsYou,
      duration: 2000,
      maxLines: 3,
    );
    return;
  }

  final sourceName = currentEpisode.source;
  final isLocal =
      LocalLibraryPaths.isLocalMediaId(media.mediaId) || sourceName == 'local';
  if (!isLocal && (sourceName == null || sourceName.isEmpty)) {
    snackBar(Get.context!.l10n.cantPlaySinceUserClosedThe);
    return;
  }

  if (isLocal) {
    final mediaModel = convertOfflineToMedia(media);
    final shouldTrack = await TrackBindingController.resolveShouldTrack(
      media: mediaModel,
      requireOnlineAuth: false,
    );
    final tracks = currentEpisode.videoTracks?.isNotEmpty == true
        ? currentEpisode.videoTracks!
        : [currentEpisode.currentTrack!];
    navigate(() => WatchScreen(
          episodeSrc: currentEpisode.currentTrack!,
          episodeList: episodeList,
          anilistData: mediaModel,
          currentEpisode: currentEpisode,
          episodeTracks: tracks,
          shouldTrack: shouldTrack ?? false,
        ));
    return;
  }

  final source = Get.find<SourceController>().getExtensionByValue(sourceName!);
  if (source == null) {
    snackBar(Get.context!.l10n.installFirstThenClick(sourceName.toString()));
    return;
  }

  final logSession = _LoaderLogSession();
  logSession.show();
  logSession.log("Preparing playback...");
  logSession.log("Checking saved stream URL...");
  try {
    final playbackData = await _resolveAnimePlaybackData(
        media: media, source: source, log: logSession.log, session: logSession);
    if (playbackData == null) {
      if (logSession.isCancelled) return;
      logSession.log("Playback preparation failed.");
      return;
    }

    if (logSession.isCancelled) return;
    logSession.log("Playback is ready.");
    logSession.close();

    final mediaModel = convertOfflineToMedia(media);
    final shouldTrack = await TrackBindingController.resolveShouldTrack(
      media: mediaModel,
      context: Get.context,
      requireOnlineAuth: false,
      askDialog: (ctx, id) => anime_track.showTrackingDialog(ctx, dbId: id),
    );

    if (shouldTrack == null) {
      playbackData.activeServerStream?.cancel();
      return;
    }

    navigate(() => WatchScreen(
          episodeSrc: playbackData.currentTrack,
          episodeList: episodeList,
          anilistData: mediaModel,
          currentEpisode: currentEpisode,
          episodeTracks: playbackData.tracks,
          shouldTrack: shouldTrack,
          activeServerStream: playbackData.activeServerStream,
        ));
  } catch (e) {
    if (logSession.isCancelled) return;
    Logger.i("Error preparing anime playback: $e");
    logSession.log("Failed to prepare playback.");
    snackBar(Get.context!.l10n.unableToPreparePlaybackRightNow);
  } finally {
    logSession.close();
  }
}

Future<_AnimePlaybackData?> _resolveAnimePlaybackData({
  required OfflineMedia media,
  required Source source,
  required _LogFn log,
  required _LoaderLogSession session,
}) async {
  final currentEpisode = media.currentEpisode!;
  var tracks =
      List<local_video.Video>.from(currentEpisode.videoTracks ?? const []);

  if (session.isCancelled) return null;

  final previousTrack = currentEpisode.currentTrack;
  final preferredStoredTrack = _selectTrack(
    tracks: tracks,
    previousTrack: previousTrack,
  );
  final isStoredLinkValid =
      await _pingVideoUrl(preferredStoredTrack, log: log, session: session);

  if (session.isCancelled) return null;

  ActiveServerStream? activeServerStream;

  if (!isStoredLinkValid) {
    log("Saved link is expired.");
    snackBar(Get.context!.l10n.savedStreamLinkHasExpiredFetching);
    log("Fetching fresh stream URLs from source...");

    final episodeUrl = currentEpisode.link ?? "";
    if (episodeUrl.isEmpty || session.isCancelled) {
      log("Episode URL is missing.");
      snackBar(Get.context!.l10n.linkHasExpiredAndEpisodeUrl);
      return null;
    }

    final scrapeToken =
        'continue_${DateTime.now().millisecondsSinceEpoch}_${currentEpisode.number}_${Random().nextInt(10000)}';
    final sourceEpisode = XEpisode(
      url: episodeUrl,
      episodeNumber: currentEpisode.number,
    );

    final videoStream = source.methods.getVideoListStream(
      sourceEpisode,
      parameters: SourceParams(cancelToken: scrapeToken),
    );

    if (videoStream != null) {
      final liveTracks = <local_video.Video>[].obs;
      final isLoading = true.obs;
      final firstMatchCompleter = Completer<local_video.Video?>();
      final streamDoneCompleter = Completer<void>();

      final sub = videoStream.listen(
        (rawVideo) {
          if (session.isCancelled) return;
          final nextVideo = local_video.Video.fromVideo(rawVideo);
          if ((nextVideo.url ?? '').isEmpty) return;
          final exists = liveTracks.any(
            (v) =>
                v.quality == nextVideo.quality &&
                v.originalUrl == nextVideo.originalUrl,
          );
          if (exists) return;
          liveTracks.add(nextVideo);
          if (liveTracks.length == 1) {
            log("Received first stream option: ${nextVideo.quality ?? 'Auto'}");
          }
          if (!firstMatchCompleter.isCompleted &&
              _matchesPreviousTrack(nextVideo, previousTrack)) {
            firstMatchCompleter.complete(nextVideo);
          }
        },
        onError: (Object err) {
          isLoading.value = false;
          if (!firstMatchCompleter.isCompleted) {
            firstMatchCompleter.complete(null);
          }
          if (!streamDoneCompleter.isCompleted) {
            streamDoneCompleter.complete();
          }
        },
        onDone: () {
          isLoading.value = false;
          if (!firstMatchCompleter.isCompleted) {
            firstMatchCompleter.complete(null);
          }
          if (!streamDoneCompleter.isCompleted) {
            streamDoneCompleter.complete();
          }
        },
      );

      activeServerStream = ActiveServerStream(
        tracks: liveTracks,
        isLoading: isLoading,
        subscription: sub,
        source: source,
        cancelToken: scrapeToken,
      );

      final matched = await firstMatchCompleter.future;
      if (session.isCancelled) {
        activeServerStream.cancel();
        return null;
      }

      if (matched == null) {
        await streamDoneCompleter.future;
      }

      if (liveTracks.isEmpty || session.isCancelled) {
        activeServerStream.cancel();
        log("Source returned no stream URLs.");
        snackBar(Get.context!.l10n.linkHasExpiredAndNoAlternative);
        return null;
      }

      tracks = liveTracks.toList();
      if (!isLoading.value) {
        activeServerStream = null;
      }
      log("Received ${tracks.length} stream option(s).");
    } else {
      final refreshedVideos = await source.methods.getVideoList(
        sourceEpisode,
        parameters: SourceParams(cancelToken: scrapeToken),
      );

      if (session.isCancelled) return null;

      if (refreshedVideos.isEmpty) {
        log("Source returned no stream URLs.");
        snackBar(Get.context!.l10n.linkHasExpiredAndNoAlternative);
        return null;
      }

      log("Received ${refreshedVideos.length} stream option(s).");
      tracks = refreshedVideos
          .map(local_video.Video.fromVideo)
          .where((video) => (video.url ?? '').isNotEmpty)
          .toList();
      if (tracks.isEmpty || session.isCancelled) {
        log("No playable URL in returned streams.");
        snackBar(Get.context!.l10n.noPlayableStreamWasReturnedBy);
        return null;
      }
    }
  } else {
    log("Saved stream URL is valid.");
  }

  if (session.isCancelled) {
    activeServerStream?.cancel();
    return null;
  }

  log("Choosing best quality/track...");
  final selectedTrack = _selectTrack(
    tracks: tracks,
    previousTrack: previousTrack,
  );
  if (selectedTrack == null || session.isCancelled) {
    activeServerStream?.cancel();
    log("No playable track selected.");
    snackBar(Get.context!.l10n.noPlayableStreamAvailableForThis);
    return null;
  }

  currentEpisode.videoTracks = tracks;
  currentEpisode.currentTrack = selectedTrack;
  log("Selected stream: ${selectedTrack.quality ?? 'Auto'}");

  return _AnimePlaybackData(
    currentTrack: selectedTrack,
    tracks: tracks,
    activeServerStream: activeServerStream,
  );
}

bool _matchesPreviousTrack(
  local_video.Video candidate,
  local_video.Video? previousTrack,
) {
  if (previousTrack == null) return true;
  if ((candidate.originalUrl ?? '').isNotEmpty &&
      candidate.originalUrl == previousTrack.originalUrl) {
    return true;
  }
  if ((candidate.url ?? '').isNotEmpty && candidate.url == previousTrack.url) {
    return true;
  }
  if ((candidate.quality ?? '').isNotEmpty &&
      candidate.quality == previousTrack.quality) {
    return true;
  }
  return false;
}

local_video.Video? _selectTrack({
  required List<local_video.Video> tracks,
  required local_video.Video? previousTrack,
}) {
  if (tracks.isEmpty) return null;
  if (previousTrack == null) return tracks.first;

  for (final track in tracks) {
    if (track.url == previousTrack.url && (track.url ?? '').isNotEmpty) {
      return track;
    }
  }
  for (final track in tracks) {
    if (track.quality == previousTrack.quality &&
        (track.url ?? '').isNotEmpty) {
      return track;
    }
  }

  return tracks.first;
}

Future<bool> _pingVideoUrl(
  local_video.Video? video, {
  required _LogFn log,
  required _LoaderLogSession session,
}) async {
  final url = video?.url?.trim();
  if (url == null || url.isEmpty || session.isCancelled) {
    log("Saved URL is empty.");
    return false;
  }
  log("Checking URL availability...");

  final uri = Uri.tryParse(url);
  if (uri == null) {
    log("Saved URL format is invalid.");
    return false;
  }

  var headContentType = '';
  try {
    final headResponse = await http
        .head(uri, headers: video?.headers ?? const {})
        .timeout(const Duration(seconds: 8));
    headContentType = headResponse.headers['content-type'] ?? '';

    if (headResponse.statusCode >= 200 && headResponse.statusCode < 400) {
      log("URL responded successfully.");
      final shouldValidateM3u8 =
          _looksLikeM3u8(uri.toString()) || _isM3u8ContentType(headContentType);
      if (!shouldValidateM3u8) {
        return true;
      }

      log("Checking stream playlist...");
      final firstSegmentUri = await _resolveFirstM3u8Segment(
        uri: uri,
        headers: video?.headers,
        log: log,
      );
      if (firstSegmentUri == null) {
        log("Unable to parse playable segment from playlist.");
        return false;
      }
      log("Checking first stream segment...");
      return _pingUri(firstSegmentUri, headers: video?.headers);
    }
  } catch (_) {}

  try {
    log("HEAD check failed. Trying fallback request...");
    final getHeaders = <String, String>{
      ...?video?.headers,
      'Range': 'bytes=0-0',
    };
    final getResponse = await http
        .get(uri, headers: getHeaders)
        .timeout(const Duration(seconds: 8));

    final statusCode = getResponse.statusCode;
    final ok = (statusCode >= 200 && statusCode < 400) || statusCode == 416;
    if (!ok) {
      log("URL is not reachable.");
      return false;
    }

    log("URL reachable via fallback request.");
    final contentType = getResponse.headers['content-type'] ?? headContentType;
    final shouldValidateM3u8 =
        _looksLikeM3u8(uri.toString()) || _isM3u8ContentType(contentType);
    if (!shouldValidateM3u8) {
      return true;
    }

    log("Checking stream playlist...");
    final firstSegmentUri = await _resolveFirstM3u8Segment(
      uri: uri,
      headers: video?.headers,
      cachedBody: getResponse.body,
      log: log,
    );
    if (firstSegmentUri == null) {
      log("Unable to parse playable segment from playlist.");
      return false;
    }
    log("Checking first stream segment...");
    return _pingUri(firstSegmentUri, headers: video?.headers);
  } catch (_) {
    log("URL check failed due to network error.");
    return false;
  }
}

bool _looksLikeM3u8(String url) {
  return url.toLowerCase().contains('.m3u8');
}

bool _isM3u8ContentType(String contentType) {
  final lower = contentType.toLowerCase();
  return lower.contains('application/vnd.apple.mpegurl') ||
      lower.contains('application/x-mpegurl') ||
      lower.contains('audio/mpegurl') ||
      lower.contains('audio/x-mpegurl');
}

Future<Uri?> _resolveFirstM3u8Segment({
  required Uri uri,
  required Map<String, String>? headers,
  required _LogFn log,
  String? cachedBody,
}) async {
  log("Reading playlist...");
  final playlistText =
      cachedBody ?? await _fetchText(uri: uri, headers: headers);
  if (playlistText == null || playlistText.isEmpty) {
    return null;
  }

  final parsed = parseM3u8Playlist(playlistText);
  if (parsed == null) {
    return null;
  }

  if (parsed.firstVariant != null) {
    log("Master playlist found. Opening first variant...");
    final variantUri = uri.resolve(parsed.firstVariant!);
    return _resolveFirstM3u8Segment(
      uri: variantUri,
      headers: headers,
      log: log,
    );
  }

  if (parsed.segments.isEmpty) {
    return null;
  }
  log("First segment found.");
  return uri.resolve(parsed.segments.first);
}

Future<String?> _fetchText({
  required Uri uri,
  required Map<String, String>? headers,
}) async {
  try {
    final response = await http
        .get(uri, headers: headers ?? const {})
        .timeout(const Duration(seconds: 8));
    if (response.statusCode >= 200 && response.statusCode < 400) {
      return response.body;
    }
  } catch (_) {
    return null;
  }
  return null;
}

Future<bool> _pingUri(
  Uri uri, {
  required Map<String, String>? headers,
}) async {
  try {
    final head = await http
        .head(uri, headers: headers ?? const {})
        .timeout(const Duration(seconds: 8));
    if (head.statusCode >= 200 && head.statusCode < 400) {
      return true;
    }
  } catch (_) {}

  try {
    final getHeaders = <String, String>{
      ...?headers,
      'Range': 'bytes=0-0',
    };
    final get = await http
        .get(uri, headers: getHeaders)
        .timeout(const Duration(seconds: 8));
    return (get.statusCode >= 200 && get.statusCode < 400) ||
        get.statusCode == 416;
  } catch (_) {
    return false;
  }
}

class _AnimePlaybackData {
  final local_video.Video currentTrack;
  final List<local_video.Video> tracks;
  final ActiveServerStream? activeServerStream;

  const _AnimePlaybackData({
    required this.currentTrack,
    required this.tracks,
    this.activeServerStream,
  });
}

class _LoaderLogSession {
  final RxList<String> _logs = <String>[].obs;
  var _isClosed = false;
  var isCancelled = false;

  void show() {
    final ctx = Get.context;
    if (ctx == null) return;
    Get.dialog(
      PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop && !_isClosed) {
            isCancelled = true;
            _isClosed = true;
          }
        },
        child: AnymeXDialog(
          title: ctx.l10n.preparingStream,
          showCancelButton: false,
          confirmText: ctx.l10n.cancel,
          autoDismiss: false,
          onConfirm: cancel,
          contentWidget: Builder(
            builder: (dialogCtx) {
              final colors = dialogCtx.colors;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 14),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: AnymeXProgressIndicator(),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer.opaque(0.55, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.outlineVariant.opaque(0.18, iReallyMeanIt: true),
                          width: 0.8,
                        ),
                      ),
                      child: Obx(
                        () => ListView.separated(
                          shrinkWrap: true,
                          itemCount: _logs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final isLatest = index == _logs.length - 1;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    isLatest
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.check_circle_rounded,
                                    size: 14,
                                    color: isLatest
                                        ? colors.primary
                                        : colors.primary
                                            .opaque(0.55, iReallyMeanIt: true),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: AnymeXText(
                                    _logs[index],
                                    size: 13,
                                    variant: isLatest
                                        ? TextVariant.semiBold
                                        : TextVariant.regular,
                                    color: isLatest
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      barrierDismissible: true,
    );
  }

  void log(String message) {
    if (_isClosed || isCancelled) return;
    _logs.add(message);
  }

  void cancel() {
    if (isCancelled) return;
    isCancelled = true;
    close();
  }

  void close() {
    if (_isClosed) return;
    _isClosed = true;
    if (Get.isDialogOpen == true) {
      Get.back();
    }
  }
}

double calculateProgress(int? min, int? max) {
  if (min == null || max == null) {
    return 0.0;
  }

  return (min / max).clamp(0.0, 1.0);
}

String formatEpChapTitle(dynamic title, bool isManga) {
  final newTitle = title?.toString() ?? '??';
  return isManga ? 'Chapter $newTitle' : 'Episode $newTitle';
}

String formattedDate(int milliseconds) {
  return formatTimeAgo(milliseconds);
}

String formatProgressText(OfflineMedia data, bool isManga) {
  if (isManga) {
    return Get.context!.l10n.pageCurrentOfTotalUpper(
        (data.currentChapter?.pageNumber ?? '0').toString(),
        (data.currentChapter?.totalPages ?? '??').toString());
  } else {
    if (data.currentEpisode?.durationInMilliseconds == null ||
        data.currentEpisode?.timeStampInMilliseconds == null) {
      return '--:--';
    }

    final duration = data.currentEpisode!.durationInMilliseconds ?? 0;
    final timestamp = data.currentEpisode!.timeStampInMilliseconds ?? 0;
    final timeLeft = Duration(milliseconds: duration - timestamp);

    String twoDigits(int n) => n.toString().padLeft(2, '0');

    final minutes = twoDigits(timeLeft.inMinutes.remainder(60));
    final seconds = twoDigits(timeLeft.inSeconds.remainder(60));
    final hours = (timeLeft.inHours);

    if (hours > 0) {
      return Get.context!.l10n
          .hmsLeft(twoDigits(hours), minutes, seconds);
    }
    return Get.context!.l10n.msLeft(minutes, seconds);
  }
}
