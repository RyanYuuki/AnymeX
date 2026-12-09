import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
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
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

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
          .getDetail(DMedia.withUrl(mediaModel.id.toString()));
      if (details.episodes != null && details.episodes!.isNotEmpty) {
        chapters = DEpisodeToChapter(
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

    if (shouldTrack == null) return;

    navigate(() => WatchScreen(
          episodeSrc: playbackData.currentTrack,
          episodeList: episodeList,
          anilistData: mediaModel,
          currentEpisode: currentEpisode,
          episodeTracks: playbackData.tracks,
          shouldTrack: shouldTrack,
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

  final firstStoredTrack = tracks.isNotEmpty ? tracks.first : null;
  final isStoredLinkValid = await _pingVideoUrl(firstStoredTrack, log: log, session: session);

  if (session.isCancelled) return null;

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

    final refreshedVideos = await source.methods.getVideoList(
      DEpisode(
        url: episodeUrl,
        episodeNumber: currentEpisode.number,
      ),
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
  } else {
    log("Saved stream URL is valid.");
  }

  if (session.isCancelled) return null;

  log("Choosing best quality/track...");
  final selectedTrack = _selectTrack(
    tracks: tracks,
    previousTrack: currentEpisode.currentTrack,
  );
  if (selectedTrack == null || session.isCancelled) {
    log("No playable track selected.");
    snackBar(Get.context!.l10n.noPlayableStreamAvailableForThis);
    return null;
  }

  currentEpisode.videoTracks = tracks;
  currentEpisode.currentTrack = selectedTrack;
  log("Selected stream: ${selectedTrack.quality ?? 'Auto'}");

  return _AnimePlaybackData(currentTrack: selectedTrack, tracks: tracks);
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

  const _AnimePlaybackData({
    required this.currentTrack,
    required this.tracks,
  });
}

class _LoaderLogSession {
  final RxList<String> _logs = <String>[].obs;
  var _isClosed = false;
  var isCancelled = false;

  void show() {
    Get.dialog(
      WillPopScope(
        onWillPop: () async {
          cancel();
          return true;
        },
        child: Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 360),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AnymeXProgressIndicator(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AnymeXText(
                        Get.context!.l10n.preparingStream,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        cancel();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Obx(
                    () => ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (_, index) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: AnymeXText(
                            _logs[index],
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        cancel();
                      },
                      child: AnymeXText(Get.context!.l10n.cancel),
                    ),
                  ],
                ),
              ],
            ),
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
