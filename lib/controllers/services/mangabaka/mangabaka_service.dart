import 'dart:math' as math;

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_api.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_auth.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/profile_stats_builder.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/library/online/manga_list.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class MangaBakaService extends GetxController
    implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: true,
        isPrivate: true,
      );
  final auth = MangaBakaAuth();
  late final MangaBakaApi api = MangaBakaApi(auth);

  static const List<String> _mangaTypes = [
    'manga',
    'manhwa',
    'manhua',
    'oel',
  ];

  @override
  final RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  @override
  final RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;

  @override
  final Rx<TrackedMedia> currentMedia =
      TrackedMedia(servicesType: ServicesType.mangabaka).obs;

  @override
  final RxBool isLoggedIn = false.obs;

  @override
  final Rx<Profile> profileData = Profile().obs;

  final RxList<Media> trendingManga = <Media>[].obs;
  final RxList<Media> popularManga = <Media>[].obs;
  final RxList<Media> topRatedManga = <Media>[].obs;
  final RxList<Media> trendingNovels = <Media>[].obs;
  final RxList<Media> popularNovels = <Media>[].obs;
  final RxList<Media> topRatedNovels = <Media>[].obs;
  final RxList<Map<String, String>> genres = <Map<String, String>>[].obs;

  bool _loaded = false;
  bool _fetching = false;

  @override
  bool get isDataLoaded => _loaded;

  static const _homeScope = SectionScope(
    service: ServicesType.mangabaka,
    page: 'home',
    label: 'Home',
  );
  static const _mangaScope = SectionScope(
    service: ServicesType.mangabaka,
    page: 'manga',
    label: 'Manga',
  );
  static const _novelScope = SectionScope(
    service: ServicesType.mangabaka,
    page: 'novel',
    label: 'Novel',
  );

  void _registerSections() {
    final registry = SectionRegistry.to;

    registry.register(
      scope: _homeScope,
      id: 'List Buttons',
      title: 'List Buttons',
      builder: () => const SizedBox.shrink(),
    );
    registry.register(
      scope: _homeScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueReadingSection(),
    );
    registry.register(
      scope: _homeScope,
      id: 'Continue Reading (Novel)',
      title: 'Continue Reading (Novel)',
      builder: () => _buildContinueReadingSection(filterType: 'NOVEL'),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () => _buildMediaSection('Trending Manga', trendingManga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => _buildMediaSection('Popular Manga', popularManga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Novels',
      title: 'Trending Novels',
      builder: () => _buildMediaSection(
        'Trending Novels',
        trendingNovels,
        type: ItemType.novel,
      ),
    );
    registry.register(
      scope: _homeScope,
      id: 'Top Rated Manga',
      title: 'Top Rated Manga',
      builder: () => _buildMediaSection('Top Rated Manga', topRatedManga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Novels',
      title: 'Popular Novels',
      builder: () => _buildMediaSection(
        'Popular Novels',
        popularNovels,
        type: ItemType.novel,
      ),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Top Rated Novels',
      title: 'Top Rated Novels',
      builder: () => _buildMediaSection(
        'Top Rated Novels',
        topRatedNovels,
        type: ItemType.novel,
      ),
      defaultEnabled: false,
    );

    registry.register(
      scope: _mangaScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingManga.isNotEmpty
          ? buildBigCarousel(trendingManga, true)
          : null,
    );
    registry.register(
      scope: _mangaScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueReadingSection(filterType: 'MANGA'),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () => _buildMediaSection('Trending Manga', trendingManga),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => _buildMediaSection('Popular Manga', popularManga),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Top Rated Manga',
      title: 'Top Rated Manga',
      builder: () => _buildMediaSection('Top Rated Manga', topRatedManga),
    );

    registry.register(
      scope: _novelScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingNovels.isNotEmpty
          ? buildBigCarousel(trendingNovels, true)
          : null,
    );
    registry.register(
      scope: _novelScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueReadingSection(filterType: 'NOVEL'),
    );
    registry.register(
      scope: _novelScope,
      id: 'Trending Novels',
      title: 'Trending Novels',
      builder: () => _buildMediaSection(
        'Trending Novels',
        trendingNovels,
        type: ItemType.novel,
      ),
    );
    registry.register(
      scope: _novelScope,
      id: 'Popular Novels',
      title: 'Popular Novels',
      builder: () => _buildMediaSection(
        'Popular Novels',
        popularNovels,
        type: ItemType.novel,
      ),
    );
    registry.register(
      scope: _novelScope,
      id: 'Top Rated Novels',
      title: 'Top Rated Novels',
      builder: () => _buildMediaSection(
        'Top Rated Novels',
        topRatedNovels,
        type: ItemType.novel,
      ),
    );
  }

  @override
  void onInit() {
    super.onInit();
    _registerSections();
    autoLogin();
  }

  final RxBool isHomeLoading = false.obs;

  Widget _buildMediaSection(
    String title,
    RxList<Media> list, {
    ItemType type = ItemType.manga,
  }) {
    return Obx(() {
      return buildSection(
        title,
        list,
        type: type,
        variant: DataVariant.regular,
        isLoading: list.isEmpty && isHomeLoading.value,
      );
    });
  }

  Widget _buildContinueReadingSection({String? filterType}) {
    return Obx(() {
      if (!isLoggedIn.value) return const SizedBox.shrink();
      final items = mangaList.where((e) {
        if (e.watchingStatus != 'CURRENT') return false;
        if (filterType == null) return true;
        return (e.type ?? '').toUpperCase() == filterType;
      }).toList();
      final loading = isUserListsLoading.value;
      if (items.isEmpty && !loading) return const SizedBox.shrink();
      return ReusableCarousel(
        data: items,
        title: filterType == 'NOVEL'
            ? 'Continue Reading (Novel)'
            : 'Continue Reading',
        type: filterType == 'NOVEL' ? ItemType.novel : ItemType.manga,
        variant: DataVariant.anilist,
        isLoading: items.isEmpty && loading,
      );
    });
  }

  @override
  RxList<Widget> homeWidgets(BuildContext context) {
    return [
      Obx(() {
        if (!isLoggedIn.value ||
            !SectionRegistry.to.isEnabled(_homeScope, 'List Buttons')) {
          return const SizedBox.shrink();
        }
        trendingManga.length;
        trendingNovels.length;
        final mangaItems =
            mangaList.where((e) => (e.type ?? '').toUpperCase() != 'NOVEL').toList();
        final novelItems =
            mangaList.where((e) => (e.type ?? '').toUpperCase() == 'NOVEL').toList();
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
                  ImageButton(
                    width: itemWidth,
                    height: buttonHeight,
                    tagIcon: Icons.menu_book_outlined,
                    subText: '${mangaItems.length} items',
                    buttonText: context.l10n.mangaList,
                    backgroundImage: trendingManga
                            .firstWhereOrNull(
                                (e) => e.cover != null && e.cover!.isNotEmpty)
                            ?.cover ??
                        '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () {
                      navigate(() => AnilistMangaList(
                            title: context.l10n.manga,
                            data: mangaItems,
                          ));
                    },
                  ),
                  const SizedBox(width: 15),
                  ImageButton(
                    width: itemWidth,
                    height: buttonHeight,
                    tagIcon: Icons.auto_stories_outlined,
                    subText: '${novelItems.length} items',
                    buttonText: 'NOVEL LIST',
                    backgroundImage: trendingNovels
                            .firstWhereOrNull(
                                (e) => e.cover != null && e.cover!.isNotEmpty)
                            ?.cover ??
                        '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () {
                      navigate(() => AnilistMangaList(
                            title: context.l10n.novel,
                            data: novelItems,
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
  RxList<Widget> animeWidgets(BuildContext context) => <Widget>[].obs;

  @override
  RxList<Widget> mangaWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_mangaScope))),
    ].obs;
  }

  @override
  RxList<Widget> novelWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_novelScope))),
    ].obs;
  }

  @override
  Future<void> fetchHomePage() async {
    if (_fetching) return;
    _fetching = true;
    isHomeLoading.value = true;
    try {
      final results = await Future.wait([
        api.searchSeries(
          types: _mangaTypes,
          sortBy: 'trending_7d',
          limit: 18,
        ),
        api.searchSeries(
          types: _mangaTypes,
          sortBy: 'popularity_asc',
          limit: 18,
        ),
        api.searchSeries(
          types: _mangaTypes,
          sortBy: 'score_desc',
          limit: 18,
        ),
        api.searchSeries(
          types: const ['novel'],
          sortBy: 'trending_30d',
          limit: 18,
        ),
        api.searchSeries(
          types: const ['novel'],
          sortBy: 'popularity_asc',
          limit: 18,
        ),
        api.searchSeries(
          types: const ['novel'],
          sortBy: 'score_desc',
          limit: 18,
        ),
        api.fetchGenres(),
      ]);

      trendingManga.assignAll(results[0] as List<Media>);
      popularManga.assignAll(results[1] as List<Media>);
      topRatedManga.assignAll(results[2] as List<Media>);
      trendingNovels.assignAll(results[3] as List<Media>);
      popularNovels.assignAll(results[4] as List<Media>);
      topRatedNovels.assignAll(results[5] as List<Media>);
      genres.assignAll(results[6] as List<Map<String, String>>);
      _loaded = true;
    } catch (e) {
      errorSnackBar('Failed to load MangaBaka feed');
    } finally {
      _fetching = false;
      isHomeLoading.value = false;
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final details = await api.fetchSeriesDetails(params.id);
    if (details != null) return details;
    throw Exception('Failed to load MangaBaka series details');
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final filters = params.filters ?? const {};
    final types = params.isManga ? _mangaTypes : _mangaTypes;
    final requestedType = filters['type'];
    final typeList = requestedType is List<String>
        ? requestedType
        : (requestedType is String && requestedType.isNotEmpty
            ? [requestedType]
            : types);
    final statusVal = filters['status'];
    final statusList = statusVal is List<String>
        ? statusVal
        : (statusVal is String && statusVal.isNotEmpty ? [statusVal] : null);
    final genreVal = filters['genres'];
    final genreList = genreVal is List<String>
        ? genreVal
        : (genreVal is String && genreVal.isNotEmpty ? [genreVal] : null);
    final sortBy = filters['sort']?.toString().isNotEmpty == true
        ? filters['sort'].toString()
        : (params.query.trim().isEmpty ? 'popularity_asc' : 'relevance_desc');

    return api.searchSeries(
      query: params.query,
      types: typeList,
      statuses: statusList,
      genres: genreList,
      sortBy: sortBy,
      page: params.page,
      limit: 20,
      useCache: params.query.trim().isEmpty,
    );
  }

  Future<List<Media>> searchNovels(SearchParams params) async {
    final filters = Map<String, dynamic>.from(params.filters ?? const {});
    filters['type'] = const ['novel'];
    return search(SearchParams(
      query: params.query,
      isManga: true,
      page: params.page,
      filters: filters,
    ));
  }

  @override
  void clearState() {
    trendingManga.clear();
    popularManga.clear();
    topRatedManga.clear();
    trendingNovels.clear();
    popularNovels.clear();
    topRatedNovels.clear();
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
      await _fetchUserLibrary();
    } else {
      isLoggedIn.value = false;
    }
  }

  @override
  Future<void> login(BuildContext context) async {
    final ok = await auth.login(context);
    if (!ok) {
      errorSnackBar('MangaBaka login failed or was cancelled');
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
      snackBar('Logged in to MangaBaka');
    }
  }

  @override
  Future<void> logout() async {
    await auth.revokeAndClear();
    isLoggedIn.value = false;
    profileData.value = Profile();
    mangaList.clear();
    currentMedia.value = TrackedMedia(servicesType: ServicesType.mangabaka);
    snackBar('Logged out of MangaBaka');
  }

  @override
  Future<void> refresh() async {
    api.clearCache();
    await fetchHomePage();
    if (isLoggedIn.value) {
      final profile = await api.fetchMyProfile();
      if (profile != null) profileData.value = profile;
      await _fetchUserLibrary();
    }
  }

  final RxBool isUserListsLoading = false.obs;

  Future<void> _fetchUserLibrary() async {
    isUserListsLoading.value = true;
    try {
      final items = await api.fetchMyLibrary(
        userName: profileData.value.name,
        userAvatar: profileData.value.avatar,
      );
      mangaList.assignAll(items);
      final current = profileData.value;
      final v2 = await api.fetchMyProfileV2();
      profileData.value = Profile(
        id: current.id,
        name: current.name,
        userName: current.userName,
        avatar: current.avatar,
        cover: v2?['banner']?.toString() ?? v2?['banner_url']?.toString() ?? current.cover,
        about: v2?['bio']?.toString() ?? current.about,
        stats: ProfileStatsBuilder.fromLists(
          mangaList: items,
          baseManga: current.stats?.mangaStats,
        ),
      );
    } finally {
      isUserListsLoading.value = false;
    }
  }

  @override
  void setCurrentMedia(String id, {bool isManga = false}) {
    final found = mangaList.firstWhereOrNull((e) => e.id == id);
    if (found != null) {
      currentMedia.value = found;
    } else {
      currentMedia.value = TrackedMedia(
        id: id,
        servicesType: ServicesType.mangabaka,
        type: 'MANGA',
      );
    }
  }

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) async {
    if (!isLoggedIn.value) return;
    final existing =
        mangaList.firstWhereOrNull((e) => e.id == params.listId);
    final ok = await api.upsertLibraryEntry(
      seriesId: params.listId,
      status: params.status ?? existing?.watchingStatus ?? 'PLANNING',
      progress: params.progress,
      score: params.score,
      isPrivate: params.isPrivate,
      isExisting: existing != null,
    );
    if (ok) {
      await _fetchUserLibrary();
      setCurrentMedia(params.listId, isManga: true);
    } else {
      errorSnackBar('Failed to update MangaBaka entry');
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    if (!isLoggedIn.value) return;
    final ok = await api.deleteLibraryEntry(listId);
    if (ok) {
      mangaList.removeWhere((e) => e.id == listId);
      if (currentMedia.value.id == listId) {
        currentMedia.value = TrackedMedia(
          id: listId,
          servicesType: ServicesType.mangabaka,
        );
      }
      snackBar('Removed from MangaBaka library');
    } else {
      errorSnackBar('Failed to remove MangaBaka entry');
    }
  }
}
