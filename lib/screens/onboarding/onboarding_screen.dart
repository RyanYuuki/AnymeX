import 'dart:io';

import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/l10n/locale_controller.dart';
import 'package:anymex/screens/settings/sub_settings/settings_backup.dart';
import 'package:anymex/screens/settings/sub_settings/settings_cloud_sync.dart';
import 'package:anymex/screens/settings/sub_settings/settings_common.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_animated_logo.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/translation_language_picker.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback? onComplete;

  const OnboardingScreen({super.key, this.onComplete});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, __, ___) => const OnboardingScreen(),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
      ),
    );
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const MethodChannel _utilsChannel =
      MethodChannel('com.ryan.anymex/utils');

  late final AnimationController _logoSpinController;
  final PageController _pageController = PageController();
  final ServiceHandler _serviceHandler = Get.find<ServiceHandler>();
  final Settings _settings = Get.find<Settings>();

  int _currentPage = 0;
  late ServicesType _selectedService;
  bool _isSigningIn = false;

  bool _trackAnime = true;
  bool _trackManga = true;
  bool _trackNovels = false;
  bool _trackMoviesSeries = true;

  bool _hideAdultContent = true;
  bool _unifiedLibrary = true;
  bool _askForTrack = true;
  bool _autoSwitchToComplete = true;
  bool _promptToRateOnCompletion = true;
  String _selectedFolderPath = '';
  bool _notificationsGranted = false;
  bool _backgroundSyncGranted = false;
  bool _installGranted = false;

  bool get _hasPermissionsStep => Platform.isAndroid || kDebugMode;
  int get _totalSteps => _hasPermissionsStep ? 5 : 4;

  static const List<
      ({
        ServicesType type,
        String label,
        String? asset,
        IconData fallbackIcon,
      })> _trackerOptions = [
    (
      type: ServicesType.anilist,
      label: 'AniList',
      asset: 'assets/images/anilist-icon.png',
      fallbackIcon: Icons.auto_awesome_rounded,
    ),
    (
      type: ServicesType.mal,
      label: 'MyAnimeList',
      asset: 'assets/images/mal-icon.png',
      fallbackIcon: Icons.list_alt_rounded,
    ),
    (
      type: ServicesType.simkl,
      label: 'Simkl',
      asset: 'assets/images/simkl-icon.png',
      fallbackIcon: Icons.movie_filter_rounded,
    ),
    (
      type: ServicesType.kitsu,
      label: 'Kitsu',
      asset: 'assets/images/kitsu-icon.png',
      fallbackIcon: Icons.pets_rounded,
    ),
    (
      type: ServicesType.trakt,
      label: 'Trakt',
      asset: 'assets/images/trakt-icon.png',
      fallbackIcon: Icons.live_tv_rounded,
    ),
    (
      type: ServicesType.mangabaka,
      label: 'MangaBaka',
      asset: 'assets/images/mangabaka-icon.png',
      fallbackIcon: Icons.menu_book_rounded,
    ),
    (
      type: ServicesType.offline,
      label: 'Local Only',
      asset: null,
      fallbackIcon: Icons.person_outline_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _logoSpinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
    _selectedService = _serviceHandler.serviceType.value;
    if (_selectedService == ServicesType.extensions) {
      _selectedService = ServicesType.anilist;
    }
    _hideAdultContent = General.hideAdultContent.get<bool>(true);
    _unifiedLibrary = General.unifiedLibrary.get<bool>(true);
    _askForTrack = General.shouldAskForTrack.get<bool>(true);
    _autoSwitchToComplete = General.autoSwitchToComplete.get<bool>(true);
    _promptToRateOnCompletion =
        General.promptToRateOnCompletion.get<bool>(true);
    _selectedFolderPath = _settings.downloadPath.value;
    if (Platform.isAndroid || kDebugMode) {
      _refreshPermissionStatus();
    }
  }

  @override
  void dispose() {
    _logoSpinController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _refreshPermissionStatus() async {
    try {
      final path = _settings.downloadPath.value;
      if (!Platform.isAndroid) {
        if (mounted) setState(() => _selectedFolderPath = path);
        return;
      }
      final install = await Permission.requestInstallPackages.isGranted;
      final notifications = await Permission.notification.isGranted;
      final backgroundSync = await Permission.scheduleExactAlarm.isGranted;
      if (mounted) {
        setState(() {
          _selectedFolderPath = path;
          _installGranted = install;
          _notificationsGranted = notifications;
          _backgroundSyncGranted = backgroundSync;
        });
      }
    } catch (_) {}
  }

  Future<void> _pickAnymeXFolder() async {
    try {
      final picked = await FilePicker.platform.getDirectoryPath();
      if (picked != null && picked.isNotEmpty) {
        _settings.saveDownloadPath(picked);
        if (mounted) {
          setState(() => _selectedFolderPath = picked);
        }
      }
    } catch (e) {
      Logger.i('Folder picker failed: $e');
    }
  }

  Future<void> _requestNotificationPermission() async {
    if (!Platform.isAndroid) return;
    final status = await Permission.notification.request();
    if (mounted) setState(() => _notificationsGranted = status.isGranted);
  }

  Future<void> _requestBackgroundSyncPermission() async {
    if (!Platform.isAndroid) return;
    final status = await Permission.scheduleExactAlarm.request();
    if (mounted) setState(() => _backgroundSyncGranted = status.isGranted);
  }

  Future<void> _requestInstallPermission() async {
    if (!Platform.isAndroid) return;
    final status = await Permission.requestInstallPackages.request();
    if (mounted) setState(() => _installGranted = status.isGranted);
    if (!status.isGranted) {
      snackBar(Get.context!.l10n.installPermissionIsRequiredToUpdate);
    }
  }

  Future<void> _openByDefaultSettings() async {
    bool opened = false;
    try {
      opened = (await _utilsChannel.invokeMethod<bool>(
            'openOpenByDefaultSettings',
          )) ??
          false;
    } catch (_) {}
    if (!opened) opened = await openAppSettings();
    if (!opened) {
      snackBar(Get.context!.l10n.couldntOpenAppSettingsOpenIt);
    }
  }

  void _showLanguageDialog() {
    showAppLanguageDialog(
      context,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _applyMediaPreferences() {
    final service = _selectedService;
    final registry = SectionRegistry.to;
    final homeScope = SectionScope(
      service: service,
      page: 'home',
      label: 'Home',
    );

    void setSectionEnabled(String id, bool enabled) {
      final list = registry.entriesFor(homeScope);
      final idx = list.indexWhere((e) => e.id == id);
      if (idx != -1 && list[idx].enabled != enabled) {
        registry.toggle(homeScope, id);
      }
    }

    setSectionEnabled('Anime List Button', _trackAnime);
    setSectionEnabled('Manga List Button', _trackManga);
    setSectionEnabled('Novel List Button', _trackNovels);

    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final useLegacy = _settings.useLegacyNavbar;

    if (service == ServicesType.offline) {
      _settings.navigationTabOrder = [
        'Home',
        if (_trackAnime) 'Anime',
        if (_trackManga) 'Manga',
        if (_trackNovels) 'Novel',
        'Library',
      ];
    } else if (useLegacy) {
      final hasAnime = _trackAnime || _trackMoviesSeries;
      _settings.navigationTabOrder = [
        'Home',
        if (hasAnime && service.supportsAnime) 'Anime',
        if (_trackManga && service.supportsManga) 'Manga',
        if (_trackNovels && service.supportsManga && !hasAnime) 'Novel',
        'Library',
        'Stats',
        if (isDesktop) 'Extensions',
      ];
    } else {
      final showDiscover =
          _trackAnime || _trackManga || _trackNovels || _trackMoviesSeries;
      _settings.navigationTabOrder = [
        'Home',
        if (showDiscover) 'Discover',
        'Library',
        'History',
        'Stats',
        if (isDesktop) 'Extensions',
      ];
    }

    if (isDesktop &&
        !_settings.navigationTabOrder.contains(_settings.defaultHomeTab)) {
      _settings.defaultHomeTab = 'Home';
    }
  }

  void _completeOnboarding() {
    _serviceHandler.changeService(_selectedService);
    _applyMediaPreferences();
    General.hideAdultContent.set(_hideAdultContent);
    General.unifiedLibrary.set(_unifiedLibrary);
    General.shouldAskForTrack.set(_askForTrack);
    General.autoSwitchToComplete.set(_autoSwitchToComplete);
    General.promptToRateOnCompletion.set(_promptToRateOnCompletion);
    General.isFirstTime.set(false);
    if (widget.onComplete != null) {
      widget.onComplete!();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _goNext() {
    if (_currentPage == 1 &&
        _serviceHandler.serviceType.value != _selectedService) {
      _serviceHandler.changeService(_selectedService);
    }
    if (_currentPage < _totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _goBack() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildCard({required Widget child, EdgeInsetsGeometry? padding}) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }

  Widget _buildPinnedHeader() {
    final colors = context.colors;
    final (String title, String subtitle) = switch (_currentPage) {
      0 => (context.l10n.welcomeToAnymex, context.l10n.onboardingTagline),
      1 => (
          context.l10n.onboardingChooseServiceTitle,
          context.l10n.onboardingChooseServiceSubtitle,
        ),
      2 => (
          context.l10n.onboardingWhatDoYouTrackTitle,
          context.l10n.onboardingWhatDoYouTrackSubtitle,
        ),
      3 => (
          'Make it yours',
          'Customize tracking prompts, library sync, and connected extras.',
        ),
      _ => (
          context.l10n.onboardingPermissionsTitle,
          context.l10n.onboardingPermissionsSubtitle,
        ),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 82,
          height: 82,
          child: Stack(
            alignment: Alignment.center,
            children: [
              RotationTransition(
                turns: _logoSpinController,
                child: M3EShapeContainer(
                  kind: M3EShapeKind.cookie9Sided,
                  width: 82,
                  height: 82,
                  color: colors.primary.opaque(0.18, iReallyMeanIt: true),
                  child: const SizedBox.shrink(),
                ),
              ),
              const AnymeXAnimatedLogo(size: 42),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.14),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey<int>(_currentPage),
            mainAxisSize: MainAxisSize.min,
            children: [
              AnymeXText(
                title,
                size: 26,
                variant: TextVariant.bold,
                color: colors.onSurface,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              AnymeXText(
                subtitle,
                size: 13.5,
                color: colors.onSurfaceVariant,
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceStep() {
    final colors = context.colors;
    final themeProvider = Get.find<ThemeController>();
    final localeController = Get.find<LocaleController>();
    final activeMode = themeProvider.isSystemMode
        ? 'system'
        : themeProvider.isLightMode
            ? 'light'
            : 'dark';
    final isDynamicTheme = themeProvider.currentThemeMode == 'material';
    final isDefaultTheme = !isDynamicTheme;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Obx(() {
            return AnymeXTile(
              icon: Icons.language_rounded,
              title: context.l10n.labelLanguage,
              subtitle:
                  '${localeController.currentLanguageNativeName} (${localeController.currentLanguageName})',
              borderRadius: BorderRadius.circular(22),
              backgroundColor: colors.surfaceContainerHighest
                  .opaque(0.25, iReallyMeanIt: true),
              onTap: _showLanguageDialog,
            );
          }),
          const SizedBox(height: 12),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  context.l10n.appearance,
                  size: 13,
                  variant: TextVariant.bold,
                  color: colors.primary,
                ),
                const SizedBox(height: 10),
                AnymeXSelectableGrid<String>(
                  columns: 3,
                  itemHeight: 44,
                  selectedValue: activeMode,
                  items: [
                    AnymeXGridItem(
                      value: 'system',
                      label: context.l10n.themeSystem,
                      icon: Icons.brightness_auto_rounded,
                    ),
                    AnymeXGridItem(
                      value: 'light',
                      label: context.l10n.themeLight,
                      icon: Icons.light_mode_rounded,
                    ),
                    AnymeXGridItem(
                      value: 'dark',
                      label: context.l10n.dark,
                      icon: Icons.dark_mode_rounded,
                    ),
                  ],
                  onSelected: (mode) {
                    if (mode == 'system') {
                      themeProvider.setSystemMode();
                    } else if (mode == 'light') {
                      themeProvider.setLightMode();
                    } else {
                      themeProvider.setDarkMode();
                    }
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Obx(
            () => AnymeXTileBuilder<int>(
              items: const [],
              isSelection: false,
              getTitle: (_) => '',
              onItemPressed: (_) {},
              children: [
                AnymeXTile.toggle(
                  icon: HugeIcons.strokeRoundedPaintBrush01,
                  title: context.l10n.defaultTheme,
                  subtitle: context.l10n.playAroundWithAppTheme,
                  value: isDefaultTheme,
                  onChanged: (val) {
                    if (val) {
                      themeProvider.setDefaultTheme();
                    } else {
                      themeProvider.loadDynamicTheme();
                    }
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  icon: HugeIcons.strokeRoundedImage01,
                  title: context.l10n.materialYou,
                  subtitle: context.l10n.takeColorFromYourWallpaperA12,
                  value: isDynamicTheme,
                  onChanged: (val) {
                    if (val) {
                      themeProvider.loadDynamicTheme();
                    } else {
                      themeProvider.setDefaultTheme();
                    }
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.contrast_rounded,
                  title: context.l10n.oledMode,
                  subtitle: context.l10n.goSuperDarkMode,
                  value: themeProvider.isOled,
                  onChanged: (val) {
                    themeProvider.toggleOled(val);
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.water_drop_outlined,
                  title: context.l10n.liquidMode,
                  subtitle: context.l10n.makeEverythingGlassyLiquidy,
                  value: _settings.liquidMode,
                  onChanged: (val) {
                    _settings.liquidMode = val;
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  enabled: !_settings.liquidMode,
                  icon: HugeIcons.strokeRoundedFlower,
                  title: context.l10n.bloom,
                  subtitle: context.l10n.enablesASoftGlowingGradientEffect,
                  value: !_settings.disableGradient,
                  onChanged: (val) {
                    _settings.disableGradient = !val;
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.color_lens_outlined,
                  title: context.l10n.usePosterColor,
                  subtitle: context.l10n.appliesAnimeMangaPosterColorOn,
                  value: _settings.usePosterColor,
                  onChanged: (val) {
                    _settings.usePosterColor = val;
                    setState(() {});
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.grain_rounded,
                  title: context.l10n.grainTextureOverlay,
                  subtitle: context.l10n.applyASubtleFilmGrainTexture,
                  value: _settings.useGrainTexture,
                  onChanged: (val) {
                    _settings.useGrainTexture = val;
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackerStep() {
    final colors = context.colors;
    final canSignIn = _selectedService != ServicesType.offline;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCard(
            child: AnymeXSelectableGrid<ServicesType>(
              columns: 2,
              spacing: 8,
              runSpacing: 8,
              itemHeight: 58,
              unselectedRadius: 16,
              selectedRadius: 999,
              itemPadding: const EdgeInsets.symmetric(horizontal: 12),
              selectedValue: _selectedService,
              onSelected: (type) {
                setState(() => _selectedService = type);
              },
              items: [
                for (final opt in _trackerOptions)
                  AnymeXGridItem<ServicesType>(
                    value: opt.type,
                    label: opt.type == ServicesType.offline
                        ? context.l10n.onboardingLocalOnly
                        : opt.label,
                    childBuilder: (context, selected) => Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: selected
                                ? colors.onPrimary
                                    .opaque(0.2, iReallyMeanIt: true)
                                : colors.surfaceContainerHighest
                                    .opaque(0.65, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: opt.asset != null
                              ? Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Image.asset(
                                    opt.asset!,
                                    fit: BoxFit.contain,
                                    color: opt.type.tintIcon
                                        ? (selected
                                            ? colors.onPrimary
                                            : colors.onSurface)
                                        : null,
                                    errorBuilder: (_, __, ___) => Icon(
                                      opt.fallbackIcon,
                                      size: 16,
                                      color: selected
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                    ),
                                  ),
                                )
                              : Icon(
                                  opt.fallbackIcon,
                                  size: 17,
                                  color: selected
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: AnymeXText(
                            opt.type == ServicesType.offline
                                ? context.l10n.onboardingLocalOnly
                                : opt.label,
                            size: 13,
                            variant: selected
                                ? TextVariant.bold
                                : TextVariant.semiBold,
                            color:
                                selected ? colors.onPrimary : colors.onSurface,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (canSignIn) ...[
            _buildCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          _serviceHandler.isLoggedIn.value &&
                                  _serviceHandler.serviceType.value ==
                                      _selectedService
                              ? context.l10n.onboardingAccountConnected
                              : context.l10n.onboardingSignInOptional,
                          size: 14,
                          variant: TextVariant.bold,
                          color: colors.onSurface,
                        ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          context.l10n.onboardingSwitchTrackersLater,
                          size: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: colors.primary,
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _isSigningIn
                          ? null
                          : () async {
                              if (_serviceHandler.serviceType.value !=
                                  _selectedService) {
                                _serviceHandler.changeService(_selectedService);
                              }
                              setState(() => _isSigningIn = true);
                              try {
                                await _serviceHandler.login(context);
                              } finally {
                                if (mounted) {
                                  setState(() => _isSigningIn = false);
                                }
                              }
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: _isSigningIn
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.onPrimary,
                                ),
                              )
                            : AnymeXText(
                                context.l10n.signIn,
                                size: 13,
                                variant: TextVariant.bold,
                                color: colors.onPrimary,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          AnymeXTile(
            icon: Icons.restore_rounded,
            title: context.l10n.onboardingRestoreBackup,
            subtitle: context.l10n.onboardingRestoreBackupSubtitle,
            borderRadius: BorderRadius.circular(22),
            backgroundColor:
                colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
            onTap: () => navigate(() => const BackupRestorePage()),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaStep() {
    final colors = context.colors;
    final mediaChoices = [
      (
        id: 'anime',
        label: context.l10n.anime,
        subtitle: context.l10n.onboardingAnimeSubtitle,
        icon: Icons.movie_creation_outlined,
        selected: _trackAnime,
      ),
      (
        id: 'manga',
        label: context.l10n.manga,
        subtitle: context.l10n.onboardingMangaSubtitle,
        icon: Icons.menu_book_outlined,
        selected: _trackManga,
      ),
      (
        id: 'novels',
        label: context.l10n.novel,
        subtitle: context.l10n.onboardingNovelsSubtitle,
        icon: Icons.auto_stories_outlined,
        selected: _trackNovels,
      ),
      (
        id: 'movies',
        label: context.l10n.onboardingMoviesSeries,
        subtitle: context.l10n.onboardingMoviesSeriesSubtitle,
        icon: Icons.live_tv_rounded,
        selected: _trackMoviesSeries,
      ),
    ];

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXTileBuilder<
              ({
                String id,
                String label,
                String subtitle,
                IconData icon,
                bool selected,
              })>(
            items: mediaChoices,
            isRadio: false,
            isSelection: true,
            selectedBackgroundColor: colors.primary,
            selectedForegroundColor: colors.onPrimary,
            isSelected: (item) => item.selected,
            getTitle: (item) => item.label,
            getSubtitle: (item) => item.subtitle,
            getIcon: (item) => item.icon,
            onItemPressed: (item) {
              setState(() {
                switch (item.id) {
                  case 'anime':
                    _trackAnime = !_trackAnime;
                    break;
                  case 'manga':
                    _trackManga = !_trackManga;
                    break;
                  case 'novels':
                    _trackNovels = !_trackNovels;
                    break;
                  case 'movies':
                    _trackMoviesSeries = !_trackMoviesSeries;
                    break;
                }
              });
            },
          ),
          const SizedBox(height: 14),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  'Title Language',
                  size: 13,
                  variant: TextVariant.bold,
                  color: colors.primary,
                ),
                const SizedBox(height: 10),
                Obx(
                  () => AnymeXSelectableGrid<String>(
                    columns: 2,
                    itemHeight: 42,
                    selectedValue: _settings.titleLanguageOverride.value,
                    items: const [
                      AnymeXGridItem(
                        value: 'SERVICE_DEFAULT',
                        label: 'Default',
                      ),
                      AnymeXGridItem(value: 'ROMAJI', label: 'Romaji'),
                      AnymeXGridItem(value: 'ENGLISH', label: 'English'),
                      AnymeXGridItem(value: 'NATIVE', label: 'Native'),
                    ],
                    onSelected: (val) => _settings.setTitleLanguageOverride(val),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AnymeXTile.toggle(
            icon: Icons.visibility_off_outlined,
            title: context.l10n.hideAdultContent,
            subtitle: null,
            value: _hideAdultContent,
            borderRadius: BorderRadius.circular(22),
            backgroundColor:
                colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
            onChanged: (val) => setState(() => _hideAdultContent = val),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomizeStep() {
    final colors = context.colors;
    final hasDiscordRpc = Get.isRegistered<DiscordRPCController>();
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS || kDebugMode;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  context.l10n.onboardingTileStyle,
                  size: 13,
                  variant: TextVariant.bold,
                  color: colors.primary,
                ),
                const SizedBox(height: 10),
                AnymeXSelectableGrid<int>(
                  columns: 2,
                  itemHeight: 42,
                  selectedValue: _settings.tileStyle,
                  items: [
                    AnymeXGridItem(
                      value: 0,
                      label: context.l10n.tileStyleClassic,
                    ),
                    AnymeXGridItem(
                      value: 1,
                      label: context.l10n.tileStyleM3Expressive,
                    ),
                  ],
                  onSelected: (style) {
                    _settings.tileStyle = style;
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AnymeXTileBuilder<int>(
            items: const [],
            isSelection: false,
            getTitle: (_) => '',
            onItemPressed: (_) {},
            children: [
              AnymeXTile.toggle(
                icon: Icons.collections_bookmark_rounded,
                title: context.l10n.unifiedLibrary,
                subtitle: context.l10n.ifEnabledAllLibraryItemsWill,
                value: _unifiedLibrary,
                onChanged: (val) => setState(() => _unifiedLibrary = val),
              ),
              AnymeXTile.toggle(
                icon: Icons.touch_app_rounded,
                title: context.l10n.askForTrackingPermission,
                subtitle: context.l10n.askBeforeUpdatingTrackingProgress,
                value: _askForTrack,
                onChanged: (val) => setState(() => _askForTrack = val),
              ),
              AnymeXTile.toggle(
                icon: Icons.check_circle_outline_rounded,
                title: context.l10n.autoSwitchToComplete,
                subtitle: context.l10n.automaticallyMarkCompletedWhenFinished,
                value: _autoSwitchToComplete,
                onChanged: (val) =>
                    setState(() => _autoSwitchToComplete = val),
              ),
              AnymeXTile.toggle(
                icon: Icons.star_rate_rounded,
                title: context.l10n.rateAndCompletePopup,
                subtitle: context.l10n.promptToRateAfterFinalEpisode,
                value: _promptToRateOnCompletion,
                onChanged: (val) =>
                    setState(() => _promptToRateOnCompletion = val),
              ),
              AnymeXTile(
                icon: Icons.translate_rounded,
                title: context.l10n.translateTo,
                subtitle: TranslationService.targetLanguage.isEmpty
                    ? context.l10n.offTapToChooseLanguage
                    : TranslationService.languageName(
                        TranslationService.targetLanguage),
                onTap: () async {
                  final picked = await showTranslationLanguagePicker(context);
                  if (picked != null && mounted) setState(() {});
                },
              ),
              if (hasDiscordRpc && isDesktop)
                Obx(() {
                  final rpc = Get.find<DiscordRPCController>();
                  return AnymeXTile.toggle(
                    icon: Icons.discord,
                    title: context.l10n.enableDiscordRpc,
                    subtitle: context.l10n.broadcastYourActivityToDiscord,
                    value: rpc.isEnabled,
                    onChanged: (val) => rpc.setEnabled(val),
                  );
                }),
              AnymeXTile(
                icon: Icons.cloud_sync_outlined,
                title: 'Cloud Sync',
                subtitle:
                    'Keep your library and settings in sync across devices',
                onTap: () => navigate(() => const SettingsCloudSync()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsStep() {
    final colors = context.colors;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXTileBuilder<int>(
            items: const [],
            isSelection: false,
            getTitle: (_) => '',
            onItemPressed: (_) {},
            children: [
              AnymeXTile(
                icon: HugeIcons.strokeRoundedFolder01,
                title: 'AnymeX folder',
                subtitle: _selectedFolderPath.isNotEmpty
                    ? _selectedFolderPath
                    : 'Choose one folder to save app data and backups',
                trailing: Icon(
                  _selectedFolderPath.isNotEmpty
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  color: _selectedFolderPath.isNotEmpty
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  size: 20,
                ),
                onTap: _pickAnymeXFolder,
              ),
              AnymeXTile.toggle(
                icon: HugeIcons.strokeRoundedNotification03,
                title: 'Notifications',
                subtitle: 'Show progress, reply, and update notifications',
                value: _notificationsGranted,
                onChanged: (val) {
                  if (val) _requestNotificationPermission();
                },
              ),
              AnymeXTile.toggle(
                icon: Icons.sync_rounded,
                title: 'Background sync',
                subtitle: 'Keep your progress and reminders up to date',
                value: _backgroundSyncGranted,
                onChanged: (val) {
                  if (val) _requestBackgroundSyncPermission();
                },
              ),
              AnymeXTile.toggle(
                icon: HugeIcons.strokeRoundedDownload01,
                title: context.l10n.installPermission,
                subtitle: context.l10n.onboardingInstallSubtitle,
                value: _installGranted,
                onChanged: (val) {
                  if (val) _requestInstallPermission();
                },
              ),
              AnymeXTile(
                icon: Icons.link_rounded,
                title: context.l10n.openSupportedLinks,
                subtitle: context.l10n.onboardingLinksSubtitle,
                onTap: _openByDefaultSettings,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: colors.surfaceContainerHighest
                      .opaque(0.35, iReallyMeanIt: true),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      General.hasJoinedNewDiscord.set(true);
                      await launchUrl(
                        Uri.parse(_settings.discordUrl.value),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedDiscord,
                            size: 18,
                            color: colors.onSurface,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            'Discord',
                            size: 13,
                            variant: TextVariant.bold,
                            color: colors.onSurface,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Material(
                  color: colors.surfaceContainerHighest
                      .opaque(0.35, iReallyMeanIt: true),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      await launchUrl(
                        Uri.parse(_settings.telegramUrl.value),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedTelegram,
                            size: 18,
                            color: colors.onSurface,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            'Telegram',
                            size: 13,
                            variant: TextVariant.bold,
                            color: colors.onSurface,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final colors = context.colors;
    final isLast = _currentPage == _totalSteps - 1;

    return Row(
      children: [
        if (_currentPage > 0)
          Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _goBack,
              child: M3EShapeContainer(
                kind: M3EShapeKind.cookie9Sided,
                width: 52,
                height: 52,
                color: colors.surfaceContainerHighest
                    .opaque(0.55, iReallyMeanIt: true),
                child: Center(
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          )
        else
          Material(
            color: colors.surfaceContainerHighest
                .opaque(0.4, iReallyMeanIt: true),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _completeOnboarding,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                child: AnymeXText(
                  context.l10n.actionSkip,
                  size: 14,
                  variant: TextVariant.semiBold,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        const Spacer(),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _totalSteps; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _currentPage ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _currentPage
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
        const Spacer(),
        Material(
          color: colors.primary,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _goNext,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnymeXText(
                    isLast ? context.l10n.getStarted : context.l10n.actionNext,
                    size: 14.5,
                    variant: TextVariant.bold,
                    color: colors.onPrimary,
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isLast
                        ? Icons.check_rounded
                        : Icons.arrow_forward_rounded,
                    size: 18,
                    color: colors.onPrimary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final pages = <Widget>[
      _buildAppearanceStep(),
      _buildTrackerStep(),
      _buildMediaStep(),
      _buildCustomizeStep(),
      if (_hasPermissionsStep) _buildPermissionsStep(),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentPage > 0) {
          _goBack();
        }
      },
      child: AnymeXScaffold(
        showHeader: false,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 560 : double.infinity,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 20,
                  20,
                  isDesktop ? 24 : 20,
                  16,
                ),
                child: Column(
                  children: [
                    _buildPinnedHeader(),
                    const SizedBox(height: 18),
                    Expanded(
                      child: Stack(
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
                            child: PageView(
                              controller: _pageController,
                              physics: const NeverScrollableScrollPhysics(),
                              onPageChanged: (index) =>
                                  setState(() => _currentPage = index),
                              children: pages,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: _buildBottomBar(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
