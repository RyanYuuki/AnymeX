import 'dart:math' as math;

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_api.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_auth.dart';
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

class MangaUpdatesService extends GetxController
    implements BaseService, OnlineService {
  @override
  ListCapabilities get listCapabilities => const ListCapabilities(
        progress: true,
        score: false,
      );
  final auth = MangaUpdatesAuth();
  late final MangaUpdatesApi api = MangaUpdatesApi(auth);

  static const List<String> _mangaTypes = [
    'Manga',
    'Manhwa',
    'Manhua',
  ];

  @override
  final RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  @override
  final RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;

  @override
  final Rx<TrackedMedia> currentMedia =
      TrackedMedia(servicesType: ServicesType.mangaupdates).obs;

  @override
  final RxBool isLoggedIn = false.obs;

  @override
  final Rx<Profile> profileData = Profile().obs;

  final RxList<Media> topManga = <Media>[].obs;
  final RxList<Media> popularManga = <Media>[].obs;
  final RxList<Media> popularManhwa = <Media>[].obs;
  final RxList<Media> popularManhua = <Media>[].obs;
  final RxList<Media> newestManga = <Media>[].obs;
  final RxList<Media> topNovels = <Media>[].obs;
  final RxList<Media> popularNovels = <Media>[].obs;

  bool _loaded = false;
  bool _fetching = false;

  @override
  bool get isDataLoaded => _loaded;

  static const _homeScope = SectionScope(
    service: ServicesType.mangaupdates,
    page: 'home',
    label: 'Home',
  );
  static const _mangaScope = SectionScope(
    service: ServicesType.mangaupdates,
    page: 'manga',
    label: 'Manga',
  );
  static const _novelScope = SectionScope(
    service: ServicesType.mangaupdates,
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
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Manga',
      title: 'Popular Manga',
      builder: () => _buildMediaSection('Popular Manga', popularManga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Top Rated Manga',
      title: 'Top Rated Manga',
      builder: () => _buildMediaSection('Top Rated Manga', topManga),
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Manhwa',
      title: 'Popular Manhwa',
      builder: () => _buildMediaSection('Popular Manhwa', popularManhwa),
    );
    registry.register(
      scope: _homeScope,
      id: 'Popular Manhua',
      title: 'Popular Manhua',
      builder: () => _buildMediaSection('Popular Manhua', popularManhua),
    );
    registry.register(
      scope: _homeScope,
      id: 'Newest Releases',
      title: 'Newest Releases',
      builder: () => _buildMediaSection('Newest Releases', newestManga),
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
      id: 'Top Rated Novels',
      title: 'Top Rated Novels',
      builder: () => _buildMediaSection(
        'Top Rated Novels',
        topNovels,
        type: ItemType.novel,
      ),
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
      builder: () => _buildMediaSection('Top Rated Manga', topManga),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Popular Manhwa',
      title: 'Popular Manhwa',
      builder: () => _buildMediaSection('Popular Manhwa', popularManhwa),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Popular Manhua',
      title: 'Popular Manhua',
      builder: () => _buildMediaSection('Popular Manhua', popularManhua),
    );
    registry.register(
      scope: _mangaScope,
      id: 'Newest Releases',
      title: 'Newest Releases',
      builder: () => _buildMediaSection('Newest Releases', newestManga),
    );

    registry.register(
      scope: _novelScope,
      id: 'Continue Reading',
      title: 'Continue Reading',
      builder: () => _buildContinueReadingSection(filterType: 'NOVEL'),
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
        topNovels,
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
        popularManga.length;
        popularNovels.length;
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
                    backgroundImage: popularManga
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
          orderby: 'score',
          perpage: 18,
        ),
        api.searchSeries(
          types: _mangaTypes,
          orderby: 'rating',
          perpage: 18,
        ),
        api.searchSeries(
          types: const ['Manhwa'],
          orderby: 'score',
          perpage: 18,
        ),
        api.searchSeries(
          types: const ['Manhua'],
          orderby: 'score',
          perpage: 18,
        ),
        api.searchSeries(
          types: _mangaTypes,
          orderby: 'year',
          perpage: 18,
        ),
        api.searchSeries(
          types: const ['Novel'],
          orderby: 'score',
          perpage: 18,
        ),
        api.searchSeries(
          types: const ['Novel'],
          orderby: 'rating',
          perpage: 18,
        ),
      ]);
      popularManga.assignAll(results[0]);
      topManga.assignAll(results[1]);
      popularManhwa.assignAll(results[2]);
      popularManhua.assignAll(results[3]);
      newestManga.assignAll(results[4]);
      popularNovels.assignAll(results[5]);
      topNovels.assignAll(results[6]);
      _loaded = true;
    } catch (_) {
      errorSnackBar('Failed to load MangaUpdates feed');
    } finally {
      _fetching = false;
      isHomeLoading.value = false;
    }
  }

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final details = await api.fetchSeriesDetails(params.id);
    if (details != null) return details;
    throw Exception('Failed to load MangaUpdates details');
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final filters = params.filters ?? const {};
    final requestedType = filters['type'];
    final types = requestedType is List<String>
        ? requestedType
        : (requestedType is String && requestedType.isNotEmpty
            ? [requestedType]
            : _mangaTypes);
    final orderby = filters['sort']?.toString() ??
        (params.query.trim().isEmpty ? 'rating' : 'score');

    return api.searchSeries(
      query: params.query,
      types: types,
      orderby: orderby,
      page: params.page,
      perpage: 20,
      useCache: params.query.trim().isEmpty,
    );
  }

  @override
  void clearState() {
    topManga.clear();
    popularManga.clear();
    popularManhwa.clear();
    popularManhua.clear();
    newestManga.clear();
    topNovels.clear();
    popularNovels.clear();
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
      snackBar('Logged in to MangaUpdates');
    }
  }

  @override
  Future<void> logout() async {
    await auth.logoutAndClear();
    isLoggedIn.value = false;
    profileData.value = Profile();
    mangaList.clear();
    currentMedia.value = TrackedMedia(servicesType: ServicesType.mangaupdates);
    snackBar('Logged out of MangaUpdates');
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
      final items = await api.fetchAllLists(
        userName: profileData.value.name,
        userAvatar: profileData.value.avatar,
      );
      mangaList.assignAll(items);
      final current = profileData.value;
      profileData.value = Profile(
        id: current.id,
        name: current.name,
        userName: current.userName,
        avatar: current.avatar,
        cover: current.cover,
        about: current.about,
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
        servicesType: ServicesType.mangaupdates,
        type: 'MANGA',
      );
    }
  }

  @override
  Future<void> updateListEntry(UpdateListEntryParams params) async {
    if (!isLoggedIn.value) return;
    final existing = mangaList.firstWhereOrNull((e) => e.id == params.listId);
    final ok = await api.upsertListEntry(
      seriesId: params.listId,
      status: params.status ?? existing?.watchingStatus ?? 'PLANNING',
      progress: params.progress,
      isExisting: existing != null,
    );
    if (ok) {
      await _fetchUserLibrary();
      setCurrentMedia(params.listId, isManga: true);
    } else {
      errorSnackBar('Failed to update MangaUpdates entry');
    }
  }

  @override
  Future<void> deleteListEntry(String listId, {bool isAnime = true}) async {
    if (!isLoggedIn.value) return;
    final ok = await api.deleteListEntry(listId);
    if (ok) {
      mangaList.removeWhere((e) => e.id == listId);
      if (currentMedia.value.id == listId) {
        currentMedia.value = TrackedMedia(
          id: listId,
          servicesType: ServicesType.mangaupdates,
        );
      }
      snackBar('Removed from MangaUpdates library');
    } else {
      errorSnackBar('Failed to remove MangaUpdates entry');
    }
  }
}
