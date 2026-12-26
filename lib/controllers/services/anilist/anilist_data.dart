import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'dart:math' show min;

import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/cacher/cold_cache.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/anilist/anilist_error_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_queries.dart';
import 'package:anymex/controllers/services/anilist/kitsu.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/screens/community/community_recommendations_page.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/character.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Media/staff.dart';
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
import 'package:anymex/screens/anime/widgets/stories/stories_row.dart';
import 'package:anymex/utils/fallback/fallback_anime.dart' as fb;
import 'package:anymex/utils/fallback/fallback_manga.dart' as fbm;
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart';
import 'package:anymex/controllers/network/network_manager.dart';

import 'package:anymex/controllers/services/anilist/anilist_api.dart';
import 'package:anymex/controllers/services/anilist/anilist_cache.dart';

Map<String, dynamic> _parseJson(String body) {
  return jsonDecode(body) as Map<String, dynamic>;
}

class AnilistData extends GetxController implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: true,
        dates: true,
        isPrivate: true,
        customLists: true,
        repeat: true,
        notes: true,
      );
  Client get _client => NetworkManager.instance.compatibleClient;
  final api = AnilistApi();
  final anilistAuth = Get.find<AnilistAuth>();
  final communityService = Get.find<CommunityService>();

  // Anime Data
  RxList<Media> upcomingAnimes = <Media>[].obs;
  RxList<Media> popularAnimes = <Media>[].obs;
  RxList<Media> trendingAnimes = <Media>[].obs;
  RxList<Media> latestAnimes = <Media>[].obs;
  RxList<Media> recentlyUpdatedAnimes = <Media>[].obs;

  // Manga Data
  RxList<Media> popularMangas = <Media>[].obs;
  RxList<Media> morePopularMangas = <Media>[].obs;
  RxList<Media> latestMangas = <Media>[].obs;
  RxList<Media> mostFavoriteMangas = <Media>[].obs;
  RxList<Media> topRatedMangas = <Media>[].obs;
  RxList<Media> topUpdatedMangas = <Media>[].obs;
  RxList<Media> topOngoingMangas = <Media>[].obs;
  RxList<Media> trendingMangas = <Media>[].obs;

  // Novel Data
  RxList<XMedia> novelData = <XMedia>[].obs;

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
  RxList<Widget> homeWidgets(BuildContext context) {
    final settings = Get.find<Settings>();
    return [
      Obx(() => SectionRegistry.to.isEnabled(_homeScope, 'Stories')
          ? const StoriesRow()
          : const SizedBox.shrink()),
      if (anilistAuth.isLoggedIn.value) ...[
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
          anilistAuth.animeList.value.length;
          anilistAuth.mangaList.value.length;
          return LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 600;
              final buttonHeight = !isDesktop ? 70.0 : 90.0;
              final animeButtonMedia = _firstMediaWithCover(trendingAnimes);
              final mangaButtonMedia = _firstMediaWithCover(trendingMangas);
              final otherButtonMedia = _lastMediaWithCover([
                ...popularAnimes,
                ...popularMangas,
                ...trendingMangas,
                ...trendingAnimes,
              ]);

              final mangaItems = anilistAuth.mangaList
                  .removeDupes()
                  .where((e) => (e.type ?? '').toUpperCase() != 'NOVEL')
                  .toList();
              final novelItems = anilistAuth.mangaList
                  .removeDupes()
                  .where((e) => (e.type ?? '').toUpperCase() == 'NOVEL')
                  .toList();
              final novelButtonMedia = _firstMediaWithCover(
                      trendingMangas.where((e) => e.format == 'NOVEL').toList()) ??
                  mangaButtonMedia;

              final buttons = <Widget>[
                if (showAnimeBtn)
                  ImageButton(
                    height: buttonHeight,
                    tagIcon: Icons.movie_filter_outlined,
                    subText: '${anilistAuth.animeList.length} items',
                    buttonText: context.l10n.animeList,
                    backgroundImage: animeButtonMedia?.cover ?? '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () => navigate(
                        () => AnimeList(data: anilistAuth.animeList.removeDupes())),
                    onLongPress: animeButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(animeButtonMedia),
                  ),
                if (showMangaBtn)
                  ImageButton(
                    height: buttonHeight,
                    tagIcon: Icons.book_outlined,
                    subText: '${mangaItems.length} items',
                    buttonText: context.l10n.mangaList,
                    backgroundImage: mangaButtonMedia?.cover ?? '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () =>
                        navigate(() => AnilistMangaList(data: mangaItems)),
                    onLongPress: mangaButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(mangaButtonMedia),
                  ),
                if (showNovelBtn)
                  ImageButton(
                    height: buttonHeight,
                    tagIcon: Icons.auto_stories_outlined,
                    subText: '${novelItems.length} items',
                    buttonText: 'NOVEL LIST',
                    backgroundImage: novelButtonMedia?.cover ?? '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () => navigate(() => AnilistMangaList(
                          title: context.l10n.novel,
                          data: novelItems,
                        )),
                    onLongPress: novelButtonMedia == null
                        ? null
                        : () => _openHomeButtonMedia(novelButtonMedia),
                  ),
                ImageButton(
                  height: buttonHeight,
                  subText: Get.context!.l10n.calendarAiPicksAndMore,
                  buttonText: context.l10n.otherUpper,
                  borderRadius: 16.multiplyRadius(),
                  backgroundImage: otherButtonMedia?.cover ?? '',
                  onPressed: () => navigate(() => const OtherFeaturesPage()),
                  onLongPress: otherButtonMedia == null
                      ? null
                      : () => _openHomeButtonMedia(otherButtonMedia),
                  imageProportion: 0.5,
                ),
              ];

              final availableWidth =
                  (constraints.maxWidth - 40).clamp(0.0, double.infinity);
              const spacing = 15.0;
              final cols = availableWidth >= 920
                  ? buttons.length.clamp(1, 4)
                  : buttons.length.clamp(1, 2);
              final itemWidth =
                  ((availableWidth - spacing * (cols - 1)) / cols)
                      .clamp(120.0, 320.0);

              final fullRowWidth = itemWidth * cols + spacing * (cols - 1);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: spacing,
                  runSpacing: 10,
                  children: [
                    for (int i = 0; i < buttons.length; i++)
                      SizedBox(
                        width: (cols == 2 &&
                                buttons.length.isOdd &&
                                i == buttons.length - 1)
                            ? fullRowWidth
                            : itemWidth,
                        child: buttons[i],
                      ),
                  ],
                ),
              );
            },
          );
        }),
        const SizedBox(height: 10),
        Obx(() {
          final acceptedLists = SectionRegistry.to
              .entriesFor(_homeScope)
              .where(
                  (entry) => entry.enabled && isFilterableListLabel(entry.id))
              .map<String>((entry) => entry.id)
              .toList();
          if (acceptedLists.isEmpty) return const SizedBox.shrink();
          anilistAuth.animeList.length;
          anilistAuth.mangaList.length;
          final isListsLoading = anilistAuth.isUserListsLoading.value;
          return Column(
            children: acceptedLists.map((e) {
              final isMangaOrReading =
                  e.contains("Manga") || e.contains("Reading");
              final listData = filterListByLabel(
                  isMangaOrReading
                      ? anilistAuth.mangaList.removeDupes()
                      : anilistAuth.animeList.removeDupes(),
                  e);
              return ReusableCarousel(
                data: listData,
                title: e,
                variant: DataVariant.anilist,
                isLoading: listData.isEmpty && isListsLoading,
                type: isMangaOrReading ? ItemType.manga : ItemType.anime,
              );
            }).toList(),
          );
        }),
        Obx(() {
          if (!anilistAuth.isLoggedIn.value) return const SizedBox.shrink();
          final animeCustom = anilistAuth.animeCustomLists.value;
          final mangaCustom = anilistAuth.mangaCustomLists.value;
          final hasProfileLists = anilistAuth.hasProfileCustomListsLoaded.value;
          final resolved = settings.resolveAnilistCustomListsMap(
            animeCustom,
            mangaCustom,
            extraAnimeNames: anilistAuth.profileAnimeCustomLists.toList(),
            extraMangaNames: anilistAuth.profileMangaCustomLists.toList(),
            preferExtraNamesOnly: hasProfileLists,
          );
          return buildScopedHomeListCarousels(
            context,
            resolvedMap: resolved,
            animeLists: animeCustom,
            mangaLists: mangaCustom,
            variant: DataVariant.anilist,
          );
        }),
      ],
      Obx(() {
        settings.uiSettings.value;
        final acceptedLists = SectionRegistry.to
            .entriesFor(_homeScope)
            .where((entry) => entry.enabled)
            .map<String>((entry) => entry.id)
            .toList();
        return Column(
          children: [
            if (acceptedLists.contains("Recommended Animes"))
              Obx(() {
                final recAnimes =
                    [...popularAnimes, ...trendingAnimes, ...latestAnimes].removeDupes();
                final ids = animeList.map((e) => e.id).toSet();
                final data = isLoggedIn.value
                    ? recAnimes.where((e) => !ids.contains(e.id)).toList()
                    : recAnimes;
                return ReusableCarousel(
                  title: context.l10n.recommendedAnime,
                  data: data,
                  type: ItemType.anime,
                );
              }),
            if (acceptedLists.contains("Recommended Mangas"))
              Obx(() {
                final recMangas =
                    [...popularMangas, ...topOngoingMangas, ...topRatedMangas].removeDupes();
                final ids = mangaList.map((e) => e.id).toSet();
                final data = isLoggedIn.value
                    ? recMangas.where((e) => !ids.contains(e.id)).toList()
                    : recMangas;
                return ReusableCarousel(
                  title: context.l10n.recommendedManga,
                  data: data,
                  type: ItemType.manga,
                );
              }),
          ],
        );
      })
    ].obs;
  }

  static const _homeScope = SectionScope(
    service: ServicesType.anilist,
    page: 'home',
    label: 'Home',
  );
  static const _animeScope = SectionScope(
    service: ServicesType.anilist,
    page: 'anime',
    label: 'Anime',
  );
  static const _mangaScope = SectionScope(
    service: ServicesType.anilist,
    page: 'manga',
    label: 'Manga',
  );

  void _registerSections() {
    final registry = SectionRegistry.to;
    final settings = Get.find<Settings>();
    registry.registerLegacyLoader(
      _homeScope,
      () => [
        for (final e in settings.homePageCards.entries)
          (id: e.key, enabled: e.value),
      ],
    );
    registry.registerLegacyLoader(
      _animeScope,
      () => settings.carouselsFor(CarouselSection.anilistAnime).toList(),
    );
    registry.registerLegacyLoader(
      _mangaScope,
      () => settings.carouselsFor(CarouselSection.anilistManga).toList(),
    );

    registry.register(
      scope: _homeScope,
      id: 'Stories',
      title: 'Stories',
      builder: () => const SizedBox.shrink(),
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
    for (final entry in settings.homePageCards.entries) {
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
      id: 'Recently Updated',
      title: 'Recently Updated',
      builder: () => buildSection('Recently Updated', recentlyUpdatedAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Trending Anime',
      title: 'Trending Anime',
      builder: () => buildSection('Trending Anime', trendingAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Popular Anime',
      title: 'Popular Anime',
      builder: () => buildSection('Popular Anime', popularAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Recently Completed',
      title: 'Recently Completed',
      builder: () => buildSection('Recently Completed', latestAnimes),
    );
    registry.register(
      scope: _animeScope,
      id: 'Upcoming Anime',
      title: 'Upcoming Anime',
      builder: () => buildSection('Upcoming Anime', upcomingAnimes),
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
      builder: () => buildBigCarousel(trendingMangas, true),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () => buildMangaSection('Trending Manga', trendingMangas),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Latest Manga',
      title: 'Latest Manga',
      builder: () => buildMangaSection('Latest Manga', latestMangas),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => buildMangaSection('Popular Manga', popularMangas),
    );
    registry.register(
      scope: _mangaScope,
      id: 'More Popular Manga',
      title: 'More Popular Manga',
      builder: () => buildMangaSection('More Popular Manga', morePopularMangas),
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
      Obx(() => Column(children: [
            ...SectionRegistry.to.buildScope(_mangaScope),
            ...sourceController.novelSections,
          ])),
    ].obs;
  }

  @override
  RxList<Widget> novelWidgets(BuildContext context) {
    final sourceController = Get.find<SourceController>();
    sourceController.initNovelExtensions();
    return [
      Obx(() => InstalledExtensionsGridView(
            sources: sourceController.installedNovelExtensions.value,
            itemType: ItemType.novel,
          )),
    ].obs;
  }

  @override
  bool get isDataLoaded =>
      trendingAnimes.isNotEmpty ||
      popularAnimes.isNotEmpty ||
      trendingMangas.isNotEmpty;

  @override
  void clearState() {
    upcomingAnimes.clear();
    popularAnimes.clear();
    trendingAnimes.clear();
    latestAnimes.clear();
    recentlyUpdatedAnimes.clear();
    popularMangas.clear();
    morePopularMangas.clear();
    latestMangas.clear();
    mostFavoriteMangas.clear();
    topRatedMangas.clear();
    topUpdatedMangas.clear();
    topOngoingMangas.clear();
    trendingMangas.clear();
    novelData.clear();
  }

  @override
  void onInit() {
    super.onInit();
    _registerSections();
    _initFallback();
    _paintCached();
  }

  Future<void> _paintCached() async {
    try {
      final animeCached = await ColdCache.read('anilist_anime_home');
      if (animeCached != null) {
        if (animeCached['upcomingAnimes']?['media'] != null) {
          upcomingAnimes.value =
              parseMediaList(animeCached['upcomingAnimes']['media']);
        }
        if (animeCached['popularAnimes']?['media'] != null) {
          popularAnimes.value =
              parseMediaList(animeCached['popularAnimes']['media']);
        }
        if (animeCached['trendingAnimes']?['media'] != null) {
          trendingAnimes.value =
              parseMediaList(animeCached['trendingAnimes']['media']);
        }
        if (animeCached['latestAnimes']?['media'] != null) {
          latestAnimes.value =
              parseMediaList(animeCached['latestAnimes']['media']);
        }
        if (animeCached['recentlyUpdatedAnimes']?['media'] != null) {
          recentlyUpdatedAnimes.value =
              parseMediaList(animeCached['recentlyUpdatedAnimes']['media']);
        }
      }
      final mangaCached = await ColdCache.read('anilist_manga_home');
      if (mangaCached != null) {
        if (mangaCached['popularMangas']?['media'] != null) {
          popularMangas.value =
              parseMediaList(mangaCached['popularMangas']['media']);
        }
        if (mangaCached['morePopularMangas']?['media'] != null) {
          morePopularMangas.value =
              parseMediaList(mangaCached['morePopularMangas']['media']);
        }
        if (mangaCached['latestMangas']?['media'] != null) {
          latestMangas.value =
              parseMediaList(mangaCached['latestMangas']['media']);
        }
        if (mangaCached['mostFavoriteMangas']?['media'] != null) {
          mostFavoriteMangas.value =
              parseMediaList(mangaCached['mostFavoriteMangas']['media']);
        }
        if (mangaCached['topRated']?['media'] != null) {
          topRatedMangas.value =
              parseMediaList(mangaCached['topRated']['media']);
        }
        if (mangaCached['topUpdated']?['media'] != null) {
          topUpdatedMangas.value =
              parseMediaList(mangaCached['topUpdated']['media']);
        }
        if (mangaCached['topOngoing']?['media'] != null) {
          topOngoingMangas.value =
              parseMediaList(mangaCached['topOngoing']['media']);
        }
        if (mangaCached['trendingManga']?['media'] != null) {
          trendingMangas.value =
              parseMediaList(mangaCached['trendingManga']['media']);
        }
      }
    } catch (_) {}
  }

  void _initFallback() {
    if (trendingAnimes.isEmpty) {
      upcomingAnimes.value = fb.upcomingAnimes.removeDupes();
      popularAnimes.value = fb.popularAnimes.removeDupes();
      trendingAnimes.value = fb.trendingAnimes.removeDupes();
      latestAnimes.value = fb.latestAnimes.removeDupes();

      popularMangas.value = fbm.popularMangas.removeDupes();
      latestMangas.value = fbm.latestMangas.removeDupes();
      topOngoingMangas.value = fbm.trendingMangas.removeDupes();
      trendingMangas.value = fbm.trendingMangas.removeDupes();
    }
  }

  Future<void> fetchAnilistHomepage({bool force = false}) async {
    if (!force) {
      final cached = await AnilistCache.instance.get('anilist_anime_home');
      if (cached != null) {
        if (cached['upcomingAnimes']?['media'] != null) {
          upcomingAnimes.value =
              parseMediaList(cached['upcomingAnimes']['media']);
        }
        if (cached['popularAnimes']?['media'] != null) {
          popularAnimes.value =
              parseMediaList(cached['popularAnimes']['media']);
        }
        if (cached['trendingAnimes']?['media'] != null) {
          trendingAnimes.value =
              parseMediaList(cached['trendingAnimes']['media']);
        }
        if (cached['latestAnimes']?['media'] != null) {
          latestAnimes.value =
              parseMediaList(cached['latestAnimes']['media']);
        }
        if (cached['recentlyUpdatedAnimes']?['media'] != null) {
          recentlyUpdatedAnimes.value =
              parseMediaList(cached['recentlyUpdatedAnimes']['media']);
        }
        if (trendingAnimes.isNotEmpty) return;
      }
    }
    const String url = 'https://graphql.anilist.co';

    const String query = '''
  query {
    upcomingAnimes: Page(page: 1, perPage: 15) {
      media(type: ANIME, status: NOT_YET_RELEASED, sort: [POPULARITY_DESC, TRENDING_DESC]) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        type
        averageScore
        coverImage {
          large
          color
        }
      }
    }
    popularAnimes: Page(page: 1, perPage: 15) {
      media(type: ANIME, sort: POPULARITY_DESC) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        episodes
        type
        averageScore
        coverImage {
          large
          color
        }
      }
    }
    trendingAnimes: Page(page: 1, perPage: 15) {
      media(type: ANIME, sort: TRENDING_DESC) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        description
        bannerImage
        type
        episodes
        averageScore
        coverImage {
          large
          extraLarge
          color
        }
      }
    }
    latestAnimes: Page(page: 1, perPage: 15) {
      media(
        type: ANIME, 
        status: FINISHED, 
        sort: [END_DATE_DESC, SCORE_DESC, POPULARITY_DESC], 
        averageScore_greater: 70, 
        popularity_greater: 10000
      ) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        type
        averageScore
        coverImage {
          large
          color
        }
      }
    }
    recentlyUpdatedAnimes: Page(page: 1, perPage: 15) {
    media(
      type: ANIME,
      sort: [UPDATED_AT_DESC, POPULARITY_DESC],
      status: RELEASING,
      isAdult: false,
      countryOfOrigin: "JP"
    ) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        type
        averageScore
        coverImage {
          large
          color
        }
        updatedAt
      }
    }
  }
''';

    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    final response = await _client.post(
      Uri.parse(url),
      headers: headers,
      body: json.encode({
        'query': query,
      }),
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> responseJson =
          await compute(_parseJson, response.body);
      final responseData = responseJson['data'];
      ColdCache.write('anilist_anime_home', responseData);
      AnilistCache.instance.put(
        'anilist_anime_home',
        responseData,
        ttl: const Duration(hours: 2),
        persist: true,
      );
      upcomingAnimes.value =
          parseMediaList(responseData['upcomingAnimes']['media']);
      popularAnimes.value =
          parseMediaList(responseData['popularAnimes']['media']);
      trendingAnimes.value =
          parseMediaList(responseData['trendingAnimes']['media']);
      latestAnimes.value =
          parseMediaList(responseData['latestAnimes']['media']);
      recentlyUpdatedAnimes.value =
          parseMediaList(responseData['recentlyUpdatedAnimes']['media']);
    } else {
      AnilistErrorHandler.handleResponse(response);
      final msg = AnilistErrorHandler.extractErrorMessage(response.body);
      throw Exception(msg ?? 'Failed to load AniList data: ${response.statusCode}');
    }
  }

  Future<void> fetchAnilistMangaPage({bool force = false}) async {
    if (!force) {
      final cached = await AnilistCache.instance.get('anilist_manga_home');
      if (cached != null) {
        if (cached['popularMangas']?['media'] != null) {
          popularMangas.value =
              parseMediaList(cached['popularMangas']['media']);
        }
        if (cached['morePopularMangas']?['media'] != null) {
          morePopularMangas.value =
              parseMediaList(cached['morePopularMangas']['media']);
        }
        if (cached['latestMangas']?['media'] != null) {
          latestMangas.value =
              parseMediaList(cached['latestMangas']['media']);
        }
        if (cached['mostFavoriteMangas']?['media'] != null) {
          mostFavoriteMangas.value =
              parseMediaList(cached['mostFavoriteMangas']['media']);
        }
        if (cached['topRated']?['media'] != null) {
          topRatedMangas.value = parseMediaList(cached['topRated']['media']);
        }
        if (cached['topUpdated']?['media'] != null) {
          topUpdatedMangas.value =
              parseMediaList(cached['topUpdated']['media']);
        }
        if (cached['topOngoing']?['media'] != null) {
          topOngoingMangas.value =
              parseMediaList(cached['topOngoing']['media']);
        }
        if (cached['trendingManga']?['media'] != null) {
          trendingMangas.value =
              parseMediaList(cached['trendingManga']['media']);
        }
        if (trendingMangas.isNotEmpty) return;
      }
    }
    const String url = 'https://graphql.anilist.co';

    const String query = '''
  query CombinedMangaQueries(\$perPage: Int) {
    # Popular Mangas (Page 1)
    popularMangas: Page(page: 1, perPage: \$perPage) {
      media(sort: POPULARITY_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        type
averageScore
      }
    }

    # Popular Mangas (Page 2)
    morePopularMangas: Page(page: 2, perPage: \$perPage) {
      media(sort: POPULARITY_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        type
averageScore
      }
    }

    # Latest Mangas (Page 1)
    latestMangas: Page(page: 1, perPage: \$perPage) {
      media(status: FINISHED, 
      sort: [END_DATE_DESC, SCORE_DESC, POPULARITY_DESC], 
      averageScore_greater: 70, 
      popularity_greater: 10000, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        type
averageScore
      }
    }

    # Most Favorite Mangas (Page 1)
    mostFavoriteMangas: Page(page: 1, perPage: \$perPage) {
      media(sort: FAVOURITES_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        type
averageScore
      }
    }

    # Top Rated Mangas (Page 1)
    topRated: Page(page: 1, perPage: \$perPage) {
      media(sort: SCORE_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        chapters
        type
averageScore
      }
    }

    # Top Updated Mangas (Page 1)
    topUpdated: Page(page: 1, perPage: \$perPage) {
      media(sort: UPDATED_AT_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        chapters
        type
averageScore
      }
    }

    # Top Ongoing Mangas (Page 1)
    topOngoing: Page(page: 1, perPage: \$perPage) {
      media(status: RELEASING, sort: SCORE_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        coverImage {
          large
        }
        chapters
        type
averageScore
      }
    }

    # Trending Mangas (Page 1)
    trendingManga: Page(page: 1, perPage: \$perPage) {
      media(sort: TRENDING_DESC, type: MANGA) {
        id
        title {
          userPreferred
          romaji
          english
          native
        }
        description
        bannerImage
        coverImage {
          large
          extraLarge
          color
        }
        type
averageScore
      }
    }
  }
''';

    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    final response = await _client.post(
      Uri.parse(url),
      headers: headers,
      body: json.encode({
        'query': query,
        'variables': {
          'perPage': 15,
        },
      }),
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> responsee =
          await compute(_parseJson, response.body);
      final responseData = responsee['data'];
      ColdCache.write('anilist_manga_home', responseData);
      AnilistCache.instance.put(
        'anilist_manga_home',
        responseData,
        ttl: const Duration(hours: 2),
        persist: true,
      );
      popularMangas.value =
          parseMediaList(responseData['popularMangas']['media']);
      morePopularMangas.value =
          parseMediaList(responseData['morePopularMangas']['media']);
      latestMangas.value =
          parseMediaList(responseData['latestMangas']['media']);
      mostFavoriteMangas.value =
          parseMediaList(responseData['mostFavoriteMangas']['media']);
      topRatedMangas.value = parseMediaList(responseData['topRated']['media']);
      topUpdatedMangas.value =
          parseMediaList(responseData['topUpdated']['media']);
      topOngoingMangas.value =
          parseMediaList(responseData['topOngoing']['media']);
      trendingMangas.value =
          parseMediaList(responseData['trendingManga']['media']);
    } else {
      AnilistErrorHandler.handleResponse(response);
      final msg = AnilistErrorHandler.extractErrorMessage(response.body);
      throw Exception(
          msg ?? 'Failed to load AniList manga data: ${response.statusCode}');
    }
  }

  List<Media> parseMediaList(List<dynamic> mediaList) {
    return mediaList
        .map((media) {
          return Media.fromSmallJson(media, media['type'] == 'MANGA');
        })
        .toList()
        .removeDupes();
  }

  static Future<(Map<String, List<Media>>, int)> fetchStudioDetails(
      int studioId) async {
    const String url = 'https://graphql.anilist.co';
    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final yearMedia = <String, List<Media>>{};
    final seenMediaIds = <String>{};
    int favouritesCount = 0;
    bool hasNextPage = true;
    int page = 0;

    while (hasNextPage) {
      page++;
      final query = '''
      {
        Studio(id: $studioId) {
          favourites
          media(page: $page, perPage: 25, sort: START_DATE_DESC) {
            pageInfo { hasNextPage }
            edges {
              node {
                id
                title {
                  userPreferred
                  romaji
                  english
                }
                coverImage { large }
                type
                format
                status
                averageScore
                startDate { year }
                mediaListEntry { status }
              }
            }
          }
        }
      }
      ''';

      final response = await NetworkManager.instance.compatibleClient.post(
        Uri.parse(url),
        headers: headers,
        body: json.encode({'query': query}),
      );

      if (response.statusCode != 200) {
        AnilistErrorHandler.handleResponse(response);
        break;
      }

      final Map<String, dynamic> data =
          await compute(_parseJson, response.body);
      final studio = data['data']?['Studio'];
      if (studio == null) break;

      if (page == 1) {
        favouritesCount = studio['favourites'] ?? 0;
      }

      final media = studio['media'];
      hasNextPage = media?['pageInfo']?['hasNextPage'] == true;

      final edges = media?['edges'] as List? ?? [];
      for (final edge in edges) {
        final node = edge['node'];
        if (node == null) continue;

        final mediaId = node['id']?.toString();
        if (mediaId == null || seenMediaIds.contains(mediaId)) continue;
        seenMediaIds.add(mediaId);

        final status = node['status']?.toString() ?? '';
        final year = node['startDate']?['year']?.toString() ?? 'TBA';
        final title = status != 'CANCELLED' ? year : 'CANCELLED';

        final mediaItem = Media.fromSmallJson(
          node,
          node['type'] == 'MANGA',
        );

        yearMedia.putIfAbsent(title, () => []);
        yearMedia[title]!.add(mediaItem);
      }
    }

    if (yearMedia.containsKey('CANCELLED')) {
      final cancelled = yearMedia.remove('CANCELLED')!;
      yearMedia['CANCELLED'] = cancelled;
    }

    final sortedKeys = yearMedia.keys.toList()
      ..sort((a, b) {
        if (a == 'TBA') return -1;
        if (b == 'TBA') return 1;
        if (a == 'CANCELLED') return 1;
        if (b == 'CANCELLED') return -1;

        // Parse the years normally
        final yearA = int.tryParse(a) ?? 0;
        final yearB = int.tryParse(b) ?? 0;
        return yearB.compareTo(yearA);
      });

    final sortedYearMedia = <String, List<Media>>{};
    for (var key in sortedKeys) {
      sortedYearMedia[key] = yearMedia[key]!;
    }

    return (sortedYearMedia, favouritesCount);
  }

  static final Map<String, int> _studioIdCache = {};

  static Future<int?> fetchStudioIdByName(String studioName) async {
    final key = studioName.trim().toLowerCase();
    if (key.isEmpty) return null;
    if (_studioIdCache.containsKey(key)) return _studioIdCache[key];

    const String url = 'https://graphql.anilist.co';
    final query = '''
    {
      Page(page: 1, perPage: 1) {
        studios(search: "$studioName") {
          id
          name
        }
      }
    }
    ''';

    final response = await NetworkManager.instance.compatibleClient.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'query': query}),
    );

    if (response.statusCode != 200) {
      AnilistErrorHandler.handleResponse(response);
      return null;
    }

    final Map<String, dynamic> data =
        await compute(_parseJson, response.body);
    final studios = data['data']?['Page']?['studios'] as List?;
    if (studios == null || studios.isEmpty) return null;
    final studioId = studios.first['id'] as int?;
    if (studioId != null) {
      _studioIdCache[key] = studioId;
    }
    return studioId;
  }

  static Future<List<Episode>> fetchEpisodesFromAnify(
      String animeId, List<Episode> episodeList) async {
    try {
      final resp = await NetworkManager.instance.compatibleClient.get(Uri.parse(
          "https://api.ani.zip/mappings?${serviceHandler.serviceType.value == ServicesType.anilist ? 'anilist_id' : 'mal_id'}=$animeId"));

      if (resp.statusCode != 200 || resp.body.isEmpty) {
        return await Kitsu.fetchKitsuEpisodes(animeId, episodeList)
            .catchError((_) => episodeList);
      }

      final Map<String, dynamic> data = await compute(_parseJson, resp.body);

      if (data['episodes'].isEmpty) {
        return episodeList;
      }

      final Map<String, dynamic> episodesData = data['episodes'];

      if (episodesData.isEmpty) {
        return episodeList;
      }

      final entries = episodesData.entries.toList();
      for (int i = 0; i < min(episodeList.length, entries.length); i++) {
        final episodeData = entries[i];
        final ep = episodeList[i];
        if (ep.title?.trim().isEmpty ?? true) {
          ep.title = episodeData.value?['title']?['en']?.toString() ?? ep.title;
        }
        if (ep.thumbnail?.trim().isEmpty ?? true) {
          ep.thumbnail = episodeData.value?['image']?.toString() ?? ep.thumbnail;
        }
        if (ep.desc?.trim().isEmpty ?? true) {
          ep.desc = episodeData.value?['overview']?.toString() ?? ep.desc;
        }
      }

      return episodeList;
    } catch (e, stack) {
      Logger.i("Error fetching Anify data: $e\n$stack");

      return await Kitsu.fetchKitsuEpisodes(animeId, episodeList)
          .catchError((_) => episodeList);
    }
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final filters = params.filters;
    final data = await anilistSearch(
        isManga: params.isManga,
        query: params.query,
        filters: filters,
        isAdult: params.args,
        page: params.page);
    return data;
  }

  static Future<List<Media>> anilistSearch(
      {required bool isManga,
      String? query,
      Map<String, dynamic>? filters,
      required bool isAdult,
      int page = 1}) async {
    const url = 'https://graphql.anilist.co/';
    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    final Map<String, dynamic> variables = {
      if (query != null && query.isNotEmpty) 'search': query,
      if (!isAdult) 'isAdult': false,
    };

    if (filters != null) {
      if (filters['isAdult'] == true) {
        variables['isAdult'] = true;
      }
    }

    final Map<String, String> typeMap = {
      'search': 'String',
      'sort': '[MediaSort]',
      'season': 'MediaSeason',
      'status': 'MediaStatus',
      'format_in': '[MediaFormat]',
      'genre_in': '[String]',
      'genre_not_in': '[String]',
      'tag_in': '[String]',
      'tag_not_in': '[String]',
      'source_in': '[MediaSource]',
      'countryOfOrigin': 'CountryCode',
      'licensedById_in': '[Int]',
      'isLicensed': 'Boolean',
      'onList': 'Boolean',
      'seasonYear': 'Int',
      'year': 'String',
      'startDate_like': 'String',
      'startDate_greater': 'FuzzyDateInt',
      'startDate_lesser': 'FuzzyDateInt',
      'episodes_greater': 'Int',
      'episodes_lesser': 'Int',
      'duration_greater': 'Int',
      'duration_lesser': 'Int',
      'chapters_greater': 'Int',
      'chapters_lesser': 'Int',
      'volumes_greater': 'Int',
      'volumes_lesser': 'Int',
      'isAdult': 'Boolean',
    };

    if (filters != null) {
      filters.forEach((key, value) {
        if (value == null) return;

        String apiKey = key;
        const keyMapping = {
          'format': 'format_in',
          'genres': 'genre_in',
          'tags': 'tag_in',
          'licensedBy': 'licensedById_in',
          'source': 'source_in',
          'year': 'startDate_like',
          'yearGreater': 'startDate_greater',
          'yearLesser': 'startDate_lesser',
          'episodeGreater': 'episodes_greater',
          'episodeLesser': 'episodes_lesser',
          'durationGreater': 'duration_greater',
          'durationLesser': 'duration_lesser',
          'chapterGreater': 'chapters_greater',
          'chapterLesser': 'chapters_lesser',
          'volumeGreater': 'volumes_greater',
          'volumeLesser': 'volumes_lesser',
        };
        apiKey = keyMapping[key] ?? key;

        if (apiKey == 'format_in' && value is List) {
          variables[apiKey] = value
              .map((e) => e.toString().replaceAll(' ', '_').toUpperCase())
              .toList();
        } else if (apiKey == 'format_in' && value is String) {
          variables[apiKey] = [
            value.toString().replaceAll(' ', '_').toUpperCase()
          ];
        } else if (apiKey == 'source_in') {
          if (value is List) {
            variables[apiKey] =
                value.map((e) => e.toString().toUpperCase()).toList();
          } else {
            variables[apiKey] = [value.toString().toUpperCase()];
          }
        } else if (apiKey == 'status' && value.toString() != 'All') {
          variables[apiKey] = value.toString().toUpperCase();
        } else if (apiKey == 'season') {
          variables[apiKey] = value.toString().toUpperCase();
        } else if (apiKey == 'genre_not_in' || apiKey == 'tag_not_in') {
          variables[apiKey] = value;
        } else {
          variables[apiKey] = value;
        }
      });
    }

    final validVariables =
        variables.keys.where((k) => typeMap.containsKey(k)).toList();

    final String queryArgsDef =
        validVariables.map((k) => '\$$k: ${typeMap[k]}').join(', ');
    final String queryArgsPass =
        validVariables.map((k) => '$k: \$$k').join(',\n        ');

    final String commonFields = '''
    id
    title {
          userPreferred
      english
      romaji
      native
    }
    coverImage {
      large
    }
    type
    averageScore
    ${isManga ? 'chapters' : 'episodes'}
  ''';

    final String queryStr = '''
  query (\$page: Int, \$perPage: Int${queryArgsDef.isNotEmpty ? ', $queryArgsDef' : ''}) {
    Page (page: \$page, perPage: \$perPage) {
      media (
        type: ${isManga ? "MANGA" : "ANIME"},
        $queryArgsPass
      ) {
        $commonFields
      }
    }
  }
  ''';

    variables.removeWhere((k, v) => !typeMap.containsKey(k));

    final Map<String, dynamic> body = {
      'query': queryStr,
      'variables': {'page': page, 'perPage': 50, ...variables},
    };

    try {
      final response = await NetworkManager.instance.compatibleClient.post(
          Uri.parse(url), headers: headers, body: jsonEncode(body));

      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonData =
            await compute(_parseJson, response.body);
        final mediaList = jsonData['data']['Page']['media'];

        final mappedData = mediaList.map<Media>((media) {
          return Media.fromSmallJson(media, isManga);
        }).toList();
        return mappedData;
      } else {
        AnilistErrorHandler.handleResponse(response);
        Logger.i(
            'Failed to fetch ${isManga ? "manga" : "anime"} data. Status code: ${response.statusCode} \n response body: ${response.body}');
        return [];
      }
    } catch (e) {
      Logger.i(
          'Error occurred while fetching ${isManga ? "manga" : "anime"} data: $e');
      return [];
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    Media? data = cacheController.getCacheById(params.id, ServicesType.anilist);

    if (data != null) return data;

    final cached = await AnilistCache.instance.get('media_details_${params.id}');
    if (cached != null) {
      cacheController.addCache(cached, ServicesType.anilist);
      return Media.fromJson(cached);
    }

    const String url = 'https://graphql.anilist.co/';
    final Map<String, dynamic> variables = {
      'id': int.parse(params.id),
    };

    final Map<String, dynamic> body = {
      'query': detailsPrimaryQuery,
      'variables': variables,
    };

    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: headers,
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data =
          await compute(_parseJson, response.body);
        final media = data['data']['Media'];
        cacheController.addCache(media, ServicesType.anilist);
        AnilistCache.instance.put(
          'media_details_${params.id}',
          media,
          ttl: const Duration(hours: 12),
          persist: true,
        );
        return Media.fromJson(media);
      } else {
        AnilistErrorHandler.handleResponse(response);
        throw Exception(
            AnilistErrorHandler.extractErrorMessage(response.body) ??
                response.body);
      }
    } catch (e) {
      Logger.i('Error occurred while fetching details: $e');
    }
    return Media(serviceType: ServicesType.simkl);
  }

  Future<void> fetchSecondaryDetails(String id, Media media) async {
    final cachedData = await AnilistCache.instance.get('media_details_$id');
    if (cachedData is Map<String, dynamic> &&
        cachedData['relations'] != null &&
        cachedData['recommendations'] != null &&
        cachedData.containsKey('trailer')) {
      media.mergeSecondaryData(cachedData, pageJson: cachedData['page']);
      cacheController.addCache(cachedData, ServicesType.anilist);
      return;
    }

    const String url = 'https://graphql.anilist.co/';
    final Map<String, dynamic> variables = {
      'id': int.parse(id),
    };

    final Map<String, dynamic> body = {
      'query': detailsSecondaryQuery,
      'variables': variables,
    };

    final token = AuthKeys.authToken.get<String?>();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: headers,
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data =
          await compute(_parseJson, response.body);
        final mediaJson = data['data']['Media'];
        final page = data['data']['Page'];
        media.mergeSecondaryData(mediaJson, pageJson: page);
        final cached = await AnilistCache.instance.get('media_details_$id');
        if (cached is Map<String, dynamic>) {
          if (mediaJson['relations'] != null) {
            cached['relations'] = mediaJson['relations'];
          }
          if (mediaJson['recommendations'] != null) {
            cached['recommendations'] = mediaJson['recommendations'];
          }
          if (mediaJson['staffPreview'] != null) {
            cached['staffPreview'] = mediaJson['staffPreview'];
          }
          cached['trailer'] = mediaJson['trailer'];
          if (page != null) {
            cached['page'] = page;
          }
          AnilistCache.instance.put(
            'media_details_$id',
            cached,
            ttl: const Duration(hours: 12),
            persist: true,
          );
          cacheController.addCache(cached, ServicesType.anilist);
        }
      } else {
        AnilistErrorHandler.handleResponse(response);
        Logger.i('Secondary fetch failed: ${response.statusCode}');
      }
    } catch (e) {
      Logger.i('Error fetching secondary details: $e');
    }
  }

  @override
  Future<void> fetchHomePage() async {
    await Future.wait([
      fetchAnilistHomepage(),
      fetchAnilistMangaPage(),
      communityService.fetchAll(),
    ]);
  }

  static Map<String, dynamic>? _cachedAnimeFilterData;
  static Map<String, dynamic>? _cachedMangaFilterData;

  static Future<Map<String, dynamic>>? _pendingAnimeFilterData;
  static Future<Map<String, dynamic>>? _pendingMangaFilterData;

  static Future<Map<String, dynamic>> fetchFilterData({
    bool isManga = false,
  }) {
    final cached = isManga ? _cachedMangaFilterData : _cachedAnimeFilterData;
    if (cached != null) return Future.value(cached);

    final pending =
        isManga ? _pendingMangaFilterData : _pendingAnimeFilterData;
    if (pending != null) return pending;

    final future = _fetchFilterDataInternal(isManga: isManga).whenComplete(() {
      if (isManga) {
        _pendingMangaFilterData = null;
      } else {
        _pendingAnimeFilterData = null;
      }
    });

    if (isManga) {
      _pendingMangaFilterData = future;
    } else {
      _pendingAnimeFilterData = future;
    }
    return future;
  }

  static Future<Map<String, dynamic>> _fetchFilterDataInternal({
    bool isManga = false,
  }) async {
    final cacheKey = 'filter_meta_anilist_${isManga ? 'manga' : 'anime'}';
    final diskCached = await AnilistCache.instance.get(cacheKey);
    if (diskCached != null) {
      final normalized = <String, dynamic>{
        'genres': List<String>.from(diskCached['genres'] as List? ?? const []),
        'tags': List<String>.from(diskCached['tags'] as List? ?? const []),
        'streamingServices': (diskCached['streamingServices'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        'formats': List<String>.from(diskCached['formats'] as List? ?? const []),
        'statuses':
            List<String>.from(diskCached['statuses'] as List? ?? const []),
        'sources': List<String>.from(diskCached['sources'] as List? ?? const []),
        'seasons': List<String>.from(diskCached['seasons'] as List? ?? const []),
        'sortOptions':
            List<String>.from(diskCached['sortOptions'] as List? ?? const []),
        'countries':
            List<String>.from(diskCached['countries'] as List? ?? const []),
        'minYear': (diskCached['minYear'] as num?)?.toInt() ?? 1940,
        'maxEpisodes': (diskCached['maxEpisodes'] as num?)?.toDouble() ?? 150.0,
        'maxDuration': (diskCached['maxDuration'] as num?)?.toDouble() ?? 170.0,
        'maxChapters': (diskCached['maxChapters'] as num?)?.toDouble() ?? 500.0,
        'maxVolumes': (diskCached['maxVolumes'] as num?)?.toDouble() ?? 50.0,
      };
      if (isManga) {
        _cachedMangaFilterData = normalized;
      } else {
        _cachedAnimeFilterData = normalized;
      }
      return normalized;
    }

    const url = 'https://graphql.anilist.co/';
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    List<String> genres = [];
    List<String> tags = [];
    List<Map<String, dynamic>> streamingServices = [];
    List<String> formats = [];
    List<String> statuses = [];
    List<String> sources = [];
    List<String> seasons = [];
    List<String> sortOptions = [];
    List<String> countries = [];
    int minYear = 1940;
    double maxEpisodes = 150;
    double maxDuration = 170;
    double maxChapters = 500;
    double maxVolumes = 50;

    final field1 = isManga ? 'chapters' : 'episodes';
    final field2 = isManga ? 'volumes' : 'duration';

    final batchQuery = '''
    query(\$mediaType: MediaType, \$sort1: [MediaSort], \$sort2: [MediaSort]) {
      GenreCollection
      MediaTagCollection { name isAdult }
      ExternalLinkSourceCollection { id site type language icon }
      formats: __type(name: "MediaFormat") { enumValues { name } }
      statuses: __type(name: "MediaStatus") { enumValues { name } }
      sources: __type(name: "MediaSource") { enumValues { name } }
      seasons: __type(name: "MediaSeason") { enumValues { name } }
      sorts: __type(name: "MediaSort") { enumValues { name } }
      maxField1: Page(perPage: 1) {
        media(sort: \$sort1, type: \$mediaType) { $field1 }
      }
      maxField2: Page(perPage: 1) {
        media(sort: \$sort2, type: \$mediaType) { $field2 }
      }
      oldestMedia: Page(perPage: 1) {
        media(sort: START_DATE, type: \$mediaType) {
          startDate { year }
        }
      }
      countryList: Page(perPage: 100) {
        media(sort: POPULARITY_DESC, type: \$mediaType) { countryOfOrigin }
      }
    }
    ''';

    final variables = {
      'mediaType': isManga ? 'MANGA' : 'ANIME',
      'sort1': [isManga ? 'CHAPTERS_DESC' : 'EPISODES_DESC'],
      'sort2': [isManga ? 'VOLUMES_DESC' : 'DURATION_DESC'],
    };

    try {
      var response = await NetworkManager.instance.compatibleClient.post(
        Uri.parse(url),
        headers: headers,
        body: jsonEncode({'query': batchQuery, 'variables': variables}),
      );

      if (response.statusCode == 429) {
        final retryAfter =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
        await Future.delayed(Duration(seconds: retryAfter));
        response = await NetworkManager.instance.compatibleClient.post(
          Uri.parse(url),
          headers: headers,
          body: jsonEncode({'query': batchQuery, 'variables': variables}),
        );
      }

      if (response.statusCode == 200) {
        final Map<String, dynamic> body =
            await compute(_parseJson, response.body);

        final errors = body['errors'] as List?;
        if (errors != null && errors.isNotEmpty) {
          Logger.i(
              'GraphQL errors in filter data: ${errors.map((e) => e['message']).join(', ')}');
        }

        final data = body['data'] as Map<String, dynamic>?;
        if (data == null) {
          Logger.i('No data in filter response');
        } else {
          final genreList = data['GenreCollection'] as List?;
          if (genreList != null) {
            genres = genreList.cast<String>()..sort();
          }

          final tagList = data['MediaTagCollection'] as List?;
          if (tagList != null) {
            tags = tagList
                .where((t) => t['isAdult'] != true)
                .map<String>((t) => t['name'] as String)
                .toList()
              ..sort();
          }

          final linkSources = data['ExternalLinkSourceCollection'] as List?;
          if (linkSources != null) {
            streamingServices = linkSources
                .where((s) => s['type'] == 'STREAMING')
                .map<Map<String, dynamic>>((s) => {
                      'id': s['id'] as int,
                      'site': s['site'] as String,
                      'language': s['language'] as String?,
                      'icon': s['icon'] as String?,
                    })
                .toList();
          }

          formats = _extractEnumValues(data['formats']);
          statuses = _extractEnumValues(data['statuses']);
          sources = _extractEnumValues(data['sources']);
          seasons = _extractEnumValues(data['seasons']);
          sortOptions = _extractEnumValues(data['sorts']);

          final f1Media = (data['maxField1']?['media'] as List?) ?? [];
          if (f1Media.isNotEmpty && f1Media[0][field1] != null) {
            final v = (f1Media[0][field1] as int).toDouble();
            if (isManga) {
              maxChapters = v;
            } else {
              maxEpisodes = v;
            }
          }

          final f2Media = (data['maxField2']?['media'] as List?) ?? [];
          if (f2Media.isNotEmpty && f2Media[0][field2] != null) {
            final v = (f2Media[0][field2] as int).toDouble();
            if (isManga) {
              maxVolumes = v;
            } else {
              maxDuration = v;
            }
          }

          final oldest = (data['oldestMedia']?['media'] as List?) ?? [];
          if (oldest.isNotEmpty) {
            final year = oldest[0]?['startDate']?['year'] as int?;
            if (year != null) minYear = year;
          }

          final countryMedia = (data['countryList']?['media'] as List?) ?? [];
          final apiCountries = countryMedia
              .map((m) => m['countryOfOrigin'] as String?)
              .whereType<String>()
              .toSet();

          const coreCountries = ['JP', 'KR', 'CN', 'TW'];
          final extras = apiCountries
              .where((c) => !coreCountries.contains(c))
              .toList()
            ..sort();
          countries = [...coreCountries, ...extras];
        }
      } else {
        AnilistErrorHandler.handleResponse(response);
      }
    } catch (e) {
      Logger.i('Error fetching filter data: $e');
    }

    const fallbackSeasons = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];
    const fallbackStatuses = [
      'FINISHED',
      'RELEASING',
      'NOT_YET_RELEASED',
      'CANCELLED',
      'HIATUS'
    ];
    final fallbackFormats = isManga
        ? ['MANGA', 'NOVEL', 'ONE_SHOT']
        : ['TV', 'TV_SHORT', 'MOVIE', 'SPECIAL', 'OVA', 'ONA', 'MUSIC'];
    const fallbackSources = [
      'ORIGINAL',
      'MANGA',
      'LIGHT_NOVEL',
      'VISUAL_NOVEL',
      'VIDEO_GAME',
      'NOVEL',
      'DOUJINSHI',
      'ANIME',
      'WEB_NOVEL',
      'LIVE_ACTION',
      'GAME',
      'COMIC',
      'MULTIMEDIA_PROJECT',
      'PICTURE_BOOK',
      'OTHER'
    ];
    const fallbackGenres = [
      'Action',
      'Adventure',
      'Comedy',
      'Drama',
      'Ecchi',
      'Fantasy',
      'Horror',
      'Mahou Shoujo',
      'Mecha',
      'Music',
      'Mystery',
      'Psychological',
      'Romance',
      'Sci-Fi',
      'Slice of Life',
      'Sports',
      'Supernatural',
      'Thriller'
    ];
    const fallbackSorts = [
      'POPULARITY_DESC',
      'POPULARITY',
      'TRENDING_DESC',
      'TRENDING',
      'SCORE_DESC',
      'SCORE',
      'START_DATE_DESC',
      'START_DATE',
      'TITLE_ROMAJI',
      'TITLE_ROMAJI_DESC'
    ];
    const fallbackCountries = ['JP', 'KR', 'CN', 'TW'];

    final result = {
      'genres': genres.isNotEmpty ? genres : fallbackGenres,
      'tags': tags,
      'streamingServices': streamingServices,
      'formats': formats.isNotEmpty ? formats : fallbackFormats,
      'statuses': statuses.isNotEmpty ? statuses : fallbackStatuses,
      'sources': sources.isNotEmpty ? sources : fallbackSources,
      'seasons': seasons.isNotEmpty ? seasons : fallbackSeasons,
      'sortOptions': sortOptions.isNotEmpty ? sortOptions : fallbackSorts,
      'countries': countries.isNotEmpty ? countries : fallbackCountries,
      'minYear': minYear,
      'maxEpisodes': maxEpisodes,
      'maxDuration': maxDuration,
      'maxChapters': maxChapters,
      'maxVolumes': maxVolumes,
    };

    if (genres.isNotEmpty) {
      if (isManga) {
        _cachedMangaFilterData = result;
      } else {
        _cachedAnimeFilterData = result;
      }
      await AnilistCache.instance.put(
        cacheKey,
        result,
        ttl: const Duration(hours: 24),
        persist: true,
      );
    }
    return result;
  }

  static List<String> _extractEnumValues(Map<String, dynamic>? typeData) {
    final values = typeData?['enumValues'] as List?;
    if (values == null) return [];
    return values.map<String>((v) => v['name'] as String).toList();
  }

  static Map<String, dynamic>? _cachedMalAnimeFilterData;
  static Map<String, dynamic>? _cachedMalMangaFilterData;
  static Future<Map<String, dynamic>>? _pendingMalAnimeFilterData;
  static Future<Map<String, dynamic>>? _pendingMalMangaFilterData;

  static Future<Map<String, dynamic>> fetchMalFilterData({
    bool isManga = false,
  }) {
    final cached =
        isManga ? _cachedMalMangaFilterData : _cachedMalAnimeFilterData;
    if (cached != null) return Future.value(cached);

    final pending =
        isManga ? _pendingMalMangaFilterData : _pendingMalAnimeFilterData;
    if (pending != null) return pending;

    final future =
        _fetchMalFilterDataInternal(isManga: isManga).whenComplete(() {
      if (isManga) {
        _pendingMalMangaFilterData = null;
      } else {
        _pendingMalAnimeFilterData = null;
      }
    });

    if (isManga) {
      _pendingMalMangaFilterData = future;
    } else {
      _pendingMalAnimeFilterData = future;
    }
    return future;
  }

  static Future<Map<String, dynamic>> _fetchMalFilterDataInternal({
    bool isManga = false,
  }) async {
    final cacheKey = 'filter_meta_mal_${isManga ? 'manga' : 'anime'}';
    final diskCached = await AnilistCache.instance.get(cacheKey);
    if (diskCached != null) {
      final normalized = <String, dynamic>{
        'genres': List<String>.from(diskCached['genres'] as List? ?? const []),
      };
      if (isManga) {
        _cachedMalMangaFilterData = normalized;
      } else {
        _cachedMalAnimeFilterData = normalized;
      }
      return normalized;
    }

    List<String> genres = [];

    try {
      final type = isManga ? 'manga' : 'anime';
      final response = await NetworkManager.instance.compatibleClient.get(
        Uri.parse('https://api.jikan.moe/v4/genres/$type?filter=genres'),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data =
            await compute(_parseJson, response.body);
        final list = data['data'] as List?;
        if (list != null) {
          genres = list.map<String>((g) => g['name'] as String).toList()
            ..sort();
        }
      }
    } catch (e) {
      Logger.i('Error fetching MAL filter data: $e');
    }

    final result = {'genres': genres};

    if (genres.isNotEmpty) {
      if (isManga) {
        _cachedMalMangaFilterData = result;
      } else {
        _cachedMalAnimeFilterData = result;
      }
      await AnilistCache.instance.put(
        cacheKey,
        result,
        ttl: const Duration(hours: 24),
        persist: true,
      );
    }
    return result;
  }

  Future<Character?> getCharacterDetails(String id) async {
    return api.getCharacterDetails(id);
  }

  Future<Staff?> getStaffDetails(String id) async {
    return api.getStaffDetails(id);
  }

  @override
  RxBool get isLoggedIn => anilistAuth.isLoggedIn;

  @override
  Rx<Profile> get profileData => anilistAuth.profileData;

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) =>
      anilistAuth.updateListEntry(
          listId: params.listId,
          malId: params.syncIds?[0],
          score: params.score,
          status: params.status,
          progress: params.progress,
          isAnime: params.isAnime,
          startedAt: params.startedAt,
          completedAt: params.completedAt,
          isPrivate: params.isPrivate,
          customLists: params.customLists,
          repeat: params.repeat,
          notes: params.notes,
          crossSync: params.crossSync);

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async =>
      anilistAuth.deleteMediaFromList(listId, isAnime: isAnime);

  @override
  RxList<TrackedMedia> get animeList => anilistAuth.animeList;

  @override
  Rx<TrackedMedia> get currentMedia => anilistAuth.currentMedia;

  @override
  void setCurrentMedia(String id, {bool isManga = false}) =>
      anilistAuth.setCurrentMedia(id, isManga: isManga);

  @override
  RxList<TrackedMedia> get mangaList => anilistAuth.mangaList;

  @override
  Future<void> login(BuildContext context) async => anilistAuth.login(context);

  @override
  Future<void> logout() async => anilistAuth.logout();

  @override
  Future<void> autoLogin() => anilistAuth.tryAutoLogin();

  @override
  Future<void> refresh() async {
    AnilistCache.instance.invalidatePrefix('user_anime_list');
    AnilistCache.instance.invalidatePrefix('user_manga_list');
    AnilistCache.instance.invalidate('user_profile');
    AnilistCache.instance.invalidate('anilist_anime_home');
    AnilistCache.instance.invalidate('anilist_manga_home');
    await Future.wait([
      anilistAuth.fetchUserProfile(force: true),
      anilistAuth.fetchUserSettings(),
      anilistAuth.fetchUserAnimeList(force: true),
      anilistAuth.fetchUserMangaList(force: true),
      fetchAnilistHomepage(force: true),
      fetchAnilistMangaPage(force: true),
    ]);
  }
}
