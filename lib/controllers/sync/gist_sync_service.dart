import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class GistProgressEntry {
  final String mediaId;
  final String? malId;
  final String mediaType;
  final String? serviceType;
  final String? episodeNumber;
  final int? timestampMs;
  final int? durationMs;
  final double? chapterNumber;
  final int? pageNumber;
  final int? totalPages;
  final double? scrollOffset;
  final double? maxScrollOffset;
  final int updatedAt;

  const GistProgressEntry({
    required this.mediaId,
    this.malId,
    required this.mediaType,
    this.serviceType,
    this.episodeNumber,
    this.timestampMs,
    this.durationMs,
    this.chapterNumber,
    this.pageNumber,
    this.totalPages,
    this.scrollOffset,
    this.maxScrollOffset,
    required this.updatedAt,
  });

  factory GistProgressEntry.fromJson(Map<String, dynamic> j) =>
      GistProgressEntry(
        mediaId: j['mediaId'] as String,
        malId: j['malId'] as String?,
        mediaType: j['mediaType'] as String,
        serviceType: j['serviceType'] as String?,
        episodeNumber: j['episodeNumber'] as String?,
        timestampMs: j['timestampMs'] as int?,
        durationMs: j['durationMs'] as int?,
        chapterNumber: (j['chapterNumber'] as num?)?.toDouble(),
        pageNumber: j['pageNumber'] as int?,
        totalPages: j['totalPages'] as int?,
        scrollOffset: (j['scrollOffset'] as num?)?.toDouble(),
        maxScrollOffset: (j['maxScrollOffset'] as num?)?.toDouble(),
        updatedAt: j['updatedAt'] as int,
      );

  Map<String, dynamic> toJson() => {
        'mediaId': mediaId,
        if (malId != null) 'malId': malId,
        'mediaType': mediaType,
        if (serviceType != null) 'serviceType': serviceType,
        if (episodeNumber != null) 'episodeNumber': episodeNumber,
        if (timestampMs != null) 'timestampMs': timestampMs,
        if (durationMs != null) 'durationMs': durationMs,
        if (chapterNumber != null) 'chapterNumber': chapterNumber,
        if (pageNumber != null) 'pageNumber': pageNumber,
        if (totalPages != null) 'totalPages': totalPages,
        if (scrollOffset != null) 'scrollOffset': scrollOffset,
        if (maxScrollOffset != null) 'maxScrollOffset': maxScrollOffset,
        'updatedAt': updatedAt,
      };
}


/// Parses a GitHub "get gist" response off the UI thread.
Map<String, dynamic> _parseGistBody(Map<String, dynamic> args) {
  final fileName = args['fileName'] as String;
  final data = json.decode(args['body'] as String) as Map<String, dynamic>;
  final file =
      (data['files'] as Map<String, dynamic>?)?[fileName] as Map<String, dynamic>?;
  final content = (file?['content'] as String?) ?? '';
  final raw = content.trim().isEmpty
      ? <String, dynamic>{}
      : json.decode(content) as Map<String, dynamic>;
  return {
    'raw': raw,
    'content': content,
    'updatedAt': data['updated_at'] as String?,
    'size': (file?['size'] as num?)?.toInt() ?? content.length,
  };
}

Map<String, dynamic> _decodeJsonMap(String content) {
  if (content.trim().isEmpty) return <String, dynamic>{};
  return json.decode(content) as Map<String, dynamic>;
}

/// Builds the PATCH body (one entry per line content) off the UI thread.
String _buildGistPatchBody(Map<String, dynamic> args) {
  final data = Map<String, dynamic>.from(args['data'] as Map);
  final entries = data.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  String content;
  if (entries.isEmpty) {
    content = '{}';
  } else {
    final buffer = StringBuffer('{\n');
    for (var i = 0; i < entries.length; i++) {
      final isLast = i == entries.length - 1;
      buffer.write(
          '  ${json.encode(entries[i].key)}: ${json.encode(entries[i].value)}${isLast ? '' : ','}\n');
    }
    buffer.write('}');
    content = buffer.toString();
  }
  return json.encode({
    'files': {
      args['fileName'] as String: {'content': content},
    },
  });
}

class GistMetadata {
  final String? etag;
  final String? updatedAt;
  final int sizeBytes;
  const GistMetadata({this.etag, this.updatedAt, this.sizeBytes = 0});
}

class _GistCache {
  final String gistId;
  final String etag;
  final String content;
  final String? updatedAt;
  final int size;
  const _GistCache(this.gistId, this.etag, this.content, this.updatedAt, this.size);
}

enum GistRemoveResult { removed, notFound, failed }

const _kRequestTimeout = Duration(seconds: 10);
const _kRetryDelay = Duration(seconds: 2);

bool _isOfflineError(Object e) {
  final msg = e.toString();
  return msg.contains('SocketException') ||
      msg.contains('Failed host lookup') ||
      msg.contains('Network is unreachable');
}

Future<http.Response> _withRetry(
  Future<http.Response> Function() attempt,
  String label,
) async {
  try {
    final resp = await attempt().timeout(_kRequestTimeout);
    if (resp.statusCode < 500) return resp;
    Logger.i('[GistSync] $label returned ${resp.statusCode}, retrying…');
  } catch (e) {
    if (_isOfflineError(e)) rethrow;
    Logger.i('[GistSync] $label failed ($e), retrying…');
  }
  await Future<void>.delayed(_kRetryDelay);
  return attempt().timeout(_kRequestTimeout);
}

Future<http.Response> _resilientGet(
  Uri uri,
  Map<String, String> headers,
) =>
    _withRetry(() => http.get(uri, headers: headers), 'GET ${uri.path}');

Future<http.Response> _resilientPost(
  Uri uri,
  Map<String, String> headers, {
  String? body,
}) =>
    _withRetry(
      () => http.post(uri, headers: headers, body: body),
      'POST ${uri.path}',
    );

Future<http.Response> _resilientPatch(
  Uri uri,
  Map<String, String> headers, {
  String? body,
}) =>
    _withRetry(
      () => http.patch(uri, headers: headers, body: body),
      'PATCH ${uri.path}',
    );

Future<http.Response> _resilientDelete(
  Uri uri,
  Map<String, String> headers,
) =>
    _withRetry(() => http.delete(uri, headers: headers), 'DELETE ${uri.path}');

class GistSyncService {
  static const _fileName = 'anymex_progress.json';
  static const _apiBase = 'https://api.github.com';

  static final GistSyncService _instance = GistSyncService._();
  factory GistSyncService() => _instance;
  GistSyncService._();

  String? _token;
  String? _gistId;
  _GistCache? _cache;

  bool get isReady => _token != null && _token!.isNotEmpty;

  void setToken(String token) {
    _token = token.trim();
    _gistId = null;
    _cache = null;
    Logger.i('[GistSync] Token set');
  }

  void clear() {
    _token = null;
    _gistId = null;
    _cache = null;
    Logger.i('[GistSync] Cleared');
  }

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $_token',
        'Accept': 'application/vnd.github+json',
        'Content-Type': 'application/json',
      };

  Future<String?> _findExistingGistId() async {
    if (_gistId != null) return _gistId;
    try {
      Uri? nextPage = Uri.parse('$_apiBase/gists?per_page=100');
      int pageLimit = 10; // safety cap

      while (nextPage != null && pageLimit-- > 0) {
        final resp = await _resilientGet(nextPage, _headers);
        if (resp.statusCode != 200) {
          Logger.e('[GistSync] List gists failed: ${resp.statusCode}');
          return null;
        }

        final list = json.decode(resp.body) as List<dynamic>;
        for (final g in list) {
          final files = g['files'] as Map<String, dynamic>? ?? const {};
          if (files.containsKey(_fileName)) {
            _gistId = g['id'] as String;
            Logger.i('[GistSync] Found existing gist: $_gistId');
            return _gistId;
          }
        }

        nextPage = _parseNextLink(resp.headers['link']);
      }
    } catch (e) {
      if (_isOfflineError(e)) rethrow;
      Logger.e('[GistSync] _findExistingGistId: $e');
    }
    return null;
  }

  Uri? _parseNextLink(String? linkHeader) {
    if (linkHeader == null || linkHeader.isEmpty) return null;
    for (final part in linkHeader.split(',')) {
      final segments = part.trim().split(';');
      if (segments.length == 2 && segments[1].trim() == 'rel="next"') {
        final url = segments[0].trim();
        if (url.startsWith('<') && url.endsWith('>')) {
          return Uri.tryParse(url.substring(1, url.length - 1));
        }
      }
    }
    return null;
  }

  Future<String?> _ensureGistId() async {
    try {
      final existing = await _findExistingGistId();
      if (existing != null) return existing;
    } catch (e) {
      if (_isOfflineError(e)) {
        Logger.d('[GistSync] Offline, skipping gist lookup/create');
        return null;
      }
      rethrow;
    }
    try {
      final create = await _resilientPost(
        Uri.parse('$_apiBase/gists'),
        _headers,
        body: json.encode({
          'description': 'AnymeX progress sync',
          'public': false,
          'files': {
            _fileName: {'content': '{}'},
          },
        }),
      );
      if (create.statusCode == 201) {
        final data = json.decode(create.body) as Map<String, dynamic>;
        _gistId = data['id'] as String;
        Logger.i('[GistSync] Created new gist: $_gistId');
        return _gistId;
      }
      Logger.e('[GistSync] Create gist failed: ${create.statusCode}');
    } catch (e) {
      Logger.e('[GistSync] _ensureGistId: $e');
    }
    return null;
  }

  /// Conditional GET of the gist. Sends `If-None-Match` when a cached copy (or
  /// persisted [knownEtag] with [needRaw] false) exists so an unchanged gist
  /// costs a 304 (no body, no rate-limit hit).
  /// Returns `null` on failure. With [needRaw] false a 304 skips decoding.
  Future<({Map<String, dynamic> raw, GistMetadata meta})?> _fetchSnapshot(
    String gistId, {
    bool needRaw = true,
    String? knownEtag,
  }) async {
    final cached = _cache?.gistId == gistId ? _cache : null;
    final conditionalEtag =
        cached?.etag ?? (!needRaw && knownEtag != null && knownEtag.isNotEmpty ? knownEtag : null);
    final headers = {..._headers};
    if (conditionalEtag != null) headers['If-None-Match'] = conditionalEtag;

    final resp = await _resilientGet(
      Uri.parse('$_apiBase/gists/$gistId'),
      headers,
    );

    if (resp.statusCode == 304) {
      if (cached != null) {
        final raw = needRaw
            ? await compute(_decodeJsonMap, cached.content)
            : <String, dynamic>{};
        return (
          raw: raw,
          meta: GistMetadata(
            etag: cached.etag,
            updatedAt: cached.updatedAt,
            sizeBytes: cached.size,
          ),
        );
      }
      if (!needRaw && conditionalEtag != null) {
        return (
          raw: <String, dynamic>{},
          meta: GistMetadata(etag: conditionalEtag),
        );
      }
    }

    if (resp.statusCode != 200) {
      if (resp.statusCode == 404) {
        _gistId = null;
        _cache = null;
      }
      return null;
    }

    final parsed = await compute(
        _parseGistBody, {'body': resp.body, 'fileName': _fileName});
    final etag = resp.headers['etag'];
    final meta = GistMetadata(
      etag: etag,
      updatedAt: parsed['updatedAt'] as String?,
      sizeBytes: parsed['size'] as int,
    );
    _cache = etag == null
        ? null
        : _GistCache(gistId, etag, parsed['content'] as String,
            meta.updatedAt, meta.sizeBytes);
    return (raw: parsed['raw'] as Map<String, dynamic>, meta: meta);
  }

  Future<Map<String, dynamic>> _downloadRawByGistId(String gistId) async {
    final snap = await _fetchSnapshot(gistId);
    return snap?.raw ?? {};
  }

  /// Cheap change-detection info for the sync gist (ETag / updated_at / size).
  /// Returns `null` if the gist does not exist or the request failed.
  Future<GistMetadata?> fetchMetadata({String? knownEtag}) async {
    if (!isReady) throw StateError('Sync service is not ready.');
    try {
      final gistId = await _findExistingGistId();
      if (gistId == null) return null;
      final snap = await _fetchSnapshot(
        gistId,
        needRaw: false,
        knownEtag: knownEtag,
      );
      return snap?.meta;
    } catch (e) {
      Logger.e('[GistSync] fetchMetadata: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> _downloadRaw({int retryAttempt = 0}) async {
    try {
      final gistId = await _ensureGistId();
      if (gistId == null) return {};
      final data = await _downloadRawByGistId(gistId);
      if (_gistId == null && retryAttempt < 1) {
        return _downloadRaw(retryAttempt: retryAttempt + 1);
      }
      return data;
    } catch (e) {
      Logger.e('[GistSync] _downloadRaw: $e');
      return {};
    }
  }

  Future<Map<String, dynamic>> downloadRaw() async {
    if (!isReady) throw StateError('Sync service is not ready.');
    return _downloadRaw();
  }

  Future<Map<String, dynamic>?> downloadRawIfExists() async {
    if (!isReady) throw StateError('Sync service is not ready.');
    try {
      final gistId = await _findExistingGistId();
      if (gistId == null) return null;
      final data = await _downloadRawByGistId(gistId);
      if (_gistId == null) return null;
      return data;
    } catch (e) {
      Logger.e('[GistSync] downloadRawIfExists: $e');
      return null;
    }
  }

  Future<bool> hasSyncGist() async {
    if (!isReady) throw StateError('Sync service is not ready.');
    try {
      return await _findExistingGistId() != null;
    } catch (e) {
      Logger.e('[GistSync] hasSyncGist: $e');
      return false;
    }
  }

  Future<String?> syncGistHtmlUrl({bool createIfMissing = false, int retryAttempt = 0}) async {
    if (!isReady) throw StateError('Sync service is not ready.');
    try {
      final gistId =
          createIfMissing ? await _ensureGistId() : await _findExistingGistId();
      if (gistId == null) return null;

      final resp = await _resilientGet(
        Uri.parse('$_apiBase/gists/$gistId'),
        _headers,
      );
      if (resp.statusCode != 200) {
        if (resp.statusCode == 404) {
          _gistId = null;
          if (createIfMissing && retryAttempt < 1) {
            return syncGistHtmlUrl(createIfMissing: true, retryAttempt: retryAttempt + 1);
          }
        }
        Logger.e('[GistSync] Fetch gist URL failed: ${resp.statusCode}');
        return null;
      }

      final raw = json.decode(resp.body);
      if (raw is! Map<String, dynamic>) return null;

      final htmlUrl = (raw['html_url'] as String?)?.trim();
      if (htmlUrl != null && htmlUrl.isNotEmpty) return htmlUrl;

      final owner =
          (raw['owner'] as Map<String, dynamic>?)?['login'] as String?;
      if (owner != null && owner.isNotEmpty) {
        return 'https://gist.github.com/$owner/$gistId';
      }
    } catch (e) {
      Logger.e('[GistSync] syncGistHtmlUrl: $e');
    }
    return null;
  }

  Future<void> _upload(Map<String, dynamic> data, {int retryAttempt = 0}) async {
    try {
      final gistId = await _ensureGistId();
      if (gistId == null) return;

      final body = await compute(
          _buildGistPatchBody, {'data': data, 'fileName': _fileName});
      final resp = await _resilientPatch(
        Uri.parse('$_apiBase/gists/$gistId'),
        _headers,
        body: body,
      );
      if (resp.statusCode != 200) {
        _cache = null;
        if (resp.statusCode == 404) {
          _gistId = null;
          if (retryAttempt < 1) {
            return _upload(data, retryAttempt: retryAttempt + 1);
          }
        }
        Logger.e('[GistSync] Upload failed: ${resp.statusCode}');
        return;
      }

      // Refresh the conditional-GET cache from the PATCH response so the next
      // sync can check ETag instead of re-downloading our own upload.
      final etag = resp.headers['etag'];
      if (etag == null) {
        _cache = null;
        return;
      }
      try {
        final parsed = await compute(
            _parseGistBody, {'body': resp.body, 'fileName': _fileName});
        _cache = _GistCache(gistId, etag, parsed['content'] as String,
            parsed['updatedAt'] as String?, parsed['size'] as int);
      } catch (_) {
        _cache = null;
      }
    } catch (e) {
      Logger.e('[GistSync] _upload: $e');
    }
  }

  Future<void> uploadRaw(Map<String, dynamic> data) async {
    if (!isReady) throw StateError('Sync service is not ready.');
    await _upload(data);
  }

  Future<Map<String, dynamic>> syncNow({int retryAttempt = 0}) async {
    if (!isReady) throw StateError('Sync service is not ready.');

    final gistId = await _ensureGistId();
    if (gistId == null) {
      throw Exception('Unable to create or locate the AnymeX sync gist.');
    }

    final snap = await _fetchSnapshot(gistId);
    if (snap == null) {
      if (_gistId == null && retryAttempt < 1) {
        return syncNow(retryAttempt: retryAttempt + 1);
      }
      throw Exception('GitHub request for the sync gist failed.');
    }
    return snap.raw;
  }

  Future<bool> deleteSyncGist() async {
    if (!isReady) throw StateError('Sync service is not ready.');

    final gistId = await _findExistingGistId();
    if (gistId == null) return false;

    final resp = await _resilientDelete(
      Uri.parse('$_apiBase/gists/$gistId'),
      _headers,
    );

    if (resp.statusCode == 204) {
      Logger.i('[GistSync] Deleted gist: $gistId');
      _gistId = null;
      _cache = null;
      return true;
    }

    if (resp.statusCode == 404) {
      Logger.i('[GistSync] Gist not found while deleting: $gistId');
      _gistId = null;
      return false;
    }

    throw Exception('Delete gist failed: HTTP ${resp.statusCode}.');
  }

  Future<bool> upsert(GistProgressEntry entry) async {
    if (!isReady) return false;
    try {
      final raw = await _downloadRaw();
      final isV2 = raw['progress'] is Map;
      final targetMap = isV2 ? (raw['progress'] as Map<String, dynamic>) : raw;

      final existing = targetMap[entry.mediaId] as Map<String, dynamic>?;

      if (existing != null &&
          (existing['updatedAt'] as int? ?? 0) >= entry.updatedAt) {
        Logger.i('[GistSync] Remote already newer for ${entry.mediaId}');
        return true;
      }

      targetMap[entry.mediaId] = entry.toJson();
      if (entry.malId != null && entry.malId!.isNotEmpty) {
        targetMap[entry.malId!] = entry.toJson();
      }

      await _upload(raw);
      Logger.i('[GistSync] Upserted ${entry.mediaId}');
      return true;
    } catch (e) {
      Logger.e('[GistSync] upsert: $e');
      return false;
    }
  }

  Future<GistRemoveResult> remove(String mediaId, {String? malId}) async {
    if (!isReady) return GistRemoveResult.failed;
    try {
      final raw = await _downloadRaw();
      bool changed = false;

      if (raw['progress'] is Map) {
        final progressMap = raw['progress'] as Map;
        if (progressMap.remove(mediaId) != null) changed = true;
        if (malId != null && malId.isNotEmpty && progressMap.remove(malId) != null) {
          changed = true;
        }
      }

      if (raw.remove(mediaId) != null) changed = true;
      if (malId != null && malId.isNotEmpty && raw.remove(malId) != null) {
        changed = true;
      }

      if (changed) {
        await _upload(raw);
        Logger.i('[GistSync] Removed $mediaId');
        return GistRemoveResult.removed;
      }
      return GistRemoveResult.notFound;
    } catch (e) {
      Logger.e('[GistSync] remove: $e');
      return GistRemoveResult.failed;
    }
  }

  Future<GistProgressEntry?> fetch(String mediaId, {String? malId}) async {
    if (!isReady) return null;
    try {
      final raw = await _downloadRaw();
      Map<String, dynamic>? found;

      if (raw['progress'] is Map) {
        final p = raw['progress'] as Map;
        found = p[mediaId] as Map<String, dynamic>?;
        if (found == null && malId != null && malId.isNotEmpty) {
          found = p[malId] as Map<String, dynamic>?;
        }
      }

      found ??= raw[mediaId] as Map<String, dynamic>?;
      if (found == null && malId != null && malId.isNotEmpty) {
        found = raw[malId] as Map<String, dynamic>?;
      }

      if (found == null) return null;
      return GistProgressEntry.fromJson(found);
    } catch (e) {
      Logger.e('[GistSync] fetch: $e');
      return null;
    }
  }
}
