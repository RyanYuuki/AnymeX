import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:anymex/widgets/common/navbar/navbar_styles.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:iconsax/iconsax.dart';

class SettingsNavBar extends StatefulWidget {
  const SettingsNavBar({super.key});

  @override
  State<SettingsNavBar> createState() => _SettingsNavBarState();
}

class _SettingsNavBarState extends State<SettingsNavBar> {
  final settings = Get.find<Settings>();
  int _previewTabIndex = 0;

  @override
  void initState() {
    super.initState();
    registerBuiltInNavBarStyles();
  }

  NavItem _buildPreviewNavItem(
    BuildContext context,
    String tabKey,
    bool isSimkl,
  ) {
    void onTap(int idx) => setState(() => _previewTabIndex = idx);
    return switch (tabKey) {
      'Home' => NavItem(
          unselectedIcon: IconlyLight.home,
          selectedIcon: IconlyBold.home,
          onTap: onTap,
          label: context.l10n.navHome,
        ),
      'Discover' => NavItem(
          unselectedIcon: Iconsax.discover_13,
          selectedIcon: Iconsax.discover5,
          onTap: onTap,
          label: context.l10n.navDiscover,
        ),
      'Search' => NavItem(
          unselectedIcon: IconlyLight.search,
          selectedIcon: IconlyBold.search,
          onTap: onTap,
          label: context.l10n.navSearch,
        ),
      'Library' => NavItem(
          unselectedIcon: HugeIcons.strokeRoundedLibrary,
          selectedIcon: HugeIcons.strokeRoundedLibrary,
          onTap: onTap,
          label: context.l10n.navLibrary,
        ),
      'History' => NavItem(
          unselectedIcon: Iconsax.clock,
          selectedIcon: Iconsax.clock5,
          onTap: onTap,
          label: context.l10n.navHistory,
        ),
      'Anime' => NavItem(
          unselectedIcon: Icons.movie_filter_outlined,
          selectedIcon: Icons.movie_filter_rounded,
          onTap: onTap,
          label: isSimkl ? context.l10n.navMovies : context.l10n.navAnime,
        ),
      'Manga' => NavItem(
          unselectedIcon: isSimkl ? Iconsax.monitor : Iconsax.book,
          selectedIcon: isSimkl ? Iconsax.monitor5 : Iconsax.book,
          onTap: onTap,
          label: isSimkl ? context.l10n.navSeries : context.l10n.navManga,
        ),
      'Novel' => NavItem(
          unselectedIcon: Icons.auto_stories_outlined,
          selectedIcon: Icons.auto_stories_rounded,
          onTap: onTap,
          label: context.l10n.navNovel,
        ),
      'Extensions' => NavItem(
          unselectedIcon: Icons.extension_outlined,
          selectedIcon: Icons.extension_rounded,
          onTap: onTap,
          label: context.l10n.navExtensions,
        ),
      'Stats' => NavItem(
          unselectedIcon: IconlyLight.chart,
          selectedIcon: IconlyBold.chart,
          onTap: onTap,
          label: context.l10n.navStats,
        ),
      _ => NavItem(
          unselectedIcon: IconlyLight.home,
          selectedIcon: IconlyBold.home,
          onTap: onTap,
          label: tabKey,
        ),
    };
  }

  Widget _buildLiveNavBar(BuildContext context) {
    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    final isSimkl = serviceType == ServicesType.simkl ||
        serviceType == ServicesType.trakt;
    final tabs = settings.navigationTabOrder;
    final previewItems = tabs
        .map((tab) => _buildPreviewNavItem(context, tab, isSimkl))
        .toList();
    return NavBarRegistry.buildByIndex(
      context: context,
      index: settings.navBarStyle,
      props: NavBarProps(
        items: previewItems,
        currentIndex: _previewTabIndex.clamp(0, previewItems.length - 1),
        isDesktop: false,
        margin: EdgeInsets.only(
          bottom: settings.bottomNavBarMargin,
          left: 32,
          right: 32,
          top: 10,
        ),
      ),
    );
  }

  void _showReorderTabsDialog(BuildContext context) {
    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    final isSimkl = serviceType == ServicesType.simkl;
    final isOffline = serviceType == ServicesType.offline;
    final isLegacy = settings.useLegacyNavbar;
    final allPossibleTabs = isOffline
        ? [
            'Home',
            'Anime',
            'Manga',
            'Novel',
            'Library',
            'Stats',
            'Extensions',
          ]
        : (isLegacy
            ? [
                'Home',
                'Anime',
                'Manga',
                'Novel',
                'Library',
                'Stats',
                'Extensions',
              ]
            : [
                'Home',
                'Discover',
                'Library',
                'History',
                'Stats',
                'Extensions',
              ]);
    final visibleTabs = settings.navigationTabOrder
        .where((t) => allPossibleTabs.contains(t))
        .toList();
    final hiddenTabs =
        allPossibleTabs.where((t) => !visibleTabs.contains(t)).toList();

    const tabIcons = {
      'Home': Icons.home_rounded,
      'Discover': Iconsax.discover_13,
      'Anime': Icons.movie_rounded,
      'Manga': Icons.menu_book_rounded,
      'Novel': Icons.auto_stories_rounded,
      'Library': Icons.video_library_rounded,
      'History': Iconsax.clock,
      'Stats': IconlyBold.chart,
      'Extensions': Icons.extension_rounded,
    };

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final theme = Theme.of(context);
            return AnymeXDialog(
              title: context.l10n.reorderNavigationTabs,
              contentWidget: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: AnymeXText(
                          context.l10n.visibleTabs,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (visibleTabs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: AnymeXText(context.l10n.noVisibleTabs),
                        )
                      else
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: visibleTabs.length,
                          onReorder: (oldIndex, newIndex) {
                            setDialogState(() {
                              if (newIndex > oldIndex) newIndex--;
                              final item = visibleTabs.removeAt(oldIndex);
                              visibleTabs.insert(newIndex, item);
                            });
                          },
                          proxyDecorator: (child, index, animation) {
                            return AnimatedBuilder(
                              animation: animation,
                              builder: (context, _) {
                                final t =
                                    Curves.easeOut.transform(animation.value);
                                return Transform.scale(
                                  scale: 1.0 + (0.03 * t),
                                  child: Material(
                                    color: Colors.transparent,
                                    elevation: 6 * t,
                                    borderRadius: BorderRadius.circular(14),
                                    shadowColor: theme.colorScheme.primary
                                        .opaque(0.3, iReallyMeanIt: true),
                                    child: child,
                                  ),
                                );
                              },
                              child: child,
                            );
                          },
                          itemBuilder: (context, i) {
                            final tab = visibleTabs[i];
                            return Container(
                              key: ValueKey(tab),
                              width: double.infinity,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.only(left: 12, right: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                leading: Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary
                                        .opaque(0.12, iReallyMeanIt: true),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: AnymeXText(
                                    '${i + 1}',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Icon(
                                      tabIcons[tab] ?? Icons.circle_outlined,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                    AnymeXText(
                                      isSimkl
                                          ? (tab == 'Anime'
                                              ? 'Movies'
                                              : (tab == 'Manga'
                                                  ? 'Series'
                                                  : tab))
                                          : tab,
                                      variant: TextVariant.semiBold,
                                    ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                          Icons.visibility_off_rounded,
                                          size: 20),
                                      color: theme.colorScheme.error,
                                      onPressed: () {
                                        if (visibleTabs.length <= 2) {
                                          snackBar(context
                                              .l10n.atLeast2TabsMustRemain);
                                          return;
                                        }
                                        setDialogState(() {
                                          visibleTabs.remove(tab);
                                          hiddenTabs.add(tab);
                                        });
                                      },
                                    ),
                                    ReorderableDragStartListener(
                                      index: i,
                                      child: Icon(
                                        Icons.drag_indicator_rounded,
                                        color: theme
                                            .colorScheme.onSurfaceVariant
                                            .opaque(0.6, iReallyMeanIt: true),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: AnymeXText(
                          context.l10n.hiddenTabs,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (hiddenTabs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: AnymeXText(
                            context.l10n.noHiddenTabs,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant
                                  .opaque(0.6, iReallyMeanIt: true),
                              fontSize: 13,
                            ),
                          ),
                        )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: hiddenTabs.length,
                          itemBuilder: (context, i) {
                            final tab = hiddenTabs[i];
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHigh
                                    .opaque(0.5, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.only(left: 12, right: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                title: Row(
                                  children: [
                                    Icon(
                                      tabIcons[tab] ?? Icons.circle_outlined,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant
                                          .opaque(0.6, iReallyMeanIt: true),
                                    ),
                                    const SizedBox(width: 10),
                                    AnymeXText(
                                      isSimkl
                                          ? (tab == 'Anime'
                                              ? 'Movies'
                                              : (tab == 'Manga'
                                                  ? 'Series'
                                                  : tab))
                                          : tab,
                                      variant: TextVariant.semiBold,
                                      color: theme.colorScheme.onSurface
                                          .opaque(0.6, iReallyMeanIt: true),
                                    ),
                                  ],
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.visibility_rounded,
                                      size: 20),
                                  color: theme.colorScheme.primary,
                                  onPressed: () {
                                    setDialogState(() {
                                      hiddenTabs.remove(tab);
                                      visibleTabs.add(tab);
                                    });
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              confirmText: context.l10n.save,
              onConfirm: () {
                settings.navigationTabOrder = visibleTabs;
                setState(() {});
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.navBar,
      body: Builder(
        builder: (ctx) => Stack(
          children: [
            SingleChildScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                16.0,
                AnymeXHeaderScope.of(ctx),
                16.0,
                116.0,
              ),
              child: Obx(
                () {
                  final activeIndex = settings.navBarStyle;
                  final tabs = settings.navigationTabOrder;
                  final activeDefault = tabs.contains(settings.defaultHomeTab)
                      ? settings.defaultHomeTab
                      : tabs.first;
                  final isWideScreen = MediaQuery.sizeOf(context).width > 600;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnymeXSectionBuilder(
                        title: context.l10n.navBar,
                        children: [
                          AnymeXTile.pills<int>(
                            icon: Iconsax.category,
                            title: context.l10n.presetStyle,
                            value: NavStyleVariant.values
                                .indexWhere((v) => v.index == activeIndex)
                                .clamp(0, NavStyleVariant.values.length - 1),
                            options: [
                              for (var i = 0;
                                  i < NavStyleVariant.values.length;
                                  i++)
                                i,
                            ],
                            optionLabelTransformer: (i) =>
                                NavBarRegistry.getByIndex(
                                        NavStyleVariant.values[i].index)
                                    .displayName,
                            onChanged: (i) => settings.navBarStyle =
                                NavStyleVariant.values[i].index,
                            expand: false,
                            wrap: true,
                            pillStyle: PillStyle.expressiveAlt,
                          ),
                          if (isWideScreen)
                            AnymeXTile.pills<bool>(
                              icon: Icons.view_quilt_rounded,
                              title: 'Desktop Orientation',
                              value: settings.desktopVerticalNavBar,
                              options: const [true, false],
                              optionLabelTransformer: (isVertical) =>
                                  isVertical ? 'Vertical' : 'Horizontal',
                              onChanged: (isVertical) =>
                                  settings.desktopVerticalNavBar = isVertical,
                            ),
                          AnymeXTile.pills<bool>(
                            icon: Icons.view_sidebar_rounded,
                            title: context.l10n.navBarLayout,
                            value: settings.useLegacyNavbar,
                            options: const [false, true],
                            optionLabelTransformer: (isLegacy) => isLegacy
                                ? context.l10n.navLayoutLegacy
                                : context.l10n.navLayoutModern,
                            optionDescriptionTransformer: (isLegacy) => isLegacy
                                ? context.l10n.navLayoutLegacyDesc
                                : context.l10n.navLayoutModernDesc,
                            onChanged: (isLegacy) {
                              settings.useLegacyNavbar = isLegacy;
                            },
                          ),
                          AnymeXTile(
                            icon: Icons.reorder_rounded,
                            title: context.l10n.reorderNavigationTabs,
                            subtitle:
                                context.l10n.dragAndDropToReorderNavigation,
                            onTap: () => _showReorderTabsDialog(context),
                          ),
                          AnymeXTile.pills<String>(
                            icon: Icons.home_outlined,
                            title: context.l10n.defaultHomeTab,
                            value: activeDefault,
                            options: tabs,
                            wrap: true,
                            expand: false,
                            pillStyle: PillStyle.expressive,
                            optionLabelTransformer: (tab) => tab,
                            onChanged: (tab) {
                              settings.defaultHomeTab = tab;
                            },
                          ),
                          AnymeXTile.toggle(
                            icon: Icons.colorize,
                            title: context.l10n.translucentNav,
                            subtitle:
                                context.l10n.enableTranslucentNavigationBar,
                            value: settings.transculentBar,
                            onChanged: (val) => settings.transculentBar = val,
                          ),
                          AnymeXTile.toggle(
                            icon: Icons.compress_rounded,
                            title: 'Scroll Collapse Animation',
                            subtitle:
                                'Collapse navigation bar into a compact continue pill while scrolling',
                            value: settings.navBarCollapseAnimation,
                            onChanged: (val) =>
                                settings.navBarCollapseAnimation = val,
                          ),
                          PlatformBuilder(
                            androidBuilder: AnymeXTile.slider(
                              icon: Icons.margin_rounded,
                              title: context.l10n.bottomNavBarMargin,
                              subtitle: context.l10n
                                  .adjustHorizontalMarginOfBottomNavigation,
                              value: settings.bottomNavBarMargin,
                              min: 0,
                              max: 100,
                              divisions: 100,
                              onChanged: (v) => settings.bottomNavBarMargin = v,
                            ),
                            desktopBuilder: AnymeXTile.slider(
                              icon: Icons.margin_rounded,
                              title: context.l10n.bottomNavBarMargin,
                              subtitle: context
                                  .l10n.adjustBottomBarMarginMediaDetails,
                              value: settings.bottomNavBarMargin,
                              min: 0,
                              max: 100,
                              divisions: 100,
                              onChanged: (v) => settings.bottomNavBarMargin = v,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Obx(() => _buildLiveNavBar(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
