import 'dart:async';
import 'dart:convert';
import 'dart:io';

const String defaultSubtitleUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

final RegExp _vttTimestampMapLine = RegExp(
  r'^\s*X-TIMESTAMP-MAP\s*[:=].*$',
  caseSensitive: false,
);
final RegExp _cueTimingLine = RegExp(
  r'(?:\d{1,2}:)?\d{2}:\d{2}[,.]\d{3}\s*-->\s*(?:\d{1,2}:)?\d{2}:\d{2}[,.]\d{3}',
);
final RegExp _htmlErrorPage = RegExp(
  r'^\s*(?:<!doctype\s+html|<html\b|<head\b|<body\b)',
  caseSensitive: false,
);
final RegExp _englishTrackWord = RegExp(
  r'\b(?:english|eng)\b',
  caseSensitive: false,
);

class SubtitleFetchResult {
  final String? content;
  final int? statusCode;
  final String? errorMessage;

  const SubtitleFetchResult({
    this.content,
    this.statusCode,
    this.errorMessage,
  });

  bool get isSuccess => content != null && content!.isNotEmpty;
  bool get isNotFound => statusCode == HttpStatus.notFound || statusCode == HttpStatus.gone;
}

bool isEnglishSubtitleLabel(String? label) {
  if (label == null || label.trim().isEmpty) return false;
  return _englishTrackWord.hasMatch(label);
}

int compareSubtitleLabels(String? a, String? b) {
  final aTrim = (a ?? '').trim();
  final bTrim = (b ?? '').trim();
  if (aTrim.isEmpty && bTrim.isEmpty) return 0;
  if (aTrim.isEmpty) return 1;
  if (bTrim.isEmpty) return -1;

  int rank(String label) {
    final lower = label.toLowerCase();
    if (lower == 'english') return 0;
    if (lower.startsWith('english')) return 1;
    if (isEnglishSubtitleLabel(label)) return 2;
    return 3;
  }

  final rankDiff = rank(aTrim).compareTo(rank(bTrim));
  if (rankDiff != 0) return rankDiff;
  return aTrim.toLowerCase().compareTo(bTrim.toLowerCase());
}

String decodeSubtitleBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } catch (_) {
    try {
      return latin1.decode(bytes);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}

String normalizeSubtitleContent(String raw) {
  var text = raw;
  if (text.startsWith('\uFEFF')) {
    text = text.substring(1);
  }
  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  final trimmedStart = text.trimLeft();
  if (trimmedStart.startsWith('WEBVTT')) {
    final lines = text.split('\n');
    final out = <String>[];
    var inHeader = true;
    for (final line in lines) {
      if (inHeader) {
        if (line.trim().isEmpty) {
          inHeader = false;
          out.add(line);
          continue;
        }
        if (_vttTimestampMapLine.hasMatch(line)) {
          continue;
        }
      }
      out.add(line);
    }
    text = out.join('\n');
  }

  return text;
}

bool looksLikeSubtitleContent(String content) {
  final trimmed = content.trim();
  if (trimmed.isEmpty) return false;
  if (_htmlErrorPage.hasMatch(trimmed)) {
    return false;
  }
  if (trimmed.startsWith('WEBVTT')) return true;
  if (trimmed.contains('[Script Info]') || trimmed.contains('Dialogue:')) {
    return true;
  }
  return _cueTimingLine.hasMatch(trimmed);
}

Future<SubtitleFetchResult> fetchSubtitleContentWithResult(
  String url, {
  Map<String, String>? headers,
  Duration timeout = const Duration(seconds: 12),
}) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return const SubtitleFetchResult(errorMessage: 'Invalid subtitle URL');
  }

  final client = HttpClient();
  client.connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    request.followRedirects = true;
    request.maxRedirects = 5;

    var hasUserAgent = false;
    if (headers != null) {
      headers.forEach((key, value) {
        final lower = key.toLowerCase();
        if (lower == 'host' ||
            lower == 'content-length' ||
            lower == 'connection' ||
            lower == 'accept-encoding') {
          return;
        }
        if (lower == 'user-agent') {
          hasUserAgent = true;
        }
        if (value.isNotEmpty) {
          request.headers.set(key, value);
        }
      });
    }
    if (!hasUserAgent) {
      request.headers.set(HttpHeaders.userAgentHeader, defaultSubtitleUserAgent);
    }

    final response = await request.close().timeout(timeout);
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      await response.drain<void>();
      return SubtitleFetchResult(
        statusCode: status,
        errorMessage: 'HTTP $status',
      );
    }

    final chunks = <int>[];
    await for (final chunk in response.timeout(timeout)) {
      chunks.addAll(chunk);
    }

    final normalized = normalizeSubtitleContent(decodeSubtitleBytes(chunks));
    if (!looksLikeSubtitleContent(normalized)) {
      return SubtitleFetchResult(
        statusCode: status,
        errorMessage: 'Invalid subtitle response',
      );
    }
    return SubtitleFetchResult(content: normalized, statusCode: status);
  } on TimeoutException {
    return const SubtitleFetchResult(errorMessage: 'Timed out');
  } catch (e) {
    return SubtitleFetchResult(errorMessage: e.toString());
  } finally {
    client.close(force: true);
  }
}

Future<String?> fetchSubtitleContent(
  String url, {
  Map<String, String>? headers,
  Duration timeout = const Duration(seconds: 12),
}) async {
  final result = await fetchSubtitleContentWithResult(
    url,
    headers: headers,
    timeout: timeout,
  );
  return result.content;
}
