// ignore_for_file: invalid_use_of_protected_member

import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'package:anymex/utils/oauth_helper.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'dart:math' as math;

import 'package:anymex/controllers/cacher/cold_cache.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/screens/community/community_recommendations_page.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/anime/misc/calendar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/media_syncer.dart';
import 'package:anymex/widgets/common/big_carousel_gate.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/simkl/simkl_api.dart';

enum SimklSearchCategory { anime, movie, show }

class SimklService extends GetxController
    implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: true,
        season: true,
      );
  http.Client get _client => NetworkManager.instance.compatibleClient;
  final api = SimklApi();
  RxList<Media> trendingMovies = <Media>[].obs;
  RxList<Media> trendingSeries = <Media>[].obs;
  Rx<Media> detailsData = Media(
    serviceType: ServicesType.simkl,
  ).obs;
  RxList<TrackedMedia> continueWatchingMovies = <TrackedMedia>[].obs;
  RxList<TrackedMedia> continueWatchingSeries = <TrackedMedia>[].obs;
  RxList<Media> koreanSeries = <Media>[].obs;
  RxList<Media> japaneseSeries = <Media>[].obs;
  RxList<Media> usSeries = <Media>[].obs;
  RxList<Media> ukSeries = <Media>[].obs;
  RxList<Media> canadaSeries = <Media>[].obs;
  RxList<Media> koreanMovies = <Media>[].obs;
  RxList<Media> usMovies = <Media>[].obs;
  RxList<Media> ukMovies = <Media>[].obs;
  RxList<Media> canadaMovies = <Media>[].obs;

  final communityService = Get.find<CommunityService>();

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final media = await api.fetchDetails(params);
    detailsData.value = media;
    return media;
  }

  Future<void> fetchMovies() async {
    trendingMovies.value = await api.fetchTrending(true);
  }

  Future<void> fetchSeries() async {
    trendingSeries.value = await api.fetchTrending(false);
  }

  Future<List<Media>> _fetchTvGenres(String country) async {
    return api.fetchGenres('tv', country);
  }

  Future<List<Media>> _fetchMovieGenres(String country) async {
    return api.fetchGenres('movies', country);
  }

  Future<void> fetchCountrySeries() async {
    final results = await Future.wait([
      _fetchTvGenres('kr'),
      _fetchTvGenres('jp'),
      _fetchTvGenres('us'),
      _fetchTvGenres('gb'),
      _fetchTvGenres('ca'),
    ]);
    koreanSeries.value = results[0];
    japaneseSeries.value = results[1];
    usSeries.value = results[2];
    ukSeries.value = results[3];
    canadaSeries.value = results[4];
  }

  Future<void> fetchCountryMovies() async {
    final results = await Future.wait([
      _fetchMovieGenres('kr'),
      _fetchMovieGenres('us'),
      _fetchMovieGenres('gb'),
      _fetchMovieGenres('ca'),
    ]);
    koreanMovies.value = results[0];
    usMovies.value = results[1];
    ukMovies.value = results[2];
    canadaMovies.value = results[3];
  }

  static const _homeScope = SectionScope(
    service: ServicesType.simkl,
    page: 'home',
    label: 'Home',
  );
  static const _movieScope = SectionScope(
    service: ServicesType.simkl,
    page: 'movies',
    label: 'Movies',
  );
  static const _seriesScope = SectionScope(
    service: ServicesType.simkl,
    page: 'series',
    label: 'Series',
  );

  void _registerSections() {
    final registry = SectionRegistry.to;
    final settings = Get.find<Settings>();
    registry.registerLegacyLoader(
      _homeScope,
      () => [
        for (final e in settings.homePageCardsSimkl.entries)
          (id: e.key, enabled: e.value),
      ],
    );
    registry.registerLegacyLoader(
      _movieScope,
      () => settings.carouselsFor(CarouselSection.simklMovie).toList(),
    );
    registry.registerLegacyLoader(
      _seriesScope,
      () => settings.carouselsFor(CarouselSection.simklSeries).toList(),
    );

    for (final entry in settings.homePageCardsSimkl.entries) {
      registry.register(
        scope: _homeScope,
        id: entry.key,
        title: entry.key,
        defaultEnabled: entry.value,
        builder: () => const SizedBox.shrink(),
      );
    }
    registry.register(
      scope: _homeScope,
      id: 'Movies List Button',
      title: 'Movies List Button',
      builder: () => const SizedBox.shrink(),
    );
    registry.register(
      scope: _homeScope,
      id: 'Series List Button',
      title: 'Series List Button',
      builder: () => const SizedBox.shrink(),
    );

    registry.register(
      scope: _movieScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingMovies.isNotEmpty
          ? buildBigCarousel(
              trendingMovies.take(10).toList(),
              false,
              type: CarouselType.simkl,
            )
          : null,
    );
    registry.register(
      scope: _movieScope,
      id: 'Trending Movies',
      title: 'Trending Movies',
      builder: () => ReusableCarousel(
        data: trendingMovies.take(10).toList(),
        isLoading: trendingMovies.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.trendingMovies ?? 'Trending Movies',
      ),
    );
    registry.register(
      scope: _movieScope,
      id: 'Korean Movies',
      title: 'Korean Movies',
      builder: () => ReusableCarousel(
        data: koreanMovies.toList(),
        isLoading: koreanMovies.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.koreanMovies ?? 'Korean Movies',
      ),
    );
    registry.register(
      scope: _movieScope,
      id: 'US Movies',
      title: 'US Movies',
      builder: () => ReusableCarousel(
        data: usMovies.toList(),
        isLoading: usMovies.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.usMovies ?? 'US Movies',
      ),
    );
    registry.register(
      scope: _movieScope,
      id: 'UK Movies',
      title: 'UK Movies',
      builder: () => ReusableCarousel(
        data: ukMovies.toList(),
        isLoading: ukMovies.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.ukMovies ?? 'UK Movies',
      ),
    );
    registry.register(
      scope: _movieScope,
      id: 'Canadian Movies',
      title: 'Canadian Movies',
      builder: () => ReusableCarousel(
        data: canadaMovies.toList(),
        isLoading: canadaMovies.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.canadianMovies ?? 'Canadian Movies',
      ),
    );
    registry.register(
      scope: _movieScope,
      id: 'Community Recommendations',
      title: 'Community Recommendations',
      builder: () => buildUnderratedSection(
        'Community Recommendations',
        communityService.getFilteredCommunityMovies(),
        onSeeAll: () => navigate(() => const CommunityRecommendationsPage(
              category: 'movies',
              type: ItemType.anime,
            )),
      ),
    );

    registry.register(
      scope: _seriesScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingSeries.isNotEmpty
          ? buildBigCarousel(
              trendingSeries.take(10).toList(),
              false,
              type: CarouselType.simkl,
            )
          : null,
    );
    registry.register(
      scope: _seriesScope,
      id: 'Trending Series',
      title: 'Trending Series',
      builder: () => ReusableCarousel(
        data: trendingSeries.take(10).toList(),
        isLoading: trendingSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.trendingSeries ?? 'Trending Series',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'K-Dramas',
      title: 'K-Dramas',
      builder: () => ReusableCarousel(
        data: koreanSeries.toList(),
        isLoading: koreanSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.kDramas ?? 'K-Dramas',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'J-Dramas',
      title: 'J-Dramas',
      builder: () => ReusableCarousel(
        data: japaneseSeries.toList(),
        isLoading: japaneseSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.jDramas ?? 'J-Dramas',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'US Shows',
      title: 'US Shows',
      builder: () => ReusableCarousel(
        data: usSeries.toList(),
        isLoading: usSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.usShows ?? 'US Shows',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'UK Shows',
      title: 'UK Shows',
      builder: () => ReusableCarousel(
        data: ukSeries.toList(),
        isLoading: ukSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.ukShows ?? 'UK Shows',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'Canadian Shows',
      title: 'Canadian Shows',
      builder: () => ReusableCarousel(
        data: canadaSeries.toList(),
        isLoading: canadaSeries.isEmpty && isHomeLoading.value,
        title: Get.context?.l10n.canadianShows ?? 'Canadian Shows',
      ),
    );
    registry.register(
      scope: _seriesScope,
      id: 'Community Recommendations',
      title: 'Community Recommendations',
      builder: () => buildUnderratedSection(
        'Community Recommendations',
        communityService.getFilteredCommunityShows(),
        onSeeAll: () => navigate(() => const CommunityRecommendationsPage(
              category: 'shows',
              type: ItemType.anime,
            )),
      ),
    );
  }

  @override
  void onInit() {
    super.onInit();
    _registerSections();
    _paintCached();
  }

  Future<void> _paintCached() async {
    try {
      final cached = await ColdCache.read('simkl_home');
      if (cached != null) {
        if (cached['trendingMovies'] is List) {
          trendingMovies.value = (cached['trendingMovies'] as List)
              .map((e) => Media.fromSimkl(e, true))
              .toList();
        }
        if (cached['trendingSeries'] is List) {
          trendingSeries.value = (cached['trendingSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
        if (cached['koreanMovies'] is List) {
          koreanMovies.value = (cached['koreanMovies'] as List)
              .map((e) => Media.fromSimkl(e, true))
              .toList();
        }
        if (cached['usMovies'] is List) {
          usMovies.value = (cached['usMovies'] as List)
              .map((e) => Media.fromSimkl(e, true))
              .toList();
        }
        if (cached['ukMovies'] is List) {
          ukMovies.value = (cached['ukMovies'] as List)
              .map((e) => Media.fromSimkl(e, true))
              .toList();
        }
        if (cached['canadaMovies'] is List) {
          canadaMovies.value = (cached['canadaMovies'] as List)
              .map((e) => Media.fromSimkl(e, true))
              .toList();
        }
        if (cached['koreanSeries'] is List) {
          koreanSeries.value = (cached['koreanSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
        if (cached['japaneseSeries'] is List) {
          japaneseSeries.value = (cached['japaneseSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
        if (cached['usSeries'] is List) {
          usSeries.value = (cached['usSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
        if (cached['ukSeries'] is List) {
          ukSeries.value = (cached['ukSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
        if (cached['canadaSeries'] is List) {
          canadaSeries.value = (cached['canadaSeries'] as List)
              .map((e) => Media.fromSimkl(e, false))
              .toList();
        }
      }
    } catch (e) {
      Logger.i('Error painting cached Simkl feed: $e');
    }
  }

  @override
  final RxBool isHomeLoading = false.obs;

  Future<void> fetchHomePage() async {
    isHomeLoading.value = true;
    try {
      final results = await Future.wait([
        api.fetchTrendingRaw(true),
        api.fetchTrendingRaw(false),
        api.fetchGenresRaw('movies', 'kr'),
        api.fetchGenresRaw('movies', 'us'),
        api.fetchGenresRaw('movies', 'gb'),
        api.fetchGenresRaw('movies', 'ca'),
        api.fetchGenresRaw('tv', 'kr'),
        api.fetchGenresRaw('tv', 'jp'),
        api.fetchGenresRaw('tv', 'us'),
        api.fetchGenresRaw('tv', 'gb'),
        api.fetchGenresRaw('tv', 'ca'),
      ]);

      await Future.wait([
        communityService.fetchCommunityShows(),
        communityService.fetchCommunityMovies(),
      ]);

      ColdCache.write('simkl_home', {
        'trendingMovies': results[0],
        'trendingSeries': results[1],
        'koreanMovies': results[2],
        'usMovies': results[3],
        'ukMovies': results[4],
        'canadaMovies': results[5],
        'koreanSeries': results[6],
        'japaneseSeries': results[7],
        'usSeries': results[8],
        'ukSeries': results[9],
        'canadaSeries': results[10],
      });

      trendingMovies.value = (results[0]).map((e) => Media.fromSimkl(e, true)).toList();
      trendingSeries.value = (results[1]).map((e) => Media.fromSimkl(e, false)).toList();
      koreanMovies.value = (results[2]).map((e) => Media.fromSimkl(e, true)).toList();
      usMovies.value = (results[3]).map((e) => Media.fromSimkl(e, true)).toList();
      ukMovies.value = (results[4]).map((e) => Media.fromSimkl(e, true)).toList();
      canadaMovies.value = (results[5]).map((e) => Media.fromSimkl(e, true)).toList();
      koreanSeries.value = (results[6]).map((e) => Media.fromSimkl(e, false)).toList();
      japaneseSeries.value = (results[7]).map((e) => Media.fromSimkl(e, false)).toList();
      usSeries.value = (results[8]).map((e) => Media.fromSimkl(e, false)).toList();
      ukSeries.value = (results[9]).map((e) => Media.fromSimkl(e, false)).toList();
      canadaSeries.value = (results[10]).map((e) => Media.fromSimkl(e, false)).toList();
    } catch (e) {
      Logger.i('Error fetching Simkl home page data: $e');
    } finally {
      isHomeLoading.value = false;
    }
  }

  Future<List<Media>> searchMovies(String query, {int page = 1}) async {
    return api.searchMedia('movie', query, page: page);
  }

  Future<List<Media>> searchSeries(String query, {int page = 1}) async {
    return api.searchMedia('tv', query, page: page);
  }

  Future<List<Media>> searchAnime(String query, {int page = 1}) async {
    return api.searchMedia('anime', query, page: page);
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final results = await Future.wait([
      searchMovies(params.query, page: params.page),
      searchSeries(params.query, page: params.page),
      searchAnime(params.query, page: params.page),
    ]);
    final movies = results[0];
    final series = results[1];
    final anime = results[2];

    final merged = <Media>[];
    final seen = <String>{};
    final maxLen = [
      movies.length,
      series.length,
      anime.length,
    ].reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < maxLen; i++) {
      for (final list in [anime, series, movies]) {
        if (i < list.length) {
          final m = list[i];
          final key = m.title.toLowerCase().trim();
          if (seen.contains(key)) continue;
          seen.add(key);
          merged.add(m);
        }
      }
    }
    return merged;
  }

  Future<List<Media>> searchByCategory(
    String query,
    SimklSearchCategory category, {
    int page = 1,
  }) {
    switch (category) {
      case SimklSearchCategory.anime:
        return searchAnime(query, page: page);
      case SimklSearchCategory.movie:
        return searchMovies(query, page: page);
      case SimklSearchCategory.show:
        return searchSeries(query, page: page);
    }
  }

  @override
  RxList<Widget> homeWidgets(BuildContext context) {
    final settings = Get.find<Settings>();

    return [
      if (isLoggedIn.value)
        Obx(() {
          trendingMovies.length;
          trendingSeries.length;
          animeList.length;
          mangaList.length;
          final showMovies =
              SectionRegistry.to.isEnabled(_homeScope, 'Movies List Button');
          final showSeries =
              SectionRegistry.to.isEnabled(_homeScope, 'Series List Button');
          if (!showMovies && !showSeries) return const SizedBox.shrink();
          return LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 600;
              final buttonHeight = !isDesktop ? 70.0 : 90.0;
              final itemWidth = isDesktop
                  ? math.min(300.0, (constraints.maxWidth - 40 - 15) / 2)
                  : (constraints.maxWidth - 40 - 15) / 2;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showMovies)
                    ImageButton(
                      width: itemWidth,
                      height: buttonHeight,
                      tagIcon: Icons.movie_filter_outlined,
                      subText: '${animeList.length} items',
                      buttonText: context.l10n.moviesList,
                      backgroundImage: trendingMovies
                              .firstWhere(
                                (e) => e.cover != null,
                                orElse: () => Media(
                                    cover: '', serviceType: ServicesType.simkl),
                              )
                              .cover ??
                          '',
                      borderRadius: 16.multiplyRadius(),
                      onPressed: () {
                        navigate(() => AnimeList(
                              title: context.l10n.movies,
                              data: animeList.value.removeDupes(),
                            ));
                      },
                    ),
                  if (showMovies && showSeries) const SizedBox(width: 15),
                  if (showSeries)
                    ImageButton(
                    width: itemWidth,
                    height: buttonHeight,
                    tagIcon: Icons.movie_filter_outlined,
                    subText: '${mangaList.length} items',
                    buttonText: context.l10n.seriesList,
                    borderRadius: 16.multiplyRadius(),
                    backgroundImage: trendingSeries
                            .firstWhere(
                              (e) => e.cover != null,
                              orElse: () => Media(
                                  cover: '', serviceType: ServicesType.simkl),
                            )
                            .cover ??
                        '',
                    onPressed: () {
                      navigate(() => AnimeList(
                            title: context.l10n.shows,
                            data: mangaList.value.removeDupes(),
                          ));
                    },
                  ),
                ],
              );
            },
          );
        }),
      const SizedBox(height: 15),
      Obx(() {
        trendingMovies.length;
        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth > 600;
            final buttonHeight = !isDesktop ? 70.0 : 90.0;
            final buttonWidth =
                isDesktop ? 300.0 : math.max(120.0, constraints.maxWidth - 40);
            return Center(
              child: ImageButton(
                width: buttonWidth,
                height: buttonHeight,
                buttonText: context.l10n.calendarUpper,
                borderRadius: 16.multiplyRadius(),
                backgroundImage: trendingMovies.isNotEmpty
                    ? trendingMovies[0].cover ?? ''
                    : '',
                onPressed: () {
                  navigate(() => const Calendar());
                },
                imageProportion: 0.5,
              ),
            );
          },
        );
      }),
      const SizedBox(height: 25),
      if (isLoggedIn.value)
        Obx(() {
          final acceptedLists = SectionRegistry.to
              .entriesFor(_homeScope)
              .where(
                  (entry) => entry.enabled && isFilterableListLabel(entry.id))
              .map<String>((entry) => entry.id)
              .toList();
          if (acceptedLists.isEmpty) return const SizedBox.shrink();
          mangaList.length;
          animeList.length;
          final loading = isUserListsLoading.value;
          return Column(
            children: acceptedLists.map((e) {
              final isShowsList = e.contains("Shows") || e.contains("Series");
              final sourceList = isShowsList ? mangaList : animeList;
              final filtered = filterListByLabel(sourceList, e);
              return ReusableCarousel(
                data: filtered,
                title: e,
                variant: DataVariant.anilist,
                isLoading: filtered.isEmpty && loading,
                type: ItemType.anime,
              );
            }).toList(),
          );
        }),
      Obx(() => settings.isCarouselEnabled(
              CarouselSection.simklMovie, 'Trending Movies')
          ? ReusableCarousel(
              data: trendingMovies.value
                  .sublist(0, math.min(10, trendingMovies.length)),
              isLoading: trendingMovies.isEmpty && isHomeLoading.value,
              title: context.l10n.trendingMovies)
          : const SizedBox.shrink()),
      Obx(() => settings.isCarouselEnabled(
              CarouselSection.simklSeries, 'Trending Series')
          ? ReusableCarousel(
              data: trendingSeries.value
                  .sublist(0, math.min(10, trendingSeries.length)),
              isLoading: trendingSeries.isEmpty && isHomeLoading.value,
              title: context.l10n.trendingSeries)
          : const SizedBox.shrink()),
    ].obs;
  }

  @override
  RxList<Widget> animeWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_movieScope))),
    ].obs;
  }

  @override
  RxList<Widget> mangaWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_seriesScope))),
    ].obs;
  }

  @override
  RxList<Widget> novelWidgets(BuildContext context) {
    return RxList.empty();
  }

  @override
  bool get isDataLoaded =>
      trendingMovies.isNotEmpty || trendingSeries.isNotEmpty;

  @override
  void clearState() {
    trendingMovies.clear();
    trendingSeries.clear();
    koreanSeries.clear();
    japaneseSeries.clear();
    usSeries.clear();
    ukSeries.clear();
    canadaSeries.clear();
    koreanMovies.clear();
    usMovies.clear();
    ukMovies.clear();
    canadaMovies.clear();
    continueWatchingMovies.clear();
    continueWatchingSeries.clear();
  }

  @override
  RxBool isLoggedIn = false.obs;

  @override
  Rx<Profile> profileData = Profile().obs;

  Future<Map<int, int>> getEpisodesBySeason(String listId) async {
    final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
    if (apiKey == null) return {};

    final isMovie = listId.split('*').last.toUpperCase() == 'MOVIE';
    if (isMovie) return {1: 1};

    final id = listId.split('*').first;
    final isAnime = listId.split('*').last.toUpperCase() == 'ANIME';

    Future<Map<int, int>> fetchFrom(String endpointType) async {
      final url = Uri.parse(
          'https://api.simkl.com/$endpointType/episodes/$id?client_id=$apiKey');
      try {
        final response =
            await _client.get(url, headers: {'Content-Type': 'application/json'});
        if (response.statusCode == 200) {
          final dynamic decoded = json.decode(response.body);
          if (decoded is! List || decoded.isEmpty) return {};
          final seasons = <int, int>{};
          for (final ep in decoded) {
            final isSpecial = ep['type'] == 'special';
            int? s;
            final directSeason = ep['season'];
            if (directSeason != null) {
              s = directSeason is int
                  ? directSeason
                  : int.tryParse(directSeason.toString());
            } else if (ep['tvdb'] is Map && ep['tvdb']['season'] != null) {
              final tvdbSeason = ep['tvdb']['season'];
              s = tvdbSeason is int
                  ? tvdbSeason
                  : int.tryParse(tvdbSeason.toString());
            }
            final finalSeason = (isSpecial || s == null || s <= 0) ? 0 : s;
            seasons[finalSeason] = (seasons[finalSeason] ?? 0) + 1;
          }
          Logger.i('[Simkl/$endpointType] Season map for $id: $seasons');
          return seasons;
        }
        Logger.i(
            '[Simkl/$endpointType] HTTP ${response.statusCode} for id=$id');
      } catch (e) {
        Logger.i('[Simkl/$endpointType] Error for $id: $e');
      }
      return {};
    }

    final endpoint = isAnime ? 'anime' : 'tv';
    final fallbackEndpoint = isAnime ? 'tv' : 'anime';

    var seasons = await fetchFrom(endpoint);
    if (seasons.isEmpty) {
      seasons = await fetchFrom(fallbackEndpoint);
    }

    return seasons;
  }

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) async {
    if (!isLoggedIn.value) {
      return;
    }
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    final String listId = params.listId;
    final double? score = params.score;
    final String? status = params.status;
    final int? progress = params.progress;
    final int? season = params.season;
    try {
      final isMovie = listId.split('*').last == 'MOVIE';
      final id = listId.split('*').first;

      final token = AuthKeys.simklAuthToken.get<String?>();
      final apiKey = dotenv.env['SIMKL_CLIENT_ID'];

      if (token == null || apiKey == null) {
        Logger.i('Authentication token or API key missing');
        return;
      }

      final url = Uri.parse('https://api.simkl.com/sync/add-to-list');

      if (status != null) {
        String newStatus = isMovie
            ? Simkl.alToSimklMovie(status)
            : Simkl.alToSimklShow(status);

        final body = isMovie
            ? {
                'movies': [
                  {
                    'to': newStatus,
                    'ids': {'simkl': id},
                  }
                ]
              }
            : {
                'shows': [
                  {
                    'to': newStatus,
                    'ids': {'simkl': id},
                  }
                ]
              };

        final response = await _client.post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
            'simkl-api-key': apiKey,
          },
          body: jsonEncode(body),
        );
            if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(
              'Simkl add-to-list failed (${response.statusCode})');
        }
      }

      if (progress != null && progress > 0 && status != 'PLANNING') {
        final historyUrl = Uri.parse('https://api.simkl.com/sync/history');
        final effectiveSeason = (season != null && season > 0) ? season : 1;
        final historyBody = isMovie
            ? null
            : {
                'shows': [
                  {
                    'ids': {'simkl': id},
                    'seasons': [
                      {
                        'number': effectiveSeason,
                        'episodes': [
                          for (int i = 1; i <= progress; i++) {'number': i}
                        ]
                      }
                    ]
                  }
                ]
              };

        if (historyBody != null) {
          final historyResponse = await _client.post(historyUrl,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
                'simkl-api-key': apiKey,
              },
              body: jsonEncode(historyBody));
          if (historyResponse.statusCode < 200 ||
              historyResponse.statusCode >= 300) {
            throw Exception(
                'Simkl history update failed (${historyResponse.statusCode})');
          }
        }
      }

      if (score != null && score > 0) {
        final ratingsUrl = Uri.parse('https://api.simkl.com/sync/ratings');
        final rating = (score / 10.0).round().clamp(1, 10);
        final ratingsBody = isMovie
            ? {
                'movies': [
                  {
                    'rating': rating,
                    'ids': {'simkl': id},
                  }
                ]
              }
            : {
                'shows': [
                  {
                    'rating': rating,
                    'ids': {'simkl': id},
                  }
                ]
              };
        final ratingsResponse = await _client.post(
          ratingsUrl,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
            'simkl-api-key': apiKey,
          },
          body: jsonEncode(ratingsBody),
        );
        if (ratingsResponse.statusCode < 200 ||
            ratingsResponse.statusCode >= 300) {
          throw Exception(
              'Simkl rating update failed (${ratingsResponse.statusCode})');
        }
      }

      if (progress != null) {
        currentMedia.value.episodeCount = progress.toString();
      }
      isMovie ? fetchUserMovieList() : fetchUserSeriesList();
    } catch (e, stack) {
      Logger.i('Exception: $e\n$stack');
      rethrow;
    }
  }

  /// Syncs anime progress to Simkl using an external ID (e.g. AniList ID or MAL ID).
  /// Resolves the external ID to Simkl ID via `MediaSyncer.getSimklIdFromExternal`.
  Future<void> updateListEntryFromExternalId({
    String? anilistId,
    String? malId,
    double? score,
    String? status,
    int? progress,
    int? season,
    bool isAnime = true,
  }) async {
    if (!isLoggedIn.value) {
      return;
    }
    try {
      final simklId = await MediaSyncer.getSimklIdFromExternal(
        anilistId: anilistId,
        malId: malId,
      );

      if (simklId != null) {
        await updateListEntry(UpdateListEntryParams(
          listId: simklId,
          score: score,
          status: status,
          progress: progress,
          season: season,
          isAnime: isAnime,
        ));
      } else if (anilistId != null || malId != null) {
        // Fallback: If redirect resolution yielded no ID, update via external IDs directly in Simkl sync API
        final token = AuthKeys.simklAuthToken.get<String?>();
        final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
        if (token == null || apiKey == null) return;

        final ids = <String, dynamic>{
          if (anilistId != null)
            'anilist': int.tryParse(anilistId) ?? anilistId,
          if (malId != null) 'mal': int.tryParse(malId) ?? malId,
        };

        if (status != null) {
          final url = Uri.parse('https://api.simkl.com/sync/add-to-list');
          final newStatus = Simkl.alToSimklShow(status);
          final body = {
            'shows': [
              {
                'to': newStatus,
                'ids': ids,
              }
            ]
          };
          final response = await _client.post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'simkl-api-key': apiKey,
            },
            body: jsonEncode(body),
          );
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw Exception(
                'Simkl add-to-list failed (${response.statusCode})');
          }
        }

        if (progress != null && progress > 0 && status != 'PLANNING') {
          final historyUrl = Uri.parse('https://api.simkl.com/sync/history');
          final effectiveSeason = (season != null && season > 0) ? season : 1;
          final historyBody = {
            'shows': [
              {
                'ids': ids,
                'seasons': [
                  {
                    'number': effectiveSeason,
                    'episodes': [
                      for (int i = 1; i <= progress; i++) {'number': i}
                    ]
                  }
                ]
              }
            ]
          };
          final historyResponse = await _client.post(
            historyUrl,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'simkl-api-key': apiKey,
            },
            body: jsonEncode(historyBody),
          );
          if (historyResponse.statusCode < 200 ||
              historyResponse.statusCode >= 300) {
            throw Exception(
                'Simkl history update failed (${historyResponse.statusCode})');
          }
        }

        if (score != null && score > 0) {
          final ratingsUrl = Uri.parse('https://api.simkl.com/sync/ratings');
          final rating = (score / 10.0).round().clamp(1, 10);
          final ratingsBody = {
            'shows': [
              {
                'rating': rating,
                'ids': ids,
              }
            ]
          };
          final ratingsResponse = await _client.post(
            ratingsUrl,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'simkl-api-key': apiKey,
            },
            body: jsonEncode(ratingsBody),
          );
          if (ratingsResponse.statusCode < 200 ||
              ratingsResponse.statusCode >= 300) {
            throw Exception(
                'Simkl rating update failed (${ratingsResponse.statusCode})');
          }
        }
        fetchUserSeriesList();
      }
    } catch (e, stack) {
      Logger.i('Exception in updateListEntryFromExternalId: $e\n$stack');
      rethrow;
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    final isMovie = listId.split('*').last == 'MOVIE';
    final id = listId.split('*').first;
    final token = AuthKeys.simklAuthToken.get<String?>();
    final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
    final url = Uri.parse('https://api.simkl.com/sync/history/remove');
    final response = await _client.post(url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
          'simkl-api-key': apiKey!
        },
        body: json.encode(isMovie
            ? {
                'movies': [
                  {
                    'ids': {'simkl': id}
                  }
                ]
              }
            : {
                'shows': [
                  {
                    'ids': {'simkl': id}
                  }
                ]
              }));

    snackBar(Get.context!.l10n.deletedSuccessfully((isMovie ? "Movie" : "Series").toString()));
    currentMedia.value = TrackedMedia();
    fetchUserMovieList();
    fetchUserSeriesList();
  }

  @override
  RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  @override
  Rx<TrackedMedia> currentMedia = TrackedMedia().obs;

  @override
  void setCurrentMedia(String id, {bool isManga = false}) {
    final isMovie = id.split('*').last == "MOVIE";
    if (!isMovie) {
      currentMedia.value =
          mangaList.firstWhere((e) => e.id == id, orElse: () => TrackedMedia());
    } else {
      currentMedia.value = animeList.firstWhere((e) {
        return e.id == id;
      }, orElse: () => TrackedMedia());
    }
  }

  // Series
  @override
  RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;

  @override
  Future<void> login(BuildContext context) async {
    final selectedMethod = await showLoginMethodSheet(
      context: context,
      title: context.l10n.loginToSimkl,
      serviceName: 'Simkl',
      showTokenOption: true,
    );

    if (selectedMethod == null || !context.mounted) return;
    final forceWebAuth = selectedMethod == 'browser_external';
    final useWebRedirect = selectedMethod == 'token';
    final activeRedirectUri =
        useWebRedirect ? OauthHelper.webRedirectUri : 'anymex://callback';

    final clientId = dotenv.env['SIMKL_CLIENT_ID'];

    final url =
        'https://simkl.com/oauth/authorize?response_type=code&client_id=$clientId&redirect_uri=$activeRedirectUri';
    try {
      if (useWebRedirect) {
        final code = await OauthHelper.promptForAuthCode(
          context: context,
          url: url,
          serviceName: 'Simkl',
        );
        if (code != null && code.isNotEmpty) {
          await _exchangeCodeForToken(code, redirectUri: activeRedirectUri);
        }
        return;
      }

      final result = await OauthHelper.authenticate(
        context: context,
        url: url,
        callbackUrlScheme: 'anymex',
        forceWebAuth: forceWebAuth,
      );

      if (result != null) {
        final code = Uri.parse(result).queryParameters['code'];
        if (code != null) {
          await _exchangeCodeForToken(code);
        }
      }
    } catch (e) {
      Logger.i(e.toString());
    }
  }

  Future<void> loginWithWebView(BuildContext context) async {
    final clientId = dotenv.env['SIMKL_CLIENT_ID'];

    final url =
        'https://simkl.com/oauth/authorize?response_type=code&client_id=$clientId&redirect_uri=anymex://callback';
    try {
      final result = await OauthHelper.authenticate(
        context: context,
        url: url,
        callbackUrlScheme: 'anymex',
        forceWebAuth: false,
      );

      if (result != null) {
        final code = Uri.parse(result).queryParameters['code'];
        if (code != null) {
          await _exchangeCodeForToken(code);
        }
      }
    } catch (e) {
      Logger.i(e.toString());
    }
  }

  Future<void> _exchangeCodeForToken(
    String code, {
    String redirectUri = 'anymex://callback',
  }) async {
    final clientId = dotenv.env['SIMKL_CLIENT_ID'];
    final clientSecret = dotenv.env['SIMKL_CLIENT_SECRET'];

    final url = Uri.parse('https://api.simkl.com/oauth/token');
    final req = await _client.post(
      url,
      headers: {
        'Content-Type': 'application/json',
      },
      body: json.encode({
        "code": code,
        "client_id": clientId,
        "client_secret": clientSecret,
        "redirect_uri": redirectUri,
        "grant_type": "authorization_code"
      }),
    );

    if (req.statusCode == 200) {
      final data = json.decode(req.body);
      final token = data['access_token'];
      AuthKeys.simklAuthToken.set(token);
      isLoggedIn.value = true;
      await fetchUserInfo();
      snackBar(Get.context!.l10n.simklLoginedSuccessfully);
    } else {
      Logger.i('${req.statusCode}: ${req.body}');
      snackBar(Get.context!.l10n.yepFailed);
    }
  }

  Future<void> fetchUserInfo() async {
    final token = AuthKeys.simklAuthToken.get<String?>();
    final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
    final url = Uri.parse('https://api.simkl.com/users/settings');
    final response = await _client.post(url, headers: {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
      'simkl-api-key': apiKey!
    });
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final req = await _client.post(
          Uri.parse(
              'https://api.simkl.com/users/${data['account']['id']}/stats'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
            'simkl-api-key': apiKey
          });
      final stats = jsonDecode(req.body);
      final accountId = data['account']['id']?.toString() ?? 'Guest';
      final moviesCompleted = (stats['movies']?['completed']?['count'] as num?)?.toInt() ?? 0;
      final tvCompleted = (stats['tv']?['completed']?['count'] as num?)?.toInt() ?? 0;
      final animeCompleted = (stats['anime']?['completed']?['count'] as num?)?.toInt() ?? 0;
      final totalMins = ((stats['total_mins'] as num?)?.toInt() ?? 0);
      final totalEps = ((stats['tv']?['completed']?['watched_episodes_count'] as num?)?.toInt() ?? 0) +
          ((stats['anime']?['completed']?['watched_episodes_count'] as num?)?.toInt() ?? 0);
      isLoggedIn.value = true;
      profileData.value = Profile(
          id: accountId,
          name: data['user']['name'] ?? 'Guest',
          avatar: data['user']['avatar'],
          cover: accountId != 'Guest'
              ? 'https://api.simkl.com/users/recently-watched-background/$accountId'
              : null,
          about: data['user']?['bio']?.toString(),
          stats: ProfileStatistics(
              animeStats: AnimeStats(
                animeCount: (moviesCompleted + tvCompleted + animeCompleted).toString(),
                episodesWatched: totalEps > 0 ? totalEps.toString() : null,
                minutesWatched: totalMins > 0 ? totalMins.toString() : null,
              ),
              mangaStats: MangaStats(
                  mangaCount:
                      stats['tv']?['completed']?['count']?.toString())));
      fetchUserMovieList();
      fetchUserSeriesList();
    } else {
      snackBar(Get.context!.l10n.userInfoFetchingFailed);
    }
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

  Future<void> fetchUserMovieList() async {
    _beginUserListsLoad();
    try {
      final token = AuthKeys.simklAuthToken.get<String?>();
      final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
      final url = Uri.parse('https://api.simkl.com/sync/all-items/movies');
      final response = await _client.get(url, headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'simkl-api-key': apiKey!
      });
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        animeList.value = (data['movies'] as List<dynamic>)
            .map((e) => TrackedMedia.fromSimklMovie(e))
            .toList();
        continueWatchingMovies.value = animeList.value
            .where((e) => e.watchingStatus != "COMPLETED")
            .toList();
      }
    } finally {
      _endUserListsLoad();
    }
  }

  Future<void> fetchUserSeriesList() async {
    _beginUserListsLoad();
    try {
      final token = AuthKeys.simklAuthToken.get<String?>();
      final apiKey = dotenv.env['SIMKL_CLIENT_ID'];
      final url = Uri.parse('https://api.simkl.com/sync/all-items/shows');
      final response = await _client.get(url, headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'simkl-api-key': apiKey!
      });
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        mangaList.value = (data['shows'] as List<dynamic>)
            .map((e) => TrackedMedia.fromSimklShow(e))
            .toList();
        continueWatchingSeries.value =
            mangaList.where((e) => e.watchingStatus == "CURRENT").toList();
      }
    } finally {
      _endUserListsLoad();
    }
  }

  @override
  Future<void> logout() async {
    AuthKeys.simklAuthToken.delete();
    isLoggedIn.value = false;
    profileData.value = Profile();
  }

  @override
  Future<void> autoLogin() async {
    final token = AuthKeys.simklAuthToken.get<String?>();
    if (token != null) {
      await fetchUserInfo();
    }
  }

  @override
  Future<void> refresh() async =>
      Future.wait([fetchUserMovieList(), fetchUserSeriesList()]);
}
