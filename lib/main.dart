import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/services/player/mini_player_service.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/mini_player_overlay.dart';

import 'package:anymex/services/background/anilist_background_sync.dart';
import 'package:anymex/screens/downloads/controller/download_search_controller.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_badge.dart';
import 'package:rhttp/rhttp.dart';
import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/controllers/stats/stats_tracker.dart';
import 'package:anymex/screens/stats/user_stats_page.dart';
import 'package:anymex/screens/stats/controller/user_stats_controller.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_service.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_service.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_service.dart';
import 'package:anymex/controllers/services/offline/offline_media_service.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
import 'package:anymex/controllers/services/trakt/trakt_service.dart';
import 'package:anymex/controllers/services/storage/storage_manager_service.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/controllers/sync/cloud/cloud_sync_controller.dart';
import 'package:anymex/controllers/sync/offline_sync_queue_service.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_floating_indicator.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:anymex/controllers/ui/greeting.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/database.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:anymex/firebase_options.dart';
import 'package:anymex/screens/anime/home_page.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comment_preloader.dart';
import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/extensions/ExtensionScreen.dart';
import 'package:anymex/screens/home_page.dart';
import 'package:anymex/screens/library/controller/library_controller.dart';
import 'package:anymex/screens/library/my_library.dart';
import 'package:anymex/screens/library/history_page.dart';
import 'package:anymex/screens/library/local/local_library_page.dart';
import 'package:anymex/screens/search/search_view.dart';
import 'package:anymex/screens/settings/settings.dart';
import 'package:anymex/screens/manga/widgets/search_selector.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/services/shortcuts/global_shortcut_handlers.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/screens/manga/home_page.dart';
import 'package:anymex/screens/novel/home_page.dart';
import 'package:anymex/services/upscale/shader_registry.dart';
import 'package:anymex/widgets/common/lazy_indexed_stack.dart';
import 'package:anymex/widgets/common/media_mode_selector.dart';
import 'package:anymex/widgets/header/header.dart' show showLibrarySortSheet;
import 'package:anymex/widgets/common/home_continue_button.dart';
import 'package:flutter/foundation.dart';
import 'package:anymex/controllers/media_mode_controller.dart';
import 'package:anymex/services/fcm_service.dart'
    hide firebaseMessagingBackgroundHandler;
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/notification.dart';
import 'package:anymex/services/anilist_notification_service.dart';
import 'package:anymex/screens/notifications/notification_controller.dart';
import 'package:anymex/services/auto_backup_service.dart';
import 'package:anymex/utils/deeplink.dart';
import 'package:anymex/utils/external_font_loader.dart';
import 'package:anymex/utils/register_protocol/register_protocol.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/fps_meter.dart';
import 'package:anymex/widgets/common/navbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_splash_screen.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/non_widgets/settings_sheet.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:app_links/app_links.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:isar_community/isar.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'package:anymex/l10n/app_localizations.dart';
import 'package:anymex/l10n/english_framework_delegates.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/l10n/locale_controller.dart';

late Isar isar;
final appLinks = AppLinks();

FirebaseAnalytics analytics = FirebaseAnalytics.instance;

class MyHttpoverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, String host, int port) => true;
  }
}

class MyCustomScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

void initDeepLinkListener(List<String> args) async {
  if (args.isNotEmpty) {
    for (final arg in args) {
      try {
        final rawArg = arg.trim();
        if (Deeplink.isMediaFilePath(rawArg) && await File(rawArg).exists()) {
          Deeplink.handleDeepLink(Uri.file(rawArg));
          break;
        }
        final uri = Uri.parse(rawArg);
        final schemes = {
          ...ExtensionManager.allSupportedSchemes,
          'http',
          'https',
          'file',
          'content',
        };
        if (uri.hasScheme && schemes.contains(uri.scheme.toLowerCase())) {
          Deeplink.handleDeepLink(uri);
          break;
        }
      } catch (_) {}
    }
  }

  try {
    final initialUri = await appLinks.getInitialLink();
    if (initialUri != null) Deeplink.handleDeepLink(initialUri);
  } catch (err) {
    errorSnackBar(Get.context!.l10n.errorGettingInitialDeepLink(err.toString()));
  }

  appLinks.uriLinkStream.listen(
    (uri) => Deeplink.handleDeepLink(uri),
    onError: (err) => errorSnackBar(Get.context!.l10n.errorOpeningLink(err.toString())),
  );
}

Future<void> safeCall(FutureOr<void> Function() function,
    {String? errorMessage}) async {
  try {
    await function();
  } catch (e) {
    if (errorMessage != null) {
      Logger.e("$errorMessage: $e");
    } else {
      debugPrint("Error: $e");
    }
  }
}

void main(List<String> args) async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    await safeCall(() => ExternalFontLoader.loadAllFonts(),
        errorMessage: 'Failed to load external fonts');

    await Logger.init();

    await safeCall(() => Rhttp.init(),
        errorMessage: 'Failed to initialize Rhttp');

    await safeCall(() => ShaderRegistry.load(),
        errorMessage: 'Failed to load upscale shaders');

    await safeCall(() => dotenv.load(fileName: '.env'),
        errorMessage: 'Failed to load .env file');

    if (!Platform.isLinux) {
      await safeCall(
          () => Firebase.initializeApp(
                options: DefaultFirebaseOptions.currentPlatform,
              ),
          errorMessage: 'Failed to initialize Firebase');
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }

    if (Platform.isWindows || Platform.isLinux) {
      await safeCall(() {
        ExtensionManager.allSupportedSchemes.forEach(registerProtocolHandler);
        registerMediaFileAssociations();
      }, errorMessage: 'Failed to register protocol handlers');
    }

    await safeCall(() => Database().init(),
        errorMessage: 'CRITICAL: Database initialization failed');
    await safeCall(() => migrateNovelReaderKeys(),
        errorMessage: 'Failed to migrate novel reader settings');

    HttpOverrides.global = MyHttpoverrides();

    await safeCall(() => AnilistBackgroundSync.init(),
        errorMessage: 'Failed to initialize background sync');

    _initializeGetxController();
    AutoBackupService.instance.init();

    await safeCall(() => initDeepLinkListener(args),
        errorMessage: 'Failed to initialize deep link listener');

    await safeCall(() => initializeDateFormatting(),
        errorMessage: 'Failed to initialize date formatting');

    await safeCall(() => MediaKit.ensureInitialized(),
        errorMessage: 'Failed to initialize MediaKit');

    await safeCall(() async {
      if (!Platform.isAndroid && !Platform.isIOS) {
        await windowManager.ensureInitialized();
        await AnymeXTitleBar.initialize();
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
            statusBarColor: Colors.transparent,
            statusBarBrightness: Brightness.dark));
      }
    }, errorMessage: 'Failed to initialize window manager or system UI');

    FlutterError.onError = (FlutterErrorDetails details) async {
      FlutterError.presentError(details);
      Logger.e("FLUTTER ERROR: ${details.exceptionAsString()}");
      Logger.e("STACK: ${details.stack}");
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      Logger.e("PLATFORM ERROR: $error", stackTrace: stack);
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: Colors.transparent,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded,
                    size: 36, color: Colors.redAccent),
                const SizedBox(height: 12),
                Text(
                  Get.context?.l10n.errorGeneric ?? 'Something went wrong',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: details.exceptionAsString()));
                  },
                  child: Text(
                    Get.context?.l10n.copyErrorDetails ?? 'Copy error details',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    };

    runApp(const MainApp());
  }, (error, stackTrace) async {
    Logger.e("CRASH: $error");
    Logger.e("STACK: $stackTrace");
  }, zoneSpecification: ZoneSpecification(
    print: (Zone self, ZoneDelegate parent, Zone zone, String line) {
      if (Logger.isInitialized) {
        Logger.i(line);
      } else {
        parent.print(zone, line);
      }
    },
  ));
}

void _initializeGetxController() {
  void register(String name, dynamic Function() fn) {
    try {
      fn();
    } catch (e, stack) {
      debugPrint('Failed to register $name: $e\n$stack');
      Logger.e('Failed to register $name: $e', stackTrace: stack);
    }
  }

  register('ThemeController', () => Get.put(ThemeController(), permanent: true));
  register('Settings', () => Get.put(Settings()));
  register('LocaleController', () => Get.put(LocaleController()));
  register('OfflineStorageController', () => Get.put(OfflineStorageController()));
  register('LocalLibraryController', () => Get.put(LocalLibraryController(), permanent: true));
  register('SectionRegistry', () => Get.put(SectionRegistry(), permanent: true));
  register('AnilistAuth', () => Get.put(AnilistAuth()));
  register('CommunityService', () => Get.put(CommunityService()));
  register('AnilistData', () => Get.put(AnilistData()));
  register('SimklService', () => Get.put(SimklService()));
  register('TraktService', () => Get.put(TraktService()));
  register('MalService', () => Get.put(MalService()));
  register('MangaBakaService', () => Get.put(MangaBakaService()));
  register('MangaUpdatesService', () => Get.put(MangaUpdatesService()));
  register('KitsuService', () => Get.put(KitsuService()));
  register('OfflineMediaService', () => Get.put(OfflineMediaService()));
  register('DiscordRPCController', () => Get.put(DiscordRPCController()));
  register('SourceController', () {
    if (!Get.isRegistered<SourceController>()) {
      Get.put(SourceController());
    }
  });
  register('ServiceHandler', () => Get.put(ServiceHandler()));
  register('TrackBindingController', () => Get.put(TrackBindingController()));
  register('GreetingController', () => Get.put(GreetingController()));
  register('CommentumService', () => Get.put(CommentumService()));
  register('CommentPreloader', () => Get.put(CommentPreloader()));
  register('WatchiumService', () => Get.put(WatchiumService(), permanent: true));
  register('GistSyncController', () => Get.put(GistSyncController(), permanent: true));
  register('CloudSyncController', () => Get.put(CloudSyncController(), permanent: true));
  register('DownloadController', () => Get.put(DownloadController(), permanent: true));
  register('YtDlpDownloaderService', () => Get.put(YtDlpDownloaderService(), permanent: true));
  register('MiniPlayerService', () => Get.put(MiniPlayerService(), permanent: true));
  register('OfflineSyncQueueService', () => Get.put(OfflineSyncQueueService(), permanent: true));
  register('NotificationService', () => Get.put(NotificationService(), permanent: true));
  register('AnilistNotificationService', () => Get.put(AnilistNotificationService(), permanent: true));
  register('NotificationController', () => Get.put(NotificationController(), permanent: true));
  register('StatsTracker', () => Get.put(StatsTracker()));
  register('ShortcutService', () => Get.put(ShortcutService(), permanent: true));
  register('CacheController', () => Get.lazyPut(() => CacheController()));
  register('MediaModeController', () => Get.lazyPut(() => MediaModeController()));
  register('DownloadSearchController', () => Get.lazyPut(() => DownloadSearchController()));

  unawaited(
    safeCall(
      () => StorageManagerService().enforceImageCacheLimit(),
      errorMessage: 'Failed to enforce image cache limit',
    ),
  );
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  bool _showMainApp = false;
  bool _isFullScreen = false;
  int _lastMouseButtons = 0;

  late FocusNode focusNode;

  VoidCallback? _unregisterShortcuts;

  void _handleMouseNavPointer(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event is PointerCancelEvent) {
      _lastMouseButtons = 0;
      return;
    }
    if (event.buttons == _lastMouseButtons) return;
    final newlyPressed = event.buttons & ~_lastMouseButtons;
    _lastMouseButtons = event.buttons;
    if (newlyPressed & kBackMouseButton != 0) {
      AppNavHistory.instance.goBack();
    } else if (newlyPressed & kForwardMouseButton != 0) {
      AppNavHistory.instance.goForward();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final shortcuts = ShortcutService.maybe;

    if (shortcuts != null) {
      final result = shortcuts.handle(event, ShortcutScope.global);
      if (result == KeyEventResult.handled) return result;
    }

    if (shortcuts == null || !shortcuts.enabled.value) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        if (_isFullScreen) {
          AnymeXTitleBar.setFullScreen(false);
        } else {
          BuildContext escapeContext = Get.context!;
          if (Navigator.of(escapeContext).canPop()) {
            Navigator.pop(escapeContext);
          }
        }
        return KeyEventResult.handled;
      } else if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.f11) {
        AnymeXTitleBar.toggleFullScreen();
        return KeyEventResult.handled;
      } else if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.enter &&
          HardwareKeyboard.instance.isAltPressed) {
        AnymeXTitleBar.toggleFullScreen();
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  void initState() {
    super.initState();

    AnymeXTitleBar.isFullScreen
        .addListener(() => _isFullScreen = AnymeXTitleBar.isFullScreen.value);

    focusNode = FocusNode();
    _unregisterShortcuts = registerGlobalShortcutHandlers();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        const assetImages = [
          'assets/images/bg_glass.png',
          'assets/images/logo.png',
          'assets/images/logo_transparent.webp',
          'assets/images/anilist-icon.png',
          'assets/images/mal-icon.png',
          'assets/images/simkl-icon.png',
        ];
        for (final path in assetImages) {
          precacheImage(AssetImage(path), context);
        }
        var customBg = Get.find<Settings>().liquidBackgroundPath;
        // The stored path may be stale (the file was deleted), so only
        // precache when the file actually exists.
        if (customBg.isNotEmpty && !File(customBg).existsSync()) {
          // The recorded background no longer exists on disk; stop
          // referencing it and fall back to the default image.
          Get.find<Settings>().liquidBackgroundPath = '';
          customBg = '';
        }
        if (customBg.isNotEmpty) {
          precacheImage(FileImage(File(customBg)), context);
        }
      }
    });

    if (!Platform.isLinux) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        safeCall(() => FcmService.init(),
            errorMessage: 'Failed to initialize FCM');
      });
    }

    if (!kDebugMode) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          setState(() {
            _showMainApp = true;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    Logger.dispose();
    _unregisterShortcuts?.call();
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) => Focus(
        focusNode: focusNode,
        onKeyEvent: _handleKeyEvent,
        child: GetMaterialApp(
          scrollBehavior: MyCustomScrollBehavior(),
          debugShowCheckedModeBanner: false,
          navigatorObservers: [AppNavHistory.instance],
          title: "AnymeX",
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            EnglishMaterialDelegate(),
            EnglishCupertinoDelegate(),
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: themeCtrl.lightTheme,
          darkTheme: themeCtrl.darkTheme,
          themeMode: themeCtrl.themeMode,
          home: _showMainApp
              ? const FilterScreen()
              : (kDebugMode
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showMainApp = true),
                      child: const AnymeXSplashScreen(),
                    )
                  : const AnymeXSplashScreen()),
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            final isDesktop = AnymeXTitleBar.isSupported;
            final userScale = themeCtrl.fontScale;
            final isDefaultScale = (userScale - 1.0).abs() < 0.001;

            if (PlatformDispatcher.instance.views.length > 1) {
              if (isDefaultScale) return child;
              final mediaQuery = MediaQuery.of(context);
              final clampedMediaQuery = mediaQuery.copyWith(
                textScaler: TextScaler.linear(
                  (mediaQuery.textScaler.scale(1.0) * userScale)
                      .clamp(0.70, 1.80),
                ),
              );
              return MediaQuery(
                data: clampedMediaQuery,
                child: child,
              );
            }

            final content = isDesktop
                ? Stack(
                    children: [
                      ValueListenableBuilder<bool>(
                        valueListenable: AnymeXTitleBar.isFullScreen,
                        builder: (context, isFullScreen, bodyChild) {
                          final mq = MediaQuery.of(context);
                          return MediaQuery(
                            data: mq.copyWith(
                              padding: mq.padding.copyWith(
                                top: isFullScreen ? 0.0 : 40.0,
                              ),
                            ),
                            child: bodyChild!,
                          );
                        },
                        child: RepaintBoundary(child: child),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: AnymeXTitleBar.titleBar(),
                      ),
                      const FpsMeter(),
                      if (Platform.isWindows) const YtDlpFloatingIndicator(),
                      if (AnymeXTitleBar.isSupported) const MiniPlayerOverlay(),
                    ],
                  )
                : Stack(
                    children: [
                      child,
                      const FpsMeter(),
                    ],
                  );

            final wrappedContent = isDesktop
                ? Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: _handleMouseNavPointer,
                    onPointerMove: _handleMouseNavPointer,
                    onPointerHover: _handleMouseNavPointer,
                    onPointerUp: _handleMouseNavPointer,
                    onPointerCancel: _handleMouseNavPointer,
                    child: content,
                  )
                : content;

            if (isDefaultScale) {
              return wrappedContent;
            }

            final mediaQuery = MediaQuery.of(context);
            final clampedMediaQuery = mediaQuery.copyWith(
              textScaler: TextScaler.linear(
                (mediaQuery.textScaler.scale(1.0) * userScale)
                    .clamp(0.70, 1.80),
              ),
            );
            return MediaQuery(
              data: clampedMediaQuery,
              child: wrappedContent,
            );
          },
          enableLog: true,
          logWriterCallback: (text, {isError = false}) async {
            Logger.d(text);
          },
        ),
      ),
    );
  }
}

class FilterScreen extends StatefulWidget {
  const FilterScreen({super.key});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  static const Duration _doubleTapWindow = Duration(milliseconds: 350);

  int _selectedIndex = 1;
  int _mobileSelectedIndex = 0;
  final NavBarCollapseController _navCollapseController =
      NavBarCollapseController();
  int? _lastDesktopTapIndex;
  DateTime? _lastDesktopTapTime;
  int? _lastMobileTapIndex;
  DateTime? _lastMobileTapTime;

  @override
  void initState() {
    super.initState();
    final settings = Get.find<Settings>();
    final serviceHandler = Get.isRegistered<ServiceHandler>()
        ? Get.find<ServiceHandler>()
        : Get.put(ServiceHandler());
    final tabs = _getNavTabs(serviceHandler, settings);
    final defaultIdx = tabs.indexOf(settings.defaultHomeTab);
    final initialIdx = defaultIdx >= 0 ? defaultIdx : 0;
    _mobileSelectedIndex = initialIdx;
    _selectedIndex = initialIdx + 1;

    _unregisterShortcuts = ShortcutService.maybe?.registerHandlers({
      'nav.home': () => _goToTab('Home'),
      'nav.discover': () => _goToTab('Discover'),
      'nav.anime': () => _goToTab('Anime'),
      'nav.manga': () => _goToTab('Manga'),
      'nav.novel': () => _goToTab('Novel'),
      'nav.library': () => _goToTab('Library'),
      'nav.history': () => _goToTab('History'),
      'nav.stats': () => _goToTab('Stats'),
      'nav.extensions': () => _goToTab('Extensions'),
      'nav.search': () => showMediaSearchPickerSheet(context, autoFocus: true),
      'library.search': _openLibrarySearch,
      'library.sortOptions': _openLibrarySortOptions,
      'library.openLocal': _openLocalLibrary,
      'history.search': _openHistorySearch,
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = Get.find<Settings>();
      settings.checkForUpdates(context);
      settings.showWelcomeDialog(context);
      _checkVersionChangelog(context);
    });
  }

  VoidCallback? _unregisterShortcuts;

  void _goToTab(String tabKey) {
    final tabs = _getNavTabs(Get.find<ServiceHandler>(), Get.find<Settings>());
    final i = tabs.indexOf(tabKey);
    if (i == -1) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _selectedIndex = i + 1;
      _mobileSelectedIndex = i;
    });
  }

  void _openLibrarySearch() {
    _openTabOrPageAndRun<LibraryController>(
      'Library',
      () => const MyLibrary(),
      (library) {
        if (!library.isSearchActive.value) library.toggleSearch();
      },
    );
  }

  void _openLibrarySortOptions() {
    _openTabOrPageAndRun<LibraryController>(
      'Library',
      () => const MyLibrary(),
      (library) => showLibrarySortSheet(Get.context ?? context, library),
    );
  }

  void _openLocalLibrary() {
    final type = Get.isRegistered<LibraryController>()
        ? Get.find<LibraryController>().type.value
        : Get.find<MediaModeController>().mode;
    navigate(() => LocalLibraryPage(initialType: type));
  }

  void _openHistorySearch() {
    _openTabOrPageAndRun<HistorySearchController>(
      'History',
      () => const AnymeXHistoryPage(),
      (history) {
        if (!history.isSearchActive.value) history.toggleSearch();
      },
    );
  }

  void _openTabOrPageAndRun<T>(
    String tabKey,
    Widget Function() pageBuilder,
    void Function(T) action,
  ) {
    final tabs = _getNavTabs(Get.find<ServiceHandler>(), Get.find<Settings>());
    if (tabs.contains(tabKey)) {
      _goToTab(tabKey);
    } else {
      navigate(pageBuilder);
    }
    _runWhenRegistered<T>(action);
  }

  void _runWhenRegistered<T>(
    void Function(T) action, {
    int remainingFrames = 15,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Get.isRegistered<T>()) {
        action(Get.find<T>());
        return;
      }
      if (remainingFrames <= 0) return;
      _runWhenRegistered<T>(action, remainingFrames: remainingFrames - 1);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _checkVersionChangelog(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    final current = '${info.version}+${info.buildNumber}';
    final lastSeen =
        KvHelper.get<String>('last_seen_app_version', defaultVal: '');
    if (lastSeen.isNotEmpty && lastSeen != current) {
      if (context.mounted) {
        snackBar(Get.context!.l10n.updatedToV(current.toString()), title: Get.context!.l10n.whatSNew);
      }
    }
    KvHelper.set('last_seen_app_version', current);
  }

  bool _handleTabDoubleTap(String tabKey) {
    switch (tabKey) {
      case 'Discover':
        showMediaSearchPickerSheet(context, autoFocus: true);
        return true;
      case 'Anime':
        navigate(() => const SearchPage(
              searchTerm: '',
              isManga: false,
              type: ItemType.anime,
              autoFocus: true,
            ));
        return true;
      case 'Manga':
        navigate(() => const SearchPage(
              searchTerm: '',
              isManga: true,
              type: ItemType.manga,
              autoFocus: true,
            ));
        return true;
      case 'Novel':
        navigate(() => const SearchPage(
              searchTerm: '',
              isManga: false,
              type: ItemType.novel,
              autoFocus: true,
            ));
        return true;
      default:
        return false;
    }
  }

  void _onItemTapped(int index) {
    final now = DateTime.now();
    final isDoubleTap = _lastDesktopTapIndex == index &&
        _lastDesktopTapTime != null &&
        now.difference(_lastDesktopTapTime!) <= _doubleTapWindow;

    if (isDoubleTap) {
      _lastDesktopTapIndex = null;
      _lastDesktopTapTime = null;
      final authService = Get.find<ServiceHandler>();
      final settings = Get.find<Settings>();
      final navTabs = _getNavTabs(authService, settings);
      final tabIdx = index - 1;
      if (tabIdx >= 0 && tabIdx < navTabs.length) {
        if (_handleTabDoubleTap(navTabs[tabIdx])) return;
      }
    } else {
      _lastDesktopTapIndex = index;
      _lastDesktopTapTime = now;
    }

    setState(() {
      _selectedIndex = index;
    });
  }

  void _onMobileItemTapped(int index) {
    final now = DateTime.now();
    final isDoubleTap = _lastMobileTapIndex == index &&
        _lastMobileTapTime != null &&
        now.difference(_lastMobileTapTime!) <= _doubleTapWindow;

    if (isDoubleTap) {
      _lastMobileTapIndex = null;
      _lastMobileTapTime = null;
      final authService = Get.find<ServiceHandler>();
      final settings = Get.find<Settings>();
      final navTabs = _getNavTabs(authService, settings);
      if (index >= 0 && index < navTabs.length) {
        if (_handleTabDoubleTap(navTabs[index])) return;
      }
    } else {
      _lastMobileTapIndex = index;
      _lastMobileTapTime = now;
    }

    if (_mobileSelectedIndex == index) {
      PrimaryScrollController.maybeOf(context)?.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _mobileSelectedIndex = index;
    });
  }

  List<String> _getNavTabs(ServiceHandler authService, Settings settings) {
    return settings.navigationTabOrder;
  }

  Widget _getWidgetForTab(String tabKey) {
    switch (tabKey) {
      case 'Home':
        return const HomePage();
      case 'Discover':
        return const AnimeHomePage();
      case 'Search':
        return const SearchPage(searchTerm: '');
      case 'Library':
        return const MyLibrary();
      case 'History':
        return const AnymeXHistoryPage();
      case 'Stats':
        return const UserStatsPage();
      case 'Anime':
        return const AnimeHomePage(type: ItemType.anime);
      case 'Manga':
        return const MangaHomePage();
      case 'Novel':
        return const NovelHomePage();
      case 'Extensions':
        return const ExtensionScreen(isTabScreen: true);
      default:
        return const HomePage();
    }
  }

  NavItem _getNavItemForTab(String tabKey, bool isSimkl, Function(int) onTap,
      {bool isDesktop = false}) {
    final settings = Get.find<Settings>();
    Widget? subWidget;
    bool collapsibleSubWidget = false;
    final mediaModeController = Get.isRegistered<MediaModeController>()
        ? Get.find<MediaModeController>()
        : Get.put(MediaModeController());

    final continueScope = switch (tabKey) {
      'Home' => null,
      'Anime' => ItemType.anime,
      'Manga' => ItemType.manga,
      'Novel' => ItemType.novel,
      _ => null,
    };
    final supportsContinueBar = tabKey == 'Home' ||
        tabKey == 'Anime' ||
        tabKey == 'Manga' ||
        tabKey == 'Novel';

    if (supportsContinueBar) {
      if (!isDesktop &&
          settings.showHomeContinueWatching.value &&
          mediaModeController.continueItemsFor(continueScope).isNotEmpty) {
        subWidget = HomeContinueWatchingBar(scope: continueScope);
        collapsibleSubWidget = true;
      }
    } else if (!settings.useLegacyNavbar) {
      if (tabKey == 'Discover') {
        subWidget = MediaModeSelector(
          isVertical: isDesktop,
          showPlayButton: false,
        );
      } else if (tabKey == 'Library') {
        subWidget = MediaModeSelector(
          isVertical: isDesktop,
          showPlayButton: false,
          isLibraryOrHistory: true,
        );
      } else if (tabKey == 'History') {
        subWidget = MediaModeSelector(
          isVertical: isDesktop,
          showPlayButton: true,
          isLibraryOrHistory: true,
        );
      } else if (tabKey == 'Stats') {
        final statsController = Get.isRegistered<UserStatsController>()
            ? Get.find<UserStatsController>()
            : Get.put(UserStatsController());
        subWidget = Obx(() => MediaModeSelector(
              isVertical: isDesktop,
              customOptions: const ['All', 'Anime', 'Manga', 'Novel'],
              selectedOption: statsController.activeFilter.value,
              onOptionSelected: (val) =>
                  statsController.activeFilter.value = val,
            ));
      }
    }

    switch (tabKey) {
      case 'Home':
        return NavItem(
          unselectedIcon: IconlyLight.home,
          selectedIcon: IconlyBold.home,
          onTap: onTap,
          label: context.l10n.navHome,
          subWidget: subWidget,
          collapsibleSubWidget: collapsibleSubWidget,
        );
      case 'Discover':
        return NavItem(
          unselectedIcon: Iconsax.discover_13,
          selectedIcon: Iconsax.discover5,
          onTap: onTap,
          label: context.l10n.navDiscover,
          subWidget: subWidget,
        );
      case 'Search':
        return NavItem(
          unselectedIcon: IconlyLight.search,
          selectedIcon: IconlyBold.search,
          onTap: onTap,
          label: context.l10n.navSearch,
          subWidget: subWidget,
        );
      case 'Library':
        return NavItem(
          unselectedIcon: HugeIcons.strokeRoundedLibrary,
          selectedIcon: HugeIcons.strokeRoundedLibrary,
          onTap: onTap,
          label: context.l10n.navLibrary,
          subWidget: subWidget,
        );
      case 'History':
        return NavItem(
          unselectedIcon: Iconsax.clock,
          selectedIcon: Iconsax.clock5,
          onTap: onTap,
          label: context.l10n.navHistory,
          subWidget: subWidget,
        );
      case 'Anime':
        return NavItem(
          unselectedIcon: Icons.movie_filter_outlined,
          selectedIcon: Icons.movie_filter_rounded,
          onTap: onTap,
          label: isSimkl ? context.l10n.navMovies : context.l10n.navAnime,
          subWidget: subWidget,
          collapsibleSubWidget: collapsibleSubWidget,
        );
      case 'Manga':
        return NavItem(
          unselectedIcon: isSimkl ? Iconsax.monitor : Iconsax.book,
          selectedIcon: isSimkl ? Iconsax.monitor5 : Iconsax.book,
          onTap: onTap,
          label: isSimkl ? context.l10n.navSeries : context.l10n.navManga,
          subWidget: subWidget,
          collapsibleSubWidget: collapsibleSubWidget,
        );
      case 'Novel':
        return NavItem(
          unselectedIcon: Icons.auto_stories_outlined,
          selectedIcon: Icons.auto_stories_rounded,
          onTap: onTap,
          label: context.l10n.navNovel,
          subWidget: subWidget,
          collapsibleSubWidget: collapsibleSubWidget,
        );
      case 'Extensions':
        return NavItem(
          unselectedIcon: Icons.extension_outlined,
          selectedIcon: Icons.extension_rounded,
          onTap: onTap,
          label: context.l10n.navExtensions,
          subWidget: subWidget,
        );
      case 'Stats':
        return NavItem(
          unselectedIcon: IconlyLight.chart,
          selectedIcon: IconlyBold.chart,
          onTap: onTap,
          label: context.l10n.navStats,
          subWidget: subWidget,
        );
      default:
        return NavItem(
          unselectedIcon: IconlyLight.home,
          selectedIcon: IconlyBold.home,
          onTap: onTap,
          label: tabKey,
          subWidget: subWidget,
        );
    }
  }

  @override
  void dispose() {
    _unregisterShortcuts?.call();
    _navCollapseController.dispose();
    Logger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authService = Get.put(ServiceHandler());
    return AnymeXScaffold(
        resizeToAvoidBottomInset: false,
        body: PlatformBuilder(
          strictMode: false,
          desktopBuilder: _buildDesktopLayout(context, authService),
          androidBuilder: _buildAndroidLayout(authService),
        ));
  }

  Widget _buildDesktopLayout(BuildContext context, ServiceHandler authService) {
    final settings = Get.find<Settings>();
    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Obx(() {
            Get.find<LocaleController>().currentLocale.value;
            final mediaModeController = Get.put(MediaModeController());
            final _ = mediaModeController.rxMode.value;
            final isSimkl = authService.serviceType.value == ServicesType.simkl ||
                authService.serviceType.value == ServicesType.trakt;
            final navTabs = _getNavTabs(authService, settings);
            final navRailWidth = settings.navBarStyle >= 2 ? 132.0 : 120.0;
            final validIndex = _selectedIndex.clamp(0, navTabs.length + 1);

            return SizedBox(
                width: navRailWidth,
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        children: [
                          ResponsiveNavBar(
                            isDesktop: true,
                            currentIndex: validIndex,
                            margin: const EdgeInsets.fromLTRB(12, 18, 12, 10),
                            items: [
                              NavItem(
                                  unselectedIcon: IconlyBold.profile,
                                  selectedIcon: IconlyBold.profile,
                                  onTap: (index) {
                                    return SettingsSheet.show(context);
                                  },
                                  label: context.l10n.navProfile,
                                  altIcon: Obx(() {
                                    final count = Get.find<SourceController>()
                                        .extensionUpdatesCount
                                        .value;
                                    int unread = 0;
                                    try {
                                      if (Get.isRegistered<AnilistAuth>()) {
                                        unread += Get.find<AnilistAuth>()
                                            .unreadAnilistCount
                                            .value;
                                      }
                                    } catch (_) {}
                                    try {
                                      if (Get.isRegistered<CommentumService>()) {
                                        unread += Get.find<CommentumService>()
                                            .unreadNotificationCount
                                            .value;
                                      }
                                    } catch (_) {}
                                    final avatar = CircleAvatar(
                                        radius: 21,
                                        backgroundColor: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainer
                                            .withValues(alpha: 0.3),
                                        child: authService.isLoggedIn.value
                                            ? ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(21),
                                                child: AnymeXImage(
                                                    width: 40,
                                                    height: 40,
                                                    fit: BoxFit.cover,
                                                    radius: 0,
                                                    imageUrl: authService
                                                            .profileData
                                                            .value
                                                            .avatar ??
                                                        ''),
                                              )
                                            : const Icon(
                                                IconlyBold.profile,
                                                size: 22,
                                              ));
                                    if (unread > 0) {
                                      return AnymeXBadge(
                                        label: unread > 99 ? '99+' : '$unread',
                                        backgroundColor:
                                            Theme.of(context).colorScheme.error,
                                        offset: const Offset(-4, -4),
                                        child: avatar,
                                      );
                                    }
                                    if (count > 0) {
                                      return AnymeXBadge(
                                        label: count.toString(),
                                        offset: const Offset(-4, -4),
                                        child: avatar,
                                      );
                                    }
                                    return avatar;
                                  })),
                              for (final tab in navTabs)
                                _getNavItemForTab(tab, isSimkl, _onItemTapped,
                                    isDesktop: true),
                              NavItem(
                                unselectedIcon: HugeIcons.strokeRoundedDownload04,
                                selectedIcon: HugeIcons.strokeRoundedDownload04,
                                onTap: _onItemTapped,
                                label: context.l10n.labelDownloads,
                                altIcon: Obx(() {
                                  int active = 0;
                                  if (Get.isRegistered<YtDlpDownloaderService>()) {
                                    active += Get.find<YtDlpDownloaderService>()
                                        .activeCount;
                                  }
                                  if (Get.isRegistered<DownloadController>()) {
                                    final dc = Get.find<DownloadController>();
                                    active += dc.activeTasks
                                        .where((t) =>
                                            t.status ==
                                            DownloadStatus.downloading)
                                        .length;
                                    active += dc.activeMangaTasks
                                        .where((t) =>
                                            t.status ==
                                            MangaDownloadStatus.downloading)
                                        .length;
                                  }
                                  final downloadsIdx = navTabs.length + 1;
                                  final isSelected = validIndex == downloadsIdx;
                                  final icon = Icon(
                                    HugeIcons.strokeRoundedDownload04,
                                    size: 24,
                                    color: isSelected
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.5),
                                  );
                                  if (active <= 0) return icon;
                                  return AnymeXBadge(
                                    label: active > 99 ? '99+' : '$active',
                                    offset: const Offset(4, -4),
                                    child: icon,
                                  );
                                }),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18, top: 4),
                      child: Tooltip(
                        message: context.l10n.settings,
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => navigate(() => const SettingsPage()),
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainer
                                    .withValues(
                                      alpha: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? 0.45
                                          : 0.85,
                                    ),
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.12),
                                ),
                              ),
                              child: Icon(
                                Icons.settings_outlined,
                                size: 24,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ));
          }),
          Expanded(
            child: Obx(() {
              final navTabs = _getNavTabs(authService, settings);
              final desktopRoutes = [
                const SizedBox.shrink(),
                for (final tab in navTabs) _getWidgetForTab(tab),
                const DownloadScreen(isTabScreen: true),
              ];
              final validIndex =
                  _selectedIndex.clamp(0, desktopRoutes.length - 1);
              final activeTabIndex = validIndex - 1;
              final activeTabKey =
                  (activeTabIndex >= 0 && activeTabIndex < navTabs.length)
                      ? navTabs[activeTabIndex]
                      : null;
              final desktopContinueScope = switch (activeTabKey) {
                'Home' => null,
                'Anime' => ItemType.anime,
                'Manga' => ItemType.manga,
                'Novel' => ItemType.novel,
                _ => null,
              };
              final showDesktopContinue =
                  settings.showHomeContinueWatching.value &&
                      (activeTabKey == 'Home' ||
                          activeTabKey == 'Anime' ||
                          activeTabKey == 'Manga' ||
                          activeTabKey == 'Novel');
              return Stack(
                children: [
                  LazyIndexedStack(
                    index: validIndex,
                    children: desktopRoutes,
                  ),
                  if (showDesktopContinue)
                    Positioned(
                      right: 20,
                      bottom: 20,
                      child: SizedBox(
                        width: 340,
                        child: HomeContinueWatchingBar(
                          scope: desktopContinueScope,
                        ),
                      ),
                    ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildAndroidLayout(ServiceHandler authService) {
    final settings = Get.find<Settings>();
    return Obx(() {
      Get.find<LocaleController>().currentLocale.value;
      final isSimkl = authService.serviceType.value == ServicesType.simkl ||
          authService.serviceType.value == ServicesType.trakt;
      final navTabs = _getNavTabs(authService, settings);
      final mobileRoutes = [
        for (final tab in navTabs) _getWidgetForTab(tab),
      ];
      final validIndex = _mobileSelectedIndex.clamp(0, mobileRoutes.length - 1);

      return PopScope(
          canPop: false,
          onPopInvoked: (bool didPop) async {
            if (didPop) return;
            final homeIndex = navTabs.indexOf('Home');
            if (validIndex != homeIndex && homeIndex != -1) {
              setState(() {
                _mobileSelectedIndex = homeIndex;
              });
            } else {
              const MethodChannel("com.ryan.anymex/utils")
                  .invokeMethod("exitApp");
            }
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(
              children: [
                NotificationListener<ScrollUpdateNotification>(
                  onNotification: (notification) {
                    if (!settings.navBarCollapseAnimation) {
                      _navCollapseController.expand();
                      return false;
                    }
                    if (notification.metrics.axis == Axis.vertical &&
                        notification.scrollDelta != null) {
                      final delta = notification.scrollDelta!;
                      if (delta > 12 && notification.metrics.pixels > 24) {
                        _navCollapseController.collapse();
                      } else if (delta < -14 ||
                          notification.metrics.pixels <= 4) {
                        _navCollapseController.expand();
                      }
                    }
                    return false;
                  },
                  child: LazyIndexedStack(
                    index: validIndex,
                    children: mobileRoutes,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ResponsiveNavBar(
                    isDesktop: false,
                    currentIndex: validIndex,
                    collapseController: _navCollapseController,
                    margin: EdgeInsets.only(
                        bottom: settings.bottomNavBarMargin,
                        left: 32,
                        right: 32,
                        top: 10),
                    items: [
                      for (final tab in navTabs)
                        _getNavItemForTab(tab, isSimkl, _onMobileItemTapped,
                            isDesktop: false),
                    ],
                  ),
                ),
              ],
            ),
            extendBody: true,
          ));
    });
  }
}
