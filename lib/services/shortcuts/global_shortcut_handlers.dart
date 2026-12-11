import 'package:anymex/controllers/theme.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/screens/library/online/manga_list.dart';
import 'package:anymex/screens/settings/registry/settings_registry.dart';
import 'package:anymex/screens/settings/settings.dart';
import 'package:anymex/screens/settings/sub_settings/settings_shortcuts.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

/// Registers the app-wide shortcuts (window, theme, settings pages, back).
/// Tab navigation and search are registered by the home screen itself since
/// they need its state. Returns a function that removes the handlers again.
VoidCallback registerGlobalShortcutHandlers() {
  final service = ShortcutService.maybe;
  if (service == null) return () {};

  void openSettingsCategory(String id) {
    for (final cat in SettingsRegistry.categories) {
      if (cat.id == id) {
        navigate(cat.destination);
        return;
      }
    }
  }

  ThemeController? theme() =>
      Get.isRegistered<ThemeController>() ? Get.find<ThemeController>() : null;

  void openAnimeMovieList() {
    final handler = Get.find<ServiceHandler>();
    if (handler.serviceType.value == ServicesType.extensions) return;
    final title = handler.serviceType.value == ServicesType.simkl
        ? 'Movies'
        : 'Anime List';
    navigate(() => AnimeList(
          data: handler.animeList.removeDupes(),
          title: title,
        ));
  }

  void openMangaShowsList() {
    final handler = Get.find<ServiceHandler>();
    switch (handler.serviceType.value) {
      case ServicesType.anilist:
      case ServicesType.mal:
        navigate(() => AnilistMangaList(
              data: handler.mangaList.removeDupes(),
            ));
        return;
      case ServicesType.simkl:
        navigate(() => AnimeList(
              data: handler.mangaList.removeDupes(),
              title: 'Shows',
            ));
        return;
      case ServicesType.extensions:
        return;
    }
  }

  return service.registerHandlers({
    // Back / exit fullscreen (same behaviour Escape always had)
    'nav.back': () {
      if (AnymeXTitleBar.isFullScreen.value) {
        AnymeXTitleBar.setFullScreen(false);
        return;
      }
      final ctx = Get.context;
      if (ctx != null && Navigator.of(ctx).canPop()) {
        Navigator.of(ctx).pop();
      }
    },

    // Window
    'window.fullscreen': () => AnymeXTitleBar.toggleFullScreen(),
    'window.minimize': () => windowManager.minimize(),

    // Theme
    'theme.toggle': () => theme()?.toggleTheme(),
    'theme.light': () => theme()?.setLightMode(),
    'theme.dark': () => theme()?.setDarkMode(),
    'theme.system': () => theme()?.setSystemMode(),
    'theme.oled': () {
      final t = theme();
      t?.toggleOled(!t.isOled);
    },

    // Tracker service
    'service.anilist': () => Get.find<ServiceHandler>()
        .changeService(ServicesType.anilist),
    'service.mal': () => Get.find<ServiceHandler>()
        .changeService(ServicesType.mal),
    'service.simkl': () => Get.find<ServiceHandler>()
        .changeService(ServicesType.simkl),

    // Current tracker's online lists
    'library.openAnimeMovieList': openAnimeMovieList,
    'library.openMangaShowsList': openMangaShowsList,

    // Settings pages
    'settings.open': () => navigate(() => const SettingsPage()),
    'settings.shortcuts': () => navigate(() => const SettingsShortcuts()),
    'settings.theme': () => openSettingsCategory('theme'),
    'settings.ui': () => openSettingsCategory('ui'),
    'settings.player': () => openSettingsCategory('player'),
    'settings.reader': () => openSettingsCategory('reader'),
    'settings.downloads': () => openSettingsCategory('downloads'),
    'settings.services': () => openSettingsCategory('services'),
    'settings.discord': () => openSettingsCategory('discord_rpc'),
    'settings.comments': () => openSettingsCategory('comments'),
    'settings.content': () => openSettingsCategory('common'),
    'settings.extensions': () => openSettingsCategory('extensions'),
    'settings.storage': () => openSettingsCategory('storage'),
    'settings.cloudSync': () => openSettingsCategory('cloud_sync'),
    'settings.network': () => openSettingsCategory('network'),
    'settings.logs': () => openSettingsCategory('logs'),
    'settings.donation': () => openSettingsCategory('donation'),
    'settings.about': () => openSettingsCategory('about'),
  });
}
