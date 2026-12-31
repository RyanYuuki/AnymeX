import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class ArtworkEntry {
  final String? logo;
  final String? backdrop;
  final String? tmdbId;
  final String? tmdbMediaType;
  final int? logoFetchedAt;
  final int? backdropFetchedAt;
  final int? negativeFetchedAt;

  const ArtworkEntry({
    this.logo,
    this.backdrop,
    this.tmdbId,
    this.tmdbMediaType,
    this.logoFetchedAt,
    this.backdropFetchedAt,
    this.negativeFetchedAt,
  });

  bool get hasLogo => logo != null && logo!.isNotEmpty;
  bool get hasBackdrop => backdrop != null && backdrop!.isNotEmpty;

  ArtworkEntry copyWith({
    String? logo,
    String? backdrop,
    String? tmdbId,
    String? tmdbMediaType,
    int? logoFetchedAt,
    int? backdropFetchedAt,
    int? negativeFetchedAt,
    bool clearNegative = false,
  }) {
    return ArtworkEntry(
      logo: logo ?? this.logo,
      backdrop: backdrop ?? this.backdrop,
      tmdbId: tmdbId ?? this.tmdbId,
      tmdbMediaType: tmdbMediaType ?? this.tmdbMediaType,
      logoFetchedAt: logoFetchedAt ?? this.logoFetchedAt,
      backdropFetchedAt: backdropFetchedAt ?? this.backdropFetchedAt,
      negativeFetchedAt:
          clearNegative ? null : (negativeFetchedAt ?? this.negativeFetchedAt),
    );
  }

  Map<String, dynamic> toJson() => {
        if (logo != null) 'l': logo,
        if (backdrop != null) 'b': backdrop,
        if (tmdbId != null) 't': tmdbId,
        if (tmdbMediaType != null) 'm': tmdbMediaType,
        if (logoFetchedAt != null) 'la': logoFetchedAt,
        if (backdropFetchedAt != null) 'ba': backdropFetchedAt,
        if (negativeFetchedAt != null) 'na': negativeFetchedAt,
      };

  factory ArtworkEntry.fromJson(Map<String, dynamic> json) {
    return ArtworkEntry(
      logo: json['l'] as String?,
      backdrop: json['b'] as String?,
      tmdbId: json['t'] as String?,
      tmdbMediaType: json['m'] as String?,
      logoFetchedAt: (json['la'] as num?)?.toInt(),
      backdropFetchedAt: (json['ba'] as num?)?.toInt(),
      negativeFetchedAt: (json['na'] as num?)?.toInt(),
    );
  }
}

class ArtworkService {
  ArtworkService._();

  static final ArtworkService instance = ArtworkService._();

  static const Duration _backdropTtl = Duration(days: 30);
  static const Duration _negativeTtl = Duration(days: 7);
  static const Duration _saveDebounce = Duration(milliseconds: 800);
  static const Duration _requestTimeout = Duration(seconds: 12);

  static const String _anizipBase = 'https://api.ani.zip/mappings';
  static const String _tmdbBase = 'https://api.themoviedb.org/3';
  static const String _tmdbImageBase = 'https://image.tmdb.org/t/p';

  final Map<String, ArtworkEntry> _cache = {};
  final Map<String, Future<ArtworkEntry?>> _inFlight = {};
  bool _loaded = false;
  Timer? _saveTimer;

  bool get isEnabled {
    if (!Get.isRegistered<Settings>()) return false;
    return Get.find<Settings>().useArtworkFetcher;
  }

  String? get _tmdbApiKey {
    final key = dotenv.env['TMDB_API_KEY']?.trim();
    if (key == null || key.isEmpty) return null;
    return key;
  }

  http.Client get _client => NetworkManager.instance.compatibleClient;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = UISettingsKeys.artworkCacheJson.get<String>('{}');
      if (raw.isEmpty || raw == '{}') return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          _cache[entry.key.toString()] = ArtworkEntry.fromJson(value);
        } else if (value is Map) {
          _cache[entry.key.toString()] =
              ArtworkEntry.fromJson(Map<String, dynamic>.from(value));
        }
      }
    } catch (_) {}
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, _persistCache);
  }

  void _persistCache() {
    try {
      final payload = <String, dynamic>{};
      for (final entry in _cache.entries) {
        payload[entry.key] = entry.value.toJson();
      }
      UISettingsKeys.artworkCacheJson.set(jsonEncode(payload));
    } catch (_) {}
  }

  void clearCache() {
    _ensureLoaded();
    _cache.clear();
    _saveTimer?.cancel();
    UISettingsKeys.artworkCacheJson.set('{}');
  }

  String _cacheKey(Media media) {
    final service = switch (media.serviceType) {
      ServicesType.anilist => 'al',
      ServicesType.mal => 'mal',
      ServicesType.simkl => 'simkl',
      ServicesType.trakt => 'trakt',
      ServicesType.kitsu => 'kitsu',
      ServicesType.mangabaka => 'mb',
      ServicesType.mangaupdates => 'mu',
      ServicesType.extensions => 'ext',
      ServicesType.offline => 'off',
    };
    return '$service:${media.mediaType.name}:${media.uniqueId}';
  }

  bool _isFresh(int? timestampMs, Duration ttl) {
    if (timestampMs == null) return false;
    final ageMs = DateTime.now().millisecondsSinceEpoch - timestampMs;
    return ageMs >= 0 && ageMs < ttl.inMilliseconds;
  }

  bool _needsLogoFetch(ArtworkEntry? entry, bool needLogo) {
    if (!needLogo) return false;
    if (entry != null && entry.hasLogo) return false;
    if (entry != null && _isFresh(entry.negativeFetchedAt, _negativeTtl)) {
      return false;
    }
    return true;
  }

  bool _needsBackdropFetch(ArtworkEntry? entry, bool needBackdrop) {
    if (!needBackdrop) return false;
    if (entry != null &&
        entry.hasBackdrop &&
        _isFresh(entry.backdropFetchedAt, _backdropTtl)) {
      return false;
    }
    if (entry != null &&
        !entry.hasBackdrop &&
        _isFresh(entry.negativeFetchedAt, _negativeTtl)) {
      return false;
    }
    return true;
  }

  ArtworkEntry? cachedArtworkFor(Media media) {
    if (!isEnabled) return null;
    final id = media.uniqueId;
    if (id.isEmpty || id == '0') return null;
    _ensureLoaded();
    return _cache[_cacheKey(media)];
  }

  Future<ArtworkEntry?> fetchArtwork(
    Media media, {
    bool needLogo = true,
    bool needBackdrop = true,
  }) {
    if (!isEnabled) return Future.value(null);
    final id = media.uniqueId;
    if (id.isEmpty || id == '0') return Future.value(null);
    if (!needLogo && !needBackdrop) return Future.value(null);

    _ensureLoaded();
    final key = _cacheKey(media);
    final existing = _cache[key];

    final fetchLogo = _needsLogoFetch(existing, needLogo);
    final fetchBackdrop = _needsBackdropFetch(existing, needBackdrop);

    if (!fetchLogo && !fetchBackdrop) {
      return Future.value(existing);
    }

    final active = _inFlight[key];
    if (active != null) return active;

    final future = _resolveArtwork(
      key: key,
      media: media,
      existing: existing,
      fetchLogo: fetchLogo,
      fetchBackdrop: fetchBackdrop,
    ).whenComplete(() {
      _inFlight.remove(key);
    });

    _inFlight[key] = future;
    return future;
  }

  Future<ArtworkEntry?> _resolveArtwork({
    required String key,
    required Media media,
    required ArtworkEntry? existing,
    required bool fetchLogo,
    required bool fetchBackdrop,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    String? logo = existing?.logo;
    String? backdrop = existing?.backdrop;
    String? tmdbId = _clean(media.mediaIds?.tmdbId) ?? existing?.tmdbId;
    String? tmdbMediaType = existing?.tmdbMediaType ?? _preferredTmdbType(media);
    String? imdbId;
    int? logoFetchedAt = existing?.logoFetchedAt;
    int? backdropFetchedAt = existing?.backdropFetchedAt;
    bool hadTransientError = false;
    bool foundAnyNew = false;

    final isAnime = media.mediaType == ItemType.anime;
    final anilistId = _clean(media.mediaIds?.anilistId) ??
        (media.serviceType.isAL ? _clean(media.uniqueId) : null);
    final malId = _clean(media.mediaIds?.malId) ??
        (media.serviceType.isMal
            ? _clean(media.uniqueId)
            : _clean(media.idMal));

    if (isAnime && (anilistId != null || malId != null)) {
      final anizip = await _fetchFromAniZip(
        anilistId: anilistId,
        malId: malId,
      );
      if (anizip.transientError) {
        hadTransientError = true;
      }
      if (anizip.tmdbId != null && tmdbId == null) {
        tmdbId = anizip.tmdbId;
      }
      if (anizip.imdbId != null) {
        imdbId = anizip.imdbId;
      }
      if (fetchLogo && (logo == null || logo.isEmpty) && anizip.logo != null) {
        logo = anizip.logo;
        logoFetchedAt = nowMs;
        foundAnyNew = true;
      }
    }

    final stillNeedLogo = fetchLogo && (logo == null || logo.isEmpty);
    final stillNeedBackdrop = fetchBackdrop &&
        (backdrop == null ||
            backdrop.isEmpty ||
            !_isFresh(existing?.backdropFetchedAt, _backdropTtl));

    final apiKey = _tmdbApiKey;
    if (apiKey != null && (stillNeedLogo || stillNeedBackdrop)) {
      if (tmdbId == null && imdbId != null) {
        final found = await _findTmdbByImdb(
          apiKey: apiKey,
          imdbId: imdbId,
          preferredType: tmdbMediaType,
        );
        if (found.transientError) hadTransientError = true;
        if (found.id != null) {
          tmdbId = found.id;
          tmdbMediaType = found.mediaType ?? tmdbMediaType;
        }
      }

      if (tmdbId == null) {
        final searched = await _searchTmdb(
          apiKey: apiKey,
          media: media,
          preferredType: tmdbMediaType,
        );
        if (searched.transientError) hadTransientError = true;
        if (searched.id != null) {
          tmdbId = searched.id;
          tmdbMediaType = searched.mediaType ?? tmdbMediaType;
        }
      }

      if (tmdbId != null) {
        final images = await _fetchTmdbImages(
          apiKey: apiKey,
          tmdbId: tmdbId,
          mediaType: tmdbMediaType ?? 'tv',
        );
        if (images.transientError) {
          hadTransientError = true;
        }
        if (stillNeedLogo && images.logo != null) {
          logo = images.logo;
          logoFetchedAt = nowMs;
          foundAnyNew = true;
        }
        if (stillNeedBackdrop && images.backdrop != null) {
          backdrop = images.backdrop;
          backdropFetchedAt = nowMs;
          foundAnyNew = true;
        }
      }
    }

    if (hadTransientError && !foundAnyNew) {
      return existing;
    }

    final missingRequestedLogo = fetchLogo && (logo == null || logo.isEmpty);
    final missingRequestedBackdrop =
        fetchBackdrop && (backdrop == null || backdrop.isEmpty);

    final updated = ArtworkEntry(
      logo: logo,
      backdrop: backdrop,
      tmdbId: tmdbId,
      tmdbMediaType: tmdbMediaType,
      logoFetchedAt: logoFetchedAt,
      backdropFetchedAt: backdropFetchedAt,
      negativeFetchedAt: hadTransientError
          ? existing?.negativeFetchedAt
          : ((missingRequestedLogo || missingRequestedBackdrop) ? nowMs : null),
    );

    _cache[key] = updated;
    _scheduleSave();
    return updated;
  }

  Future<({String? logo, String? tmdbId, String? imdbId, bool transientError})>
      _fetchFromAniZip({
    String? anilistId,
    String? malId,
  }) async {
    final param =
        anilistId != null ? 'anilist_id=$anilistId' : 'mal_id=$malId';
    final uri = Uri.parse('$_anizipBase?$param');

    try {
      final response = await _client.get(uri).timeout(_requestTimeout);
      if (_isTransientStatus(response.statusCode)) {
        return (logo: null, tmdbId: null, imdbId: null, transientError: true);
      }
      if (response.statusCode != 200 || response.body.isEmpty) {
        return (logo: null, tmdbId: null, imdbId: null, transientError: false);
      }

      final dynamic data = jsonDecode(response.body);
      if (data is! Map) {
        return (logo: null, tmdbId: null, imdbId: null, transientError: false);
      }

      String? tmdbId;
      String? imdbId;
      final mappings = data['mappings'];
      if (mappings is Map) {
        tmdbId = _clean(mappings['themoviedb_id']);
        imdbId = _clean(mappings['imdb_id']);
      }

      String? logo;
      final images = data['images'];
      if (images is List) {
        for (final item in images) {
          if (item is! Map) continue;
          final coverType = item['coverType']?.toString().toLowerCase();
          if (coverType == 'clearlogo') {
            final url = _clean(item['url']);
            if (url != null) {
              logo = url;
              break;
            }
          }
        }
      }

      return (
        logo: logo,
        tmdbId: tmdbId,
        imdbId: imdbId,
        transientError: false,
      );
    } catch (_) {
      return (logo: null, tmdbId: null, imdbId: null, transientError: true);
    }
  }

  Future<({String? id, String? mediaType, bool transientError})>
      _findTmdbByImdb({
    required String apiKey,
    required String imdbId,
    String? preferredType,
  }) async {
    final uri = Uri.parse(
      '$_tmdbBase/find/${Uri.encodeComponent(imdbId)}?api_key=$apiKey&external_source=imdb_id',
    );
    try {
      final response = await _client.get(uri).timeout(_requestTimeout);
      if (_isTransientStatus(response.statusCode)) {
        return (id: null, mediaType: null, transientError: true);
      }
      if (response.statusCode != 200 || response.body.isEmpty) {
        return (id: null, mediaType: null, transientError: false);
      }
      final dynamic data = jsonDecode(response.body);
      if (data is! Map) {
        return (id: null, mediaType: null, transientError: false);
      }

      final tvResults = data['tv_results'];
      final movieResults = data['movie_results'];
      final preferMovie = preferredType == 'movie';

      if (preferMovie && movieResults is List && movieResults.isNotEmpty) {
        final id = _clean(movieResults.first['id']);
        if (id != null) {
          return (id: id, mediaType: 'movie', transientError: false);
        }
      }
      if (tvResults is List && tvResults.isNotEmpty) {
        final id = _clean(tvResults.first['id']);
        if (id != null) {
          return (id: id, mediaType: 'tv', transientError: false);
        }
      }
      if (movieResults is List && movieResults.isNotEmpty) {
        final id = _clean(movieResults.first['id']);
        if (id != null) {
          return (id: id, mediaType: 'movie', transientError: false);
        }
      }

      return (id: null, mediaType: null, transientError: false);
    } catch (_) {
      return (id: null, mediaType: null, transientError: true);
    }
  }

  Future<({String? id, String? mediaType, bool transientError})> _searchTmdb({
    required String apiKey,
    required Media media,
    String? preferredType,
  }) async {
    final query = _searchQueryFor(media);
    if (query == null) {
      return (id: null, mediaType: null, transientError: false);
    }

    final uri = Uri.parse(
      '$_tmdbBase/search/multi?api_key=$apiKey&query=${Uri.encodeQueryComponent(query)}&include_adult=false',
    );
    try {
      final response = await _client.get(uri).timeout(_requestTimeout);
      if (_isTransientStatus(response.statusCode)) {
        return (id: null, mediaType: null, transientError: true);
      }
      if (response.statusCode != 200 || response.body.isEmpty) {
        return (id: null, mediaType: null, transientError: false);
      }
      final dynamic data = jsonDecode(response.body);
      if (data is! Map) {
        return (id: null, mediaType: null, transientError: false);
      }

      final results = data['results'];
      if (results is! List || results.isEmpty) {
        return (id: null, mediaType: null, transientError: false);
      }

      final targetType = preferredType ?? 'tv';
      Map? preferredMatch;
      Map? fallbackMatch;

      for (final item in results) {
        if (item is! Map) continue;
        final mt = item['media_type']?.toString();
        if (mt != 'tv' && mt != 'movie') continue;
        if (mt == targetType && preferredMatch == null) {
          preferredMatch = item;
        }
        fallbackMatch ??= item;
      }

      final chosen = preferredMatch ?? fallbackMatch;
      if (chosen == null) {
        return (id: null, mediaType: null, transientError: false);
      }

      return (
        id: _clean(chosen['id']),
        mediaType: _clean(chosen['media_type']) ?? targetType,
        transientError: false,
      );
    } catch (_) {
      return (id: null, mediaType: null, transientError: true);
    }
  }

  Future<({String? logo, String? backdrop, bool transientError})>
      _fetchTmdbImages({
    required String apiKey,
    required String tmdbId,
    required String mediaType,
  }) async {
    final uri = Uri.parse(
      '$_tmdbBase/$mediaType/$tmdbId/images?api_key=$apiKey&include_image_language=en,null',
    );
    try {
      final response = await _client.get(uri).timeout(_requestTimeout);
      if (_isTransientStatus(response.statusCode)) {
        return (logo: null, backdrop: null, transientError: true);
      }
      if (response.statusCode != 200 || response.body.isEmpty) {
        return (logo: null, backdrop: null, transientError: false);
      }

      final dynamic data = jsonDecode(response.body);
      if (data is! Map) {
        return (logo: null, backdrop: null, transientError: false);
      }

      final logo = _pickTmdbLogo(data['logos']);
      final backdrop = _pickTmdbBackdrop(data['backdrops']);

      return (logo: logo, backdrop: backdrop, transientError: false);
    } catch (_) {
      return (logo: null, backdrop: null, transientError: true);
    }
  }

  String? _pickTmdbLogo(dynamic logos) {
    if (logos is! List || logos.isEmpty) return null;
    String? enPath;
    String? firstPath;

    for (final item in logos) {
      if (item is! Map) continue;
      final path = _clean(item['file_path']);
      if (path == null) continue;
      firstPath ??= path;
      if (item['iso_639_1']?.toString() == 'en') {
        enPath = path;
        break;
      }
    }

    final selected = enPath ?? firstPath;
    if (selected == null) return null;
    return '$_tmdbImageBase/w500$selected';
  }

  String? _pickTmdbBackdrop(dynamic backdrops) {
    if (backdrops is! List || backdrops.isEmpty) return null;
    String? textlessPath;
    double textlessVotes = -1;
    String? fallbackPath;
    double fallbackVotes = -1;

    for (final item in backdrops) {
      if (item is! Map) continue;
      final path = _clean(item['file_path']);
      if (path == null) continue;
      final votes = (item['vote_average'] as num?)?.toDouble() ?? 0.0;
      final isTextless = item['iso_639_1'] == null;

      if (isTextless) {
        if (textlessPath == null || votes > textlessVotes) {
          textlessPath = path;
          textlessVotes = votes;
        }
      } else if (fallbackPath == null || votes > fallbackVotes) {
        fallbackPath = path;
        fallbackVotes = votes;
      }
    }

    final selected = textlessPath ?? fallbackPath;
    if (selected == null) return null;
    final size = _isMobile ? 'w1280' : 'original';
    return '$_tmdbImageBase/$size$selected';
  }

  String _preferredTmdbType(Media media) {
    final normalizedType = media.type.toUpperCase();
    if (normalizedType == 'MOVIE' || media.id.endsWith('*MOVIE')) {
      return 'movie';
    }
    return 'tv';
  }

  String? _searchQueryFor(Media media) {
    return _clean(media.englishTitle) ??
        _clean(media.romajiTitle) ??
        _clean(media.title);
  }

  bool _isTransientStatus(int statusCode) {
    return statusCode == 429 || statusCode >= 500;
  }

  String? _clean(dynamic value) {
    final s = value?.toString().trim();
    if (s == null || s.isEmpty || s == '0' || s == '?' || s == '??') {
      return null;
    }
    return s;
  }
}
