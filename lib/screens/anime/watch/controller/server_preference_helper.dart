import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/video.dart' as model;

enum AutoSelectSource { defaultServer, backupServer, singleServer }

typedef AutoSelectResult = ({model.Video video, AutoSelectSource source});

class ServerPreferenceHelper {
  ServerPreferenceHelper._();

  static final RegExp _multiSpace = RegExp(r'\s+');

  static bool get rememberEnabled =>
      PlayerSettingsKeys.rememberServerQuality.get<bool>(true);

  static set rememberEnabled(bool value) =>
      PlayerSettingsKeys.rememberServerQuality.set<bool>(value);

  static String? get defaultQuality {
    final value = PlayerSettingsKeys.defaultServerQuality.get<String?>();
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  static set defaultQuality(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      PlayerSettingsKeys.defaultServerQuality.delete();
    } else {
      PlayerSettingsKeys.defaultServerQuality.set<String>(trimmed);
    }
  }

  static String? get backupQuality {
    final value = PlayerSettingsKeys.backupServerQuality.get<String?>();
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  static set backupQuality(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      PlayerSettingsKeys.backupServerQuality.delete();
    } else {
      PlayerSettingsKeys.backupServerQuality.set<String>(trimmed);
    }
  }

  static String normalizeLabel(String? raw) {
    if (raw == null) return '';
    return raw.trim().replaceAll(_multiSpace, ' ').toUpperCase();
  }

  static String videoKey(model.Video video) =>
      '${video.quality ?? ''}_${video.url ?? ''}';

  static String savedValueFor(model.Video video) {
    final quality = video.quality?.trim() ?? '';
    if (quality.isNotEmpty) return quality;
    return video.originalUrl?.trim() ?? video.url?.trim() ?? '';
  }

  static bool matchesLabel(model.Video video, String? savedLabel) {
    final target = normalizeLabel(savedLabel);
    if (target.isEmpty) return false;
    final rawTarget = savedLabel!.trim();
    final quality = normalizeLabel(video.quality);
    if (quality.isNotEmpty && quality == target) return true;
    final originalUrl = video.originalUrl?.trim() ?? '';
    if (originalUrl.isNotEmpty && originalUrl == rawTarget) return true;
    final url = video.url?.trim() ?? '';
    if (url.isNotEmpty && url == rawTarget) return true;
    return false;
  }

  static model.Video? findMatchingTrack(
    List<model.Video> tracks,
    String? savedLabel, {
    Set<String> excludedKeys = const {},
    bool requirePlayableUrl = false,
  }) {
    final target = normalizeLabel(savedLabel);
    if (target.isEmpty || tracks.isEmpty) return null;

    for (final track in tracks) {
      if (excludedKeys.contains(videoKey(track))) continue;
      if (requirePlayableUrl && (track.url?.trim().isEmpty ?? true)) continue;
      if (matchesLabel(track, savedLabel)) return track;
    }
    return null;
  }

  static AutoSelectResult? resolveAutoSelect({
    required List<model.Video> tracks,
    required bool rememberEnabled,
    required String? defaultLabel,
    required String? backupLabel,
    required bool isStreamCompleted,
  }) {
    if (tracks.isEmpty) return null;

    if (rememberEnabled) {
      final primary = findMatchingTrack(
        tracks,
        defaultLabel,
        requirePlayableUrl: true,
      );
      if (primary != null) {
        return (video: primary, source: AutoSelectSource.defaultServer);
      }

      if (isStreamCompleted) {
        final backup = findMatchingTrack(
          tracks,
          backupLabel,
          requirePlayableUrl: true,
        );
        if (backup != null) {
          return (video: backup, source: AutoSelectSource.backupServer);
        }
      }
    }

    if (isStreamCompleted && tracks.length == 1) {
      final only = tracks.first;
      if (only.url?.trim().isNotEmpty ?? false) {
        return (video: only, source: AutoSelectSource.singleServer);
      }
    }

    return null;
  }

  static model.Video? findBackupFallback({
    required List<model.Video> tracks,
    required Set<String> failedKeys,
    required String? backupLabel,
  }) {
    return findMatchingTrack(
      tracks,
      backupLabel,
      excludedKeys: failedKeys,
      requirePlayableUrl: true,
    );
  }
}
