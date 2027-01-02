import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/models_convertor/carousel_mapper.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class UserRecommendationsPage extends StatefulWidget {
  final ReasonUserProfile user;

  const UserRecommendationsPage({
    super.key,
    required this.user,
  });

  @override
  State<UserRecommendationsPage> createState() =>
      _UserRecommendationsPageState();
}

class _UserRecommendationsPageState extends State<UserRecommendationsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _selectedTabIndex = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(_onTabChanged);
    _refreshData();
  }

  void _onTabChanged() {
    if (_tabController.index != _selectedTabIndex && mounted) {
      setState(() => _selectedTabIndex = _tabController.index);
    }
  }

  Future<void> _refreshData() async {
    final svc = Get.find<CommunityService>();
    await svc.refresh();
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  List<_UserRecItem> _getRecommendations() {
    final svc = Get.find<CommunityService>();
    final user = widget.user;
    final items = <_UserRecItem>[];

    for (final item in svc.communityAnimes) {
      final reason = item.recommendationFrom(user);
      if (reason != null) {
        items.add(_UserRecItem(
          media: item.media,
          reason: reason,
          category: 'anime',
        ));
      }
    }

    for (final item in svc.communityMangas) {
      final reason = item.recommendationFrom(user);
      if (reason != null) {
        items.add(_UserRecItem(
          media: item.media,
          reason: reason,
          category: 'manga',
        ));
      }
    }

    for (final item in svc.communityShows) {
      final reason = item.recommendationFrom(user);
      if (reason != null) {
        items.add(_UserRecItem(
          media: item.media,
          reason: reason,
          category: 'shows',
        ));
      }
    }

    for (final item in svc.communityMovies) {
      final reason = item.recommendationFrom(user);
      if (reason != null) {
        items.add(_UserRecItem(
          media: item.media,
          reason: reason,
          category: 'movies',
        ));
      }
    }

    return items;
  }

  List<_UserRecItem> _filterByCategory(String category, List<_UserRecItem> all) {
    if (category == 'all') return all;
    return all.where((i) => i.category == category).toList();
  }

  @override
  Widget build(BuildContext context) {
    final username = widget.user.displayName ?? context.l10n.unknownUser;
    final avatarUrl = widget.user.displayAvatar;
    final isAdmin = widget.user.isAdmin;

    final headerAction = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnymeXDecoratedAvatar(
          avatarUrl: avatarUrl,
          size: 28,
        ),
        if (isAdmin) ...[
          const SizedBox(width: 6),
          Icon(
            Icons.verified_rounded,
            size: 16,
            color: context.colors.primary,
          ),
        ],
      ],
    );

    if (_isLoading) {
      return AnymeXScaffold(
        body: Column(
          children: [
            AnymeXHeader(
              title: '$username${context.l10n.sRecs}',
              action: headerAction,
            ),
            const Expanded(
              child: Center(child: AnymeXProgressIndicator()),
            ),
          ],
        ),
      );
    }

    final allItems = _getRecommendations();

    return AnymeXScaffold(
      body: Column(
        children: [
          AnymeXHeader(
            title: '$username${context.l10n.sRecs}',
            action: headerAction,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: AnymeXTabBar(
              selectTabs: [
                context.l10n.all3(allItems.length.toString()),
                context.l10n.animeCountTab(
                    allItems.where((i) => i.category == 'anime').length),
                context.l10n.mangaCountTab(
                    allItems.where((i) => i.category == 'manga').length),
                context.l10n.showsCountTab(
                    allItems.where((i) => i.category == 'shows').length),
                context.l10n.moviesCountTab(
                    allItems.where((i) => i.category == 'movies').length),
              ],
              selectedIndex: _selectedTabIndex,
              minTabWidth: 88,
              size: AnymeXTabBarSize.m,
              onTabSelected: (index) {
                setState(() => _selectedTabIndex = index);
                _tabController.animateTo(index);
              },
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildGrid(context, _filterByCategory('all', allItems)),
                _buildGrid(context, _filterByCategory('anime', allItems)),
                _buildGrid(context, _filterByCategory('manga', allItems)),
                _buildGrid(context, _filterByCategory('shows', allItems)),
                _buildGrid(context, _filterByCategory('movies', allItems)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context, List<_UserRecItem> items) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.playlist_remove_rounded,
                size: 48,
                color: context.colors.onSurfaceVariant.opaque(0.5, iReallyMeanIt: true)),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.noRecommendationsFound,
              color: context.colors.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
              variant: TextVariant.semiBold,
            ),
          ],
        ),
      );
    }

    final isDesktop = getPlatform(context);
    final crossAxisCount = getResponsiveCrossAxisVal(
      MediaQuery.sizeOf(context).width,
      itemWidth: isDesktop ? 160 : 130,
    );

    return Obx(() {
      final cardHeight =
          getCardHeight(settingsController.cardStyle, isDesktop);
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 40),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: cardHeight,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final isManga = item.category == 'manga';
          final itemType = isManga ? ItemType.manga : ItemType.anime;
          final tag = 'user-rec-${item.media.id}';
          final carouselData = item.media.toCarouselData(
            isManga: isManga,
          );
          return AnymexOnTap(
            onTap: () {
              if (isManga) {
                navigate(() => MangaDetailsPage(media: item.media, tag: tag));
              } else {
                navigate(() => AnimeDetailsPage(media: item.media, tag: tag));
              }
            },
            child: MediaCardGate(
              itemData: carouselData,
              tag: tag,
              variant: DataVariant.regular,
              type: itemType,
            ),
          );
        },
      );
    });
  }
}

class _UserRecItem {
  final Media media;
  final ReasonEntry reason;
  final String category;

  _UserRecItem({
    required this.media,
    required this.reason,
    required this.category,
  });
}
