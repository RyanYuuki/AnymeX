import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class SubtitlePreTranslator {
  static final Map<String, String> _translationCache = {};

  static String _cachedTargetLang = '';
  static String _currentUrl = '';
  static int _jobId = 0;

  static bool isPreTranslating = false;
  static int totalEntries = 0;
  static int translatedEntries = 0;

  static final _srtIndexRx = RegExp(r'^\d+$');
  static final _srtTimeRx = RegExp(r'^\d{1,2}:\d{2}(?::\d{2})?[.,]\d{3}\s*-->');
  static final _htmlRx = RegExp(r'<[^>]*>');
  static final _assRx = RegExp(r'\{[^}]*\}');
  static final _newlineRx = RegExp(r'\\[nN]');
  static const _batchSeparator = '\n@@@@@\n';
  static final _batchSeparatorRx = RegExp(r'\s*@+\s*');

  static void clearCache() {
    _jobId++;
    _translationCache.clear();
    _cachedTargetLang = '';
    _currentUrl = '';
    isPreTranslating = false;
    totalEntries = 0;
    translatedEntries = 0;
  }

  static String _normalizeKey(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_htmlRx, '')
        .replaceAll(_assRx, '')
        .replaceAll(_newlineRx, '\n')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join('\n')
        .trim();
  }

  static String? lookup(String originalText) {
    return _translationCache[_normalizeKey(originalText)];
  }

  static void manualAdd(String original, String translated) {
    final normalized = _normalizeKey(original);
    if (normalized.isNotEmpty) {
      _translationCache[normalized] = translated;
    }
  }

  static Future<bool> preTranslateFromUrl(String url, String targetLang) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty || targetLang.isEmpty || targetLang == 'none') {
      return false;
    }

    if (isPreTranslating &&
        _currentUrl == trimmedUrl &&
        _cachedTargetLang == targetLang) {
      Logger.i('[PreTranslator] Already translating this URL, resuming...');
      return true;
    }

    final myJobId = ++_jobId;

    if (_cachedTargetLang != targetLang || _currentUrl != trimmedUrl) {
      _translationCache.clear();
      totalEntries = 0;
      translatedEntries = 0;
    }

    _currentUrl = trimmedUrl;
    _cachedTargetLang = targetLang;
    isPreTranslating = true;

    try {
      Logger.i('[PreTranslator] Starting load from: $trimmedUrl');
      final content = await _loadSubtitleContent(trimmedUrl);
      if (myJobId != _jobId) return false;
      if (content == null || content.isEmpty) {
        isPreTranslating = false;
        return false;
      }

      final entries = _parseSubtitleFile(content, trimmedUrl);
      if (entries.isEmpty) {
        if (myJobId == _jobId) isPreTranslating = false;
        return false;
      }

      totalEntries = entries.length;
      translatedEntries = 0;

      const batchSize = 30;
      for (var i = 0; i < entries.length; i += batchSize) {
        if (myJobId != _jobId || !isPreTranslating) return false;

        final batch = entries.skip(i).take(batchSize).toList();
        try {
          await _translateBatch(batch, targetLang, myJobId);
        } catch (e) {
          Logger.e('[PreTranslator] Batch translation failed: $e');
        }
        if (myJobId != _jobId) return false;
        translatedEntries = (i + batch.length).clamp(0, entries.length);
      }

      if (myJobId == _jobId) {
        isPreTranslating = false;
        Logger.i(
            '[PreTranslator] Pre-translation complete! Cached ${_translationCache.length} entries');
      }
      return true;
    } catch (e) {
      Logger.e('[PreTranslator] Error: $e');
      if (myJobId == _jobId) isPreTranslating = false;
      return false;
    }
  }

  static Future<String?> _loadSubtitleContent(String source) async {
    if (source.startsWith('file://')) {
      final file = File.fromUri(Uri.parse(source));
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        return utf8.decode(bytes, allowMalformed: true);
      }
      return null;
    }

    if (!source.startsWith('http://') && !source.startsWith('https://')) {
      final file = File(source);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        return utf8.decode(bytes, allowMalformed: true);
      }
    }

    final response =
        await http.get(Uri.parse(source)).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      Logger.e(
          '[PreTranslator] Failed to download subtitle: ${response.statusCode}');
      return null;
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static List<String> _parseSubtitleFile(String content, String url) {
    final entries = <String>[];
    final lowerUrl = url.toLowerCase();

    if (lowerUrl.contains('.vtt')) {
      entries.addAll(_parseVtt(content));
    } else if (lowerUrl.contains('.ass') || lowerUrl.contains('.ssa')) {
      entries.addAll(_parseAss(content));
    } else {
      entries.addAll(_parseSrt(content));
    }

    return entries
        .map(_normalizeKey)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
  }

  static List<String> _parseSrt(String content) {
    final entries = <String>[];
    final lines = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final buffer = StringBuffer();

    for (final line in lines) {
      final trimmed = line.trim();

      if (_srtIndexRx.hasMatch(trimmed)) continue;
      if (_srtTimeRx.hasMatch(trimmed)) continue;

      if (trimmed.isEmpty) {
        if (buffer.isNotEmpty) {
          entries.add(buffer.toString().trim());
          buffer.clear();
        }
      } else {
        if (buffer.isNotEmpty) buffer.write('\n');
        buffer.write(trimmed);
      }
    }

    if (buffer.isNotEmpty) {
      entries.add(buffer.toString().trim());
    }

    return entries;
  }

  static List<String> _parseVtt(String content) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final noHeader = normalized.replaceFirst(RegExp(r'^WEBVTT[^\n]*\n*'), '');
    return _parseSrt(noHeader);
  }

  static List<String> _parseAss(String content) {
    final entries = <String>[];
    final lines = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

    for (final line in lines) {
      if (line.startsWith('Dialogue:')) {
        final parts = line.split(',');
        if (parts.length >= 10) {
          final text = parts.sublist(9).join(',');
          final cleanText = _normalizeKey(text);
          if (cleanText.isNotEmpty) {
            entries.add(cleanText);
          }
        }
      }
    }

    return entries;
  }

  static Future<void> _translateBatch(
    List<String> entries,
    String targetLang,
    int jobId,
  ) async {
    final uncached =
        entries.where((e) => !_translationCache.containsKey(e)).toList();
    if (uncached.isEmpty) return;

    final chunks = <List<String>>[];
    var currentChunk = <String>[];
    var currentLen = 0;

    for (final entry in uncached) {
      if (currentChunk.length >= 15 ||
          (currentChunk.isNotEmpty && currentLen + entry.length > 1500)) {
        chunks.add(currentChunk);
        currentChunk = <String>[];
        currentLen = 0;
      }
      currentChunk.add(entry);
      currentLen += entry.length + _batchSeparator.length;
    }
    if (currentChunk.isNotEmpty) {
      chunks.add(currentChunk);
    }

    const concurrency = 3;
    for (var i = 0; i < chunks.length; i += concurrency) {
      if (jobId != _jobId) return;
      final slice = chunks.skip(i).take(concurrency).toList();
      await Future.wait(slice.map((chunk) async {
        if (jobId != _jobId) return;
        if (chunk.length == 1) {
          await _translateSingleAndCache(chunk.first, targetLang);
          return;
        }
        try {
          final joined = chunk.join(_batchSeparator);
          final translated = await _translateText(joined, targetLang);
          if (jobId != _jobId) return;
          if (translated.isNotEmpty) {
            final parts = translated.split(_batchSeparatorRx);
            if (parts.length == chunk.length) {
              for (var j = 0; j < chunk.length; j++) {
                final part = parts[j].trim();
                if (part.isNotEmpty) {
                  _translationCache[chunk[j]] = part;
                }
              }
              return;
            }
          }
          await Future.wait(
              chunk.map((entry) => _translateSingleAndCache(entry, targetLang)));
        } catch (e) {
          Logger.e('[PreTranslator] Chunk translation failed: $e');
        }
      }));
    }
  }

  static Future<void> _translateSingleAndCache(
      String entry, String targetLang) async {
    if (_translationCache.containsKey(entry)) return;
    try {
      final translated = await _translateText(entry, targetLang);
      if (translated.isNotEmpty) {
        _translationCache[entry] = translated;
      }
    } catch (e) {
      Logger.e('[PreTranslator] Failed to translate entry: $e');
    }
  }

  static Future<String> _translateText(String text, String targetLang) async {
    final uri = Uri.parse(
      'https://translate.googleapis.com/translate_a/single'
      '?client=gtx&sl=auto&tl=$targetLang&dt=t&q=${Uri.encodeComponent(text)}',
    );

    final response = await http.get(uri).timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data is List && data.isNotEmpty && data[0] is List) {
        final translations = data[0] as List;
        final result = StringBuffer();
        for (final t in translations) {
          if (t is List && t.isNotEmpty && t[0] is String) {
            result.write(t[0]);
          }
        }
        return result.toString();
      }
    }

    return '';
  }
}
