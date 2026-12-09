import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/logger.dart';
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
    '.zip',
    '.cbt',
    '.tar',
  };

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

  static Archive _decodeArchiveFile(String archivePath) {
    final ext = p.extension(archivePath).toLowerCase();
    final bytes = File(archivePath).readAsBytesSync();
    if (ext == '.tar' || ext == '.cbt') {
      return TarDecoder().decodeBytes(bytes);
    }
    return ZipDecoder().decodeBytes(bytes);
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
        final archive = _decodeArchiveFile(archivePath);
        final imageEntries = archive.files
            .where((f) => f.isFile && isImageFile(f.name))
            .toList()
          ..sort((a, b) => LocalLibraryPaths.compareLocalNames(a.name, b.name));

        if (imageEntries.isEmpty) return null;
        final coverEntry = imageEntries.first;
        targetFile.parent.createSync(recursive: true);
        targetFile.writeAsBytesSync(coverEntry.content as List<int>);
        return targetCoverPath;
      });
    } catch (e) {
      Logger.w('LocalArchiveService: cover extract failed ($archivePath): $e');
      return null;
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
    final cacheDirPath = p.join(tempDir.path, 'anymex_local_chapters', keyHash);

    return Isolate.run(() {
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
        if (existing.isNotEmpty) return existing;
      } else {
        cacheDir.createSync(recursive: true);
      }

      final archive = _decodeArchiveFile(archivePath);
      final imageEntries = archive.files
          .where((f) => f.isFile && isImageFile(f.name))
          .toList()
        ..sort((a, b) => LocalLibraryPaths.compareLocalNames(a.name, b.name));

      final outPaths = <String>[];
      for (var i = 0; i < imageEntries.length; i++) {
        final entry = imageEntries[i];
        final ext = p.extension(entry.name).toLowerCase();
        final fileName =
            'page_${i.toString().padLeft(4, '0')}${ext.isEmpty ? '.jpg' : ext}';
        final outFile = File(p.join(cacheDirPath, fileName));
        outFile.writeAsBytesSync(entry.content as List<int>);
        outPaths.add(outFile.path);
      }
      return outPaths;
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

        final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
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
                targetFile.writeAsBytesSync(coverEntry.content as List<int>);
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
        final archive =
            ZipDecoder().decodeBytes(File(localPath).readAsBytesSync());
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
      });
    }

    return null;
  }
}
