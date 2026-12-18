import 'package:anymex/l10n/l10n_extension.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:get/get.dart';
import 'dart:convert';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/mangaupdates/anime_adaptation.dart';
import 'package:anymex/models/mangaupdates/manga_order.dart';
import 'package:anymex/models/mangaupdates/next_release.dart';
import 'package:anymex/models/mangaupdates/news_item.dart';
import 'package:http/http.dart' as http;

class MangaAnimeUtil {
  static const String _baseUrl = 'https://api.mangabaka.org/v1';

  static const Map<String, String> _muHeaders = {
    "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
    "Referer": "https://www.mangaupdates.com/"
  };

  static Future<List<NewsItem>> getMangaNovelNews(Media media) async {
    try {
      final seriesData = await _getSeriesFromId(media);
      if (seriesData == null || seriesData.isEmpty) return [];

      final int bakaId = seriesData[0]['id'];

      final response =
          await http.get(Uri.parse('$_baseUrl/series/$bakaId/news'));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic>? newsData = data['data'];
        if (newsData == null) return [];

        return newsData.map((json) => NewsItem.fromMangaBaka(json)).toList();
      }
      return [];
    } catch (e) {
      print("MangaBaka News Error: $e");
      return [];
    }
  }

  static Future<List<NewsItem>> getAnimeNews(Media media) async {
    try {
      // kuroiru uses MAL ID
      final malId = media.idMal.isEmpty ? media.id : media.idMal;
      final response =
          await http.get(Uri.parse('https://kuroiru.co/api/anime/$malId'));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic>? newsData = data['news'];
        if (newsData == null) return [];
        final newsList =
            newsData.map((json) => NewsItem.fromKuroiru(json)).toList();
        newsList.sort(
            (a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
        return newsList;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  /// Get anime adaptation details using AniList or MAL ID
  static Future<AnimeAdaptation> getAnimeAdaptation(Media media) async {
    try {
      final seriesData = await _getSeriesFromId(media);
      if (seriesData == null || seriesData.isEmpty) {
        return AnimeAdaptation(
          hasAdaptation: false,
          error: Get.context!.l10n.noSeriesFoundForMedia,
        );
      }

      final series = seriesData[0];

      if (series['has_anime'] == true && series['anime'] != null) {
        final animeData = series['anime'];
        final start = animeData['start'] as String?;
        final end = animeData['end'] as String?;

        if (start != null || end != null) {
          return AnimeAdaptation(
            animeStart: start,
            animeEnd: end,
            hasAdaptation: true,
          );
        }
      }
      return AnimeAdaptation(hasAdaptation: false);
    } catch (error) {
      return AnimeAdaptation(
        hasAdaptation: false,
        error: error.toString(),
      );
    }
  }

  /// Manga chapters adapted by each season of the anime, from MangaBaka's
  /// free text anime coverage. Empty when no data exists.
  static Future<List<MangaOrderSeason>> getMangaOrder(Media media) async {
    try {
      // Relations only carry AniList manga ids for AniList-sourced
      // media. MAL/Simkl/extension media (and relation-less media)
      // fall back to a MangaBaka title search so the tile still shows.
      // A relations hit whose titles don't match this media at all is
      // rejected: non-AniList relation ids can collide with unrelated
      // AniList ids in the same numeric range.
      var series = await _getMangaSeries(media);
      if (series != null &&
          seriesTitleScore(series, _mediaTitles(media)) < 50) {
        series = null;
      }
      series ??= await _getMangaSeriesByTitle(media);
      final anime = series?['anime'];
      if (anime is! Map) return [];
      return MangaOrder.parse(
        anime['start']?.toString(),
        anime['end']?.toString(),
      );
    } catch (_) {
      return [];
    }
  }

  /// Finds the manga series of an anime through its manga relations.
  static Future<Map<String, dynamic>?> _getMangaSeries(Media media) async {
    final candidates = (media.relations ?? [])
        .where((relation) => relation.type.toUpperCase() == 'MANGA')
        .toList()
      ..sort((a, b) => _relationRank(a.relationType)
          .compareTo(_relationRank(b.relationType)));

    for (final relation in candidates.take(6)) {
      try {
        final response = await http
            .get(
              Uri.parse('$_baseUrl/source/anilist/${relation.id}'),
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) continue;
        final data = json.decode(response.body);
        final series = (data['data']?['series'] as List<dynamic>?) ?? [];
        for (final entry in series) {
          if (entry is! Map) continue;
          final anime = entry['anime'];
          if (anime is! Map) continue;
          if (anime['start'] == null && anime['end'] == null) continue;
          return Map<String, dynamic>.from(entry);
        }
      } catch (_) {}
    }
    return null;
  }

  /// Fallback lookup by title for media whose relations do not carry
  /// AniList manga ids (MAL, Simkl, extensions, relation-less media).
  /// Picks the best title-matching MangaBaka series that has anime
  /// coverage data.
  static Future<Map<String, dynamic>?> _getMangaSeriesByTitle(
    Media media,
  ) async {
    final mediaTitles = _mediaTitles(media);
    if (mediaTitles.isEmpty) return null;

    final queries = <String>[];
    for (final title in [media.englishTitle, media.title, media.romajiTitle]) {
      if (title == null || !_isUsableTitle(title)) continue;
      if (queries.any((q) => q.toLowerCase() == title.toLowerCase())) {
        continue;
      }
      queries.add(title);
      if (queries.length == 2) break;
    }

    Map<String, dynamic>? best;
    var bestScore = 0;
    for (final query in queries) {
      try {
        final response = await http
            .get(
              Uri.parse(
                '$_baseUrl/series/search?q=${Uri.encodeQueryComponent(query)}',
              ),
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) continue;
        final data = json.decode(response.body);
        final results = (data['data'] as List<dynamic>?) ?? [];
        for (final entry in results.take(10)) {
          if (entry is! Map) continue;
          final anime = entry['anime'];
          if (anime is! Map) continue;
          if (anime['start'] == null && anime['end'] == null) continue;
          final score = seriesTitleScore(entry, mediaTitles);
          if (score > bestScore) {
            bestScore = score;
            best = Map<String, dynamic>.from(entry);
          }
        }
      } catch (_) {}
      if (bestScore >= 100) break;
    }
    return bestScore >= 50 ? best : null;
  }

  static List<String> _mediaTitles(Media media) {
    final titles = <String>[];
    final seen = <String>{};
    for (final title in [
      media.title,
      media.englishTitle,
      media.romajiTitle,
      media.nativeTitle,
      ...media.synonyms.take(5),
    ]) {
      if (title == null || !_isUsableTitle(title)) continue;
      if (!seen.add(title.toLowerCase())) continue;
      titles.add(title);
    }
    return titles;
  }

  static bool _isUsableTitle(String title) {
    final trimmed = title.trim();
    return trimmed.isNotEmpty && trimmed != '?' && trimmed != '??';
  }

  /// How well a MangaBaka series entry's titles match the media's
  /// titles: 100 exact, 80 containment, otherwise token overlap.
  @visibleForTesting
  static int seriesTitleScore(
      Map<dynamic, dynamic> entry, List<String> mediaTitles) {
    final candidateTitles = <String>[];
    void collect(dynamic value) {
      if (value is String) {
        if (_isUsableTitle(value)) candidateTitles.add(value);
      } else if (value is Map) {
        value.forEach((_, v) => collect(v));
      } else if (value is List) {
        for (final v in value) {
          collect(v);
        }
      }
    }

    collect(entry['title']);
    collect(entry['romanized_title']);
    collect(entry['native_title']);
    collect(entry['titles']);
    final secondary = entry['secondary_titles'];
    if (secondary is Map) {
      for (final list in secondary.values) {
        if (list is List) {
          for (final item in list) {
            if (item is Map) collect(item['title']);
          }
        }
      }
    }

    final mediaNorms = [
      for (final t in mediaTitles) _normalizeTitle(t),
    ].where((t) => t.isNotEmpty).toList();
    var best = 0;
    for (final candidate in candidateTitles) {
      final candidateNorm = _normalizeTitle(candidate);
      if (candidateNorm.isEmpty) continue;
      for (final mediaNorm in mediaNorms) {
        if (candidateNorm == mediaNorm) return 100;
        final shorter =
            candidateNorm.length < mediaNorm.length ? candidateNorm : mediaNorm;
        final longer =
            candidateNorm.length < mediaNorm.length ? mediaNorm : candidateNorm;
        if (shorter.length >= 4 && longer.contains(shorter)) {
          if (best < 80) best = 80;
          continue;
        }
        final candidateTokens = candidateNorm.split(' ').toSet();
        final mediaTokens = mediaNorm.split(' ').toSet();
        final union = candidateTokens.union(mediaTokens);
        if (union.isEmpty) continue;
        final overlap = candidateTokens.intersection(mediaTokens).length;
        final score = (overlap / union.length * 100).round();
        if (score > best) best = score;
      }
    }
    return best;
  }

  /// Lowercase, punctuation-insensitive form (keeps non-Latin scripts).
  static String _normalizeTitle(String title) {
    final buffer = StringBuffer();
    var lastWasSpace = true;
    for (final rune in title.toLowerCase().runes) {
      final isWord = (rune >= 97 && rune <= 122) || // a-z
          (rune >= 48 && rune <= 57) || // 0-9
          rune > 127; // keep other scripts as-is
      if (isWord) {
        buffer.writeCharCode(rune);
        lastWasSpace = false;
      } else if (!lastWasSpace) {
        buffer.write(' ');
        lastWasSpace = true;
      }
    }
    return buffer.toString().trim();
  }

  /// The source manga comes first, side stories come later.
  static int _relationRank(String relationType) {
    switch (relationType.toUpperCase()) {
      case 'SOURCE':
      case 'ADAPTATION':
        return 0;
      case 'PARENT':
        return 1;
      default:
        return 2;
    }
  }

  static Future<NextRelease> getNextChapterPrediction(Media media) async {
    if (media.status.toUpperCase() != 'RELEASING') {
      return NextRelease(error: Get.context!.l10n.seriesNotReleasing);
    }

    try {
      final seriesData = await _getSeriesFromId(media);
      if (seriesData == null || seriesData.isEmpty) {
        return NextRelease(error: Get.context!.l10n.mangaUpdatesIdNotFound);
      }

      final series = seriesData[0];
      final String? muId =
          series['source']?['manga_updates']?['id']?.toString();

      if (muId == null) {
        return NextRelease(error: Get.context!.l10n.mangaUpdatesIdMissing);
      }

      final seriesUrl = 'https://www.mangaupdates.com/series/$muId';
      final detailsResponse =
          await http.get(Uri.parse(seriesUrl), headers: _muHeaders);

      if (detailsResponse.statusCode != 200) {
        throw Exception('Failed to load series page');
      }

      final numericIdMatch =
          RegExp(r'series_id["\s:]+(\d+)').firstMatch(detailsResponse.body) ??
              RegExp(r'search=(\d+)&amp;search_type=series')
                  .firstMatch(detailsResponse.body);

      final numericId = numericIdMatch?.group(1);
      if (numericId == null) {
        throw Exception('Could not resolve numeric ID');
      }

      final archiveUrl =
          "https://www.mangaupdates.com/releases/archive?search=$numericId&search_type=series";
      final response =
          await http.get(Uri.parse(archiveUrl), headers: _muHeaders);

      if (response.statusCode != 200) {
        throw Exception('Failed to load release info');
      }

      final rowRegExp = RegExp(
          r'<div class="col-12 row.*?">(.*?)</div>\s*</div>',
          dotAll: true);
      final dateRegExp = RegExp(r'col-2 text">(\d{4}-\d{2}-\d{2})');
      final chapterRegExp = RegExp(r'col-1 text text-center">([^<]*)</div>');

      final matches = rowRegExp.allMatches(response.body);
      List<DateTime> releaseDates = [];
      String? latestChapterStr;

      for (final match in matches) {
        final rowContent = match.group(1) ?? "";
        final dateStr = dateRegExp.firstMatch(rowContent)?.group(1);

        String? chapterStr;
        final chMatches = chapterRegExp.allMatches(rowContent);
        if (chMatches.isNotEmpty) {
          chapterStr = chMatches.last.group(1);
        }

        if (dateStr != null && chapterStr != null) {
          try {
            releaseDates.add(DateTime.parse(dateStr));
            final cleanChapter = chapterStr.replaceAll("c.", "").trim();
            if (latestChapterStr == null &&
                cleanChapter.contains(RegExp(r'\d'))) {
              latestChapterStr = cleanChapter;
            }
          } catch (_) {}
        }
      }

      if (releaseDates.length < 2) {
        return NextRelease(error: Get.context!.l10n.insufficientData);
      }

      int sampleSize = releaseDates.length > 10 ? 10 : releaseDates.length;
      List<int> intervals = [];

      for (int i = 0; i < sampleSize - 1; i++) {
        final diff = releaseDates[i].difference(releaseDates[i + 1]).inDays;
        if (diff > 0 && diff < 365) {
          intervals.add(diff);
        }
      }

      if (intervals.isEmpty) {
        return NextRelease(error: Get.context!.l10n.irregularReleaseSchedule);
      }

      double avgInterval = intervals.reduce((a, b) => a + b) / intervals.length;
      int roundedInterval = avgInterval.round();

      DateTime latestRelease = releaseDates[0];
      DateTime predictedDate =
          latestRelease.add(Duration(days: roundedInterval));
      DateTime now = DateTime.now();

      int chaptersToAdd = 1;
      while (predictedDate.isBefore(now)) {
        predictedDate = predictedDate.add(Duration(days: roundedInterval));
        chaptersToAdd++;
      }

      String nextChapterName = "Next Chapter";
      if (latestChapterStr != null) {
        final numericMatch =
            RegExp(r'(\d+(?:\.\d+)?)').firstMatch(latestChapterStr);
        if (numericMatch != null) {
          double? chNum = double.tryParse(numericMatch.group(1)!);
          if (chNum != null) {
            double nextChNum = chNum + chaptersToAdd;
            if (nextChNum % 1 == 0) {
              nextChapterName = "Chapter ${nextChNum.toInt()}";
            } else {
              nextChapterName = "Chapter ${nextChNum.toStringAsFixed(1)}";
            }
          }
        }
      }

      return NextRelease(
        nextReleaseDate: predictedDate,
        averageIntervalDays: roundedInterval,
        latestChapter: latestChapterStr,
        nextChapter: nextChapterName,
      );
    } catch (e) {
      return NextRelease(error: e.toString());
    }
  }

  static Future<List<dynamic>?> _getSeriesFromId(Media media) async {
    String endpoint;

    switch (media.serviceType) {
      case ServicesType.anilist:
        endpoint = '$_baseUrl/source/anilist/${media.id}';
        break;
      case ServicesType.mal:
        endpoint = '$_baseUrl/source/my-anime-list/${media.idMal}';
        break;
      default:
        endpoint = '$_baseUrl/source/anilist/${media.id}';
    }

    final response = await http.get(Uri.parse(endpoint));

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data['data']?['series'] as List<dynamic>?;
    } else if (response.statusCode == 404) {
      return [];
    } else {
      throw Exception('Failed to fetch series: ${response.statusCode}');
    }
  }
}
