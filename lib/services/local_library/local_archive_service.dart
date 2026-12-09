import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_unrar/anymex_unrar.dart';
import 'package:crypto/crypto.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ParsedEpubChapter {
  final String title;
  final String entryPath;
  final double number;

  const ParsedEpubChapter({
    required this.title,
    required this.entryPath,
    required this.number,
  });
}

class ParsedEpubBook {
  final String? title;
  final String? description;
  final String? coverPath;
  final List<ParsedEpubChapter> chapters;

  const ParsedEpubBook({
    this.title,
    this.description,
    this.coverPath,
    this.chapters = const [],
  });
}

class LocalArchiveService {
  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.bmp',
  };

  static const Set<String> mangaArchiveExtensions = {
    '.cbz',
    '.cbr',
    '.rar',
    '.zip',
    '.cbt',
    '.tar',
  };

  static const int _maxChapterCacheBytes = 350 * 1024 * 1024;
  static const int _maxCachedChapters = 25;

  static const Set<String> videoExtensions = {
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.flv',
    '.wmv',
    '.mpeg',
    '.m4v',
    '.webm',
  };

  static const Set<String> novelExtensions = {
    '.epub',
    '.txt',
    '.html',
    '.htm',
  };

  static const Set<String> subtitleExtensions = {
    '.srt',
    '.ass',
    '.ssa',
    '.vtt',
  };

  static bool isHiddenEntry(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final base = normalized.split('/').last;
    return base.startsWith('.') ||
        normalized.contains('/__MACOSX/') ||
        normalized.startsWith('__MACOSX/');
  }

  static bool isImageFile(String filePath) {
    if (isHiddenEntry(filePath)) return false;
    return imageExtensions.contains(p.extension(filePath).toLowerCase());
  }

  static bool isRarArchive(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    return ext == '.cbr' || ext == '.rar';
  }

  static bool isMangaArchive(String filePath) {
    if (isHiddenEntry(filePath)) return false;
    return mangaArchiveExtensions.contains(p.extension(filePath).toLowerCase());
  }

  static bool isVideoFile(String filePath) {
    if (isHiddenEntry(filePath)) return false;
    return videoExtensions.contains(p.extension(filePath).toLowerCase());
  }

  static bool isNovelFile(String filePath) {
    if (isHiddenEntry(filePath)) return false;
    return novelExtensions.contains(p.extension(filePath).toLowerCase());
  }

  static bool isSubtitleFile(String filePath) {
    if (isHiddenEntry(filePath)) return false;
    return subtitleExtensions.contains(p.extension(filePath).toLowerCase());
  }

  static List<String> listSortedImagesInDirectory(String dirPath) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return const [];
    final paths = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.path)
        .where(isImageFile)
        .toList();
    paths.sort((a, b) => LocalLibraryPaths.compareLocalNames(
        p.basename(a), p.basename(b)));
    return paths;
  }

  static Future<String?> extractCoverFromMangaArchive(
    String archivePath,
    String targetCoverPath,
  ) async {
    try {
      return await Isolate.run(() {
        final targetFile = File(targetCoverPath);
        if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
          return targetCoverPath;
        }
        targetFile.parent.createSync(recursive: true);

        if (isRarArchive(archivePath)) {
          final ok = AnymeXUnrar.extractCover(archivePath, targetCoverPath);
          if (ok && targetFile.existsSync() && targetFile.lengthSync() > 0) {
            return targetCoverPath;
          }
          return null;
        }

        final ext = p.extension(archivePath).toLowerCase();
        final inputStream = InputFileStream(archivePath);
        Archive? archive;
        try {
          archive = (ext == '.tar' || ext == '.cbt')
              ? TarDecoder().decodeStream(inputStream)
              : ZipDecoder().decodeStream(inputStream);
          final imageEntries = archive.files
              .where((f) => f.isFile && isImageFile(f.name))
              .toList()
            ..sort((a, b) => LocalLibraryPaths.compareLocalNames(a.name, b.name));

          if (imageEntries.isEmpty) return null;
          final coverEntry = imageEntries.first;
          final outStream = OutputFileStream(targetCoverPath);
          try {
            coverEntry.writeContent(outStream);
          } finally {
            outStream.closeSync();
          }
          return targetCoverPath;
        } finally {
          archive?.clearSync();
          inputStream.closeSync();
        }
      });
    } catch (e) {
      Logger.w('LocalArchiveService: cover extract failed ($archivePath): $e');
      return null;
    }
  }

  static void _touchChapterCacheMarker(String cacheDirPath) {
    try {
      final marker = File(p.join(cacheDirPath, '.last_used'));
      final now = DateTime.now();
      marker.writeAsStringSync(
        now.millisecondsSinceEpoch.toString(),
        flush: true,
      );
      marker.setLastModifiedSync(now);
    } catch (_) {}
  }

  static DateTime _readChapterLastUsed(Directory dir) {
    final marker = File(p.join(dir.path, '.last_used'));
    if (marker.existsSync()) {
      try {
        final raw = int.tryParse(marker.readAsStringSync().trim());
        if (raw != null) {
          return DateTime.fromMillisecondsSinceEpoch(raw);
        }
        return marker.lastModifiedSync();
      } catch (_) {}
    }
    try {
      return dir.statSync().modified;
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  static int _directorySizeBytes(Directory dir) {
    var total = 0;
    try {
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += entity.lengthSync();
        }
      }
    } catch (_) {}
    return total;
  }

  static void _pruneChapterCache(
    Directory cacheRoot, {
    required String keepDirPath,
  }) {
    if (!cacheRoot.existsSync()) return;
    final normalizedKeep = p.normalize(keepDirPath);
    final entries = <({Directory dir, DateTime lastUsed, int bytes})>[];
    var totalBytes = 0;

    for (final entity in cacheRoot.listSync(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (name.contains('.tmp_')) {
        try {
          final age = DateTime.now().difference(entity.statSync().modified);
          if (age.inMinutes >= 5) {
            entity.deleteSync(recursive: true);
          }
        } catch (_) {}
        continue;
      }

      final bytes = _directorySizeBytes(entity);
      totalBytes += bytes;
      entries.add((
        dir: entity,
        lastUsed: _readChapterLastUsed(entity),
        bytes: bytes,
      ));
    }

    if (entries.length <= _maxCachedChapters &&
        totalBytes <= _maxChapterCacheBytes) {
      return;
    }

    entries.sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
    var remainingCount = entries.length;

    for (final item in entries) {
      if (remainingCount <= _maxCachedChapters &&
          totalBytes <= _maxChapterCacheBytes) {
        break;
      }
      if (p.normalize(item.dir.path) == normalizedKeep) continue;
      try {
        item.dir.deleteSync(recursive: true);
        totalBytes -= item.bytes;
        remainingCount--;
      } catch (_) {}
    }
  }

  static Future<List<String>> extractMangaArchiveToTemp(
      String archivePath) async {
    final file = File(archivePath);
    if (!await file.exists()) return const [];

    final stat = await file.stat();
    final keyHash = sha256
        .convert(utf8.encode(
            '$archivePath|${stat.size}|${stat.modified.millisecondsSinceEpoch}'))
        .toString()
        .substring(0, 20);

    final tempDir = await getTemporaryDirectory();
    final cacheRootPath = p.join(tempDir.path, 'anymex_local_chapters');
    final cacheDirPath = p.join(cacheRootPath, keyHash);

    return Isolate.run(() {
      final cacheRoot = Directory(cacheRootPath);
      if (!cacheRoot.existsSync()) {
        cacheRoot.createSync(recursive: true);
      }

      final cacheDir = Directory(cacheDirPath);
      if (cacheDir.existsSync()) {
        final existing = cacheDir
            .listSync()
            .whereType<File>()
            .map((f) => f.path)
            .where(isImageFile)
            .toList()
          ..sort((a, b) => LocalLibraryPaths.compareLocalNames(
              p.basename(a), p.basename(b)));
        if (existing.isNotEmpty) {
          _touchChapterCacheMarker(cacheDirPath);
          _pruneChapterCache(cacheRoot, keepDirPath: cacheDirPath);
          return existing;
        }
      }

      final stagingPath =
          '$cacheDirPath.tmp_${DateTime.now().microsecondsSinceEpoch}';
      final stagingDir = Directory(stagingPath)..createSync(recursive: true);

      try {
        final outPaths = <String>[];
        if (isRarArchive(archivePath)) {
          AnymeXUnrar.extractImages(archivePath, stagingPath);
          outPaths.addAll(listSortedImagesInDirectory(stagingPath));
        } else {
          final ext = p.extension(archivePath).toLowerCase();
          final inputStream = InputFileStream(archivePath);
          Archive? archive;
          try {
            archive = (ext == '.tar' || ext == '.cbt')
                ? TarDecoder().decodeStream(inputStream)
                : ZipDecoder().decodeStream(inputStream);
            final imageEntries = archive.files
                .where((f) => f.isFile && isImageFile(f.name))
                .toList()
              ..sort((a, b) =>
                  LocalLibraryPaths.compareLocalNames(a.name, b.name));

            for (var i = 0; i < imageEntries.length; i++) {
              final entry = imageEntries[i];
              final imgExt = p.extension(entry.name).toLowerCase();
              final fileName =
                  'page_${i.toString().padLeft(4, '0')}${imgExt.isEmpty ? '.jpg' : imgExt}';
              final outPath = p.join(stagingPath, fileName);
              final outStream = OutputFileStream(outPath);
              try {
                entry.writeContent(outStream);
              } finally {
                outStream.closeSync();
              }
              outPaths.add(outPath);
            }
          } finally {
            archive?.clearSync();
            inputStream.closeSync();
          }
        }

        if (outPaths.isEmpty) {
          stagingDir.deleteSync(recursive: true);
          return const <String>[];
        }

        _touchChapterCacheMarker(stagingPath);
        if (cacheDir.existsSync()) {
          cacheDir.deleteSync(recursive: true);
        }
        stagingDir.renameSync(cacheDirPath);
        _pruneChapterCache(cacheRoot, keepDirPath: cacheDirPath);

        return listSortedImagesInDirectory(cacheDirPath);
      } catch (e) {
        try {
          if (stagingDir.existsSync()) {
            stagingDir.deleteSync(recursive: true);
          }
        } catch (_) {}
        rethrow;
      }
    });
  }

  static Future<ParsedEpubBook> parseEpubMetadataAndChapters(
    String epubPath, {
    String? targetCoverPath,
  }) async {
    try {
      return await Isolate.run(() {
        final file = File(epubPath);
        if (!file.existsSync()) return const ParsedEpubBook();

        final inputStream = InputFileStream(epubPath);
        Archive? archive;
        try {
          archive = ZipDecoder().decodeStream(inputStream);
          final entryMap = <String, ArchiveFile>{
            for (final entry in archive.files)
              if (entry.isFile) entry.name.replaceAll('\\', '/'): entry,
          };

          ArchiveFile? findEntry(String entryPath) {
            final normalized = p.posix.normalize(entryPath.replaceAll('\\', '/'));
            if (entryMap.containsKey(normalized)) return entryMap[normalized];
            final lower = normalized.toLowerCase();
            for (final kv in entryMap.entries) {
              if (kv.key.toLowerCase() == lower) return kv.value;
            }
            return null;
          }

          // Locate OPF path via META-INF/container.xml
          String? opfPath;
          final containerEntry = findEntry('META-INF/container.xml');
          if (containerEntry != null) {
            final containerXml = utf8.decode(
                containerEntry.content as List<int>,
                allowMalformed: true);
            final match = RegExp(r'full-path=["\x27]([^"\x27]+)["\x27]',
                    caseSensitive: false)
                .firstMatch(containerXml);
            opfPath = match?.group(1);
          }

          opfPath ??= entryMap.keys.firstWhere(
            (k) => k.toLowerCase().endsWith('.opf'),
            orElse: () => '',
          );
          if (opfPath.isEmpty) return const ParsedEpubBook();

          final opfEntry = findEntry(opfPath);
          if (opfEntry == null) return const ParsedEpubBook();
          final opfXml =
              utf8.decode(opfEntry.content as List<int>, allowMalformed: true);
          final opfDir = p.posix.dirname(opfPath);

          String resolveOpfHref(String href) {
            final decoded = Uri.decodeFull(href.split('#').first);
            return opfDir == '.'
                ? p.posix.normalize(decoded)
                : p.posix.normalize(p.posix.join(opfDir, decoded));
          }

          String? firstTagText(String tagPattern) {
            final m = RegExp(
              '<$tagPattern[^>]*>([\\s\\S]*?)</$tagPattern>',
              caseSensitive: false,
            ).firstMatch(opfXml);
            final raw = m?.group(1)?.replaceAll(RegExp(r'<[^>]*>'), '').trim();
            return (raw != null && raw.isNotEmpty) ? raw : null;
          }

          final title = firstTagText(r'(?:dc:)?title');
          final description = firstTagText(r'(?:dc:)?description');

          // Parse <item .../> manifest
          final itemIdToHref = <String, String>{};
          final itemIdToProps = <String, String>{};
          final itemRegex = RegExp(r'<item\b([^>]*)/?>', caseSensitive: false);
          String? attr(String attrs, String name) {
            final m = RegExp(
              '$name\\s*=\\s*["\']([^"\']*)["\']',
              caseSensitive: false,
            ).firstMatch(attrs);
            return m?.group(1);
          }

          for (final match in itemRegex.allMatches(opfXml)) {
            final attrs = match.group(1) ?? '';
            final id = attr(attrs, 'id');
            final href = attr(attrs, 'href');
            final props = attr(attrs, 'properties') ?? '';
            if (id != null && href != null) {
              itemIdToHref[id] = href;
              itemIdToProps[id] = props;
            }
          }

          // Cover extraction
          String? resolvedCoverOut;
          if (targetCoverPath != null) {
            final targetFile = File(targetCoverPath);
            if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
              resolvedCoverOut = targetCoverPath;
            } else {
              String? coverId;
              for (final kv in itemIdToProps.entries) {
                if (kv.value.toLowerCase().contains('cover-image')) {
                  coverId = kv.key;
                  break;
                }
              }
              if (coverId == null) {
                final metaCover = RegExp(
                  r'<meta\b[^>]*name=["\x27]cover["\x27][^>]*content=["\x27]([^"\x27]+)["\x27]',
                  caseSensitive: false,
                ).firstMatch(opfXml);
                coverId = metaCover?.group(1);
              }
              coverId ??= itemIdToHref.keys.firstWhere(
                (id) =>
                    id.toLowerCase().contains('cover') &&
                    isImageFile(itemIdToHref[id] ?? ''),
                orElse: () => '',
              );
              final coverHref = coverId.isNotEmpty ? itemIdToHref[coverId] : null;
              if (coverHref != null) {
                final coverEntry = findEntry(resolveOpfHref(coverHref));
                if (coverEntry != null) {
                  targetFile.parent.createSync(recursive: true);
                  final outStream = OutputFileStream(targetCoverPath);
                  try {
                    coverEntry.writeContent(outStream);
                  } finally {
                    outStream.closeSync();
                  }
                  resolvedCoverOut = targetCoverPath;
                }
              }
            }
          }

          // Map spine idrefs to ordered chapters
          final itemrefRegex =
              RegExp(r'<itemref\b([^>]*)/?>', caseSensitive: false);
          final chapters = <ParsedEpubChapter>[];
          var index = 1;
          for (final match in itemrefRegex.allMatches(opfXml)) {
            final attrs = match.group(1) ?? '';
            final idref = attr(attrs, 'idref');
            final linear = attr(attrs, 'linear');
            if (linear?.toLowerCase() == 'no') continue;
            if (idref == null) continue;
            final href = itemIdToHref[idref];
            if (href == null) continue;

            final resolvedPath = resolveOpfHref(href);
            final entry = findEntry(resolvedPath);
            if (entry == null) continue;

            String? chapTitle;
            try {
              final htmlStr = utf8.decode(entry.content as List<int>,
                  allowMalformed: true);
              final doc = html_parser.parse(htmlStr);
              final heading = doc.querySelector('h1, h2, h3, title')?.text.trim();
              if (heading != null &&
                  heading.isNotEmpty &&
                  heading.length <= 120) {
                chapTitle = heading;
              }
            } catch (_) {}

            chapTitle ??=
                p.basenameWithoutExtension(resolvedPath).replaceAll('_', ' ');
            chapters.add(ParsedEpubChapter(
              title: chapTitle,
              entryPath: resolvedPath,
              number: index.toDouble(),
            ));
            index++;
          }

          return ParsedEpubBook(
            title: title,
            description: description,
            coverPath: resolvedCoverOut,
            chapters: chapters,
          );
        } finally {
          archive?.clearSync();
          inputStream.closeSync();
        }
      });
    } catch (e) {
      Logger.w('LocalArchiveService: epub parse failed ($epubPath): $e');
      return const ParsedEpubBook();
    }
  }

  static Future<String?> readLocalNovelChapterContent(Chapter chapter) async {
    final localPath = chapter.localPath;
    if (localPath == null || localPath.isEmpty) return null;

    final file = File(localPath);
    if (!await file.exists()) return null;

    final ext = p.extension(localPath).toLowerCase();
    if (ext == '.txt') {
      final raw = await file.readAsString();
      final lines = const LineSplitter().convert(raw);
      final buffer = StringBuffer('<div>');
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        buffer.write('<p>${const HtmlEscape().convert(trimmed)}</p>');
      }
      buffer.write('</div>');
      return buffer.toString();
    }

    if (ext == '.html' || ext == '.htm') {
      final raw = await file.readAsString();
      final doc = html_parser.parse(raw);
      return doc.body?.innerHtml ?? raw;
    }

    if (ext == '.epub') {
      final entryPath = chapter.link;
      if (entryPath == null || entryPath.isEmpty) return null;
      return Isolate.run(() {
        final inputStream = InputFileStream(localPath);
        Archive? archive;
        try {
          archive = ZipDecoder().decodeStream(inputStream);
          final normalized = p.posix.normalize(entryPath.replaceAll('\\', '/'));
          ArchiveFile? target;
          for (final entry in archive.files) {
            if (!entry.isFile) continue;
            final name = p.posix.normalize(entry.name.replaceAll('\\', '/'));
            if (name == normalized ||
                name.toLowerCase() == normalized.toLowerCase()) {
              target = entry;
              break;
            }
          }
          if (target == null) return null;
          final rawHtml =
              utf8.decode(target.content as List<int>, allowMalformed: true);
          final doc = html_parser.parse(rawHtml);
          return doc.body?.innerHtml ?? rawHtml;
        } finally {
          archive?.clearSync();
          inputStream.closeSync();
        }
      });
    }

    return null;
  }
}
