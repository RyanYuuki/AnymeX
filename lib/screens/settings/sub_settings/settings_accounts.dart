import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/screens/settings/sub_settings/settings_services.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/scroll_wrapper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsAccounts extends StatefulWidget {
  const SettingsAccounts({super.key});

  @override
  State<SettingsAccounts> createState() => _SettingsAccountsState();
}

class _SettingsAccountsState extends State<SettingsAccounts> {
  late bool shouldAskForPermission;
  late bool autoSwitchToComplete;
  late bool promptToRateOnCompletion;

  @override
  void initState() {
    super.initState();
    shouldAskForPermission = General.shouldAskForTrack.get<bool>(true);
    autoSwitchToComplete = General.autoSwitchToComplete.get<bool>(true);
    promptToRateOnCompletion =
        General.promptToRateOnCompletion.get<bool>(true);
    _autoSyncLinkedAccounts();
  }

  Future<void> _autoSyncLinkedAccounts() async {
    if (!Get.isRegistered<CommentumService>()) return;
    final commentum = Get.find<CommentumService>();
    if (commentum.currentUserId == null) return;

    final malToken = AuthKeys.malAuthToken.get<String?>();
    final simklToken = AuthKeys.simklAuthToken.get<String?>();
    final anilistToken = AuthKeys.authToken.get<String?>();

    final primary =
        Get.find<ServiceHandler>().serviceType.value.name.toLowerCase();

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

    final handler = Get.find<ServiceHandler>();
    final extraAccounts = <String, String?>{
      'trakt': handler.traktService.auth.accessToken,
      'mangabaka': handler.mangabakaService.auth.accessToken,
      'mangaupdates': handler.mangaupdatesService.auth.sessionToken,
      'kitsu': handler.kitsuService.auth.accessToken,
      'discord': DiscordKeys.token.get(''),
    };
    for (final entry in extraAccounts.entries) {
      final token = entry.value;
      if (primary == entry.key || token == null || token.isEmpty) {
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

  void _showLogoutDialog(
    BuildContext context,
    OnlineService service,
    String title,
  ) {
    AnymeXDialog(
      title: context.l10n.logOut,
      message: context.l10n.areYouSureYouWantTo4(title.toString()),
      confirmText: context.l10n.logOut,
      cancelText: context.l10n.cancel,
      onConfirm: () => service.logout(),
    ).show(context);
  }

  Widget _buildServiceIcon(
    BuildContext context,
    String? avatarUrl,
    bool isLogged,
    String serviceIcon,
  ) {
    final colors = context.colors;
    if (isLogged && avatarUrl != null && avatarUrl.isNotEmpty) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(shape: BoxShape.circle),
        clipBehavior: Clip.antiAlias,
        child: CachedNetworkImage(
          imageUrl: avatarUrl,
          cacheManager: AnymeXCacheManager.instance,
          fit: BoxFit.cover,
          errorWidget: (c, o, s) => Padding(
            padding: const EdgeInsets.all(6),
            child: Image.asset(
              'assets/images/$serviceIcon',
              fit: BoxFit.contain,
              color: Colors.white,
              errorBuilder: (c, o, s) => const Icon(Icons.person),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 38,
      height: 38,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.35),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Image.asset(
        'assets/images/$serviceIcon',
        fit: BoxFit.contain,
        color: colors.primary,
        errorBuilder: (c, o, s) => const Icon(Icons.account_circle_outlined),
      ),
    );
  }

  Widget _buildTrackingServiceTile(
    BuildContext context, {
    required String serviceIcon,
    required OnlineService service,
    required String title,
  }) {
    final colors = context.colors;

    return Obx(() {
      final bool isLogged = service.isLoggedIn.value;
      final String username =
          isLogged ? (service.profileData.value.name ?? "User") : "";
      final String? avatar = isLogged ? service.profileData.value.avatar : null;

      return AnymeXTile(
        leading: _buildServiceIcon(context, avatar, isLogged, serviceIcon),
        title: title,
        subtitle: isLogged ? context.l10n.connectedAs(username) : context.l10n.notConnected,
        subtitleStyle: isLogged
            ? TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w500,
              )
            : null,
        showChevron: !isLogged,
        onTap: isLogged
            ? () {
                final tab = switch (title.toLowerCase()) {
                  'anilist' => 1,
                  'myanimelist' => 2,
                  'simkl' => 3,
                  _ => 0,
                };
                navigate(() => SettingsServices(initialTab: tab));
              }
            : () async {
                await service.login(context);
                _autoSyncLinkedAccounts();
              },
        trailing: isLogged
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.settings_outlined, size: 20),
                    tooltip: 'Service Settings',
                    onPressed: () {
                      final tab = switch (title.toLowerCase()) {
                        'anilist' => 1,
                        'myanimelist' => 2,
                        'simkl' => 3,
                        _ => 0,
                      };
                      navigate(() => SettingsServices(initialTab: tab));
                    },
                  ),
                  IconButton(
                    icon: Icon(Icons.logout_rounded,
                        size: 20, color: colors.error),
                    tooltip: context.l10n.logOut,
                    onPressed: () => _showLogoutDialog(context, service, title),
                  ),
                ],
              )
            : Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: colors.primary.opaque(0.12, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AnymeXText(
                  context.l10n.connect,
                  variant: TextVariant.bold,
                  size: 12,
                  color: colors.primary,
                ),
              ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final serviceHandler = Get.find<ServiceHandler>();

    final services = [
      {
        'serviceIcon': 'anilist-icon.png',
        'service': serviceHandler.anilistService,
        'title': 'Anilist',
      },
      {
        'serviceIcon': 'mal-icon.png',
        'service': serviceHandler.malService,
        'title': 'MyAnimeList',
      },
      {
        'serviceIcon': 'simkl-icon.png',
        'service': serviceHandler.simklService,
        'title': 'Simkl',
      },
    ];

    services.sort((a, b) =>
        (b['service'] == serviceHandler.onlineService ? 1 : 0)
            .compareTo(a['service'] == serviceHandler.onlineService ? 1 : 0));

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.trackingAccounts,
      body: Builder(
        builder: (ctx) => ScrollWrapper(
          comfortPadding: false,
          customPadding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 30.0),
          children: [
            SizedBox(height: AnymeXHeaderScope.of(ctx)),
            AnymeXSectionBuilder(
              title: context.l10n.trackingServices,
              children: services
                  .map((s) => _buildTrackingServiceTile(
                        context,
                        serviceIcon: s['serviceIcon'] as String,
                        service: s['service'] as OnlineService,
                        title: s['title'] as String,
                      ))
                  .toList(),
            ),
            const SizedBox(height: 16),
            AnymeXSectionBuilder(
              title: context.l10n.trackingBehavior,
              children: [
                AnymeXTile.toggle(
                  icon: Icons.touch_app_rounded,
                  title: context.l10n.askForTrackingPermission,
                  subtitle:
                      context.l10n.ifEnabledAnymexWillAsk,
                  value: shouldAskForPermission,
                  onChanged: (e) {
                    setState(() {
                      shouldAskForPermission = e;
                      General.shouldAskForTrack.set(e);
                    });
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.check_circle_outline_rounded,
                  title: context.l10n.autoSwitchToComplete,
                  subtitle:
                      context.l10n.automaticallyMarkCompletedWhenFinished,
                  value: autoSwitchToComplete,
                  onChanged: (e) {
                    setState(() {
                      autoSwitchToComplete = e;
                      General.autoSwitchToComplete.set(e);
                    });
                  },
                ),
                AnymeXTile.toggle(
                  icon: Icons.star_rate_rounded,
                  title: context.l10n.rateAndCompletePopup,
                  subtitle: context.l10n.promptToRateAfterFinalEpisode,
                  value: promptToRateOnCompletion,
                  onChanged: (e) {
                    setState(() {
                      promptToRateOnCompletion = e;
                      General.promptToRateOnCompletion.set(e);
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
