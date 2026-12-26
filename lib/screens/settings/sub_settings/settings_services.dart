import 'dart:convert';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/controllers/services/section_registry.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/models/ui/ui_adaptor.dart';
import 'package:anymex/screens/settings/sub_settings/settings_anilist_api.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/scroll_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsServices extends StatefulWidget {
  final int initialTab;

  const SettingsServices({super.key, this.initialTab = 0});

  static const List<ServicesType> serviceTabs = [
    ServicesType.anilist,
    ServicesType.mal,
    ServicesType.simkl,
    ServicesType.trakt,
    ServicesType.mangabaka,
    ServicesType.kitsu,
  ];

  static int tabIndexFor(ServicesType type) {
    final idx = serviceTabs.indexOf(type);
    return idx >= 0 ? idx + 1 : 0;
  }

  @override
  State<SettingsServices> createState() => _SettingsServicesState();
}

class _SettingsServicesState extends State<SettingsServices> {
  final settings = Get.find<Settings>();
  final serviceHandler = Get.find<ServiceHandler>();
  final anilistAuth = Get.find<AnilistAuth>();
  final malService = Get.find<MalService>();
  final simklService = Get.find<SimklService>();

  late int _selectedTab;
  bool _refreshingMal = false;
  final RxInt _homeCardsTick = 0.obs;
  bool _homeCardsDirty = false;

  static const _titleOverrideOptions = [
    'SERVICE_DEFAULT',
    'ENGLISH',
    'ROMAJI',
    'NATIVE',
  ];

  static const _malSortOptions = [
    'list_updated_at',
    'list_score',
    'anime_title',
    'anime_start_date',
  ];

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, SettingsServices.serviceTabs.length);
    _autoSyncLinkedAccounts();
  }

  @override
  void dispose() {
    if (_homeCardsDirty) {
      settings.uiSettings.refresh();
    }
    super.dispose();
  }

  Future<void> _autoSyncLinkedAccounts() async {
    if (!Get.isRegistered<CommentumService>()) return;
    final commentum = Get.find<CommentumService>();
    if (commentum.currentUserId == null) return;

    final malToken = AuthKeys.malAuthToken.get<String?>();
    final simklToken = AuthKeys.simklAuthToken.get<String?>();
    final anilistToken = AuthKeys.authToken.get<String?>();
    final primary = serviceHandler.serviceType.value.name.toLowerCase();

    if (primary != 'mal' && malToken != null && malToken.isNotEmpty) {
      try {
        await commentum.linkAccount(
          targetClientType: 'mal',
          targetAccessToken: malToken,
        );
      } catch (_) {}
    }
    if (primary != 'simkl' && simklToken != null && simklToken.isNotEmpty) {
      try {
        await commentum.linkAccount(
          targetClientType: 'simkl',
          targetAccessToken: simklToken,
        );
      } catch (_) {}
    }
    if (primary != 'anilist' &&
        anilistToken != null &&
        anilistToken.isNotEmpty) {
      try {
        await commentum.linkAccount(
          targetClientType: 'anilist',
          targetAccessToken: anilistToken,
        );
      } catch (_) {}
    }

    final extraAccounts = <String, String?>{
      'trakt': serviceHandler.traktService.auth.accessToken,
      'mangabaka': serviceHandler.mangabakaService.auth.accessToken,
      'mangaupdates': serviceHandler.mangaupdatesService.auth.sessionToken,
      'kitsu': serviceHandler.kitsuService.auth.accessToken,
      'discord': DiscordKeys.token.get(''),
    };
    for (final entry in extraAccounts.entries) {
      final token = entry.value;
      if (primary == entry.key ||
          token == null ||
          token.isEmpty) {
        continue;
      }
      try {
        await commentum.linkAccount(
          targetClientType: entry.key,
          targetAccessToken: token,
        );
      } catch (_) {}
    }
  }

  void _showLogoutDialog(OnlineService service, String title) {
    AnymeXDialog(
      title: context.l10n.logOut,
      message: context.l10n.areYouSureYouWantTo4(title),
      confirmText: context.l10n.logOut,
      cancelText: context.l10n.cancel,
      onConfirm: () => service.logout(),
    ).show(context);
  }

  String _titleOverrideLabel(String value) {
    final l = context.l10n;
    return switch (value) {
      'ENGLISH' => l.englishOverridesAlAndMal,
      'ROMAJI' => l.romajiOverridesAlAndMal,
      'NATIVE' => l.nativeScriptOriginal,
      _ => l.serviceDefault,
    };
  }

  String _titleOverrideSubtitle(String value) {
    return switch (value) {
      'ENGLISH' => 'Always show English titles on AniList & MAL',
      'ROMAJI' => 'Always show Romaji titles on AniList & MAL',
      'NATIVE' => 'Show original Japanese / native script titles',
      _ => 'Follow each service’s default preference',
    };
  }

  String _malSortLabel(String value) {
    final l = context.l10n;
    return switch (value) {
      'list_score' => l.scoreHighestFirst,
      'anime_title' => l.titleAZ,
      'anime_start_date' => l.startDateNewest,
      _ => l.lastUpdatedSort,
    };
  }

  String _malSortSubtitle(String value) {
    return switch (value) {
      'list_score' => 'Your top rated at the top',
      'anime_title' => 'Alphabetical order',
      'anime_start_date' => 'Latest releases first',
      _ => 'Recently changed entries first',
    };
  }

  Map<String, bool> _homeCardsMapFor(ServicesType type) {
    final defaults = UISettings();
    defaults.normalizeMaps();
    final (existing, validKeys) = switch (type) {
      ServicesType.mal => (
          settings.homePageCardsMal,
          defaults.homePageCardsMal,
        ),
      ServicesType.simkl => (
          settings.homePageCardsSimkl,
          defaults.homePageCardsSimkl,
        ),
      _ => (
          settings.homePageCards,
          defaults.homePageCards,
        ),
    };
    final result = <String, bool>{};
    for (final entry in existing.entries) {
      if (validKeys.containsKey(entry.key)) {
        result[entry.key] = entry.value;
      }
    }
    for (final entry in validKeys.entries) {
      result.putIfAbsent(entry.key, () => entry.value);
    }
    return result;
  }

  void _saveHomeCardsMap(ServicesType type, Map<String, bool> map) {
    final copy = Map<String, bool>.from(map);
    if (type == ServicesType.mal) {
      settings.uiSettings.value.homePageCardsMal = copy;
      UISettingsKeys.homePageCardsMal.set(jsonEncode(copy));
    } else if (type == ServicesType.simkl) {
      settings.uiSettings.value.homePageCardsSimkl = copy;
      UISettingsKeys.homePageCardsSimkl.set(jsonEncode(copy));
    } else {
      settings.uiSettings.value.homePageCards = copy;
      UISettingsKeys.homePageCards.set(jsonEncode(copy));
    }
    _homeCardsDirty = true;
    _homeCardsTick.value++;
  }

  void _toggleHomeCard(ServicesType type, String key) {
    final map = _homeCardsMapFor(type);
    map[key] = !(map[key] ?? true);
    _saveHomeCardsMap(type, map);
  }

  void _reorderHomeCards(ServicesType type, int oldIndex, int newIndex) {
    final entries = _homeCardsMapFor(type).entries.toList();
    if (oldIndex < newIndex) newIndex -= 1;
    final moved = entries.removeAt(oldIndex);
    entries.insert(newIndex, moved);
    _saveHomeCardsMap(type, {for (final e in entries) e.key: e.value});
  }

  void _resetHomeCards(ServicesType type) {
    final defaults = UISettings();
    defaults.normalizeMaps();
    final validKeys = switch (type) {
      ServicesType.mal => defaults.homePageCardsMal,
      ServicesType.simkl => defaults.homePageCardsSimkl,
      _ => defaults.homePageCards,
    };
    _saveHomeCardsMap(type, validKeys);
  }

  void _showTitleOverrideDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AnymeXDialog(
        title: context.l10n.titleLanguageOverride,
        showCancelButton: false,
        confirmText: context.l10n.actionClose,
        onConfirm: () {},
        contentWidget: AnymeXTileBuilder<String>(
          items: _titleOverrideOptions,
          isSelected: (item) => settings.titleLanguageOverride.value == item,
          isRadio: true,
          getTitle: _titleOverrideLabel,
          getSubtitle: _titleOverrideSubtitle,
          onItemPressed: (item) {
            settings.setTitleLanguageOverride(item);
            Navigator.pop(ctx);
          },
        ),
      ),
    );
  }

  void _showMalSortDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AnymeXDialog(
        title: context.l10n.malListSortOrder,
        showCancelButton: false,
        confirmText: context.l10n.actionClose,
        onConfirm: () {},
        contentWidget: AnymeXTileBuilder<String>(
          items: _malSortOptions,
          isSelected: (item) => settings.malListSortOrder.value == item,
          isRadio: true,
          getTitle: _malSortLabel,
          getSubtitle: _malSortSubtitle,
          onItemPressed: (item) {
            settings.setMalListSortOrder(item);
            Navigator.pop(ctx);
          },
        ),
      ),
    );
  }

  Future<void> _refreshMalData() async {
    if (_refreshingMal) return;
    setState(() => _refreshingMal = true);
    try {
      await malService.refresh();
      snackBar('MyAnimeList data refreshed');
    } catch (_) {
      snackBar('Failed to refresh MyAnimeList');
    } finally {
      if (mounted) {
        setState(() => _refreshingMal = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.serviceSettings,
      body: Builder(
        builder: (ctx) {
          final headerHeight = AnymeXHeaderScope.of(ctx);
          return ScrollWrapper(
            comfortPadding: false,
            customPadding: EdgeInsets.fromLTRB(16, headerHeight, 16, 28),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: AnymeXTabBar(
                  selectTabs: [
                    'General',
                    for (final type in SettingsServices.serviceTabs)
                      type == ServicesType.mal ? 'MAL' : type.displayName,
                  ],
                  icons: [
                    Icons.tune_rounded,
                    for (final _ in SettingsServices.serviceTabs) null,
                  ],
                  iconBuilders: [
                    null,
                    for (final type in SettingsServices.serviceTabs)
                      type.iconAsset != null
                          ? (color, size) => Image.asset(
                                type.iconAsset!,
                                width: size,
                                height: size,
                                color: type.tintIcon ? color : null,
                              )
                          : null,
                  ],
                  selectedIndex: _selectedTab,
                  theme: AnymeXTabBarTheme.expandingCapsule,
                  size: AnymeXTabBarSize.s,
                  minTabWidth: 96,
                  onTabSelected: (idx) => setState(() => _selectedTab = idx),
                ),
              ),
              if (_selectedTab == 0)
                _buildGeneralTab()
              else
                switch (SettingsServices.serviceTabs[_selectedTab - 1]) {
                  ServicesType.anilist => _buildAnilistTab(),
                  ServicesType.mal => _buildMalTab(),
                  ServicesType.simkl => _buildSimklTab(),
                  final type => _buildDynamicServiceTab(type),
                },
            ],
          );
        },
      ),
    );
  }

  String _customListLabel(String key) {
    final parsed = Settings.parseHomeCustomListKey(key);
    if (parsed == null) return key;
    final typeLabel = switch (parsed.mediaTypeIndex) {
      1 => context.l10n.anime,
      2 => context.l10n.novel,
      _ => context.l10n.manga,
    };
    return '${parsed.listName} ($typeLabel)';
  }

  void _toggleHomeCustomList(
      OfflineStorageController storage, String key) {
    final map = settings.resolveHomeCustomListsMap(storage.allCustomLists);
    map[key] = !(map[key] ?? false);
    settings.saveHomeCustomLists(map);
  }

  void _reorderHomeCustomLists(
      OfflineStorageController storage, int oldIndex, int newIndex) {
    final entries =
        settings.resolveHomeCustomListsMap(storage.allCustomLists).entries.toList();
    if (oldIndex < newIndex) newIndex -= 1;
    final moved = entries.removeAt(oldIndex);
    entries.insert(newIndex, moved);
    settings.saveHomeCustomLists({for (final e in entries) e.key: e.value});
  }

  void _setAllHomeCustomLists(
      OfflineStorageController storage, bool enabled) {
    final map = settings.resolveHomeCustomListsMap(storage.allCustomLists);
    settings.saveHomeCustomLists({for (final key in map.keys) key: enabled});
  }

  void _resetHomeCustomLists(OfflineStorageController storage) {
    _setAllHomeCustomLists(storage, false);
  }

  Widget _buildGeneralTab() {
    final askForTrack = General.shouldAskForTrack.get<bool>(true);
    final autoSwitchToComplete =
        General.autoSwitchToComplete.get<bool>(true);
    final promptToRateOnCompletion =
        General.promptToRateOnCompletion.get<bool>(true);
    final storage = Get.find<OfflineStorageController>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXSectionBuilder(
          title: context.l10n.serviceOverrides,
          children: [
            Obx(
              () => AnymeXTile(
                icon: Icons.translate_rounded,
                title: context.l10n.titleLanguageOverride,
                subtitle: _titleOverrideLabel(
                    settings.titleLanguageOverride.value),
                onTap: _showTitleOverrideDialog,
              ),
            ),
            AnymeXTile.toggle(
              icon: Icons.touch_app_rounded,
              title: context.l10n.askForTrackingPermission,
              subtitle: context.l10n.askBeforeUpdatingTrackingProgress,
              value: askForTrack,
              onChanged: (v) {
                General.shouldAskForTrack.set(v);
                setState(() {});
              },
            ),
            AnymeXTile.toggle(
              icon: Icons.check_circle_outline_rounded,
              title: context.l10n.autoSwitchToComplete,
              subtitle: context.l10n.automaticallyMarkCompletedWhenFinished,
              value: autoSwitchToComplete,
              onChanged: (v) {
                General.autoSwitchToComplete.set(v);
                setState(() {});
              },
            ),
            AnymeXTile.toggle(
              icon: Icons.star_rate_rounded,
              title: context.l10n.rateAndCompletePopup,
              subtitle: context.l10n.promptToRateAfterFinalEpisode,
              value: promptToRateOnCompletion,
              onChanged: (v) {
                General.promptToRateOnCompletion.set(v);
                setState(() {});
              },
            ),
          ],
        ),
        AnymeXSectionBuilder(
          title: context.l10n.homeCustomLists,
          children: [
            _buildReorderableChecklistTile(
              icon: Icons.bookmarks_outlined,
              title: context.l10n.libraryCustomLists,
              keyPrefix: 'home-custom-lists',
              getItems: () {
                storage.customListsRevision.value;
                final map =
                    settings.resolveHomeCustomListsMap(storage.allCustomLists);
                return [
                  for (final e in map.entries)
                    (
                      id: e.key,
                      label: _customListLabel(e.key),
                      enabled: e.value,
                    ),
                ];
              },
              onToggle: (id) => _toggleHomeCustomList(storage, id),
              onReorder: (o, n) => _reorderHomeCustomLists(storage, o, n),
              onSetAll: (v) => _setAllHomeCustomLists(storage, v),
              onReset: () => _resetHomeCustomLists(storage),
            ),
          ],
        ),
        AnymeXSectionBuilder(
          title: context.l10n.activeTrackingService,
          children: [
            for (final type in SettingsServices.serviceTabs)
              _buildServiceSwitcherTile(
                title: type.displayName,
                assetPath: type.iconAsset ?? '',
                type: type,
                service: type.onlineService,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildServiceSwitcherTile({
    required String title,
    required String assetPath,
    required ServicesType type,
    required OnlineService service,
  }) {
    final colors = context.colors;
    return Obx(() {
      final isCurrent = serviceHandler.serviceType.value == type;
      final loggedIn = service.isLoggedIn.value;
      final username = service.profileData.value.name ?? 'User';

      return AnymeXTile(
        leading: Image.asset(
          assetPath,
          width: 24,
          height: 24,
          color: type.tintIcon
              ? (isCurrent ? colors.primary : colors.onSurface)
              : null,
        ),
        title: title,
        subtitle: loggedIn
            ? context.l10n.connectedAs(username)
            : context.l10n.notConnected,
        trailing: Icon(
          isCurrent
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_off_rounded,
          color: isCurrent ? colors.primary : colors.onSurface.opaque(0.4),
        ),
        onTap: () => serviceHandler.changeService(type),
      );
    });
  }

  String _scopedHomeListLabel(String key) {
    final parsed = Settings.parseAnilistCustomListKey(key);
    if (parsed == null) return key;
    final typeLabel = parsed.isManga ? context.l10n.manga : context.l10n.anime;
    return '${parsed.listName} ($typeLabel)';
  }

  Map<String, bool> _resolvedAnilistCustomListsMap() {
    final hasProfileLists = anilistAuth.hasProfileCustomListsLoaded.value;
    return settings.resolveAnilistCustomListsMap(
      anilistAuth.animeCustomLists.value,
      anilistAuth.mangaCustomLists.value,
      extraAnimeNames: anilistAuth.profileAnimeCustomLists.toList(),
      extraMangaNames: anilistAuth.profileMangaCustomLists.toList(),
      preferExtraNamesOnly: hasProfileLists,
    );
  }

  Map<String, bool> _resolvedMalTagListsMap() {
    return settings.resolveMalTagListsMap(
      malService.animeTagLists.value,
      malService.mangaTagLists.value,
    );
  }

  Widget _buildScopedHomeListsTile({
    required String title,
    required String keyPrefix,
    required Map<String, bool> Function() resolveMap,
    required void Function(Map<String, bool> map) saveMap,
  }) {
    return _buildReorderableChecklistTile(
      icon: Icons.bookmarks_outlined,
      title: title,
      keyPrefix: keyPrefix,
      getItems: () {
        final map = resolveMap();
        return [
          for (final e in map.entries)
            (
              id: e.key,
              label: _scopedHomeListLabel(e.key),
              enabled: e.value,
            ),
        ];
      },
      onToggle: (key) {
        final map = resolveMap();
        map[key] = !(map[key] ?? false);
        saveMap(map);
      },
      onReorder: (oldIndex, newIndex) {
        final entries = resolveMap().entries.toList();
        if (oldIndex < newIndex) newIndex -= 1;
        final moved = entries.removeAt(oldIndex);
        entries.insert(newIndex, moved);
        saveMap({for (final e in entries) e.key: e.value});
      },
      onSetAll: (enabled) {
        final map = resolveMap();
        saveMap({for (final key in map.keys) key: enabled});
      },
      onReset: () {
        final map = resolveMap();
        saveMap({for (final key in map.keys) key: false});
      },
    );
  }

  Widget _buildAnilistTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Obx(() => _buildAccountBanner(
              title: 'AniList Account',
              assetPath: 'assets/images/anilist-icon.png',
              service: serviceHandler.anilistService,
              onRefresh: () => serviceHandler.anilistService.refresh(),
            )),
        _buildUnifiedCarouselsSection(serviceType: ServicesType.anilist),
        Obx(() {
          if (!anilistAuth.isLoggedIn.value) {
            return AnymeXSectionBuilder(
              title: 'AniList Account Settings',
              children: [
                AnymeXTile(
                  icon: Icons.login_rounded,
                  title: 'Connect AniList to configure API settings',
                  subtitle:
                      'Score format, title language, notifications, and custom lists appear here when signed in',
                  onTap: () => serviceHandler.anilistService.login(context),
                ),
              ],
            );
          }
          return const SettingsAnilistApi(embedded: true);
        }),
      ],
    );
  }

  Widget _buildMalTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Obx(() => _buildAccountBanner(
              title: 'MyAnimeList Account',
              assetPath: 'assets/images/mal-icon.png',
              service: serviceHandler.malService,
              onRefresh: _refreshingMal ? null : _refreshMalData,
            )),
        AnymeXSectionBuilder(
          title: context.l10n.myAnimeListSettings,
          children: [
            Obx(
              () => AnymeXTile(
                icon: Icons.sort_rounded,
                title: context.l10n.defaultListSortOrder,
                subtitle: _malSortLabel(settings.malListSortOrder.value),
                onTap: _showMalSortDialog,
              ),
            ),
            Obx(
              () => AnymeXTile.toggle(
                icon: Icons.warning_amber_rounded,
                title: context.l10n.includeNsfwInSearchAndFeed,
                subtitle: context.l10n.includeNsfwMalDesc,
                value: settings.malIncludeNsfw.value,
                onChanged: (v) => settings.setMalIncludeNsfw(v),
              ),
            ),
            if (malService.isLoggedIn.value)
              AnymeXTile(
                icon: Icons.sync_rounded,
                title: context.l10n.syncMyAnimeListLists,
                subtitle: _refreshingMal
                    ? context.l10n.refreshingLists
                    : context.l10n.reloadAnimeAndMangaListsFromMal,
                onTap: _refreshMalData,
              ),
          ],
        ),
        _buildUnifiedCarouselsSection(serviceType: ServicesType.mal),
      ],
    );
  }

  Widget _buildSimklTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Obx(() => _buildAccountBanner(
              title: 'Simkl Account',
              assetPath: 'assets/images/simkl-icon.png',
              service: serviceHandler.simklService,
              onRefresh: () => serviceHandler.simklService.refresh(),
            )),
        _buildUnifiedCarouselsSection(serviceType: ServicesType.simkl),
      ],
    );
  }

  Widget _buildDynamicServiceTab(ServicesType type) {
    final service = type.onlineService;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Obx(() => _buildAccountBanner(
              title: '${type.displayName} Account',
              assetPath: type.iconAsset ?? '',
              tintIcon: type.tintIcon,
              service: service,
              onRefresh: () => service.refresh(),
            )),
        _buildUnifiedCarouselsSection(serviceType: type),
      ],
    );
  }

  Widget _buildAccountBanner({
    required String title,
    required String assetPath,
    required OnlineService service,
    bool tintIcon = true,
    VoidCallback? onRefresh,
  }) {
    final colors = context.colors;
    final loggedIn = service.isLoggedIn.value;
    final username = service.profileData.value.name ?? 'User';
    final avatar = loggedIn ? service.profileData.value.avatar : null;

    return AnymeXSectionBuilder(
      title: 'Connection',
      children: [
        AnymeXTile(
          leading: loggedIn && avatar != null && avatar.isNotEmpty
              ? Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(shape: BoxShape.circle),
                  clipBehavior: Clip.antiAlias,
                  child: CachedNetworkImage(
                    imageUrl: avatar,
                    cacheManager: AnymeXCacheManager.instance,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Image.asset(
                      assetPath,
                      width: 24,
                      height: 24,
                      color: tintIcon ? colors.primary : null,
                    ),
                  ),
                )
              : Image.asset(
                  assetPath,
                  width: 24,
                  height: 24,
                  color: tintIcon ? colors.primary : null,
                ),
          title: title,
          subtitle: loggedIn
              ? context.l10n.connectedAs(username)
              : context.l10n.notConnected,
          trailing: loggedIn
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      tooltip: 'Refresh',
                      onPressed: onRefresh,
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.logout_rounded,
                        size: 20,
                        color: colors.error,
                      ),
                      tooltip: context.l10n.logOut,
                      onPressed: () => _showLogoutDialog(service, title),
                    ),
                  ],
                )
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.12, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AnymeXText.semiBold(
                    context.l10n.connect,
                    size: 12,
                    color: colors.primary,
                  ),
                ),
          onTap: loggedIn
              ? onRefresh
              : () async {
                  await service.login(context);
                  await _autoSyncLinkedAccounts();
                },
        ),
      ],
    );
  }

  void _setAllHomeCards(ServicesType type, bool enabled) {
    final map = _homeCardsMapFor(type);
    _saveHomeCardsMap(type, {for (final key in map.keys) key: enabled});
  }

  static const _homeElementIds = {
    'Stories',
    'Anime List Button',
    'Manga List Button',
    'Novel List Button',
    'Movies List Button',
    'Series List Button',
    'List Buttons',
  };

  IconData _iconForHomeElement(String id) => switch (id) {
        'Stories' => Icons.auto_stories_rounded,
        'Anime List Button' => Icons.movie_filter_rounded,
        'Manga List Button' => Icons.menu_book_rounded,
        'Novel List Button' => Icons.book_rounded,
        'Movies List Button' => Icons.movie_filter_rounded,
        'Series List Button' => Icons.tv_rounded,
        _ => Icons.view_list_rounded,
      };

  Widget _buildUnifiedCarouselsSection({
    required ServicesType serviceType,
  }) {
    final registry = SectionRegistry.to;
    final scopes = registry.scopesForService(serviceType);
    final homeScope = scopes.firstWhereOrNull((s) => s.page == 'home');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (homeScope != null)
          Obx(() {
            final elementEntries = registry
                .entriesFor(homeScope)
                .where((e) => _homeElementIds.contains(e.id))
                .toList();
            if (elementEntries.isEmpty) return const SizedBox.shrink();
            return AnymeXSectionBuilder(
              title: 'Home Page Elements',
              children: [
                for (final entry in elementEntries)
                  AnymeXTile.toggle(
                    icon: _iconForHomeElement(entry.id),
                    title: registry.titleFor(homeScope, entry.id),
                    value: entry.enabled,
                    onChanged: (_) => registry.toggle(homeScope, entry.id),
                  ),
              ],
            );
          }),
        AnymeXSectionBuilder(
          title: context.l10n.browseAndHomeCarousels,
          children: [
            if (serviceType == ServicesType.anilist)
              _buildScopedHomeListsTile(
                title: context.l10n.anilistCustomLists,
                keyPrefix: 'home-anilist-custom-lists',
                resolveMap: _resolvedAnilistCustomListsMap,
                saveMap: settings.saveAnilistHomeCustomLists,
              ),
            if (serviceType == ServicesType.mal)
              _buildScopedHomeListsTile(
                title: context.l10n.malTagLists,
                keyPrefix: 'home-mal-tag-lists',
                resolveMap: _resolvedMalTagListsMap,
                saveMap: settings.saveMalHomeTagLists,
              ),
            for (final scope in scopes) _buildSectionScopeExpansionTile(scope),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionScopeExpansionTile(SectionScope scope) {
    final registry = SectionRegistry.to;
    return _buildReorderableChecklistTile(
      icon: Icons.view_carousel_rounded,
      title: '${scope.displayLabel} Carousels',
      keyPrefix: scope.key,
      getItems: () => [
        for (final item in registry.entriesFor(scope))
          if (!_homeElementIds.contains(item.id))
            (
              id: item.id,
              label: registry.titleFor(scope, item.id),
              enabled: item.enabled,
            ),
      ],
      onToggle: (id) => registry.toggle(scope, id),
      onReorder: (o, n) => registry.reorder(scope, o, n),
      onSetAll: (v) {
        for (final item in registry.entriesFor(scope).toList()) {
          if (!_homeElementIds.contains(item.id) && item.enabled != v) {
            registry.toggle(scope, item.id);
          }
        }
      },
      onReset: () => registry.reset(scope),
    );
  }

  Widget _buildReorderableChecklistTile({
    required IconData icon,
    required String title,
    required String keyPrefix,
    required List<({String id, String label, bool enabled})> Function()
        getItems,
    required void Function(String id) onToggle,
    required void Function(int oldIndex, int newIndex) onReorder,
    required void Function(bool enabled) onSetAll,
    required VoidCallback onReset,
  }) {
    final colors = context.colors;
    return Obx(() {
      final items = getItems();
      final enabledCount = items.where((e) => e.enabled).length;

      return AnymeXExpansionTile(
        icon: icon,
        title: title,
        subtitle: '$enabledCount of ${items.length} enabled',
        content: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onReset,
                    child: AnymeXText.semiBold(
                      context.l10n.resetOrder,
                      size: 12,
                      color: colors.onSurface.opaque(0.7),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () => onSetAll(true),
                    child: AnymeXText.semiBold(
                      context.l10n.enableAll,
                      size: 12,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () => onSetAll(false),
                    child: AnymeXText.semiBold(
                      context.l10n.disableAll,
                      size: 12,
                      color: colors.onSurface.opaque(0.7),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorder: onReorder,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final on = item.enabled;
                  final first = index == 0 || items[index - 1].enabled != on;
                  final last = index == items.length - 1 ||
                      items[index + 1].enabled != on;
                  final t = first ? 24.0 : 6.0;
                  final b = last ? 24.0 : 6.0;
                  final gap = index == 0 ? 0.0 : (first ? 9.0 : 3.0);
                  final radius = BorderRadius.vertical(
                    top: Radius.circular(t),
                    bottom: Radius.circular(b),
                  );
                  final bg = on
                      ? colors.primary.opaque(0.18, iReallyMeanIt: true)
                      : colors.surfaceContainer.opaque(
                          0.45,
                          iReallyMeanIt: true,
                        );

                  return AnimatedContainer(
                    key: ValueKey('$keyPrefix-${item.id}'),
                    duration: const Duration(milliseconds: 300),
                    curve: const Cubic(0.34, 1.3, 0.64, 1),
                    margin: EdgeInsets.only(top: gap),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: radius,
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                11,
                                14,
                                11,
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 350),
                                curve: const Cubic(0.34, 1.4, 0.64, 1),
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: on
                                      ? colors.primary.opaque(
                                          0.22,
                                          iReallyMeanIt: true,
                                        )
                                      : colors.surfaceContainerHighest.opaque(
                                          0.55,
                                          iReallyMeanIt: true,
                                        ),
                                  borderRadius: BorderRadius.circular(
                                    on ? 18 : 10,
                                  ),
                                ),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  size: 18,
                                  color: on
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onToggle(item.id),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  0,
                                  16,
                                  18,
                                  16,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: AnymeXText.semiBold(
                                        item.label,
                                        size: 16,
                                        color: on
                                            ? colors.primary
                                            : colors.onSurface,
                                        maxLines: 1,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: on
                                            ? colors.primary
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          width: 2,
                                          color: on
                                              ? colors.primary
                                              : colors.outline,
                                        ),
                                      ),
                                      child: Center(
                                        child: AnimatedOpacity(
                                          opacity: on ? 1.0 : 0.0,
                                          duration: const Duration(
                                            milliseconds: 300,
                                          ),
                                          curve: const Cubic(
                                            0.34,
                                            1.7,
                                            0.64,
                                            1,
                                          ),
                                          child: AnimatedScale(
                                            scale: on ? 1.0 : 0.0,
                                            duration: const Duration(
                                              milliseconds: 300,
                                            ),
                                            curve: const Cubic(
                                              0.34,
                                              1.7,
                                              0.64,
                                              1,
                                            ),
                                            child: Icon(
                                              Icons.check_rounded,
                                              size: 18,
                                              color: colors.onPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    });
  }
}
