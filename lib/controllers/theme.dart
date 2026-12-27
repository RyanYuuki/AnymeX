import 'dart:async';
import 'package:anymex/constants/contants.dart';
import 'package:anymex/constants/themes.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class ThemeController extends GetxController {
  bool isLightMode;
  bool isSystemMode;
  bool isOled;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;
  late String currentThemeMode;
  Color _seedColor;
  late int selectedVariantIndex;
  String appFontFamily;
  double fontScale;
  double themeBrightness;

  Timer? _debounce;

  List<String> availThemeModes = ["default", "material", "custom"];

  ThemeController()
      : _seedColor = Colors.deepPurple,
        isLightMode = ThemeKeys.isLightMode.get<bool>(false),
        isSystemMode = ThemeKeys.isSystemMode.get<bool>(false),
        isOled = ThemeKeys.isOled.get<bool>(false),
        selectedVariantIndex = ThemeKeys.selectedVariantIndex.get<int>(0),
        currentThemeMode = ThemeKeys.themeMode.get<String>("default"),
        appFontFamily = UISettingsKeys.appFontFamily.get<String>(''),
        fontScale = UISettingsKeys.appFontScale.get<double>(1.0),
        themeBrightness =
            ThemeKeys.themeBrightness.get<double>(1.0).clamp(0.5, 1.5) {
    _determineSeedColor();
    _applyTheme();
  }

  @override
  void onInit() {
    super.onInit();
    if (currentThemeMode == "material") {
      loadDynamicTheme();
    }
  }

  ThemeData get lightTheme => _lightTheme;
  ThemeData get darkTheme => _darkTheme;
  Color get seedColor => _seedColor;

  ThemeMode get themeMode => isSystemMode
      ? ThemeMode.system
      : isLightMode
          ? ThemeMode.light
          : ThemeMode.dark;

  static const String _defaultCustomHex = "#673AB7";

  int get _safeVariantIndex =>
      selectedVariantIndex.clamp(0, dynamicSchemeVariantList.length - 1);

  void _determineSeedColor() {
    if (currentThemeMode == "default") {
      _seedColor = Colors.deepPurple;
    } else if (currentThemeMode == "material") {
    } else {
      final defaultIdx = colorKeys.indexOf("DeepPurple");
      int colorIndex = ThemeKeys.customColorIndex.get<int>(defaultIdx);
      if (colorIndex == -1) {
        final hexStr = ThemeKeys.customHexColor.get<String>(_defaultCustomHex);
        _seedColor = _parseHexColor(hexStr) ?? Colors.deepPurple;
      } else if (colorIndex >= 0 && colorIndex < colorList.length) {
        _seedColor = colorList[colorIndex];
      } else {
        _seedColor = Colors.deepPurple;
      }
    }
  }

  Color? _parseHexColor(String hexStr) {
    try {
      final normalized = hexStr.trim().replaceFirst('#', '0xff');
      return Color(int.parse(normalized));
    } catch (_) {
      return null;
    }
  }

  static Color applyBrightnessToColor(
    Color color,
    Brightness brightness,
    double factor,
  ) {
    final clamped = factor.clamp(0.5, 1.5);
    if ((clamped - 1.0).abs() < 0.001) return color;
    if (brightness == Brightness.dark) {
      if (clamped < 1.0) {
        final t = ((1.0 - clamped) / 0.5).clamp(0.0, 1.0) * 0.85;
        return Color.lerp(color, Colors.black, t)!;
      }
      final t = ((clamped - 1.0) / 0.5).clamp(0.0, 1.0) * 0.65;
      return Color.lerp(color, const Color(0xFF424242), t)!;
    } else {
      if (clamped < 1.0) {
        final t = ((1.0 - clamped) / 0.5).clamp(0.0, 1.0) * 0.85;
        return Color.lerp(color, const Color(0xFFA8A8AE), t)!;
      }
      final t = ((clamped - 1.0) / 0.5).clamp(0.0, 1.0);
      return Color.lerp(color, Colors.white, t)!;
    }
  }

  ColorScheme _applyBrightnessToScheme(ColorScheme scheme, double factor) {
    if ((factor - 1.0).abs() < 0.001) return scheme;
    final b = scheme.brightness;
    return scheme.copyWith(
      surface: applyBrightnessToColor(scheme.surface, b, factor),
      surfaceDim: applyBrightnessToColor(scheme.surfaceDim, b, factor),
      surfaceBright: applyBrightnessToColor(scheme.surfaceBright, b, factor),
      surfaceContainerLowest:
          applyBrightnessToColor(scheme.surfaceContainerLowest, b, factor),
      surfaceContainerLow:
          applyBrightnessToColor(scheme.surfaceContainerLow, b, factor),
      surfaceContainer:
          applyBrightnessToColor(scheme.surfaceContainer, b, factor),
      surfaceContainerHigh:
          applyBrightnessToColor(scheme.surfaceContainerHigh, b, factor),
      surfaceContainerHighest:
          applyBrightnessToColor(scheme.surfaceContainerHighest, b, factor),
    );
  }

  static DynamicSchemeVariant effectiveVariantForSeed(
    Color seed,
    DynamicSchemeVariant selected, {
    bool isCustom = false,
  }) {
    final hsv = HSVColor.fromColor(seed);
    // Pure white, pure black, and neutral grays have no real hue; Material 3's
    // HCT conversion assigns them an arbitrary hue (~cyan for white, ~peach
    // for black) that TonalSpot saturates into fake colors.
    if (hsv.saturation < 0.08) {
      return DynamicSchemeVariant.monochrome;
    }
    if (isCustom && selected == DynamicSchemeVariant.tonalSpot) {
      return DynamicSchemeVariant.fidelity;
    }
    return selected;
  }

  static double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = l1 >= l2 ? l1 : l2;
    final darker = l1 >= l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
  }

  static Color _onColorFor(Color bg) {
    return _contrastRatio(Colors.black, bg) >= _contrastRatio(Colors.white, bg)
        ? Colors.black
        : Colors.white;
  }

  static Color _ensureReadableAccent(Color seed, Color surface, bool isDark) {
    if (_contrastRatio(seed, surface) >= 3.2) return seed;
    final hsl = HSLColor.fromColor(seed);
    var l = hsl.lightness;
    for (var i = 0; i < 40; i++) {
      l = isDark ? (l + 0.02).clamp(0.0, 1.0) : (l - 0.02).clamp(0.0, 1.0);
      final candidate = hsl.withLightness(l).toColor();
      if (_contrastRatio(candidate, surface) >= 3.5) {
        return candidate;
      }
      if (isDark ? l >= 1.0 : l <= 0.0) break;
    }
    return isDark ? Colors.white : Colors.black;
  }

  static ColorScheme applyFaithfulSeedAccent(
    ColorScheme scheme,
    Color seed, {
    required bool isCustom,
    required DynamicSchemeVariant selectedVariant,
  }) {
    final hsv = HSVColor.fromColor(seed);
    // Keep neutral/white/black schemes crisp and achromatic (no hue tint).
    if (hsv.saturation < 0.08) {
      final isDark = scheme.brightness == Brightness.dark;
      final primary = isDark ? Colors.white : Colors.black;
      final onPrimary = isDark ? Colors.black : Colors.white;
      final secondary =
          isDark ? const Color(0xFFE0E0E0) : const Color(0xFF2B2B2B);
      return scheme.copyWith(
        primary: primary,
        onPrimary: onPrimary,
        secondary: secondary,
        onSecondary: _onColorFor(secondary),
      );
    }
    if (!isCustom || selectedVariant != DynamicSchemeVariant.tonalSpot) {
      return scheme;
    }
    final isDark = scheme.brightness == Brightness.dark;
    final faithfulPrimary =
        _ensureReadableAccent(seed, scheme.surface, isDark);
    final faithfulSecondary = Color.lerp(
      faithfulPrimary,
      scheme.surface,
      isDark ? 0.14 : 0.10,
    )!;
    final faithfulContainer = Color.lerp(
      faithfulPrimary,
      scheme.surface,
      isDark ? 0.72 : 0.80,
    )!;
    return scheme.copyWith(
      primary: faithfulPrimary,
      onPrimary: _onColorFor(faithfulPrimary),
      secondary: faithfulSecondary,
      onSecondary: _onColorFor(faithfulSecondary),
      primaryContainer: faithfulContainer,
      onPrimaryContainer: isDark ? Colors.white : Colors.black,
    );
  }

  void _applyTheme() {
    final selectedVariant = dynamicSchemeVariantList[_safeVariantIndex];
    final isCustom = currentThemeMode == "custom";
    final effectiveVariant = effectiveVariantForSeed(
      _seedColor,
      selectedVariant,
      isCustom: isCustom,
    );
    final lightSeed = _applyBrightnessToScheme(
      applyFaithfulSeedAccent(
        ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: Brightness.light,
          dynamicSchemeVariant: effectiveVariant,
        ),
        _seedColor,
        isCustom: isCustom,
        selectedVariant: selectedVariant,
      ),
      themeBrightness,
    );
    final darkSeed = _applyBrightnessToScheme(
      applyFaithfulSeedAccent(
        ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: Brightness.dark,
          dynamicSchemeVariant: effectiveVariant,
        ),
        _seedColor,
        isCustom: isCustom,
        selectedVariant: selectedVariant,
      ),
      themeBrightness,
    );

    final hasCustomFont = appFontFamily.isNotEmpty;
    final customFontFamily = appFontFamily == 'System' ? null : appFontFamily;
    final lightOledBg =
        applyBrightnessToColor(Colors.white, Brightness.light, themeBrightness);
    final darkOledBg =
        applyBrightnessToColor(Colors.black, Brightness.dark, themeBrightness);

    _lightTheme = lightMode.copyWith(
      scaffoldBackgroundColor: isOled ? lightOledBg : Colors.transparent,
      canvasColor: isOled ? lightOledBg : lightSeed.surface,
      colorScheme: lightSeed,
      textTheme: hasCustomFont
          ? (customFontFamily != null
              ? lightMode.textTheme.apply(fontFamily: customFontFamily)
              : lightMode.textTheme)
          : null,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: lightSeed.primary,
        selectionColor: lightSeed.primary.withValues(alpha: 0.35),
        selectionHandleColor: lightSeed.primary,
      ),
    );

    _darkTheme = darkMode.copyWith(
      scaffoldBackgroundColor: isOled ? darkOledBg : Colors.transparent,
      canvasColor: isOled ? darkOledBg : darkSeed.surface,
      colorScheme: darkSeed,
      textTheme: hasCustomFont
          ? (customFontFamily != null
              ? darkMode.textTheme.apply(fontFamily: customFontFamily)
              : darkMode.textTheme)
          : null,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: darkSeed.primary,
        selectionColor: darkSeed.primary.withValues(alpha: 0.35),
        selectionHandleColor: darkSeed.primary,
      ),
    );

    _syncStatusBar();
  }

  void _updateThemeImmediately() {
    _debounce?.cancel();
    _applyTheme();
    update();
  }

  void _exitMonochromeIfActive() {
    if (dynamicSchemeVariantList[_safeVariantIndex] ==
        DynamicSchemeVariant.monochrome) {
      final tonalIdx =
          dynamicSchemeVariantList.indexOf(DynamicSchemeVariant.tonalSpot);
      final nextIdx = tonalIdx >= 0 ? tonalIdx : 0;
      selectedVariantIndex = nextIdx;
      ThemeKeys.selectedVariantIndex.set(nextIdx);
    }
  }

  Future<void> loadDynamicTheme() async {
    currentThemeMode = "material";
    ThemeKeys.themeMode.set("material");
    _exitMonochromeIfActive();
    Color? dynamicSeed;
    try {
      final corePalette = await DynamicColorPlugin.getCorePalette();
      if (corePalette != null) {
        dynamicSeed = Color(corePalette.primary.get(40));
      } else {
        dynamicSeed = await DynamicColorPlugin.getAccentColor();
      }
    } catch (_) {}
    _seedColor = dynamicSeed ?? Colors.deepPurple;
    _updateThemeImmediately();
  }

  void updateSchemeVariant(int index) {
    final safeIndex = index.clamp(0, dynamicSchemeVariantList.length - 1);
    ThemeKeys.selectedVariantIndex.set(safeIndex);
    selectedVariantIndex = safeIndex;
    _updateThemeImmediately();
  }

  void toggleTheme() {
    isLightMode = !isLightMode;
    isSystemMode = false;
    ThemeKeys.isSystemMode.set(isSystemMode);
    ThemeKeys.isLightMode.set(isLightMode);
    _updateThemeImmediately();
  }

  void setSystemMode() {
    isSystemMode = true;
    ThemeKeys.isSystemMode.set(isSystemMode);
    _syncStatusBar();
    update();
  }

  void setLightMode() {
    isLightMode = true;
    isSystemMode = false;
    ThemeKeys.isSystemMode.set(isSystemMode);
    ThemeKeys.isLightMode.set(true);
    _updateThemeImmediately();
  }

  void setDarkMode() {
    isLightMode = false;
    isSystemMode = false;
    ThemeKeys.isSystemMode.set(isSystemMode);
    ThemeKeys.isLightMode.set(false);
    _updateThemeImmediately();
  }

  void setDefaultTheme() {
    currentThemeMode = "default";
    ThemeKeys.themeMode.set("default");
    _exitMonochromeIfActive();
    _seedColor = Colors.deepPurple;
    _updateThemeImmediately();
  }

  void setCustomSeedColor(int index, {Color? customColor}) {
    currentThemeMode = "custom";
    ThemeKeys.themeMode.set("custom");
    ThemeKeys.customColorIndex.set(index);
    _exitMonochromeIfActive();
    if (index == -1) {
      if (customColor != null) {
        final hexStr =
            '#${customColor.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
        ThemeKeys.customHexColor.set(hexStr);
        _seedColor = customColor;
      } else {
        final hexStr = ThemeKeys.customHexColor.get<String>(_defaultCustomHex);
        _seedColor = _parseHexColor(hexStr) ?? Colors.deepPurple;
      }
    } else if (index >= 0 && index < colorList.length) {
      _seedColor = colorList[index];
    } else {
      _seedColor = Colors.deepPurple;
    }
    _updateThemeImmediately();
  }

  void toggleOled(bool value) {
    isOled = value;
    ThemeKeys.isOled.set(value);
    _updateThemeImmediately();
  }

  void setThemeBrightness(double value) {
    final clamped = value.clamp(0.5, 1.5);
    if ((clamped - themeBrightness).abs() < 0.001) return;
    themeBrightness = clamped;
    ThemeKeys.themeBrightness.set(clamped);
    _updateThemeImmediately();
  }

  void _syncStatusBar() {
    final enableImmersive = UISettingsKeys.enableImmersiveMode.get<bool>(false);
    SystemChrome.setEnabledSystemUIMode(
        enableImmersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isLightMode ? Brightness.dark : Brightness.light,
        statusBarColor: Colors.transparent,
        statusBarBrightness: isLightMode ? Brightness.dark : Brightness.light,
        statusBarIconBrightness:
            isLightMode ? Brightness.dark : Brightness.light));
  }

  void setFontFamily(String family) {
    appFontFamily = family;
    UISettingsKeys.appFontFamily.set(family);
    _updateThemeImmediately();
  }

  void setFontScale(double scale) {
    fontScale = scale;
    UISettingsKeys.appFontScale.set(scale);
    update();
  }

  void clearCache() {
    ThemeKeys.isLightMode.delete();
    ThemeKeys.isSystemMode.delete();
    ThemeKeys.isOled.delete();
    ThemeKeys.selectedVariantIndex.delete();
    ThemeKeys.themeMode.delete();
    ThemeKeys.customColorIndex.delete();
    ThemeKeys.customHexColor.delete();
    ThemeKeys.themeBrightness.delete();
    UISettingsKeys.appFontFamily.delete();
    UISettingsKeys.appFontScale.delete();
    appFontFamily = '';
    fontScale = 1.0;
    themeBrightness = 1.0;
    isLightMode = false;
    isSystemMode = false;
    ThemeKeys.isSystemMode.set(isSystemMode);
    isOled = false;
    selectedVariantIndex = 0;
    currentThemeMode = "default";
    _seedColor = Colors.deepPurple;
    _updateThemeImmediately();
  }

  @override
  void onClose() {
    _debounce?.cancel();
    super.onClose();
  }
}
