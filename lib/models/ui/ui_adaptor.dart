import 'dart:convert';

import 'package:anymex/database/data_keys/keys.dart';

class UISettings {
  double glowMultiplier;
  double radiusMultiplier;
  bool saikouLayout;
  double tabBarHeight;
  double tabBarWidth;
  double tabBarRoundness;
  bool compactCards;
  double cardRoundness;
  double blurMultipler;
  int animationDuration;
  bool translucentTabBar;
  double glowDensity;
  Map<String, bool> homePageCards;
  bool enableAnimation;
  bool disableGradient;
  Map<String, bool> homePageCardsMal;
  Map<String, bool> homePageCardsSimkl;
  int cardStyle;
  int historyCardStyle;
  bool liquidMode;
  String liquidBackgroundPath;
  bool retainOriginalColor;
  bool usePosterColor;
  bool enablePosterKenBurns;
  int carouselStyle;
  bool useArtworkFetcher;
  bool useLegacyHeader;
  bool useGrainTexture;
  double grainIntensity;
  bool enableImmersiveMode;
  int navBarStyle;
  bool navBarCollapseAnimation;
  bool desktopVerticalNavBar;
  int seasonalEffect;
  int tileStyle;
  int tileIconShape;
  bool nestedHeaderBackOutside;
  String appFontFamily;
  double appFontScale;
  double bottomNavBarMargin;
  bool useLegacyNavbar;
  bool useComputedBlur;
  bool fullScreenBlur;
  bool tintBlur;
  bool usePosterForBlur;
  int detailsBlurStyle;
  int detailsBlurScope;
  bool detailsOledMode;

  UISettings({
    this.glowMultiplier = 1.0,
    this.radiusMultiplier = 1.0,
    this.saikouLayout = false,
    this.tabBarHeight = 50.0,
    this.tabBarWidth = 180.0,
    this.tabBarRoundness = 10.0,
    this.compactCards = false,
    this.cardRoundness = 1.0,
    this.blurMultipler = 1.0,
    this.animationDuration = 200,
    this.glowDensity = 0.3,
    this.translucentTabBar = true,
    Map<String, bool>? homePageCards,
    Map<String, bool>? homePageCardsMal,
    Map<String, bool>? homePageCardsSimkl,
    this.enableAnimation = true,
    this.disableGradient = false,
    this.cardStyle = 0,
    this.historyCardStyle = 0,
    this.liquidMode = true,
    this.retainOriginalColor = false,
    this.liquidBackgroundPath = '',
    this.usePosterColor = true,
    this.enablePosterKenBurns = true,
    this.carouselStyle = 0,
    this.useArtworkFetcher = false,
    this.useLegacyHeader = false,
    this.useGrainTexture = false,
    this.grainIntensity = 0.05,
    this.enableImmersiveMode = false,
    this.navBarStyle = 1,
    this.navBarCollapseAnimation = true,
    this.desktopVerticalNavBar = true,
    this.seasonalEffect = 1,
    this.tileStyle = 1,
    this.tileIconShape = 23,
    this.nestedHeaderBackOutside = false,
    this.appFontFamily = '',
    this.appFontScale = 1.0,
    this.bottomNavBarMargin = 32.0,
    this.useLegacyNavbar = true,
    this.useComputedBlur = true,
    this.fullScreenBlur = false,
    this.tintBlur = true,
    this.usePosterForBlur = true,
    this.detailsBlurStyle = 0,
    this.detailsBlurScope = 1,
    this.detailsOledMode = false,
  })  : homePageCards = homePageCards ??
            {
              "Continue Watching": true,
              "Continue Reading": true,
              "Completed TV": false,
              "Completed Manga": false,
              "Completed Movie": false,
              "Paused Animes": false,
              "Paused Manga": false,
              "Dropped Animes": false,
              "Dropped Manga": false,
              "Planning Animes": false,
              "Planning Manga": false,
              "Rewatching Animes": false,
              "Rewatching Manga": false,
            },
        homePageCardsMal = homePageCardsMal ??
            {
              "Continue Watching": true,
              "Continue Reading": true,
              "Completed TV": false,
              "Completed Manga": false,
              "Paused Animes": false,
              "Paused Manga": false,
              "Dropped Animes": false,
              "Dropped Manga": false,
              "Planning Animes": false,
              "Planning Manga": false,
              "Trending Animes": true,
              "Popular Animes": true,
              "Trending Manga": true,
              "Popular Manga": true,
            },
        homePageCardsSimkl = homePageCardsSimkl ??
            {
              "Continue Watching (Movies)": true,
              "Continue Watching (Shows)": true,
              "Completed Movies": false,
              "Completed Shows": false,
              "Paused Movies": false,
              "Paused Shows": false,
              "Dropped Movies": false,
              "Dropped Shows": false,
              "Planning Movies": false,
              "Planning Shows": false,
            };

  void normalizeMaps() {
    homePageCards = Map<String, bool>.from(homePageCards);
    homePageCards.putIfAbsent('Recommended Animes', () => true);
    homePageCards.putIfAbsent('Recommended Mangas', () => true);
    if (!homePageCards.values.any((v) => v)) {
      homePageCards['Recommended Animes'] = true;
      homePageCards['Recommended Mangas'] = true;
    }

    homePageCardsMal = Map<String, bool>.from(homePageCardsMal);
    homePageCardsMal.putIfAbsent('Recommended Animes', () => true);
    homePageCardsMal.putIfAbsent('Recommended Mangas', () => true);
    homePageCardsMal.putIfAbsent('Trending Animes', () => true);
    homePageCardsMal.putIfAbsent('Popular Animes', () => true);
    homePageCardsMal.putIfAbsent('Trending Manga', () => true);
    homePageCardsMal.putIfAbsent('Popular Manga', () => true);
    if (!homePageCardsMal.values.any((v) => v)) {
      homePageCardsMal['Recommended Animes'] = true;
      homePageCardsMal['Recommended Mangas'] = true;
    }

    homePageCardsSimkl = Map<String, bool>.from(homePageCardsSimkl);
    if (homePageCardsSimkl.isNotEmpty &&
        !homePageCardsSimkl.values.any((v) => v)) {
      homePageCardsSimkl[homePageCardsSimkl.keys.first] = true;
    }
  }

  factory UISettings.fromDB() {
    final uiDefaults = UISettings();
    final homeCardsRaw = UISettingsKeys.homePageCards.get<String?>(null);
    final homeCardsMalRaw = UISettingsKeys.homePageCardsMal.get<String?>(null);
    final homeCardsSimklRaw =
        UISettingsKeys.homePageCardsSimkl.get<String?>(null);
    return UISettings(
      glowMultiplier:
          UISettingsKeys.glowMultiplier.get<double>(uiDefaults.glowMultiplier),
      radiusMultiplier: UISettingsKeys.radiusMultiplier
          .get<double>(uiDefaults.radiusMultiplier),
      saikouLayout:
          UISettingsKeys.saikouLayout.get<bool>(uiDefaults.saikouLayout),
      tabBarHeight:
          UISettingsKeys.tabBarHeight.get<double>(uiDefaults.tabBarHeight),
      tabBarWidth:
          UISettingsKeys.tabBarWidth.get<double>(uiDefaults.tabBarWidth),
      tabBarRoundness: UISettingsKeys.tabBarRoundness
          .get<double>(uiDefaults.tabBarRoundness),
      compactCards:
          UISettingsKeys.compactCards.get<bool>(uiDefaults.compactCards),
      cardRoundness:
          UISettingsKeys.cardRoundness.get<double>(uiDefaults.cardRoundness),
      blurMultipler:
          UISettingsKeys.blurMultipler.get<double>(uiDefaults.blurMultipler),
      animationDuration: UISettingsKeys.animationDuration
          .get<int>(uiDefaults.animationDuration),
      translucentTabBar: UISettingsKeys.translucentTabBar
          .get<bool>(uiDefaults.translucentTabBar),
      glowDensity:
          UISettingsKeys.glowDensity.get<double>(uiDefaults.glowDensity),
      homePageCards: homeCardsRaw != null
          ? Map<String, bool>.from(jsonDecode(homeCardsRaw))
          : null,
      enableAnimation:
          UISettingsKeys.enableAnimation.get<bool>(uiDefaults.enableAnimation),
      disableGradient:
          UISettingsKeys.disableGradient.get<bool>(uiDefaults.disableGradient),
      homePageCardsMal: homeCardsMalRaw != null
          ? Map<String, bool>.from(jsonDecode(homeCardsMalRaw))
          : null,
      homePageCardsSimkl: homeCardsSimklRaw != null
          ? Map<String, bool>.from(jsonDecode(homeCardsSimklRaw))
          : null,
      cardStyle: UISettingsKeys.cardStyle.get<int>(uiDefaults.cardStyle),
      historyCardStyle:
          UISettingsKeys.historyCardStyle.get<int>(uiDefaults.historyCardStyle),
      liquidMode: UISettingsKeys.liquidMode.get<bool>(uiDefaults.liquidMode),
      retainOriginalColor: UISettingsKeys.retainOriginalColor
          .get<bool>(uiDefaults.retainOriginalColor),
      liquidBackgroundPath: UISettingsKeys.liquidBackgroundPath
          .get<String>(uiDefaults.liquidBackgroundPath),
      usePosterColor:
          UISettingsKeys.usePosterColor.get<bool>(uiDefaults.usePosterColor),
      enablePosterKenBurns: UISettingsKeys.enablePosterKenBurns
          .get<bool>(uiDefaults.enablePosterKenBurns),
      carouselStyle:
          UISettingsKeys.carouselStyle.get<int>(uiDefaults.carouselStyle),
      useArtworkFetcher: UISettingsKeys.useArtworkFetcher
          .get<bool>(uiDefaults.useArtworkFetcher),
      useLegacyHeader:
          UISettingsKeys.useLegacyHeader.get<bool>(uiDefaults.useLegacyHeader),
      useGrainTexture:
          UISettingsKeys.useGrainTexture.get<bool>(uiDefaults.useGrainTexture),
      grainIntensity:
          UISettingsKeys.grainIntensity.get<double>(uiDefaults.grainIntensity),
      enableImmersiveMode: UISettingsKeys.enableImmersiveMode
          .get<bool>(uiDefaults.enableImmersiveMode),
      navBarStyle: UISettingsKeys.navBarStyle.get<int>(uiDefaults.navBarStyle),
      navBarCollapseAnimation: UISettingsKeys.navBarCollapseAnimation
          .get<bool>(uiDefaults.navBarCollapseAnimation),
      desktopVerticalNavBar: UISettingsKeys.desktopVerticalNavBar
          .get<bool>(uiDefaults.desktopVerticalNavBar),
      seasonalEffect:
          UISettingsKeys.seasonalEffect.get<int>(uiDefaults.seasonalEffect),
      tileStyle: UISettingsKeys.tileStyle.get<int>(uiDefaults.tileStyle),
      tileIconShape:
          UISettingsKeys.tileIconShape.get<int>(uiDefaults.tileIconShape),
      nestedHeaderBackOutside: UISettingsKeys.nestedHeaderBackOutside
          .get<bool>(uiDefaults.nestedHeaderBackOutside),
      appFontFamily:
          UISettingsKeys.appFontFamily.get<String>(uiDefaults.appFontFamily),
      appFontScale:
          UISettingsKeys.appFontScale.get<double>(uiDefaults.appFontScale),
      bottomNavBarMargin: UISettingsKeys.bottomNavBarMargin
          .get<double>(uiDefaults.bottomNavBarMargin),
      useLegacyNavbar:
          UISettingsKeys.useLegacyNavbar.get<bool>(uiDefaults.useLegacyNavbar),
      useComputedBlur:
          UISettingsKeys.useComputedBlur.get<bool>(uiDefaults.useComputedBlur),
      fullScreenBlur:
          UISettingsKeys.fullScreenBlur.get<bool>(uiDefaults.fullScreenBlur),
      tintBlur: UISettingsKeys.tintBlur.get<bool>(uiDefaults.tintBlur),
      usePosterForBlur: UISettingsKeys.usePosterForBlur
          .get<bool>(uiDefaults.usePosterForBlur),
      detailsBlurStyle:
          UISettingsKeys.detailsBlurStyle.get<int>(uiDefaults.detailsBlurStyle),
      detailsBlurScope:
          UISettingsKeys.detailsBlurScope.get<int>(uiDefaults.detailsBlurScope),
      detailsOledMode: UISettingsKeys.detailsOledMode
          .get<bool>(uiDefaults.detailsOledMode),
    );
  }
}
