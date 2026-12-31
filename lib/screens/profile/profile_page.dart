import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';
import 'dart:ui';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/models/Anilist/anilist_activity.dart';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:anymex/widgets/common/navbar.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/screens/profile/activity_details_page.dart';
import 'package:anymex/widgets/non_widgets/activity_card.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:anymex/screens/profile/widgets/widgets.dart';
import 'dart:developer';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/widgets/common/baked_blur_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/widgets/anime/media_header.dart';
import 'package:anymex/screens/profile/widgets/closet_page.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with SingleTickerProviderStateMixin {
  static final Map<String, Color> _paletteCache = {};
  late final AnimationController _bannerController;
  late final Animation<Alignment> _bannerAnim;
  int _selectedTab = 0;
  List<AnilistActivity> _activities = [];
  bool _activitiesLoading = true;
  bool _loadingMoreActivities = false;
  bool _hasMoreActivities = true;
  int _activitiesPage = 1;
  final List<String> _activityFilters = [
    'ANIME_LIST',
    'MANGA_LIST',
    'TEXT',
    'MESSAGE',
  ];

  final GlobalKey<SocialTabState> _socialTabKey = GlobalKey<SocialTabState>();
  final ValueNotifier<bool> _showScrolledTitle = ValueNotifier(false);
  String _activitySegment = 'all';
  bool _isAboutExpanded = true;

  Color? _avatarDominantColor;

  Future<void> _extractDominantColor(String imageUrl) async {
    if (imageUrl.isEmpty) return;
    final cached = _paletteCache[imageUrl];
    if (cached != null) {
      if (mounted && _avatarDominantColor != cached) {
        setState(() => _avatarDominantColor = cached);
      }
      return;
    }
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        ResizeImage(NetworkImage(imageUrl), width: 32, height: 32),
        size: const Size(32, 32),
        maximumColorCount: 4,
      );
      final color = palette.dominantColor?.color ??
          palette.vibrantColor?.color ??
          palette.mutedColor?.color;
      if (color != null) {
        _paletteCache[imageUrl] = color;
      }
      if (mounted) {
        setState(() {
          _avatarDominantColor = color;
        });
      }
    } catch (e) {
      log("Error extracting palette: $e");
    }
  }

  @override
  void initState() {
    super.initState();
    _bannerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    _bannerAnim = Tween<Alignment>(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    ).animate(
      CurvedAnimation(parent: _bannerController, curve: Curves.easeInOut),
    );
    final handler = Get.find<ServiceHandler>();
    final cover = handler.profileData.value.cover;
    final avatar = handler.profileData.value.avatar;
    final paletteUrl = (cover != null && cover.isNotEmpty) ? cover : (avatar ?? '');
    if (paletteUrl.isNotEmpty && _paletteCache.containsKey(paletteUrl)) {
      _avatarDominantColor = _paletteCache[paletteUrl];
    }
    _fetchActivities();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (paletteUrl.isNotEmpty && !_paletteCache.containsKey(paletteUrl)) {
        _extractDominantColor(paletteUrl);
      }
    });
  }

  @override
  void dispose() {
    _bannerController.dispose();
    _showScrolledTitle.dispose();

    super.dispose();
  }

  Future<void> _fetchActivities({bool reset = true}) async {
    final handler = Get.find<ServiceHandler>();
    final caps = handler.serviceType.value.profileCapabilities;
    if (!handler.serviceType.value.isAL || !caps.supportsActivityFeed) {
      if (mounted) {
        setState(() {
          _activitiesLoading = false;
          _loadingMoreActivities = false;
          _hasMoreActivities = false;
        });
      }
      return;
    }
    final userId = handler.profileData.value.id;
    if (userId == null) {
      setState(() => _activitiesLoading = false);
      return;
    }
    if (reset) {
      setState(() {
        if (_activities.isEmpty) _activitiesLoading = true;
        _activitiesPage = 1;
        _hasMoreActivities = true;
      });
    }
    try {
      final anilistAuth = Get.find<AnilistAuth>();
      final (activities, hasMore) = await anilistAuth.fetchUserActivities(
        int.parse(userId),
        page: _activitiesPage,
        typeIn: _activityFilters,
      );
      if (mounted) {
        setState(() {
          if (reset) {
            _activities = activities.toList();
          } else {
            _activities.addAll(activities);
          }
          _hasMoreActivities = hasMore;
          _activitiesLoading = false;
          _loadingMoreActivities = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _activitiesLoading = false;
          _loadingMoreActivities = false;
        });
      }
    }
  }

  Future<void> _refreshActivityTab({bool showMessage = true}) async {
    if (mounted) {
      setState(() {
        _activitiesLoading = true;
        _activities = [];
        _activitiesPage = 1;
        _hasMoreActivities = true;
      });
    }
    await _fetchActivities(reset: true);
    Get.find<ServiceHandler>().refresh();
    if (!mounted || !showMessage) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: AnymeXText(context.l10n.activityRefreshed),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  void _loadMoreActivities() {
    if (_loadingMoreActivities || !_hasMoreActivities) return;
    setState(() {
      _loadingMoreActivities = true;
      _activitiesPage++;
    });
    _fetchActivities(reset: false);
  }

  List<int> _visibleTabIds(ServicesType serviceType) {
    final caps = serviceType.profileCapabilities;
    return [
      0,
      if (caps.supportsActivityFeed) 1,
      if (caps.supportsStats) 2,
      if (caps.supportsSocialGraph) 3,
    ];
  }

  int _activeTabId(ServicesType serviceType) {
    final ids = _visibleTabIds(serviceType);
    if (ids.contains(_selectedTab)) return _selectedTab;
    return ids.first;
  }

  List<NavItem> _profileNavItemsFor(ServicesType serviceType) {
    final ids = _visibleTabIds(serviceType);
    return ids.map((id) {
      switch (id) {
        case 1:
          return NavItem(
            selectedIcon: Icons.forum_rounded,
            unselectedIcon: Icons.forum_outlined,
            label: context.l10n.activity,
            onTap: (_) => setState(() => _selectedTab = 1),
          );
        case 2:
          return NavItem(
            selectedIcon: IconlyBold.chart,
            unselectedIcon: IconlyLight.chart,
            label: context.l10n.stats,
            onTap: (_) => setState(() => _selectedTab = 2),
          );
        case 3:
          return NavItem(
            selectedIcon: IconlyBold.user3,
            unselectedIcon: IconlyLight.user2,
            label: context.l10n.social,
            onTap: (_) => setState(() => _selectedTab = 3),
          );
        default:
          return NavItem(
            selectedIcon: IconlyBold.home,
            unselectedIcon: IconlyLight.home,
            label: context.l10n.overview,
            onTap: (_) => setState(() => _selectedTab = 0),
          );
      }
    }).toList();
  }

  Widget _buildBody(BuildContext context, bool isDesktop) {
    final handler = Get.find<ServiceHandler>();
    final profileData = handler.profileData;

    return Obx(() {
      final user = profileData.value;

      final tabScrollView = CustomScrollView(
        physics: isDesktop
            ? const AlwaysScrollableScrollPhysics()
            : const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
        slivers: [
          if (isDesktop)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  DesktopProfileHeader(
                    user: user,
                    bannerAnim: _bannerAnim,
                    bannerController: _bannerController,
                    avatarDominantColor: _avatarDominantColor,
                  ),
                  const SizedBox(height: 40),
                  DesktopStatsGrid(user: user),
                  const SizedBox(height: 34),
                  _buildDesktopTabs(context),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          if (!isDesktop)
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26.0,
                        ),
                        child: Row(
                          children: [
                            if (handler.serviceType.value.supportsAnime)
                              Expanded(
                                child: HighlightCard(
                                  label: (handler.serviceType.value.isSimkl ||
                                          handler.serviceType.value.isTrakt)
                                      ? 'Movies & Shows'
                                      : context.l10n.anime,
                                  value: user.stats?.animeStats?.animeCount
                                          ?.toString() ??
                                      handler.onlineService.animeList.length
                                          .toString(),
                                  icon: IconlyBold.video,
                                  color: context.theme.colorScheme.primary,
                                  onTap: () {
                                    final userId =
                                        int.tryParse(user.id ?? '') ?? 0;
                                    navigate(
                                      () => UserMediaListPage(
                                        userId: userId,
                                        type: 'ANIME',
                                        userName: user.name ?? 'User',
                                        favourites: user.favourites?.anime,
                                        sectionOrder: user.animeSectionOrder,
                                      ),
                                    );
                                  },
                                  compact: true,
                                ),
                              ),
                            if (handler.serviceType.value.supportsAnime &&
                                handler.serviceType.value.supportsManga)
                              const SizedBox(width: 10),
                            if (handler.serviceType.value.supportsManga)
                              Expanded(
                                child: HighlightCard(
                                  label: context.l10n.manga,
                                  value: user.stats?.mangaStats?.mangaCount
                                          ?.toString() ??
                                      handler.onlineService.mangaList.length
                                          .toString(),
                                  icon: IconlyBold.document,
                                  color: context.theme.colorScheme.secondary,
                                  onTap: () {
                                    final userId =
                                        int.tryParse(user.id ?? '') ?? 0;
                                    navigate(
                                      () => UserMediaListPage(
                                        userId: userId,
                                        type: 'MANGA',
                                        userName: user.name ?? 'User',
                                        favourites: user.favourites?.manga,
                                        sectionOrder: user.mangaSectionOrder,
                                      ),
                                    );
                                  },
                                  compact: true,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ),
          ..._buildTabSlivers(context, user),
        ],
      );

      final content = NotificationListener<ScrollNotification>(
        onNotification: (scrollInfo) {
          if (scrollInfo.metrics.axis == Axis.vertical) {
            final shouldShow = scrollInfo.metrics.pixels > 160;
            if (_showScrolledTitle.value != shouldShow) {
              _showScrolledTitle.value = shouldShow;
            }
          }
          if (scrollInfo is ScrollUpdateNotification &&
              _selectedTab == 1 &&
              !_loadingMoreActivities &&
              _hasMoreActivities &&
              scrollInfo.metrics.pixels >=
                  scrollInfo.metrics.maxScrollExtent - 200) {
            _loadMoreActivities();
          } else if (scrollInfo is ScrollUpdateNotification &&
              _selectedTab == 3 &&
              (_socialTabKey.currentState?.shouldLoadMore ?? false) &&
              scrollInfo.metrics.pixels >=
                  scrollInfo.metrics.maxScrollExtent - 200) {
            _socialTabKey.currentState?.loadMore();
          }
          return false;
        },
        child: isDesktop
            ? tabScrollView
            : NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    if (!isDesktop)
                      MobileProfileHeaderSliver(
                        avatarUrl: user.avatar ?? '',
                        bannerUrl: user.cover,
                        user: user,
                        bannerAnim: _bannerAnim,
                        bannerController: _bannerController,
                      ),
                  ];
                },
                body: _selectedTab == 1
                    ? RefreshIndicator(
                        onRefresh: () => _refreshActivityTab(showMessage: false),
                        child: tabScrollView,
                      )
                    : tabScrollView,
              ),
      );

      final blurScope = settingsController.detailsBlurScope;
      final isMesh = settingsController.detailsBlurStyle == 1;
      final isBaked = isMesh || settingsController.useComputedBlur;
      final blurAmount =
          UISettingsKeys.detailsBlurAmount.get<double>(20.0);
      final brightness =
          UISettingsKeys.detailsBackdropBrightness.get<double>(1.0);
      final commentum = Get.isRegistered<CommentumService>()
          ? Get.find<CommentumService>()
          : null;
      final equippedBanner = commentum?.currentUserBanner.value;
      final effectiveBanner =
          (equippedBanner != null && equippedBanner.isNotEmpty)
              ? equippedBanner
              : user.cover;
      final hasBanner =
          effectiveBanner != null && effectiveBanner.trim().isNotEmpty;
      final blurSourceUrl =
          hasBanner ? effectiveBanner : (user.avatar ?? '');
      final blurFallbackUrl =
          (user.avatar != null && user.avatar!.isNotEmpty)
              ? user.avatar!
              : (hasBanner ? effectiveBanner : '');
      final tintBlur = settingsController.tintBlur;
      final colors = context.colors;
      final blurColor = tintBlur ? colors.primary.opaque(0.4) : null;
      final isDark =
          Theme.of(context).brightness == Brightness.dark;
      final baseArtworkColor = tintBlur
          ? colors.primary
          : (_avatarDominantColor ?? colors.primary);
      final gradientBgColor = Color.alphaBlend(
        baseArtworkColor.withValues(alpha: isDark ? 0.20 : 0.12),
        colors.surface,
      );

      Widget buildBlurredImage({double? height}) {
        if (blurSourceUrl.isEmpty) {
          return Container(
            height: height ?? double.infinity,
            width: double.infinity,
            color: gradientBgColor,
          );
        }
        if (blurAmount <= 0) {
          return ColorFiltered(
            colorFilter: ColorFilter.matrix([
              brightness, 0, 0, 0, 0,
              0, brightness, 0, 0, 0,
              0, 0, brightness, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: AnymeXImage(
              imageUrl: blurSourceUrl,
              errorImage: blurFallbackUrl,
              radius: 0,
              fit: BoxFit.cover,
              width: double.infinity,
              height: height ?? double.infinity,
              color: blurColor,
            ),
          );
        }
        return isBaked
            ? BakedBlurImage(
                url: blurSourceUrl,
                fallback: blurFallbackUrl,
                saturation: 1.0,
                blurAmount: blurAmount,
                brightness: brightness,
                color: blurColor,
                fit: BoxFit.cover,
                height: height,
                width: double.infinity,
                fadeBottom: true,
                isMesh: isMesh,
              )
            : ColorFiltered(
                colorFilter: ColorFilter.matrix([
                  brightness, 0, 0, 0, 0,
                  0, brightness, 0, 0, 0,
                  0, 0, brightness, 0, 0,
                  0, 0, 0, 1, 0,
                ]),
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                      sigmaX: blurAmount, sigmaY: blurAmount),
                  child: AnymeXImage(
                    imageUrl: blurSourceUrl,
                    errorImage: blurFallbackUrl,
                    radius: 0,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: height ?? double.infinity,
                    color: blurColor,
                  ),
                ),
              );
      }

      final topBar = Positioned(
        top: MediaQuery.paddingOf(context).top + 12,
        left: 16,
        right: 16,
        child: ValueListenableBuilder<bool>(
          valueListenable: _showScrolledTitle,
          builder: (_, showTitle, __) => MediaHeaderTopBar(
            title: user.name ?? 'Guest',
            showTitle: showTitle,
            actions: [
              if (Get.isRegistered<CommentumService>())
                MediaHeaderTopBar.buildActionButton(
                  context: context,
                  icon: Icons.palette_outlined,
                  size: 16,
                  onTap: () => ClosetPage.push(context),
                ),
              MediaHeaderTopBar.buildActionButton(
                context: context,
                icon: Icons.emoji_events_outlined,
                onTap: () => LeaderboardSheet.show(context),
              ),
              MediaHeaderTopBar.buildActionButton(
                context: context,
                icon: Icons.more_horiz_rounded,
                onTap: () => showProfileOptionsSheet(context, user),
              ),
              MediaHeaderTopBar.buildActionButton(
                context: context,
                icon: Icons.close_rounded,
                onTap: Get.back,
              ),
            ],
          ),
        ),
      );

      if (blurScope == 2) {
        final washHeight = (MediaQuery.sizeOf(context).height * 0.48)
            .clamp(320.0, 520.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Container(
                color: gradientBgColor,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: washHeight,
              child: RepaintBoundary(
                child: buildBlurredImage(height: washHeight),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: washHeight + 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.30, 0.60, 0.85, 1.0],
                    colors: [
                      gradientBgColor.withValues(
                          alpha: isDark ? 0.30 : 0.10),
                      gradientBgColor.withValues(
                          alpha: isDark ? 0.55 : 0.25),
                      gradientBgColor.withValues(
                          alpha: isDark ? 0.85 : 0.65),
                      gradientBgColor,
                      gradientBgColor,
                    ],
                  ),
                ),
              ),
            ),
            content,
            topBar,
          ],
        );
      }

      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: buildBlurredImage(),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors.surface.withValues(alpha: 0.40),
                    colors.surface.withValues(alpha: 0.65),
                    colors.surface.withValues(alpha: 0.90),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          content,
          topBar,
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = getResponsiveValue(
      context,
      mobileValue: false,
      desktopValue: true,
    );

    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    final navItems = _profileNavItemsFor(serviceType);
    final ids = _visibleTabIds(serviceType);
    final activeIdx = ids.indexOf(_activeTabId(serviceType));

    final activeTabId = _activeTabId(serviceType);
    final showActivityFab = activeTabId == 1 &&
        serviceType.isAL &&
        serviceType.profileCapabilities.supportsPostActivity;

    return AnymeXScaffold(
      backgroundColor: Colors.transparent,
      extendBehindTitleBar: Platform.isWindows,
      extendBody: true,
      floatingActionButton: showActivityFab
          ? FloatingActionButton(
              onPressed: () => _showCreateActivitySheet(context),
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.edit_outlined),
            )
          : null,
      bottomNavigationBar: isDesktop || navItems.length <= 1
          ? null
          : ResponsiveNavBar(
              isDesktop: false,
              currentIndex: activeIdx < 0 ? 0 : activeIdx,
              items: navItems,
            ),
      body: _buildBody(context, isDesktop),
    );
  }

  void _showCreateActivitySheet(BuildContext context) {
    final composerKey = GlobalKey<ActivityComposerSheetState>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: context.theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return WillPopScope(
          onWillPop: () => confirmDiscardComposer(
            context,
            composerKey: composerKey,
            discardTitle: context.l10n.discardStatus,
            discardMessage:
                context.l10n.youHaveUnsentTextClosingNowWillLose,
          ),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
              left: 16,
              right: 16,
              top: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AnymeXText(
                      context.l10n.createStatus,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: context.theme.colorScheme.onSurface,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        final discard = await confirmDiscardComposer(
                          context,
                          composerKey: composerKey,
                          discardTitle: context.l10n.discardStatus,
                          discardMessage:
                              context.l10n.youHaveUnsentTextClosingNowWillLose,
                        );
                        if (discard && context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.only(
                    left: 12,
                    right: 12,
                    top: 8,
                    bottom: 12,
                  ),
                  decoration: BoxDecoration(
                    color: context.theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ActivityComposerSheet(
                    key: composerKey,
                    isModal: true,
                    hintText: context.l10n.whatsOnYourMind,
                    onSubmit: (text, {isPrivate = false}) async {
                      final anilistAuth = Get.find<AnilistAuth>();
                      try {
                        await anilistAuth.createActivity(text);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: AnymeXText(context.l10n.statusPostedSuccessfully),
                              backgroundColor: Colors.green,
                            ),
                          );
                          _fetchActivities(); // refresh listt
                        }
                        return true;
                      } catch (e) {
                        if (context.mounted) {
                          String errorMessage =
                              Get.context!.l10n.failedToPostStatus;
                          final errStr = e.toString();
                          if (errStr.contains('validation')) {
                            errorMessage =
                                'Failed: ${errStr.split('"text":[').last.split(']').first.replaceAll('"', '')}';
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: AnymeXText(errorMessage),
                              backgroundColor: context.theme.colorScheme.error,
                            ),
                          );
                        }
                        return false;
                      }
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildTabSlivers(BuildContext context, Profile user) {
    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    final activeId = _activeTabId(serviceType);
    Widget content;
    switch (activeId) {
      case 0:
        content = _buildOverviewTab(context, user);
        break;
      case 2:
        content = ProfileStatsTab(user: user);
        break;
      case 3:
        content = serviceType.isAL
            ? SocialTab(
                key: _socialTabKey,
                userId: int.tryParse(
                        Get.find<ServiceHandler>()
                                .profileData
                                .value
                                .id
                                ?.toString() ??
                            '0') ??
                    0,
                onCountsFetched: (followingCount, followersCount) {
                  final profile = Get.find<ServiceHandler>().profileData.value;
                  profile.following = followingCount;
                  profile.followers = followersCount;
                },
              )
            : ServiceSocialTab(
                serviceType: serviceType,
                user: user,
              );
        break;
      case 1:
        if (serviceType.isAL) {
          return _buildActivitySlivers(context);
        }
        content = ServiceActivityTab(
          serviceType: serviceType,
          user: user,
        );
        break;
      default:
        content = _buildOverviewTab(context, user);
    }
    final isDesktop = getResponsiveValue(
      context,
      mobileValue: false,
      desktopValue: true,
    );
    final maxW = (isDesktop && _selectedTab == 0) ? 1400.0 : 900.0;
    return [
      SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: content,
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildActivitySlivers(BuildContext context) {
    if (_activitiesLoading) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.0, vertical: 40),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        ),
      ];
    }

    final colors = context.colors;
    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AnymeXText(
                context.l10n.activity,
                size: 28,
                variant: TextVariant.bold,
                color: colors.onSurface,
              ),
              Material(
                color: colors.surfaceContainerHigh
                    .opaque(0.7, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _showFilterSheet(context),
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Icon(
                      Icons.filter_list_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnymeXSelectableGrid<String>(
            columns: 3,
            itemHeight: 44,
            spacing: 6,
            selectedValue: _activitySegment,
            onSelected: (value) => setState(() => _activitySegment = value),
            items: [
              AnymeXGridItem(value: 'all', label: context.l10n.all),
              const AnymeXGridItem(value: 'status', label: 'Status'),
              const AnymeXGridItem(value: 'posts', label: 'Posts'),
            ],
          ),
        ],
      ),
    );

    final filteredActivities = _activities.where((activity) {
      if (_activitySegment == 'status') {
        return activity.type == 'ANIME_LIST' || activity.type == 'MANGA_LIST';
      }
      if (_activitySegment == 'posts') {
        return activity.type == 'TEXT' || activity.type == 'MESSAGE';
      }
      return true;
    }).toList();

    if (filteredActivities.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  header,
                  PlaceholderTab(
                    title: context.l10n.activity,
                    subtitle: context.l10n.noRecentActivityFoundForSelected,
                    icon: IconlyLight.activity,
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                header,
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final activity = filteredActivities[index];
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ActivityCard(
                activity: activity,
                index: index,
                totalCount: filteredActivities.length,
                onDeleted: () => _handleActivityDeleted(activity),
                  onTap: () {
                    if (activity.type == 'ANIME_LIST') {
                      final media = Media(
                        id: activity.mediaId!.toString(),
                        title: activity.mediaTitle ?? '',
                        poster: activity.mediaCoverUrl ?? '',
                        serviceType: ServicesType.anilist,
                        mediaType: ItemType.anime,
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AnimeDetailsPage(
                            media: media,
                            tag: 'activity-${activity.id}',
                          ),
                        ),
                      );
                    } else if (activity.type == 'MANGA_LIST') {
                      final media = Media(
                        id: activity.mediaId!.toString(),
                        title: activity.mediaTitle ?? '',
                        poster: activity.mediaCoverUrl ?? '',
                        serviceType: ServicesType.anilist,
                        mediaType: ItemType.manga,
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MangaDetailsPage(
                            media: media,
                            tag: 'activity-${activity.id}',
                          ),
                        ),
                      );
                    } else {
                      showActivityDetailsSheet(context, activity);
                    }
                  },
                  onReplyTap: () {
                    showActivityDetailsSheet(context, activity);
                  },
              ),
            ),
          );
        }, childCount: filteredActivities.length),
      ),
    ];

    if (_loadingMoreActivities ||
        (!_hasMoreActivities && _activities.isNotEmpty)) {
      slivers.add(
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  if (_loadingMoreActivities)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  if (!_hasMoreActivities && _activities.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: AnymeXText(
                          context.l10n.noMoreActivities,
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 40)));
    }

    return slivers;
  }

  void _showFilterSheet(BuildContext context) {
    showActivityFilterSheet(
      context,
      activityFilters: _activityFilters,
      onApply: () => _fetchActivities(),
    );
  }

  void _handleActivityDeleted(AnilistActivity activity) {
    if (!mounted) return;
    setState(() {
      _activities.removeWhere((a) => a.id == activity.id);
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: AnymeXText(context.l10n.activityDeleted),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, Profile user) {
    final isDesktop = getResponsiveValue(
      context,
      mobileValue: false,
      desktopValue: true,
    );

    final hasAbout = (user.about != null && user.about!.trim().isNotEmpty) ||
        (user.aboutMarkdown != null && user.aboutMarkdown!.trim().isNotEmpty);

    Widget buildAboutSection({bool needsPadding = true}) {
      if (!hasAbout) return const SizedBox.shrink();
      final aboutText = (user.about?.trim().isNotEmpty ?? false)
          ? user.about!
          : (user.aboutMarkdown ?? '');
      return AboutSection(
        aboutText: aboutText,
        needsPadding: needsPadding,
        isDesktop: isDesktop,
        isExpanded: _isAboutExpanded,
        onToggle: () => setState(() => _isAboutExpanded = !_isAboutExpanded),
      );
    }

    final hasActivity =
        user.activityHistory != null && user.activityHistory!.isNotEmpty;

    Widget buildListStatusCard(
      BuildContext context, {
      required String title,
      required List<TypeStat> statuses,
      required int userId,
      required String userName,
      required bool isAnime,
    }) {
      return ListStatusCard(
        title: title,
        statuses: statuses,
        userId: userId,
        userName: userName,
        isAnime: isAnime,
      );
    }

    Widget buildActivitySection({bool needsPadding = true}) {
      if (!hasActivity) return const SizedBox.shrink();

      final handler = Get.find<ServiceHandler>();
      final serviceType = handler.serviceType.value;
      final showAnime = serviceType.supportsAnime;
      final showManga = serviceType.supportsManga;
      final animeList = handler.onlineService.animeList;
      final mangaList = handler.onlineService.mangaList;
      final animeStatuses = showAnime
          ? ['CURRENT', 'COMPLETED', 'PAUSED', 'DROPPED', 'PLANNING'].map((
              status,
            ) {
              return TypeStat(
                type: status,
                count: animeList
                    .where((e) => e.watchingStatus?.toUpperCase() == status)
                    .length,
                meanScore: 0,
                amount: 0,
              );
            }).toList()
          : const <TypeStat>[];

      final mangaStatuses = showManga
          ? ['CURRENT', 'COMPLETED', 'PAUSED', 'DROPPED', 'PLANNING'].map((
              status,
            ) {
              return TypeStat(
                type: status,
                count: mangaList
                    .where((e) => e.watchingStatus?.toUpperCase() == status)
                    .length,
                meanScore: 0,
                amount: 0,
              );
            }).toList()
          : const <TypeStat>[];

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: SectionHeader(
              title: context.l10n.activity,
              icon: IconlyLight.activity,
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: ActivityHeatmap(history: user.activityHistory!),
          ),
          if (animeStatuses.isNotEmpty) ...[
            const SizedBox(height: 20),
            Padding(
              padding: needsPadding
                  ? EdgeInsets.symmetric(horizontal: isDesktop ? 20.0 : 26.0)
                  : EdgeInsets.zero,
              child: buildListStatusCard(
                context,
                title: (serviceType.isSimkl || serviceType.isTrakt)
                    ? context.l10n.moviesList
                    : context.l10n.animeList,
                statuses: animeStatuses,
                userId: int.tryParse(user.id?.toString() ?? '0') ?? 0,
                userName: user.name ?? "User",
                isAnime: true,
              ),
            ),
          ],
          if (mangaStatuses.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: needsPadding
                  ? EdgeInsets.symmetric(horizontal: isDesktop ? 20.0 : 26.0)
                  : EdgeInsets.zero,
              child: buildListStatusCard(
                context,
                title: context.l10n.mangaList,
                statuses: mangaStatuses,
                userId: int.tryParse(user.id?.toString() ?? '0') ?? 0,
                userName: user.name ?? "User",
                isAnime: false,
              ),
            ),
          ],
        ],
      );
    }

    Widget buildFavouritesSection({bool needsPadding = true}) {
      final st = Get.find<ServiceHandler>().serviceType.value;
      if (st == ServicesType.kitsu ||
          st == ServicesType.trakt ||
          st == ServicesType.mangabaka) {
        return ServiceFavoritesSection(serviceType: st, user: user);
      }
      return FavoritesSection(user: user, needsPadding: needsPadding);
    }

    if (isDesktop) {
      final st = Get.find<ServiceHandler>().serviceType.value;
      final hasFavourites = st == ServicesType.kitsu ||
          st == ServicesType.trakt ||
          st == ServicesType.mangabaka ||
          (user.favourites?.anime.isNotEmpty ?? false) ||
          (user.favourites?.manga.isNotEmpty ?? false) ||
          (user.favourites?.characters.isNotEmpty ?? false) ||
          (user.favourites?.staff.isNotEmpty ?? false) ||
          (user.favourites?.studios.isNotEmpty ?? false);
      final hasRightColumn = hasActivity || hasFavourites;

      if (hasAbout && hasRightColumn) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: buildAboutSection(needsPadding: false),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildActivitySection(needsPadding: false),
                    buildFavouritesSection(needsPadding: false),
                    const SizedBox(height: 50),
                  ],
                ),
              ),
            ],
          ),
        );
      } else if (hasAbout) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: buildAboutSection(needsPadding: false),
        );
      } else if (hasRightColumn) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildActivitySection(needsPadding: false),
              buildFavouritesSection(needsPadding: false),
              const SizedBox(height: 50),
            ],
          ),
        );
      } else {
        return const SizedBox.shrink();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mobile stats ui
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: SectionHeader(title: context.l10n.stats, icon: IconlyLight.chart),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Container(
            decoration: BoxDecoration(
              color: context.theme.colorScheme.surfaceContainerLow.withOpacity(0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: context.theme.colorScheme.outlineVariant.withOpacity(
                  0.3,
                ),
              ),
            ),
            padding: const EdgeInsets.all(14),
            child: Builder(
              builder: (context) {
                final serviceType =
                    Get.find<ServiceHandler>().serviceType.value;
                final rows = <Widget>[
                  if (serviceType.supportsAnime) ...[
                    StatRow(
                      label: context.l10n.episodesWatched,
                      value: user.stats?.animeStats?.episodesWatched
                              ?.toString() ??
                          '0',
                      icon: IconlyLight.play,
                      compact: true,
                    ),
                    StatRow(
                      label: context.l10n.minutesWatched,
                      value:
                          user.stats?.animeStats?.minutesWatched?.toString() ??
                              '0',
                      icon: IconlyLight.timeCircle,
                      compact: true,
                    ),
                  ],
                  if (serviceType.supportsManga) ...[
                    StatRow(
                      label: context.l10n.chaptersRead,
                      value:
                          user.stats?.mangaStats?.chaptersRead?.toString() ??
                              '0',
                      icon: IconlyLight.paper,
                      compact: true,
                    ),
                    StatRow(
                      label: context.l10n.volumesRead,
                      value:
                          user.stats?.mangaStats?.volumesRead?.toString() ?? '0',
                      icon: IconlyLight.bookmark,
                      compact: true,
                    ),
                  ],
                ];
                return Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0) const Divider(height: 16, thickness: 0.4),
                      rows[i],
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Builder(
            builder: (context) {
              final serviceType = Get.find<ServiceHandler>().serviceType.value;
              final showAnime = serviceType.supportsAnime;
              final showManga = serviceType.supportsManga;
              return Row(
                children: [
                  if (showAnime)
                    Expanded(
                      child: ScoreCard(
                        label: (serviceType.isSimkl || serviceType.isTrakt)
                            ? 'Mean Score'
                            : context.l10n.animeScore,
                        value:
                            user.stats?.animeStats?.meanScore?.toString() ??
                                '0',
                        compact: true,
                      ),
                    ),
                  if (showAnime && showManga) const SizedBox(width: 8),
                  if (showManga)
                    Expanded(
                      child: ScoreCard(
                        label: context.l10n.mangaScore,
                        value:
                            user.stats?.mangaStats?.meanScore?.toString() ??
                                '0',
                        compact: true,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        buildActivitySection(),
        buildAboutSection(),
        buildFavouritesSection(),
        SizedBox(height: isDesktop ? 50 : 120),
      ],
    );
  }

  Widget _buildDesktopTabs(BuildContext context) {
    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    final ids = _visibleTabIds(serviceType);
    final navItems = _profileNavItemsFor(serviceType);
    final activeIdx = ids.indexOf(_activeTabId(serviceType));
    return ProfileDesktopTabs(
      labels: navItems.map((e) => e.label).toList(),
      selectedIndex: activeIdx < 0 ? 0 : activeIdx,
      onTabSelected: (i) {
        if (i >= 0 && i < ids.length) {
          setState(() => _selectedTab = ids[i]);
        }
      },
    );
  }
}
