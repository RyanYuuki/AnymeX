import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:crypto/crypto.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalFolderMetadata {
  final String folderPath;
  final String? displayTitle;
  final String? posterUrl;
  final String? localCoverPath;
  final String? mediaId;
  final String? idMal;
  final String? serviceType;
  final bool isManualOverride;
  final bool isNegativeMiss;
  final int checkedAtMs;

  const LocalFolderMetadata({
    required this.folderPath,
    this.displayTitle,
    this.posterUrl,
    this.localCoverPath,
    this.mediaId,
    this.idMal,
    this.serviceType,
    this.isManualOverride = false,
    this.isNegativeMiss = false,
    this.checkedAtMs = 0,
  });

  /// Returns a local cached/picked image path if it exists on disk, else the remote URL.
  String? get effectiveImage {
    final local = localCoverPath?.trim();
    if (local != null && local.isNotEmpty && File(local).existsSync()) {
      return local;
    }
    final remote = posterUrl?.trim();
    if (remote != null && remote.isNotEmpty && remote != '?') {
      return remote;
    }
    return null;
  }

  bool get hasValidMediaId {
    final id = mediaId?.trim() ?? '';
    return id.isNotEmpty && id != '0' && id != '?';
  }

  LocalFolderMetadata copyWith({
    String? displayTitle,
    String? posterUrl,
    String? localCoverPath,
    String? mediaId,
    String? idMal,
    String? serviceType,
    bool? isManualOverride,
    bool? isNegativeMiss,
    int? checkedAtMs,
  }) {
    return LocalFolderMetadata(
      folderPath: folderPath,
      displayTitle: displayTitle ?? this.displayTitle,
      posterUrl: posterUrl ?? this.posterUrl,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      mediaId: mediaId ?? this.mediaId,
      idMal: idMal ?? this.idMal,
      serviceType: serviceType ?? this.serviceType,
      isManualOverride: isManualOverride ?? this.isManualOverride,
      isNegativeMiss: isNegativeMiss ?? this.isNegativeMiss,
      checkedAtMs: checkedAtMs ?? this.checkedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'folderPath': folderPath,
        if (displayTitle != null) 'displayTitle': displayTitle,
        if (posterUrl != null) 'posterUrl': posterUrl,
        if (localCoverPath != null) 'localCoverPath': localCoverPath,
        if (mediaId != null) 'mediaId': mediaId,
        if (idMal != null) 'idMal': idMal,
        if (serviceType != null) 'serviceType': serviceType,
        'isManualOverride': isManualOverride,
        'isNegativeMiss': isNegativeMiss,
        'checkedAtMs': checkedAtMs,
      };

  factory LocalFolderMetadata.fromJson(Map<String, dynamic> json) {
    return LocalFolderMetadata(
      folderPath: json['folderPath']?.toString() ?? '',
      displayTitle: json['displayTitle']?.toString(),
      posterUrl: json['posterUrl']?.toString(),
      localCoverPath: json['localCoverPath']?.toString(),
      mediaId: json['mediaId']?.toString(),
      idMal: json['idMal']?.toString(),
      serviceType: json['serviceType']?.toString(),
      isManualOverride: json['isManualOverride'] == true,
      isNegativeMiss: json['isNegativeMiss'] == true,
      checkedAtMs: (json['checkedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class LocalFolderWatchedInfo {
  final int watched;
  final int? total;

  const LocalFolderWatchedInfo({
    required this.watched,
    this.total,
  });
}

/// Resolves and caches series titles, posters, media IDs, and watched progress
/// for local AnymeX Downloader folders without writing files into video folders.
class LocalFolderMetadataService extends GetxController {
  static LocalFolderMetadataService get to =>
      Get.isRegistered<LocalFolderMetadataService>()
          ? Get.find<LocalFolderMetadataService>()
          : Get.put(LocalFolderMetadataService(), permanent: true);

  static const Duration _negativeCacheTtl = Duration(hours: 24);
  static const int _maxImageBytes = 5 * 1024 * 1024;
  static const Duration _aniListSpacing = Duration(milliseconds: 550);
  static const List<String> _sidecarStems = ['poster', 'cover', 'folder'];
  static const List<String> _sidecarExts = ['.jpg', '.jpeg', '.png', '.webp'];

  final RxInt revision = 0.obs;
  final RxBool isResolving = false.obs;

  final Map<String, LocalFolderMetadata> _cache = {};
  final Set<String> _inFlightDownloads = {};
  final Set<String> _queuedPaths = {};
  bool _loaded = false;
  Future<void>? _loadFuture;
  Future<void>? _lookupLoop;
  final List<({LocalDownloadFolder folder, bool forceRetryMisses})>
      _lookupQueue = [];
  String _supportDirPath = '';
  DateTime _lastAniListRequest = DateTime.fromMillisecondsSinceEpoch(0);

  String _normKey(String path) => p.normalize(path).toLowerCase();

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loadFuture ??= _loadFromDisk();
    await _loadFuture;
  }

  Future<void> _loadFromDisk() async {
    try {
      final supportDir = await getApplicationSupportDirectory();
      _supportDirPath = supportDir.path;
      final metaFile =
          File(p.join(supportDir.path, 'local_folder_metadata.json'));
      if (await metaFile.exists()) {
        final raw = await metaFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is Map) {
              final entry = LocalFolderMetadata.fromJson(
                  Map<String, dynamic>.from(v));
              if (entry.folderPath.isNotEmpty) {
                _cache[_normKey(entry.folderPath)] = entry;
              }
            }
          });
        }
      }
    } catch (e) {
      Logger.e('LocalFolderMetadataService load error: $e');
    } finally {
      _loaded = true;
      revision.value++;
    }
  }

  Future<void> _saveToDisk() async {
    try {
      if (_supportDirPath.isEmpty) {
        final supportDir = await getApplicationSupportDirectory();
        _supportDirPath = supportDir.path;
      }
      final metaFile =
          File(p.join(_supportDirPath, 'local_folder_metadata.json'));
      final encoded = <String, dynamic>{};
      _cache.forEach((k, v) => encoded[k] = v.toJson());
      await metaFile.writeAsString(jsonEncode(encoded));
    } catch (e) {
      Logger.e('LocalFolderMetadataService save error: $e');
    }
  }

  /// Synchronously returns cached metadata for [folderPath], if loaded.
  LocalFolderMetadata? getMetadataSync(String folderPath) {
    return _cache[_normKey(folderPath)];
  }

  /// Returns a clean display title, preferring the matched title over the raw folder name.
  String getDisplayTitle(LocalDownloadFolder folder) {
    final meta = getMetadataSync(folder.folderPath);
    final t = meta?.displayTitle?.trim();
    if (t != null && t.isNotEmpty && t != '?') return t;
    return folder.title;
  }

  /// Summarizes container format and subtitle presence from actual files on disk.
  String summarizeFormat(LocalDownloadFolder folder) {
    bool hasMkv = false;
    bool hasMp4 = false;
    bool hasSub = false;
    for (final ep in folder.episodes) {
      final lower = ep.filePath.toLowerCase();
      if (lower.endsWith('.mkv')) hasMkv = true;
      if (lower.endsWith('.mp4')) hasMp4 = true;
      if (ep.subtitles?.isNotEmpty ?? false) hasSub = true;
    }
    final parts = <String>[];
    if (hasMkv && hasMp4) {
      parts.add('MKV/MP4');
    } else if (hasMkv) {
      parts.add('MKV');
    } else if (hasMp4) {
      parts.add('MP4');
    }
    if (hasSub) {
      parts.add('SUB');
    }
    return parts.isEmpty ? 'AnymeX Downloader' : parts.join(' · ');
  }

  /// Resolves tracked/local watched progress fresh from OfflineStorageController
  /// and serviceHandler.animeList.
  LocalFolderWatchedInfo? getWatchedInfo(
    LocalDownloadFolder folder, [
    LocalFolderMetadata? meta,
  ]) {
    final m = meta ?? getMetadataSync(folder.folderPath);
    final targetId = m?.mediaId?.trim();

    int bestWatched = 0;
    int? total;
    bool found = false;

    if (Get.isRegistered<OfflineStorageController>()) {
      final offline = Get.find<OfflineStorageController>();
      OfflineMedia? match;
      if (targetId != null && targetId.isNotEmpty && targetId != '0') {
        match = offline.getAnimeById(targetId);
      }
      if (match == null && !folder.isRootLooseGroup) {
        final candidates = offline.getAnimeLibrarySync();
        for (final item in candidates) {
          if (_matchesOfflineMedia(folder.title, item)) {
            match = item;
            break;
          }
        }
      }
      if (match != null) {
        found = true;
        final wCount = match.watchedEpisodes?.length ?? 0;
        final currNum =
            double.tryParse(match.currentEpisode?.number ?? '')?.toInt() ?? 0;
        final local = wCount > currNum ? wCount : currNum;
        if (local > bestWatched) bestWatched = local;
        final parsedTotal = int.tryParse(match.totalEpisodes ?? '');
        if (parsedTotal != null && parsedTotal > 0) total = parsedTotal;
      }
    }

    if (Get.isRegistered<ServiceHandler>()) {
      final list = serviceHandler.animeList;
      TrackedMedia? match;
      if (targetId != null && targetId.isNotEmpty && targetId != '0') {
        match = list.firstWhereOrNull((item) => item.id == targetId);
      }
      if (match == null && !folder.isRootLooseGroup) {
        for (final item in list) {
          if (_matchesTrackedMedia(folder.title, item)) {
            match = item;
            break;
          }
        }
      }
      if (match != null) {
        found = true;
        final online = match.effectiveProgress;
        if (online > bestWatched) bestWatched = online;
        final parsedTotal = int.tryParse(match.totalEpisodes ?? '');
        if (parsedTotal != null && parsedTotal > 0) {
          total ??= parsedTotal;
        }
      }
    }

    if (!found || bestWatched <= 0) return null;
    return LocalFolderWatchedInfo(watched: bestWatched, total: total);
  }

  /// Constructs a Media object suitable for opening AnimeDetailsPage.
  Media? buildMediaForNavigation(
    LocalDownloadFolder folder, [
    LocalFolderMetadata? meta,
  ]) {
    final m = meta ?? getMetadataSync(folder.folderPath);
    if (m == null || !m.hasValidMediaId) return null;

    if (Get.isRegistered<OfflineStorageController>()) {
      final offline = Get.find<OfflineStorageController>().getAnimeById(m.mediaId!);
      if (offline != null) {
        return Media.fromOfflineMedia(offline, ItemType.anime);
      }
    }

    final parsedService = ServicesType.values.firstWhereOrNull(
          (s) => s.name.toLowerCase() == (m.serviceType ?? '').toLowerCase(),
        ) ??
        ServicesType.anilist;

    final poster = m.posterUrl ?? m.localCoverPath ?? '';
    return Media(
      id: m.mediaId!,
      idMal: m.idMal ?? '0',
      title: m.displayTitle ?? folder.title,
      poster: poster,
      largePoster: poster,
      mediaType: ItemType.anime,
      serviceType: parsedService,
    );
  }

  /// Records poster and series ID automatically when starting a new download.
  Future<void> saveFromDownload({
    required String animeTitle,
    required String outputFolderPath,
    String? posterUrl,
    String? mediaId,
    String? idMal,
    String? serviceType,
  }) async {
    await ensureLoaded();
    final trimmedPath = outputFolderPath.trim();
    if (trimmedPath.isEmpty) return;

    final key = _normKey(trimmedPath);
    final existing = _cache[key];
    final cleanPoster = _cleanUrl(posterUrl);
    final cleanId = _cleanId(mediaId);
    final cleanMal = _cleanId(idMal);

    final updated = LocalFolderMetadata(
      folderPath: trimmedPath,
      displayTitle: animeTitle.trim().isNotEmpty
          ? animeTitle.trim()
          : existing?.displayTitle,
      posterUrl: cleanPoster ?? existing?.posterUrl,
      localCoverPath: existing?.localCoverPath,
      mediaId: cleanId ?? existing?.mediaId,
      idMal: cleanMal ?? existing?.idMal,
      serviceType: serviceType ?? existing?.serviceType ?? 'anilist',
      isManualOverride: existing?.isManualOverride ?? false,
      isNegativeMiss: false,
      checkedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    _cache[key] = updated;
    await _saveToDisk();
    revision.value++;

    if (cleanPoster != null) {
      unawaited(_cachePosterBytes(key, trimmedPath, cleanPoster));
    }
  }

  /// Saves a user-chosen AniList/search match for [folderPath] and links the folder.
  Future<void> applyManualMatch(
    String folderPath,
    Media media,
  ) async {
    await ensureLoaded();
    final key = _normKey(folderPath);
    final cleanPoster = _cleanUrl(
      media.largePoster != '?' && media.largePoster.isNotEmpty
          ? media.largePoster
          : media.poster,
    );

    final entry = LocalFolderMetadata(
      folderPath: folderPath,
      displayTitle: media.displayTitle != '?' ? media.displayTitle : media.title,
      posterUrl: cleanPoster,
      mediaId: _cleanId(media.id),
      idMal: _cleanId(media.idMal),
      serviceType: media.serviceType.name,
      isManualOverride: true,
      isNegativeMiss: false,
      checkedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    _cache[key] = entry;
    await _saveToDisk();
    revision.value++;

    final linkTitle = media.title.trim();
    if (linkTitle.isNotEmpty && linkTitle != '?') {
      YtDlpDownloaderService.to.setLinkedFolderForAnime(linkTitle, folderPath);
    }

    if (cleanPoster != null) {
      unawaited(_cachePosterBytes(key, folderPath, cleanPoster));
    }
  }

  /// Saves a user-picked local image file for [folderPath].
  Future<void> applyLocalImage(
    String folderPath,
    String imagePath,
  ) async {
    await ensureLoaded();
    final source = File(imagePath);
    if (!await source.exists()) return;

    final cachedPath = await _copyLocalImageToCache(folderPath, source);
    final key = _normKey(folderPath);
    final existing = _cache[key];

    _cache[key] = LocalFolderMetadata(
      folderPath: folderPath,
      displayTitle: existing?.displayTitle,
      posterUrl: existing?.posterUrl,
      localCoverPath: cachedPath ?? imagePath,
      mediaId: existing?.mediaId,
      idMal: existing?.idMal,
      serviceType: existing?.serviceType,
      isManualOverride: true,
      isNegativeMiss: false,
      checkedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _saveToDisk();
    revision.value++;
  }

  /// Clears saved match/cover override so the folder can be resolved fresh.
  Future<void> clearMatch(LocalDownloadFolder folder) async {
    await ensureLoaded();
    final key = _normKey(folder.folderPath);
    final existing = _cache.remove(key);
    if (existing?.localCoverPath != null &&
        _supportDirPath.isNotEmpty &&
        existing!.localCoverPath!.startsWith(_supportDirPath)) {
      try {
        final f = File(existing.localCoverPath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await _saveToDisk();
    revision.value++;
    refreshAll([folder], forceRetryMisses: true);
  }

  /// Resolves metadata for all scanned folders using local DB/sidecars first,
  /// then queuing rate-limited AniList searches for unmatched folders.
  Future<void> refreshAll(
    List<LocalDownloadFolder> folders, {
    bool forceRetryMisses = false,
  }) async {
    await ensureLoaded();
    bool changed = false;

    for (final folder in folders) {
      if (folder.isRootLooseGroup) continue;
      final key = _normKey(folder.folderPath);
      final existing = _cache[key];

      if (existing != null && existing.isManualOverride) {
        if (existing.posterUrl != null &&
            (existing.localCoverPath == null ||
                !File(existing.localCoverPath!).existsSync())) {
          unawaited(
              _cachePosterBytes(key, folder.folderPath, existing.posterUrl!));
        }
        continue;
      }

      if (existing == null || existing.effectiveImage == null) {
        final sidecar = _findSidecarImage(folder.folderPath);
        final localDbMatch = _matchFromLocalLibraryAndTrackers(folder);

        if (localDbMatch != null || sidecar != null) {
          final merged = LocalFolderMetadata(
            folderPath: folder.folderPath,
            displayTitle: localDbMatch?.displayTitle ?? existing?.displayTitle,
            posterUrl: localDbMatch?.posterUrl ?? existing?.posterUrl,
            localCoverPath: sidecar ?? existing?.localCoverPath,
            mediaId: localDbMatch?.mediaId ?? existing?.mediaId,
            idMal: localDbMatch?.idMal ?? existing?.idMal,
            serviceType: localDbMatch?.serviceType ?? existing?.serviceType,
            isManualOverride: false,
            isNegativeMiss: false,
            checkedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
          _cache[key] = merged;
          changed = true;
          if (merged.posterUrl != null && sidecar == null) {
            unawaited(
                _cachePosterBytes(key, folder.folderPath, merged.posterUrl!));
          }
          if (merged.effectiveImage != null && merged.hasValidMediaId) {
            continue;
          }
        }
      } else if (existing.posterUrl != null &&
          (existing.localCoverPath == null ||
              !File(existing.localCoverPath!).existsSync())) {
        unawaited(
            _cachePosterBytes(key, folder.folderPath, existing.posterUrl!));
      }

      final current = _cache[key];
      final hasImage = current?.effectiveImage != null;
      final hasId = current?.hasValidMediaId ?? false;
      if (hasImage && hasId) continue;

      final isFreshNegative = current != null &&
          current.isNegativeMiss &&
          !forceRetryMisses &&
          DateTime.now().millisecondsSinceEpoch - current.checkedAtMs <
              _negativeCacheTtl.inMilliseconds;
      if (isFreshNegative) continue;

      if (_queuedPaths.add(key)) {
        _lookupQueue.add((folder: folder, forceRetryMisses: forceRetryMisses));
      }
    }

    if (changed) {
      await _saveToDisk();
      revision.value++;
    }

    if (_lookupQueue.isNotEmpty) {
      _lookupLoop ??= _processLookupQueue();
    }
  }

  Future<void> _processLookupQueue() async {
    isResolving.value = true;
    try {
      while (_lookupQueue.isNotEmpty) {
        final item = _lookupQueue.removeAt(0);
        final key = _normKey(item.folder.folderPath);
        _queuedPaths.remove(key);

        final existing = _cache[key];
        if (existing != null && existing.isManualOverride) continue;

        final wait =
            _aniListSpacing - DateTime.now().difference(_lastAniListRequest);
        if (wait > Duration.zero) {
          await Future<void>.delayed(wait);
        }

        final matched = await _searchAniListForFolder(item.folder.title);
        _lastAniListRequest = DateTime.now();

        if (matched != null) {
          final cleanPoster = _cleanUrl(
            matched.largePoster != '?' && matched.largePoster.isNotEmpty
                ? matched.largePoster
                : matched.poster,
          );
          final updated = LocalFolderMetadata(
            folderPath: item.folder.folderPath,
            displayTitle:
                matched.displayTitle != '?' ? matched.displayTitle : matched.title,
            posterUrl: cleanPoster ?? existing?.posterUrl,
            localCoverPath: existing?.localCoverPath,
            mediaId: _cleanId(matched.id) ?? existing?.mediaId,
            idMal: _cleanId(matched.idMal) ?? existing?.idMal,
            serviceType: matched.serviceType.name,
            isManualOverride: false,
            isNegativeMiss: false,
            checkedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
          _cache[key] = updated;
          await _saveToDisk();
          revision.value++;
          if (cleanPoster != null) {
            unawaited(
                _cachePosterBytes(key, item.folder.folderPath, cleanPoster));
          }
        } else if (existing == null || existing.effectiveImage == null) {
          _cache[key] = LocalFolderMetadata(
            folderPath: item.folder.folderPath,
            displayTitle: existing?.displayTitle,
            posterUrl: existing?.posterUrl,
            localCoverPath: existing?.localCoverPath,
            mediaId: existing?.mediaId,
            idMal: existing?.idMal,
            serviceType: existing?.serviceType,
            isManualOverride: false,
            isNegativeMiss: true,
            checkedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
          await _saveToDisk();
        }
      }
    } finally {
      _lookupLoop = null;
      isResolving.value = false;
    }
  }

  /// Cleans Windows-sanitized or release-tagged folder names into AniList queries.
  static List<String> buildSearchQueries(String folderName) {
    final trimmed = folderName.trim();
    if (trimmed.isEmpty) return const [];

    final isTruncated =
        RegExp(r'(?:\.{2,}|…)\s*$').hasMatch(trimmed);
    var cleaned = trimmed
        .replaceAll(RegExp(r'(?:\.{2,}|…)\s*$'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(';', ' ')
        .trim();

    final key = YtDlpDownloaderService.extractTitleKey(cleaned);
    final queries = <String>[];
    void addQuery(String q) {
      final norm = q.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (norm.length >= 2 && !queries.contains(norm)) {
        queries.add(norm);
      }
    }

    // Preserve apostrophe heuristic for Windows-sanitized names like HELL_S PARADISE.
    final apostropheFixed = cleaned
        .replaceAllMapped(
          RegExp(r'\b([a-zA-Z]+)_s\b'),
          (m) => "${m.group(1)}'s",
        )
        .replaceAll(RegExp(r'[._]+'), ' ')
        .replaceAll(RegExp(r'\s*-\s*'), ' ');

    if (isTruncated) {
      final words = apostropheFixed
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (words.length >= 3 && words.last.length <= 2) {
        words.removeLast();
      }
      addQuery(words.join(' '));
    }

    if (key.tokens.isNotEmpty) {
      final joined = key.tokens.join(' ');
      if (key.season != null && key.season! > 1) {
        addQuery('$joined Season ${key.season}');
      }
      final joinedApostrophe = joined.replaceAllMapped(
        RegExp(r'\b([a-z]+) s\b'),
        (m) => "${m.group(1)}'s",
      );
      if (joinedApostrophe != joined) {
        addQuery(joinedApostrophe);
      }
      addQuery(joined);
    }

    addQuery(apostropheFixed);
    return queries;
  }

  Future<Media?> _searchAniListForFolder(String folderName) async {
    final queries = buildSearchQueries(folderName);
    final isTruncated = RegExp(r'(?:\.{2,}|…)\s*$').hasMatch(folderName.trim());

    for (final q in queries) {
      try {
        final results = await AnilistData.anilistSearch(
          isManga: false,
          query: q,
          isAdult: false,
        );
        if (results.isEmpty) continue;
        final best = _pickBestSearchMatch(
          folderName,
          results,
          isTruncated: isTruncated,
        );
        if (best != null) return best;
      } catch (e) {
        Logger.e('AniList folder cover lookup failed for "$q": $e');
        break;
      }
    }
    return null;
  }

  Media? _pickBestSearchMatch(
    String folderName,
    List<Media> candidates, {
    required bool isTruncated,
  }) {
    final folderKey = YtDlpDownloaderService.extractTitleKey(
      folderName.replaceAll(RegExp(r'(?:\.{2,}|…)\s*$'), ''),
    );
    if (folderKey.tokens.isEmpty) return null;

    final folderCollapsed = folderKey.tokens.join('');
    final folderMergedPossessive = _mergePossessiveTokens(folderKey.tokens);

    Media? best;
    int bestScore = 0;

    for (final candidate in candidates) {
      final titles = <String>{
        candidate.title,
        if (candidate.englishTitle != null) candidate.englishTitle!,
        candidate.romajiTitle,
        if (candidate.nativeTitle != null) candidate.nativeTitle!,
      }.where((t) => t.trim().isNotEmpty && t != '?');

      for (final t in titles) {
        if (YtDlpDownloaderService.doesFolderMatchAnime(folderName, t)) {
          return candidate;
        }

        final tKey = YtDlpDownloaderService.extractTitleKey(t);
        if (tKey.tokens.isEmpty) continue;

        final seasonOk = _seasonsCompatible(folderKey.season, tKey.season);
        if (!seasonOk) continue;

        final tMerged = _mergePossessiveTokens(tKey.tokens);
        if (_listsEqual(folderMergedPossessive, tMerged) ||
            folderCollapsed == tKey.tokens.join('')) {
          return candidate;
        }

        if (isTruncated && tKey.tokens.length >= folderKey.tokens.length) {
          bool prefixOk = true;
          for (int i = 0; i < folderKey.tokens.length; i++) {
            final fTok = folderKey.tokens[i];
            final tTok = tKey.tokens[i];
            final isLast = i == folderKey.tokens.length - 1;
            if (isLast ? !tTok.startsWith(fTok) : fTok != tTok) {
              prefixOk = false;
              break;
            }
          }
          if (prefixOk) {
            final score = 90 + folderKey.tokens.length;
            if (score > bestScore) {
              bestScore = score;
              best = candidate;
            }
          }
        }
      }
    }

    return bestScore >= 90 ? best : null;
  }

  static List<String> _mergePossessiveTokens(List<String> tokens) {
    final out = <String>[];
    for (int i = 0; i < tokens.length; i++) {
      if (i + 1 < tokens.length && tokens[i + 1] == 's' && tokens[i].length > 1) {
        out.add('${tokens[i]}s');
        i++;
      } else {
        out.add(tokens[i]);
      }
    }
    return out;
  }

  static bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _seasonsCompatible(int? a, int? b) {
    if (a != null && b != null) return a == b;
    if (a != null && b == null) return a == 1;
    if (a == null && b != null) return b == 1;
    return true;
  }

  LocalFolderMetadata? _matchFromLocalLibraryAndTrackers(
      LocalDownloadFolder folder) {
    final normFolder = _normKey(folder.folderPath);

    // Check explicit manual links from DownloadKeys.linkedLocalFolders first.
    String? linkedAnimeTitle;
    final rawLinks = DownloadKeys.linkedLocalFolders.get<String>('').trim();
    if (rawLinks.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLinks);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (_normKey(v.toString()) == normFolder) {
              linkedAnimeTitle = k.toString();
            }
          });
        }
      } catch (_) {}
    }

    if (Get.isRegistered<OfflineStorageController>()) {
      final library = Get.find<OfflineStorageController>().getAnimeLibrarySync();
      for (final item in library) {
        final matchesLink = linkedAnimeTitle != null &&
            _matchesOfflineTitleKey(linkedAnimeTitle!, item);
        if (matchesLink || _matchesOfflineMedia(folder.title, item)) {
          final poster = _cleanUrl(item.poster);
          return LocalFolderMetadata(
            folderPath: folder.folderPath,
            displayTitle: item.displayTitle != '?' ? item.displayTitle : item.name,
            posterUrl: poster,
            mediaId: _cleanId(item.mediaId),
            idMal: _cleanId(item.idMal),
            serviceType: _serviceNameFromIndex(item.serviceIndex),
            checkedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
        }
      }
    }

    if (Get.isRegistered<ServiceHandler>()) {
      final list = serviceHandler.animeList;
      for (final item in list) {
        final matchesLink = linkedAnimeTitle != null &&
            _matchesTrackedTitleKey(linkedAnimeTitle!, item);
        if (matchesLink || _matchesTrackedMedia(folder.title, item)) {
          final poster = _cleanUrl(item.poster);
          return LocalFolderMetadata(
            folderPath: folder.folderPath,
            displayTitle:
                item.displayTitle != '?' ? item.displayTitle : item.title,
            posterUrl: poster,
            mediaId: _cleanId(item.id),
            serviceType: serviceHandler.serviceType.value.name,
            checkedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
        }
      }
    }

    return null;
  }

  bool _matchesOfflineTitleKey(String lowerTitle, OfflineMedia item) {
    final target = lowerTitle.trim().toLowerCase();
    return (item.name?.trim().toLowerCase() == target) ||
        (item.english?.trim().toLowerCase() == target) ||
        (item.jname?.trim().toLowerCase() == target);
  }

  bool _matchesTrackedTitleKey(String lowerTitle, TrackedMedia item) {
    final target = lowerTitle.trim().toLowerCase();
    return (item.title?.trim().toLowerCase() == target) ||
        (item.englishTitle?.trim().toLowerCase() == target) ||
        (item.romajiTitle?.trim().toLowerCase() == target);
  }

  bool _matchesOfflineMedia(String folderTitle, OfflineMedia item) {
    for (final t in [item.name, item.english, item.jname]) {
      if (t != null &&
          t.trim().isNotEmpty &&
          YtDlpDownloaderService.doesFolderMatchAnime(folderTitle, t)) {
        return true;
      }
    }
    return false;
  }

  bool _matchesTrackedMedia(String folderTitle, TrackedMedia item) {
    for (final t in [item.title, item.englishTitle, item.romajiTitle]) {
      if (t != null &&
          t.trim().isNotEmpty &&
          YtDlpDownloaderService.doesFolderMatchAnime(folderTitle, t)) {
        return true;
      }
    }
    return false;
  }

  String _serviceNameFromIndex(int? index) {
    if (index == null || index < 0 || index >= ServicesType.values.length) {
      return ServicesType.anilist.name;
    }
    return ServicesType.values[index].name;
  }

  String? _findSidecarImage(String folderPath) {
    final dir = Directory(folderPath);
    if (!dir.existsSync()) return null;
    for (final stem in _sidecarStems) {
      for (final ext in _sidecarExts) {
        final candidate = File(p.join(folderPath, '$stem$ext'));
        if (candidate.existsSync()) return candidate.path;
      }
    }
    return null;
  }

  Future<String> _cacheDirPath() async {
    if (_supportDirPath.isEmpty) {
      final supportDir = await getApplicationSupportDirectory();
      _supportDirPath = supportDir.path;
    }
    final dir = Directory(p.join(_supportDirPath, 'local_folder_covers'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  String _coverHash(String folderPath) =>
      sha256.convert(utf8.encode(_normKey(folderPath))).toString().substring(0, 20);

  Future<String?> _copyLocalImageToCache(String folderPath, File source) async {
    try {
      final dirPath = await _cacheDirPath();
      final ext = p.extension(source.path).toLowerCase();
      final safeExt = _sidecarExts.contains(ext) ? ext : '.jpg';
      final dest = File(p.join(dirPath, '${_coverHash(folderPath)}$safeExt'));
      await source.copy(dest.path);
      return dest.path;
    } catch (e) {
      Logger.e('Failed copying local cover image: $e');
      return null;
    }
  }

  Future<void> _cachePosterBytes(
    String normKey,
    String folderPath,
    String url,
  ) async {
    if (!_inFlightDownloads.add('$normKey|$url')) return;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return;
      }
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return;
      if (resp.bodyBytes.length > _maxImageBytes) return;

      final contentType = (resp.headers['content-type'] ?? '').toLowerCase();
      String ext = '.jpg';
      if (contentType.contains('png') || url.toLowerCase().contains('.png')) {
        ext = '.png';
      } else if (contentType.contains('webp') ||
          url.toLowerCase().contains('.webp')) {
        ext = '.webp';
      } else if (!contentType.contains('image') &&
          !_hasImageMagicBytes(resp.bodyBytes)) {
        return;
      }

      final dirPath = await _cacheDirPath();
      final file = File(p.join(dirPath, '${_coverHash(folderPath)}$ext'));
      await file.writeAsBytes(resp.bodyBytes, flush: true);

      final existing = _cache[normKey];
      if (existing != null && existing.posterUrl == url) {
        _cache[normKey] = existing.copyWith(localCoverPath: file.path);
        await _saveToDisk();
        revision.value++;
      }
    } catch (_) {
      // Offline or CDN timeout: keep existing URL and retry on next scan.
    } finally {
      _inFlightDownloads.remove('$normKey|$url');
    }
  }

  bool _hasImageMagicBytes(List<int> bytes) {
    if (bytes.length < 4) return false;
    // JPEG FF D8 FF, PNG 89 50 4E 47, WEBP RIFF
    return (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) ||
        (bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47) ||
        (bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46);
  }

  String? _cleanUrl(String? raw) {
    final t = raw?.trim();
    if (t == null || t.isEmpty || t == '?') return null;
    if (t.startsWith('http://') || t.startsWith('https://')) return t;
    return null;
  }

  String? _cleanId(String? raw) {
    final t = raw?.trim();
    if (t == null || t.isEmpty || t == '0' || t == '?') return null;
    return t;
  }
}
