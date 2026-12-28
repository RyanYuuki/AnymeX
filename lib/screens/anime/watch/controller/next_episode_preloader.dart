import 'dart:io';

import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as model;

class PreloadedEpisode {
  final String key;
  final Episode episode;
  final List<model.Video> tracks;
  final model.Video matchedVideo;
  final DateTime fetchedAt;

  const PreloadedEpisode({
    required this.key,
    required this.episode,
    required this.tracks,
    required this.matchedVideo,
    required this.fetchedAt,
  });

  bool isFresh({
    DateTime? now,
    Duration maxAge = NextEpisodePreloadHelper.maxPreloadAge,
  }) {
    final currentTime = now ?? DateTime.now();
    return currentTime.difference(fetchedAt) <= maxAge;
  }
}

class NextEpisodePreloadHelper {
  static const Duration triggerThreshold = Duration(seconds: 150);
  static const Duration minEpisodeDuration = Duration(seconds: 45);
  static const Duration minElapsedPosition = Duration(seconds: 30);
  static const Duration maxPreloadAge = Duration(minutes: 10);
  static const Duration failureCooldown = Duration(seconds: 60);
  static const Duration warmUpTimeout = Duration(seconds: 3);

  static String buildKey(Episode episode) =>
      '${episode.number}|${episode.link ?? ''}';

  static bool isPlayableUrl(String? url) {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static bool isEligibleTarget(Episode? target) {
    if (target == null) return false;
    final link = target.link;
    if (link == null || link.isEmpty) return false;
    if (target.source == 'local') return false;
    return true;
  }

  static bool shouldTriggerPreload({
    required Duration position,
    required Duration duration,
    required bool isPlaying,
    required bool isOffline,
    required Episode? target,
    required String? preloadingKey,
    required PreloadedEpisode? preloaded,
    String? failedKey,
    DateTime? failedAt,
    DateTime? now,
  }) {
    if (!isPlaying || isOffline) return false;
    if (duration <= minEpisodeDuration) return false;
    if (position < minElapsedPosition) return false;
    if (!isEligibleTarget(target)) return false;

    final remaining = duration - position;
    if (remaining <= Duration.zero || remaining > triggerThreshold) {
      return false;
    }

    final currentTime = now ?? DateTime.now();
    final targetKey = buildKey(target!);
    if (preloadingKey == targetKey) return false;
    if (failedKey == targetKey &&
        failedAt != null &&
        currentTime.difference(failedAt) < failureCooldown) {
      return false;
    }
    if (preloaded != null &&
        preloaded.key == targetKey &&
        preloaded.isFresh(now: currentTime)) {
      return false;
    }
    return true;
  }

  static bool canUseFor(
    PreloadedEpisode? preloaded,
    Episode episode, {
    DateTime? now,
  }) {
    if (preloaded == null) return false;
    if (preloaded.key != buildKey(episode)) return false;
    if (preloaded.tracks.isEmpty) return false;
    if (!isPlayableUrl(preloaded.matchedVideo.url)) return false;
    return preloaded.isFresh(now: now);
  }

  /// Best-effort DNS/TLS/playlist warm-up for the next episode stream URL.
  /// Failures are intentionally ignored so playback is never disrupted.
  static Future<void> warmUpStream(
    String url,
    Map<String, String>? headers,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return;
    }
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = warmUpTimeout;
      final request = await client.getUrl(uri).timeout(warmUpTimeout);
      if (headers != null) {
        headers.forEach((k, v) {
          if (k.toLowerCase() == 'host') return;
          request.headers.set(k, v);
        });
      }
      final isPlaylist = uri.path.toLowerCase().endsWith('.m3u8');
      if (!isPlaylist) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-65535');
      }
      final response = await request.close().timeout(warmUpTimeout);
      await response.drain<void>().timeout(warmUpTimeout);
    } catch (_) {
      // Best-effort warm-up only; mpv will fetch normally on switch.
    } finally {
      client?.close(force: true);
    }
  }
}
