import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/video.dart' as model;

enum AutoSelectSource { defaultServer, backupServer, singleServer }

typedef AutoSelectResult = ({model.Video video, AutoSelectSource source});

typedef QuickToggleResult = ({
  model.Video? target,
  bool isCurrentlyBackup,
  bool isTargetBackup,
});

class ServerPreferenceHelper {
  ServerPreferenceHelper._();

  static final RegExp _multiSpace = RegExp(r'\s+');
  static final RegExp _separators = RegExp(r'[_.,|/\\()\[\]{}\-]+');
  static final RegExp _noiseTokens = RegExp(
    r'\b(\d{3,4}p|4k|fhd|uhd|hls|mp4|m3u8|dash|server|stream)\b',
  );
  static final RegExp _multiToken = RegExp(r'\b(multi|dual)\b');
  static final RegExp _dubToken = RegExp(r'\b(dub|dubbed)\b');
  static final RegExp _subToken = RegExp(r'\b(sub|subbed)\b');
  static final RegExp _jpToken = RegExp(r'\b(japanese|jpn|jp|jap)\b');
  static final RegExp _enToken = RegExp(r'\b(english|eng|en)\b');
  static final RegExp _rawToken = RegExp(r'\b(raw|original|orig)\b');

  static final List<(RegExp pattern, String code)> _otherLanguageTokens = [
    (RegExp(r'\b(korean|kor|kr)\b'), 'KR'),
    (RegExp(r'\b(chinese|mandarin|cantonese|zho|chi|zh|cn)\b'), 'ZH'),
    (RegExp(r'\b(hindi|hin|hi)\b'), 'HI'),
    (RegExp(r'\b(spanish|latino|spa|es)\b'), 'ES'),
    (RegExp(r'\b(portuguese|brazil|por|pt|br)\b'), 'PT'),
    (RegExp(r'\b(french|vostfr|fra|fre|fr|vf)\b'), 'FR'),
    (RegExp(r'\b(german|deu|ger|de)\b'), 'DE'),
    (RegExp(r'\b(italian|ita)\b'), 'IT'),
    (RegExp(r'\b(russian|rus|ru)\b'), 'RU'),
    (RegExp(r'\b(arabic|ara)\b'), 'AR'),
    (RegExp(r'\b(indonesian|indo|ind)\b'), 'ID'),
    (RegExp(r'\b(thai|tha|th)\b'), 'TH'),
    (RegExp(r'\b(turkish|tur|tr)\b'), 'TR'),
    (RegExp(r'\b(vietnamese|vie|vi)\b'), 'VI'),
  ];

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

  /// Returns a compact uppercase display code for a server (e.g. `JP`, `EN`,
  /// `MULTI`, `KR`). When [allTracks] is supplied and multiple tracks collapse
  /// to the same base code, appends `·1`, `·2`, etc. so they stay distinct.
  static String shortLabel(
    model.Video video, {
    List<model.Video>? allTracks,
  }) {
    final base = _baseShortLabel(video);
    if (allTracks == null || allTracks.length < 2) return base;

    final matches = <model.Video>[];
    for (final track in allTracks) {
      if (_baseShortLabel(track) == base) {
        matches.add(track);
      }
    }
    if (matches.length < 2) return base;

    final targetKey = videoKey(video);
    final index = matches.indexWhere((t) => videoKey(t) == targetKey);
    if (index == -1) return base;
    return '$base·${index + 1}';
  }

  static String _baseShortLabel(model.Video video) {
    final rawQuality = video.quality?.trim() ?? '';
    final classified = _classifyLanguageLabel(rawQuality);
    if (classified != null) return classified;

    final audioLabels = (video.audios ?? const [])
        .map((a) => a.label?.trim() ?? '')
        .where((l) => l.isNotEmpty)
        .toList();
    if (audioLabels.isNotEmpty) {
      final codes = audioLabels
          .map(_classifyLanguageLabel)
          .whereType<String>()
          .toSet();
      if (codes.length > 1) return 'MULTI';
      if (codes.length == 1) return codes.first;
    }

    return _fallbackShortName(rawQuality);
  }

  static String? _classifyLanguageLabel(String raw) {
    if (raw.trim().isEmpty) return null;
    final normalized = raw
        .toLowerCase()
        .replaceAll(_separators, ' ')
        .replaceAll(_multiSpace, ' ')
        .trim();
    if (normalized.isEmpty) return null;

    final hasMulti = _multiToken.hasMatch(normalized);
    final hasDub = _dubToken.hasMatch(normalized);
    final hasSub = _subToken.hasMatch(normalized);
    if (hasMulti || (hasDub && hasSub)) return 'MULTI';

    for (final (pattern, code) in _otherLanguageTokens) {
      if (pattern.hasMatch(normalized)) return code;
    }

    if (_jpToken.hasMatch(normalized)) return 'JP';
    if (hasSub && !hasDub) return 'JP';
    if (hasDub || _enToken.hasMatch(normalized)) return 'EN';
    if (_rawToken.hasMatch(normalized)) return 'JP';

    return null;
  }

  static String _fallbackShortName(String raw) {
    if (raw.trim().isEmpty) return 'AUTO';
    final cleaned = raw
        .toLowerCase()
        .replaceAll(_separators, ' ')
        .replaceAll(_noiseTokens, ' ')
        .replaceAll(_multiSpace, ' ')
        .trim();
    if (cleaned.isEmpty) {
      final rawUpper = raw.trim().toUpperCase();
      return rawUpper.length <= 7 ? rawUpper : rawUpper.substring(0, 7);
    }
    final upper = cleaned.toUpperCase();
    return upper.length <= 7 ? upper : upper.substring(0, 7).trimRight();
  }

  /// Resolves the destination server for a single-click toggle between the
  /// configured default and backup servers (falling back to the other track
  /// when exactly two playable servers exist).
  static QuickToggleResult resolveQuickToggleTarget({
    required List<model.Video> tracks,
    required model.Video? current,
    required String? defaultLabel,
    required String? backupLabel,
  }) {
    final playable = tracks
        .where((t) => t.url?.trim().isNotEmpty ?? false)
        .toList(growable: false);
    if (playable.isEmpty) {
      return (
        target: null,
        isCurrentlyBackup: false,
        isTargetBackup: false,
      );
    }

    final active = current ?? playable.first;
    final activeKey = videoKey(active);
    final defaultTrack = findMatchingTrack(
      playable,
      defaultLabel,
      requirePlayableUrl: true,
    );
    final backupTrack = findMatchingTrack(
      playable,
      backupLabel,
      requirePlayableUrl: true,
    );

    final isCurrentlyBackup =
        backupTrack != null && videoKey(backupTrack) == activeKey;
    final isCurrentlyDefault =
        defaultTrack != null && videoKey(defaultTrack) == activeKey;

    model.Video? target;
    if (isCurrentlyBackup) {
      if (defaultTrack != null && videoKey(defaultTrack) != activeKey) {
        target = defaultTrack;
      } else if (playable.length == 2) {
        target = playable.firstWhere((t) => videoKey(t) != activeKey);
      }
    } else if (isCurrentlyDefault) {
      if (backupTrack != null && videoKey(backupTrack) != activeKey) {
        target = backupTrack;
      } else if (playable.length == 2) {
        target = playable.firstWhere((t) => videoKey(t) != activeKey);
      }
    } else {
      if (backupTrack != null && videoKey(backupTrack) != activeKey) {
        target = backupTrack;
      } else if (defaultTrack != null && videoKey(defaultTrack) != activeKey) {
        target = defaultTrack;
      } else if (playable.length == 2) {
        target = playable.firstWhere((t) => videoKey(t) != activeKey);
      }
    }

    final isTargetBackup = target != null &&
        backupTrack != null &&
        videoKey(target) == videoKey(backupTrack);

    return (
      target: target,
      isCurrentlyBackup: isCurrentlyBackup,
      isTargetBackup: isTargetBackup,
    );
  }
}
