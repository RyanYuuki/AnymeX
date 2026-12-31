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

class LocalFolderGroup {
  final String path;
  final String name;
  final ItemType type;
  final List<OfflineMedia> entries;
  final bool isDefault;
  final bool isSelected;

  const LocalFolderGroup({
    required this.path,
    required this.name,
    required this.type,
    required this.entries,
    this.isDefault = false,
    this.isSelected = true,
  });

  int get itemCount => entries.length;
}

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

  static bool _isSystemOrIgnoredFolder(String folderPath) {
    final normalized = p.normalize(folderPath).toLowerCase();
    final name = p.basename(normalized);
    if (name.startsWith('.')) return true;
    if (name == 'thumbnails' || name == '.thumbnails') return true;
    if (normalized.contains('/android/data') ||
        normalized.contains('\\android\\data') ||
        normalized.contains('/android/obb') ||
        normalized.contains('\\android\\obb')) {
      return true;
    }
    return false;
  }

  static Future<List<OfflineMedia>> scanType(
    ItemType type, {
    bool allFolders = false,
  }) async {
    final result = await scanGrouped(type, allFolders: allFolders);
    return result.entries;
  }

  static Future<({List<OfflineMedia> entries, List<LocalFolderGroup> folders})>
      scanGrouped(
    ItemType type, {
    bool allFolders = false,
    void Function(double progress, String currentFolder)? onProgress,
  }) async {
    final effectiveAllFolders = type == ItemType.anime && allFolders;
    final defaultFolder =
        p.normalize(await LocalLibraryPaths.resolveTypeSubfolder(type));
    final selectedSet = <String>{
      defaultFolder,
      ...LocalLibraryPaths.getCustomFolders(type).map(p.normalize),
    };
    final folders = await LocalLibraryPaths.getAllScanFolders(
      type,
      allFolders: effectiveAllFolders,
    );
    final entries = <OfflineMedia>[];
    final folderGroups = <LocalFolderGroup>[];
    final seenIds = <String>{};
    final seenPaths = <String>{};
    var processedRoots = 0;

    Future<void> scanSingleFolder(
      String folderPath, {
      required bool isExplicit,
      int depth = 0,
    }) async {
      final normalized = p.normalize(folderPath);
      if (!seenPaths.add(normalized)) return;
      if (!isExplicit && _isSystemOrIgnoredFolder(normalized)) return;

      final rootDir = Directory(normalized);
      if (!await rootDir.exists()) return;
      if (!isExplicit &&
          Platform.isAndroid &&
          await LocalLibraryPaths.hasNoMediaFile(normalized)) {
        return;
      }

      onProgress?.call(
        folders.isEmpty ? 0.0 : (processedRoots / folders.length).clamp(0.0, 1.0),
        p.basename(normalized).isEmpty ? normalized : p.basename(normalized),
      );

      List<FileSystemEntity> children;
      try {
        children = await rootDir.list(followLinks: true).toList();
      } catch (e) {
        Logger.w('LocalLibraryScanner: failed to list $normalized: $e');
        return;
      }

      children.sort((a, b) => LocalLibraryPaths.compareLocalNames(
          p.basename(a.path), p.basename(b.path)));

      final folderEntries = <OfflineMedia>[];
      final nestedDirs = <Directory>[];

      for (final entity in children) {
        if (LocalArchiveService.isHiddenEntry(entity.path)) continue;
        try {
          OfflineMedia? parsed;
          if (entity is Directory) {
            parsed = await _scanTitleDirectory(type, entity);
            if (parsed == null && effectiveAllFolders && depth < 1) {
              nestedDirs.add(entity);
            }
          } else if (entity is File && type == ItemType.anime) {
            parsed = await scanStandaloneFile(type, entity);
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
          folderEntries.add(parsed);
        } catch (e) {
          Logger.w('LocalLibraryScanner: skipped ${entity.path}: $e');
        }
      }

      if (folderEntries.isNotEmpty) {
        final name = p.basename(normalized).isEmpty
            ? normalized
            : p.basename(normalized);
        folderGroups.add(LocalFolderGroup(
          path: normalized,
          name: name,
          type: type,
          entries: folderEntries,
          isDefault: normalized == defaultFolder,
          isSelected: selectedSet.contains(normalized),
        ));
      }

      for (final subDir in nestedDirs) {
        await scanSingleFolder(
          subDir.path,
          isExplicit: false,
          depth: depth + 1,
        );
      }
    }

    for (final folderPath in folders) {
      final isExplicit = selectedSet.contains(p.normalize(folderPath));
      await scanSingleFolder(folderPath, isExplicit: isExplicit);
      processedRoots++;
      onProgress?.call(
        folders.isEmpty ? 1.0 : (processedRoots / folders.length).clamp(0.0, 1.0),
        p.basename(folderPath),
      );
    }

    folderGroups.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return LocalLibraryPaths.compareLocalNames(a.name, b.name);
    });

    return (entries: entries, folders: folderGroups);
  }

  static Future<Map<String, dynamic>?> _readTitleMetadata(
      String titleDirPath) async {
    try {
      final metaFile = File(p.join(titleDirPath, 'metadata.json'));
      if (!await metaFile.exists()) return null;
      final decoded = json.decode(await metaFile.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<OfflineMedia?> _scanTitleDirectory(
      ItemType type, Directory titleDir) async {
    final folderName = p.basename(titleDir.path);
    final meta = await _readTitleMetadata(titleDir.path);
    final title =
        (meta?['title']?.toString().trim().isNotEmpty ?? false)
            ? meta!['title'].toString().trim()
            : folderName;
    final metaEnglish = meta?['english']?.toString().trim();
    final metaRomaji = meta?['romaji']?.toString().trim();
    final metaDescription = meta?['description']?.toString().trim();
    final metaStatus = meta?['status']?.toString().trim();
    final metaFormat = meta?['format']?.toString().trim();
    final metaGenres = (meta?['genres'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final chapterMetaMap = <String, ({String? name, double? number})>{};
    final rawChaptersMeta = meta?['chapters'] as List<dynamic>?;
    if (rawChaptersMeta != null) {
      for (final item in rawChaptersMeta) {
        if (item is! Map) continue;
        final fileKey = item['file']?.toString().trim() ?? '';
        if (fileKey.isEmpty) continue;
        final cname = item['name']?.toString().trim();
        final cnum = (item['number'] as num?)?.toDouble();
        chapterMetaMap[fileKey] = (
          name: (cname != null && cname.isNotEmpty) ? cname : null,
          number: cnum,
        );
      }
    }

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

    String? coverPath;
    final metaCover = meta?['cover']?.toString().trim();
    if (metaCover != null && metaCover.isNotEmpty) {
      final candidate = p.isAbsolute(metaCover)
          ? metaCover
          : p.join(titleDir.path, metaCover);
      if (await File(candidate).exists()) {
        coverPath = candidate;
      }
    }
    coverPath ??= await _findFolderCoverImage(files);

    if (type == ItemType.anime) {
      final sourceFolder = meta?['sourceFolder']?.toString().trim() ?? '';
      final videoFiles = <File>[
        ...files.where((f) => LocalArchiveService.isVideoFile(f.path)),
      ];
      final sourceSubFiles = <File>[...files];
      final sourceSubDirs = <Directory>[...subDirs];

      if (sourceFolder.isNotEmpty) {
        final extDir = Directory(sourceFolder);
        if (await extDir.exists()) {
          try {
            final extChildren = await extDir.list(followLinks: true).toList();
            final extFiles = extChildren
                .whereType<File>()
                .where((f) => !LocalArchiveService.isHiddenEntry(f.path))
                .toList();
            final extDirs = extChildren
                .whereType<Directory>()
                .where((d) => !LocalArchiveService.isHiddenEntry(d.path))
                .toList();
            sourceSubFiles.addAll(extFiles);
            sourceSubDirs.addAll(extDirs);
            videoFiles.addAll(
              extFiles.where((f) => LocalArchiveService.isVideoFile(f.path)),
            );
            for (final subDir in extDirs) {
              final subEntities = await subDir.list(followLinks: true).toList();
              videoFiles.addAll(subEntities
                  .whereType<File>()
                  .where((f) => LocalArchiveService.isVideoFile(f.path)));
            }
          } catch (_) {}
        }
      }

      for (final subDir in subDirs) {
        final subEntities = await subDir.list(followLinks: true).toList();
        videoFiles.addAll(subEntities
            .whereType<File>()
            .where((f) => LocalArchiveService.isVideoFile(f.path)));
      }
      final seenVideoPaths = <String>{};
      final videos = videoFiles
          .where((f) => seenVideoPaths.add(p.normalize(f.path)))
          .toList();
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

        final subs =
            _findSubtitlesForVideo(videoFile, sourceSubFiles, sourceSubDirs);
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
        mediaId: LocalLibraryPaths.buildMediaId(type, folderName),
        name: title,
        english: (metaEnglish != null && metaEnglish.isNotEmpty)
            ? metaEnglish
            : title,
        jname: (metaRomaji != null && metaRomaji.isNotEmpty)
            ? metaRomaji
            : title,
        description: metaDescription,
        genres: metaGenres,
        status: metaStatus,
        poster: coverPath ?? '',
        cover: coverPath,
        type: 'LOCAL',
        season: 'local',
        format: (metaFormat != null && metaFormat.isNotEmpty)
            ? metaFormat
            : 'LOCAL',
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
        final fileKey = p.basename(src.path);
        final override = chapterMetaMap[fileKey];
        final displayTitle = override?.name ?? src.name;
        final numVal = override?.number ??
            _extractLeadingOrLabeledNumber(displayTitle) ??
            (i + 1).toDouble();
        chapters.add(Chapter(
          number: numVal,
          title: displayTitle,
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
        mediaId: LocalLibraryPaths.buildMediaId(type, folderName),
        name: title,
        english: (metaEnglish != null && metaEnglish.isNotEmpty)
            ? metaEnglish
            : title,
        jname: (metaRomaji != null && metaRomaji.isNotEmpty)
            ? metaRomaji
            : title,
        description: metaDescription,
        genres: metaGenres,
        status: metaStatus,
        poster: coverPath ?? '',
        cover: coverPath,
        type: 'LOCAL',
        season: 'local',
        format: (metaFormat != null && metaFormat.isNotEmpty)
            ? metaFormat
            : 'LOCAL',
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
    final hasCustomTitle =
        meta?['title']?.toString().trim().isNotEmpty ?? false;
    final String resolvedTitle = title;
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
        if (parsed.description != null && parsed.description!.isNotEmpty) {
          resolvedDesc ??= parsed.description;
        } else if (hasCustomTitle &&
            parsed.title != null &&
            parsed.title!.isNotEmpty) {
          resolvedDesc ??= parsed.title;
        }
        for (final epubChap in parsed.chapters) {
          chapters.add(Chapter(
            number: epubChap.number,
            title: epubChap.title,
            link: epubChap.entryPath,
            localPath: novelFile.path,
            sourceName: 'local',
            scanlator: epubChap.section ?? 'Chapters',
          ));
          chapIndex++;
        }
      } else if (ext == '.fb2') {
        final targetCover = coverPath == null
            ? await _coverCachePathFor('novel::$title::${novelFile.path}')
            : null;
        final parsed = await LocalArchiveService.parseFb2MetadataAndChapters(
          novelFile.path,
          targetCoverPath: targetCover,
        );
        coverPath ??= parsed.coverPath;
        if (parsed.description != null && parsed.description!.isNotEmpty) {
          resolvedDesc ??= parsed.description;
        }
        for (final fb2Chap in parsed.chapters) {
          chapters.add(Chapter(
            number: fb2Chap.number,
            title: fb2Chap.title,
            link: fb2Chap.entryPath,
            localPath: novelFile.path,
            sourceName: 'local',
          ));
          chapIndex++;
        }
      } else if (ext == '.pdf') {
        final parsed =
            await LocalArchiveService.parsePdfMetadataAndChapters(novelFile.path);
        for (final pdfChap in parsed.chapters) {
          chapters.add(Chapter(
            number: pdfChap.number,
            title: pdfChap.title,
            link: pdfChap.entryPath,
            localPath: novelFile.path,
            sourceName: 'local',
          ));
          chapIndex++;
        }
      } else {
        final fileKey = p.basename(novelFile.path);
        final override = chapterMetaMap[fileKey];
        final displayTitle =
            override?.name ?? p.basenameWithoutExtension(novelFile.path);
        final numVal = override?.number ??
            _extractLeadingOrLabeledNumber(novelFile.path) ??
            chapIndex.toDouble();
        chapters.add(Chapter(
          number: numVal,
          title: displayTitle,
          link: novelFile.path,
          localPath: novelFile.path,
          sourceName: 'local',
        ));
        chapIndex++;
      }
    }

    if (chapters.isEmpty) return null;

    return OfflineMedia(
      mediaId: LocalLibraryPaths.buildMediaId(type, folderName),
      name: resolvedTitle,
      english: (metaEnglish != null && metaEnglish.isNotEmpty)
          ? metaEnglish
          : resolvedTitle,
      jname: (metaRomaji != null && metaRomaji.isNotEmpty)
          ? metaRomaji
          : resolvedTitle,
      description: metaDescription ?? resolvedDesc,
      genres: metaGenres,
      status: metaStatus,
      poster: coverPath ?? '',
      cover: coverPath,
      type: 'LOCAL',
      season: 'local',
      format: (metaFormat != null && metaFormat.isNotEmpty)
          ? metaFormat
          : 'LOCAL',
      totalChapters: chapters.length.toString(),
      chapters: chapters,
      serviceIndex: ServicesType.extensions.index,
      mediaTypeIndex: type.index,
    );
  }

  static Future<OfflineMedia?> scanStandaloneFile(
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
                    scanlator: c.section ?? 'Chapters',
                  ))
              .toList(),
          serviceIndex: ServicesType.extensions.index,
          mediaTypeIndex: type.index,
        );
      }
      if (ext == '.fb2') {
        final targetCover = await _coverCachePathFor(
            'novel_file::${p.basename(file.path)}::${file.path}');
        final parsed = await LocalArchiveService.parseFb2MetadataAndChapters(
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
      if (ext == '.pdf') {
        final parsed =
            await LocalArchiveService.parsePdfMetadataAndChapters(file.path);
        if (parsed.chapters.isEmpty) return null;
        return OfflineMedia(
          mediaId: LocalLibraryPaths.buildMediaId(type, p.basename(file.path)),
          name: parsed.title ?? title,
          english: parsed.title ?? title,
          jname: parsed.title ?? title,
          poster: '',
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
