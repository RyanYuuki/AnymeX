import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/track.dart' as model;
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/local_folder_metadata_service.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

enum YtDlpTaskStatus {
  downloading,
  completed,
  failed,
  cancelled,
}

class YtDlpTask {
  final String id;
  final String title;
  final String episodeNumber;
  final String streamUrl;
  final String outputPath;
  final String containerFormat;
  final String subMode;
  final bool alreadyHardSubbed;
  final int connections;
  int currentConnections;
  int fallbackAttempts = 0;
  final Map<String, String>? headers;
  final model.Track? externalSub;
  final List<String> args;
  final RxDouble progress = 0.0.obs; // 0..100
  final RxString speed = ''.obs;
  final RxString eta = ''.obs;
  final RxString fragInfo = ''.obs;
  final RxString statusNote = ''.obs;
  final Rx<YtDlpTaskStatus> status = YtDlpTaskStatus.downloading.obs;
  final RxString errorMessage = ''.obs;
  double maxProgressSeen = 0.0;
  bool sawVideoProgress = false;
  Process? _process;

  YtDlpTask({
    required this.id,
    required this.title,
    required this.episodeNumber,
    required this.streamUrl,
    required this.outputPath,
    required this.containerFormat,
    required this.subMode,
    this.alreadyHardSubbed = false,
    required this.connections,
    required this.args,
    this.headers,
    this.externalSub,
  }) : currentConnections = connections;

  void attachProcess(Process proc) => _process = proc;

  void cancel() {
    status.value = YtDlpTaskStatus.cancelled;
    _process?.kill();
    _process = null;
  }
}

class LocalDownloadFolder {
  final String title;
  final String folderPath;
  final List<DownloadedEpisodeMeta> episodes;
  final Map<String, int> fileSizes;
  final int totalBytes;
  final int latestModifiedMs;
  final bool isRootLooseGroup;

  const LocalDownloadFolder({
    required this.title,
    required this.folderPath,
    required this.episodes,
    this.fileSizes = const {},
    required this.totalBytes,
    required this.latestModifiedMs,
    this.isRootLooseGroup = false,
  });
}

/// Manages asynchronous lossless episode & batch season downloads for
/// AnymeX Downloader (powered by `yt-dlp.exe`).
///
/// Merges directly into `.mkv` (default) or `.mp4` with zero re-encoding.
/// Subtitles default to saving as a separate sidecar file or muxing as a
/// toggleable soft subtitle track. Users can also pick `hard` mode to prefer
/// native hardsub streams (lossless) or burn subtitles in with FFmpeg when only
/// softsub streams are available.
class YtDlpDownloaderService extends GetxController {
  static YtDlpDownloaderService get to =>
      Get.isRegistered<YtDlpDownloaderService>()
          ? Get.find<YtDlpDownloaderService>()
          : Get.put(YtDlpDownloaderService(), permanent: true);

  final RxList<YtDlpTask> tasks = <YtDlpTask>[].obs;

  /// Bumped whenever a yt-dlp download finishes or a local file is deleted so
  /// the anime page `DOWNLOADED` tab refreshes automatically.
  final RxInt downloadedScanRevision = 0.obs;

  String _cachedDefaultDocsPath = '';
  Map<String, String>? _linkedFoldersCache;
  final Map<String, List<DownloadedEpisodeMeta>> _episodesCache = {};
  int _episodesCacheRevision = -1;
  final Map<String, YtDlpTask> _taskIndex = {};
  int _taskIndexCount = -1;
  String? _taskIndexHeadId;

  static final RegExp _progressRx = RegExp(
    r'\[download\]\s+([\d.]+)%(?:\s+of\s+(?:~\s*)?\S+)?(?:\s+at\s+(\S+))?(?:\s+ETA\s+(\S+))?(?:\s+\(frag\s+(\d+/\d+)\))?',
  );
  static final RegExp _epNumRx =
      RegExp(r'_EP([0-9]+(?:\.[0-9]+)?)', caseSensitive: false);
  static final RegExp _sxeEpRx =
      RegExp(r'S\d{1,2}\s*E([0-9]+(?:\.[0-9]+)?)', caseSensitive: false);
  static final RegExp _dashEpRx =
      RegExp(r'(?:^|[\s._-])(?:EP?|Episode)\s*([0-9]+(?:\.[0-9]+)?)',
          caseSensitive: false);

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    double val = bytes.toDouble();
    int unit = 0;
    while (val >= 1024 && unit < units.length - 1) {
      val /= 1024;
      unit++;
    }
    return unit == 0
        ? '${val.toInt()} B'
        : '${val.toStringAsFixed(val >= 10 ? 0 : 1)} ${units[unit]}';
  }

  static String? extractEpisodeNumberFromFileName(String fileName) {
    final m1 = _epNumRx.firstMatch(fileName);
    if (m1 != null) return m1.group(1);
    final m2 = _sxeEpRx.firstMatch(fileName);
    if (m2 != null) {
      final raw = m2.group(1)!;
      final parsed = int.tryParse(raw);
      return parsed != null ? parsed.toString() : raw;
    }
    final m3 = _dashEpRx.firstMatch(fileName);
    if (m3 != null) {
      final raw = m3.group(1)!;
      final parsed = int.tryParse(raw);
      return parsed != null ? parsed.toString() : raw;
    }
    return null;
  }

  static final RegExp _bracketTagRx = RegExp(r'\[[^\]]*\]|\([^)]*\)');
  static final RegExp _seasonTokenRx = RegExp(r'^s(\d{1,2})$');
  static final RegExp _seasonWordNumRx =
      RegExp(r'\bseason\s*(\d{1,2})\b', caseSensitive: false);
  static final RegExp _ordinalSeasonRx =
      RegExp(r'\b(\d{1,2})(?:st|nd|rd|th)\s+season\b', caseSensitive: false);
  static const Map<String, int> _romanSeasons = {
    'ii': 2,
    'iii': 3,
    'iv': 4,
    'v': 5,
    'vi': 6,
    'vii': 7,
    'viii': 8,
  };
  static const Set<String> _releaseStopTokens = {
    '1080p',
    '720p',
    '480p',
    '360p',
    '1440p',
    '2160p',
    '4k',
    'fhd',
    'uhd',
    'hevc',
    'x265',
    'x264',
    'h265',
    'h264',
    'av1',
    '10bit',
    '8bit',
    'bluray',
    'bdrip',
    'bd',
    'webrip',
    'webdl',
    'web',
    'dual',
    'multi',
    'batch',
    'complete',
    'sub',
    'dub',
    'hin',
    'eng',
    'jap',
    'jpn',
    'aac',
    'flac',
  };

  /// Returns `(baseTokens, seasonNumber)` for folder/title matching.
  /// Handles `S02`, `Season 2`, `2nd Season`, trailing `2` (<= 15), and
  /// trailing Roman numerals (`II`..`VIII`).
  static ({List<String> tokens, int? season}) _extractTitleKey(String raw) {
    var cleaned = raw.replaceAll(_bracketTagRx, ' ').toLowerCase();
    int? season;

    final ordMatch = _ordinalSeasonRx.firstMatch(cleaned);
    if (ordMatch != null) {
      season = int.tryParse(ordMatch.group(1) ?? '');
      cleaned = cleaned.replaceRange(ordMatch.start, ordMatch.end, ' ');
    }

    final wordMatch = _seasonWordNumRx.firstMatch(cleaned);
    if (wordMatch != null) {
      season ??= int.tryParse(wordMatch.group(1) ?? '');
      cleaned = cleaned.replaceRange(wordMatch.start, wordMatch.end, ' ');
    }

    final rawTokens =
        _tokenRx.allMatches(cleaned).map((m) => m.group(0)!).toList();
    final base = <String>[];
    for (final tok in rawTokens) {
      final sMatch = _seasonTokenRx.firstMatch(tok);
      if (sMatch != null && base.isNotEmpty) {
        season ??= int.tryParse(sMatch.group(1) ?? '');
        break;
      }
      if (_releaseStopTokens.contains(tok) && base.isNotEmpty) {
        break;
      }
      base.add(tok);
    }

    if (season == null && base.length >= 2) {
      final last = base.last;
      final roman = _romanSeasons[last];
      if (roman != null) {
        season = roman;
        base.removeLast();
      } else {
        final trailingNum = int.tryParse(last);
        if (trailingNum != null && trailingNum >= 2 && trailingNum <= 15) {
          season = trailingNum;
          base.removeLast();
        }
      }
    }
    return (tokens: base, season: season);
  }

  /// Public wrapper around [_extractTitleKey] for metadata matching.
  static ({List<String> tokens, int? season}) extractTitleKey(String raw) =>
      _extractTitleKey(raw);

  /// Matches exact anime folders (e.g. `Overgeared`) and release-named
  /// folders (e.g. `Overgeared.S01-1080p-HEVC-[HIN-ENG-JAP]-PIKAHD`) while
  /// preventing cross-season/sequel false positives.
  static bool doesFolderMatchAnime(String folderName, String animeTitle) {
    final safeTitle =
        ExternalToolsService.sanitizeFileName(animeTitle).trim().toLowerCase();
    final lowerFolder = folderName.trim().toLowerCase();
    if (safeTitle.isEmpty || lowerFolder.isEmpty) return false;
    if (lowerFolder == safeTitle) return true;

    final folderKey = _extractTitleKey(folderName);
    final titleKey = _extractTitleKey(animeTitle);
    if (folderKey.tokens.isEmpty || titleKey.tokens.isEmpty) return false;
    if (folderKey.tokens.length != titleKey.tokens.length) return false;
    for (int i = 0; i < folderKey.tokens.length; i++) {
      if (folderKey.tokens[i] != titleKey.tokens[i]) return false;
    }

    final fSeason = folderKey.season;
    final tSeason = titleKey.season;
    if (fSeason != null && tSeason != null) return fSeason == tSeason;
    if (fSeason != null && tSeason == null) return fSeason == 1;
    if (fSeason == null && tSeason != null) return tSeason == 1;
    return true;
  }

  /// Checks whether a `DownloadedEpisodeMeta.quality` label belongs to a local
  /// AnymeX Downloader file (supports both current and legacy `yt-dlp` tags).
  static bool isAnymeXDownloaderQuality(String? quality) {
    if (quality == null || quality.isEmpty) return false;
    return quality.startsWith('AnymeX Downloader') ||
        quality.startsWith('yt-dlp');
  }
  static final RegExp _hardSubRx = RegExp(
    r'(?:hard[\s_-]*sub|\bh[\s_-]?sub\b|\bhard\b|\bburned[\s_-]*in\b)',
    caseSensitive: false,
  );
  static final RegExp _softSubRx = RegExp(
    r'(?:soft[\s_-]*sub|\bs[\s_-]?sub\b|\bsoft\b)',
    caseSensitive: false,
  );
  static final RegExp _dubRx = RegExp(
    r'(?:\bdub(?:bed)?\b|\ben[\s_-]+dub\b|\benglish[\s_-]+audio\b)',
    caseSensitive: false,
  );
  static final RegExp _engWordRx = RegExp(
    r'\b(?:english|eng)\b',
    caseSensitive: false,
  );
  static final RegExp _subRx = RegExp(
    r'(?:\bsub(?:bed|titled)?\b|\bjpn\b|\bjapanese\b|hard[\s_-]*sub|soft[\s_-]*sub|\bh[\s_-]?sub\b|\bs[\s_-]?sub\b)',
    caseSensitive: false,
  );
  static final RegExp _dualAudioRx = RegExp(
    r'\bdual[\s_-]*audio\b',
    caseSensitive: false,
  );
  static final RegExp _resHeightRx = RegExp(r'\b(\d{3,4})p\b', caseSensitive: false);
  static final RegExp _tokenRx = RegExp(r'[a-z0-9]+', caseSensitive: false);
  static const Set<String> _genericServerTokens = {
    'sub',
    'subs',
    'subbed',
    'subtitled',
    'dub',
    'dubbed',
    'hard',
    'hardsub',
    'hsub',
    'soft',
    'softsub',
    'ssub',
    'dual',
    'audio',
    'multi',
    'eng',
    'english',
    'jpn',
    'jap',
    'japanese',
    'raw',
    'hd',
    'fhd',
    'uhd',
    '4k',
    'hls',
    'direct',
    'auto',
    'best',
    'default',
    'server',
    'stream',
    'video',
    'unknown',
    '1080p',
    '720p',
    '480p',
    '360p',
    '1440p',
    '2160p',
    '1080',
    '720',
    '480',
    '360',
    '1440',
    '2160',
  };

  static Set<String> _extractServerTokens(String label) {
    final result = <String>{};
    for (final m in _tokenRx.allMatches(label.toLowerCase())) {
      final tok = m.group(0) ?? '';
      if (tok.length < 2) continue;
      if (_genericServerTokens.contains(tok)) continue;
      result.add(tok);
    }
    return result;
  }

  static bool isHlsStream(hive.Video video) {
    final url = (video.url ?? video.originalUrl ?? '').trim().toLowerCase();
    final pathOnly = Uri.tryParse(url)?.path ?? url;
    return pathOnly.endsWith('.m3u8') ||
        pathOnly.contains('.m3u8') ||
        url.contains('m3u8');
  }

  static String normalizeAudioPref(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v == 'sub' || v == 'dub') return v;
    return 'auto';
  }

  static String normalizeSubMode(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v == 'separate' || v == 'embed' || v == 'hard' || v == 'none') return v;
    return 'separate';
  }

  static bool _hasValidExternalSubs(hive.Video video) {
    return video.subtitles?.any((t) => (t.file ?? '').trim().isNotEmpty) ?? false;
  }

  static bool isHardSubStream(hive.Video video) {
    return _hardSubRx.hasMatch(video.quality ?? '');
  }

  static bool isSoftSubStream(hive.Video video) {
    final q = video.quality ?? '';
    if (_softSubRx.hasMatch(q)) return true;
    return _hasValidExternalSubs(video) && !_hardSubRx.hasMatch(q);
  }

  static bool isDualAudioStream(hive.Video video) {
    final q = video.quality ?? '';
    if (_dualAudioRx.hasMatch(q)) return true;
    final audios = video.audios;
    if (audios != null && audios.length >= 2) {
      bool hasEng = false;
      bool hasJpn = false;
      for (final a in audios) {
        final l = (a.label ?? '').toLowerCase();
        if (l.contains('eng') || l.contains('dub')) hasEng = true;
        if (l.contains('jpn') || l.contains('jap') || l.contains('orig')) hasJpn = true;
      }
      if (hasEng && hasJpn) return true;
    }
    return false;
  }

  static bool isDubStream(hive.Video video) {
    final q = video.quality ?? '';
    if (_dubRx.hasMatch(q)) return true;
    if (_engWordRx.hasMatch(q) && !_subRx.hasMatch(q)) return true;
    final audios = video.audios;
    if (audios != null && audios.isNotEmpty && !isDualAudioStream(video)) {
      for (final a in audios) {
        final l = a.label ?? '';
        if (_dubRx.hasMatch(l) || (_engWordRx.hasMatch(l) && !_subRx.hasMatch(l))) {
          return true;
        }
      }
    }
    return false;
  }

  static bool isExplicitSubStream(hive.Video video) {
    final q = video.quality ?? '';
    if (_dubRx.hasMatch(q)) return false;
    if (_subRx.hasMatch(q)) return true;
    return _hasValidExternalSubs(video);
  }

  static int? extractResolutionHeight(String? quality) {
    if (quality == null || quality.isEmpty) return null;
    final match = _resHeightRx.firstMatch(quality);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '');
    }
    final lower = quality.toLowerCase();
    if (lower.contains('4k') || lower.contains('uhd')) return 2160;
    if (lower.contains('fhd')) return 1080;
    if (lower.contains('hd')) return 720;
    return null;
  }

  /// Selects the best matching stream from [videos] according to an optional
  /// exact [preferredServerLabel] (picked from the live server list), falling
  /// back to audio preference (`auto`/`sub`/`dub`), subtitle preference
  /// (`separate`/`embed`/`hard`/`none`), and preferred resolution
  /// (`1080`/`720`/`best`).
  static hive.Video? pickBestVideoTrack(
    List<hive.Video> videos, {
    String preferredQuality = 'best',
    String audioPref = 'auto',
    String subMode = 'separate',
    String? preferredServerLabel,
    bool? preferredIsHls,
  }) {
    if (videos.isEmpty) return null;
    final normServer = (preferredServerLabel ?? '').trim();
    final normServerLower = normServer.toLowerCase();
    final hasServerPref = normServerLower.isNotEmpty;

    final serverTokens =
        hasServerPref ? _extractServerTokens(normServerLower) : const <String>{};
    final prefDummy = hasServerPref ? hive.Video(quality: normServer) : null;
    final prefDual = prefDummy != null && isDualAudioStream(prefDummy);
    final prefDub = prefDummy != null && !prefDual && isDubStream(prefDummy);
    final prefSub =
        prefDummy != null && !prefDual && isExplicitSubStream(prefDummy);
    final prefHard = prefDummy != null && isHardSubStream(prefDummy);
    final prefSoft = prefDummy != null && _softSubRx.hasMatch(normServerLower);
    final prefServerHeight =
        hasServerPref ? extractResolutionHeight(normServerLower) : null;

    final prefQ = preferredQuality.trim().toLowerCase();
    final targetHeight = hasServerPref
        ? prefServerHeight
        : ((prefQ.isEmpty || prefQ == 'best' || prefQ == 'auto')
            ? null
            : int.tryParse(prefQ.replaceAll('p', '')));
    final normAudio = normalizeAudioPref(audioPref);
    final normSub = normalizeSubMode(subMode);

    int bestIndex = 0;
    int bestScore = -1 << 30;

    for (int i = 0; i < videos.length; i++) {
      final v = videos[i];
      final rawQ = (v.quality ?? '').trim();
      final q = rawQ.toLowerCase();
      final isDual = isDualAudioStream(v);
      final isDub = !isDual && isDubStream(v);
      final isExplicitSub = !isDual && isExplicitSubStream(v);
      final isHard = isHardSubStream(v);
      final isSoft = isSoftSubStream(v);
      final hasExtSubs = _hasValidExternalSubs(v);
      final height = extractResolutionHeight(q);

      int score = 0;

      if (hasServerPref) {
        // 0. Exact server selection match (highest priority for batch).
        if (q == normServerLower) {
          score += 2000;
        } else if (serverTokens.isNotEmpty) {
          final candTokens = _extractServerTokens(q);
          int overlap = 0;
          for (final tok in serverTokens) {
            if (candTokens.contains(tok)) overlap++;
          }
          if (overlap > 0) {
            score += (overlap * 250).clamp(0, 600);
          }
        }

        // Audio variant consistency with picked server.
        if (prefDual) {
          if (isDual) {
            score += 500;
          }
        } else if (prefDub) {
          if (isDub) {
            score += 800;
          } else if (isDual) {
            score += 500;
          } else if (isExplicitSub) {
            score -= 800;
          }
        } else if (prefSub) {
          if (isExplicitSub) {
            score += 800;
          } else if (isDual) {
            score += 500;
          } else if (isDub) {
            score -= 800;
          }
        }

        // Hardsub / softsub consistency with picked server.
        if (prefHard) {
          if (isHard) {
            score += 400;
          } else {
            score -= 200;
          }
        } else if (prefSoft) {
          if (isSoft) {
            score += 400;
          } else if (isHard) {
            score -= 200;
          }
        } else if (isHard) {
          score -= 150;
        }

        // Transport type consistency (DIRECT vs HLS).
        if (preferredIsHls != null && isHlsStream(v) == preferredIsHls) {
          score += 120;
        }
      } else {
        // 1. Audio preference (highest priority when in Auto mode).
        if (normAudio == 'dub') {
          if (isDub) {
            score += 1000;
          } else if (isDual) {
            score += 800;
          } else if (isExplicitSub) {
            score -= 1000;
          }
        } else if (normAudio == 'sub') {
          if (isExplicitSub) {
            score += 1000;
          } else if (isDual) {
            score += 800;
          } else if (!isDub) {
            score += 400;
          } else {
            score -= 1000;
          }
        }

        // 2. Subtitle stream type preference (hard vs soft).
        if (normSub == 'hard') {
          if (isHard) {
            score += 300;
          } else if (isSoft) {
            score += 100;
          } else if (hasExtSubs) {
            score += 80;
          }
        } else if (normSub == 'separate' || normSub == 'embed') {
          if (isSoft) {
            score += 300;
          } else if (hasExtSubs) {
            score += 200;
          } else if (isHard) {
            score -= 150;
          }
        } else if (normSub == 'none') {
          if (isHard) {
            score -= 150;
          } else if (isSoft) {
            score += 100;
          }
        }
      }

      // 3. Resolution / quality preference.
      if (targetHeight == null) {
        if (height != null) {
          score += (height / 20).round().clamp(0, 120);
        }
      } else {
        if (height == targetHeight || q.contains('$targetHeight')) {
          score += hasServerPref ? 200 : 100;
        } else if (height != null) {
          final diff = (height - targetHeight).abs();
          score += (100 - (diff ~/ 15)).clamp(10, 95);
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestIndex = i;
      }
    }

    return videos[bestIndex];
  }

  /// Escapes a local file path for FFmpeg's `subtitles=` filter on Windows.
  static String escapePathForFfmpegFilter(String rawPath) {
    final forward = p.normalize(rawPath).replaceAll('\\', '/');
    return forward
        .replaceAll(':', r'\:')
        .replaceAll("'", r"\'")
        .replaceAll('[', r'\[')
        .replaceAll(']', r'\]')
        .replaceAll(',', r'\,');
  }

  /// Builds FFmpeg CLI arguments to burn a subtitle track directly into the
  /// video stream while keeping audio untouched (lossless audio copy).
  static List<String> buildHardSubMuxArgs({
    required String inputPath,
    required String subtitlePath,
    required String outputPath,
    required String containerFormat,
  }) {
    final escapedSub = escapePathForFfmpegFilter(subtitlePath);
    return <String>[
      '-y',
      '-i',
      inputPath,
      '-vf',
      "subtitles='$escapedSub'",
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'copy',
      '-sn',
      if (containerFormat == 'mp4') ...['-movflags', '+faststart'],
      outputPath,
    ];
  }

  @override
  void onInit() {
    super.onInit();
    unawaited(_cacheDefaultDocs());
  }

  Future<void> _cacheDefaultDocs() async {
    try {
      final docs = await getAppDocumentsDirectory();
      _cachedDefaultDocsPath = p.join(docs.path, 'AnymeX', 'Downloads');
      downloadedScanRevision.value++;
    } catch (_) {}
  }

  int get activeCount => tasks
      .where((t) => t.status.value == YtDlpTaskStatus.downloading)
      .length;

  void notifyFilesChanged() => downloadedScanRevision.value++;

  Map<String, String> _readLinkedFoldersMap() {
    final cached = _linkedFoldersCache;
    if (cached != null) return cached;
    final parsed = <String, String>{};
    final raw = DownloadKeys.linkedLocalFolders.get<String>('').trim();
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            parsed[k.toString()] = v.toString();
          });
        }
      } catch (_) {}
    }
    _linkedFoldersCache = parsed;
    return parsed;
  }

  void _writeLinkedFoldersMap(Map<String, String> map) {
    _linkedFoldersCache = Map<String, String>.from(map);
    DownloadKeys.linkedLocalFolders.set(jsonEncode(_linkedFoldersCache));
    _episodesCache.clear();
    downloadedScanRevision.value++;
  }

  /// Returns a manually linked folder path for [animeTitle], if any.
  String? getLinkedFolderForAnime(String animeTitle) {
    final key = animeTitle.trim().toLowerCase();
    if (key.isEmpty) return null;
    final path = _readLinkedFoldersMap()[key]?.trim();
    return (path != null && path.isNotEmpty) ? path : null;
  }

  /// Persists a manual folder link for [animeTitle] so its `DOWNLOADED` tab
  /// reads episodes straight from [folderPath] regardless of folder name.
  void setLinkedFolderForAnime(String animeTitle, String folderPath) {
    final key = animeTitle.trim().toLowerCase();
    final trimmedPath = folderPath.trim();
    if (key.isEmpty || trimmedPath.isEmpty) return;
    final map = Map<String, String>.from(_readLinkedFoldersMap());
    map[key] = trimmedPath;
    _writeLinkedFoldersMap(map);
  }

  /// Removes any manual folder link for [animeTitle].
  void unlinkFolderForAnime(String animeTitle) {
    final key = animeTitle.trim().toLowerCase();
    if (key.isEmpty) return;
    final map = Map<String, String>.from(_readLinkedFoldersMap());
    if (map.remove(key) != null) {
      _writeLinkedFoldersMap(map);
    }
  }

  /// Returns the most recent task matching an anime title + episode number in O(1).
  YtDlpTask? findTaskForEpisode(String animeTitle, String episodeNumber) {
    final headId = tasks.isNotEmpty ? tasks.first.id : null;
    if (_taskIndexCount != tasks.length || _taskIndexHeadId != headId) {
      _taskIndex.clear();
      // Iterate oldest->newest so newest (at index 0) wins in the index.
      for (int i = tasks.length - 1; i >= 0; i--) {
        final t = tasks[i];
        _taskIndex['${t.title.trim().toLowerCase()}|${t.episodeNumber.trim().toLowerCase()}'] = t;
      }
      _taskIndexCount = tasks.length;
      _taskIndexHeadId = headId;
    }
    return _taskIndex['${animeTitle.trim().toLowerCase()}|${episodeNumber.trim().toLowerCase()}'];
  }

  /// Synchronously scans the configured yt-dlp download folder (and anime
  /// subfolder) for completed `.mkv`/`.mp4` episodes and attaches any matching
  /// separate `.ass`/`.ssa`/`.srt`/`.vtt` sidecar subtitles.
  List<DownloadedEpisodeMeta> getYtDlpDownloadedEpisodes(
    String animeTitle, {
    List<Episode>? knownEpisodes,
  }) {
    if (animeTitle.trim().isEmpty) return const [];
    final safeTitle = ExternalToolsService.sanitizeFileName(animeTitle);
    final configured = DownloadKeys.ytDlpDownloadsPath.get<String>('').trim();
    final basePaths = <String>{
      if (configured.isNotEmpty) configured,
      if (_cachedDefaultDocsPath.isNotEmpty) _cachedDefaultDocsPath,
    };

    final found = <String, DownloadedEpisodeMeta>{};
    final lowerTitle = safeTitle.toLowerCase();
    final linkedPath = getLinkedFolderForAnime(animeTitle);
    final rev = downloadedScanRevision.value;
    if (_episodesCacheRevision != rev) {
      _episodesCache.clear();
      _episodesCacheRevision = rev;
    }
    final cacheKey =
        '$lowerTitle|${configured.toLowerCase()}|${_cachedDefaultDocsPath.toLowerCase()}|${(linkedPath ?? '').toLowerCase()}';
    final cachedList = _episodesCache[cacheKey];
    if (cachedList != null) return cachedList;

    void inspectFile(File file) {
      final fileName = p.basename(file.path);
      final lowerName = fileName.toLowerCase();
      if (!(lowerName.endsWith('.mkv') || lowerName.endsWith('.mp4'))) return;
      if (lowerName.endsWith('.part') ||
          lowerName.endsWith('.ytdl') ||
          lowerName.contains('_muxed_tmp') ||
          lowerName.contains('_hardsub_tmp')) {
        return;
      }

      final epNum = extractEpisodeNumberFromFileName(fileName) ?? '1';
      final key = p.normalize(file.path).toLowerCase();
      if (found.containsKey(key)) return;

      final known = knownEpisodes?.firstWhereOrNull(
        (e) => e.number.trim() == epNum ||
            (double.tryParse(e.number) != null &&
                double.tryParse(epNum) != null &&
                double.tryParse(e.number) == double.tryParse(epNum)),
      );

      final baseNoExt = p.withoutExtension(file.path);
      final subs = <model.Track>[];
      for (final ext in const ['.ass', '.ssa', '.srt', '.vtt']) {
        final subFile = File('$baseNoExt$ext');
        if (subFile.existsSync()) {
          subs.add(model.Track(
            file: subFile.path,
            label: 'External (${ext.substring(1).toUpperCase()})',
          ));
        }
      }

      int mtime = 0;
      try {
        mtime = file.statSync().modified.millisecondsSinceEpoch;
      } catch (_) {}

      final isMkv = lowerName.endsWith('.mkv');
      final ep = Episode(
        number: known?.number ?? epNum,
        title: known?.title ?? 'Episode $epNum',
        link: file.path,
        thumbnail: known?.thumbnail,
        desc: known?.desc,
        durationInMilliseconds: known?.durationInMilliseconds,
        runtimeMinutes: known?.runtimeMinutes,
        rating: known?.rating,
        dateUpload: known?.dateUpload,
        filler: known?.filler,
        isRecap: known?.isRecap,
        source: 'local',
      );

      found[key] = DownloadedEpisodeMeta(
        episode: ep,
        fileName: fileName,
        downloadedAt: mtime,
        filePath: file.path,
        quality: isMkv ? 'AnymeX Downloader MKV' : 'AnymeX Downloader MP4',
        subtitles: subs.isNotEmpty ? subs : null,
      );
    }

    if (linkedPath != null) {
      final linkedDir = Directory(linkedPath);
      if (linkedDir.existsSync()) {
        try {
          for (final entity in linkedDir.listSync(followLinks: false)) {
            if (entity is File) inspectFile(entity);
          }
        } catch (_) {}
        final list = found.values.toList()
          ..sort((a, b) {
            final an = double.tryParse(a.episode.number) ?? 999999;
            final bn = double.tryParse(b.episode.number) ?? 999999;
            return an.compareTo(bn);
          });
        _episodesCache[cacheKey] = list;
        return list;
      }
    }

    for (final base in basePaths) {
      final rootDir = Directory(base);
      if (!rootDir.existsSync()) continue;

      try {
        for (final entity in rootDir.listSync(followLinks: false)) {
          if (entity is Directory) {
            final dirName = p.basename(entity.path);
            if (!doesFolderMatchAnime(dirName, animeTitle)) continue;
            try {
              for (final child in entity.listSync(followLinks: false)) {
                if (child is File) inspectFile(child);
              }
            } catch (_) {}
          } else if (entity is File) {
            final nameLower = p.basename(entity.path).toLowerCase();
            if (nameLower.startsWith('${lowerTitle}_ep')) {
              inspectFile(entity);
            }
          }
        }
      } catch (_) {}
    }

    final list = found.values.toList()
      ..sort((a, b) {
        final an = double.tryParse(a.episode.number) ?? 999999;
        final bn = double.tryParse(b.episode.number) ?? 999999;
        return an.compareTo(bn);
      });
    _episodesCache[cacheKey] = list;
    return list;
  }

  /// Scans the configured AnymeX Downloader folder (and default
  /// `Documents\AnymeX\Downloads`) for every subfolder and loose file
  /// containing `.mkv` or `.mp4` videos. Non-media folders (e.g. an app
  /// directory containing `.exe`/`.dll`) are skipped automatically.
  Future<({List<LocalDownloadFolder> folders, String? error})>
      scanAllYtDlpDownloads() async {
    final configured = DownloadKeys.ytDlpDownloadsPath.get<String>('').trim();
    if (_cachedDefaultDocsPath.isEmpty) {
      await _cacheDefaultDocs();
    }
    final basePaths = <String>{
      if (configured.isNotEmpty) configured,
      if (_cachedDefaultDocsPath.isNotEmpty) _cachedDefaultDocsPath,
    };

    if (basePaths.isEmpty) {
      return (folders: const <LocalDownloadFolder>[], error: null);
    }

    final seenDirs = <String>{};
    final result = <LocalDownloadFolder>[];
    String? firstError;

    DownloadedEpisodeMeta? metaFromFile(File file, int fallbackIndex) {
      final fileName = p.basename(file.path);
      final lowerName = fileName.toLowerCase();
      if (!(lowerName.endsWith('.mkv') || lowerName.endsWith('.mp4'))) {
        return null;
      }
      if (lowerName.endsWith('.part') ||
          lowerName.endsWith('.ytdl') ||
          lowerName.contains('_muxed_tmp') ||
          lowerName.contains('_hardsub_tmp')) {
        return null;
      }

      final epNum =
          extractEpisodeNumberFromFileName(fileName) ?? '$fallbackIndex';
      final baseNoExt = p.withoutExtension(file.path);
      final subs = <model.Track>[];
      for (final ext in const ['.ass', '.ssa', '.srt', '.vtt']) {
        final subFile = File('$baseNoExt$ext');
        if (subFile.existsSync()) {
          subs.add(model.Track(
            file: subFile.path,
            label: 'External (${ext.substring(1).toUpperCase()})',
          ));
        }
      }

      int mtime = 0;
      try {
        mtime = file.statSync().modified.millisecondsSinceEpoch;
      } catch (_) {}

      final isMkv = lowerName.endsWith('.mkv');
      final displayTitle = p.basenameWithoutExtension(file.path);
      return DownloadedEpisodeMeta(
        episode: Episode(
          number: epNum,
          title: displayTitle,
          link: file.path,
          source: 'local',
        ),
        fileName: fileName,
        downloadedAt: mtime,
        filePath: file.path,
        quality: isMkv ? 'AnymeX Downloader MKV' : 'AnymeX Downloader MP4',
        subtitles: subs.isNotEmpty ? subs : null,
      );
    }

    int compareEps(DownloadedEpisodeMeta a, DownloadedEpisodeMeta b) {
      final an = double.tryParse(a.episode.number);
      final bn = double.tryParse(b.episode.number);
      if (an != null && bn != null && an != bn) return an.compareTo(bn);
      return a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase());
    }

    for (final base in basePaths) {
      final rootDir = Directory(base);
      if (!await rootDir.exists()) continue;

      List<FileSystemEntity> entries;
      try {
        entries = await rootDir.list(followLinks: false).toList();
      } catch (e) {
        firstError ??= 'Could not read "$base": $e';
        continue;
      }

      final looseRootFiles = <File>[];
      for (final entry in entries) {
        if (entry is File) {
          looseRootFiles.add(entry);
          continue;
        }
        if (entry is! Directory) continue;
        final normPath = p.normalize(entry.path).toLowerCase();
        if (!seenDirs.add(normPath)) continue;

        final eps = <DownloadedEpisodeMeta>[];
        final fileSizes = <String, int>{};
        int totalBytes = 0;
        int latestMs = 0;
        try {
          int idx = 1;
          await for (final child in entry.list(followLinks: false)) {
            if (child is! File) continue;
            final meta = metaFromFile(child, idx);
            if (meta == null) continue;
            idx++;
            try {
              final sz = child.statSync().size;
              fileSizes[meta.filePath] = sz;
              totalBytes += sz;
            } catch (_) {}
            if (meta.downloadedAt > latestMs) latestMs = meta.downloadedAt;
            eps.add(meta);
          }
        } catch (_) {
          continue;
        }
        if (eps.isEmpty) continue;
        eps.sort(compareEps);
        result.add(LocalDownloadFolder(
          title: p.basename(entry.path),
          folderPath: entry.path,
          episodes: eps,
          fileSizes: fileSizes,
          totalBytes: totalBytes,
          latestModifiedMs: latestMs,
        ));
      }

      if (looseRootFiles.isNotEmpty) {
        final looseEps = <DownloadedEpisodeMeta>[];
        final looseSizes = <String, int>{};
        int looseBytes = 0;
        int looseLatest = 0;
        int idx = 1;
        for (final file in looseRootFiles) {
          final meta = metaFromFile(file, idx);
          if (meta == null) continue;
          idx++;
          try {
            final sz = file.statSync().size;
            looseSizes[meta.filePath] = sz;
            looseBytes += sz;
          } catch (_) {}
          if (meta.downloadedAt > looseLatest) looseLatest = meta.downloadedAt;
          looseEps.add(meta);
        }
        if (looseEps.isNotEmpty) {
          looseEps.sort(compareEps);
          result.add(LocalDownloadFolder(
            title: 'Root Folder (${p.basename(base)})',
            folderPath: base,
            episodes: looseEps,
            fileSizes: looseSizes,
            totalBytes: looseBytes,
            latestModifiedMs: looseLatest,
            isRootLooseGroup: true,
          ));
        }
      }
    }

    result.sort((a, b) => b.latestModifiedMs.compareTo(a.latestModifiedMs));
    return (folders: result, error: firstError);
  }

  /// Deletes a yt-dlp downloaded file and any matching sidecar subtitles.
  Future<void> deleteLocalYtDlpFile(String filePath) async {
    try {
      final video = File(filePath);
      if (await video.exists()) {
        await video.delete();
      }
      final baseNoExt = p.withoutExtension(filePath);
      for (final ext in const ['.ass', '.ssa', '.srt', '.vtt']) {
        final sub = File('$baseNoExt$ext');
        if (await sub.exists()) {
          await sub.delete();
        }
      }
    } catch (e) {
      Logger.e('Failed deleting yt-dlp file $filePath: $e');
    } finally {
      downloadedScanRevision.value++;
    }
  }

  model.Track? _resolveBestExternalSubtitle(
    List<model.Track>? externalSubtitles,
    model.Track? preferredSubtitle,
  ) {
    if (preferredSubtitle != null &&
        (preferredSubtitle.file ?? '').trim().isNotEmpty) {
      return preferredSubtitle;
    }
    if (externalSubtitles == null || externalSubtitles.isEmpty) return null;
    final valid =
        externalSubtitles.where((t) => (t.file ?? '').trim().isNotEmpty).toList();
    if (valid.isEmpty) return null;
    final eng = valid.firstWhereOrNull((t) {
      final l = (t.label ?? '').toLowerCase();
      return l.contains('english') ||
          l == 'en' ||
          l == 'eng' ||
          l.startsWith('en ');
    });
    return eng ?? valid.first;
  }

  /// Resolves and downloads a batch/season of episodes via `yt-dlp`, running
  /// up to [parallelEpisodes] downloads at a time.
  Future<void> downloadEpisodeBatch({
    required String animeTitle,
    required List<Episode> episodes,
    required Source source,
    required String preferredQuality,
    String audioPref = 'auto',
    String? preferredServerLabel,
    bool? preferredIsHls,
    hive.Video? cachedFirstEpisodeVideo,
    String? cachedFirstEpisodeKey,
    required String containerFormat,
    required String subMode,
    required int connections,
    required int parallelEpisodes,
    String? customOutputDir,
    bool createAnimeSubfolder = true,
    String? posterUrl,
    String? mediaId,
    String? idMal,
    String? serviceType,
  }) async {
    if (episodes.isEmpty) return;

    final normAudio = normalizeAudioPref(audioPref);
    final normSub = normalizeSubMode(subMode);
    final hasServerPref = (preferredServerLabel ?? '').trim().isNotEmpty;
    final modeSummary = hasServerPref
        ? preferredServerLabel!.trim()
        : (normAudio == 'auto' ? preferredQuality : '${normAudio.toUpperCase()} $preferredQuality');

    ExternalToolsService.showActionToast(
      title: 'Season Queue Started',
      message:
          '${episodes.length} episode(s) queued ($containerFormat, $modeSummary, $normSub subs, -N $connections)',
      icon: Icons.playlist_add_check_rounded,
      duration: const Duration(seconds: 4),
    );

    final queue = List<Episode>.from(episodes);
    final workerCount = parallelEpisodes.clamp(1, 3);

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final ep = queue.removeAt(0);
        try {
          final epKey = '${ep.number}|${ep.link}';
          hive.Video? chosen;
          if (cachedFirstEpisodeVideo != null &&
              cachedFirstEpisodeKey != null &&
              epKey == cachedFirstEpisodeKey) {
            chosen = cachedFirstEpisodeVideo;
          } else {
            final deEp = XEpisode(
              episodeNumber: ep.number,
              url: ep.link,
              sortMap: ep.sortMap.isEmpty ? null : ep.sortMap,
            );
            final rawVideos = await source.methods.getVideoList(
              deEp,
              parameters: const SourceParams(),
            );
            final videos = rawVideos.map((v) => hive.Video.fromVideo(v)).toList();
            chosen = pickBestVideoTrack(
              videos,
              preferredQuality: preferredQuality,
              audioPref: normAudio,
              subMode: normSub,
              preferredServerLabel: preferredServerLabel,
              preferredIsHls: preferredIsHls,
            );
          }
          final url = chosen?.url ?? chosen?.originalUrl ?? '';
          if (url.trim().isEmpty) {
            Logger.e('Batch yt-dlp: no stream URL for $animeTitle EP ${ep.number}');
            continue;
          }

          final isHardStream = chosen != null && isHardSubStream(chosen);
          Logger.i(
            'Batch yt-dlp EP ${ep.number}: picked "${chosen?.quality}" '
            '(server=${preferredServerLabel ?? "auto"}, audio=$normAudio, sub=$normSub, nativeHard=$isHardStream)',
          );

          final task = await downloadEpisode(
            animeTitle: animeTitle,
            episodeNumber: ep.number,
            streamUrl: url,
            headers: chosen?.headers,
            containerFormat: containerFormat,
            subMode: normSub,
            alreadyHardSubbed: isHardStream,
            connections: connections,
            customOutputDir: customOutputDir,
            createAnimeSubfolder: createAnimeSubfolder,
            externalSubtitles: chosen?.subtitles,
            silentStart: true,
            posterUrl: posterUrl,
            mediaId: mediaId,
            idMal: idMal,
            serviceType: serviceType,
          );
          if (task != null) {
            while (task.status.value == YtDlpTaskStatus.downloading) {
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
          }
        } catch (e) {
          Logger.e('Batch yt-dlp error on $animeTitle EP ${ep.number}: $e');
        }
      }
    }

    unawaited(Future.wait(List.generate(workerCount, (_) => worker())));
  }

  Future<YtDlpTask?> downloadEpisode({
    required String animeTitle,
    required String episodeNumber,
    required String streamUrl,
    Map<String, String>? headers,
    bool? embedEnglishSubs,
    String? subMode, // 'separate' | 'embed' | 'hard' | 'none'
    bool alreadyHardSubbed = false,
    String? containerFormat, // 'mkv' | 'mp4'
    int? connections,
    String? customOutputDir,
    bool? createAnimeSubfolder,
    String? customFileName,
    List<model.Track>? externalSubtitles,
    model.Track? preferredSubtitle,
    bool silentStart = false,
    String? posterUrl,
    String? mediaId,
    String? idMal,
    String? serviceType,
  }) async {
    final trimmedUrl = streamUrl.trim();
    if (trimmedUrl.isEmpty) {
      ExternalToolsService.showActionToast(
        title: 'Download Failed',
        message: 'No stream URL available for this episode.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      return null;
    }

    final baseDir = (customOutputDir != null && customOutputDir.trim().isNotEmpty)
        ? Directory(customOutputDir.trim())
        : await ExternalToolsService.resolveYtDlpDownloadsDir();
    final safeTitle = ExternalToolsService.sanitizeFileName(animeTitle);
    final safeEp = ExternalToolsService.sanitizeFileName(episodeNumber);
    final useSubfolder = createAnimeSubfolder ??
        DownloadKeys.ytDlpCreateAnimeFolder.get<bool>(true);

    final fmt = (containerFormat ??
            DownloadKeys.ytDlpContainerFormat.get<String>('mkv'))
        .toLowerCase();
    final effectiveContainer = fmt == 'mp4' ? 'mp4' : 'mkv';
    final effectiveExt = '.$effectiveContainer';

    final resolvedSubMode = normalizeSubMode(
      subMode ??
          (embedEnglishSubs == false
              ? 'none'
              : DownloadKeys.ytDlpSubMode.get<String>('separate')),
    );

    final effectiveConnections =
        (connections ?? DownloadKeys.ytDlpConnections.get<int>(4)).clamp(1, 64);

    final outputDir = useSubfolder
        ? Directory(p.join(baseDir.path, safeTitle))
        : baseDir;
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }

    if (useSubfolder) {
      unawaited(LocalFolderMetadataService.to.saveFromDownload(
        animeTitle: animeTitle,
        outputFolderPath: outputDir.path,
        posterUrl: posterUrl,
        mediaId: mediaId,
        idMal: idMal,
        serviceType: serviceType,
      ));
    }

    var fileName = (customFileName != null && customFileName.trim().isNotEmpty)
        ? ExternalToolsService.sanitizeFileName(customFileName.trim())
        : '${safeTitle}_EP$safeEp$effectiveExt';
    final lowerName = fileName.toLowerCase();
    if (lowerName.endsWith('.mkv') || lowerName.endsWith('.mp4')) {
      fileName = '${p.withoutExtension(fileName)}$effectiveExt';
    } else {
      fileName = '$fileName$effectiveExt';
    }
    final outputPath = p.join(outputDir.path, fileName);

    final ytDlp = ExternalToolsService.resolveYtDlpPath();
    final ffmpegDir = ExternalToolsService.resolveFfmpegDir();

    final subToSave = (resolvedSubMode == 'none' || alreadyHardSubbed)
        ? null
        : _resolveBestExternalSubtitle(externalSubtitles, preferredSubtitle);

    final args = buildYtDlpArgs(
      connections: effectiveConnections,
      ffmpegDir: ffmpegDir,
      containerFormat: effectiveContainer,
      subMode: resolvedSubMode,
      alreadyHardSubbed: alreadyHardSubbed,
      hasExternalSub: subToSave != null,
      headers: headers,
      outputPath: outputPath,
      streamUrl: trimmedUrl,
      gentleMode: false,
      resume: false,
    );

    final task = YtDlpTask(
      id: '${DateTime.now().millisecondsSinceEpoch}_$safeEp',
      title: animeTitle,
      episodeNumber: episodeNumber,
      streamUrl: trimmedUrl,
      outputPath: outputPath,
      containerFormat: effectiveContainer,
      subMode: resolvedSubMode,
      alreadyHardSubbed: alreadyHardSubbed,
      connections: effectiveConnections,
      args: args,
      headers: headers,
      externalSub: subToSave,
    );
    tasks.insert(0, task);

    if (!silentStart) {
      ExternalToolsService.showActionToast(
        title: 'AnymeX Downloader Started (-N $effectiveConnections)',
        message: useSubfolder ? '$safeTitle\\$fileName' : fileName,
        icon: Icons.download_rounded,
        duration: const Duration(seconds: 3),
      );
    }

    unawaited(_runTask(task, ytDlp, args, fileName));
    return task;
  }

  /// Format selector that keeps every audio track on multi-audio HLS/DASH
  /// manifests (e.g. dual-audio Japanese + English) while falling back cleanly
  /// to single-audio or direct container downloads (`/b`).
  static const String multiAudioFormatSelector =
      'bv+mergeall[vcodec=none][ext!=mhtml]/bv+ba/b';

  static List<String> buildYtDlpArgs({
    required int connections,
    required String? ffmpegDir,
    required String containerFormat,
    required String subMode,
    bool alreadyHardSubbed = false,
    bool hasExternalSub = false,
    required Map<String, String>? headers,
    required String outputPath,
    required String streamUrl,
    required bool gentleMode,
    required bool resume,
  }) {
    // When an external subtitle track will be saved or muxed directly by
    // FFmpeg afterward, skip yt-dlp's own subtitle fetch/embed pass so the
    // output container is not rewritten twice on disk.
    final writeYtDlpSubs = !alreadyHardSubbed &&
        !hasExternalSub &&
        (subMode == 'separate' || subMode == 'hard');
    final embedYtDlpSubs =
        !alreadyHardSubbed && !hasExternalSub && subMode == 'embed';
    return <String>[
      // Match a real Chrome TLS/HTTP2 fingerprint via bundled curl_cffi so
      // anime CDNs / Cloudflare don't return HTTP 403 mid-download.
      '--impersonate',
      'chrome',
      '-N',
      connections.toString(),
      // Speed flags: bigger chunk size avoids single-connection throttling on
      // progressive MP4/MKV streams; larger buffer keeps throughput saturated.
      '--http-chunk-size',
      '10M',
      '--buffer-size',
      '16K',
      '--retries',
      '15',
      '--fragment-retries',
      '15',
      '--retry-sleep',
      'http:exp=1:10',
      '--retry-sleep',
      'fragment:1',
      '--file-access-retries',
      '5',
      '--socket-timeout',
      '25',
      if (gentleMode) ...['--sleep-requests', '0.5'],
      '--abort-on-unavailable-fragment',
      if (resume) '--continue' else '--no-overwrites',
      if (ffmpegDir != null) ...['--ffmpeg-location', ffmpegDir],
      // Preserve all audio tracks on dual/multi-audio HLS & DASH streams
      // instead of yt-dlp's default single bestaudio selection.
      '--audio-multistreams',
      '-f',
      multiAudioFormatSelector,
      '--merge-output-format',
      containerFormat,
      if (embedYtDlpSubs) ...[
        '--embed-subs',
        '--sub-langs',
        'en.*',
      ] else if (writeYtDlpSubs) ...[
        '--write-subs',
        '--write-auto-subs',
        '--sub-langs',
        'en.*',
      ],
      ...ExternalToolsService.buildYtDlpHeaderArgs(headers),
      '--newline',
      '-o',
      outputPath,
      streamUrl,
    ];
  }

  Future<void> retryTask(YtDlpTask task) async {
    if (task.status.value == YtDlpTaskStatus.downloading) return;
    final was403 = task.errorMessage.value.contains('403');
    final nextN = was403
        ? (task.currentConnections > 4
            ? 4
            : (task.currentConnections > 2 ? 2 : 1))
        : task.currentConnections;
    task.currentConnections = nextN;
    task.fallbackAttempts = 0;
    task.status.value = YtDlpTaskStatus.downloading;
    task.errorMessage.value = '';
    task.statusNote.value =
        was403 ? 'Retrying gently (-N $nextN)...' : 'Retrying...';

    final retryArgs = buildYtDlpArgs(
      connections: nextN,
      ffmpegDir: ExternalToolsService.resolveFfmpegDir(),
      containerFormat: task.containerFormat,
      subMode: task.subMode,
      alreadyHardSubbed: task.alreadyHardSubbed,
      hasExternalSub: task.externalSub != null,
      headers: task.headers,
      outputPath: task.outputPath,
      streamUrl: task.streamUrl,
      gentleMode: was403,
      resume: true,
    );
    final ytDlp = ExternalToolsService.resolveYtDlpPath();
    final fileName = p.basename(task.outputPath);
    unawaited(_runTask(task, ytDlp, retryArgs, fileName));
  }

  Future<File?> _findDownloadedSidecarSub(String videoOutputPath) async {
    final dir = Directory(p.dirname(videoOutputPath));
    if (!await dir.exists()) return null;
    final baseName = p.basenameWithoutExtension(videoOutputPath).toLowerCase();
    final candidates = <File>[];
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final ext = p.extension(entity.path).toLowerCase();
      if (!const {'.ass', '.ssa', '.srt', '.vtt'}.contains(ext)) continue;
      final nameLower = p.basename(entity.path).toLowerCase();
      if (nameLower.startsWith('$baseName.')) {
        candidates.add(entity);
      }
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      int rank(String path) {
        final ext = p.extension(path).toLowerCase();
        if (ext == '.ass' || ext == '.ssa') return 0;
        if (ext == '.srt') return 1;
        return 2;
      }
      return rank(a.path).compareTo(rank(b.path));
    });
    return candidates.first;
  }

  Future<String> _burnHardSubtitleFile({
    required YtDlpTask task,
    required File subtitleFile,
    required String containerFormat,
    required File fallbackSidecarFile,
    required bool deleteSourceSubAfterSuccess,
  }) async {
    final baseNoExt = p.withoutExtension(task.outputPath);
    final muxedFile = File('${baseNoExt}_hardsub_tmp.$containerFormat');
    try {
      task.statusNote.value = 'Burning hard subtitles...';
      final ffmpeg = ExternalToolsService.resolveFfmpegPath();
      final burnArgs = buildHardSubMuxArgs(
        inputPath: task.outputPath,
        subtitlePath: subtitleFile.path,
        outputPath: muxedFile.path,
        containerFormat: containerFormat,
      );
      Logger.i('Burning hard subtitle: $ffmpeg ${burnArgs.join(' ')}');
      final burnRes = await Process.run(ffmpeg, burnArgs, runInShell: false);
      if (burnRes.exitCode == 0 && await muxedFile.exists()) {
        final orig = File(task.outputPath);
        if (await orig.exists()) {
          await orig.delete();
        }
        await muxedFile.rename(task.outputPath);
        if (deleteSourceSubAfterSuccess && await subtitleFile.exists()) {
          await subtitleFile.delete();
        }
        return ' (hard sub burned)';
      }

      Logger.e('FFmpeg hard-sub burn failed (${burnRes.exitCode}): ${burnRes.stderr}');
      if (subtitleFile.path != fallbackSidecarFile.path &&
          !await fallbackSidecarFile.exists()) {
        await subtitleFile.copy(fallbackSidecarFile.path);
      }
      return ' (hard sub failed, saved ${p.basename(fallbackSidecarFile.path)})';
    } catch (e) {
      Logger.e('FFmpeg hard-sub burn error: $e');
      try {
        if (subtitleFile.path != fallbackSidecarFile.path &&
            await subtitleFile.exists() &&
            !await fallbackSidecarFile.exists()) {
          await subtitleFile.copy(fallbackSidecarFile.path);
        }
      } catch (_) {}
      return ' (hard sub failed)';
    } finally {
      try {
        if (await muxedFile.exists()) await muxedFile.delete();
      } catch (_) {}
      task.statusNote.value = '';
    }
  }

  Future<String> _handleExternalSubtitle({
    required YtDlpTask task,
    required model.Track subtitle,
    required String containerFormat,
    required String subMode,
    required Map<String, String>? headers,
  }) async {
    final subSource = (subtitle.file ?? '').trim();
    if (subSource.isEmpty) return '';

    final baseNoExt = p.withoutExtension(task.outputPath);
    final rawExt = subSource.startsWith('http')
        ? p.extension(Uri.parse(subSource).path).toLowerCase()
        : p.extension(subSource).toLowerCase();
    final safeExt = const {'.srt', '.ass', '.ssa', '.vtt'}.contains(rawExt)
        ? rawExt
        : '.srt';

    final sidecarSubFile = File('$baseNoExt$safeExt');
    final tempSubFile = File(p.join(
      Directory.systemTemp.path,
      'anymex_dl_sub_${DateTime.now().millisecondsSinceEpoch}$safeExt',
    ));
    final muxedFile = File('${baseNoExt}_muxed_tmp.$containerFormat');

    try {
      task.statusNote.value = 'Downloading subtitle...';
      final targetFile = subMode == 'separate' ? sidecarSubFile : tempSubFile;
      if (subSource.startsWith('file://')) {
        final local = File(Uri.parse(subSource).toFilePath());
        if (!await local.exists()) return '';
        await local.copy(targetFile.path);
      } else if (subSource.startsWith('http://') ||
          subSource.startsWith('https://')) {
        final res = await http
            .get(Uri.parse(subSource), headers: headers)
            .timeout(const Duration(seconds: 25));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          Logger.e('Subtitle download failed (${res.statusCode}): $subSource');
          return '';
        }
        await targetFile.writeAsBytes(res.bodyBytes);
      } else {
        final local = File(subSource);
        if (!await local.exists()) return '';
        await local.copy(targetFile.path);
      }

      if (subMode == 'separate') {
        return ' (+ ${p.basename(sidecarSubFile.path)})';
      }

      if (subMode == 'hard') {
        return await _burnHardSubtitleFile(
          task: task,
          subtitleFile: tempSubFile,
          containerFormat: containerFormat,
          fallbackSidecarFile: sidecarSubFile,
          deleteSourceSubAfterSuccess: true,
        );
      }

      // Soft-sub muxing (zero video/audio re-encoding — never hard-subbed).
      task.statusNote.value = 'Muxing soft subtitle...';
      final ffmpeg = ExternalToolsService.resolveFfmpegPath();
      final subLabel = (subtitle.label?.trim().isNotEmpty ?? false)
          ? subtitle.label!.trim()
          : 'English';
      final subCodec = containerFormat == 'mkv' ? 'copy' : 'mov_text';

      final muxArgs = <String>[
        '-y',
        '-i',
        task.outputPath,
        '-i',
        tempSubFile.path,
        '-map',
        '0',
        '-map',
        '1',
        '-c:v',
        'copy',
        '-c:a',
        'copy',
        '-c:s',
        subCodec,
        '-metadata:s:s:0',
        'language=eng',
        '-metadata:s:s:0',
        'title=$subLabel',
        '-disposition:s:0',
        'default',
        muxedFile.path,
      ];

      Logger.i('Muxing soft subtitle: $ffmpeg ${muxArgs.join(' ')}');
      final muxRes = await Process.run(ffmpeg, muxArgs, runInShell: false);
      if (muxRes.exitCode == 0 && await muxedFile.exists()) {
        final orig = File(task.outputPath);
        if (await orig.exists()) {
          await orig.delete();
        }
        await muxedFile.rename(task.outputPath);
        return ' (soft sub embedded)';
      }

      Logger.e('FFmpeg soft-sub mux failed (${muxRes.exitCode}): ${muxRes.stderr}');
      await tempSubFile.copy(sidecarSubFile.path);
      return ' (+ ${p.basename(sidecarSubFile.path)})';
    } catch (e) {
      Logger.e('External subtitle handling error: $e');
      try {
        if (await tempSubFile.exists() && !await sidecarSubFile.exists()) {
          await tempSubFile.copy(sidecarSubFile.path);
          return ' (+ ${p.basename(sidecarSubFile.path)})';
        }
      } catch (_) {}
      return '';
    } finally {
      try {
        if (await tempSubFile.exists()) await tempSubFile.delete();
      } catch (_) {}
      try {
        if (await muxedFile.exists()) await muxedFile.delete();
      } catch (_) {}
      task.statusNote.value = '';
    }
  }

  Future<String?> _verifyOutputIntegrity(
    YtDlpTask task,
    List<String> stderrLines,
  ) async {
    final outFile = File(task.outputPath);
    final partFile = File('${task.outputPath}.part');
    final ytdlFile = File('${task.outputPath}.ytdl');

    if (await partFile.exists() || await ytdlFile.exists()) {
      return 'Download incomplete (stopped at ${task.maxProgressSeen.toStringAsFixed(1)}% — partial file left behind). Tap Retry to resume.';
    }

    if (!await outFile.exists()) {
      final err = stderrLines.isNotEmpty
          ? stderrLines.last
          : 'Output file was not created.';
      return err;
    }

    final fileSize = await outFile.length();
    if (fileSize < 1024 * 64) {
      return 'Downloaded file is unexpectedly tiny (${(fileSize / 1024).toStringAsFixed(1)} KB). Likely blocked or expired stream.';
    }

    final joinedErr = stderrLines.join('\n').toLowerCase();
    final hasFatalHint = joinedErr.contains('error:') ||
        joinedErr.contains('unable to download') ||
        joinedErr.contains('fragment not found') ||
        joinedErr.contains('giving up after');

    if (task.sawVideoProgress && task.maxProgressSeen < 98.0 && hasFatalHint) {
      return 'Download stopped early at ${task.maxProgressSeen.toStringAsFixed(1)}% (${stderrLines.isNotEmpty ? stderrLines.last : 'connection error'}).';
    }

    return null;
  }

  Future<void> _runTask(
    YtDlpTask task,
    String ytDlp,
    List<String> args,
    String fileName,
  ) async {
    final stderrLines = <String>[];
    try {
      Logger.i('Running yt-dlp: $ytDlp ${args.join(' ')}');
      final proc = await Process.start(ytDlp, args, runInShell: false);
      task.attachProcess(proc);

      int lastUiPushMs = 0;
      void handleLine(String line) {
        final match = _progressRx.firstMatch(line);
        if (match == null) return;
        final pct = double.tryParse(match.group(1) ?? '');
        final wasFirst = !task.sawVideoProgress;
        double? clamped;
        if (pct != null) {
          clamped = pct.clamp(0.0, 100.0);
          task.sawVideoProgress = true;
          if (clamped > task.maxProgressSeen) {
            task.maxProgressSeen = clamped;
          }
        }
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final forceFlush = wasFirst ||
            (clamped != null && (clamped == 0.0 || clamped >= 99.9));
        if (!forceFlush && nowMs - lastUiPushMs < 200) return;
        lastUiPushMs = nowMs;

        if (clamped != null) task.progress.value = clamped;
        final spd = match.group(2);
        if (spd != null && spd.isNotEmpty) task.speed.value = spd;
        final eta = match.group(3);
        if (eta != null && eta.isNotEmpty) task.eta.value = eta;
        final frag = match.group(4);
        if (frag != null && frag.isNotEmpty) task.fragInfo.value = 'frag $frag';
        if (task.statusNote.value.isNotEmpty) task.statusNote.value = '';
      }

      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(handleLine);
      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        handleLine(line);
        if (line.trim().isNotEmpty && stderrLines.length < 60) {
          stderrLines.add(line.trim());
        }
      });

      final exitCode = await proc.exitCode;
      if (task.status.value == YtDlpTaskStatus.cancelled) {
        return;
      }

      if (exitCode == 0) {
        final integrityError = await _verifyOutputIntegrity(task, stderrLines);
        if (integrityError != null) {
          task.errorMessage.value = integrityError;
          task.status.value = YtDlpTaskStatus.failed;
          ExternalToolsService.showActionToast(
            title: 'Download Incomplete',
            message: integrityError,
            icon: Icons.warning_amber_rounded,
            iconColor: Colors.amberAccent,
            duration: const Duration(seconds: 7),
          );
          return;
        }

        var subSuffix = '';
        if (task.alreadyHardSubbed && task.subMode == 'hard') {
          subSuffix = ' (hardsub stream)';
        } else if (task.externalSub != null &&
            await File(task.outputPath).exists()) {
          subSuffix = await _handleExternalSubtitle(
            task: task,
            subtitle: task.externalSub!,
            containerFormat: task.containerFormat,
            subMode: task.subMode,
            headers: task.headers,
          );
        } else if (!task.alreadyHardSubbed &&
            task.subMode == 'hard' &&
            await File(task.outputPath).exists()) {
          final downloadedSidecar =
              await _findDownloadedSidecarSub(task.outputPath);
          if (downloadedSidecar != null) {
            subSuffix = await _burnHardSubtitleFile(
              task: task,
              subtitleFile: downloadedSidecar,
              containerFormat: task.containerFormat,
              fallbackSidecarFile: downloadedSidecar,
              deleteSourceSubAfterSuccess: true,
            );
          }
        }
        task.progress.value = 100.0;
        task.fragInfo.value = '';
        task.status.value = YtDlpTaskStatus.completed;
        downloadedScanRevision.value++;
        ExternalToolsService.showActionToast(
          title: 'Download Complete',
          message: '$fileName$subSuffix',
          icon: Icons.check_circle_rounded,
          iconColor: Colors.greenAccent,
          actionLabel: 'Open Folder',
          onAction: () => ExternalToolsService.openFolderInExplorer(
            File(task.outputPath).existsSync()
                ? task.outputPath
                : p.dirname(task.outputPath),
          ),
          duration: const Duration(seconds: 7),
        );
      } else {
        final joinedStderr = stderrLines.join('\n');
        final is403 = joinedStderr.contains('403') ||
            joinedStderr.toLowerCase().contains('forbidden');

        if (is403 && task.fallbackAttempts < 2 && task.currentConnections > 1) {
          task.fallbackAttempts++;
          final nextN = task.currentConnections > 4
              ? 4
              : (task.currentConnections > 2 ? 2 : 1);
          task.currentConnections = nextN;
          task.statusNote.value =
              'HTTP 403 rate-limit — resuming gently (-N $nextN)...';
          final retryArgs = buildYtDlpArgs(
            connections: nextN,
            ffmpegDir: ExternalToolsService.resolveFfmpegDir(),
            containerFormat: task.containerFormat,
            subMode: task.subMode,
            alreadyHardSubbed: task.alreadyHardSubbed,
            hasExternalSub: task.externalSub != null,
            headers: task.headers,
            outputPath: task.outputPath,
            streamUrl: task.streamUrl,
            gentleMode: true,
            resume: true,
          );
          await _runTask(task, ytDlp, retryArgs, fileName);
          return;
        }

        final err = stderrLines.isNotEmpty
            ? stderrLines.last
            : 'AnymeX Downloader exited with code $exitCode';
        task.errorMessage.value = is403
            ? '$err: CDN blocked burst requests. Tap Retry or lower -N (2 to 4).'
            : err;
        task.status.value = YtDlpTaskStatus.failed;
        ExternalToolsService.showActionToast(
          title: is403 ? 'Blocked by CDN (403)' : 'Download Failed',
          message: task.errorMessage.value,
          icon: Icons.error_outline_rounded,
          iconColor: Colors.redAccent,
          duration: const Duration(seconds: 7),
        );
      }
    } catch (e) {
      if (task.status.value == YtDlpTaskStatus.cancelled) return;
      task.errorMessage.value = e.toString();
      task.status.value = YtDlpTaskStatus.failed;
      ExternalToolsService.showActionToast(
        title: 'Download Failed',
        message: 'Could not launch AnymeX Downloader: $e',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
        duration: const Duration(seconds: 6),
      );
    }
  }

  void cancelTask(String id) {
    final task = tasks.firstWhereOrNull((t) => t.id == id);
    task?.cancel();
  }

  void clearFinished() {
    tasks.removeWhere((t) => t.status.value != YtDlpTaskStatus.downloading);
  }
}
