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
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

class ParsedEpubChapter {
  final String title;
  final String entryPath;
  final double number;
  final String? section;
  final bool isMainChapter;

  const ParsedEpubChapter({
    required this.title,
    required this.entryPath,
    required this.number,
    this.section,
    this.isMainChapter = true,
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
    '.cb7',
    '.cbt',
    '.cbc',
    '.cba',
    '.pdf',
    '.epub',
    '.ora',
    '.rar',
    '.zip',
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
    '.pdf',
    '.md',
    '.fb2',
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
          final itemIdToMediaType = <String, String>{};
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
            final mediaType = attr(attrs, 'media-type') ?? '';
            if (id != null && href != null) {
              itemIdToHref[id] = href;
              itemIdToProps[id] = props;
              itemIdToMediaType[id] = mediaType;
            }
          }

          final hrefToNavTitle = <String, String>{};
          final hrefToLandmark = <String, String>{};

          final guideRefRegex =
              RegExp(r'<reference\b([^>]*)/?>', caseSensitive: false);
          for (final m in guideRefRegex.allMatches(opfXml)) {
            final attrs = m.group(1) ?? '';
            final refType = attr(attrs, 'type')?.toLowerCase();
            final refTitle = attr(attrs, 'title')?.trim();
            final refHref = attr(attrs, 'href');
            if (refHref != null) {
              final resolved = resolveOpfHref(refHref);
              if (refType != null && refType.isNotEmpty) {
                hrefToLandmark[resolved] = refType;
              }
              if (refTitle != null && refTitle.isNotEmpty) {
                hrefToNavTitle.putIfAbsent(resolved, () => refTitle);
              }
            }
          }

          String? navId;
          for (final kv in itemIdToProps.entries) {
            if (kv.value.toLowerCase().split(RegExp(r'\s+')).contains('nav')) {
              navId = kv.key;
              break;
            }
          }
          if (navId != null && itemIdToHref[navId] != null) {
            final navResolved = resolveOpfHref(itemIdToHref[navId]!);
            final navEntry = findEntry(navResolved);
            if (navEntry != null) {
              final navDir = p.posix.dirname(navResolved);
              String resolveNavHref(String href) {
                final decoded = Uri.decodeFull(href.split('#').first);
                return navDir == '.'
                    ? p.posix.normalize(decoded)
                    : p.posix.normalize(p.posix.join(navDir, decoded));
              }

              final navHtml = utf8.decode(
                navEntry.content as List<int>,
                allowMalformed: true,
              );
              final navDoc = html_parser.parse(navHtml);
              for (final navEl in navDoc.querySelectorAll('nav')) {
                final epubType = (navEl.attributes['epub:type'] ??
                        navEl.attributes['type'] ??
                        navEl.attributes['role'] ??
                        '')
                    .toLowerCase();
                final isLandmarks = epubType.contains('landmarks');
                for (final a in navEl.querySelectorAll('a[href]')) {
                  final href = a.attributes['href'];
                  if (href == null || href.trim().isEmpty) continue;
                  final resolved = resolveNavHref(href);
                  final text = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
                  if (isLandmarks) {
                    final lType = (a.attributes['epub:type'] ??
                            a.attributes['type'] ??
                            '')
                        .toLowerCase();
                    if (lType.isNotEmpty) {
                      hrefToLandmark[resolved] = lType;
                    }
                  } else if (text.isNotEmpty) {
                    hrefToNavTitle.putIfAbsent(resolved, () => text);
                  }
                }
              }
            }
          }

          final spineTocId = RegExp(
            r'<spine\b[^>]*toc=["\x27]([^"\x27]+)["\x27]',
            caseSensitive: false,
          ).firstMatch(opfXml)?.group(1);
          String? ncxId = spineTocId;
          ncxId ??= itemIdToMediaType.entries
              .where((e) => e.value.toLowerCase().contains('ncx'))
              .map((e) => e.key)
              .firstOrNull;
          if (ncxId != null && itemIdToHref[ncxId] != null) {
            final ncxResolved = resolveOpfHref(itemIdToHref[ncxId]!);
            final ncxEntry = findEntry(ncxResolved);
            if (ncxEntry != null) {
              final ncxDir = p.posix.dirname(ncxResolved);
              String resolveNcxHref(String href) {
                final decoded = Uri.decodeFull(href.split('#').first);
                return ncxDir == '.'
                    ? p.posix.normalize(decoded)
                    : p.posix.normalize(p.posix.join(ncxDir, decoded));
              }

              final ncxXml = utf8.decode(
                ncxEntry.content as List<int>,
                allowMalformed: true,
              );
              final navPointRegex = RegExp(
                r'<navLabel[^>]*>\s*<text[^>]*>([\s\S]*?)</text>\s*</navLabel>\s*<content\b[^>]*src=["\x27]([^"\x27]+)["\x27]',
                caseSensitive: false,
              );
              for (final m in navPointRegex.allMatches(ncxXml)) {
                final label = m
                    .group(1)
                    ?.replaceAll(RegExp(r'<[^>]*>'), '')
                    .replaceAll(RegExp(r'\s+'), ' ')
                    .trim();
                final src = m.group(2);
                if (label != null &&
                    label.isNotEmpty &&
                    src != null &&
                    src.isNotEmpty) {
                  hrefToNavTitle.putIfAbsent(resolveNcxHref(src), () => label);
                }
              }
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
          ({String? section, bool isMain}) classifySection(
            String resolvedPath,
            String chapTitle,
          ) {
            final landmark = (hrefToLandmark[resolvedPath] ?? '').toLowerCase();
            final lowerTitle = chapTitle.toLowerCase().trim();
            final lowerFile =
                p.basenameWithoutExtension(resolvedPath).toLowerCase();

            const frontMatterTokens = {
              'cover',
              'title',
              'titlepage',
              'title page',
              'toc',
              'nav',
              'contents',
              'table of contents',
              'copyright',
              'dedication',
              'acknowledgements',
              'acknowledgments',
              'colophon',
              'foreword',
              'preface',
              'frontmatter',
              'front matter',
            };
            const supplementaryTokens = {
              'prologue',
              'epilogue',
              'afterword',
              'appendix',
              'glossary',
              'bibliography',
              'index',
              'interlude',
              'about the author',
              'also by',
              'newsletter',
              'backmatter',
              'back matter',
            };

            bool matchesAny(Set<String> tokens) {
              for (final t in tokens) {
                if (landmark.contains(t) ||
                    lowerTitle == t ||
                    lowerTitle.startsWith('$t:') ||
                    lowerTitle.startsWith('$t ') ||
                    lowerFile == t ||
                    lowerFile.startsWith('${t}_') ||
                    lowerFile.startsWith('$t-')) {
                  return true;
                }
              }
              return false;
            }

            if (matchesAny(frontMatterTokens)) {
              return (section: 'Front Matter', isMain: false);
            }
            if (matchesAny(supplementaryTokens)) {
              return (section: 'Supplementary', isMain: false);
            }
            return (section: null, isMain: true);
          }

          final itemrefRegex =
              RegExp(r'<itemref\b([^>]*)/?>', caseSensitive: false);
          final chapters = <ParsedEpubChapter>[];
          var mainIndex = 1;
          var extraIndex = 1;
          for (final match in itemrefRegex.allMatches(opfXml)) {
            final attrs = match.group(1) ?? '';
            final idref = attr(attrs, 'idref');
            final linear = attr(attrs, 'linear');
            if (idref == null) continue;
            final href = itemIdToHref[idref];
            if (href == null) continue;
            final resolvedPath = resolveOpfHref(href);
            if (linear?.toLowerCase() == 'no' &&
                !hrefToNavTitle.containsKey(resolvedPath)) {
              continue;
            }

            final entry = findEntry(resolvedPath);
            if (entry == null) continue;

            String? chapTitle = hrefToNavTitle[resolvedPath];
            if (chapTitle == null || chapTitle.isEmpty) {
              try {
                final htmlStr = utf8.decode(entry.content as List<int>,
                    allowMalformed: true);
                final doc = html_parser.parse(htmlStr);
                final heading =
                    doc.querySelector('h1, h2, h3, title')?.text.trim();
                if (heading != null &&
                    heading.isNotEmpty &&
                    heading.length <= 120) {
                  chapTitle = heading;
                }
              } catch (_) {}
            }

            chapTitle ??=
                p.basenameWithoutExtension(resolvedPath).replaceAll('_', ' ');
            final classified = classifySection(resolvedPath, chapTitle);
            final number = classified.isMain
                ? (mainIndex++).toDouble()
                : double.parse('0.${(extraIndex++).toString().padLeft(2, '0')}');

            chapters.add(ParsedEpubChapter(
              title: chapTitle,
              entryPath: resolvedPath,
              number: number,
              section: classified.section,
              isMainChapter: classified.isMain,
            ));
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

    if (ext == '.md') {
      final raw = await file.readAsString();
      return md.markdownToHtml(raw, extensionSet: md.ExtensionSet.gitHubWeb);
    }

    if (ext == '.fb2') {
      final sectionKey = chapter.link ?? '';
      return Isolate.run(() {
        try {
          final raw = File(localPath).readAsStringSync();
          final doc = XmlDocument.parse(raw);
          final body = doc.findAllElements('body').firstOrNull;
          if (body == null) return null;
          final sections = body.findElements('section').toList();
          XmlElement? target;
          if (sectionKey.startsWith('fb2_section::')) {
            final idx =
                int.tryParse(sectionKey.substring('fb2_section::'.length)) ?? 0;
            if (idx >= 0 && idx < sections.length) {
              target = sections[idx];
            }
          }
          target ??= body;
          final buffer = StringBuffer('<div>');
          void appendNode(XmlElement el) {
            final tag = el.name.local.toLowerCase();
            if (tag == 'title' || tag == 'subtitle') {
              final text = el.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
              if (text.isNotEmpty) {
                buffer.write(
                    '<h3>${const HtmlEscape().convert(text)}</h3>');
              }
            } else if (tag == 'p' || tag == 'v') {
              final text = el.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
              if (text.isNotEmpty) {
                buffer.write('<p>${const HtmlEscape().convert(text)}</p>');
              }
            } else if (tag == 'empty-line') {
              buffer.write('<br/>');
            } else {
              for (final child in el.childElements) {
                appendNode(child);
              }
            }
          }

          appendNode(target);
          buffer.write('</div>');
          return buffer.toString();
        } catch (e) {
          Logger.w('LocalArchiveService: fb2 read failed ($localPath): $e');
          return null;
        }
      });
    }

    if (ext == '.pdf') {
      final rangeKey = chapter.link ?? '';
      return Isolate.run(() {
        PdfDocument? document;
        try {
          final bytes = File(localPath).readAsBytesSync();
          document = PdfDocument(inputBytes: bytes);
          final pageCount = document.pages.count;
          if (pageCount <= 0) return null;
          var start = 0;
          var end = pageCount - 1;
          if (rangeKey.startsWith('pdf_pages::')) {
            final parts = rangeKey
                .substring('pdf_pages::'.length)
                .split('-');
            if (parts.length == 2) {
              start = (int.tryParse(parts[0]) ?? 0).clamp(0, pageCount - 1);
              end = (int.tryParse(parts[1]) ?? start).clamp(start, pageCount - 1);
            }
          }
          final extractor = PdfTextExtractor(document);
          final buffer = StringBuffer('<div>');
          const esc = HtmlEscape();
          for (var pageIdx = start; pageIdx <= end; pageIdx++) {
            final text = extractor.extractText(
              startPageIndex: pageIdx,
              endPageIndex: pageIdx,
            );
            for (final line in const LineSplitter().convert(text)) {
              final trimmed = line.trim();
              if (trimmed.isEmpty) continue;
              buffer.write('<p>${esc.convert(trimmed)}</p>');
            }
          }
          buffer.write('</div>');
          return buffer.toString();
        } catch (e) {
          Logger.w('LocalArchiveService: pdf read failed ($localPath): $e');
          return null;
        } finally {
          document?.dispose();
        }
      });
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

  static Future<ParsedEpubBook> parseFb2MetadataAndChapters(
    String fb2Path, {
    String? targetCoverPath,
  }) async {
    try {
      return await Isolate.run(() {
        final file = File(fb2Path);
        if (!file.existsSync()) return const ParsedEpubBook();
        final raw = file.readAsStringSync();
        final doc = XmlDocument.parse(raw);
        final titleInfo = doc.findAllElements('title-info').firstOrNull;
        final title = titleInfo
            ?.findElements('book-title')
            .firstOrNull
            ?.innerText
            .trim();
        final description = titleInfo
            ?.findElements('annotation')
            .firstOrNull
            ?.innerText
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        String? resolvedCoverOut;
        if (targetCoverPath != null) {
          final targetFile = File(targetCoverPath);
          if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
            resolvedCoverOut = targetCoverPath;
          } else {
            final coverImg = titleInfo
                ?.findElements('coverpage')
                .firstOrNull
                ?.findElements('image')
                .firstOrNull;
            final hrefAttr = coverImg?.attributes
                .where((a) => a.name.local == 'href')
                .firstOrNull
                ?.value;
            final binaryId = hrefAttr?.replaceFirst('#', '').trim();
            if (binaryId != null && binaryId.isNotEmpty) {
              final binaryEl = doc.findAllElements('binary').where((b) {
                return b.getAttribute('id') == binaryId;
              }).firstOrNull;
              if (binaryEl != null) {
                final decoded = base64Decode(
                    binaryEl.innerText.replaceAll(RegExp(r'\s+'), ''));
                targetFile.parent.createSync(recursive: true);
                targetFile.writeAsBytesSync(decoded);
                resolvedCoverOut = targetCoverPath;
              }
            }
          }
        }

        final body = doc.findAllElements('body').firstOrNull;
        final chapters = <ParsedEpubChapter>[];
        if (body != null) {
          final sections = body.findElements('section').toList();
          if (sections.isEmpty) {
            chapters.add(ParsedEpubChapter(
              title: (title != null && title.isNotEmpty)
                  ? title
                  : p.basenameWithoutExtension(fb2Path),
              entryPath: 'fb2_section::body',
              number: 1.0,
            ));
          } else {
            for (var i = 0; i < sections.length; i++) {
              final secTitle = sections[i]
                  .findElements('title')
                  .firstOrNull
                  ?.innerText
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim();
              chapters.add(ParsedEpubChapter(
                title: (secTitle != null && secTitle.isNotEmpty)
                    ? secTitle
                    : 'Chapter ${i + 1}',
                entryPath: 'fb2_section::$i',
                number: (i + 1).toDouble(),
              ));
            }
          }
        }

        return ParsedEpubBook(
          title: (title != null && title.isNotEmpty) ? title : null,
          description:
              (description != null && description.isNotEmpty) ? description : null,
          coverPath: resolvedCoverOut,
          chapters: chapters,
        );
      });
    } catch (e) {
      Logger.w('LocalArchiveService: fb2 parse failed ($fb2Path): $e');
      return const ParsedEpubBook();
    }
  }

  static Future<ParsedEpubBook> parsePdfMetadataAndChapters(String pdfPath) async {
    try {
      return await Isolate.run(() {
        final file = File(pdfPath);
        if (!file.existsSync()) return const ParsedEpubBook();
        PdfDocument? document;
        try {
          document = PdfDocument(inputBytes: file.readAsBytesSync());
          final pageCount = document.pages.count;
          if (pageCount <= 0) return const ParsedEpubBook();
          final rawTitle = document.documentInformation.title.trim();
          final chapters = <ParsedEpubChapter>[];

          final bookmarks = document.bookmarks;
          if (bookmarks.count > 0) {
            final entries = <({String title, int startPage})>[];
            for (var i = 0; i < bookmarks.count; i++) {
              final bm = bookmarks[i];
              final destPage = bm.destination?.page;
              final pageIdx =
                  destPage != null ? document.pages.indexOf(destPage) : -1;
              if (pageIdx >= 0) {
                entries.add((
                  title: bm.title.trim().isNotEmpty
                      ? bm.title.trim()
                      : 'Section ${i + 1}',
                  startPage: pageIdx,
                ));
              }
            }
            entries.sort((a, b) => a.startPage.compareTo(b.startPage));
            for (var i = 0; i < entries.length; i++) {
              final start = entries[i].startPage;
              final end = (i + 1 < entries.length
                      ? entries[i + 1].startPage - 1
                      : pageCount - 1)
                  .clamp(start, pageCount - 1);
              chapters.add(ParsedEpubChapter(
                title: entries[i].title,
                entryPath: 'pdf_pages::$start-$end',
                number: (i + 1).toDouble(),
              ));
            }
          }

          if (chapters.isEmpty) {
            const chunkSize = 15;
            var part = 1;
            for (var start = 0; start < pageCount; start += chunkSize) {
              final end = (start + chunkSize - 1).clamp(start, pageCount - 1);
              chapters.add(ParsedEpubChapter(
                title: pageCount <= chunkSize
                    ? p.basenameWithoutExtension(pdfPath)
                    : 'Pages ${start + 1}-${end + 1}',
                entryPath: 'pdf_pages::$start-$end',
                number: part.toDouble(),
              ));
              part++;
            }
          }

          return ParsedEpubBook(
            title: rawTitle.isNotEmpty ? rawTitle : null,
            chapters: chapters,
          );
        } finally {
          document?.dispose();
        }
      });
    } catch (e) {
      Logger.w('LocalArchiveService: pdf parse failed ($pdfPath): $e');
      return const ParsedEpubBook();
    }
  }
}
