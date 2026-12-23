import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/downloads/services/download_paths.dart';
import 'package:get/get.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/database/isar_models/track.dart' as t;
import 'package:anymex/database/isar_models/video.dart' as hive;

enum DownloadStatus {
  queued,
  downloading,
  completed,
  failed,
  cancelled,
  paused,
  fetchingServer,
  awaitingServerSelection,
}

enum VideoLinkType { direct, hls, unknown }

VideoLinkType detectLinkType(String url) {
  final lower = url.toLowerCase().split('?').first;
  if (lower.contains('.m3u8') ||
      lower.contains('/m3u8') ||
      lower.contains('playlist.m3u')) {
    return VideoLinkType.hls;
  }
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.avi') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov')) {
    return VideoLinkType.direct;
  }
  return VideoLinkType.unknown;
}

class ActiveDownloadTask {
  String taskId;
  String mediaTitle;
  String extensionName;
  Episode episode;
  String videoUrl;
  String videoQuality;
  Map<String, String>? videoHeaders;
  VideoLinkType linkType;
  DownloadStatus status;
  double progress;
  String? filePath;
  String? errorMessage;
  List<t.Track>? subtitles;
  List<t.Track>? audios;
  List<hive.Video>? availableServers;
  OfflineMedia? media;

  ActiveDownloadTask({
    required this.taskId,
    required this.mediaTitle,
    required this.extensionName,
    required this.episode,
    required this.videoUrl,
    required this.videoQuality,
    this.videoHeaders,
    required this.linkType,
    this.status = DownloadStatus.queued,
    this.progress = 0.0,
    this.filePath,
    this.errorMessage,
    this.subtitles,
    this.audios,
    this.availableServers,
    this.media,
  });

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'mediaTitle': mediaTitle,
        'extensionName': extensionName,
        'episode': episode.toJson(),
        'videoUrl': videoUrl,
        'videoQuality': videoQuality,
        'videoHeaders': videoHeaders,
        'linkType': linkType.index,
        'status': status.index,
        'progress': progress,
        'filePath': filePath,
        'errorMessage': errorMessage,
        'subtitles': subtitles?.map((t) => t.toJson()).toList(),
        if (audios != null) 'audios': audios!.map((t) => t.toJson()).toList(),
        if (media != null) 'media': media!.toJson(),
      };

  factory ActiveDownloadTask.fromJson(Map<String, dynamic> json) =>
      ActiveDownloadTask(
        taskId: json['taskId'] as String? ?? '',
        mediaTitle: json['mediaTitle'] as String? ?? '',
        extensionName: json['extensionName'] as String? ?? '',
        episode: Episode.fromJson(json['episode'] as Map<String, dynamic>),
        videoUrl: json['videoUrl'] as String? ?? '',
        videoQuality: json['videoQuality'] as String? ?? '',
        videoHeaders: (json['videoHeaders'] as Map<dynamic, dynamic>?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())),
        linkType: VideoLinkType.values[json['linkType'] as int? ?? 0],
        status: DownloadStatus.values[json['status'] as int? ?? 0],
        progress: (json['progress'] as num? ?? 0.0).toDouble(),
        filePath: json['filePath'] as String?,
        errorMessage: json['errorMessage'] as String?,
        subtitles: (json['subtitles'] as List<dynamic>?)
            ?.map((e) => t.Track.fromJson(e as Map<String, dynamic>))
            .toList(),
        audios: (json['audios'] as List<dynamic>?)
            ?.map((e) => t.Track.fromJson(e as Map<String, dynamic>))
            .toList(),
        media: json['media'] != null
            ? OfflineMedia.fromJson(json['media'] as Map<String, dynamic>)
            : null,
      );

  String get episodeDisplayId {
    final title = episode.title;
    if (title != null && title.isNotEmpty) {
      return Get.context!.l10n.epDotTitle('${episode.number}', title);
    }
    return 'Episode ${episode.number}';
  }
}

class DownloadedEpisodeMeta {
  final Episode episode;
  final String fileName;
  final int downloadedAt;
  final String filePath;
  final String? quality;
  final List<t.Track>? subtitles;
  final List<t.Track>? audios;

  const DownloadedEpisodeMeta({
    required this.episode,
    required this.fileName,
    required this.downloadedAt,
    required this.filePath,
    this.quality,
    this.subtitles,
    this.audios,
  });

  Map<String, dynamic> toJson({String? rootPath}) => {
        'episode': episode.toJson(),
        'fileName': fileName,
        'downloadedAt': downloadedAt,
        'filePath': rootPath != null
            ? DownloadPaths.toRelativePath(filePath, rootPath)
            : filePath,
        'quality': quality,
        'subtitles': subtitles
            ?.map((sub) => rootPath != null && sub.file != null
                ? t.Track(
                    file: DownloadPaths.toRelativePath(sub.file!, rootPath),
                    label: sub.label,
                  ).toJson()
                : sub.toJson())
            .toList(),
        if (audios != null)
          'audios': audios!
              .map((audio) => rootPath != null && audio.file != null
                  ? t.Track(
                      file: DownloadPaths.toRelativePath(audio.file!, rootPath),
                      label: audio.label,
                    ).toJson()
                  : audio.toJson())
              .toList(),
      };

  factory DownloadedEpisodeMeta.fromJson(
    Map<String, dynamic> json, {
    String? rootPath,
  }) {
    final rawPath = json['filePath'] as String? ?? '';
    final resolvedPath = rootPath != null
        ? DownloadPaths.toAbsolutePath(rawPath, rootPath)
        : rawPath;
    final rawSubs = (json['subtitles'] as List<dynamic>?)
        ?.map((e) => t.Track.fromJson(e as Map<String, dynamic>))
        .toList();
    final resolvedSubs = (rootPath != null && rawSubs != null)
        ? rawSubs
            .map((sub) => sub.file != null && sub.file!.isNotEmpty
                ? t.Track(
                    file: DownloadPaths.toAbsolutePath(sub.file!, rootPath),
                    label: sub.label,
                  )
                : sub)
            .toList()
        : rawSubs;
    final rawAudios = (json['audios'] as List<dynamic>?)
        ?.map((e) => t.Track.fromJson(e as Map<String, dynamic>))
        .toList();
    final resolvedAudios = (rootPath != null && rawAudios != null)
        ? rawAudios
            .map((audio) => audio.file != null && audio.file!.isNotEmpty
                ? t.Track(
                    file: DownloadPaths.toAbsolutePath(audio.file!, rootPath),
                    label: audio.label,
                  )
                : audio)
            .toList()
        : rawAudios;
    return DownloadedEpisodeMeta(
      episode: Episode.fromJson(json['episode'] as Map<String, dynamic>),
      fileName: json['fileName'] as String? ?? '',
      downloadedAt: json['downloadedAt'] as int? ?? 0,
      filePath: resolvedPath,
      quality: json['quality'] as String?,
      subtitles: resolvedSubs,
      audios: resolvedAudios,
    );
  }

  String get number => episode.number;
  String? get title => episode.title;
  String? get thumbnail => episode.thumbnail;
  Map<String, String> get sortMap => episode.sortMap;
  String get displayId {
    final validValues = sortMap.values.where((v) => v.trim().isNotEmpty).toList();
    if (validValues.isNotEmpty) {
      return Get.context!.l10n.epWithValues(number, validValues.join(', '));
    }
    return title ?? 'Episode $number';
  }
}

class DownloadedMediaSummary {
  final String title;
  final String? poster;
  final String extensionName;
  final String folderName;
  final String mediaType;

  const DownloadedMediaSummary({
    required this.title,
    this.poster,
    required this.extensionName,
    required this.folderName,
    this.mediaType = 'Anime',
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'poster': poster,
        'extensionName': extensionName,
        'folderName': folderName,
        'mediaType': mediaType,
      };

  factory DownloadedMediaSummary.fromJson(Map<String, dynamic> json) =>
      DownloadedMediaSummary(
        title: json['title'] as String? ?? '',
        poster: json['poster'] as String?,
        extensionName: json['extensionName'] as String? ?? '',
        folderName: json['folderName'] as String? ?? '',
        mediaType: json['mediaType'] as String? ?? 'Anime',
      );
}

class DownloadedMediaMeta {
  final List<DownloadedEpisodeMeta> episodes;
  final Map<String, int> watchedProgress;
  final OfflineMedia? media;
  final int layoutVersion;

  const DownloadedMediaMeta({
    required this.episodes,
    this.watchedProgress = const {},
    this.media,
    this.layoutVersion = DownloadPaths.currentLayoutVersion,
  });

  Map<String, dynamic> toJson({String? rootPath}) => {
        'layoutVersion': layoutVersion,
        'episodes': episodes.map((e) => e.toJson(rootPath: rootPath)).toList(),
        'watchedProgress': watchedProgress,
        if (media != null) 'media': media!.toJson(),
      };

  factory DownloadedMediaMeta.fromJson(
    Map<String, dynamic> json, {
    String? rootPath,
  }) =>
      DownloadedMediaMeta(
        layoutVersion: (json['layoutVersion'] as num?)?.toInt() ?? 1,
        episodes: (json['episodes'] as List<dynamic>? ?? [])
            .map((e) => DownloadedEpisodeMeta.fromJson(
                  e as Map<String, dynamic>,
                  rootPath: rootPath,
                ))
            .toList(),
        watchedProgress: (json['watchedProgress'] as Map<dynamic, dynamic>?)
                ?.map((k, v) => MapEntry(k.toString(), v as int)) ??
            {},
        media: json['media'] != null
            ? OfflineMedia.fromJson(json['media'] as Map<String, dynamic>)
            : null,
      );
}

class DownloadedChapterMeta {
  final Chapter chapter;
  final String imageDir;
  final int pageCount;
  final int downloadedAt;

  const DownloadedChapterMeta({
    required this.chapter,
    required this.imageDir,
    required this.pageCount,
    required this.downloadedAt,
  });

  Map<String, dynamic> toJson({String? rootPath}) {
    final storedDir = rootPath != null
        ? DownloadPaths.toRelativePath(imageDir, rootPath)
        : imageDir;
    final chapterJson = chapter.toJson();
    if (rootPath != null &&
        chapterJson['localPath'] is String &&
        (chapterJson['localPath'] as String).isNotEmpty) {
      chapterJson['localPath'] = DownloadPaths.toRelativePath(
        chapterJson['localPath'] as String,
        rootPath,
      );
    }
    return {
      'chapter': chapterJson,
      'imageDir': storedDir,
      'pageCount': pageCount,
      'downloadedAt': downloadedAt,
    };
  }

  factory DownloadedChapterMeta.fromJson(
    Map<String, dynamic> json, {
    String? rootPath,
  }) {
    final rawDir = json['imageDir'] as String? ?? '';
    final resolvedDir = rootPath != null
        ? DownloadPaths.toAbsolutePath(rawDir, rootPath)
        : rawDir;
    final chapter = Chapter.fromJson(json['chapter'] as Map<String, dynamic>);
    if (rootPath != null &&
        chapter.localPath != null &&
        chapter.localPath!.isNotEmpty) {
      chapter.localPath =
          DownloadPaths.toAbsolutePath(chapter.localPath!, rootPath);
    }
    return DownloadedChapterMeta(
      chapter: chapter,
      imageDir: resolvedDir,
      pageCount: json['pageCount'] as int? ?? 0,
      downloadedAt: json['downloadedAt'] as int? ?? 0,
    );
  }

  String get displayTitle {
    final num = chapter.number;
    final t = chapter.title;
    if (t != null && t.isNotEmpty) return t;
    if (num != null) return 'Chapter ${num % 1 == 0 ? num.toInt() : num}';
    return 'Chapter';
  }
}

class DownloadedMangaMeta {
  final List<DownloadedChapterMeta> chapters;
  final OfflineMedia? media;
  final int layoutVersion;

  const DownloadedMangaMeta({
    required this.chapters,
    this.media,
    this.layoutVersion = DownloadPaths.currentLayoutVersion,
  });

  Map<String, dynamic> toJson({String? rootPath}) => {
        'layoutVersion': layoutVersion,
        'chapters': chapters.map((c) => c.toJson(rootPath: rootPath)).toList(),
        if (media != null) 'media': media!.toJson(),
      };

  factory DownloadedMangaMeta.fromJson(
    Map<String, dynamic> json, {
    String? rootPath,
  }) =>
      DownloadedMangaMeta(
        layoutVersion: (json['layoutVersion'] as num?)?.toInt() ?? 1,
        chapters: (json['chapters'] as List<dynamic>? ?? [])
            .map((e) => DownloadedChapterMeta.fromJson(
                  e as Map<String, dynamic>,
                  rootPath: rootPath,
                ))
            .toList(),
        media: json['media'] != null
            ? OfflineMedia.fromJson(json['media'] as Map<String, dynamic>)
            : null,
      );
}

enum MangaDownloadStatus {
  queued,
  fetchingPages,
  downloading,
  completed,
  failed,
  cancelled,
  paused,
}

class ActiveMangaDownloadTask {
  String taskId;
  String mediaTitle;
  String extensionName;
  Chapter chapter;
  MangaDownloadStatus status;
  double progress;
  String? errorMessage;
  OfflineMedia? media;

  ActiveMangaDownloadTask({
    required this.taskId,
    required this.mediaTitle,
    required this.extensionName,
    required this.chapter,
    this.status = MangaDownloadStatus.queued,
    this.progress = 0.0,
    this.errorMessage,
    this.media,
  });

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'mediaTitle': mediaTitle,
        'extensionName': extensionName,
        'chapter': chapter.toJson(),
        'status': status.index,
        'progress': progress,
        'errorMessage': errorMessage,
        if (media != null) 'media': media!.toJson(),
      };

  factory ActiveMangaDownloadTask.fromJson(Map<String, dynamic> json) =>
      ActiveMangaDownloadTask(
        taskId: json['taskId'] as String? ?? '',
        mediaTitle: json['mediaTitle'] as String? ?? '',
        extensionName: json['extensionName'] as String? ?? '',
        chapter: Chapter.fromJson(json['chapter'] as Map<String, dynamic>),
        status: MangaDownloadStatus.values[json['status'] as int? ?? 0],
        progress: (json['progress'] as num? ?? 0.0).toDouble(),
        errorMessage: json['errorMessage'] as String?,
        media: json['media'] != null
            ? OfflineMedia.fromJson(json['media'] as Map<String, dynamic>)
            : null,
      );

  String get chapterDisplay {
    final num = chapter.number;
    if (num != null) return 'Ch. ${num % 1 == 0 ? num.toInt() : num}';
    return chapter.title ?? 'Chapter';
  }
}

enum DownloadItemStatus {
  notDownloaded,
  queued,
  downloading,
  downloaded,
  failed,
}

class DownloadItemState {
  final DownloadItemStatus status;
  final double progress;
  final String? taskId;
  final String? errorMessage;

  const DownloadItemState({
    required this.status,
    this.progress = 0.0,
    this.taskId,
    this.errorMessage,
  });
}

