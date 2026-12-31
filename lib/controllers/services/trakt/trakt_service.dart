import 'dart:math' as math;

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/trakt/trakt_api.dart';
import 'package:anymex/controllers/services/trakt/trakt_auth.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/profile_stats_builder.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class TraktService extends GetxController
    implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: false,
        score: false,
        statuses: ['PLANNING', 'COMPLETED'],
      );
  final auth = TraktAuth();
  late final TraktApi api = TraktApi(auth);

  @override
  final RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  @override
  final RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;

  @override
  final Rx<TrackedMedia> currentMedia =
      TrackedMedia(servicesType: ServicesType.trakt).obs;

  @override
  final RxBool isLoggedIn = false.obs;

  @override
  final Rx<Profile> profileData = Profile().obs;

  final RxList<Media> trendingMovies = <Media>[].obs;
  final RxList<Media> popularMovies = <Media>[].obs;
  final RxList<Media> trendingShows = <Media>[].obs;
  final RxList<Media> popularShows = <Media>[].obs;

  bool _loaded = false;
  bool _fetching = false;

  @override
  bool get isDataLoaded => _loaded;

  static const _homeScope = SectionScope(
    service: ServicesType.trakt,
    page: 'home',
    label: 'Home',
  );
  static const _moviesScope = SectionScope(
    service: ServicesType.trakt,
    page: 'movies',
    label: 'Movies',
  );
  static const _seriesScope = SectionScope(
    service: ServicesType.trakt,
    page: 'series',
    label: 'Series',
  );

  @override
  void onInit() {
    super.onInit();
    _registerSections();
    autoLogin();
  }

  final RxBool isHomeLoading = false.obs;

  Widget _buildMediaSection(String title, RxList<Media> list) {
    return Obx(() {
      return buildSection(
        title,
        list,
        variant: DataVariant.regular,
        isLoading: list.isEmpty && isHomeLoading.value,
      );
    });
  }

  Widget _buildWatchlistSection({required bool isMovie}) {
    return Obx(() {
      if (!isLoggedIn.value) return const SizedBox.shrink();
      final source = isMovie ? animeList : mangaList;
      if (source.isEmpty) return const SizedBox.shrink();
      return ReusableCarousel(
        data: source.toList(),
        title: isMovie ? 'Your Movies' : 'Your Shows',
        variant: DataVariant.anilist,
      );
    });
  }

  void _registerSections() {
    final registry = SectionRegistry.to;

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
      scope: _homeScope,
      id: 'Your Movies',
      title: 'Your Movies',
      builder: () => _buildWatchlistSection(isMovie: true),
    );
    registry.register(
      scope: _homeScope,
      id: 'Your Shows',
      title: 'Your Shows',
      builder: () => _buildWatchlistSection(isMovie: false),
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Movies',
      title: 'Trending Movies',
      builder: () => _buildMediaSection('Trending Movies', trendingMovies),
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Shows',
      title: 'Trending Shows',
      builder: () => _buildMediaSection('Trending Shows', trendingShows),
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Movies',
      title: 'Popular Movies',
      builder: () => _buildMediaSection('Popular Movies', popularMovies),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Shows',
      title: 'Popular Shows',
      builder: () => _buildMediaSection('Popular Shows', popularShows),
      defaultEnabled: false,
    );

    registry.register(
      scope: _moviesScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingMovies.isNotEmpty
          ? buildBigCarousel(trendingMovies.take(10).toList(), false)
          : null,
    );
    registry.register(
      scope: _moviesScope,
      id: 'Trending Movies',
      title: 'Trending Movies',
      builder: () => _buildMediaSection('Trending Movies', trendingMovies),
    );
    registry.register(
      scope: _moviesScope,
      id: 'Popular Movies',
      title: 'Popular Movies',
      builder: () => _buildMediaSection('Popular Movies', popularMovies),
    );

    registry.register(
      scope: _seriesScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingShows.isNotEmpty
          ? buildBigCarousel(trendingShows.take(10).toList(), false)
          : null,
    );
    registry.register(
      scope: _seriesScope,
      id: 'Trending Shows',
      title: 'Trending Shows',
      builder: () => _buildMediaSection('Trending Shows', trendingShows),
    );
    registry.register(
      scope: _seriesScope,
      id: 'Popular Shows',
      title: 'Popular Shows',
      builder: () => _buildMediaSection('Popular Shows', popularShows),
    );
  }

  @override
  RxList<Widget> homeWidgets(BuildContext context) {
    return [
      Obx(() {
        if (!isLoggedIn.value) return const SizedBox.shrink();
        trendingMovies.length;
        trendingShows.length;
        animeList.length;
        mangaList.length;
        final showMovies =
            SectionRegistry.to.isEnabled(_homeScope, 'Movies List Button');
        final showSeries =
            SectionRegistry.to.isEnabled(_homeScope, 'Series List Button');
        if (!showMovies && !showSeries) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 15),
          child: LayoutBuilder(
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
                              .firstWhereOrNull(
                                  (e) => e.cover != null && e.cover!.isNotEmpty)
                              ?.cover ??
                          '',
                      borderRadius: 16.multiplyRadius(),
                      onPressed: () {
                        navigate(() => AnimeList(
                              title: context.l10n.movies,
                              data: animeList.toList(),
                            ));
                      },
                    ),
                  if (showMovies && showSeries) const SizedBox(width: 15),
                  if (showSeries)
                    ImageButton(
                    width: itemWidth,
                    height: buttonHeight,
                    tagIcon: Icons.tv_outlined,
                    subText: '${mangaList.length} items',
                    buttonText: context.l10n.seriesList,
                    backgroundImage: trendingShows
                            .firstWhereOrNull(
                                (e) => e.cover != null && e.cover!.isNotEmpty)
                            ?.cover ??
                        '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () {
                      navigate(() => AnimeList(
                            title: context.l10n.shows,
                            data: mangaList.toList(),
                          ));
                    },
                  ),
                ],
              );
            },
          ),
        );
      }),
      Obx(() => Column(children: SectionRegistry.to.buildScope(_homeScope))),
    ].obs;
  }

  @override
  RxList<Widget> animeWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_moviesScope))),
    ].obs;
  }

  @override
  RxList<Widget> mangaWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_seriesScope))),
    ].obs;
  }

  @override
  RxList<Widget> novelWidgets(BuildContext context) => <Widget>[].obs;

  @override
  Future<void> fetchHomePage() async {
    if (_fetching) return;
    _fetching = true;
    isHomeLoading.value = true;
    try {
      final results = await Future.wait([
        api.fetchList('/movies/trending', isMovie: true, limit: 18),
        api.fetchList('/movies/popular', isMovie: true, limit: 18),
        api.fetchList('/shows/trending', isMovie: false, limit: 18),
        api.fetchList('/shows/popular', isMovie: false, limit: 18),
      ]);
      trendingMovies.assignAll(results[0]);
      popularMovies.assignAll(results[1]);
      trendingShows.assignAll(results[2]);
      popularShows.assignAll(results[3]);
      _loaded = true;
    } catch (_) {
      errorSnackBar('Failed to load Trakt feed');
    } finally {
      _fetching = false;
      isHomeLoading.value = false;
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final movie = await api.fetchDetails(params.id, isMovie: true);
    if (movie != null) return movie;
    final show = await api.fetchDetails(params.id, isMovie: false);
    if (show != null) return show;
    throw Exception('Failed to load Trakt details');
  }

  @override
  Future<List<Media>> search(SearchParams params) {
    return api.search(params.query, page: params.page, limit: 20);
  }

  @override
  void clearState() {
    trendingMovies.clear();
    popularMovies.clear();
    trendingShows.clear();
    popularShows.clear();
    api.clearCache();
    _loaded = false;
  }

  @override
  Future<void> autoLogin() async {
    if (!auth.hasToken) {
      isLoggedIn.value = false;
      return;
    }
    final profile = await api.fetchMyProfile();
    if (profile != null) {
      profileData.value = profile;
      isLoggedIn.value = true;
      await _fetchUserLibraries();
    } else {
      isLoggedIn.value = false;
    }
  }

  @override
  Future<void> login(BuildContext context) async {
    final ok = await auth.login(context);
    if (!ok) {
      errorSnackBar('Trakt login failed or was cancelled');
      return;
    }
    if (context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: AnymeXProgressIndicator()),
        ),
      );
    }
    try {
      await autoLogin();
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
    if (isLoggedIn.value) {
      snackBar('Logged in to Trakt');
    }
  }

  @override
  Future<void> logout() async {
    await auth.revokeAndClear();
    isLoggedIn.value = false;
    profileData.value = Profile();
    animeList.clear();
    mangaList.clear();
    currentMedia.value = TrackedMedia(servicesType: ServicesType.trakt);
    snackBar('Logged out of Trakt');
  }

  @override
  Future<void> refresh() async {
    api.clearCache();
    await fetchHomePage();
    if (isLoggedIn.value) {
      final profile = await api.fetchMyProfile();
      if (profile != null) profileData.value = profile;
      await _fetchUserLibraries();
    }
  }

  Future<void> _fetchUserLibraries() async {
    final name = profileData.value.name;
    final avatar = profileData.value.avatar;
    final results = await Future.wait([
      api.fetchWatchlist(isMovie: true, userName: name, userAvatar: avatar),
      api.fetchWatched(isMovie: true, userName: name, userAvatar: avatar),
      api.fetchWatchlist(isMovie: false, userName: name, userAvatar: avatar),
      api.fetchWatched(isMovie: false, userName: name, userAvatar: avatar),
    ]);
    final movieMap = <String, TrackedMedia>{};
    for (final item in [...results[0], ...results[1]]) {
      if (item.id != null) movieMap[item.id!] = item;
    }
    final showMap = <String, TrackedMedia>{};
    for (final item in [...results[2], ...results[3]]) {
      if (item.id != null) showMap[item.id!] = item;
    }
    animeList.assignAll(movieMap.values.toList());
    mangaList.assignAll(showMap.values.toList());
    final current = profileData.value;
    final statsJson = await api.fetchUserStats('me');
    final moviesWatched = (statsJson?['movies']?['watched'] as num?)?.toInt();
    final showsWatched = (statsJson?['shows']?['watched'] as num?)?.toInt();
    final epsWatched = (statsJson?['episodes']?['watched'] as num?)?.toInt();
    final minutesWatched =
        ((statsJson?['movies']?['minutes'] as num?)?.toInt() ?? 0) +
            ((statsJson?['episodes']?['minutes'] as num?)?.toInt() ?? 0);
    final baseAnime = (moviesWatched != null || showsWatched != null || epsWatched != null)
        ? AnimeStats(
            animeCount: ((moviesWatched ?? 0) + (showsWatched ?? 0)).toString(),
            episodesWatched: epsWatched?.toString(),
            minutesWatched: minutesWatched > 0 ? minutesWatched.toString() : null,
          )
        : current.stats?.animeStats;
    profileData.value = Profile(
      id: current.id,
      name: current.name,
      userName: current.userName,
      avatar: current.avatar,
      cover: current.cover,
      about: current.about,
      stats: ProfileStatsBuilder.fromLists(
        animeList: [...movieMap.values, ...showMap.values],
        baseAnime: baseAnime,
        baseManga: current.stats?.mangaStats,
      ),
    );
  }

  @override
  void setCurrentMedia(String id, {bool isManga = false}) {
    final list = isManga ? mangaList : animeList;
    final found = list.firstWhereOrNull((e) => e.id == id);
    if (found != null) {
      currentMedia.value = found;
    } else {
      currentMedia.value = TrackedMedia(
        id: id,
        servicesType: ServicesType.trakt,
        type: isManga ? 'SERIES' : 'MOVIE',
      );
    }
  }

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) async {
    if (!isLoggedIn.value) return;
    final isMovie = params.isAnime;
    final isCompleted = (params.status ?? '').toUpperCase() == 'COMPLETED';
    final ok = isCompleted
        ? await api.syncHistory(traktId: params.listId, isMovie: isMovie, add: true)
        : await api.syncWatchlist(traktId: params.listId, isMovie: isMovie, add: true);
    if (ok) {
      await _fetchUserLibraries();
      setCurrentMedia(params.listId, isManga: !isMovie);
    } else {
      errorSnackBar('Failed to update Trakt entry');
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    if (!isLoggedIn.value) return;
    final ok = await api.syncWatchlist(
      traktId: listId,
      isMovie: isAnime,
      add: false,
    );
    if (ok) {
      final list = isAnime ? animeList : mangaList;
      list.removeWhere((e) => e.id == listId);
      if (currentMedia.value.id == listId) {
        currentMedia.value = TrackedMedia(
          id: listId,
          servicesType: ServicesType.trakt,
        );
      }
      snackBar('Removed from Trakt watchlist');
    } else {
      errorSnackBar('Failed to remove Trakt entry');
    }
  }
}
