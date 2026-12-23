import 'dart:io';
import 'dart:math';
import 'dart:async';
import 'dart:typed_data';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:anymex/database/isar_models/track.dart' as hive;
import 'package:anymex/utils/download_isolate_pool.dart';

class HlsSegmentKey {
  final String method;
  final String? uri;
  final Uint8List? keyBytes;
  final Uint8List? iv;

  const HlsSegmentKey({
    required this.method,
    this.uri,
    this.keyBytes,
    this.iv,
  });
}

class _HlsSegment {
  final String url;
  final HlsSegmentKey key;
  const _HlsSegment({required this.url, required this.key});
}

class MediaDownloader {
  final String taskId;
  final ItemType itemType;
  final List<PageUrl>? pageUrls;
  final int concurrentDownloads;
  final List<hive.Track>? subtitles;
  final List<hive.Track>? audios;
  final String? subDownloadDir;
  final String? m3u8Url;
  final String? videoFileName;
  final Map<String, String>? headers;
  final String? episodeNumber;
  final List<hive.Track> downloadedSubtitles = [];
  final List<hive.Track> downloadedAudios = [];

  static var httpClient = http.Client();

  MediaDownloader({
    required this.taskId,
    required this.itemType,
    this.pageUrls,
    this.subtitles,
    this.audios,
    this.subDownloadDir,
    this.m3u8Url,
    this.videoFileName,
    this.headers,
    this.concurrentDownloads = 1,
    this.episodeNumber,
  });

  static Future<void> initializeIsolatePool({int poolSize = 6}) async {
    DownloadIsolatePool.configure(poolSize: poolSize);
    await DownloadIsolatePool.instance.initialize();
  }

  void close() {
    DownloadIsolatePool.instance.cancelTask(taskId);
    if (subDownloadDir != null) {
      try {
        final tempDir = Directory(path.join(subDownloadDir!, 'temp_$taskId'));
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    }
  }

  static Future<T> _withRetryStatic<T>(
    Future<T> Function() operation,
    int maxRetries,
  ) async {
    int attempts = 0;
    while (true) {
      try {
        attempts++;
        return await operation();
      } catch (e) {
        if (attempts >= maxRetries) {
          throw MediaDownloaderException(
            'Operation failed after $maxRetries attempts',
            e,
          );
        }
        await Future.delayed(
            Duration(milliseconds: 500 * (1 << (attempts - 1))));
      }
    }
  }

  static String getSubtitleExtension(String url) {
    final lower = url.toLowerCase().split('?').first;
    for (final ext in ['.vtt', '.srt', '.ass', '.ssa']) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.srt';
  }

  static String getAudioExtension(String url) {
    final lower = url.toLowerCase().split('?').first;
    for (final ext in ['.m4a', '.aac', '.mp3', '.ogg', '.opus', '.flac', '.wav', '.ts']) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.m4a';
  }

  static String _uniqueTrackFileName(
    String rawLabel,
    String ext,
    Set<String> usedNames,
  ) {
    final baseLabel = rawLabel.trim().isEmpty ? 'Track' : rawLabel.trim();
    var candidate = sanitizePathSegment('$baseLabel$ext');
    var counter = 2;
    while (!usedNames.add(candidate.toLowerCase())) {
      candidate = sanitizePathSegment('${baseLabel}_$counter$ext');
      counter++;
    }
    return candidate;
  }

  Future<void> _downloadSidecarTracks({
    required List<hive.Track> tracks,
    required String folderName,
    required String Function(String url) extensionResolver,
    required List<hive.Track> outSaved,
  }) async {
    if (subDownloadDir == null || episodeNumber == null || tracks.isEmpty) {
      return;
    }
    final folder = path.join(subDownloadDir!, folderName);
    final usedNames = <String>{};

    for (final element in tracks) {
      final rawFile = element.file?.trim() ?? '';
      if (rawFile.isEmpty) continue;
      if (!rawFile.startsWith('http://') && !rawFile.startsWith('https://')) {
        if (File(rawFile).existsSync()) {
          outSaved.add(hive.Track(file: rawFile, label: element.label));
        }
        continue;
      }

      final ext = extensionResolver(rawFile);
      final safeName = _uniqueTrackFileName(
        element.label ?? 'Track',
        ext,
        usedNames,
      );
      final targetFile = File(path.join(folder, safeName));
      if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
        outSaved.add(hive.Track(file: targetFile.path, label: element.label));
        continue;
      }

      try {
        final response = await _withRetryStatic(
          () => httpClient.get(Uri.parse(rawFile), headers: headers ?? {}),
          3,
        );
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          if (!targetFile.parent.existsSync()) {
            targetFile.parent.createSync(recursive: true);
          }
          await targetFile.writeAsBytes(response.bodyBytes);
          outSaved.add(hive.Track(file: targetFile.path, label: element.label));
        }
      } catch (_) {}
    }
  }

  Future<void> download(void Function(DownloadProgress) onProgress) async {
    try {
      if (itemType == ItemType.anime &&
          m3u8Url != null &&
          videoFileName != null &&
          subDownloadDir != null) {
        await _downloadM3u8WithProgress(onProgress);
      } else if (pageUrls != null) {
        await _downloadFilesWithProgress(pageUrls!, onProgress);
      }

      if (subtitles != null && subtitles!.isNotEmpty && episodeNumber != null) {
        await _downloadSidecarTracks(
          tracks: subtitles!,
          folderName: 'Episode_${episodeNumber}_subs',
          extensionResolver: getSubtitleExtension,
          outSaved: downloadedSubtitles,
        );
      }

      if (audios != null && audios!.isNotEmpty && episodeNumber != null) {
        await _downloadSidecarTracks(
          tracks: audios!,
          folderName: 'Episode_${episodeNumber}_audio',
          extensionResolver: getAudioExtension,
          outSaved: downloadedAudios,
        );
      }
    } catch (e) {
      throw MediaDownloaderException('Download failed', e);
    } finally {
      close();
    }
  }

  Future<void> _downloadFilesWithProgress(
    List<PageUrl> pageUrls,
    void Function(DownloadProgress) onProgress,
  ) async {
    final completer = Completer<void>();

    await DownloadIsolatePool.instance.submitFileDownload(
      taskId: taskId,
      pageUrls: pageUrls,
      concurrentDownloads: concurrentDownloads,
      itemType: itemType,
      onProgress: (progress) {
        onProgress(progress);
      },
      onComplete: () {
        onProgress(
          DownloadProgress(1, 1, itemType, isCompleted: true),
        );
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
      onError: (error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
        }
      },
    );

    return completer.future;
  }

  Future<void> _downloadM3u8WithProgress(
      void Function(DownloadProgress) onProgress) async {
    final completer = Completer<void>();

    final rootBody = await _fetchText(m3u8Url!, headers);
    String mediaM3u8Url = m3u8Url!;
    String mediaBody = rootBody;

    String? masterAudioM3u8Url;
    String? masterAudioLabel;
    if (_isMasterPlaylist(rootBody)) {
      mediaM3u8Url = _resolveBestVariant(rootBody, m3u8Url!, null);
      mediaBody = await _fetchText(mediaM3u8Url, headers);
      if ((audios == null || audios!.isEmpty) && episodeNumber != null) {
        final audioEntry = _resolveDefaultAudioPlaylist(rootBody, m3u8Url!);
        masterAudioM3u8Url = audioEntry?.uri;
        masterAudioLabel = audioEntry?.name;
      }
    }

    final segments =
        await _parseMediaPlaylist(mediaBody, mediaM3u8Url, headers);
    if (segments.isEmpty) {
      throw Exception('No segments found');
    }
    final mediaSequence = _extractMediaSequence(mediaBody) ?? 0;

    final tsInfos = <TsInfo>[];
    for (int i = 0; i < segments.length; i++) {
      tsInfos.add(TsInfo(
        url: segments[i].url,
        name: 'TS_${i + 1}',
        key: segments[i].key.method == 'NONE' ? null : segments[i].key.keyBytes,
        iv: segments[i].key.method == 'NONE' ? null : segments[i].key.iv,
      ));
    }

    final mediaDir = Directory(subDownloadDir!);
    await mediaDir.create(recursive: true);
    final tempDir = path.join(subDownloadDir!, 'temp_$taskId');
    await Directory(tempDir).create(recursive: true);
    await File(path.join(tempDir, '.nomedia')).create();

    Uint8List? globalKey;
    Uint8List? globalIv;
    final firstWithKey = _findFirstWithKey(segments);
    if (firstWithKey != null) {
      globalKey = firstWithKey.key.keyBytes;
      globalIv = firstWithKey.key.iv;
    }

    final pendingSegments = tsInfos
        .where((ts) => !File(path.join(tempDir, '${ts.name}.ts')).existsSync())
        .toList();

    await DownloadIsolatePool.instance.submitM3u8Download(
      taskId: taskId,
      segments: pendingSegments,
      tempDir: tempDir,
      key: globalKey,
      iv: globalIv,
      mediaSequence: mediaSequence,
      concurrentDownloads: concurrentDownloads,
      headers: headers,
      itemType: itemType,
      onProgress: (progress) {
        onProgress(progress);
      },
      onComplete: () async {
        try {
          await _mergeTsToFile(
            path.join(subDownloadDir!, videoFileName!),
            tempDir,
          );
          await Directory(tempDir).delete(recursive: true);
          if (masterAudioM3u8Url != null &&
              episodeNumber != null &&
              subDownloadDir != null) {
            try {
              await _downloadHlsAudioRendition(
                audioM3u8Url: masterAudioM3u8Url,
                label: masterAudioLabel ?? 'Default',
              );
            } catch (_) {}
          }
          onProgress(DownloadProgress(1, 1, itemType, isCompleted: true));
          if (!completer.isCompleted) completer.complete();
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      onError: (error) {
        if (subDownloadDir != null) {
          try {
            final tempDir =
                Directory(path.join(subDownloadDir!, 'temp_$taskId'));
            if (tempDir.existsSync()) {
              tempDir.deleteSync(recursive: true);
            }
          } catch (_) {}
        }
        if (!completer.isCompleted) completer.completeError(error);
      },
    );

    return completer.future;
  }

  Future<void> _mergeTsToFile(String outputFile, String tempDir) async {
    final dir = Directory(tempDir);
    final files = await dir
        .list()
        .where((entity) => entity.path.endsWith('.ts'))
        .toList();

    files.sort((a, b) {
      final aName = path.basenameWithoutExtension(a.path);
      final bName = path.basenameWithoutExtension(b.path);
      final aIndex = int.tryParse(aName.replaceFirst('TS_', '')) ?? 0;
      final bIndex = int.tryParse(bName.replaceFirst('TS_', '')) ?? 0;
      return aIndex.compareTo(bIndex);
    });

    final outFile = File(outputFile);
    await outFile.parent.create(recursive: true);
    final sink = outFile.openWrite();
    try {
      for (final file in files) {
        bool isFirstChunk = true;
        await for (final chunk in File(file.path).openRead()) {
          if (isFirstChunk) {
            isFirstChunk = false;
            final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
            final syncIndex = _findTsSyncByte(bytes);
            if (syncIndex > 0) {
              sink.add(bytes.sublist(syncIndex));
            } else {
              sink.add(bytes);
            }
          } else {
            sink.add(chunk);
          }
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
  }

  static int _findTsSyncByte(Uint8List bytes) {
    for (int i = 0; i < bytes.length && i < 4096; i++) {
      if (bytes[i] == 0x47) {
        if (i == 0) return 0;
        if (i + 188 < bytes.length && bytes[i + 188] == 0x47) {
          return i;
        }
      }
    }
    return 0;
  }

  static Future<String> _fetchText(
      String url, Map<String, String>? headers) async {
    final response = await http.get(Uri.parse(url), headers: headers ?? {});
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} fetching $url');
    }
    return response.body;
  }

  static Future<Uint8List> _fetchBytes(
      String url, Map<String, String>? headers) async {
    final response = await http.get(Uri.parse(url), headers: headers ?? {});
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} fetching $url');
    }
    return response.bodyBytes;
  }

  Future<void> _downloadHlsAudioRendition({
    required String audioM3u8Url,
    required String label,
  }) async {
    final audioBody = await _fetchText(audioM3u8Url, headers);
    final audioSegments =
        await _parseMediaPlaylist(audioBody, audioM3u8Url, headers);
    if (audioSegments.isEmpty) return;

    final audioDir = path.join(subDownloadDir!, 'Episode_${episodeNumber}_audio');
    await Directory(audioDir).create(recursive: true);
    final safeName = sanitizePathSegment('$label.ts');
    final outputFile = File(path.join(audioDir, safeName));
    final sink = outputFile.openWrite();
    try {
      for (final seg in audioSegments) {
        final bytes = await _fetchBytes(seg.url, headers);
        sink.add(bytes);
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (outputFile.existsSync() && outputFile.lengthSync() > 0) {
      downloadedAudios.add(hive.Track(file: outputFile.path, label: label));
    }
  }

  static ({String uri, String name})? _resolveDefaultAudioPlaylist(
      String body, String baseUrl) {
    final candidates = <({String uri, String name, bool isDefault})>[];
    for (final rawLine in body.split('\n')) {
      final line = rawLine.trim();
      if (!line.startsWith('#EXT-X-MEDIA:')) continue;
      if (!line.contains('TYPE=AUDIO')) continue;
      final uriMatch = RegExp(r'URI="([^"]+)"').firstMatch(line);
      if (uriMatch == null) continue;
      final nameMatch = RegExp(r'NAME="([^"]+)"').firstMatch(line);
      final isDefault = RegExp(r'DEFAULT=YES', caseSensitive: false)
          .hasMatch(line);
      candidates.add((
        uri: _resolveUrl(uriMatch.group(1)!, baseUrl),
        name: nameMatch?.group(1) ?? 'Audio',
        isDefault: isDefault,
      ));
    }
    if (candidates.isEmpty) return null;
    final defaultEntry = candidates.where((c) => c.isDefault).toList();
    final chosen = defaultEntry.isNotEmpty ? defaultEntry.first : candidates.first;
    return (uri: chosen.uri, name: chosen.name);
  }

  static bool _isMasterPlaylist(String body) =>
      body.contains('#EXT-X-STREAM-INF') || body.contains('#EXT-X-MEDIA:');

  static String _resolveBestVariant(
      String body, String baseUrl, String? preferred) {
    final lines = body.split('\n').map((l) => l.trim()).toList();
    final variants = <({String uri, int bandwidth, String resolution})>[];

    for (int i = 0; i < lines.length; i++) {
      if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
        final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i]);
        final resMatch = RegExp(r'RESOLUTION=([\dx]+)').firstMatch(lines[i]);
        final bandwidth = int.tryParse(bwMatch?.group(1) ?? '0') ?? 0;
        final resolution = resMatch?.group(1) ?? '';
        final uri = i + 1 < lines.length ? lines[i + 1] : '';
        if (uri.isNotEmpty && !uri.startsWith('#')) {
          variants.add((
            uri: _resolveUrl(uri, baseUrl),
            bandwidth: bandwidth,
            resolution: resolution
          ));
        }
      }
    }

    if (variants.isEmpty) return baseUrl;

    if (preferred != null && preferred.isNotEmpty) {
      for (final v in variants) {
        if (v.resolution.contains(preferred) || v.uri.contains(preferred)) {
          return v.uri;
        }
      }
    }

    variants.sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
    return variants.first.uri;
  }

  static _HlsSegment? _findFirstWithKey(List<_HlsSegment> segments) {
    for (final s in segments) {
      if (s.key.method != 'NONE') return s;
    }
    return null;
  }

  static Future<List<_HlsSegment>> _parseMediaPlaylist(
    String body,
    String baseUrl,
    Map<String, String>? headers,
  ) async {
    final lines = body.split('\n').map((l) => l.trim()).toList();
    final segments = <_HlsSegment>[];

    HlsSegmentKey currentKey = const HlsSegmentKey(method: 'NONE');
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];

      if (line.startsWith('#EXT-X-KEY')) {
        currentKey = await _parseKeyTag(line, baseUrl, headers);
        continue;
      }

      if (line.startsWith('#') || line.isEmpty) continue;

      final segUrl = _resolveUrl(line, baseUrl);
      segments.add(_HlsSegment(url: segUrl, key: currentKey));
    }
    return segments;
  }

  static Future<HlsSegmentKey> _parseKeyTag(
    String tag,
    String baseUrl,
    Map<String, String>? headers,
  ) async {
    final methodMatch = RegExp(r'METHOD=([^,\s"]+)').firstMatch(tag);
    final method = methodMatch?.group(1) ?? 'NONE';

    if (method == 'NONE') return const HlsSegmentKey(method: 'NONE');

    final uriMatch = RegExp(r'URI="([^"]+)"').firstMatch(tag);
    final ivMatch = RegExp(r'IV=0x([0-9a-fA-F]+)').firstMatch(tag);

    final keyUri = uriMatch?.group(1);
    Uint8List? keyBytes;
    Uint8List? iv;

    if (keyUri != null) {
      final resolvedKeyUrl = _resolveUrl(keyUri, baseUrl);
      keyBytes = await _fetchBytes(resolvedKeyUrl, headers);
    }
    if (ivMatch != null) {
      iv = _hexToBytes(ivMatch.group(1)!.padLeft(32, '0'));
    }

    return HlsSegmentKey(
        method: method, uri: keyUri, keyBytes: keyBytes, iv: iv);
  }

  static String _resolveUrl(String href, String base) {
    if (href.startsWith('http://') || href.startsWith('https://')) return href;
    final baseUri = Uri.parse(base);
    return baseUri.resolve(href).toString();
  }

  static int? _extractMediaSequence(String body) {
    for (final line in body.split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('#EXT-X-MEDIA-SEQUENCE')) continue;
      return int.tryParse(trimmed.split(':').last.trim());
    }
    return null;
  }

  static Uint8List _hexToBytes(String hex) {
    final result = Uint8List(hex.length ~/ 2);
    for (int i = 0; i < result.length; i++) {
      result[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return result;
  }

  static String _extensionFor(String url) {
    final lower = url.toLowerCase().split('?').first;
    for (final ext in ['.mp4', '.mkv', '.avi', '.webm', '.mov', '.m3u8']) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.mp4';
  }

  static String buildFileName({
    required String episodeNumber,
    required Map<String, String> sortMap,
    required String url,
    bool isHls = false,
  }) {
    final ext = isHls ? '.ts' : _extensionFor(url);
    final season = sortMap['season'];

    if (season != null && season.isNotEmpty) {
      return 'S${season}_EP$episodeNumber$ext';
    }
    return 'Episode $episodeNumber$ext';
  }

  static String sanitizePathSegment(String input) {
    final sanitized = input
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\.+$'), '')
        .trim();
    return sanitized.isEmpty ? 'unknown' : sanitized;
  }

  static String buildTaskId({
    required String extensionName,
    required String mediaTitle,
    required String episodeNumber,
    required Map<String, String> sortMap,
  }) {
    final sortPart = sortMap.isEmpty ? '' : '_${sortMap.values.join('_')}';
    return 'dl_${sanitizePathSegment(extensionName)}_ep$episodeNumber${sortPart}_${DateTime.now().millisecondsSinceEpoch % 100000}_${Random().nextInt(9999)}';
  }

  static String pickBestMatchingVideo(
      List<String> qualityLabels, String preferred) {
    if (qualityLabels.isEmpty) return '';

    final preferredLower = preferred.toLowerCase();
    final isPreferredDub = preferredLower.contains('dub');
    final isPreferredSub = preferredLower.contains('sub');
    final preferredRes =
        RegExp(r'\d{3,4}p').firstMatch(preferredLower)?.group(0);

    final scored = qualityLabels.map((label) {
      int score = 0;
      final labelLower = label.toLowerCase();
      final isDub = labelLower.contains('dub');
      final isSub = labelLower.contains('sub');
      final res = RegExp(r'\d{3,4}p').firstMatch(labelLower)?.group(0);

      if (preferredRes != null && res == preferredRes) {
        score += 100;
      } else if (res != null && preferredRes != null) {
        score -= 50;
      }

      if (isPreferredDub && isDub) score += 80;
      if (isPreferredSub && isSub) score += 80;
      if (labelLower == preferredLower) score += 200;
      if (labelLower.contains(preferredLower) ||
          preferredLower.contains(labelLower)) {
        score += 20;
      }

      return MapEntry(label, score);
    }).toList();

    scored.sort((a, b) => b.value.compareTo(a.value));
    final best = scored.first;

    if (best.value < 20) return qualityLabels.first;

    return best.key;
  }
}

class MediaDownloaderException implements Exception {
  final String message;
  final dynamic originalError;

  MediaDownloaderException(this.message, [this.originalError]);

  @override
  String toString() =>
      'MediaDownloaderException: $message${originalError != null ? ' ($originalError)' : ''}';
}
