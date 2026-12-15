import 'dart:async';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/source/cloudflare_challenge.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:get/get.dart';

/// Outcome of trying to map a title on a single extension.
///
/// [media] is a confident match (saved-title hit or score >= 0.7).
/// [fallbackMedia] is the best below-threshold / first search result on that
/// source — only usable as a last resort after every source has failed.
/// [error] is set when the source's search threw/timed out; callers should
/// move on to the next extension instead of giving up — unless
/// [cloudflareBlocked] is set: the chain must stop there, let the user
/// solve the Cloudflare challenge for that extension, and only then
/// start again (see `mapMediaAcrossSources`).
class SourceMappingResult {
  final Media? media;
  final Media? fallbackMedia;
  final Source? source;
  final double score;
  final String? error;
  final bool interrupted;

  /// The attempt was stopped by a Cloudflare challenge on [source].
  final bool cloudflareBlocked;

  /// The Cloudflare-blocked source is already known to have the title
  /// (a confident match was found before the challenge, or the result
  /// carries one in [media]). When true the fallback must not move on
  /// to other extensions after the bypass — that source is the one.
  final bool cloudflareHasTitle;

  const SourceMappingResult({
    this.media,
    this.fallbackMedia,
    this.source,
    this.score = 0,
    this.error,
    this.interrupted = false,
    this.cloudflareBlocked = false,
    this.cloudflareHasTitle = false,
  });

  bool get isConfident => media != null;
}

class SourceMapper {
  static String? _currentMappingToken;

  static String _normalizeLight(String title) {
    return title.trim().toLowerCase();
  }

  static bool _isInvalidTitle(String? title) {
    final value = (title ?? '').trim().toLowerCase();
    return value.isEmpty || value == '?' || value == '??' || value == 'null';
  }

  static String _normalizeHeavy(String title) {
    String normalized =
        title.replaceAll(RegExp(r'\bseason\s*', caseSensitive: false), '');

    normalized = normalized
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '')
        .trim()
        .toLowerCase();
    return normalized;
  }

  static int? _extractSeasonNumber(String title) {
    final patterns = [
      RegExp(r'\b(\d+)(?:th|st|nd|rd)?\s*season\b', caseSensitive: false),
      RegExp(r'\bseason\s*(\d+)\b', caseSensitive: false),
      RegExp(r'\s(\d+)\b(?!\s*[a-zA-Z])'),
      RegExp(r'\b(\d+)(nd|rd|th|st)\b'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(title);
      if (match != null && match.group(1) != null) {
        return int.tryParse(match.group(1)!);
      }
    }
    return null;
  }

  static double _calculateMatchScore(
    String sourceTitle,
    String targetTitle,
    int? sourceSeason,
    int? targetSeason,
  ) {
    if (sourceTitle.isEmpty) return 0.0;

    final tst = tokenSetRatio(sourceTitle, targetTitle) / 100.0;
    final pr = partialRatio(sourceTitle, targetTitle) / 100.0;
    final r = ratio(sourceTitle, targetTitle) / 100.0;

    double score = (tst * 0.4) + (pr * 0.3) + (r * 0.3);

    if (targetSeason != null && sourceSeason != null) {
      score += (targetSeason == sourceSeason) ? 0.3 : -0.1;
    }

    return score.clamp(0.0, 1.0);
  }

  static Media createMediaFromExtension(XMedia data, ItemType type) {
    final activeSource = type == ItemType.manga
        ? sourceController.activeMangaSource.value
        : type == ItemType.novel
            ? sourceController.activeNovelSource.value
            : sourceController.activeSource.value;
    return Media(
      id: data.url ?? '',
      title: data.title ?? '',
      poster: data.cover ?? '',
      mediaType: type,
      serviceType: ServicesType.extensions,
      sourceId: activeSource?.id,
    );
  }

  static Media _withSource(Media media, Source source) {
    media.sourceId = source.id;
    media.sourceName = source.name;
    return media;
  }

  /// Try every source in [candidates] (in order) until one produces a
  /// confident match, then stop. Search errors and no-matches move on to
  /// the next source. When nothing is confident, the best below-threshold
  /// fallback across all sources is returned ([SourceMappingResult.media]
  /// stays null and [SourceMappingResult.fallbackMedia] is set), unless
  /// every source errored, in which case [SourceMappingResult.error] is set.
  ///
  /// Cloudflare is the one exception to "move on": when an attempt comes
  /// back [SourceMappingResult.cloudflareBlocked] the chain stops at that
  /// source instead of trying the next one. If [onCloudflareChallenge]
  /// is given it is awaited (the UI opens the bypass prompt there); when
  /// the user completed the challenge the chain starts again at that
  /// same source with one retry. A second block there, or a dismissed
  /// prompt, ends the run with the blocked result. When the blocked
  /// source is known to have the title ([SourceMappingResult
  /// .cloudflareHasTitle]) a retry that still isn't confident also stops
  /// the fallback instead of moving on.
  static Future<SourceMappingResult> mapMediaAcrossSources({
    required List<Source> candidates,
    required Future<SourceMappingResult> Function(Source source) attempt,
    bool Function()? isInterrupted,
    void Function(String error)? onSearchError,
    Future<bool> Function(Source source, SourceMappingResult blocked)?
        onCloudflareChallenge,
  }) async {
    SourceMappingResult? bestFallback;
    String? lastError;
    var allErrored = candidates.isNotEmpty;

    for (final candidate in candidates) {
      if (isInterrupted?.call() ?? false) {
        return SourceMappingResult(source: candidate, interrupted: true);
      }

      var result = await attempt(candidate);

      if (result.interrupted || (isInterrupted?.call() ?? false)) {
        return SourceMappingResult(source: candidate, interrupted: true);
      }

      if (result.cloudflareBlocked) {
        // Stop the chain at the blocked extension. Only resume (with a
        // single retry of this same source) once the user completed the
        // Cloudflare bypass prompt.
        if (onCloudflareChallenge == null) return result;
        final completed = await onCloudflareChallenge(candidate, result);
        if (!completed || (isInterrupted?.call() ?? false)) {
          return (isInterrupted?.call() ?? false)
              ? SourceMappingResult(source: candidate, interrupted: true)
              : result;
        }
        final retry = await attempt(candidate);
        if (retry.interrupted || (isInterrupted?.call() ?? false)) {
          return SourceMappingResult(source: candidate, interrupted: true);
        }
        if (retry.cloudflareBlocked) return retry;
        if (retry.isConfident) return retry;
        if (result.cloudflareHasTitle) {
          // This extension has the title: stop the fallback here rather
          // than trying other extensions.
          return SourceMappingResult(
            media: result.media ?? retry.media,
            fallbackMedia: retry.fallbackMedia ?? result.fallbackMedia,
            source: candidate,
            score: retry.score > result.score ? retry.score : result.score,
            error: retry.error,
            cloudflareBlocked: true,
            cloudflareHasTitle: true,
          );
        }
        // The unblocked extension simply doesn't have the title: record
        // its retry outcome below and continue the chain.
        result = retry;
      }

      if (result.error != null) {
        lastError = result.error;
        onSearchError?.call(result.error!);
        continue;
      }

      allErrored = false;

      if (result.isConfident) return result;

      if (result.fallbackMedia != null &&
          (bestFallback == null || result.score > bestFallback.score)) {
        bestFallback = result;
      }
    }

    if (bestFallback != null) {
      return SourceMappingResult(
        fallbackMedia: bestFallback.fallbackMedia,
        source: bestFallback.source,
        score: bestFallback.score,
      );
    }

    return SourceMappingResult(
      source: candidates.isEmpty ? null : candidates.last,
      error: allErrored ? lastError : null,
    );
  }

  /// Legacy entry point: map [titles] against the sticky/active extension,
  /// automatically falling back to the next installed extensions when one
  /// cannot find the title. Stops at the first confident match.
  static Future<Media?> mapMedia(
    List<String> titles,
    RxString searchedTitle, {
    required String mediaId,
    required ItemType type,
    String? savedTitle,
    List<String> synonyms = const [],
    void Function(String error)? onSearchError,
  }) async {
    final controller = Get.find<SourceController>();
    final candidates =
        controller.getSourceFallbackCandidates(type, mediaId: mediaId);

    if (candidates.isEmpty) {
      Logger.i("No active source found!");
      searchedTitle.value = "No active source";
      onSearchError?.call("No active source found.");
      return null;
    }

    final result = await mapMediaAcrossSources(
      candidates: candidates,
      attempt: (candidate) => mapMediaWithSource(
        candidate,
        titles,
        searchedTitle,
        mediaId: mediaId,
        type: type,
        savedTitle: savedTitle,
        synonyms: synonyms,
        onSearchError: onSearchError,
      ),
    );

    if (result.interrupted) return null;

    final media = result.media ?? result.fallbackMedia;
    if (media != null) {
      if (result.source != null) {
        controller.setActiveSource(result.source!);
      }
      return media;
    }

    if (result.cloudflareBlocked) {
      // Chain stopped at a Cloudflare-blocked extension with no known
      // match: don't pretend it's a plain no-match/error.
      searchedTitle.value =
          "Cloudflare challenge on ${result.source?.name ?? 'source'}";
      return null;
    }

    if (result.error != null) {
      searchedTitle.value = "Error Searching";
      return null;
    }

    searchedTitle.value = "No Match Found";
    return type == ItemType.novel
        ? Media(serviceType: ServicesType.anilist, mediaType: ItemType.novel)
        : type == ItemType.manga
            ? Media(
                serviceType: ServicesType.anilist, mediaType: ItemType.manga)
            : Media(serviceType: ServicesType.anilist);
  }

  /// Search only [source] for [titles], using the same query cascade as
  /// before (saved title → english → romaji → synonyms → heavy-normalized).
  /// Never touches the global active source; the caller decides which
  /// source won and activates/persists it.
  ///
  /// [registerToken] lets callers record the cancel token used for each
  /// search (defaults to `SourceController.updateToken` with [source] as
  /// the token owner, so cancellation reaches the right extension even
  /// while auto-fallback is trying several of them).
  static Future<SourceMappingResult> mapMediaWithSource(
    Source source,
    List<String> titles,
    RxString searchedTitle, {
    required String mediaId,
    required ItemType type,
    String? savedTitle,
    List<String> synonyms = const [],
    void Function(String error)? onSearchError,
    Duration searchTimeout = const Duration(seconds: 20),
    void Function(String key, String token, Source source)? registerToken,
  }) async {
    final isManga = type == ItemType.manga;

    String englishTitle = titles[0].split("*").first.trim();
    String romajiTitle = (titles.length > 1 ? titles[1] : '').trim();

    if (_isInvalidTitle(englishTitle)) englishTitle = '';
    if (_isInvalidTitle(romajiTitle)) romajiTitle = '';
    if (englishTitle.isEmpty && romajiTitle.isNotEmpty) {
      englishTitle = romajiTitle;
    }
    if (romajiTitle.isEmpty && englishTitle.isNotEmpty) {
      romajiTitle = englishTitle;
    }

    final sourceLabel =
        (source.name?.isNotEmpty ?? false) ? ' on ${source.name}' : '';

    searchedTitle.value =
        "Searching$sourceLabel: ${englishTitle.isNotEmpty ? englishTitle : romajiTitle}";

    final mappingToken = DateTime.now().millisecondsSinceEpoch.toString();
    _currentMappingToken = mappingToken;

    bool isInterrupted() => _currentMappingToken != mappingToken;

    SourceMappingResult interruptedResult() =>
        SourceMappingResult(source: source, interrupted: true);

    void registerSearchToken(String key, String token) {
      if (registerToken != null) {
        registerToken(key, token, source);
      } else {
        Get.find<SourceController>()
            .updateToken(key, token, source: source);
      }
    }

    double bestScore = 0;
    dynamic bestMatch;
    List<XMedia> fallbackResults = [];
    bool hasError = false;
    String? lastError;
    // Set when a search on this source was stopped by a Cloudflare
    // challenge (see cloudflare_challenge.dart): the caller must pause
    // the fallback chain for the bypass prompt instead of moving on.
    bool cloudflareBlocked = false;

    Future<void> search(
        String query, String sourceTitle, bool isHeavyNormalized) async {
      if (isInterrupted() || hasError || bestScore >= 0.98) return;

      searchedTitle.value = "Searching$sourceLabel: $sourceTitle";
      final token =
          "map_${mappingToken}_${source.id}_${query.hashCode}";
      registerSearchToken(
          type == ItemType.novel
              ? 'novel_search'
              : isManga
                  ? 'manga_search'
                  : 'search',
          token);

      List<XMedia> results;
      try {
        results = (await source.methods
                .search(
                  query,
                  1,
                  [],
                  parameters: SourceParams(cancelToken: token),
                )
                .timeout(searchTimeout))
            .list;
      } on TimeoutException {
        if (isInterrupted()) return;
        Logger.e(
            "Search timed out on ${source.name} for '$query' after $searchTimeout");
        unawaited(source.cancelRequest(token).catchError((Object _) {}));
        hasError = true;
        lastError = "Search timed out on ${source.name ?? 'source'}";
        searchedTitle.value = "Error Searching";
        onSearchError?.call(lastError!);
        return;
      } catch (e) {
        if (isInterrupted()) return;
        Logger.e("Error searching source for '$query': $e");
        hasError = true;
        cloudflareBlocked = isCloudflareChallengeError(e);
        lastError = e.toString();
        searchedTitle.value = "Error Searching";
        onSearchError?.call(e.toString());
        return;
      }

      if (results.isEmpty || isInterrupted()) return;

      final allTargetTitles = {
        if (englishTitle.isNotEmpty) englishTitle,
        if (romajiTitle.isNotEmpty) romajiTitle,
        ...synonyms.take(3),
      }.toList();

      for (final result in results) {
        if (isInterrupted()) return;

        final resultTitle = result.title ?? '';
        searchedTitle.value = "Finding: $resultTitle";

        await Future.delayed(const Duration(milliseconds: 5));

        if (savedTitle != null &&
            _normalizeLight(resultTitle) == _normalizeLight(savedTitle)) {
          bestScore = 2.0;
          bestMatch = result;
          fallbackResults = results;
          return;
        }

        final resultSeason = _extractSeasonNumber(resultTitle);

        for (final targetTitle in allTargetTitles) {
          final normalizedTarget = isHeavyNormalized
              ? _normalizeHeavy(targetTitle)
              : _normalizeLight(targetTitle);
          final normalizedResult = isHeavyNormalized
              ? _normalizeHeavy(resultTitle)
              : _normalizeLight(resultTitle);

          final score = _calculateMatchScore(
            normalizedTarget,
            normalizedResult,
            _extractSeasonNumber(targetTitle),
            resultSeason,
          );

          if (score > bestScore) {
            bestScore = score;
            bestMatch = result;
            fallbackResults = results;
          }
          if (bestScore >= 0.98) break;
        }

        if (bestScore >= 0.98) break;
      }
    }

    SourceMappingResult confidentResult() {
      searchedTitle.value = "Found: ${bestMatch.title ?? ''}";
      return SourceMappingResult(
        media: _withSource(Media.froXMedia(bestMatch, type), source),
        source: source,
        score: bestScore,
      );
    }

    SourceMappingResult errorResult() {
      // A confident match found by an earlier query in the cascade means
      // this source is known to have the title even though a later query
      // hit a Cloudflare challenge.
      final hasTitle = cloudflareBlocked && bestMatch != null && bestScore >= 0.7;
      return SourceMappingResult(
        media: hasTitle
            ? _withSource(Media.froXMedia(bestMatch, type), source)
            : null,
        source: source,
        score: bestScore,
        error: lastError,
        cloudflareBlocked: cloudflareBlocked,
        cloudflareHasTitle: hasTitle,
      );
    }

    if (savedTitle != null && savedTitle.isNotEmpty) {
      await search(savedTitle, savedTitle, false);
      if (isInterrupted()) return interruptedResult();
      if (hasError) {
        return errorResult();
      }
      if (bestScore >= 0.7 && bestMatch != null) {
        return confidentResult();
      }
    }

    if (englishTitle.isNotEmpty) {
      await search(englishTitle, englishTitle, false);
      if (isInterrupted()) return interruptedResult();
      if (hasError) {
        return errorResult();
      }
      if (bestScore >= 0.98) {
        return confidentResult();
      }
    }

    if (!hasError &&
        bestScore < 0.96 &&
        romajiTitle.isNotEmpty &&
        _normalizeLight(romajiTitle) != _normalizeLight(englishTitle)) {
      await search(romajiTitle, romajiTitle, false);
      if (isInterrupted()) return interruptedResult();
      if (hasError) {
        return errorResult();
      }
      if (bestScore >= 0.98) {
        return confidentResult();
      }
    }

    if (!hasError && bestScore < 0.96 && synonyms.isNotEmpty) {
      Logger.i(
          "Confidence low (${bestScore.toStringAsFixed(2)}). Trying synonyms...");
      final limitedSynonyms = synonyms.take(3);
      for (final synonym in limitedSynonyms) {
        if (hasError || isInterrupted() || bestScore >= 0.96) break;
        if (_isInvalidTitle(synonym)) continue;
        await search(synonym, synonym, false);
      }
      if (isInterrupted()) return interruptedResult();
      if (hasError) {
        return errorResult();
      }
      if (bestScore >= 0.98) {
        return confidentResult();
      }
    }

    if (!hasError && bestScore < 0.7) {
      Logger.i("No good match. Trying heavy normalization...");
      if (englishTitle.isNotEmpty) {
        await search(_normalizeHeavy(englishTitle), englishTitle, true);
      }
      if (!hasError && bestScore < 0.8 && romajiTitle.isNotEmpty) {
        await search(_normalizeHeavy(romajiTitle), romajiTitle, true);
      }
      if (isInterrupted()) return interruptedResult();
      if (hasError) {
        return errorResult();
      }
    }

    if (bestScore >= 0.7 && bestMatch != null) {
      return confidentResult();
    }

    final fallbackMedia = bestMatch != null
        ? _withSource(Media.froXMedia(bestMatch, type), source)
        : fallbackResults.isNotEmpty
            ? _withSource(Media.froXMedia(fallbackResults.first, type), source)
            : null;

    searchedTitle.value = fallbackMedia != null
        ? "Found: ${fallbackMedia.title}"
        : "No Match Found";

    return SourceMappingResult(
      fallbackMedia: fallbackMedia,
      source: source,
      score: bestScore,
    );
  }

  static void interruptMapping() {
    _currentMappingToken =
        "interrupted_${DateTime.now().millisecondsSinceEpoch}";
  }
}
