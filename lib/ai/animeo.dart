import 'dart:convert';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class RecommendationCache {
  static final Map<String, List<Media>> _cache = {};
  static final Map<String, int> _pageCache = {};

  static List<Media>? get(String key, int page) {
    final cacheKey = '$key:$page';
    return _cache[cacheKey];
  }

  static void set(String key, int page, List<Media> items) {
    final cacheKey = '$key:$page';
    _cache[cacheKey] = items;
    _pageCache[key] = page;
  }

  static int getCurrentPage(String key) {
    return _pageCache[key] ?? 1;
  }

  static void clear() {
    _cache.clear();
    _pageCache.clear();
  }
}

class AnimeSproutOptions {
  final bool extraSeasons;
  final bool movies;
  final bool specials;
  final bool music;

  const AnimeSproutOptions({
    this.extraSeasons = true,
    this.movies = true,
    this.specials = true,
    this.music = false,
  });

  Map<String, String> toQueryParams({String? source}) {
    return {
      if (source != null) 'source': source,
      if (extraSeasons) 'exs': 'true',
      if (specials) 'specials': 'true',
      if (movies) 'movies': 'true',
      if (music) 'music': 'true',
    };
  }

  /// Stable segment capturing every filter flag, so changing any option
  /// produces a distinct [RecommendationCache] entry instead of returning
  /// stale page-1 results fetched under the previous options (see #669).
  String get cacheKeySegment =>
      'exs=${extraSeasons ? 1 : 0},movies=${movies ? 1 : 0},'
      'specials=${specials ? 1 : 0},music=${music ? 1 : 0}';
}

/// Builds the [RecommendationCache] base key for a recommendations request.
///
/// [options] only affect the AnimeSprout fetch, which runs solely for anime
/// (`!isManga`) page 1, so its segment is included in the key exactly then.
/// Folding it in unconditionally would needlessly fragment the cache for
/// manga and later pages; omitting it entirely returned stale results when
/// filters changed (see #669). The page itself is appended by
/// [RecommendationCache], so it is deliberately not part of this key.
String recommendationCacheKey({
  required bool isManga,
  required int page,
  required String userName,
  required bool isAL,
  required bool isAdult,
  AnimeSproutOptions options = const AnimeSproutOptions(),
}) {
  final base =
      '${isManga ? 'manga' : 'anime'}:$userName:${isAL ? 'al' : 'mal'}:${isAdult ? 'adult' : 'sfw'}';
  final sproutSegment =
      (!isManga && page == 1) ? ':${options.cacheKeySegment}' : '';
  return '$base$sproutSegment';
}

Future<List<Media>> getAiRecommendations(
  bool isManga,
  int page, {
  bool isAdult = false,
  String? username,
  AnimeSproutOptions options = const AnimeSproutOptions(),
  bool refresh = false,
}) async {
  final service = Get.find<ServiceHandler>();
  final isAL = service.serviceType.value == ServicesType.anilist;
  final userName =
      username?.trim() ?? service.onlineService.profileData.value.name ?? '';

  if (userName.isEmpty) {
    snackBar(Get.context!.l10n.pleaseLogInToGetRecommendations);
    return [];
  }

  final cacheKey = recommendationCacheKey(
    isManga: isManga,
    page: page,
    userName: userName,
    isAL: isAL,
    isAdult: isAdult,
    options: options,
  );

  if (!refresh) {
    final cached = RecommendationCache.get(cacheKey, page);
    if (cached != null) {
      return cached;
    }
  }

  final trackedIds = _buildTrackedIdSet(service, isAL);

  List<Media> results = [];

  final List<Future<List<Media>>> futures = [];

  if (page == 1 && !isManga) {
    futures.add(_fetchAnimeSproutRecommendations(
      userName: userName,
      isAL: isAL,
      options: options,
      trackedIds: trackedIds,
      isAdult: isAdult,
    ));
  }

  futures.add(_fetchNativeRecommendations(
    isManga: isManga,
    isAL: isAL,
    page: page,
    isAdult: isAdult,
  ));

  final resultsList = await Future.wait(futures, eagerError: false);

  final Map<String, Media> uniqueMap = {};

  for (final recList in resultsList) {
    for (final media in recList) {
      if (!trackedIds.contains(media.id)) {
        bool isDuplicate = false;
        for (final existingId in uniqueMap.keys) {
          if (existingId == media.id) {
            isDuplicate = true;
            break;
          }
          if (isAL && media.idMal.isNotEmpty) {
            final existingMedia = uniqueMap[existingId];
            if (existingMedia?.idMal == media.idMal) {
              isDuplicate = true;
              break;
            }
          }
        }

        if (!isDuplicate) {
          uniqueMap[media.id] = media;
        }
      }
    }
  }

  results = uniqueMap.values.toList();

  if (!isAdult) {
    results = results.where((media) {
      final hasAdultGenres = media.genres.any((g) {
        final genre = g.toUpperCase();
        return genre.contains('HENTAI') ||
            genre.contains('EROTICA') ||
            genre.contains('ADULT') ||
            genre.contains('18+') ||
            genre.contains('ECCHI') ||
            genre.contains('MATURE');
      });

      final isMediaAdult = media.isAdult == true;
      final titleHasAdult = media.title.toLowerCase().contains('hentai') ||
          media.title.toLowerCase().contains('erotica') ||
          media.title.toLowerCase().contains('nsfw');

      return !hasAdultGenres && !isMediaAdult && !titleHasAdult;
    }).toList();
  }

  if (results.isEmpty && page == 1) {
    snackBar(Get.context!.l10n.noRecommendationsFound);
  }

  RecommendationCache.set(cacheKey, page, results);
  return results;
}

Future<void> loadNextPage({
  required bool isManga,
  required int currentPage,
  required bool showAdult,
  required bool hasMorePages,
  required List<Media> recommendations,
  required void Function(
          List<Media> updated, int newPage, bool morePages, bool isLoading)
      onUpdate,
}) async {
  if (!hasMorePages) return;

  onUpdate(recommendations, currentPage, hasMorePages, true);

  final nextPage = currentPage + 1;
  final moreRecs = await getAiRecommendations(
    isManga,
    nextPage,
    isAdult: showAdult,
    refresh: false,
  );

  if (moreRecs.isNotEmpty) {
    onUpdate(
      [...recommendations, ...moreRecs],
      nextPage,
      moreRecs.length >= 30,
      false,
    );
  } else {
    onUpdate(recommendations, currentPage, false, false);
  }
}

Set<String> _buildTrackedIdSet(ServiceHandler service, bool isAL) {
  final ids = <String>{};
  try {
    if (isAL) {
      for (final m in service.anilistService.animeList) {
        if (m.id != null) ids.add(m.id!);
      }
      for (final m in service.anilistService.mangaList) {
        if (m.id != null) ids.add(m.id!);
      }
    } else {
      for (final m in service.malService.animeList) {
        if (m.id != null) ids.add(m.id!);
      }
      for (final m in service.malService.mangaList) {
        if (m.id != null) ids.add(m.id!);
      }
    }
  } catch (e) {
    Logger.i('Error building tracked IDs: $e');
  }
  return ids;
}

Future<List<Media>> _fetchAnimeSproutRecommendations({
  required String userName,
  required bool isAL,
  required AnimeSproutOptions options,
  required Set<String> trackedIds,
  required bool isAdult,
}) async {
  try {
    final source = isAL ? 'anilist' : null;
    final params = options.toQueryParams(source: source);

    final uri = Uri.https(
      'anime.ameo.dev',
      '/user/$userName/recommendations',
      params,
    );

    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      Logger.i('AnimeSprout failed: ${response.statusCode}');
      return [];
    }

    final body = response.body;
    final jsonStart = body.indexOf('"initialRecommendations"');
    if (jsonStart == -1) return [];

    final scriptStart = body.lastIndexOf('<script', jsonStart);
    final scriptEnd = body.indexOf('</script>', jsonStart);
    if (scriptStart == -1 || scriptEnd == -1) return [];

    final scriptContent = body.substring(scriptStart, scriptEnd);
    final jsonTagStart = scriptContent.indexOf('{');
    if (jsonTagStart == -1) return [];

    final jsonStr = scriptContent.substring(jsonTagStart);
    final jsonData = jsonDecode(jsonStr) as Map<String, dynamic>;

    final initialRecs =
        jsonData['initialRecommendations'] as Map<String, dynamic>?;
    if (initialRecs == null || initialRecs['type'] != 'ok') return [];

    final recommendations = initialRecs['recommendations'] as List<dynamic>;
    final animeData = initialRecs['animeData'] as Map<String, dynamic>;

    final List<Media> results = [];
    int processed = 0;

    for (final rec in recommendations) {
      if (processed >= 50) break;

      final malId = rec['id']?.toString();
      if (malId == null) continue;

      final data = animeData[malId] as Map<String, dynamic>?;
      if (data == null) continue;

      if (rec['planToWatch'] == true) continue;

      if (!isAdult) {
        final nsfw = data['nsfw'] == true ||
            (data['genres'] as List?)?.any((g) =>
                    ['HENTAI', 'EROTICA'].contains(g['name']?.toUpperCase())) ==
                true;
        if (nsfw) continue;
      }

      final title = (data['alternative_titles'] as Map?)?['en'] as String?;
      final titleFallback = data['title'] as String?;
      final picture = (data['main_picture'] as Map?)?['large'] as String?;
      final synopsis = data['synopsis'] as String?;
      final genres = (data['genres'] as List?)
          ?.map((g) => (g['name'] as String).toUpperCase())
          .toList();

      String? resolvedId;
      if (isAL) {
        resolvedId = await _getAnilistIdFromMal(malId);
      } else {
        resolvedId = malId;
      }

      if (trackedIds.contains(resolvedId)) continue;

      results.add(Media(
        id: resolvedId ?? '',
        idMal: malId,
        title: (title?.isNotEmpty == true ? title : titleFallback) ?? 'Unknown',
        romajiTitle: titleFallback ?? 'Unknown',
        poster: picture ?? '',
        description: synopsis ?? '',
        mediaType: ItemType.anime,
        type: 'ANIME',
        serviceType: isAL ? ServicesType.anilist : ServicesType.mal,
        genres: genres ?? [],
      ));

      processed++;
    }

    return results;
  } catch (e) {
    Logger.i('AnimeSprout fetch error: $e');
    return [];
  }
}

final Map<String, String> _malToAnilistCache = {};

Future<String?> _getAnilistIdFromMal(String malId) async {
  if (_malToAnilistCache.containsKey(malId)) {
    return _malToAnilistCache[malId];
  }

  try {
    final token = AuthKeys.authToken.get<String?>();
    const query = '''
    query(\$idMal: Int) {
      Media(idMal: \$idMal, type: ANIME) {
        id
      }
    }
    ''';

    final response = await http
        .post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'query': query,
            'variables': {'idMal': int.tryParse(malId)},
          }),
        )
        .timeout(const Duration(seconds: 5));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final id = data['data']?['Media']?['id']?.toString();
      if (id != null) {
        _malToAnilistCache[malId] = id;
        return id;
      }
    }
  } catch (e) {
    Logger.i('MAL->AL conversion error for $malId: $e');
  }
  return null;
}

Future<List<Media>> _fetchNativeRecommendations({
  required bool isManga,
  required bool isAL,
  required int page,
  required bool isAdult,
}) async {
  if (isAL) {
    return _fetchAnilistRecommendations(
      isManga: isManga,
      page: page,
      isAdult: isAdult,
    );
  } else {
    return _fetchMalRecommendations(
      isManga: isManga,
      page: page,
      isAdult: isAdult,
    );
  }
}

Future<List<Media>> _fetchAnilistRecommendations({
  required bool isManga,
  required int page,
  required bool isAdult,
}) async {
  try {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return [];

    const query = '''
    query(\$page: Int) {
      Page(page: \$page, perPage: 50) {
        recommendations(sort: RATING_DESC) {
          mediaRecommendation {
            id
            idMal
            title {
              romaji
              english
              native
            }
            coverImage {
              large
              color
            }
            description
            genres
            type
            isAdult
            averageScore
            format
            status
            episodes
            chapters
            volumes
          }
        }
      }
    }
    ''';

    Logger.i('Fetching AniList recommendations for page $page');

    final response = await http
        .post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': query,
            'variables': {
              'page': page,
            },
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 429) {
      Logger.i('Rate limited, waiting 3 seconds...');
      await Future.delayed(const Duration(seconds: 3));
      return await _fetchAnilistRecommendations(
          isManga: isManga, page: page, isAdult: isAdult);
    }

    if (response.statusCode != 200) {
      Logger.i('AniList recommendations failed: ${response.statusCode}');
      return [];
    }

    final data = jsonDecode(response.body);
    final recs = data['data']?['Page']?['recommendations'] as List<dynamic>?;
    if (recs == null || recs.isEmpty) {
      Logger.i('No recommendations found');
      return [];
    }

    final results = <Media>[];
    final seenIds = <String>{};

    for (final rec in recs) {
      final media = rec['mediaRecommendation'] as Map<String, dynamic>?;
      if (media == null) continue;

      final mediaType = media['type'] as String?;
      if (mediaType == null) continue;
      if (isManga && mediaType != 'MANGA') continue;
      if (!isManga && mediaType != 'ANIME') continue;
      if (!isAdult && media['isAdult'] == true) continue;

      final id = media['id']?.toString();
      if (id == null || !seenIds.add(id)) continue;

      final titleMap = media['title'] as Map?;
      String title = 'Unknown';
      String romajiTitle = 'Unknown';
      if (titleMap != null) {
        title = titleMap['english'] ??
            titleMap['romaji'] ??
            titleMap['native'] ??
            'Unknown';
        romajiTitle = titleMap['romaji'] ?? title;
      }

      final genres = (media['genres'] as List?)
              ?.map((g) => g.toString().toUpperCase())
              .where((g) => g.isNotEmpty)
              .toList() ??
          [];

      if (!isAdult) {
        final hasAdultGenres = genres.any(
            (g) => ['HENTAI', 'EROTICA', 'ADULT', '18+', 'ECCHI'].contains(g));
        if (hasAdultGenres) continue;
      }

      final coverImage = media['coverImage'] as Map?;
      final poster = coverImage?['large'] as String? ?? '';

      final format = media['format']?.toString() ?? '';
      final isNovel = mediaType == 'MANGA' && format.toUpperCase() == 'NOVEL';
      final determinedType = isNovel
          ? ItemType.novel
          : (mediaType == 'MANGA' || isManga ? ItemType.manga : ItemType.anime);

      results.add(Media(
        id: id,
        idMal: media['idMal']?.toString() ?? '',
        title: title,
        romajiTitle: romajiTitle,
        poster: poster,
        description: media['description'] as String? ?? '',
        serviceType: ServicesType.anilist,
        genres: genres,
        rating: media['averageScore']?.toString() ?? '0',
        format: format,
        mediaType: determinedType,
        type: mediaType,
        totalEpisodes: media['episodes']?.toString() ?? '0',
        totalChapters: media['chapters']?.toString() ?? '0',
        status: media['status']?.toString() ?? '',
        isAdult: media['isAdult'] as bool?,
      ));
    }

    Logger.i('Fetched ${results.length} AniList recommendations');
    return results;
  } catch (e) {
    Logger.i('AniList recommendations error: $e');
    return [];
  }
}

Future<List<Media>> _fetchMalRecommendations({
  required bool isManga,
  required int page,
  required bool isAdult,
}) async {
  try {
    final malService = Get.find<MalService>();
    final type = isManga ? 'manga' : 'anime';
    final offset = (page - 1) * 25;
    final token = AuthKeys.malAuthToken.get<String?>();
    final isLoggedIn = token != null && token.isNotEmpty;
    final String url;
    if (isLoggedIn && !isManga) {
      url =
          'https://api.myanimelist.net/v2/anime/suggestions?limit=25&offset=$offset&fields=id,title,main_picture,alternative_titles,start_date,end_date,synopsis,mean,rank,popularity,num_episodes,status,genres,media_type,start_season,average_episode_duration,studios';
    } else {
      url =
          'https://api.myanimelist.net/v2/$type/ranking?ranking_type=bypopularity&limit=25&offset=$offset&fields=id,title,main_picture,alternative_titles,start_date,end_date,synopsis,mean,rank,popularity,num_episodes,status,genres,num_chapters,num_volumes,media_type,start_season,average_episode_duration,studios';
    }

    final data = await malService.fetchMAL(url, useAuthHeader: isLoggedIn);
    if (data == null || data['data'] == null) return [];

    final recs = data['data'] as List<dynamic>;
    final results = <Media>[];
    for (final rec in recs) {
      try {
        final media = Media.fromMAL(rec, isManga: isManga);
        results.add(media);
      } catch (e) {
        Logger.e('Error parsing MAL recommendation: $e');
      }
    }
    return results;
  } catch (e) {
    Logger.i('MAL recommendations error: $e');
    return [];
  }
}
