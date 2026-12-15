class MangaOrderSeason {
  final String label;
  final double? startChapter;
  final double? endChapter;
  final double? startVolume;
  final double? endVolume;

  /// Next chapter resolved against the following season (for example when
  /// one season ends mid-chapter and the next starts on the same chapter).
  final String? nextChapterOverride;

  const MangaOrderSeason({
    required this.label,
    this.startChapter,
    this.endChapter,
    this.startVolume,
    this.endVolume,
    this.nextChapterOverride,
  });

  /// Chapter to read from after the anime stopped. Null when unknown
  /// (for example when the source only gives volumes).
  String? get nextChapter {
    if (nextChapterOverride != null) return nextChapterOverride;
    final end = endChapter;
    if (end == null) return null;
    if (end % 1 == 0) return (end.toInt() + 1).toString();
    return end.ceil().toString();
  }

  String? get startChapterLabel => _label(startChapter);
  String? get endChapterLabel => _label(endChapter);
  String? get startVolumeLabel => _label(startVolume);
  String? get endVolumeLabel => _label(endVolume);

  static String? _label(double? value) {
    if (value == null) return null;
    if (value % 1 == 0) return value.toInt().toString();
    return value.toString();
  }
}

/// Parses MangaBaka's free text anime coverage, for example:
/// `Vol 1, Chap 1 (S1) / Vol 9, Chap 35 (S2)`.
/// Each top-level `/` part is one anime entry (usually a season, or one
/// part of a split season).
///
/// The text is messy in practice (checked against live MangaBaka data):
/// slashes also appear inside labels/notes such as `(1998/1999/2011)` or
/// `(Abridged after Chap 59/EP25 ... , Skips Chap 108)`, some series only
/// give volumes (`Vol 9 (S1)`), and split seasons are listed
/// asymmetrically — one side may give a single season entry while the
/// other lists each part (`S3P1` start vs `S3P2` end, `TYBW P1`..`P4`,
/// `Season 2 Part 1`, cours). Matching is therefore done per season
/// group: parts pair by part number, a single season entry absorbs all
/// of its part ends, and parts whose counterpart only lists the
/// season-level end derive their end from the next part's start.
/// Remaining ungrouped entries match greedily by label similarity and
/// then in order. Results are chapters only: volume numbers are kept
/// internally for continuity checks but never presented as chapters,
/// missing chapter boundaries are inferred from neighbouring seasons
/// when the text gives chapters elsewhere, and seasons with no chapter
/// data at all are dropped.
class MangaOrder {
  static final RegExp _chapterRegex = RegExp(
    r'chap(?:ter)?\.?\s*([\d]+(?:\.\d+)?)',
    caseSensitive: false,
  );
  static final RegExp _volumeRegex = RegExp(
    r'vol(?:ume)?\.?\s*([\d]+(?:\.\d+)?)',
    caseSensitive: false,
  );
  static final RegExp _pageRegex = RegExp(
    r'page\s*(\d+)',
    caseSensitive: false,
  );
  static final RegExp _labelRegex = RegExp(r'\(([^)]+)\)');
  static final RegExp _seasonTokenRegex = RegExp(r'^s(\d+)(?:p(\d+))?$');
  static final RegExp _seasonWordRegex = RegExp(r'^season(\d+)$');
  static final RegExp _partTokenRegex = RegExp(r'^p(\d+)$');
  static final RegExp _numberRegex = RegExp(r'^\d+$');
  static final RegExp _numberPrefixRegex = RegExp(r'^(\d+)');

  static const Map<String, int> _roman = {
    'i': 1,
    'ii': 2,
    'iii': 3,
    'iv': 4,
    'v': 5,
    'vi': 6,
    'vii': 7,
    'viii': 8,
    'ix': 9,
    'x': 10,
  };

  static List<MangaOrderSeason> parse(String? start, String? end) {
    final starts = _parseSegments(start);
    final ends = _parseSegments(end);
    if (starts.isEmpty && ends.isEmpty) return [];

    final startToEnd = <int, int>{};
    final consumedEnds = <int>{};
    final handledStarts = <int>{};
    final handledEnds = <int>{};
    final labelOverrides = <int, String>{};

    // Phase A: match season groups (S3, TYBW, ...) part by part.
    // A season may be listed as one entry on one side and as separate
    // parts on the other, and part numbers may differ between sides
    // (S3P1 start vs S3P2 end). Ends that are not consumed here return
    // to the pool for phase B — duplicates/mislabels happen in the
    // source data (e.g. Konosuba lists two "(S2)" ends, the first of
    // which is really S1's end).
    final startGroups = _groupBySeason(starts);
    final endGroups = _groupBySeason(ends);
    for (final key in startGroups.keys) {
      final sIdx = startGroups[key]!;
      final eIdx = endGroups[key];
      if (eIdx == null || eIdx.isEmpty) continue;
      handledStarts.addAll(sIdx);

      final groupPairs = <int, int>{};
      final groupConsumed = <int>{};

      if (sIdx.length == 1) {
        // One start entry for the whole season runs to the last end.
        // Earlier ends are only consumed when they are numbered parts
        // of this season; unnumbered duplicates stay in the pool.
        final useEnd = eIdx.last;
        groupPairs[sIdx.single] = useEnd;
        groupConsumed.add(useEnd);
        final usePart = ends[useEnd].part;
        if (usePart != null) {
          for (final j in eIdx) {
            if (j != useEnd &&
                ends[j].part != null &&
                ends[j].part != usePart) {
              groupConsumed.add(j);
            }
          }
        }
        final startSeg = starts[sIdx.single];
        final partsDiffer = startSeg.part != null &&
            usePart != null &&
            startSeg.part != usePart;
        if (partsDiffer || groupConsumed.length > 1) {
          final stripped = _stripPartLabel(startSeg.label) ??
              _stripPartLabel(ends[useEnd].label);
          if (stripped != null) labelOverrides[sIdx.single] = stripped;
        }
      } else if (eIdx.length == 1) {
        // Several start parts, one season-level end: it belongs to the
        // last part (or the part it names). Earlier parts derive their
        // end from the next part's start in synthesis below.
        final onlyEnd = eIdx.single;
        final endPart = ends[onlyEnd].part;
        var target = sIdx.last;
        if (endPart != null) {
          final matching = [
            for (final i in sIdx)
              if (starts[i].part == endPart) i,
          ];
          if (matching.isNotEmpty) target = matching.last;
        }
        groupPairs[target] = onlyEnd;
        groupConsumed.add(onlyEnd);
      } else {
        // Parts on both sides: pair by part number first, then in
        // order. Ends left over after the last paired end are later
        // parts and attach to the last start part; earlier leftovers
        // return to the pool.
        final freeEnds = [...eIdx];
        for (final i in sIdx) {
          final part = starts[i].part;
          if (part == null) continue;
          final j = freeEnds.where((j) => ends[j].part == part).firstOrNull;
          if (j != null) {
            groupPairs[i] = j;
            freeEnds.remove(j);
          }
        }
        final freeStarts = [
          for (final i in sIdx)
            if (!groupPairs.containsKey(i)) i,
        ];
        final zipCount = freeStarts.length < freeEnds.length
            ? freeStarts.length
            : freeEnds.length;
        for (var k = 0; k < zipCount; k++) {
          groupPairs[freeStarts[k]] = freeEnds.removeAt(0);
        }
        if (freeEnds.isNotEmpty && groupPairs.isNotEmpty) {
          final maxPairedEnd = groupPairs.values.reduce(
            (a, b) => a > b ? a : b,
          );
          final laterEnds = [
            for (final j in freeEnds)
              if (j > maxPairedEnd) j,
          ];
          if (laterEnds.isNotEmpty) {
            groupPairs[sIdx.last] = laterEnds.last;
            groupConsumed.addAll(laterEnds);
          }
        }
        groupConsumed.addAll(groupPairs.values);
      }

      startToEnd.addAll(groupPairs);
      consumedEnds.addAll(groupConsumed);
      handledEnds.addAll(groupConsumed);
    }

    // Phase B: greedy label matching for entries outside matched
    // season groups, then align leftovers in order.
    final poolStarts = [
      for (var i = 0; i < starts.length; i++)
        if (!handledStarts.contains(i)) i,
    ];
    final poolEnds = [
      for (var j = 0; j < ends.length; j++)
        if (!handledEnds.contains(j)) j,
    ];
    final scores = <(int, int, int)>[]; // (score, startIndex, endIndex)
    for (final i in poolStarts) {
      for (final j in poolEnds) {
        final score = _matchScore(starts[i].label, ends[j].label);
        if (score > 0) scores.add((score, i, j));
      }
    }
    scores.sort((a, b) {
      if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
      final distA = (a.$2 - a.$3).abs();
      final distB = (b.$2 - b.$3).abs();
      if (distA != distB) return distA.compareTo(distB);
      if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
      return a.$3.compareTo(b.$3);
    });
    final poolUsedEnds = <int>{};
    for (final (_, i, j) in scores) {
      if (startToEnd.containsKey(i) || poolUsedEnds.contains(j)) continue;
      startToEnd[i] = j;
      poolUsedEnds.add(j);
      consumedEnds.add(j);
    }
    final freePoolStarts = [
      for (final i in poolStarts)
        if (!startToEnd.containsKey(i)) i,
    ];
    final freePoolEnds = [
      for (final j in poolEnds)
        if (!poolUsedEnds.contains(j)) j,
    ];
    final paired = freePoolStarts.length < freePoolEnds.length
        ? freePoolStarts.length
        : freePoolEnds.length;
    for (var k = 0; k < paired; k++) {
      startToEnd[freePoolStarts[k]] = freePoolEnds[k];
      consumedEnds.add(freePoolEnds[k]);
    }

    final entries = <_Entry>[];
    for (var i = 0; i < starts.length; i++) {
      final endIndex = startToEnd[i];
      entries.add(
        _Entry(
          start: starts[i],
          end: endIndex != null ? ends[endIndex] : null,
          endIndex: endIndex ?? -1,
          label: labelOverrides[i] ??
              _displayLabel(
                starts[i].label,
                endIndex != null ? ends[endIndex].label : null,
              ),
        ),
      );
    }
    // End-only entries keep their chronological place: insert before the
    // first matched entry whose end comes later in the end text.
    for (var j = 0; j < ends.length; j++) {
      if (consumedEnds.contains(j)) continue;
      final entry = _Entry(
        start: null,
        end: ends[j],
        endIndex: j,
        label: ends[j].label ?? '',
      );
      final insertAt = entries.indexWhere(
        (e) => e.endIndex != -1 && e.endIndex > j,
      );
      if (insertAt == -1) {
        entries.add(entry);
      } else {
        entries.insert(insertAt, entry);
      }
    }

    entries.removeWhere(
      (e) =>
          e.start?.chapter == null &&
          e.start?.volume == null &&
          e.end?.chapter == null &&
          e.end?.volume == null,
    );
    if (entries.isEmpty) return [];

    // Parts of a split season whose end side only lists the season as a
    // whole have no end of their own. The next part starts where this
    // part stopped (split cours air back-to-back), so derive this
    // part's end from the next part's start.
    for (var i = 0; i + 1 < entries.length; i++) {
      final entry = entries[i];
      final next = entries[i + 1];
      final start = entry.start;
      final nextStart = next.start;
      if (entry.end != null || start == null || nextStart == null) continue;
      final group = start.groupKey;
      if (group == null || group != nextStart.groupKey) continue;
      final startChapter = start.chapter;
      final nextChapter = nextStart.chapter;
      if (startChapter != null && nextChapter != null) {
        if (nextChapter > startChapter) {
          entry.synthesizedEndChapter = nextChapter - 1;
          entry.synthesizedNext = MangaOrderSeason._label(nextChapter);
        } else if (nextChapter == startChapter &&
            (start.page != null || nextStart.page != null)) {
          entry.synthesizedNext = MangaOrderSeason._label(nextChapter);
        }
        continue;
      }
      final startVolume = start.volume;
      final nextVolume = nextStart.volume;
      if (startVolume != null &&
          nextVolume != null &&
          nextVolume > startVolume) {
        entry.synthesizedEndVolume = nextVolume - 1;
      }
    }

    // Chapters only: some seasons are listed by volume while their
    // neighbours (in the same text) give chapters. Seasons air in
    // order, so a missing end chapter is the chapter before the next
    // season starts, and a missing start chapter is the chapter after
    // the previous season ends. Volume continuity guards against
    // re-adaptations that restart at volume 1. Two passes let chains
    // of volume-only seasons fill in from a chaptered neighbour.
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i + 1 < entries.length; i++) {
        final entry = entries[i];
        if (entry.start == null || _knownEndChapter(entry) != null) {
          continue;
        }
        final next = entries[i + 1];
        if (next.start == null) continue;
        final nextStartChapter = _knownStartChapter(next);
        if (nextStartChapter == null) continue;
        if (!_sequentialVolumes(entry, next)) continue;
        final inferredEnd = nextStartChapter - 1;
        final startChapter = _knownStartChapter(entry);
        if (startChapter != null && inferredEnd < startChapter) continue;
        entry.inferredEndChapter = inferredEnd;
      }
      for (var i = 1; i < entries.length; i++) {
        final entry = entries[i];
        if (entry.start == null || _knownStartChapter(entry) != null) {
          continue;
        }
        final prev = entries[i - 1];
        final prevEndChapter = _knownEndChapter(prev);
        if (prevEndChapter == null) continue;
        if (!_sequentialVolumes(prev, entry)) continue;
        final inferredStart = prevEndChapter + 1;
        final endChapter = _knownEndChapter(entry);
        if (endChapter != null && inferredStart > endChapter) continue;
        entry.inferredStartChapter = inferredStart;
      }
    }

    // A single entry has no season to name. Its label is usually a note.
    final hideLabels = entries.length <= 1;

    final seasons = [
      for (var i = 0; i < entries.length; i++)
        _toSeason(
          entries[i],
          i + 1 < entries.length ? entries[i + 1].start : null,
          hideLabel: hideLabels,
        ),
    ];

    // Chapters only: drop seasons that have no chapter information at
    // all (pure volume coverage). If nothing chapter-backed remains
    // the caller sees no data, same as missing coverage.
    final chapterSeasons = seasons
        .where(
          (s) =>
              s.startChapter != null ||
              s.endChapter != null ||
              s.nextChapter != null,
        )
        .toList();
    if (chapterSeasons.length == 1 && chapterSeasons.single.label.isNotEmpty) {
      final only = chapterSeasons.single;
      return [
        MangaOrderSeason(
          label: '',
          startChapter: only.startChapter,
          endChapter: only.endChapter,
          startVolume: only.startVolume,
          endVolume: only.endVolume,
          nextChapterOverride: only.nextChapterOverride,
        ),
      ];
    }
    return chapterSeasons;
  }

  static double? _knownStartChapter(_Entry entry) =>
      entry.start?.chapter ?? entry.inferredStartChapter;

  static double? _knownEndChapter(_Entry entry) =>
      entry.end?.chapter ??
      entry.synthesizedEndChapter ??
      entry.inferredEndChapter;

  /// True when [later]'s first volume is not before [earlier]'s last
  /// volume (or volumes are unknown), i.e. they are sequential seasons
  /// rather than a re-adaptation restarting at volume 1.
  static bool _sequentialVolumes(_Entry earlier, _Entry later) {
    final earlierEndVolume =
        earlier.end?.volume ?? earlier.synthesizedEndVolume;
    final laterStartVolume = later.start?.volume;
    if (earlierEndVolume == null || laterStartVolume == null) return true;
    return laterStartVolume >= earlierEndVolume;
  }

  static Map<String, List<int>> _groupBySeason(
    List<_CoverageSegment> segments,
  ) {
    final groups = <String, List<int>>{};
    for (var i = 0; i < segments.length; i++) {
      final key = segments[i].groupKey;
      if (key == null) continue;
      (groups[key] ??= []).add(i);
    }
    return groups;
  }

  static MangaOrderSeason _toSeason(
    _Entry entry,
    _CoverageSegment? next, {
    required bool hideLabel,
  }) {
    double? startChapter =
        entry.start?.chapter ?? entry.inferredStartChapter;
    double? endChapter = entry.end?.chapter ??
        entry.synthesizedEndChapter ??
        entry.inferredEndChapter;
    double? startVolume = entry.start?.volume;
    double? endVolume = entry.end?.volume ?? entry.synthesizedEndVolume;

    // Guard against inverted ranges from contradictory data.
    if (startChapter != null &&
        endChapter != null &&
        startChapter > endChapter) {
      startChapter = null;
    }
    if (startVolume != null && endVolume != null && startVolume > endVolume) {
      startVolume = null;
    }

    String? override = entry.synthesizedNext;
    if (override == null) {
      // Continuity: the next season/part starts on the very chapter
      // this one ended on ("Chap 54 Page 4" -> "Chap 54 Page 5", or
      // season ranges that both include the boundary chapter), so
      // reading continues on that chapter instead of the one after it.
      final nextChapter = next?.chapter;
      if (endChapter != null &&
          nextChapter != null &&
          nextChapter == endChapter) {
        override = MangaOrderSeason._label(nextChapter);
      }
    }

    return MangaOrderSeason(
      label: hideLabel ? '' : entry.label,
      startChapter: startChapter,
      endChapter: endChapter,
      startVolume: startVolume,
      endVolume: endVolume,
      nextChapterOverride: override,
    );
  }

  static String _displayLabel(String? startLabel, String? endLabel) {
    final start = startLabel?.trim() ?? '';
    final end = endLabel?.trim() ?? '';
    if (start.isEmpty) return end;
    if (end.isEmpty) return start;
    // Combined labels such as "2003/Brotherhood" paired with the single
    // "Brotherhood" end read better under the shorter end label.
    final startTokens = _tokens(start);
    final endTokens = _tokens(end);
    if (startTokens.length >= 2 &&
        endTokens.length < startTokens.length &&
        endTokens.every(startTokens.contains)) {
      return end;
    }
    return start;
  }

  /// Label with any part marker removed: `S3P1` -> `S3`,
  /// `TYBW P1` -> `TYBW`, `Season 2 Part 1` -> `Season 2`.
  static String? _stripPartLabel(String? label) {
    if (label == null || label.trim().isEmpty) return null;
    final words = label.trim().split(RegExp(r'\s+'));
    final kept = <String>[];
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final lower = word.toLowerCase();
      final seasonMatch = RegExp(
        r'^s(\d+)p\d+$',
        caseSensitive: false,
      ).firstMatch(word);
      if (seasonMatch != null) {
        kept.add('S${seasonMatch.group(1)}');
        continue;
      }
      if (_partTokenRegex.hasMatch(lower)) continue;
      if (lower == 'part' || lower == 'cour') {
        // Drop the following part number/roman as well.
        if (i + 1 < words.length &&
            (_numberRegex.hasMatch(words[i + 1]) ||
                _roman.containsKey(words[i + 1].toLowerCase()))) {
          i++;
        }
        continue;
      }
      kept.add(word);
    }
    final result = kept.join(' ').trim();
    return result.isEmpty ? null : result;
  }

  /// 100 exact, 80 shorter label fully contained in the longer,
  /// 60 same base season (`S3P1`/`S3P2`), 30+ shared tokens, else 0.
  static int _matchScore(String? a, String? b) {
    final tokensA = _tokens(a);
    final tokensB = _tokens(b);
    if (tokensA.isEmpty || tokensB.isEmpty) return 0;
    if (tokensA.join() == tokensB.join()) return 100;
    final setA = tokensA.toSet();
    final setB = tokensB.toSet();
    if (setA.containsAll(setB) || setB.containsAll(setA)) return 80;
    final baseA = _baseSeason(tokensA);
    if (baseA != null && baseA == _baseSeason(tokensB)) return 60;
    final overlap = setA.intersection(setB).length;
    if (overlap > 0) return 30 + overlap;
    return 0;
  }

  static List<String> _tokens(String? label) {
    if (label == null || label.trim().isEmpty) return [];
    return label
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// Base season token with any part suffix removed: `s3p1` -> `s3`,
  /// `season 2` -> `s2`. Null when the label names no season.
  static String? _baseSeason(List<String> tokens) {
    for (var i = 0; i < tokens.length; i++) {
      final match = _seasonTokenRegex.firstMatch(tokens[i]);
      if (match != null) return 's${match.group(1)}';
      if (tokens[i] == 'season' && i + 1 < tokens.length) {
        final numMatch = _numberPrefixRegex.firstMatch(tokens[i + 1]);
        if (numMatch != null) return 's${numMatch.group(1)}';
      }
      final seasonMatch = _seasonWordRegex.firstMatch(tokens[i]);
      if (seasonMatch != null) return 's${seasonMatch.group(1)}';
    }
    return null;
  }

  /// Season group key and part number for a label. `S3P1` -> (`s3`, 1),
  /// `Season 2 Part 1` -> (`s2`, 1), `TYBW P2` -> (`tybw`, 2),
  /// `Cour 1` -> (`cour`, 1). The key is null for labels with neither a
  /// season nor a part marker (handled by label matching instead).
  static (String?, int?) _seasonGroup(List<String> tokens) {
    final keyTokens = <String>[];
    int? part;
    var hasSeason = false;
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final seasonMatch = _seasonTokenRegex.firstMatch(token);
      if (seasonMatch != null) {
        hasSeason = true;
        keyTokens.add('s${seasonMatch.group(1)}');
        if (seasonMatch.group(2) != null) {
          part = int.tryParse(seasonMatch.group(2)!);
        }
        continue;
      }
      if (token == 'season' && i + 1 < tokens.length) {
        final numMatch = _numberPrefixRegex.firstMatch(tokens[i + 1]);
        if (numMatch != null && _numberRegex.hasMatch(tokens[i + 1])) {
          hasSeason = true;
          keyTokens.add('s${numMatch.group(1)}');
          i++;
          continue;
        }
      }
      final seasonWordMatch = _seasonWordRegex.firstMatch(token);
      if (seasonWordMatch != null) {
        hasSeason = true;
        keyTokens.add('s${seasonWordMatch.group(1)}');
        continue;
      }
      final partMatch = _partTokenRegex.firstMatch(token);
      if (partMatch != null) {
        part = int.tryParse(partMatch.group(1)!);
        continue;
      }
      if ((token == 'part' || token == 'cour') && i + 1 < tokens.length) {
        final nextToken = tokens[i + 1];
        if (_numberRegex.hasMatch(nextToken)) {
          part = int.tryParse(nextToken);
          i++;
          continue;
        }
        final roman = _roman[nextToken];
        if (roman != null) {
          part = roman;
          i++;
          continue;
        }
      }
      keyTokens.add(token);
    }
    if (!hasSeason && part == null) return (null, null);
    if (keyTokens.isEmpty) {
      // Label was only a part marker (e.g. "Cour 1", "Part 2").
      final marker = tokens.contains('cour') ? 'cour' : 'part';
      return (marker, part);
    }
    return (keyTokens.join(), part);
  }

  /// Split on `/` that are not inside parentheses, so labels and notes
  /// like `(1998/1999/2011)` stay in one piece.
  static List<String> _splitTopLevel(String text) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var depth = 0;
    for (final char in text.split('')) {
      if (char == '(') depth++;
      if (char == ')') depth = depth > 0 ? depth - 1 : 0;
      if (char == '/' && depth == 0) {
        parts.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    parts.add(buffer.toString());
    return parts;
  }

  static List<_CoverageSegment> _parseSegments(String? text) {
    if (text == null || text.trim().isEmpty) return [];
    final segments = <_CoverageSegment>[];
    for (final raw in _splitTopLevel(text)) {
      final part = raw.trim();
      if (part.isEmpty || part.toLowerCase() == 'null') continue;
      final chapterMatch = _chapterRegex.firstMatch(part);
      final volumeMatch = _volumeRegex.firstMatch(part);
      final chapter =
          chapterMatch != null ? double.tryParse(chapterMatch.group(1)!) : null;
      final volume =
          volumeMatch != null ? double.tryParse(volumeMatch.group(1)!) : null;
      int? page;
      if (chapterMatch != null) {
        final rest = part.substring(chapterMatch.end);
        final pageMatch = _pageRegex.firstMatch(rest);
        page = pageMatch != null ? int.tryParse(pageMatch.group(1)!) : null;
      }
      final label = _labelRegex.firstMatch(part)?.group(1)?.trim();
      // Trailing note segments ("Skips Chap 256-262") are not entries.
      final lowerPart = part.toLowerCase();
      if (label == null &&
          (lowerPart.startsWith('skip') ||
              lowerPart.startsWith('partly skip') ||
              lowerPart.startsWith('based on'))) {
        continue;
      }
      if (chapter == null &&
          volume == null &&
          (label == null || label.isEmpty)) {
        continue;
      }
      final (groupKey, partNumber) = _seasonGroup(_tokens(label));
      segments.add(
        _CoverageSegment(
          chapter: chapter,
          volume: volume,
          page: page,
          label: label,
          groupKey: groupKey,
          part: partNumber,
        ),
      );
    }
    return segments;
  }
}

class _Entry {
  final _CoverageSegment? start;
  final _CoverageSegment? end;
  final int endIndex;
  final String label;
  double? synthesizedEndChapter;
  double? synthesizedEndVolume;
  String? synthesizedNext;
  double? inferredStartChapter;
  double? inferredEndChapter;

  _Entry({this.start, this.end, required this.endIndex, required this.label});
}

class _CoverageSegment {
  final double? chapter;
  final double? volume;
  final int? page;
  final String? label;
  final String? groupKey;
  final int? part;

  const _CoverageSegment({
    this.chapter,
    this.volume,
    this.page,
    this.label,
    this.groupKey,
    this.part,
  });
}
