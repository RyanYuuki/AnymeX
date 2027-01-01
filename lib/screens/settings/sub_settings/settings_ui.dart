import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/settings/sub_settings/card_customizer_page.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_blur.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_components.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_details.dart';
import 'package:anymex/screens/settings/widgets/ui_scale_setting_card.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:iconsax/iconsax.dart';

class SettingsUi extends StatefulWidget {
  const SettingsUi({super.key});

  @override
  State<SettingsUi> createState() => _SettingsUiState();
}

class _SettingsUiState extends State<SettingsUi> {
  final settings = Get.find<Settings>();

  void handleSliderChange(String property, double value) {
    switch (property) {
      case 'glowMultiplier':
        settings.glowMultiplier = value;
        break;
      case 'radiusMultiplier':
        settings.radiusMultiplier = value;
        break;
      case 'blurMultiplier':
        settings.blurMultiplier = value;
        break;
      case 'cardRoundness':
        settings.cardRoundness = value;
        break;
      case 'bottomNavBarMargin':
        settings.bottomNavBarMargin = value;
        break;
      case 'animation':
        settings.animationDuration = value.toInt();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.interfaceLayout,
      body: Builder(
          builder: (ctx) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
                child: Obx(
                  () => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXSectionBuilder(
                        title: context.l10n.interfaceStyling,
                        children: [
                          AnymeXTile(
                            icon: HugeIcons.strokeRoundedShapes,
                            title: context.l10n.uiComponents,
                            subtitle:
                                context.l10n.customizeHistoryCardCarouselNav,
                            onTap: () =>
                                navigate(() => const SettingsUiComponents()),
                          ),
                          AnymeXTile(
                            icon: Icons.tune_rounded,
                            title: context.l10n.cardCustomizer,
                            subtitle: context
                                .l10n.customizeCarouselCardStylesGeometry,
                            onTap: () =>
                                navigate(() => const CardCustomizerPage()),
                          ),
                          AnymeXTile(
                            icon: HugeIcons.strokeRoundedPlaySquare,
                            title: context.l10n.detailsPage,
                            subtitle: context
                                .l10n.configurePosterBlurScopeTintBackdrop,
                            onTap: () =>
                                navigate(() => const SettingsUiDetails()),
                          ),
                          AnymeXTile(
                            icon: Icons.blur_on_rounded,
                            title: 'Blur Control',
                            subtitle:
                                'Enable, disable, and adjust dialog and sheet blur',
                            onTap: () => navigate(() => const SettingsUiBlur()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const UiScaleSettingCard(),
                      const SizedBox(height: 12),
                      AnymeXSectionBuilder(
                        title: context.l10n.navigationHomeLayout,
                        children: [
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
                          Builder(builder: (context) {
                            final tabs = settings.navigationTabOrder;
                            final activeDefault =
                                tabs.contains(settings.defaultHomeTab)
                                    ? settings.defaultHomeTab
                                    : tabs.first;
                            return AnymeXTile.pills<String>(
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
                            );
                          }),
                          AnymeXTile.toggle(
                            icon: Icons.colorize,
                            title: context.l10n.translucentNav,
                            subtitle:
                                context.l10n.enableTranslucentNavigationBar,
                            value: settings.transculentBar,
                            onChanged: (val) {
                              settings.transculentBar = val;
                            },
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
                              onChanged: (value) => handleSliderChange(
                                  'bottomNavBarMargin', value),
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
                              onChanged: (value) => handleSliderChange(
                                  'bottomNavBarMargin', value),
                            ),
                          ),
                          AnymeXTile.toggle(
                            icon: Icons.view_headline_rounded,
                            title: context.l10n.useLegacyHeader,
                            subtitle:
                                context.l10n.enableClassicSimpleHeaderStyleOn,
                            value: settings.useLegacyHeader,
                            onChanged: (val) {
                              settings.useLegacyHeader = val;
                            },
                          ),
                          AnymeXTile.toggle(
                            icon: Icons.play_circle_outline_rounded,
                            title: context.l10n.showContinueWatchingOnHome,
                            subtitle: context.l10n.displayAContinueWatchingBar,
                            value: settings.showHomeContinueWatching.value,
                            onChanged: (e) {
                              settings.saveShowHomeContinueWatching(e);
                            },
                          ),
                          if (settings.showHomeContinueWatching.value)
                            AnymeXTile.toggle(
                              icon: Icons.visibility_off_outlined,
                              title: context.l10n.hideWatchedContinueWatching,
                              subtitle:
                                  context.l10n.hideEpisodesThatReachedMarkAs,
                              value: settings.hideWatchedContinueWatching.value,
                              onChanged: (e) {
                                settings.saveHideWatchedContinueWatching(e);
                              },
                            ),
                        ],
                      ),
                      AnymeXSectionBuilder(
                        title: context.l10n.motionDisplay,
                        children: [
                          AnymeXTile.toggle(
                            icon: HugeIcons.strokeRoundedBounceRight,
                            title: context.l10n.enableAnimation,
                            subtitle: context
                                .l10n.enableAnimationOnCarouselsForSmooth,
                            value: settings.enableAnimation,
                            onChanged: (val) {
                              settings.enableAnimation = val;
                            },
                          ),
                          if (Platform.isAndroid || Platform.isIOS)
                            AnymeXTile.toggle(
                              icon: Icons.fullscreen_rounded,
                              title: context.l10n.immersiveMode,
                              subtitle: context
                                  .l10n.hideSystemStatusAndNavigationBars,
                              value: settings.enableImmersiveMode,
                              onChanged: (val) {
                                settings.enableImmersiveMode = val;
                              },
                            ),
                        ],
                      ),
                      AnymeXSectionBuilder(
                        title: context.l10n.visualEffectsTuning,
                        children: [
                          AnymeXTile.slider(
                            icon: HugeIcons.strokeRoundedLighthouse,
                            title: context.l10n.glowMultiplier,
                            subtitle: context.l10n.adjustElementGlowIntensity,
                            value: settings.glowMultiplier,
                            min: 0,
                            max: 5.0,
                            onChanged: (value) =>
                                handleSliderChange('glowMultiplier', value),
                          ),
                          AnymeXTile.slider(
                            icon: HugeIcons.strokeRoundedRadius,
                            title: context.l10n.radiusMultiplier,
                            subtitle: context.l10n.adjustCornerRadiusOfElements,
                            value: settings.radiusMultiplier,
                            min: 0,
                            max: 3.0,
                            onChanged: (value) =>
                                handleSliderChange('radiusMultiplier', value),
                          ),
                          AnymeXTile.slider(
                            icon: HugeIcons.strokeRoundedRadius,
                            title: context.l10n.blurMultiplier,
                            subtitle: context.l10n.adjustGlowBlurIntensity,
                            value: settings.blurMultiplier,
                            min: 0,
                            max: 5.0,
                            onChanged: (value) =>
                                handleSliderChange('blurMultiplier', value),
                          ),
                          AnymeXTile.slider(
                            icon: HugeIcons.strokeRoundedRadius,
                            title: context.l10n.cardRoundness,
                            subtitle:
                                context.l10n.adjustRoundnessOfAllMediaCards,
                            value: settings.cardRoundness,
                            min: 0,
                            max: 5.0,
                            onChanged: (value) =>
                                handleSliderChange('cardRoundness', value),
                          ),
                          AnymeXTile.slider(
                            icon: HugeIcons.strokeRoundedRadius,
                            title: context.l10n.cardAnimationDuration,
                            subtitle: context.l10n.adjustCardAnimationSpeed,
                            value: settings.animationDuration.toDouble(),
                            min: 0,
                            max: 1000,
                            divisions: 10,
                            valueTransformer: (v) => "${v.toInt()}ms",
                            onChanged: (value) =>
                                handleSliderChange('animation', value),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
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
                'Extensions'
              ]
            : [
                'Home',
                'Discover',
                'Library',
                'History',
                'Stats',
                'Extensions'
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
                                        .withOpacity(0.3),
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
                                        .withOpacity(0.12),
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
                                            .withOpacity(0.6),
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
                                  .withOpacity(0.6),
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
                                    .withOpacity(0.5),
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
                                          .withOpacity(0.6),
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
                                          .withOpacity(0.6),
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
}
