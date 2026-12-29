import 'dart:convert';
import 'dart:io';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:anymex/utils/media_downloader.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ResolvedTitleDir {
  final String dirPath;
  final String extensionName;
  final int layoutVersion;

  const ResolvedTitleDir({
    required this.dirPath,
    required this.extensionName,
    required this.layoutVersion,
  });
}

class DownloadPaths {
  static const int currentLayoutVersion = 2;
  static const int maxTitleSegmentLength = 80;
  static const Set<String> subtitleExtensions = {
    '.srt',
    '.ass',
    '.ssa',
    '.vtt',
  };

  static Future<Directory> getRootDir() async {
    final customPath = DownloadKeys.downloadPath.get<String>('');
    if (customPath.isNotEmpty) {
      final dir = Directory(customPath);
      if (await dir.exists()) return dir;
    }

    if (Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        return Directory(p.join(ext.path, 'AnymeX', 'Downloads'));
      }
    }
    final docs = await getAppDocumentsDirectory();
    return Directory(p.join(docs.path, 'AnymeX', 'Downloads'));
  }

  static Future<Directory> getStateDir({String? overridePath}) async {
    if (overridePath != null && overridePath.isNotEmpty) {
      final dir = Directory(overridePath);
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'downloads'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<File> getStateFile(
    String fileName, {
    required String rootPath,
    String? stateDirOverride,
  }) async {
    final stateDir = await getStateDir(overridePath: stateDirOverride);
    final newFile = File(p.join(stateDir.path, fileName));
    if (!await newFile.exists()) {
      final legacyFile = File(p.join(rootPath, fileName));
      if (await legacyFile.exists()) {
        try {
          await legacyFile.copy(newFile.path);
        } catch (_) {}
      }
    }
    return newFile;
  }

  static String sanitizeSegment(String input) {
    final sanitized = MediaDownloader.sanitizePathSegment(input);
    return truncateSegment(sanitized, maxLength: maxTitleSegmentLength);
  }

  static String truncateSegment(
    String segment, {
    int maxLength = maxTitleSegmentLength,
    String? preserveSuffix,
  }) {
    final trimmed = segment.trim();
    if (trimmed.length <= maxLength) {
      return trimmed.isEmpty ? 'Unknown' : trimmed;
    }
    if (preserveSuffix != null && preserveSuffix.isNotEmpty) {
      final budget = (maxLength - preserveSuffix.length).clamp(8, maxLength);
      final head = trimmed.substring(0, budget).trimRight();
      return '$head$preserveSuffix';
    }
    return trimmed.substring(0, maxLength).trimRight();
  }

  static String shortIdHash(String seed) {
    return sha256.convert(utf8.encode(seed)).toString().substring(0, 6);
  }

  static Future<void> ensureNoMediaFile(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      final nomedia = File(p.join(dir.path, '.nomedia'));
      if (!await nomedia.exists()) {
        await nomedia.create();
      }
    } catch (_) {}
  }

  static Future<void> removeNoMediaFile(Directory dir) async {
    try {
      final nomedia = File(p.join(dir.path, '.nomedia'));
      if (await nomedia.exists()) {
        await nomedia.delete();
      }
    } catch (_) {}
  }

  static Future<void> ensureNoMediaInDownloadDirs(
    String rootPath, {
    bool? hideAnime,
  }) async {
    await removeNoMediaFile(Directory(rootPath));
    await ensureNoMediaFile(Directory(p.join(rootPath, 'Manga')));
    var hideAnimeEnabled = hideAnime ?? true;
    if (hideAnime == null) {
      try {
        hideAnimeEnabled = DownloadKeys.hideAnimeFromGallery.get<bool>(true);
      } catch (_) {
        hideAnimeEnabled = true;
      }
    }
    final animeDir = Directory(p.join(rootPath, 'Anime'));
    if (hideAnimeEnabled) {
      await ensureNoMediaFile(animeDir);
    } else {
      await removeNoMediaFile(animeDir);
    }
  }

  static Future<Map<String, dynamic>?> _readMetaJson(String dirPath) async {
    final metaFile = File(p.join(dirPath, 'metadata.json'));
    if (!await metaFile.exists()) return null;
    try {
      final decoded = jsonDecode(await metaFile.readAsString());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  static String? extractMediaId(Map<String, dynamic>? rawMeta) {
    final media = rawMeta?['media'];
    if (media is Map) {
      final id = media['mediaId']?.toString() ?? media['id']?.toString();
      if (id != null && id.isNotEmpty) return id;
    }
    final topLevelId = rawMeta?['mediaId']?.toString();
    if (topLevelId != null && topLevelId.isNotEmpty) return topLevelId;
    return null;
  }

  static Future<ResolvedTitleDir?> findTitleDir({
    required String rootPath,
    required String mediaType,
    required String title,
    String? extensionName,
    String? mediaId,
  }) async {
    final sTitle = sanitizeSegment(title);
    final rawSanitizedTitle = MediaDownloader.sanitizePathSegment(title);
    final sExt = (extensionName != null && extensionName.isNotEmpty)
        ? MediaDownloader.sanitizePathSegment(extensionName)
        : null;

    final titleVariants = <String>{
      sTitle,
      if (rawSanitizedTitle != sTitle) rawSanitizedTitle,
    };
    if (mediaId != null && mediaId.isNotEmpty) {
      final suffix = ' [${shortIdHash(mediaId)}]';
      titleVariants.add(truncateSegment(rawSanitizedTitle, preserveSuffix: suffix));
    }

    final candidates = <({String path, String ext, int version})>[];
    for (final t in titleVariants) {
      candidates.add((
        path: p.join(rootPath, mediaType, t),
        ext: extensionName?.isNotEmpty == true ? extensionName! : 'AnymeX',
        version: currentLayoutVersion,
      ));
      candidates.add((
        path: p.join(rootPath, mediaType, 'AnymeX', t),
        ext: 'AnymeX',
        version: 1,
      ));
      if (sExt != null && sExt != 'AnymeX') {
        candidates.add((
          path: p.join(rootPath, mediaType, sExt, t),
          ext: extensionName!,
          version: 1,
        ));
        candidates.add((
          path: p.join(rootPath, sExt, t),
          ext: extensionName,
          version: 0,
        ));
      }
    }

    ResolvedTitleDir? firstExisting;
    for (final c in candidates) {
      final dir = Directory(c.path);
      if (!await dir.exists()) continue;

      final rawMeta = await _readMetaJson(c.path);
      final storedVersion =
          (rawMeta?['layoutVersion'] as num?)?.toInt() ?? c.version;
      final resolved = ResolvedTitleDir(
        dirPath: c.path,
        extensionName: c.ext,
        layoutVersion: storedVersion,
      );

      if (mediaId != null && mediaId.isNotEmpty) {
        final foundId = extractMediaId(rawMeta);
        if (foundId == mediaId) {
          return resolved;
        }
      }

      firstExisting ??= resolved;
    }

    if (mediaId != null && mediaId.isNotEmpty) {
      final idMatch = await _scanForMediaId(
        rootPath: rootPath,
        mediaType: mediaType,
        mediaId: mediaId,
      );
      if (idMatch != null) return idMatch;
    }

    return firstExisting;
  }

  static Future<ResolvedTitleDir?> _scanForMediaId({
    required String rootPath,
    required String mediaType,
    required String mediaId,
  }) async {
    final typeDir = Directory(p.join(rootPath, mediaType));
    if (!await typeDir.exists()) return null;

    await for (final entity in typeDir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final base = p.basename(entity.path);
      if (base.startsWith('.')) continue;

      final directMeta = await _readMetaJson(entity.path);
      if (directMeta != null && extractMediaId(directMeta) == mediaId) {
        return ResolvedTitleDir(
          dirPath: entity.path,
          extensionName: 'AnymeX',
          layoutVersion:
              (directMeta['layoutVersion'] as num?)?.toInt() ?? currentLayoutVersion,
        );
      }

      if (directMeta == null) {
        await for (final nested in entity.list(followLinks: false)) {
          if (nested is! Directory) continue;
          final nestedMeta = await _readMetaJson(nested.path);
          if (nestedMeta != null && extractMediaId(nestedMeta) == mediaId) {
            return ResolvedTitleDir(
              dirPath: nested.path,
              extensionName: base,
              layoutVersion:
                  (nestedMeta['layoutVersion'] as num?)?.toInt() ?? 1,
            );
          }
        }
      }
    }
    return null;
  }

  static Future<ResolvedTitleDir> resolveTargetTitleDir({
    required String rootPath,
    required String mediaType,
    required String title,
    required String extensionName,
    String? mediaId,
    bool create = true,
  }) async {
    final existing = await findTitleDir(
      rootPath: rootPath,
      mediaType: mediaType,
      title: title,
      extensionName: extensionName,
      mediaId: mediaId,
    );
    if (existing != null) {
      if (create) {
        await ensureNoMediaInDownloadDirs(rootPath);
      }
      return existing;
    }

    var folderName = sanitizeSegment(title);
    var candidatePath = p.join(rootPath, mediaType, folderName);

    if (mediaId != null && mediaId.isNotEmpty) {
      final candidateMeta = await _readMetaJson(candidatePath);
      final existingId = extractMediaId(candidateMeta);
      if (existingId != null && existingId != mediaId) {
        final suffix = ' [${shortIdHash(mediaId)}]';
        folderName = truncateSegment(
          MediaDownloader.sanitizePathSegment(title),
          preserveSuffix: suffix,
        );
        candidatePath = p.join(rootPath, mediaType, folderName);
      }
    }

    if (create) {
      final dir = Directory(candidatePath);
      if (!await dir.exists()) await dir.create(recursive: true);
      await ensureNoMediaInDownloadDirs(rootPath);
    }

    return ResolvedTitleDir(
      dirPath: candidatePath,
      extensionName: extensionName.isNotEmpty ? extensionName : 'AnymeX',
      layoutVersion: currentLayoutVersion,
    );
  }

  static String toRelativePath(String path, String rootPath) {
    if (path.isEmpty) return '';
    final normalizedPath = p.normalize(path);
    final normalizedRoot = p.normalize(rootPath);
    if (!p.isAbsolute(normalizedPath)) {
      return normalizedPath.replaceAll('\\', '/');
    }
    if (p.isWithin(normalizedRoot, normalizedPath)) {
      return p.relative(normalizedPath, from: normalizedRoot).replaceAll('\\', '/');
    }
    final rebased = _extractFromMediaTypeSegment(normalizedPath);
    if (rebased != null) {
      return rebased.replaceAll('\\', '/');
    }
    return path;
  }

  static String toAbsolutePath(String storedPath, String rootPath) {
    if (storedPath.isEmpty) return '';
    if (!p.isAbsolute(storedPath)) {
      return p.normalize(p.join(rootPath, storedPath));
    }
    if (FileSystemEntity.typeSync(storedPath) !=
        FileSystemEntityType.notFound) {
      return storedPath;
    }
    final suffix = _extractFromMediaTypeSegment(storedPath);
    if (suffix != null) {
      return p.normalize(p.join(rootPath, suffix));
    }
    return storedPath;
  }

  static String? _extractFromMediaTypeSegment(String fullPath) {
    final parts = p.split(fullPath);
    for (var i = parts.length - 1; i >= 0; i--) {
      if (parts[i] == 'Anime' || parts[i] == 'Manga') {
        return p.joinAll(parts.sublist(i));
      }
    }
    return null;
  }

  static Future<List<File>> findEpisodeSubtitles({
    required String mediaDir,
    required String episodeNumber,
    String? episodeFileName,
  }) async {
    final results = <String, File>{};
    final dir = Directory(mediaDir);
    if (!await dir.exists()) return const [];

    final videoStem = (episodeFileName != null && episodeFileName.isNotEmpty)
        ? p.basenameWithoutExtension(episodeFileName).toLowerCase()
        : null;

    bool isSubtitle(String path) =>
        subtitleExtensions.contains(p.extension(path).toLowerCase());

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && isSubtitle(entity.path)) {
        final stem = p.basenameWithoutExtension(entity.path).toLowerCase();
        if (videoStem != null && stem.startsWith(videoStem)) {
          results[entity.path] = entity;
        }
      }
    }

    final candidateSubDirs = [
      p.join(mediaDir, 'Episode_${episodeNumber}_subs'),
      p.join(mediaDir, 'subs'),
      p.join(mediaDir, 'subtitles'),
    ];
    for (var i = 0; i < candidateSubDirs.length; i++) {
      final subDir = Directory(candidateSubDirs[i]);
      if (!await subDir.exists()) continue;
      final isSharedSubs = i > 0;
      await for (final entity in subDir.list(followLinks: false)) {
        if (entity is File && isSubtitle(entity.path)) {
          if (isSharedSubs && videoStem != null) {
            final stem = p.basenameWithoutExtension(entity.path).toLowerCase();
            if (!stem.startsWith(videoStem)) continue;
          }
          results[entity.path] = entity;
        }
      }
    }

    return results.values.toList();
  }

  static Future<void> pruneEmptyParentDirs(
    Directory deletedMediaDir,
    String rootPath,
  ) async {
    try {
      final normalizedRoot = p.normalize(rootPath);
      var current = deletedMediaDir.parent;
      while (p.isWithin(normalizedRoot, current.path)) {
        final base = p.basename(current.path);
        if (base == 'Anime' || base == 'Manga') break;
        if (!await current.exists()) break;
        final entries = await current.list(followLinks: false).toList();
        final nonSystem = entries
            .where((e) => p.basename(e.path) != '.nomedia')
            .toList();
        if (nonSystem.isEmpty) {
          await current.delete(recursive: true);
          current = current.parent;
        } else {
          break;
        }
      }
    } catch (_) {}
  }
}
