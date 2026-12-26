import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'dart:math' show Random;
import 'package:anymex/utils/media_syncer.dart';
import 'package:anymex/utils/oauth_helper.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';

import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/cacher/cold_cache.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/sync/offline_sync_queue_service.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/screens/community/community_recommendations_page.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/screens/library/online/manga_list.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/widgets/common/installed_extensions_gridview.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/utils/fallback/fallback_manga.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/controllers/network/network_manager.dart';

import 'package:anymex/controllers/services/mal/mal_api.dart';

class MalService extends GetxController implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: true,
        dates: true,
        tags: true,
        repeat: true,
        notes: true,
      );
  http.Client get _client => NetworkManager.instance.compatibleClient;
  final api = MalApi();
  final communityService = Get.find<CommunityService>();

  Media? _firstMediaWithCover(Iterable<Media> mediaList) {
    for (final media in mediaList) {
      final cover = media.cover;
      if (cover != null && cover.isNotEmpty) {
        return media;
      }
    }
    return null;
  }

  Media? _lastMediaWithCover(Iterable<Media> mediaList) {
    final list = mediaList.toList(growable: false);
    for (var index = list.length - 1; index >= 0; index--) {
      final media = list[index];
      final cover = media.cover;
      if (cover != null && cover.isNotEmpty) {
        return media;
      }
    }
    return null;
  }

  void _openHomeButtonMedia(Media media) {
    final tag = 'home-button-${media.serviceType.name}-${media.id}';
    if (media.mediaType == ItemType.novel) {
      navigate(() => NovelDetailsPage(media: media));
      return;
    }
    if (media.mediaType == ItemType.manga) {
      navigate(() => MangaDetailsPage(media: media, tag: tag));
      return;
    }
    navigate(() => AnimeDetailsPage(media: media, tag: tag));
  }

  @override
  RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;
  @override
  RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;
  final Rx<Map<String, List<TrackedMedia>>> animeTagLists =
      Rx<Map<String, List<TrackedMedia>>>({});
  final Rx<Map<String, List<TrackedMedia>>> mangaTagLists =
      Rx<Map<String, List<TrackedMedia>>>({});

  // Anime Lists
  RxList<Media> trendingAnimes = <Media>[].obs;
  RxList<Media> popularAnimes = <Media>[].obs;
  RxList<Media> topAnimes = <Media>[].obs;
  RxList<Media> upcomingAnimes = <Media>[].obs;

  // Manga Lists
  RxList<Media> trendingManga = <Media>[].obs;
  RxList<Media> topManhwa = <Media>[].obs;
  RxList<Media> topManga = <Media>[].obs;
  RxList<Media> topManhua = <Media>[].obs;

  static const field = "fields=mean,status,media_type,synopsis,alternative_titles";

  Future<List<Media>> fetchDataFromApi(String url,
      {String? customFields}) async {
    return api.fetchRanking(url, customFields: customFields);
  }

  final RxBool isHomeLoading = false.obs;

  Widget buildSectionIfNotEmpty(String title, RxList<Media> list,
      {bool isManga = false}) {
    return Obx(() {
      return buildSection(
        title,
        list,
        type: isManga ? ItemType.manga : ItemType.anime,
        isLoading: list.isEmpty && isHomeLoading.value,
      );
    });
  }

  static const _homeScope = SectionScope(
    service: ServicesType.mal,
    page: 'home',
    label: 'Home',
  );
  static const _animeScope = SectionScope(
    service: ServicesType.mal,
    page: 'anime',
    label: 'Anime',
  );
  static const _mangaScope = SectionScope(
    service: ServicesType.mal,
    page: 'manga',
    label: 'Manga',
  );

  void _registerSections() {
    final registry = SectionRegistry.to;
    final settings = Get.find<Settings>();
    registry.registerLegacyLoader(
      _homeScope,
      () => [
        for (final e in settings.homePageCardsMal.entries)
          (id: e.key, enabled: e.value),
      ],
    );
    registry.registerLegacyLoader(
      _animeScope,
      () => settings.carouselsFor(CarouselSection.malAnime).toList(),
    );
    registry.registerLegacyLoader(
      _mangaScope,
      () => settings.carouselsFor(CarouselSection.malManga).toList(),
    );

    registry.register(
      scope: _homeScope,
      id: 'Anime List Button',
      title: 'Anime List Button',
      builder: () => const SizedBox.shrink(),
    );
    registry.register(
      scope: _homeScope,
      id: 'Manga List Button',
      title: 'Manga List Button',
      builder: () => const SizedBox.shrink(),
    );
    registry.register(
      scope: _homeScope,
      id: 'Novel List Button',
      title: 'Novel List Button',
      defaultEnabled: false,
      builder: () => const SizedBox.shrink(),
    );
    for (final entry in settings.homePageCardsMal.entries) {
      registry.register(
        scope: _homeScope,
        id: entry.key,
        title: entry.key,
        defaultEnabled: entry.value,
        builder: () => const SizedBox.shrink(),
      );
    }

    registry.register(
      scope: _animeScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => buildBigCarousel(trendingAnimes, false),
    );
    registry.register(
      scope: _animeScope,
      id: 'Trending Anime',
      title: 'Trending Anime',
      builder: () => buildSectionIfNotEmpty('Trending Anime', trendingAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Popular Anime',
      title: 'Popular Anime',
      builder: () => buildSectionIfNotEmpty('Popular Anime', popularAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Top Anime',
      title: 'Top Anime',
      builder: () => buildSectionIfNotEmpty('Top Anime', topAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Upcoming Anime',
      title: 'Upcoming Anime',
      builder: () => buildSectionIfNotEmpty('Upcoming Anime', upcomingAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Community Recommendations',
      title: 'Community Recommendations',
      builder: () => Obx(() {
        final filteredList = communityService.getFilteredCommunityAnimes();
        if (filteredList.isEmpty) return const SizedBox.shrink();
        return buildUnderratedSection(
          'Community Recommendations',
          filteredList,
          onSeeAll: () => navigate(() => const CommunityRecommendationsPage(
                category: 'anime',
                type: ItemType.anime,
              )),
        );
      }),
    );

    registry.register(
      scope: _mangaScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => buildBigCarousel(trendingManga, true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () =>
          buildSectionIfNotEmpty('Trending Manga', trendingManga, isManga: true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Top Manga',
      title: 'Top Manga',
      builder: () =>
          buildSectionIfNotEmpty('Top Manga', topManga, isManga: true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Top Manhwa',
      title: 'Top Manhwa',
      builder: () =>
          buildSectionIfNotEmpty('Top Manhwa', topManhwa, isManga: true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Top Manhua',
      title: 'Top Manhua',
      builder: () =>
          buildSectionIfNotEmpty('Top Manhua', topManhua, isManga: true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Community Recommendations',
      title: 'Community Recommendations',
      builder: () => Obx(() {
        final filteredList = communityService.getFilteredCommunityMangas();
        if (filteredList.isEmpty) return const SizedBox.shrink();
        return buildUnderratedMangaSection(
          'Community Recommendations',
          filteredList,
          onSeeAll: () => navigate(() => const CommunityRecommendationsPage(
                category: 'manga',
                type: ItemType.manga,
              )),
        );
      }),
    );
  }

  @override
  RxList<Widget> animeWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_animeScope))),
    ].obs;
  }

  @override
  RxList<Widget> mangaWidgets(BuildContext context) {
    return [
      Obx(() => Column(
            children: [
              ...SectionRegistry.to.buildScope(_mangaScope),
              ...sourceController.novelSections,
            ],
          )),
    ].obs;
  }

  @override
  RxList<Widget> novelWidgets(BuildContext context) {
    final sourceController = Get.find<SourceController>();
    sourceController.initNovelExtensions();
    return [
      Obx(() => InstalledExtensionsGridView(
            sources: sourceController.installedNovelExtensions,
            itemType: ItemType.novel,
          )),
    ].obs;
  }

  @override
  bool get isDataLoaded =>
      trendingAnimes.isNotEmpty ||
      popularAnimes.isNotEmpty ||
      trendingManga.isNotEmpty;

  @override
  void clearState() {
    trendingAnimes.clear();
    popularAnimes.clear();
    topAnimes.clear();
    upcomingAnimes.clear();
    trendingManga.clear();
    topManga.clear();
    topManhwa.clear();
    topManhua.clear();
    animeList.clear();
    mangaList.clear();
    continueWatching.clear();
    continueReading.clear();
  }

  @override
  void onInit() {
    super.onInit();
    _registerSections();
    _paintCached();
  }

  Future<void> _paintCached() async {
    try {
      final cached = await ColdCache.read('mal_home');
      if (cached != null) {
        if (cached['trendingAnimes'] is List) {
          trendingAnimes.value = (cached['trendingAnimes'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: false))
              .toList()
              .removeDupes();
        }
        if (cached['popularAnimes'] is List) {
          popularAnimes.value = (cached['popularAnimes'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: false))
              .toList()
              .removeDupes();
        }
        if (cached['topAnimes'] is List) {
          topAnimes.value = (cached['topAnimes'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: false))
              .toList()
              .removeDupes();
        }
        if (cached['upcomingAnimes'] is List) {
          upcomingAnimes.value = (cached['upcomingAnimes'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: false))
              .toList()
              .removeDupes();
        }
        if (cached['trendingManga'] is List) {
          trendingManga.value = (cached['trendingManga'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: true))
              .toList()
              .removeDupes();
        }
        if (cached['topManga'] is List) {
          topManga.value = (cached['topManga'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: true))
              .toList()
              .removeDupes();
        }
        if (cached['topManhwa'] is List) {
          topManhwa.value = (cached['topManhwa'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: true))
              .toList()
              .removeDupes();
        }
        if (cached['topManhua'] is List) {
          topManhua.value = (cached['topManhua'] as List)
              .map((e) =>
                  Media.fromMAL(Map<String, dynamic>.from(e), isManga: true))
              .toList()
              .removeDupes();
        }
      }
    } catch (e) {
      Logger.i('Error painting cached MAL feed: $e');
    }
  }

  @override
  Future<void> fetchHomePage() async {
    isHomeLoading.value = true;
    try {
      final results = await Future.wait([
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/anime/ranking?ranking_type=airing&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/anime/ranking?ranking_type=bypopularity&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/anime/ranking?ranking_type=tv&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/anime/ranking?ranking_type=upcoming&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/manga/ranking?ranking_type=all&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/manga/ranking?ranking_type=manga&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/manga/ranking?ranking_type=manhwa&limit=15'),
        api.fetchRankingRaw(
            'https://api.myanimelist.net/v2/manga/ranking?ranking_type=manhua&limit=15'),
      ]);

      ColdCache.write('mal_home', {
        'trendingAnimes': results[0],
        'popularAnimes': results[1],
        'topAnimes': results[2],
        'upcomingAnimes': results[3],
        'trendingManga': results[4],
        'topManga': results[5],
        'topManhwa': results[6],
        'topManhua': results[7],
      });

      trendingAnimes.value = results[0]
          .map((e) => Media.fromMAL(e, isManga: false))
          .toList()
          .removeDupes();
      popularAnimes.value = results[1]
          .map((e) => Media.fromMAL(e, isManga: false))
          .toList()
          .removeDupes();
      topAnimes.value = results[2]
          .map((e) => Media.fromMAL(e, isManga: false))
          .toList()
          .removeDupes();
      upcomingAnimes.value = results[3]
          .map((e) => Media.fromMAL(e, isManga: false))
          .toList()
          .removeDupes();

      trendingManga.value = results[4]
          .map((e) => Media.fromMAL(e, isManga: true))
          .toList()
          .removeDupes();
      topManga.value = results[5]
          .map((e) => Media.fromMAL(e, isManga: true))
          .toList()
          .removeDupes();
      topManhwa.value = results[6]
          .map((e) => Media.fromMAL(e, isManga: true))
          .toList()
          .removeDupes();
      topManhua.value = results[7]
          .map((e) => Media.fromMAL(e, isManga: true))
          .toList()
          .removeDupes();

      await communityService.fetchAll();
    } catch (e) {
      Logger.i('Error fetching home page data: $e');
    } finally {
      isHomeLoading.value = false;
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    if (params.type != null) {
      if (params.type == ItemType.anime) {
        final animeData = await fetchWithToken(
          'https://api.myanimelist.net/v2/anime/${params.id}',
        );
        return animeData;
      } else if (params.type == ItemType.manga) {
        final mangaData = await fetchWithToken(
          'https://api.myanimelist.net/v2/manga/${params.id}',
        );
        return mangaData;
      }
    }
    try {
      final animeData = await fetchWithToken(
        'https://api.myanimelist.net/v2/anime/${params.id}',
      );
      return animeData;
    } catch (animeError) {
      try {
        final mangaData = await fetchWithToken(
          'https://api.myanimelist.net/v2/manga/${params.id}',
        );
        return mangaData;
      } catch (mangaError) {
        throw Exception(
            'Failed to fetch details for both anime and manga with ID: ${params.id}');
      }
    }
  }

  Future<Media> fetchWithToken(String url) async {
    const newField =
        "fields=mean,status,media_type,synopsis,alternative_titles,genres,type,num_episodes,num_chapters,studio,start_date,end_date,source,rating,rank,popularity,favorites,studios,statistics,recommendations";

    final data = await fetchMAL('$url?$newField') as Map<String, dynamic>;
    cacheController.addCache(data, ServicesType.mal);
    final isManga = url.contains('/manga/');
    return Media.fromFullMAL(data, isManga: isManga);
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final mediaType = params.isManga ? 'manga' : 'anime';
    final offset = (params.page - 1) * 25;
    final token = AuthKeys.malAuthToken.get<String?>();
    final isLoggedIn = token != null && token.isNotEmpty;
    const fields =
        'id,title,main_picture,alternative_titles,start_date,end_date,synopsis,mean,rank,popularity,num_episodes,status,genres,num_chapters,num_volumes,media_type,start_season,average_episode_duration,studios';
    final showNsfw = params.args == true ||
        Get.find<Settings>().malIncludeNsfw.value;
    final url =
        'https://api.myanimelist.net/v2/$mediaType?q=${Uri.encodeComponent(params.query)}&limit=25&offset=$offset&fields=$fields${showNsfw ? '&nsfw=true' : ''}';

    try {
      final data = await fetchMAL(url, useAuthHeader: isLoggedIn);
      if (data != null && data['data'] != null) {
        return (data['data'] as List<dynamic>)
            .map((e) => Media.fromMAL(e, isManga: params.isManga))
            .toList()
            .removeDupes();
      }
      return [];
    } catch (e) {
      Logger.i('MAL search failed: $e');
      return [];
    }
  }

  @override
  RxList<Widget> homeWidgets(BuildContext context) {
    final isDesktop = Get.width > 600;
    final settings = Get.find<Settings>();
    return [
      if (isLoggedIn.value) ...[
        Obx(() {
          final showAnimeBtn =
              SectionRegistry.to.isEnabled(_homeScope, 'Anime List Button');
          final showMangaBtn =
              SectionRegistry.to.isEnabled(_homeScope, 'Manga List Button');
          final showNovelBtn =
              SectionRegistry.to.isEnabled(_homeScope, 'Novel List Button');
          if (!showAnimeBtn && !showMangaBtn && !showNovelBtn) {
            return const SizedBox.shrink();
          }
          animeList.value.length;
          mangaList.value.length;
          return LayoutBuilder(builder: (context, constraints) {
            final width = isDesktop ? 300.0 : constraints.maxWidth / 2 - 40;
            final overflow = constraints.maxWidth < 900;
            final overflowSecond =
                !isDesktop ? false : constraints.maxWidth < 600;
            final animeButtonMedia = _firstMediaWithCover(trendingAnimes);
            final mangaButtonMedia = _firstMediaWithCover(
              trendingManga.isNotEmpty ? trendingManga : trendingMangas,
            );
            final otherButtonMedia = _lastMediaWithCover([
              ...popularAnimes,
              ...(topManga.isNotEmpty ? topManga : popularMangas),
              ...(trendingManga.isNotEmpty ? trendingManga : trendingMangas),
              ...trendingAnimes,
            ]);
            final mangaItems = mangaList
                .removeDupes()
                .where((e) {
                  final t = (e.type ?? '').toUpperCase();
                  return t != 'NOVEL' && t != 'LIGHT_NOVEL';
                })
                .toList();
            final novelItems = mangaList
                .removeDupes()
                .where((e) {
                  final t = (e.type ?? '').toUpperCase();
                  return t == 'NOVEL' || t == 'LIGHT_NOVEL';
                })
                .toList();
            return Wrap(
              alignment: WrapAlignment.center,
              spacing: 15,
              runSpacing: 10,
              children: [
                if (showAnimeBtn)
                  ImageButton(
                    width: width,
                    tagIcon: Icons.movie_filter_outlined,
                    height: !isDesktop ? 70 : 90,
                    subText: '${animeList.length} items',
                    buttonText: context.l10n.animeList,
                    backgroundImage: animeButtonMedia?.cover ?? '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () {
                      navigate(() => AnimeList(data: animeList.removeDupes()));
                    },
                    onLongPress: animeButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(animeButtonMedia),
                  ),
                if (showMangaBtn)
                  Padding(
                    padding: EdgeInsets.only(top: overflowSecond ? 8.0 : 0),
                    child: ImageButton(
                      width: width,
                      tagIcon: Icons.book_outlined,
                      height: !isDesktop ? 70 : 90,
                      subText: '${mangaItems.length} items',
                      buttonText: context.l10n.mangaList,
                      borderRadius: 16.multiplyRadius(),
                      backgroundImage: mangaButtonMedia?.cover ?? '',
                      onPressed: () {
                        navigate(() => AnilistMangaList(data: mangaItems));
                      },
                      onLongPress: mangaButtonMedia == null
                          ? null
                          : () => _openHomeButtonMedia(mangaButtonMedia),
                    ),
                  ),
                if (showNovelBtn)
                  ImageButton(
                    width: width,
                    tagIcon: Icons.auto_stories_outlined,
                    height: !isDesktop ? 70 : 90,
                    subText: '${novelItems.length} items',
                    buttonText: 'NOVEL LIST',
                    borderRadius: 16.multiplyRadius(),
                    backgroundImage: mangaButtonMedia?.cover ?? '',
                    onPressed: () {
                      navigate(() => AnilistMangaList(
                            title: context.l10n.novel,
                            data: novelItems,
                          ));
                    },
                    onLongPress: mangaButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(mangaButtonMedia),
                  ),
                Padding(
                  padding: EdgeInsets.only(top: overflow ? 8.0 : 0),
                  child: ImageButton(
                    width: constraints.maxWidth > (width * 3)
                        ? width
                        : width * 2 + 15,
                    height: !isDesktop ? 70 : 90,
                    buttonText: context.l10n.otherUpper,
                    borderRadius: 16.multiplyRadius(),
                    backgroundImage: otherButtonMedia?.cover ?? '',
                    onPressed: () {
                      navigate(() => const OtherFeaturesPage());
                    },
                    onLongPress: otherButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(otherButtonMedia),
                    imageProportion: 0.5,
                  ),
                ),
              ],
            );
          });
        }),
        const SizedBox(height: 10),
        Obx(() {
          settings.uiSettings.value;
          const discoverKeys = {
            'Recommended Animes',
            'Recommended Mangas',
            'Trending Animes',
            'Popular Animes',
            'Trending Manga',
            'Popular Manga',
          };
          final acceptedLists = SectionRegistry.to
              .entriesFor(_homeScope)
              .where((entry) =>
                  entry.enabled &&
                  !discoverKeys.contains(entry.id) &&
                  isFilterableListLabel(entry.id))
              .map<String>((entry) => entry.id)
              .toList();
          if (acceptedLists.isEmpty) return const SizedBox.shrink();
          mangaList.length;
          animeList.length;
          final loading = isUserListsLoading.value;
          return Column(
            children: acceptedLists.map((e) {
              final isMangaOrReading =
                  e.contains("Manga") || e.contains("Reading");
              final listData = filterListByLabel(
                  isMangaOrReading ? mangaList : animeList, e);
              return ReusableCarousel(
                data: listData,
                title: e,
                variant: DataVariant.anilist,
                isLoading: listData.isEmpty && loading,
                type: isMangaOrReading ? ItemType.manga : ItemType.anime,
              );
            }).toList(),
          );
        }),
        Obx(() {
          if (!isLoggedIn.value) return const SizedBox.shrink();
          final animeTags = animeTagLists.value;
          final mangaTags = mangaTagLists.value;
          final resolved =
              settings.resolveMalTagListsMap(animeTags, mangaTags);
          return buildScopedHomeListCarousels(
            context,
            resolvedMap: resolved,
            animeLists: animeTags,
            mangaLists: mangaTags,
            variant: DataVariant.anilist,
          );
        }),
      ],
      Obx(() {
        settings.uiSettings.value;
        final cards = {
          for (final entry in SectionRegistry.to.entriesFor(_homeScope))
            entry.id: entry.enabled,
        };
        return Column(
          children: [
            if (cards['Trending Animes'] ?? true)
              buildSectionIfNotEmpty("Trending Animes", trendingAnimes),
            if (cards['Popular Animes'] ?? true)
              buildSectionIfNotEmpty("Popular Animes", popularAnimes),
            if (cards['Trending Manga'] ?? true)
              buildSectionIfNotEmpty("Trending Manga", trendingManga,
                  isManga: true),
            if (cards['Popular Manga'] ?? true)
              buildSectionIfNotEmpty("Popular Manga", topManga, isManga: true),
          ],
        );
      }),
    ].obs;
  }

  @override
  RxBool isLoggedIn = false.obs;

  @override
  Rx<Profile> profileData = Profile().obs;

  Map<String, List<TrackedMedia>> _extractTagLists(List<TrackedMedia> entries) {
    final result = <String, List<TrackedMedia>>{};
    for (final entry in entries) {
      for (final tag in entry.listTags) {
        final trimmed = tag.trim();
        if (trimmed.isEmpty) continue;
        result.putIfAbsent(trimmed, () => []).add(entry);
      }
    }
    return result;
  }

  final RxBool isUserListsLoading = false.obs;
  int _userListsLoadDepth = 0;

  void _beginUserListsLoad() {
    _userListsLoadDepth++;
    isUserListsLoading.value = true;
  }

  void _endUserListsLoad() {
    if (_userListsLoadDepth > 0) _userListsLoadDepth--;
    isUserListsLoading.value = _userListsLoadDepth > 0;
  }

  Future<void> fetchUserAnimeList() async {
    _beginUserListsLoad();
    try {
      final sort = Get.find<Settings>().malListSortOrder.value;
      final data = await fetchMAL(
          'https://api.myanimelist.net/v2/users/@me/animelist?fields=num_episodes,mean,list_status{tags,start_date,finish_date},alternative_titles&limit=1000&sort=$sort&nsfw=1',
          useAuthHeader: true);
      animeList.value = (data['data'] as List<dynamic>)
          .map((e) => TrackedMedia.fromMAL(e))
          .toList();
      animeTagLists.value = _extractTagLists(animeList);
      continueWatching.value = animeList
          .where((e) => e.watchingStatus?.toUpperCase().trim() == "CURRENT")
          .toList();
    } finally {
      _endUserListsLoad();
    }
  }

  Future<void> fetchUserMangaList() async {
    _beginUserListsLoad();
    try {
      final sort = Get.find<Settings>()
          .malListSortOrder
          .value
          .replaceFirst('anime_', 'manga_');
      final data = await fetchMAL(
          'https://api.myanimelist.net/v2/users/@me/mangalist?fields=num_chapters,mean,list_status{tags,start_date,finish_date},alternative_titles&limit=1000&sort=$sort&nsfw=1',
          useAuthHeader: true);
      mangaList.value = (data['data'] as List<dynamic>)
          .map((e) => TrackedMedia.fromMAL(e))
          .toList();
      mangaTagLists.value = _extractTagLists(mangaList);
      continueReading.value = mangaList
          .where((e) => e.watchingStatus?.toUpperCase().trim() == "CURRENT")
          .toList();
    } finally {
      _endUserListsLoad();
    }
  }

  Future<void> fetchUserInfo({String? token}) async {
    final tokenn = token ?? AuthKeys.malAuthToken.get<String?>();
    final data = await fetchMAL(
        'https://api.myanimelist.net/v2/users/@me?fields=anime_statistics,manga_statistics',
        useAuthHeader: true,
        token: tokenn);
    profileData.value = Profile.fromMAL(data);
    isLoggedIn.value = true;
    Future.wait([fetchUserAnimeList(), fetchUserMangaList()]);
  }

  @override
  Future<void> autoLogin() async {
    try {
      final token = AuthKeys.malAuthToken.get<String?>();
      final refreshToken = AuthKeys.malRefreshToken.get<String?>();

      if (token != null) {
        final isValid = await _validateToken(token);
        if (isValid) {
          Logger.i("Auto-login successful with existing token.");
          await fetchUserInfo(token: token);
          return;
        }
      }

      if (refreshToken != null) {
        await _refreshTokenWithMAL(refreshToken);
      } else {
        Logger.i("No valid tokens found. User needs to log in again.");
      }
    } catch (e) {
      Logger.i("Auto-login failed: $e");
    }
  }

  Future<bool> _validateToken(String token) async {
    try {
      final response = await _client.get(
        Uri.parse('https://api.myanimelist.net/v2/users/@me'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i("Token validation failed: $e");
      return false;
    }
  }

  Future<void> _refreshTokenWithMAL(String refreshToken) async {
    final clientId = dotenv.env['MAL_CLIENT_ID'] ?? '';
    final clientSecret = dotenv.env['MAL_CLIENT_SECRET'] ?? '';

    final response = await _client.post(
      Uri.parse('https://myanimelist.net/v1/oauth2/token'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: {
        'grant_type': 'refresh_token',
        'client_id': clientId,
        'client_secret': clientSecret,
        'refresh_token': refreshToken,
      },
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final newToken = data['access_token'];
      final newRefreshToken = data['refresh_token'];

      AuthKeys.malAuthToken.set(newToken);
      if (newRefreshToken != null) {
        AuthKeys.malRefreshToken.set(newRefreshToken);
      }

      Logger.i("Token refreshed successfully.");
      await fetchUserInfo(token: newToken);
    } else {
      throw Exception('Failed to refresh token: ${response.body}');
    }
  }

  Future<String?> _refreshAccessToken() async {
    final refreshToken = AuthKeys.malRefreshToken.get<String?>();
    if (refreshToken == null) return null;
    try {
      await _refreshTokenWithMAL(refreshToken);
      return AuthKeys.malAuthToken.get<String?>();
    } catch (e) {
      Logger.i('Failed to refresh MAL access token: $e');
      return null;
    }
  }

  @override
  Future<void> login(BuildContext context) async {
    final selectedMethod = await showLoginMethodSheet(
      context: context,
      title: context.l10n.loginToMyanimelist,
      serviceName: 'MyAnimeList',
      showTokenOption: false,
    );

    if (selectedMethod == null || !context.mounted) return;

    final forceWebAuth = selectedMethod == 'browser_external';

    String clientId = dotenv.env['MAL_CLIENT_ID'] ?? '';
    String secret = dotenv.env['MAL_CLIENT_SECRET'] ?? '';
    final secureRandom = Random.secure();
    final codeVerifierBytes =
        List<int>.generate(96, (_) => secureRandom.nextInt(256));

    final codeChallenge = base64UrlEncode(codeVerifierBytes)
        .replaceAll('=', '')
        .replaceAll('+', '-')
        .replaceAll('/', '_');

    final url =
        'https://myanimelist.net/v1/oauth2/authorize?response_type=code&client_id=$clientId&code_challenge=$codeChallenge';

    try {
      final result = await OauthHelper.authenticate(
        context: context,
        url: url,
        callbackUrlScheme: 'anymex',
        forceWebAuth: forceWebAuth,
      );

      if (result != null) {
        final code = Uri.parse(result).queryParameters['code'];
        if (code != null) {
          await _exchangeCodeForTokenMAL(code, clientId, codeChallenge, secret);
          await _fetchAndStoreMalSessionId();
        }
      }
    } catch (e) {
      Logger.i('Error during MyAnimeList login: $e');
    }
  }

  Future<void> _fetchAndStoreMalSessionId() async {
    try {
      final token = AuthKeys.malAuthToken.get<String?>();
      if (token == null) {
        Logger.i('No MAL token found for session fetch');
        return;
      }

      Logger.i('Attempting to fetch MAL session ID with token');

      final response = await _client.get(
        Uri.parse('https://myanimelist.net/'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.headers.containsKey('set-cookie')) {
        final cookies = response.headers['set-cookie']!;

        final patterns = [
          RegExp(r'MALHLOGSESSID=([^;]+)'),
          RegExp(r'mal_session_id=([^;]+)'),
          RegExp(r'session_id=([^;]+)'),
        ];

        for (final pattern in patterns) {
          final match = pattern.firstMatch(cookies);
          if (match != null) {
            final sessionId = match.group(1);
            if (sessionId != null && sessionId.isNotEmpty) {
              AuthKeys.malSessionId.set(sessionId);
              Logger.i('MAL session ID stored successfully');
              return;
            }
          }
        }
      }

      Logger.i('No session cookie in main page, trying export page');
      final exportResponse = await _client.get(
        Uri.parse('https://myanimelist.net/panel.php?go=export'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (exportResponse.headers.containsKey('set-cookie')) {
        final cookies = exportResponse.headers['set-cookie']!;
        final match = RegExp(r'MALHLOGSESSID=([^;]+)').firstMatch(cookies);
        if (match != null) {
          final sessionId = match.group(1);
          if (sessionId != null && sessionId.isNotEmpty) {
            AuthKeys.malSessionId.set(sessionId);
            Logger.i('MAL session ID stored from export page');
          }
        }
      }

      if (AuthKeys.malSessionId.get<String?>() == null) {
        Logger.i('Attempting to create session via export form');
        final formResponse = await _client.post(
          Uri.parse('https://myanimelist.net/panel.php?go=export'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            'type': '1',
            'subexport': 'Export My List',
          },
        );

        if (formResponse.headers.containsKey('set-cookie')) {
          final cookies = formResponse.headers['set-cookie']!;
          final match = RegExp(r'MALHLOGSESSID=([^;]+)').firstMatch(cookies);
          if (match != null) {
            final sessionId = match.group(1);
            if (sessionId != null && sessionId.isNotEmpty) {
              AuthKeys.malSessionId.set(sessionId);
              Logger.i('MAL session ID created via export');
            }
          }
        }
      }
    } catch (e) {
      Logger.i('Error fetching MAL session ID: $e');
    }
  }

  Future<void> _exchangeCodeForTokenMAL(
      String code, String clientId, String codeVerifier, String secret) async {
    final response = await _client.post(
      Uri.parse('https://myanimelist.net/v1/oauth2/token'),
      body: {
        'client_id': clientId,
        'code': code,
        'client_secret': secret,
        'code_verifier': codeVerifier,
        'grant_type': 'authorization_code',
      },
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final token = data['access_token'];
      final refreshToken = data['refresh_token'];

      AuthKeys.malAuthToken.set(token);
      if (refreshToken != null) {
        AuthKeys.malRefreshToken.set(refreshToken);
      }

      await fetchUserInfo();
      Logger.i("Login Succesfull!");
    } else {
      throw Exception(
          'Failed to exchange code for token: ${response.body}, ${response.statusCode}');
    }
  }

  Future<dynamic> fetchMAL(String url,
      {bool useAuthHeader = false, String? token}) async {
    try {
      final clientId = dotenv.env['MAL_CLIENT_ID'];
      if (clientId == null || clientId.isEmpty) {
        throw Exception('MAL_CLIENT_ID is not set in .env file.');
      }
      final tokenn = token ?? AuthKeys.malAuthToken.get<String?>();
      final useAuth = useAuthHeader && tokenn != null && tokenn.isNotEmpty;
      final response = await _client.get(Uri.parse(url),
          headers: useAuth
              ? {
                  'Authorization': 'Bearer $tokenn',
                }
              : {
                  'X-MAL-CLIENT-ID': clientId,
                });

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        Logger.i('Failed to fetch data from $url: ${response.statusCode}');
        throw Exception(
            'Error: ${response.statusCode} - ${response.reasonPhrase}');
      }
    } catch (e) {
      Logger.i('Error fetching data from API: $e');
      return null;
    }
  }

  @override
  Future<void> updateListEntry(
    UpdateListEntryParams params, {
    bool enqueueOnFailure = true,
  }) async {
    if (!isLoggedIn.value) return;
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    final listId = params.listId;
    final score = params.score;
    final status = params.status;
    final progress = params.progress;
    final isAnime = params.isAnime;
    final startedAt = params.startedAt;
    final completedAt = params.completedAt;
    final listTags = params.listTags;
    final repeat = params.repeat;
    final notes = params.notes;

    var token = AuthKeys.malAuthToken.get<String?>();
    if (token == null) return;

    final url = Uri.parse(
        'https://api.myanimelist.net/v2/${isAnime ? 'anime' : 'manga'}/$listId/my_list_status');

    String formatMalDate(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final body = {
      if (status != null)
        'status': getMALStatusEquivalent(status, isAnime: isAnime),
      if (score != null)
        'score': (score / 10.0).round().clamp(0, 10).toString(),
      if (progress != null && isAnime)
        'num_watched_episodes': progress.toString(),
      if (progress != null && !isAnime)
        'num_chapters_read': progress.toString(),
      if (startedAt != null) 'start_date': formatMalDate(startedAt),
      if (completedAt != null) 'finish_date': formatMalDate(completedAt),
      if (listTags != null) 'tags': listTags.join(','),
      if (repeat != null && isAnime) 'num_times_rewatched': repeat.toString(),
      if (repeat != null && !isAnime) 'num_times_reread': repeat.toString(),
      if (notes != null) 'comments': notes,
    };

    dynamic req;
    try {
      req = await _client.put(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: body,
      );

      if (req.statusCode == 401) {
        token = await _refreshAccessToken();
        if (token != null) {
          req = await _client.put(
            url,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: body,
          );
        }
      }
    } catch (e) {
      Logger.i('MAL list update network error: $e');
      if (!enqueueOnFailure) rethrow;
      if (OfflineSyncQueueService.isNetworkError(e)) {
        final list = isAnime ? animeList : mangaList;
        final matched = list.firstWhereOrNull(
          (m) => m.id == listId || m.idMal == listId,
        );
        // Update local watched state immediately so the UI reflects progress offline.
        final updatedMedia = currentMedia.value;
        if (updatedMedia.id == listId || updatedMedia.idMal == listId) {
          if (progress != null) updatedMedia.episodeCount = progress.toString();
          if (status != null) updatedMedia.watchingStatus = status;
          if (score != null) updatedMedia.score = score.toString();
          currentMedia.value = updatedMedia;
        }
        if (matched != null) {
          if (progress != null) matched.episodeCount = progress.toString();
          if (status != null) matched.watchingStatus = status;
          if (score != null) matched.score = score.toString();
          list.refresh();
        }
        await OfflineSyncQueueService.to.enqueue(
          OfflineSyncEntry(
            service: 'mal',
            mediaId: listId,
            title: matched?.title ?? updatedMedia.title ?? 'Anime #$listId',
            episode: progress ?? int.tryParse(matched?.episodeCount ?? '') ?? 0,
            status: status ?? matched?.watchingStatus,
            score: score,
            isAnime: isAnime,
            startedAt: startedAt,
            completedAt: completedAt,
            listTags: listTags,
            timestamp: DateTime.now(),
          ),
        );
        return;
      }
      rethrow;
    }

    if (req.statusCode < 200 || req.statusCode >= 300) {
      Logger.i('MAL list update failed (${req.statusCode}): ${req.body}');
      Logger.i('$isAnime: $body');
      throw Exception('MAL list update failed (${req.statusCode})');
    }

    final updatedMedia = currentMedia.value;
    if (progress != null) updatedMedia.episodeCount = progress.toString();
    if (status != null) updatedMedia.watchingStatus = status;
    if (score != null) updatedMedia.score = score.toString();
    if (listTags != null) {
      final cleanTags = listTags
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      updatedMedia.listTags = cleanTags;
      final list = isAnime ? animeList : mangaList;
      final idx = list.indexWhere((e) => e.id == listId || e.idMal == listId);
      if (idx != -1) {
        list[idx].listTags = cleanTags;
      }
      if (isAnime) {
        animeTagLists.value = _extractTagLists(animeList);
      } else {
        mangaTagLists.value = _extractTagLists(mangaList);
      }
    }
    currentMedia.value = updatedMedia;
    Logger.i('$isAnime: $body');
    if (isAnime) {
      fetchUserAnimeList();
    } else {
      fetchUserMangaList();
    }

    if (!params.crossSync) return;

    String? resolvedAnilistId;
    if ((params.syncIds?.isNotEmpty ?? false) && params.syncIds?[0] != null) {
      if (serviceHandler.anilistService.isLoggedIn.value) {
        final malId = params.syncIds![0];
        final anilistId = await MediaSyncer.mapMediaId(malId,
            type: MappingType.mal, isManga: !isAnime);
        resolvedAnilistId = anilistId;
        if (anilistId == null) {
          Logger.i('Skipping AniList cross-sync: no match for MAL id $malId');
        } else {
          try {
            await serviceHandler.anilistService.updateListEntry(
                UpdateListEntryParams(
                    listId: anilistId,
                    score: score,
                    status: status,
                    progress: progress,
                    isAnime: isAnime,
                    startedAt: startedAt,
                    completedAt: completedAt,
                    crossSync: false));
          } catch (e) {
            Logger.i('AniList cross-sync failed: $e');
          }
        }
      }
    }

    if (isAnime && serviceHandler.simklService.isLoggedIn.value) {
      try {
        await serviceHandler.simklService.updateListEntryFromExternalId(
          malId: listId,
          anilistId: resolvedAnilistId,
          score: score,
          status: status,
          progress: progress,
          season: params.season,
          isAnime: isAnime,
        );
      } catch (e) {
        Logger.i('Simkl cross-sync failed: $e');
      }
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    var token = AuthKeys.malAuthToken.get<String?>();
    if (token == null || !isLoggedIn.value) return;

    final url = Uri.parse(
        'https://api.myanimelist.net/v2/${isAnime ? 'anime' : 'manga'}/$listId/my_list_status');

    var req = await _client.delete(
      url,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
    );

    if (req.statusCode == 401) {
      token = await _refreshAccessToken();
      if (token != null) {
        req = await _client.delete(
          url,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
        );
      }
    }

    if (req.statusCode == 200) {
      snackBar(
          Get.context!.l10n.mediaDeletedFromList(isAnime ? 'anime' : 'manga'));

      currentMedia.value = TrackedMedia();
      if (isAnime) {
        animeList.removeWhere((m) => m.id == listId || m.idMal == listId);
        fetchUserAnimeList();
      } else {
        mangaList.removeWhere((m) => m.id == listId || m.idMal == listId);
        fetchUserMangaList();
      }

      if (serviceHandler.anilistService.isLoggedIn.value) {
        final anilistAuth = Get.find<AnilistAuth>();
        final targetList =
            isAnime ? anilistAuth.animeList : anilistAuth.mangaList;
        final matchedAniList = targetList
            .firstWhereOrNull((m) => m.idMal == listId || m.id == listId);
        if (matchedAniList != null && matchedAniList.id != null) {
          anilistAuth.deleteMediaFromList(matchedAniList.id!, isAnime: isAnime);
        }
      }
    } else {
      Logger.i('Error deleting entry: ${req.body}');
      snackBar(
          Get.context!.l10n.failedToDeleteMediaFromList(isAnime ? 'anime' : 'manga'));
    }
  }

  RxList<TrackedMedia> continueWatching = <TrackedMedia>[].obs;

  RxList<TrackedMedia> continueReading = <TrackedMedia>[].obs;

  @override
  Rx<TrackedMedia> currentMedia = TrackedMedia().obs;

  @override
  void setCurrentMedia(String id, {bool isManga = false}) {
    final offlineStorage = Get.find<OfflineStorageController>();
    if (isManga) {
      final savedManga = offlineStorage.getMangaById(id);
      final number = savedManga?.currentChapter?.number?.toInt() ?? 0;
      currentMedia.value = mangaList.firstWhere((el) => el.id == id,
          orElse: () => TrackedMedia(
              episodeCount: number.toString(),
              chapterCount: number.toString(),
              totalEpisodes: savedManga?.chapters?.length.toString() ?? '??'));
    } else {
      final savedAnime = offlineStorage.getAnimeById(id);
      final number = savedAnime?.currentEpisode?.number.toInt() ?? 0;
      currentMedia.value = animeList.firstWhere((el) => el.id == id,
          orElse: () => TrackedMedia(
              episodeCount: number.toString(),
              chapterCount: number.toString()));
    }
  }

  @override
  Future<void> logout() async {
    AuthKeys.malAuthToken.delete();
    AuthKeys.malRefreshToken.delete();
    AuthKeys.malSessionId.delete();
    isLoggedIn.value = false;
    profileData.value = Profile();
    // animeList.value = [];
    // mangaList.value = [];
    animeTagLists.value = {};
    mangaTagLists.value = {};
    continueWatching.value = [];
    continueReading.value = [];
  }

  @override
  Future<void> refresh() async {
    Future.wait([
      fetchUserAnimeList(),
      fetchUserMangaList(),
    ]);
  }
}
