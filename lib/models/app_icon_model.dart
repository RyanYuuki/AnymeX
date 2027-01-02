import 'package:flutter/material.dart';

enum AppIconMark {
  white('white', 'White', 'assets/images/app_icon_mark_white.png'),
  black('black', 'Black', 'assets/images/app_icon_mark_black.png'),
  violet('violet', 'Violet', 'assets/images/app_icon_mark_violet.png');

  final String id;
  final String label;
  final String assetPath;

  const AppIconMark(this.id, this.label, this.assetPath);
}

enum AppIconBackground {
  defaultDark(
    'default',
    'Default',
    Color(0xFF000000),
    Color(0xFF0D0D12),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.violet],
  ),
  darkSlate(
    'dark_slate',
    'Dark Slate',
    Color(0xFF141722),
    Color(0xFF272C40),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.violet],
  ),
  light(
    'light',
    'Light',
    Color(0xFFF8F9FC),
    Color(0xFFE5E8F2),
    AppIconMark.black,
    [AppIconMark.black, AppIconMark.violet],
  ),
  indigo(
    'indigo',
    'Indigo',
    Color(0xFF32247A),
    Color(0xFF6D4AFF),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.black],
  ),
  crimson(
    'crimson',
    'Crimson',
    Color(0xFF5E1224),
    Color(0xFFC2294D),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.black],
  ),
  ocean(
    'ocean',
    'Ocean',
    Color(0xFF0B2C48),
    Color(0xFF1875A8),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.black],
  ),
  emerald(
    'emerald',
    'Emerald',
    Color(0xFF0B3B2E),
    Color(0xFF198A68),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.black],
  ),
  sunset(
    'sunset',
    'Sunset',
    Color(0xFF6E2414),
    Color(0xFFE06D32),
    AppIconMark.white,
    [AppIconMark.white, AppIconMark.black],
  ),
  sakura(
    'sakura',
    'Sakura',
    Color(0xFFFADCE8),
    Color(0xFFEB98BC),
    AppIconMark.black,
    [AppIconMark.black, AppIconMark.white, AppIconMark.violet],
  );

  final String id;
  final String label;
  final Color startColor;
  final Color endColor;
  final AppIconMark baseMark;
  final List<AppIconMark> allowedMarks;

  const AppIconBackground(
    this.id,
    this.label,
    this.startColor,
    this.endColor,
    this.baseMark,
    this.allowedMarks,
  );

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [startColor, endColor],
      );
}

class AppIconOption {
  final String id;
  final AppIconBackground background;
  final AppIconMark mark;
  final bool isPreset;
  final String? presetLabel;

  const AppIconOption({
    required this.id,
    required this.background,
    required this.mark,
    this.isPreset = false,
    this.presetLabel,
  });

  String get displayName {
    if (presetLabel != null) return presetLabel!;
    if (mark == background.baseMark) return background.label;
    return '${background.label} • ${mark.label}';
  }

  static List<AppIconOption> get all => _allAppIcons;
  static List<AppIconOption> get presets =>
      _allAppIcons.where((icon) => icon.isPreset).toList(growable: false);

  static AppIconOption byId(String id) {
    return _allAppIcons.firstWhere(
      (icon) => icon.id == id,
      orElse: () => _allAppIcons.first,
    );
  }

  static AppIconOption? find(AppIconBackground background, AppIconMark mark) {
    for (final icon in _allAppIcons) {
      if (icon.background == background && icon.mark == mark) {
        return icon;
      }
    }
    return null;
  }
}

const List<AppIconOption> _allAppIcons = [
  AppIconOption(
    id: 'default',
    background: AppIconBackground.defaultDark,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Default (AMOLED)',
  ),
  AppIconOption(
    id: 'default_violet',
    background: AppIconBackground.defaultDark,
    mark: AppIconMark.violet,
  ),
  AppIconOption(
    id: 'dark_slate',
    background: AppIconBackground.darkSlate,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Dark Slate',
  ),
  AppIconOption(
    id: 'dark_slate_violet',
    background: AppIconBackground.darkSlate,
    mark: AppIconMark.violet,
    isPreset: true,
    presetLabel: 'Slate Neon',
  ),
  AppIconOption(
    id: 'light',
    background: AppIconBackground.light,
    mark: AppIconMark.black,
    isPreset: true,
    presetLabel: 'Clean Light',
  ),
  AppIconOption(
    id: 'light_violet',
    background: AppIconBackground.light,
    mark: AppIconMark.violet,
  ),
  AppIconOption(
    id: 'indigo',
    background: AppIconBackground.indigo,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Midnight Violet',
  ),
  AppIconOption(
    id: 'indigo_black',
    background: AppIconBackground.indigo,
    mark: AppIconMark.black,
  ),
  AppIconOption(
    id: 'crimson',
    background: AppIconBackground.crimson,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Crimson',
  ),
  AppIconOption(
    id: 'crimson_black',
    background: AppIconBackground.crimson,
    mark: AppIconMark.black,
  ),
  AppIconOption(
    id: 'ocean',
    background: AppIconBackground.ocean,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Ocean Blue',
  ),
  AppIconOption(
    id: 'ocean_black',
    background: AppIconBackground.ocean,
    mark: AppIconMark.black,
  ),
  AppIconOption(
    id: 'emerald',
    background: AppIconBackground.emerald,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Emerald',
  ),
  AppIconOption(
    id: 'emerald_black',
    background: AppIconBackground.emerald,
    mark: AppIconMark.black,
  ),
  AppIconOption(
    id: 'sunset',
    background: AppIconBackground.sunset,
    mark: AppIconMark.white,
    isPreset: true,
    presetLabel: 'Sunset',
  ),
  AppIconOption(
    id: 'sunset_black',
    background: AppIconBackground.sunset,
    mark: AppIconMark.black,
  ),
  AppIconOption(
    id: 'sakura',
    background: AppIconBackground.sakura,
    mark: AppIconMark.black,
    isPreset: true,
    presetLabel: 'Sakura',
  ),
  AppIconOption(
    id: 'sakura_white',
    background: AppIconBackground.sakura,
    mark: AppIconMark.white,
  ),
  AppIconOption(
    id: 'sakura_violet',
    background: AppIconBackground.sakura,
    mark: AppIconMark.violet,
  ),
];
