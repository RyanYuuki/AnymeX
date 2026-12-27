enum AudioLanguageKind {
  /// English or dubbed audio where subtitles default OFF in auto mode.
  dub,

  /// Japanese or other non-English audio where subtitles default ON in auto mode.
  nonEnglish,

  /// Audio language could not be determined from track or stream metadata.
  unknown,
}

/// Pure helpers for deciding whether subtitles should be enabled automatically
/// based on the user's persisted subtitle preference and active audio language.
abstract final class SubtitlePolicy {
  static final RegExp _dubTokenRx = RegExp(r'\b(dub|dubbed)\b');
  static final RegExp _subTokenRx = RegExp(r'\b(sub|subbed)\b');
  static final RegExp _englishTokenRx = RegExp(r'\b(english|eng)\b');
  static final RegExp _originalNonEnglishTokenRx = RegExp(
    r'\b(japanese|jpn|jp|korean|kor|chinese|zho|chi|mandarin|cantonese|orig|original|raw)\b',
  );
  static final RegExp _isoCodeRx = RegExp(r'^[a-z]{2,3}$');

  static const Set<String> _englishCodes = {
    'en',
    'eng',
    'english',
    'enus',
    'engb',
    'enau',
    'enca',
  };

  static const Set<String> _neutralCodes = {
    '',
    'und',
    'unk',
    'mul',
    'zxx',
    'auto',
    'no',
    'none',
    'default',
    'unknown',
  };

  static const Set<String> _nonEnglishNames = {
    'japanese',
    'jp',
    'jpn',
    'korean',
    'chinese',
    'mandarin',
    'cantonese',
    'french',
    'german',
    'spanish',
    'portuguese',
    'italian',
    'russian',
    'hindi',
    'arabic',
    'thai',
    'vietnamese',
    'indonesian',
    'turkish',
    'polish',
    'dutch',
    'swedish',
    'norwegian',
    'danish',
    'finnish',
    'czech',
    'ukrainian',
    'tagalog',
    'filipino',
    'malay',
    'hebrew',
    'persian',
    'farsi',
    'bengali',
    'tamil',
    'telugu',
    'malayalam',
    'punjabi',
    'urdu',
    'greek',
    'romanian',
    'hungarian',
    'bulgarian',
    'croatian',
    'serbian',
    'slovak',
    'slovenian',
    'catalan',
  };

  /// Decides whether subtitles should be automatically enabled for the active media.
  static bool shouldEnableSubtitles({
    required bool rememberedShowSubtitle,
    required bool autoSubtitleByAudio,
    String? externalAudioLabel,
    String? audioTrackLanguage,
    String? audioTrackTitle,
    String? videoQuality,
    List<String> videoAudioLabels = const [],
  }) {
    if (!autoSubtitleByAudio) {
      return rememberedShowSubtitle;
    }

    final kind = detectAudioLanguage(
      externalAudioLabel: externalAudioLabel,
      audioTrackLanguage: audioTrackLanguage,
      audioTrackTitle: audioTrackTitle,
      videoQuality: videoQuality,
      videoAudioLabels: videoAudioLabels,
    );

    return switch (kind) {
      AudioLanguageKind.dub => false,
      AudioLanguageKind.nonEnglish => true,
      AudioLanguageKind.unknown => rememberedShowSubtitle,
    };
  }

  /// Detects whether the active audio is English/Dub, Japanese/other non-English, or unknown.
  static AudioLanguageKind detectAudioLanguage({
    String? externalAudioLabel,
    String? audioTrackLanguage,
    String? audioTrackTitle,
    String? videoQuality,
    List<String> videoAudioLabels = const [],
  }) {
    // 1. User-selected external audio stream wins over container/stream labels.
    final extKind = classifyAudioTrack(title: externalAudioLabel);
    if (extKind != AudioLanguageKind.unknown) return extKind;

    // 2. Active embedded audio track metadata (from mpv/native track info).
    final embKind = classifyAudioTrack(
      language: audioTrackLanguage,
      title: audioTrackTitle,
    );
    if (embKind != AudioLanguageKind.unknown) return embKind;

    // 3. Stream quality label (e.g. "MegaPlay 1080p (Dub)" or "Vidstreaming Sub").
    final videoKind = classifyStreamLabel(videoQuality);
    if (videoKind != AudioLanguageKind.unknown) return videoKind;

    // 4. Single declared external audio stream on the video object.
    if (videoAudioLabels.length == 1) {
      final singleAudioKind = classifyAudioTrack(title: videoAudioLabels.first);
      if (singleAudioKind != AudioLanguageKind.unknown) return singleAudioKind;
    }

    return AudioLanguageKind.unknown;
  }

  /// Classifies an audio track's language code and/or title.
  static AudioLanguageKind classifyAudioTrack({
    String? language,
    String? title,
  }) {
    final langKind = _classifyLanguageCode(language);
    if (langKind != AudioLanguageKind.unknown) return langKind;

    if (title == null || title.trim().isEmpty) {
      return AudioLanguageKind.unknown;
    }

    final normalized = _normalize(title);
    if (normalized.isEmpty) return AudioLanguageKind.unknown;

    final hasOriginalNonEnglish = _originalNonEnglishTokenRx.hasMatch(normalized);
    final hasOtherLanguageName = _containsAnyWord(normalized, _nonEnglishNames);
    final hasDub = _dubTokenRx.hasMatch(normalized);
    final hasEnglish = _englishTokenRx.hasMatch(normalized);

    // Explicit non-English language name wins (e.g. "Hindi Dub", "Japanese (Original)").
    if (hasOriginalNonEnglish || hasOtherLanguageName) {
      return AudioLanguageKind.nonEnglish;
    }
    if (hasDub || hasEnglish) {
      return AudioLanguageKind.dub;
    }

    return AudioLanguageKind.unknown;
  }

  /// Classifies a video stream/quality label such as "1080p (Dub)" or "Gogo Sub".
  static AudioLanguageKind classifyStreamLabel(String? label) {
    if (label == null || label.trim().isEmpty) {
      return AudioLanguageKind.unknown;
    }

    final normalized = _normalize(label);
    if (normalized.isEmpty) return AudioLanguageKind.unknown;

    final hasDub = _dubTokenRx.hasMatch(normalized);
    final hasSub = _subTokenRx.hasMatch(normalized);
    final hasEnglish = _englishTokenRx.hasMatch(normalized);
    final hasNonEnglish = _originalNonEnglishTokenRx.hasMatch(normalized) ||
        _containsAnyWord(normalized, _nonEnglishNames);

    if (hasDub && !hasSub) return AudioLanguageKind.dub;
    if (hasEnglish && !hasSub && !hasNonEnglish) return AudioLanguageKind.dub;
    if (hasSub || hasNonEnglish) return AudioLanguageKind.nonEnglish;

    return AudioLanguageKind.unknown;
  }

  /// Builds a stable signature for the current audio metadata so the controller
  /// can re-evaluate auto-subtitles only when the active audio actually changes.
  static String audioSignature({
    String? externalAudioLabel,
    String? audioTrackId,
    String? audioTrackLanguage,
    String? audioTrackTitle,
    String? videoQuality,
    List<String> videoAudioLabels = const [],
  }) {
    return [
      externalAudioLabel ?? '',
      audioTrackId ?? '',
      audioTrackLanguage ?? '',
      audioTrackTitle ?? '',
      videoQuality ?? '',
      videoAudioLabels.join(','),
    ].join('|');
  }

  static AudioLanguageKind _classifyLanguageCode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return AudioLanguageKind.unknown;

    final trimmed = raw.trim().toLowerCase();
    final primary = trimmed.split(RegExp(r'[-_]')).first;
    final compact = trimmed.replaceAll(RegExp(r'[^a-z]'), '');

    if (_neutralCodes.contains(primary) || _neutralCodes.contains(compact)) {
      return AudioLanguageKind.unknown;
    }
    if (_englishCodes.contains(primary) || _englishCodes.contains(compact)) {
      return AudioLanguageKind.dub;
    }
    if (_nonEnglishNames.contains(primary) ||
        _nonEnglishNames.contains(compact)) {
      return AudioLanguageKind.nonEnglish;
    }
    if (_isoCodeRx.hasMatch(primary)) {
      return AudioLanguageKind.nonEnglish;
    }

    return AudioLanguageKind.unknown;
  }

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  static bool _containsAnyWord(String normalized, Set<String> words) {
    for (final token in normalized.split(' ')) {
      if (words.contains(token)) return true;
    }
    return false;
  }
}
