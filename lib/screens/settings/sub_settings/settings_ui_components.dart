import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/library/widgets/history_model.dart';
import 'package:anymex/screens/settings/widgets/history_card_gate.dart';
import 'package:anymex/screens/settings/widgets/history_card_selector.dart';
import 'package:anymex/screens/settings/widgets/navbar_selector.dart';
import 'package:anymex/utils/fallback/fallback_anime.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/carousel/carousel_style_registry.dart';
import 'package:anymex/widgets/common/carousel/carousel_types.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:anymex/widgets/common/navbar/navbar_styles.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsUiComponents extends StatefulWidget {
  const SettingsUiComponents({super.key});

  @override
  State<SettingsUiComponents> createState() => _SettingsUiComponentsState();
}

class _SettingsUiComponentsState extends State<SettingsUiComponents> {
  final settings = Get.find<Settings>();
  int _selectedTab = 0;
  int _navPreviewTabIndex = 0;
  double _dragDistance = 0.0;
  final Map<int, int> _previewIndices = {};

  List<Media> get _sampleHeroMedia => trendingAnimes.take(5).toList();
  List<HistoryModel> get _sampleHistoryCards =>
      HistoryCardSelector.sampleDataList;
  List<NavItem> get _navPreviewItems => NavBarStyleSelector.previewItems;

  @override
  void initState() {
    super.initState();
    registerBuiltInNavBarStyles();
  }

  int _previewIndexFor(int tab, int appliedIndex, int itemCount) {
    return (_previewIndices[tab] ?? appliedIndex).clamp(0, itemCount - 1);
  }

  void _setPreviewIndex(int tab, int index) {
    setState(() => _previewIndices[tab] = index);
  }

  ({
    int itemCount,
    int appliedIndex,
    ValueChanged<int> onApply,
  }) _activeTabMeta() {
    return switch (_selectedTab) {
      0 => (
          itemCount: 2,
          appliedIndex: settings.tileStyle,
          onApply: (i) => settings.tileStyle = i,
        ),
      1 => (
          itemCount: HistoryCardStyle.values.length,
          appliedIndex: settings.historyCardStyle,
          onApply: (i) => settings.historyCardStyle = i,
        ),
      2 => (
          itemCount: CarouselStyleRegistry.styles.length,
          appliedIndex:
              CarouselStyleRegistry.normalizeIndex(settings.carouselStyle),
          onApply: (i) => settings.carouselStyle = i,
        ),
      _ => (
          itemCount: NavStyleVariant.values.length,
          appliedIndex: settings.navBarStyle,
          onApply: (i) =>
              settings.navBarStyle = NavStyleVariant.values[i].index,
        ),
    };
  }

  Widget _buildSectionPicker({
    required int tabIndex,
    required int itemCount,
    required int appliedIndex,
    required String Function(int index) labelFor,
    required String Function(int index) descriptionFor,
    required Widget Function(int index) previewBuilder,
    bool interactivePreview = false,
  }) {
    final colors = context.colors;
    final activeIndex = _previewIndexFor(tabIndex, appliedIndex, itemCount);

    void step(int delta) {
      final next = (activeIndex + delta + itemCount) % itemCount;
      _setPreviewIndex(tabIndex, next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) {
            _dragDistance += d.primaryDelta ?? 0;
          },
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v < -200 || _dragDistance < -40) {
              step(1);
            } else if (v > 200 || _dragDistance > 40) {
              step(-1);
            }
            _dragDistance = 0.0;
          },
          onHorizontalDragCancel: () => _dragDistance = 0.0,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest
                  .opaque(0.25, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(24),
            ),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                child: KeyedSubtree(
                  key: ValueKey<String>('${tabIndex}_$activeIndex'),
                  child: IgnorePointer(
                    ignoring: !interactivePreview,
                    child: previewBuilder(activeIndex),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        AnymeXSelectableGrid<int>(
          columns: 2,
          spacing: 6,
          runSpacing: 6,
          itemHeight: 46,
          unselectedRadius: 14,
          selectedRadius: 999,
          selectedValue: activeIndex,
          onSelected: (i) => _setPreviewIndex(tabIndex, i),
          items: [
            for (var i = 0; i < itemCount; i++)
              AnymeXGridItem<int>(
                value: i,
                label: labelFor(i),
                icon: i == activeIndex ? Icons.check_rounded : Icons.add_rounded,
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest
                .opaque(0.22, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(18),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: AnymeXText(
              descriptionFor(activeIndex),
              key: ValueKey<String>('desc_${tabIndex}_$activeIndex'),
              size: 13,
              maxLines: 3,
              textAlign: TextAlign.center,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab(BuildContext context, bool desktop) {
    final cardWidth = desktop ? 360.0 : 300.0;

    return _buildSectionPicker(
      tabIndex: 1,
      itemCount: HistoryCardStyle.values.length,
      appliedIndex: settings.historyCardStyle,
      labelFor: (i) => HistoryCardStyle.values[i].displayName,
      descriptionFor: (i) => HistoryCardStyle.values[i].description,
      previewBuilder: (i) {
        final style = HistoryCardStyle.values[i];
        return SizedBox(
          height: getHistoryCardHeight(style, context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _sampleHistoryCards.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) => SizedBox(
              width: cardWidth,
              child: HistoryCardGate(
                data: _sampleHistoryCards[index],
                cardStyle: style,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCarouselTab(BuildContext context) {
    return _buildSectionPicker(
      tabIndex: 2,
      itemCount: CarouselStyleRegistry.styles.length,
      appliedIndex:
          CarouselStyleRegistry.normalizeIndex(settings.carouselStyle),
      labelFor: (i) => CarouselStyleRegistry.styles[i].name,
      descriptionFor: (i) => CarouselStyleRegistry.styles[i].description,
      previewBuilder: (i) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: CarouselStyleRegistry.build(
          selectedIndex: i,
          data: _sampleHeroMedia,
          carouselType: CarouselType.anime,
        ),
      ),
    );
  }

  Widget _buildNavBarTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionPicker(
          tabIndex: 3,
          interactivePreview: true,
          itemCount: NavStyleVariant.values.length,
          appliedIndex: settings.navBarStyle,
          labelFor: (i) =>
              NavBarRegistry.getByIndex(NavStyleVariant.values[i].index)
                  .displayName,
          descriptionFor: (i) =>
              NavBarRegistry.getByIndex(NavStyleVariant.values[i].index)
                  .description,
          previewBuilder: (i) {
            final previewItems = _navPreviewItems
                .map((item) => NavItem(
                      selectedIcon: item.selectedIcon,
                      unselectedIcon: item.unselectedIcon,
                      label: item.label,
                      iconSize: item.iconSize,
                      altIcon: item.altIcon,
                      onTap: (idx) => setState(() => _navPreviewTabIndex = idx),
                    ))
                .toList();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: NavBarRegistry.buildByIndex(
                context: context,
                index: NavStyleVariant.values[i].index,
                props: NavBarProps(
                  items: previewItems,
                  currentIndex:
                      _navPreviewTabIndex.clamp(0, previewItems.length - 1),
                  isDesktop: false,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Obx(() {
          final currentTileStyle =
              settings.tileStyle == 1 ? TileStyle.modern : TileStyle.classic;
          return AnymeXSectionBuilder(
            margin: EdgeInsets.zero,
            style: currentTileStyle,
            children: [
              AnymeXTile.toggle(
                icon: Icons.compress_rounded,
                title: 'Scroll Collapse Animation',
                subtitle:
                    'Collapse navigation bar into a compact continue pill while scrolling',
                value: settings.navBarCollapseAnimation,
                style: currentTileStyle,
                onChanged: (val) => settings.navBarCollapseAnimation = val,
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildTilesTab(BuildContext context) {
    final sampleItems = [
      (
        title: context.l10n.labelAppearance,
        subtitle: context.l10n.themeDarkModeLayoutStyling,
        icon: Icons.palette_outlined,
      ),
      (
        title: context.l10n.playerControls,
        subtitle: context.l10n.gesturesSubtitlesVideoSettings,
        icon: Icons.play_circle_outline_rounded,
      ),
    ];

    final labels = [
      context.l10n.tileStyleClassic,
      context.l10n.tileStyleM3Expressive,
    ];
    final descriptions = [
      'Original AnymeX borderless list tiles',
      context.l10n.tileStyleM3ExpressiveDesc,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTileIconShapeSection(context),
        _buildSectionPicker(
          tabIndex: 0,
          itemCount: 2,
          appliedIndex: settings.tileStyle,
          labelFor: (i) => labels[i],
          descriptionFor: (i) => descriptions[i],
          previewBuilder: (i) => AnymeXTileBuilder(
            items: sampleItems,
            getTitle: (item) => item.title,
            getSubtitle: (item) => item.subtitle,
            getIcon: (item) => item.icon,
            showChevron: (_) => true,
            isSelection: false,
            style: i == 1 ? TileStyle.modern : TileStyle.classic,
            onItemPressed: (_) {},
          ),
        ),
        const SizedBox(height: 20),
        _buildNestedHeaderBackStyleSection(context),
      ],
    );
  }

  void _showTileIconShapeDialog(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width > 600;

    AnymeXDialog(
      title: context.l10n.tileIconShapes,
      showCancelButton: false,
      confirmText: context.l10n.done,
      width: desktop ? 520.0 : MediaQuery.sizeOf(context).width * 0.92,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      onConfirm: () {},
      contentWidget: Obx(() {
        final currentShape = settings.tileIconShape;
        final currentTileStyle =
            settings.tileStyle == 1 ? TileStyle.modern : TileStyle.classic;

        return AnymeXSectionBuilder(
          margin: EdgeInsets.zero,
          style: currentTileStyle,
          children: List.generate(totalTileIconShapes, (i) {
            final isSelected = currentShape == i;
            return AnymeXTile.radio(
              icon: getTileIconShapeIcon(i),
              iconShape: getTileIconShapeKind(i),
              title: getTileIconShapeName(i),
              subtitle: getTileIconShapeDescription(i),
              selected: isSelected,
              style: currentTileStyle,
              onTap: () {
                settings.tileIconShape = i;
              },
            );
          }),
        );
      }),
    ).show(context);
  }

  Widget _buildTileIconShapeSection(BuildContext context) {
    final colors = context.colors;
    final currentTileStyle =
        settings.tileStyle == 1 ? TileStyle.modern : TileStyle.classic;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      child: AnymeXSectionBuilder(
        title: 'App Shape',
        style: currentTileStyle,
        children: [
          AnymeXTile(
            icon: getTileIconShapeIcon(settings.tileIconShape),
            iconShape: getAppAccentShapeKind(),
            title: 'Accent Shape',
            subtitle:
                '${getTileIconShapeName(settings.tileIconShape)} • Tiles, badges, player & sheets',
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.primary.opaque(0.12, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnymeXText(
                    getTileIconShapeName(settings.tileIconShape),
                    size: 11.5,
                    variant: TextVariant.semiBold,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
            style: currentTileStyle,
            onTap: () => _showTileIconShapeDialog(context),
          ),
        ],
      ),
    );
  }

  Widget _buildNestedHeaderBackStyleSection(BuildContext context) {
    final isOutside = settings.nestedHeaderBackOutside;
    final colors = context.colors;
    final shapeKind = getTileIconShapeKind(settings.tileIconShape);

    return AnymeXSectionBuilder(
      title: 'Nested Header',
      children: [
        AnymeXTile.radio(
          icon: Icons.circle_outlined,
          iconShape: shapeKind,
          iconColor: !isOutside ? colors.primary : colors.onSurfaceVariant,
          title: 'Inside',
          subtitle: 'Back button inside the title pill',
          selected: !isOutside,
          onTap: () => settings.nestedHeaderBackOutside = false,
        ),
        AnymeXTile.radio(
          icon: Icons.arrow_back_ios_rounded,
          iconShape: shapeKind,
          iconColor: isOutside ? colors.primary : colors.onSurfaceVariant,
          title: 'Outside',
          subtitle: 'Back button next to the title pill',
          selected: isOutside,
          onTap: () => settings.nestedHeaderBackOutside = true,
        ),
      ],
    );
  }

  Widget _buildFloatingApplyButton(BuildContext context) {
    final colors = context.colors;
    final meta = _activeTabMeta();
    final previewIdx = _previewIndexFor(
      _selectedTab,
      meta.appliedIndex,
      meta.itemCount,
    );
    final isApplied = previewIdx == meta.appliedIndex;

    return SizedBox(
      height: 52,
      child: AnymeXContainerButton(
        borderRadius: BorderRadius.circular(26),
        color: isApplied
            ? colors.surfaceContainerHighest.opaque(0.75, iReallyMeanIt: true)
            : colors.primary,
        border: BorderSide.none,
        onTap: isApplied
            ? () {}
            : () {
                meta.onApply(previewIdx);
                setState(() {});
              },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isApplied ? Icons.check_rounded : Icons.done_all_rounded,
              size: 18,
              color: isApplied ? colors.onSurfaceVariant : colors.onPrimary,
            ),
            const SizedBox(width: 8),
            AnymeXText(
              isApplied ? context.l10n.currentStyle : context.l10n.useThisStyle,
              size: 14.5,
              variant: TextVariant.bold,
              color: isApplied ? colors.onSurfaceVariant : colors.onPrimary,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width > 600;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.uiComponents,
      body: Builder(
        builder: (ctx) => Stack(
          children: [
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.80, 0.94, 1.0],
                colors: [
                  Colors.white,
                  Colors.white,
                  Color(0x55FFFFFF),
                  Colors.transparent,
                ],
              ).createShader(bounds),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  16.0,
                  AnymeXHeaderScope.of(ctx),
                  16.0,
                  92.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnymeXTabBar(
                      selectTabs: [
                        'General',
                        context.l10n.history,
                        context.l10n.carousel,
                        context.l10n.navBar,
                      ],
                      icons: const [
                        Icons.tune_rounded,
                        Icons.history_rounded,
                        Icons.view_carousel_rounded,
                        Icons.navigation_rounded,
                      ],
                      selectedIndex: _selectedTab,
                      onTabSelected: (idx) =>
                          setState(() => _selectedTab = idx),
                      theme: AnymeXTabBarTheme.expandingCapsule,
                      size: AnymeXTabBarSize.m,
                    ),
                    const SizedBox(height: 16),
                    Obx(
                      () => switch (_selectedTab) {
                        0 => _buildTilesTab(context),
                        1 => _buildHistoryTab(context, desktop),
                        2 => _buildCarouselTab(context),
                        _ => _buildNavBarTab(context),
                      },
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Obx(() => _buildFloatingApplyButton(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
