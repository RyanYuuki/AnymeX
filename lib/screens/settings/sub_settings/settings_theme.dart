import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/constants/contants.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/logo_animation_type.dart';
import 'package:anymex/screens/settings/sub_settings/settings_fonts.dart';
import 'package:anymex/utils/liquid.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/seasonal_effects_overlay.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/dialogs/logo_animation_preview_dialog.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class SettingsTheme extends StatefulWidget {
  const SettingsTheme({super.key});

  @override
  State<SettingsTheme> createState() => _SettingsThemeState();
}

class _SettingsThemeState extends State<SettingsTheme> {
  late bool defaultTheme;
  late bool materialTheme;
  late bool customTheme;
  late int selectedColorIndex;
  late bool isOled;
  late int selectedVariantIndex;
  final settings = Get.find<Settings>();
  late LogoAnimationType selectedLogoAnimation;

  final List<Map<String, dynamic>> themeModes = [
    {"label": "Light", "color": Colors.white},
    {"label": "Dark", "color": Colors.black},
    {"label": "System", "color": Colors.black}
  ];
  String themeMode = "Light";
  late List<Map<String, dynamic>> customColorMap;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _initializeDbVars();
    _initializeLogoAnimation();
  }

  void handleThemeMode(String theme) {
    final provider = Get.find<ThemeController>();

    switch (theme) {
      case "Light":
        provider.setLightMode();
        break;

      case "Dark":
        provider.setDarkMode();
        break;

      case "System":
        provider.setSystemMode();
        break;

      default:
        provider.setLightMode();
    }
    customColorMap = colorMap.entries.map((entry) {
      return {
        "label": entry.key,
        "color": entry.value,
      };
    }).toList();
    setState(() {
      themeMode = theme;
    });
  }

  void _initializeDbVars() {
    final provider = Get.find<ThemeController>();
    defaultTheme = provider.currentThemeMode == "default";
    materialTheme = provider.currentThemeMode == "material";
    customTheme = provider.currentThemeMode == "custom";
    selectedColorIndex =
        ThemeKeys.customColorIndex.get<int>(colorKeys.indexOf("DeepPurple"));
    isOled = provider.isOled;
    themeMode = provider.isSystemMode
        ? "System"
        : provider.isLightMode
            ? "Light"
            : "Dark";
    selectedVariantIndex = provider.selectedVariantIndex;
  }

  void _initializeLogoAnimation() {
    final animationIndex = ThemeKeys.logoAnimationType.get<int>(0);
    selectedLogoAnimation = LogoAnimationType.fromIndex(animationIndex);
  }

  void _showLogoAnimationDialog() {
    AnymeXDialog(
      title: context.l10n.logoAnimation,
      showCancelButton: false,
      confirmText: context.l10n.close,
      onConfirm: () {},
      contentWidget: LogoAnimationPreviewDialog(
        initialAnimation: selectedLogoAnimation,
        onConfirm: (LogoAnimationType animationType) {
          setState(() {
            selectedLogoAnimation = animationType;
          });
          ThemeKeys.logoAnimationType.set(animationType.index);
        },
      ),
    ).show(context);
  }

  void handleDefaultSwitch(bool value) {
    if (value) {
      final themeController = Get.find<ThemeController>();
      themeController.setDefaultTheme();
      setState(() {
        defaultTheme = true;
        materialTheme = false;
        customTheme = false;
        selectedVariantIndex = themeController.selectedVariantIndex;
      });
    }
  }

  void handleMaterialSwitch(bool value) {
    if (value) {
      final themeController = Get.find<ThemeController>();
      setState(() {
        materialTheme = true;
        defaultTheme = false;
        customTheme = false;
      });
      themeController.loadDynamicTheme().then((_) {
        if (mounted) {
          setState(() {
            selectedVariantIndex = themeController.selectedVariantIndex;
          });
        }
      });
    }
  }

  void handleCustomThemeSwitch(bool value) {
    if (value) {
      final themeController = Get.find<ThemeController>();
      themeController.setCustomSeedColor(selectedColorIndex);
      setState(() {
        customTheme = true;
        defaultTheme = false;
        materialTheme = false;
        selectedVariantIndex = themeController.selectedVariantIndex;
      });
    }
  }

  void handlePaletteChange(int index) {
    setState(() {
      selectedVariantIndex = index;
    });
    Get.find<ThemeController>()
        .updateSchemeVariant(selectedVariantIndex);
  }

  void handleOledSwitch(bool value) {
    setState(() {
      isOled = value;
    });
    Get.find<ThemeController>().toggleOled(value);
  }

  void handleColorSelection(int index) {
    final themeController = Get.find<ThemeController>();
    themeController.setCustomSeedColor(index);
    setState(() {
      selectedColorIndex = index;
      selectedVariantIndex = themeController.selectedVariantIndex;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (_) => AnymeXScaffold(
        showHeader: true,
        headerTitle: context.l10n.theme,
        body: Builder(
          builder: (ctx) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AnymeXTabBar(
                    selectTabs: [
                      context.l10n.theme,
                      context.l10n.fontsTypography,
                    ],
                    icons: const [
                      Icons.palette_rounded,
                      Icons.font_download_rounded,
                    ],
                    selectedIndex: _selectedTab,
                    theme: AnymeXTabBarTheme.expandingCapsule,
                    size: AnymeXTabBarSize.s,
                    onTabSelected: (idx) => setState(() => _selectedTab = idx),
                  ),
                ),
                if (_selectedTab == 0) ...[
                  _buildThemeTab(),
                  const SizedBox(height: 20),
                  _buildWallpaperTab(),
                  const SizedBox(height: 20),
                  _buildExtrasTab(),
                ] else
                  const SettingsFonts(embedded: true),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildModeTemplates(),
        const SizedBox(height: 20),
        AnymeXSectionBuilder(
          title: context.l10n.themes,
          children: [
            AnymeXTile.toggle(
              icon: HugeIcons.strokeRoundedPaintBrush01,
              title: context.l10n.defaultTheme,
              subtitle: context.l10n.playAroundWithAppTheme,
              value: defaultTheme,
              onChanged: handleDefaultSwitch,
            ),
            AnymeXTile.toggle(
              icon: HugeIcons.strokeRoundedImage01,
              title: context.l10n.materialYou,
              subtitle: context.l10n.takeColorFromYourWallpaperA12,
              value: materialTheme,
              onChanged: handleMaterialSwitch,
            ),
            AnymeXTile.expandableToggle(
              icon: HugeIcons.strokeRoundedColors,
              title: context.l10n.customTheme,
              subtitle: context.l10n.chooseYourFavouriteColor,
              value: customTheme,
              onChanged: handleCustomThemeSwitch,
              child: _buildColorTemplates(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AnymeXSectionBuilder(
          title: context.l10n.appearance,
          children: [
            Obx(() {
              return AnymeXTile.toggle(
                enabled: !settings.liquidMode,
                icon: HugeIcons.strokeRoundedFlower,
                title: context.l10n.bloom,
                subtitle: context.l10n.enablesASoftGlowingGradientEffect,
                value: !settings.disableGradient,
                onChanged: (val) => settings.disableGradient = !val,
              );
            }),
            AnymeXTile(
              icon: HugeIcons.strokeRoundedPaintBoard,
              title: context.l10n.palette,
              subtitle: () {
                final safeIdx = selectedVariantIndex.clamp(
                    0, dynamicSchemeVariantKeys.length - 1);
                final name = dynamicSchemeVariantKeys[safeIdx];
                if (dynamicSchemeVariantList[safeIdx] ==
                    DynamicSchemeVariant.monochrome) {
                  return '$name (grayscale: hides theme colors)';
                }
                return name;
              }(),
              onTap: () {
                showPaletteSelectionDialog(context);
              },
            ),
            Obx(() {
              return AnymeXTile.toggle(
                icon: Icons.texture_rounded,
                title: context.l10n.grainTextureOverlay,
                subtitle:
                    context.l10n.applyASubtleFilmGrainTexture,
                value: settings.useGrainTexture,
                onChanged: (val) => settings.useGrainTexture = val,
              );
            }),
            Obx(() {
              if (!settings.useGrainTexture) return const SizedBox.shrink();
              final val = settings.grainIntensity;
              final intensities = [0.03, 0.07, 0.15];
              final labels = [
                context.l10n.intensityLow,
                context.l10n.intensityMedium,
                context.l10n.intensityHigh,
              ];
              final current = val <= 0.04
                  ? 0.03
                  : val <= 0.10
                      ? 0.07
                      : 0.15;
              return AnymeXTile.segmented<double>(
                icon: Icons.grain_rounded,
                title: context.l10n.grainIntensity,
                subtitle: context.l10n.amountOfFilmGrainApplied,
                value: current,
                options: intensities,
                optionLabelTransformer: (v) => labels[intensities.indexOf(v)],
                onChanged: (v) => settings.grainIntensity = v,
              );
            }),
            AnymeXTile.toggle(
              icon: HugeIcons.strokeRoundedMoon,
              title: context.l10n.oledMode,
              subtitle: context.l10n.goSuperDarkMode,
              value: isOled,
              onChanged: handleOledSwitch,
            ),
            AnymeXTile.slider(
              icon: Icons.brightness_6_rounded,
              title: 'Brightness',
              subtitle: 'Adjust surface brightness for light & dark themes',
              value: Get.find<ThemeController>().themeBrightness,
              min: 0.5,
              max: 1.5,
              divisions: 20,
              valueTransformer: (v) => '${(v * 100).round()}%',
              onChanged: (v) =>
                  Get.find<ThemeController>().setThemeBrightness(v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWallpaperTab() {
    return Obx(() {
      return Column(
        children: [
          AnymeXSectionBuilder(
            title: 'Seasonal Effects',
            children: [
              AnymeXTile.pills<SeasonalEffectMode>(
                icon: Icons.ac_unit_rounded,
                title: 'Seasonal Effect',
                subtitle: 'Ambient particle overlay across the app',
                value: SeasonalEffectMode.fromIndex(settings.seasonalEffect),
                options: SeasonalEffectMode.values,
                optionLabelTransformer: (m) => m.label,
                wrap: true,
                expand: false,
                onChanged: (m) => settings.seasonalEffect = m.index,
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnymeXSectionBuilder(
            title: context.l10n.wallpaper,
        children: [
          AnymeXTile.toggle(
            icon: HugeIcons.strokeRoundedBlur,
            title: context.l10n.liquidMode,
            subtitle: context.l10n.makeEverythingGlassyLiquidy,
            value: settings.liquidMode,
            onChanged: (e) {
              settings.disableGradient = false;
              settings.liquidMode = e;
            },
          ),
          if (settings.liquidMode) ...[
            AnymeXTile(
              icon: HugeIcons.strokeRoundedImageAdd01,
              title: context.l10n.liquidBackground,
              subtitle: context.l10n.chooseACustomBackgroundForLiquid,
              onTap: () async {
                await Liquid.pickLiquidBackground(context);
              },
            ),
            AnymeXTile.toggle(
              value: settings.retainOriginalColor,
              icon: HugeIcons.strokeRoundedImageComposition,
              title: context.l10n.retainOriginalColor,
              subtitle:
                  context.l10n.enableThisIfYouWantTo,
              onChanged: (e) => settings.retainOriginalColor = e,
            ),
            AnymeXTile(
              icon: HugeIcons.strokeRoundedRefresh,
              title: context.l10n.resetToDefaultPicture,
              showChevron: false,
              subtitle: context.l10n.resetToDefaultWallpaper,
              onTap: () => Liquid.clearLiquidBackground(),
            ),
          ],
        ],
          ),
        ],
      );
    });
  }

  Widget _buildExtrasTab() {
    return AnymeXSectionBuilder(
      title: context.l10n.miscellaneous,
      children: [
        AnymeXTile(
          icon: HugeIcons.strokeRoundedPlayCircle,
          title: context.l10n.logoAnimation,
          subtitle: context.l10n.customizeYourLogoAnimationStyle,
          onTap: _showLogoAnimationDialog,
        ),
      ],
    );
  }

  Widget _buildPalettePreview(ColorScheme cs, bool isModern) {
    final radius = isModern ? 999.0 : 10.0;
    return Container(
      width: isModern ? 40 : 36,
      height: isModern ? 40 : 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: cs.onSurface.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: Container(color: cs.primary)),
                  Expanded(child: Container(color: cs.secondary)),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: Container(color: cs.tertiary)),
                  Expanded(child: Container(color: cs.primaryContainer)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void showPaletteSelectionDialog(BuildContext context) {
    final themeController = Get.find<ThemeController>();
    final isModern = settings.tileStyle == 1;

    AnymeXDialog(
      title: context.l10n.palettes,
      showCancelButton: false,
      confirmText: context.l10n.close,
      onConfirm: () {},
      contentWidget: StatefulBuilder(
        builder: (context, setDialogState) {
          final seedColor = themeController.seedColor;
          final brightness = Theme.of(context).brightness;

          final safeIdx = selectedVariantIndex.clamp(
              0, dynamicSchemeVariantKeys.length - 1);
          return AnymeXTileBuilder<String>(
            items: dynamicSchemeVariantKeys,
            selectedItem: dynamicSchemeVariantKeys[safeIdx],
            getTitle: (label) => label,
            getLeading: (label) {
              final variant = dynamicSchemeVariantMap[label] ??
                  DynamicSchemeVariant.tonalSpot;
              final scheme = ColorScheme.fromSeed(
                seedColor: seedColor,
                brightness: brightness,
                dynamicSchemeVariant: variant,
              );
              return _buildPalettePreview(scheme, isModern);
            },
            onItemPressed: (label) {
              final index = dynamicSchemeVariantKeys.indexOf(label);
              setState(() {
                selectedVariantIndex = index;
              });
              setDialogState(() {});
              handlePaletteChange(index);
            },
          );
        },
      ),
    ).show(context);
  }

  static final Map<String, ColorScheme> _seedSchemeCache = {};

  static ColorScheme _getSeedScheme(
    Color color,
    Brightness brightness, {
    DynamicSchemeVariant variant = DynamicSchemeVariant.tonalSpot,
    bool isCustom = false,
  }) {
    final effective = ThemeController.effectiveVariantForSeed(
      color,
      variant,
      isCustom: isCustom,
    );
    final key =
        '${color.toARGB32()}_${brightness.name}_${effective.name}_${variant.name}_$isCustom';
    return _seedSchemeCache.putIfAbsent(
      key,
      () => ThemeController.applyFaithfulSeedAccent(
        ColorScheme.fromSeed(
          seedColor: color,
          brightness: brightness,
          dynamicSchemeVariant: effective,
        ),
        color,
        isCustom: isCustom,
        selectedVariant: variant,
      ),
    );
  }

  Widget _buildModeTemplates() {
    final themeController = Get.find<ThemeController>();
    final safeVariantIdx = selectedVariantIndex.clamp(
        0, dynamicSchemeVariantList.length - 1);
    final activeVariant = dynamicSchemeVariantList[safeVariantIdx];
    final seedColor = themeController.seedColor;
    final isCustom = themeController.currentThemeMode == "custom";

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: themeModes.map<Widget>((theme) {
          final isDark = theme['label'] == "Dark";
          final ColorScheme colorScheme = _getSeedScheme(
            seedColor,
            isDark ? Brightness.dark : Brightness.light,
            variant: activeVariant,
            isCustom: isCustom,
          );
          final ColorScheme lightScheme = _getSeedScheme(
            seedColor,
            Brightness.light,
            variant: activeVariant,
            isCustom: isCustom,
          );
          final ColorScheme darkScheme = _getSeedScheme(
            seedColor,
            Brightness.dark,
            variant: activeVariant,
            isCustom: isCustom,
          );
          bool isSelected = themeMode == theme['label'];
          bool isSystem = theme['label'] == "System";
          return AnymexOnTap(
            onTap: () {
              handleThemeMode(theme['label']);
            },
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  height: 150,
                  width: getResponsiveSize(context,
                      mobileSize: MediaQuery.sizeOf(context).width / 2,
                      desktopSize: 300),
                  clipBehavior: Clip.antiAlias,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border.all(
                      width: 3,
                      color: isSelected
                          ? context.colors.primary
                          : Colors.transparent,
                    ),
                    color: context.colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      children: [
                        Positioned(
                          child: Container(
                              clipBehavior: Clip.antiAlias,
                              height: 150,
                              width: 300,
                              padding: const EdgeInsets.only(left: 10, top: 5),
                              decoration: BoxDecoration(
                                color: isSystem ? null : colorScheme.surface,
                                borderRadius: BorderRadius.circular(12),
                                gradient: isSystem
                                    ? LinearGradient(colors: [
                                        lightScheme.surface,
                                        darkScheme.surface
                                      ], stops: const [
                                        0.5,
                                        0.5
                                      ])
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                margin: const EdgeInsets.only(right: 10),
                                height: 50,
                                width: 100,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isSystem
                                      ? null
                                      : colorScheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(5),
                                  gradient: isSystem
                                      ? LinearGradient(colors: [
                                          lightScheme.surfaceContainer,
                                          darkScheme.surfaceContainer
                                        ], stops: const [
                                          0.5,
                                          0.5
                                        ])
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: isSystem
                                                  ? lightScheme.primary
                                                  : colorScheme.primary),
                                        ),
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            color: isSystem
                                                ? null
                                                : colorScheme.secondary,
                                            gradient: isSystem
                                                ? LinearGradient(colors: [
                                                    lightScheme.secondary,
                                                    darkScheme.secondary
                                                  ], stops: const [
                                                    0.5,
                                                    0.5
                                                  ])
                                                : null,
                                          ),
                                        ),
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: isSystem
                                                  ? darkScheme
                                                      .secondaryContainer
                                                  : colorScheme
                                                      .secondaryContainer),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: isSystem
                                                  ? lightScheme.onPrimary
                                                  : colorScheme.onPrimary),
                                        ),
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            color: isSystem
                                                ? null
                                                : colorScheme.tertiary,
                                            gradient: isSystem
                                                ? LinearGradient(colors: [
                                                    lightScheme.tertiary,
                                                    darkScheme.tertiary
                                                  ], stops: const [
                                                    0.5,
                                                    0.5
                                                  ])
                                                : null,
                                          ),
                                        ),
                                        Container(
                                          width: 20,
                                          height: 10,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: isSystem
                                                  ? darkScheme.primaryFixedDim
                                                  : colorScheme
                                                      .primaryFixedDim),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              )),
                        ),
                        Positioned(
                            top: 10,
                            left: 10,
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(50)),
                                ),
                                Container(
                                  width: 10,
                                  height: 10,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.yellow,
                                      borderRadius: BorderRadius.circular(50)),
                                ),
                                Container(
                                  width: 10,
                                  height: 10,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.green,
                                      borderRadius: BorderRadius.circular(50)),
                                ),
                              ],
                            )),
                        AnimatedPositioned(
                          bottom: 0,
                          right: 5,
                          duration: const Duration(milliseconds: 300),
                          child: AnimatedOpacity(
                            opacity: isSelected ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 300),
                            child: SizedBox(
                              width: 30,
                              height: 30,
                              child: Icon(
                                IconlyBold.tickSquare,
                                size: 18,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryFixedVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                AnymeXText(
                  switch (theme['label']) {
                    'Light' => context.l10n.themeLight,
                    'Dark' => context.l10n.dark,
                    'System' => context.l10n.themeSystem,
                    _ => theme['label'] as String,
                  },
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  void handleCustomColorSelection(Color color) {
    final themeController = Get.find<ThemeController>();
    themeController.setCustomSeedColor(-1, customColor: color);
    setState(() {
      selectedColorIndex = -1;
      selectedVariantIndex = themeController.selectedVariantIndex;
    });
  }

  void _showCustomColorPicker() {
    String initialHex = ThemeKeys.customHexColor.get<String>("#673AB7");
    final controller = TextEditingController(text: initialHex);

    showDialog(
      context: context,
      builder: (context) {
        Color previewColor =
            Color(int.parse(initialHex.replaceFirst('#', '0xff')));
        HSVColor hsv = HSVColor.fromColor(previewColor);
        double hue = hsv.hue;
        double saturation = hsv.saturation;
        double value = hsv.value;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            bool isValid = true;
            try {
              final hex = controller.text.trim();
              final normalized = hex.startsWith('#')
                  ? hex.replaceFirst('#', '0xff')
                  : '0xff$hex';
              previewColor = Color(int.parse(normalized));
              final newHsv = HSVColor.fromColor(previewColor);
              hue = newHsv.hue;
              saturation = newHsv.saturation;
              value = newHsv.value;
            } catch (_) {
              isValid = false;
            }

            void updateColorFromSliders() {
              previewColor =
                  HSVColor.fromAHSV(1.0, hue, saturation, value).toColor();
              final hexStr =
                  '#${previewColor.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
              controller.value = TextEditingValue(
                text: hexStr,
                selection: TextSelection.collapsed(offset: hexStr.length),
              );
              isValid = true;
            }

            return AnymeXDialog(
              title: context.l10n.customColorPicker,
              confirmText: context.l10n.confirm,
              onConfirm: () {
                if (isValid) {
                  handleCustomColorSelection(previewColor);
                }
              },
              contentWidget: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: isValid ? previewColor : Colors.grey,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (isValid ? previewColor : Colors.grey)
                                .withOpacity(0.4),
                            blurRadius: 12,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: !isValid
                          ? const Icon(Icons.error_outline,
                              color: Colors.white, size: 30)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 20),
                  AnymeXText(
                    context.l10n.hue,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 12,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: const LinearGradient(
                        colors: [
                          Colors.red,
                          Colors.yellow,
                          Colors.green,
                          Colors.cyan,
                          Colors.blue,
                          Colors.purple,
                          Colors.red,
                        ],
                      ),
                    ),
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        trackHeight: 12,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: hue,
                        min: 0.0,
                        max: 360.0,
                        onChanged: (val) {
                          setDialogState(() {
                            hue = val;
                            updateColorFromSliders();
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  AnymeXText(
                    context.l10n.saturation,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 12,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(
                        colors: [
                          Colors.white,
                          HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor(),
                        ],
                      ),
                    ),
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        trackHeight: 12,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: saturation,
                        min: 0.0,
                        max: 1.0,
                        onChanged: (val) {
                          setDialogState(() {
                            saturation = val;
                            updateColorFromSliders();
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  AnymeXText(
                    context.l10n.lightness,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 12,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(
                        colors: [
                          Colors.black,
                          HSVColor.fromAHSV(1.0, hue, saturation, 1.0)
                              .toColor(),
                        ],
                      ),
                    ),
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        trackHeight: 12,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: value,
                        min: 0.0,
                        max: 1.0,
                        onChanged: (val) {
                          setDialogState(() {
                            value = val;
                            updateColorFromSliders();
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: context.l10n.hexColorCode,
                      hintText: context.l10n.n3f51b5Or3f51b5,
                      errorText: isValid ? null : context.l10n.invalidHexColorCode,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (val) {
                      setDialogState(() {});
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildColorTemplates() {
    final colors = context.colors;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: List.generate(colorMap.length + 1, (index) {
          final Color seedColor;
          final String label;
          final bool isSelected;
          final ColorScheme colorScheme;

          if (index == 0) {
            final hexStr = ThemeKeys.customHexColor.get<String>("#673AB7");
            Color parsedColor = Colors.deepPurple;
            try {
              parsedColor = Color(int.parse(hexStr.replaceFirst('#', '0xff')));
            } catch (_) {}
            seedColor = parsedColor;
            label = "Custom";
            isSelected = selectedColorIndex == -1;
            colorScheme = _getSeedScheme(
              seedColor,
              Theme.of(context).brightness,
              isCustom: true,
            );
          } else {
            final entry = colorMap.entries.toList()[index - 1];
            seedColor = entry.value;
            label = entry.key;
            isSelected = selectedColorIndex == index - 1;
            colorScheme = _getSeedScheme(
              seedColor,
              Theme.of(context).brightness,
              isCustom: true,
            );
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (index == 0) {
                if (!isSelected) handleColorSelection(-1);
                _showCustomColorPicker();
              } else {
                handleColorSelection(index - 1);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              width: 76,
              decoration: BoxDecoration(
                color: isSelected
                    ? colors.primary.opaque(0.12, iReallyMeanIt: true)
                    : colors.surfaceContainerHighest
                        .opaque(0.3, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  width: isSelected ? 2 : 1,
                  color: isSelected
                      ? colors.primary
                      : colors.onSurface.opaque(0.08, iReallyMeanIt: true),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (index == 0)
                    _buildCustomColorSwatch(colorScheme, seedColor, isSelected)
                  else
                    _buildColorSwatch(colorScheme, isSelected),
                  const SizedBox(height: 8),
                  AnymeXText(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected
                          ? colors.primary
                          : colors.onSurface.opaque(0.7, iReallyMeanIt: true),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildColorSwatch(ColorScheme cs, bool isSelected) {
    return SizedBox(
      width: 38,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: cs.primary,
              shape: BoxShape.circle,
            ),
            child: isSelected
                ? Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: cs.onPrimary,
                  )
                : null,
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                shape: BoxShape.circle,
                border: Border.all(
                  color: cs.surface,
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomColorSwatch(
      ColorScheme cs, Color seedColor, bool isSelected) {
    final isDarkSeed =
        ThemeData.estimateBrightnessForColor(seedColor) == Brightness.dark;

    return SizedBox(
      width: 38,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              gradient: SweepGradient(
                colors: [
                  Colors.red,
                  Colors.yellow,
                  Colors.green,
                  Colors.cyan,
                  Colors.blue,
                  Colors.purple,
                  Colors.red,
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: seedColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isSelected ? Icons.check_rounded : Icons.colorize_rounded,
                  size: 14,
                  color: isDarkSeed ? Colors.white : Colors.black,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
