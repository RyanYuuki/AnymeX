import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/settings/sub_settings/card_customizer_page.dart';
import 'package:anymex/screens/settings/sub_settings/settings_navbar.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_blur.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_details.dart';
import 'package:anymex/screens/settings/widgets/ui_scale_setting_card.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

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
                      _buildGeneralSection(context),
                      const SizedBox(height: 12),
                      AnymeXSectionBuilder(
                        title: context.l10n.interfaceStyling,
                        children: [
                          AnymeXTile(
                            icon: Icons.navigation_rounded,
                            title: context.l10n.navBar,
                            subtitle:
                                'Style, layout, tab order, opacity & margin',
                            onTap: () => navigate(() => const SettingsNavBar()),
                          ),
                          AnymeXTile(
                            icon: Icons.tune_rounded,
                            title: context.l10n.cardCustomizer,
                            subtitle:
                                'Cards, history & carousel styles and geometry',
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
                      AnymeXSectionBuilder(
                        title: 'Home Layout',
                        children: [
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

  Widget _buildGeneralSection(BuildContext context) {
    final colors = context.colors;
    final currentTileStyle =
        settings.tileStyle == 1 ? TileStyle.modern : TileStyle.classic;
    final isModern = currentTileStyle == TileStyle.modern;

    return AnymeXSectionBuilder(
      title: 'General',
      style: currentTileStyle,
      children: [
        UiScaleSettingCard(
          useIosBorder: false,
          backgroundColor: isModern
              ? colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true)
              : Colors.transparent,
          borderRadius: BorderRadius.vertical(
            top: const Radius.circular(18),
            bottom: Radius.circular(isModern ? 4 : 0),
          ),
        ),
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
        AnymeXTile.pills<int>(
          icon: Icons.dashboard_customize_rounded,
          title: 'Tile Style',
          value: settings.tileStyle,
          options: const [0, 1],
          style: currentTileStyle,
          optionLabelTransformer: (v) => v == 1 ? 'M3 Expressive' : 'Classic',
          onChanged: (v) {
            settings.tileStyle = v;
          },
        ),
        AnymeXTile.pills<bool>(
          icon: Icons.arrow_back_ios_rounded,
          title: 'Nested Header',
          value: settings.nestedHeaderBackOutside,
          options: const [false, true],
          style: currentTileStyle,
          optionLabelTransformer: (outside) => outside ? 'Outside' : 'Inside',
          onChanged: (outside) {
            settings.nestedHeaderBackOutside = outside;
          },
        ),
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
}
