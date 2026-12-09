import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/database/isar_models/track.dart' as hive_track;
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/services/local_library/local_archive_service.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalLibraryScanner {
  static double? _extractLeadingOrLabeledNumber(String text) {
    final cleaned = p.basenameWithoutExtension(text);
    final tagged = RegExp(
      r'(?:ep|episode|ch|chapter|vol|volume|part|e|c)\s*[-_.#:\s]*(\d+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (tagged != null) {
      return double.tryParse(tagged.group(1) ?? '');
    }
    final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(cleaned);
    if (numMatch != null) {
      return double.tryParse(numMatch.group(1) ?? '');
    }
    return null;
  }

  static String _formatNumber(double val) {
    if (val == val.roundToDouble()) return val.toInt().toString();
    return val.toString();
  }

  static Future<String?> _findFolderCoverImage(
      List<File> directFiles) async {
    const preferredStems = {'cover', 'poster', 'folder', 'thumbnail'};
    final imageFiles =
        directFiles.where((f) => LocalArchiveService.isImageFile(f.path)).toList();
    if (imageFiles.isEmpty) return null;

    for (final file in imageFiles) {
      final stem = p.basenameWithoutExtension(file.path).toLowerCase();
      if (preferredStems.contains(stem)) return file.path;
    }
    imageFiles.sort((a, b) => LocalLibraryPaths.compareLocalNames(
        p.basename(a.path), p.basename(b.path)));
    return imageFiles.first.path;
  }

  static Future<String> _coverCachePathFor(String keySeed,
      [String ext = '.jpg']) async {
    final supportDir = await getApplicationSupportDirectory();
    final hash =
        sha256.convert(utf8.encode(keySeed)).toString().substring(0, 20);
    return p.join(supportDir.path, 'local_covers', '$hash$ext');
  }

  static List<hive_track.Track> _findSubtitlesForVideo(
      File videoFile, List<File> folderFiles, List<Directory> subDirs) {
    final tracks = <hive_track.Track>[];
    final videoStem = p.basenameWithoutExtension(videoFile.path).toLowerCase();

    void collectFrom(List<File> candidates, {required bool matchStem}) {
      for (final file in candidates) {
        if (!LocalArchiveService.isSubtitleFile(file.path)) continue;
        final subName = p.basenameWithoutExtension(file.path).toLowerCase();
        if (matchStem && !subName.startsWith(videoStem)) continue;
        tracks.add(hive_track.Track(
          file: file.path,
          label: p.basename(file.path),
        ));
      }
    }

    collectFrom(folderFiles, matchStem: true);

    for (final dir in subDirs) {
      final dirName = p.basename(dir.path).toLowerCase();
      if (dirName == '${videoStem}_subtitles' ||
          dirName == 'subtitles' ||
          dirName == 'subs') {
        final subFiles = dir.listSync().whereType<File>().toList();
        collectFrom(subFiles, matchStem: dirName == 'subtitles' || dirName == 'subs');
      }
    }
    return tracks;
  }

  static Future<List<OfflineMedia>> scanType(ItemType type) async {
    final folders = await LocalLibraryPaths.getAllScanFolders(type);
    final entries = <OfflineMedia>[];
    final seenIds = <String>{};

    for (final folderPath in folders) {
      final rootDir = Directory(folderPath);
      if (!await rootDir.exists()) continue;

      List<FileSystemEntity> children;
      try {
        children = await rootDir.list(followLinks: true).toList();
      } catch (e) {
        Logger.w('LocalLibraryScanner: failed to list $folderPath: $e');
        continue;
      }

      children.sort((a, b) => LocalLibraryPaths.compareLocalNames(
          p.basename(a.path), p.basename(b.path)));

      for (final entity in children) {
        if (LocalArchiveService.isHiddenEntry(entity.path)) continue;
        try {
          OfflineMedia? parsed;
          if (entity is Directory) {
            parsed = await _scanTitleDirectory(type, entity);
          } else if (entity is File) {
            parsed = await _scanStandaloneFile(type, entity);
          }
          if (parsed == null) continue;

          var mediaId = parsed.mediaId!;
          if (seenIds.contains(mediaId)) {
            final suffix = sha256
                .convert(utf8.encode(entity.path))
                .toString()
                .substring(0, 6);
            mediaId = '$mediaId#$suffix';
            parsed.mediaId = mediaId;
          }
          seenIds.add(mediaId);
          entries.add(parsed);
        } catch (e) {
          Logger.w('LocalLibraryScanner: skipped ${entity.path}: $e');
        }
      }
    }

    return entries;
  }

  static Future<OfflineMedia?> _scanTitleDirectory(
      ItemType type, Directory titleDir) async {
    final title = p.basename(titleDir.path);
    final children = await titleDir.list(followLinks: true).toList();
    final files = children
        .whereType<File>()
        .where((f) => !LocalArchiveService.isHiddenEntry(f.path))
        .toList();
    final subDirs = children
        .whereType<Directory>()
        .where((d) => !LocalArchiveService.isHiddenEntry(d.path))
        .toList();

    files.sort((a, b) => LocalLibraryPaths.compareLocalNames(
        p.basename(a.path), p.basename(b.path)));
    subDirs.sort((a, b) => LocalLibraryPaths.compareLocalNames(
        p.basename(a.path), p.basename(b.path)));

    String? coverPath = await _findFolderCoverImage(files);

    if (type == ItemType.anime) {
      final videos = <File>[
        ...files.where((f) => LocalArchiveService.isVideoFile(f.path)),
      ];
      for (final subDir in subDirs) {
        final subEntities = await subDir.list(followLinks: true).toList();
        videos.addAll(subEntities
            .whereType<File>()
            .where((f) => LocalArchiveService.isVideoFile(f.path)));
      }
      if (videos.isEmpty) return null;

      videos.sort((a, b) => LocalLibraryPaths.compareLocalNames(
          p.basename(a.path), p.basename(b.path)));

      final usedNumbers = <String>{};
      final episodes = <Episode>[];
      for (var i = 0; i < videos.length; i++) {
        final videoFile = videos[i];
        final extracted = _extractLeadingOrLabeledNumber(videoFile.path);
        var epNumber =
            extracted != null ? _formatNumber(extracted) : '${i + 1}';
        while (usedNumbers.contains(epNumber)) {
          epNumber = '${i + 1}';
          if (usedNumbers.contains(epNumber)) epNumber = '$epNumber-${i + 1}';
        }
        usedNumbers.add(epNumber);

        final subs = _findSubtitlesForVideo(videoFile, files, subDirs);
        episodes.add(Episode(
          number: epNumber,
          title: p.basenameWithoutExtension(videoFile.path),
          link: videoFile.path,
          source: 'local',
          videoTracks: [
            hive.Video(
              url: videoFile.path,
              quality: 'Local File',
              originalUrl: videoFile.path,
              subtitles: subs.isEmpty ? null : subs,
            ),
          ],
        ));
      }

      return OfflineMedia(
        mediaId: LocalLibraryPaths.buildMediaId(type, title),
        name: title,
        english: title,
        jname: title,
        poster: coverPath ?? '',
        cover: coverPath,
        type: 'LOCAL',
        season: 'local',
        format: 'LOCAL',
        totalEpisodes: episodes.length.toString(),
        episodes: episodes,
        serviceIndex: ServicesType.extensions.index,
        mediaTypeIndex: type.index,
      );
    }

    if (type == ItemType.manga) {
      final chapters = <Chapter>[];
      final rawSources = <_MangaChapterCandidate>[];

      for (final file in files) {
        if (LocalArchiveService.isMangaArchive(file.path)) {
          rawSources.add(_MangaChapterCandidate(
            name: p.basenameWithoutExtension(file.path),
            path: file.path,
            isArchive: true,
          ));
        }
      }

      for (final dir in subDirs) {
        final imgs = LocalArchiveService.listSortedImagesInDirectory(dir.path);
        if (imgs.isNotEmpty) {
          rawSources.add(_MangaChapterCandidate(
            name: p.basename(dir.path),
            path: dir.path,
            isArchive: false,
            firstImagePath: imgs.first,
          ));
        }
      }

      if (rawSources.isEmpty) return null;

      rawSources.sort(
          (a, b) => LocalLibraryPaths.compareLocalNames(a.name, b.name));

      for (var i = 0; i < rawSources.length; i++) {
        final src = rawSources[i];
        final numVal =
            _extractLeadingOrLabeledNumber(src.name) ?? (i + 1).toDouble();
        chapters.add(Chapter(
          number: numVal,
          title: src.name,
          link: src.path,
          localPath: src.path,
          sourceName: 'local',
          totalPages: src.isArchive
              ? null
              : LocalArchiveService.listSortedImagesInDirectory(src.path).length,
        ));
      }

      if (coverPath == null) {
        final first = rawSources.first;
        if (!first.isArchive && first.firstImagePath != null) {
          coverPath = first.firstImagePath;
        } else if (first.isArchive) {
          final target = await _coverCachePathFor(
              'manga::$title::${first.path}', '.jpg');
          coverPath = await LocalArchiveService.extractCoverFromMangaArchive(
              first.path, target);
        }
      }

      return OfflineMedia(
        mediaId: LocalLibraryPaths.buildMediaId(type, title),
        name: title,
        english: title,
        jname: title,
        poster: coverPath ?? '',
        cover: coverPath,
        type: 'LOCAL',
        season: 'local',
        format: 'LOCAL',
        totalChapters: chapters.length.toString(),
        chapters: chapters,
        serviceIndex: ServicesType.extensions.index,
        mediaTypeIndex: type.index,
      );
    }

    // ItemType.novel
    final novelFiles =
        files.where((f) => LocalArchiveService.isNovelFile(f.path)).toList();
    if (novelFiles.isEmpty) return null;

    novelFiles.sort((a, b) => LocalLibraryPaths.compareLocalNames(
        p.basename(a.path), p.basename(b.path)));

    final chapters = <Chapter>[];
    String? resolvedTitle = title;
    String? resolvedDesc;
    var chapIndex = 1;

    for (final novelFile in novelFiles) {
      final ext = p.extension(novelFile.path).toLowerCase();
      if (ext == '.epub') {
        final targetCover = coverPath == null
            ? await _coverCachePathFor('novel::$title::${novelFile.path}')
            : null;
        final parsed = await LocalArchiveService.parseEpubMetadataAndChapters(
          novelFile.path,
          targetCoverPath: targetCover,
        );
        coverPath ??= parsed.coverPath;
        if (novelFiles.length == 1 &&
            parsed.title != null &&
            parsed.title!.isNotEmpty) {
          resolvedTitle = parsed.title;
        }
        resolvedDesc ??= parsed.description;
        for (final epubChap in parsed.chapters) {
          chapters.add(Chapter(
            number: chapIndex.toDouble(),
            title: epubChap.title,
            link: epubChap.entryPath,
            localPath: novelFile.path,
            sourceName: 'local',
          ));
          chapIndex++;
        }
      } else {
        final numVal =
            _extractLeadingOrLabeledNumber(novelFile.path) ?? chapIndex.toDouble();
        chapters.add(Chapter(
          number: numVal,
          title: p.basenameWithoutExtension(novelFile.path),
          link: novelFile.path,
          localPath: novelFile.path,
          sourceName: 'local',
        ));
        chapIndex++;
      }
    }

    if (chapters.isEmpty) return null;

    return OfflineMedia(
      mediaId: LocalLibraryPaths.buildMediaId(type, title),
      name: resolvedTitle ?? title,
      english: resolvedTitle ?? title,
      jname: resolvedTitle ?? title,
      description: resolvedDesc,
      poster: coverPath ?? '',
      cover: coverPath,
      type: 'LOCAL',
      season: 'local',
      format: 'LOCAL',
      totalChapters: chapters.length.toString(),
      chapters: chapters,
      serviceIndex: ServicesType.extensions.index,
      mediaTypeIndex: type.index,
    );
  }

  static Future<OfflineMedia?> _scanStandaloneFile(
      ItemType type, File file) async {
    final title = p.basenameWithoutExtension(file.path);

    if (type == ItemType.anime && LocalArchiveService.isVideoFile(file.path)) {
      final ep = Episode(
        number: '1',
        title: title,
        link: file.path,
        source: 'local',
        videoTracks: [
          hive.Video(
            url: file.path,
            quality: 'Local File',
            originalUrl: file.path,
          ),
        ],
      );
      return OfflineMedia(
        mediaId: LocalLibraryPaths.buildMediaId(type, p.basename(file.path)),
        name: title,
        english: title,
        jname: title,
        poster: '',
        type: 'LOCAL',
        season: 'local',
        format: 'LOCAL',
        totalEpisodes: '1',
        episodes: [ep],
        serviceIndex: ServicesType.extensions.index,
        mediaTypeIndex: type.index,
      );
    }

    if (type == ItemType.manga &&
        LocalArchiveService.isMangaArchive(file.path)) {
      final target = await _coverCachePathFor(
          'manga_file::${p.basename(file.path)}::${file.path}');
      final cover = await LocalArchiveService.extractCoverFromMangaArchive(
          file.path, target);
      return OfflineMedia(
        mediaId: LocalLibraryPaths.buildMediaId(type, p.basename(file.path)),
        name: title,
        english: title,
        jname: title,
        poster: cover ?? '',
        cover: cover,
        type: 'LOCAL',
        season: 'local',
        format: 'LOCAL',
        totalChapters: '1',
        chapters: [
          Chapter(
            number: 1,
            title: title,
            link: file.path,
            localPath: file.path,
            sourceName: 'local',
          ),
        ],
        serviceIndex: ServicesType.extensions.index,
        mediaTypeIndex: type.index,
      );
    }

    if (type == ItemType.novel && LocalArchiveService.isNovelFile(file.path)) {
      final ext = p.extension(file.path).toLowerCase();
      if (ext == '.epub') {
        final targetCover = await _coverCachePathFor(
            'novel_file::${p.basename(file.path)}::${file.path}');
        final parsed = await LocalArchiveService.parseEpubMetadataAndChapters(
          file.path,
          targetCoverPath: targetCover,
        );
        if (parsed.chapters.isEmpty) return null;
        return OfflineMedia(
          mediaId: LocalLibraryPaths.buildMediaId(type, p.basename(file.path)),
          name: parsed.title ?? title,
          english: parsed.title ?? title,
          jname: parsed.title ?? title,
          description: parsed.description,
          poster: parsed.coverPath ?? '',
          cover: parsed.coverPath,
          type: 'LOCAL',
          season: 'local',
          format: 'LOCAL',
          totalChapters: parsed.chapters.length.toString(),
          chapters: parsed.chapters
              .map((c) => Chapter(
                    number: c.number,
                    title: c.title,
                    link: c.entryPath,
                    localPath: file.path,
                    sourceName: 'local',
                  ))
              .toList(),
          serviceIndex: ServicesType.extensions.index,
          mediaTypeIndex: type.index,
        );
      }
      return OfflineMedia(
        mediaId: LocalLibraryPaths.buildMediaId(type, p.basename(file.path)),
        name: title,
        english: title,
        jname: title,
        poster: '',
        type: 'LOCAL',
        season: 'local',
        format: 'LOCAL',
        totalChapters: '1',
        chapters: [
          Chapter(
            number: 1,
            title: title,
            link: file.path,
            localPath: file.path,
            sourceName: 'local',
          ),
        ],
        serviceIndex: ServicesType.extensions.index,
        mediaTypeIndex: type.index,
      );
    }

    return null;
  }
}

class _MangaChapterCandidate {
  final String name;
  final String path;
  final bool isArchive;
  final String? firstImagePath;

  const _MangaChapterCandidate({
    required this.name,
    required this.path,
    required this.isArchive,
    this.firstImagePath,
  });
}
