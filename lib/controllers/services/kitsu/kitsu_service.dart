import 'dart:math' as math;

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_api.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_auth.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/widgets/widgets_builders.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/profile_stats_builder.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/screens/library/online/manga_list.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class KitsuService extends GetxController
    implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: true,
        isPrivate: true,
        repeat: true,
        notes: true,
      );
  final auth = KitsuAuth();
  late final KitsuApi api = KitsuApi(auth);

  @override
  final RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  @override
  final RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;

  @override
  final Rx<TrackedMedia> currentMedia =
      TrackedMedia(servicesType: ServicesType.kitsu).obs;

  @override
  final RxBool isLoggedIn = false.obs;

  @override
  final Rx<Profile> profileData = Profile().obs;

  final RxList<Media> trendingAnime = <Media>[].obs;
  final RxList<Media> popularAnime = <Media>[].obs;
  final RxList<Media> topRatedAnime = <Media>[].obs;
  final RxList<Media> trendingManga = <Media>[].obs;
  final RxList<Media> popularManga = <Media>[].obs;
  final RxList<Media> topRatedManga = <Media>[].obs;
  final RxList<Media> popularNovels = <Media>[].obs;
  final RxList<Media> topRatedNovels = <Media>[].obs;

  bool _loaded = false;
  bool _fetching = false;

  @override
  bool get isDataLoaded => _loaded;

  static const _homeScope = SectionScope(
    service: ServicesType.kitsu,
    page: 'home',
    label: 'Home',
  );
  static const _animeScope = SectionScope(
    service: ServicesType.kitsu,
    page: 'anime',
    label: 'Anime',
  );
  static const _mangaScope = SectionScope(
    service: ServicesType.kitsu,
    page: 'manga',
    label: 'Manga',
  );
  static const _novelScope = SectionScope(
    service: ServicesType.kitsu,
    page: 'novel',
    label: 'Novel',
  );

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
    ItemType type = ItemType.anime,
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

  Widget _buildContinueSection({required ItemType type}) {
    return Obx(() {
      if (!isLoggedIn.value) return const SizedBox.shrink();
      final source = type == ItemType.anime ? animeList : mangaList;
      final items = source.where((e) {
        if (e.watchingStatus != 'CURRENT') return false;
        if (type == ItemType.novel) {
          return (e.type ?? '').toUpperCase() == 'NOVEL';
        }
        if (type == ItemType.manga) {
          return (e.type ?? '').toUpperCase() != 'NOVEL';
        }
        return true;
      }).toList();
      final loading = isUserListsLoading.value;
      if (items.isEmpty && !loading) return const SizedBox.shrink();
      final title = switch (type) {
        ItemType.anime => 'Continue Watching',
        ItemType.novel => 'Continue Reading (Novel)',
        ItemType.manga => 'Continue Reading',
      };
      return ReusableCarousel(
        data: items,
        title: title,
        type: type,
        variant: DataVariant.anilist,
        isLoading: items.isEmpty && loading,
      );
    });
  }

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
      id: 'Continue Watching',
      title: 'Continue Watching',
      builder: () => _buildContinueSection(type: ItemType.anime),
    );
    registry.register(
      scope: _homeScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueSection(type: ItemType.manga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Continue Reading (Novel)',
      title: 'Continue Reading (Novel)',
      builder: () => _buildContinueSection(type: ItemType.novel),
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Anime',
      title: 'Trending Anime',
      builder: () => _buildMediaSection('Trending Anime', trendingAnime),
    );
    registry.register(
      scope: _homeScope,
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () => _buildMediaSection(
        'Trending Manga',
        trendingManga,
        type: ItemType.manga,
      ),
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
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Anime',
      title: 'Popular Anime',
      builder: () => _buildMediaSection('Popular Anime', popularAnime),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Top Rated Anime',
      title: 'Top Rated Anime',
      builder: () => _buildMediaSection('Top Rated Anime', topRatedAnime),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => _buildMediaSection(
        'Popular Manga',
        popularManga,
        type: ItemType.manga,
      ),
      defaultEnabled: false,
    );
    registry.register(
      scope: _homeScope,
      id: 'Top Rated Manga',
      title: 'Top Rated Manga',
      builder: () => _buildMediaSection(
        'Top Rated Manga',
        topRatedManga,
        type: ItemType.manga,
      ),
      defaultEnabled: false,
    );

    registry.register(
      scope: _animeScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => trendingAnime.isNotEmpty
          ? buildBigCarousel(trendingAnime, false)
          : null,
    );
    registry.register(
      scope: _animeScope,
      id: 'Trending Anime',
      title: 'Trending Anime',
      builder: () => _buildMediaSection('Trending Anime', trendingAnime),
    );
    registry.register(
      scope: _animeScope,
      id: 'Popular Anime',
      title: 'Popular Anime',
      builder: () => _buildMediaSection('Popular Anime', popularAnime),
    );
    registry.register(
      scope: _animeScope,
      id: 'Top Rated Anime',
      title: 'Top Rated Anime',
      builder: () => _buildMediaSection('Top Rated Anime', topRatedAnime),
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
      id: 'Trending Manga',
      title: 'Trending Manga',
      builder: () => _buildMediaSection(
        'Trending Manga',
        trendingManga,
        type: ItemType.manga,
      ),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => _buildMediaSection(
        'Popular Manga',
        popularManga,
        type: ItemType.manga,
      ),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Top Rated Manga',
      title: 'Top Rated Manga',
      builder: () => _buildMediaSection(
        'Top Rated Manga',
        topRatedManga,
        type: ItemType.manga,
      ),
    );

    registry.register(
      scope: _novelScope,
      id: 'Big Carousel',
      title: 'Big Carousel',
      builder: () => popularNovels.isNotEmpty
          ? buildBigCarousel(popularNovels, true)
          : null,
    );
    registry.register(
      scope: _novelScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueSection(type: ItemType.novel),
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
  RxList<Widget> homeWidgets(BuildContext context) {
    return [
      Obx(() {
        if (!isLoggedIn.value ||
            !SectionRegistry.to.isEnabled(_homeScope, 'List Buttons')) {
          return const SizedBox.shrink();
        }
        trendingAnime.length;
        trendingManga.length;
        popularNovels.length;
        animeList.length;
        final mangaItems = mangaList
            .where((e) => (e.type ?? '').toUpperCase() != 'NOVEL')
            .toList();
        final novelItems = mangaList
            .where((e) => (e.type ?? '').toUpperCase() == 'NOVEL')
            .toList();
        return Padding(
          padding: const EdgeInsets.only(bottom: 15),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 600;
              final buttonHeight = !isDesktop ? 70.0 : 90.0;
              final itemWidth = isDesktop
                  ? math.min(240.0, (constraints.maxWidth - 40 - 30) / 3)
                  : (constraints.maxWidth - 40 - 15) / 2;
              return Wrap(
                alignment: WrapAlignment.center,
                spacing: 15,
                runSpacing: 10,
                children: [
                  ImageButton(
                    width: itemWidth,
                    height: buttonHeight,
                    tagIcon: Icons.movie_filter_outlined,
                    subText: '${animeList.length} items',
                    buttonText: context.l10n.animeList,
                    backgroundImage: trendingAnime
                            .firstWhereOrNull(
                                (e) => e.cover != null && e.cover!.isNotEmpty)
                            ?.cover ??
                        '',
                    borderRadius: 16.multiplyRadius(),
                    onPressed: () {
                      navigate(() => AnimeList(
                            title: context.l10n.anime,
                            data: animeList.toList(),
                          ));
                    },
                  ),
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
                  ImageButton(
                    width: isDesktop ? itemWidth : itemWidth * 2 + 15,
                    height: buttonHeight,
                    tagIcon: Icons.auto_stories_outlined,
                    subText: '${novelItems.length} items',
                    buttonText: 'NOVEL LIST',
                    backgroundImage: popularNovels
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
  RxList<Widget> animeWidgets(BuildContext context) {
    return [
      Obx(() => Column(children: SectionRegistry.to.buildScope(_animeScope))),
    ].obs;
  }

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
        api.fetchTrending('anime', limit: 18),
        api.searchCatalog(
          resourceType: 'anime',
          sort: '-userCount',
          limit: 18,
        ),
        api.searchCatalog(
          resourceType: 'anime',
          sort: '-averageRating',
          limit: 18,
        ),
        api.fetchTrending('manga', limit: 18),
        api.searchCatalog(
          resourceType: 'manga',
          sort: '-userCount',
          limit: 18,
        ),
        api.searchCatalog(
          resourceType: 'manga',
          sort: '-averageRating',
          limit: 18,
        ),
        api.searchCatalog(
          resourceType: 'manga',
          subtype: 'novel',
          sort: '-userCount',
          limit: 18,
        ),
        api.searchCatalog(
          resourceType: 'manga',
          subtype: 'novel',
          sort: '-averageRating',
          limit: 18,
        ),
      ]);
      trendingAnime.assignAll(results[0]);
      popularAnime.assignAll(results[1]);
      topRatedAnime.assignAll(results[2]);
      trendingManga.assignAll(results[3]);
      popularManga.assignAll(results[4]);
      topRatedManga.assignAll(results[5]);
      popularNovels.assignAll(results[6]);
      topRatedNovels.assignAll(results[7]);
      _loaded = true;
    } catch (_) {
      errorSnackBar('Failed to load Kitsu feed');
    } finally {
      _fetching = false;
      isHomeLoading.value = false;
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final resourceType = params.type!.isAnime ? 'anime' : 'manga';
    final details = await api.fetchDetails(resourceType, params.id);
    if (details != null) return details;
    throw Exception('Failed to load Kitsu details');
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final filters = params.filters ?? const {};
    final resourceType = params.isManga ? 'manga' : 'anime';
    final subtype = filters['subtype']?.toString();
    final status = filters['status']?.toString();
    final sort = filters['sort']?.toString() ??
        (params.query.trim().isEmpty ? '-userCount' : null);

    return api.searchCatalog(
      resourceType: resourceType,
      query: params.query,
      subtype: subtype,
      status: status,
      sort: sort,
      page: params.page,
      limit: 20,
      useCache: params.query.trim().isEmpty,
    );
  }

  @override
  void clearState() {
    trendingAnime.clear();
    popularAnime.clear();
    topRatedAnime.clear();
    trendingManga.clear();
    popularManga.clear();
    topRatedManga.clear();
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
      await _fetchUserLibraries();
    } else {
      isLoggedIn.value = false;
    }
  }

  @override
  Future<void> login(BuildContext context) async {
    final ok = await auth.showLoginSheet(context);
    if (!ok) return;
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
      snackBar('Logged in to Kitsu');
    }
  }

  @override
  Future<void> logout() async {
    auth.clearTokens();
    isLoggedIn.value = false;
    profileData.value = Profile();
    animeList.clear();
    mangaList.clear();
    currentMedia.value = TrackedMedia(servicesType: ServicesType.kitsu);
    snackBar('Logged out of Kitsu');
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

  final RxBool isUserListsLoading = false.obs;

  Future<void> _fetchUserLibraries() async {
    final userId = profileData.value.id ?? auth.userId;
    if (userId == null || userId.isEmpty) return;
    isUserListsLoading.value = true;
    try {
      final results = await Future.wait([
        api.fetchLibrary(
          userId,
          kind: 'anime',
          userName: profileData.value.name,
          userAvatar: profileData.value.avatar,
        ),
        api.fetchLibrary(
          userId,
          kind: 'manga',
          userName: profileData.value.name,
          userAvatar: profileData.value.avatar,
        ),
      ]);
      animeList.assignAll(results[0]);
      mangaList.assignAll(results[1]);
      final current = profileData.value;
      profileData.value = Profile(
        id: current.id,
        name: current.name,
        userName: current.userName,
        avatar: current.avatar,
        cover: current.cover,
        about: current.about,
        stats: ProfileStatsBuilder.fromLists(
          animeList: results[0],
          mangaList: results[1],
          baseAnime: current.stats?.animeStats,
          baseManga: current.stats?.mangaStats,
        ),
      );
    } finally {
      isUserListsLoading.value = false;
    }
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
        servicesType: ServicesType.kitsu,
        type: isManga ? 'MANGA' : 'ANIME',
      );
    }
  }

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) async {
    if (!isLoggedIn.value) return;
    final userId = profileData.value.id ?? auth.userId;
    if (userId == null || userId.isEmpty) return;
    final list = params.isAnime ? animeList : mangaList;
    final existing = list.firstWhereOrNull(
      (e) => e.id == params.listId || e.mediaListId == params.listId,
    );

    bool ok;
    if (existing?.mediaListId != null && existing!.mediaListId!.isNotEmpty) {
      ok = await api.updateLibraryEntry(
        entryId: existing.mediaListId!,
        status: params.status,
        progress: params.progress,
        score: params.score,
        isPrivate: params.isPrivate,
        repeat: params.repeat,
        notes: params.notes,
      );
    } else {
      ok = await api.createLibraryEntry(
        userId: userId,
        mediaId: params.listId,
        isAnime: params.isAnime,
        status: params.status ?? 'PLANNING',
        progress: params.progress,
        score: params.score,
        isPrivate: params.isPrivate,
      );
    }

    if (ok) {
      await _fetchUserLibraries();
      setCurrentMedia(params.listId, isManga: !params.isAnime);
    } else {
      errorSnackBar('Failed to update Kitsu entry');
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    if (!isLoggedIn.value) return;
    final list = isAnime ? animeList : mangaList;
    final existing = list.firstWhereOrNull(
      (e) => e.id == listId || e.mediaListId == listId,
    );
    final entryId = existing?.mediaListId ?? listId;
    final ok = await api.deleteLibraryEntry(entryId);
    if (ok) {
      list.removeWhere((e) => e.id == listId || e.mediaListId == entryId);
      if (currentMedia.value.id == listId ||
          currentMedia.value.mediaListId == entryId) {
        currentMedia.value = TrackedMedia(
          id: listId,
          servicesType: ServicesType.kitsu,
        );
      }
      snackBar('Removed from Kitsu library');
    } else {
      errorSnackBar('Failed to remove Kitsu entry');
    }
  }
}
