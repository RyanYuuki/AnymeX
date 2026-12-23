import 'dart:convert';
import 'dart:io';

import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/screens/downloads/services/download_paths.dart';
import 'package:anymex/utils/media_downloader.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:path/path.dart' as p;

class NovelDownloader {
  NovelDownloader._();

  static Future<Directory> _chapterDir({
    required String extensionName,
    required String mediaTitle,
  }) async {
    final root = await DownloadPaths.getRootDir();
    final safeExt = MediaDownloader.sanitizePathSegment(extensionName);
    final safeTitle = MediaDownloader.sanitizePathSegment(mediaTitle);
    return Directory(p.join(root.path, 'Novel', safeExt, safeTitle));
  }

  static String _chapterFileName(Chapter chapter) {
    final numLabel = chapter.number?.toString() ??
        (chapter.title?.trim().isNotEmpty == true
            ? chapter.title!.trim()
            : 'chapter');
    return '${MediaDownloader.sanitizePathSegment('chapter_$numLabel')}.html';
  }

  static Future<String?> getLocalChapterPath({
    required String extensionName,
    required String mediaTitle,
    required Chapter chapter,
  }) async {
    final existingLocal = chapter.localPath;
    if (existingLocal != null &&
        existingLocal.isNotEmpty &&
        File(existingLocal).existsSync()) {
      return existingLocal;
    }
    final dir = await _chapterDir(
      extensionName: extensionName,
      mediaTitle: mediaTitle,
    );
    final file = File(p.join(dir.path, _chapterFileName(chapter)));
    if (await file.exists() && await file.length() > 0) {
      return file.path;
    }
    return null;
  }

  static Future<bool> isChapterDownloaded({
    required String extensionName,
    required String mediaTitle,
    required Chapter chapter,
  }) async {
    final local = await getLocalChapterPath(
      extensionName: extensionName,
      mediaTitle: mediaTitle,
      chapter: chapter,
    );
    return local != null;
  }

  static Future<String?> downloadChapter({
    required Source source,
    required OfflineMedia media,
    required Chapter chapter,
    required String extensionName,
  }) async {
    final link = chapter.link ?? '';
    if (link.isEmpty) return null;

    final html = await source.methods.getNovelContent(chapter.title ?? '', link);
    if (html == null || html.trim().isEmpty) return null;

    final dir = await _chapterDir(
      extensionName: extensionName,
      mediaTitle: media.name ?? 'Unknown',
    );
    await dir.create(recursive: true);

    final fileName = _chapterFileName(chapter);
    final targetFile = File(p.join(dir.path, fileName));
    final tempFile = File(p.join(dir.path, '$fileName.tmp'));

    await tempFile.writeAsString(html, flush: true);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await tempFile.rename(targetFile.path);

    chapter.localPath = targetFile.path;
    await _updateMetadata(dir, media, chapter, fileName);
    return targetFile.path;
  }

  static Future<void> _updateMetadata(
    Directory dir,
    OfflineMedia media,
    Chapter chapter,
    String fileName,
  ) async {
    final metaFile = File(p.join(dir.path, 'metadata.json'));
    Map<String, dynamic> meta = {
      'media': media.toJson(),
      'chapters': <Map<String, dynamic>>[],
    };
    if (await metaFile.exists()) {
      try {
        meta = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
      } catch (_) {}
    }

    final chapters =
        List<Map<String, dynamic>>.from(meta['chapters'] as List? ?? const []);
    final key = '${chapter.number ?? ''}:${chapter.link ?? ''}';
    final entry = {
      'key': key,
      'number': chapter.number,
      'title': chapter.title,
      'link': chapter.link,
      'fileName': fileName,
      'downloadedAt': DateTime.now().millisecondsSinceEpoch,
    };

    final idx = chapters.indexWhere((c) => c['key'] == key);
    if (idx != -1) {
      chapters[idx] = entry;
    } else {
      chapters.add(entry);
    }

    meta['media'] = media.toJson();
    meta['chapters'] = chapters;
    await metaFile.writeAsString(jsonEncode(meta), flush: true);
  }

  static Future<List<({String extensionName, String title, String? poster, int chapterCount, String dirPath})>>
      listDownloadedNovels() async {
    final root = await DownloadPaths.getRootDir();
    final novelRoot = Directory(p.join(root.path, 'Novel'));
    if (!await novelRoot.exists()) return const [];

    final results = <({
      String extensionName,
      String title,
      String? poster,
      int chapterCount,
      String dirPath,
    })>[];

    await for (final extEntity in novelRoot.list()) {
      if (extEntity is! Directory) continue;
      final extName = p.basename(extEntity.path);
      await for (final mediaEntity in extEntity.list()) {
        if (mediaEntity is! Directory) continue;
        final metaFile = File(p.join(mediaEntity.path, 'metadata.json'));
        if (!await metaFile.exists()) continue;
        try {
          final raw = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
          final mediaMap = raw['media'] as Map<String, dynamic>?;
          final chapters = raw['chapters'] as List? ?? const [];
          results.add((
            extensionName: extName,
            title: (mediaMap?['name'] as String?)?.trim().isNotEmpty == true
                ? mediaMap!['name'] as String
                : p.basename(mediaEntity.path),
            poster: mediaMap?['poster'] as String?,
            chapterCount: chapters.length,
            dirPath: mediaEntity.path,
          ));
        } catch (_) {}
      }
    }
    return results;
  }
}
