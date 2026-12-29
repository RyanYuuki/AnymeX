import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';

class ProfileStatsBuilder {
  static ProfileStatistics fromLists({
    List<TrackedMedia> animeList = const [],
    List<TrackedMedia> mangaList = const [],
    AnimeStats? baseAnime,
    MangaStats? baseManga,
  }) {
    final anime = _mergeAnime(baseAnime, _computeAnime(animeList));
    final manga = _mergeManga(baseManga, _computeManga(mangaList));
    return ProfileStatistics(animeStats: anime, mangaStats: manga);
  }

  static AnimeStats _computeAnime(List<TrackedMedia> items) {
    if (items.isEmpty) return AnimeStats();
    int totalEp = 0;
    double scoreSum = 0;
    int scoreCount = 0;
    final statusMap = <String, int>{};
    final scoreMap = <int, int>{};

    for (final item in items) {
      final status = (item.watchingStatus ?? '').toUpperCase();
      if (status.isNotEmpty) {
        statusMap[status] = (statusMap[status] ?? 0) + 1;
      }
      final ep = int.tryParse(item.episodeCount ?? '') ?? 0;
      if (ep > 0) totalEp += ep;

      final score = double.tryParse(item.score ?? '') ?? 0;
      if (score > 0) {
        scoreSum += score;
        scoreCount++;
        final bucket = score.round().clamp(1, 100);
        scoreMap[bucket] = (scoreMap[bucket] ?? 0) + 1;
      }
    }

    final mean = scoreCount > 0 ? (scoreSum / scoreCount) : 0.0;
    return AnimeStats(
      animeCount: items.length.toString(),
      episodesWatched: totalEp.toString(),
      meanScore: mean > 0 ? mean.toStringAsFixed(1) : '0',
      minutesWatched: (totalEp * 24).toString(),
      statuses: statusMap.entries
          .map((e) => TypeStat(
                type: e.key,
                count: e.value,
                meanScore: 0,
                amount: 0,
              ))
          .toList(),
      scores: scoreMap.entries
          .map((e) => ScoreStat(
                score: e.key,
                count: e.value,
                amount: 0,
                meanScore: 0,
              ))
          .toList()
        ..sort((a, b) => a.score.compareTo(b.score)),
    );
  }

  static MangaStats _computeManga(List<TrackedMedia> items) {
    if (items.isEmpty) return MangaStats();
    int totalCh = 0;
    double scoreSum = 0;
    int scoreCount = 0;
    final statusMap = <String, int>{};
    final scoreMap = <int, int>{};

    for (final item in items) {
      final status = (item.watchingStatus ?? '').toUpperCase();
      if (status.isNotEmpty) {
        statusMap[status] = (statusMap[status] ?? 0) + 1;
      }
      final ch = int.tryParse(item.episodeCount ?? '') ?? 0;
      if (ch > 0) totalCh += ch;

      final score = double.tryParse(item.score ?? '') ?? 0;
      if (score > 0) {
        scoreSum += score;
        scoreCount++;
        final bucket = score.round().clamp(1, 100);
        scoreMap[bucket] = (scoreMap[bucket] ?? 0) + 1;
      }
    }

    final mean = scoreCount > 0 ? (scoreSum / scoreCount) : 0.0;
    return MangaStats(
      mangaCount: items.length.toString(),
      chaptersRead: totalCh.toString(),
      volumesRead: '0',
      meanScore: mean > 0 ? mean.toStringAsFixed(1) : '0',
      statuses: statusMap.entries
          .map((e) => TypeStat(
                type: e.key,
                count: e.value,
                meanScore: 0,
                amount: 0,
              ))
          .toList(),
      scores: scoreMap.entries
          .map((e) => ScoreStat(
                score: e.key,
                count: e.value,
                amount: 0,
                meanScore: 0,
              ))
          .toList()
        ..sort((a, b) => a.score.compareTo(b.score)),
    );
  }

  static AnimeStats _mergeAnime(AnimeStats? base, AnimeStats computed) {
    if (base == null) return computed;
    return AnimeStats(
      animeCount: _pick(base.animeCount, computed.animeCount),
      episodesWatched: _pick(base.episodesWatched, computed.episodesWatched),
      minutesWatched: _pick(base.minutesWatched, computed.minutesWatched),
      meanScore: _pick(base.meanScore, computed.meanScore),
      standardDeviation: base.standardDeviation,
      statuses: base.statuses.isNotEmpty ? base.statuses : computed.statuses,
      scores: base.scores.isNotEmpty ? base.scores : computed.scores,
      formats: base.formats,
      genres: base.genres,
      tags: base.tags,
      staff: base.staff,
      voiceActors: base.voiceActors,
      studios: base.studios,
      countries: base.countries,
      releaseYears: base.releaseYears,
      startYears: base.startYears,
    );
  }

  static MangaStats _mergeManga(MangaStats? base, MangaStats computed) {
    if (base == null) return computed;
    return MangaStats(
      mangaCount: _pick(base.mangaCount, computed.mangaCount),
      chaptersRead: _pick(base.chaptersRead, computed.chaptersRead),
      volumesRead: _pick(base.volumesRead, computed.volumesRead),
      meanScore: _pick(base.meanScore, computed.meanScore),
      standardDeviation: base.standardDeviation,
      statuses: base.statuses.isNotEmpty ? base.statuses : computed.statuses,
      scores: base.scores.isNotEmpty ? base.scores : computed.scores,
      formats: base.formats,
      genres: base.genres,
      tags: base.tags,
      staff: base.staff,
      countries: base.countries,
      releaseYears: base.releaseYears,
      startYears: base.startYears,
    );
  }

  static String? _pick(String? primary, String? fallback) {
    if (primary != null && primary.isNotEmpty && primary != '0' && primary != '0.0') {
      return primary;
    }
    return fallback;
  }
}
