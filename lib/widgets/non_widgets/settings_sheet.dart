import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/screens/extensions/ExtensionScreen.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/screens/library/local/local_library_page.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/screens/notifications/notification_screen.dart';
import 'package:anymex/screens/notifications/notification_controller.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/settings/settings.dart';
import 'package:anymex/screens/settings/sub_settings/settings_extensions.dart';
import 'package:anymex/screens/settings/sub_settings/settings_services.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/screens/watchium/watchium_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:iconsax/iconsax.dart';

class SettingsSheet extends StatelessWidget {
  SettingsSheet({super.key});

  final serviceHandler = Get.find<ServiceHandler>();

  static void show(BuildContext context) {
    AnymeXSheet(
      showDragHandle: true,
      customWidget: SettingsSheet(),
    ).show(context);
  }

  void showServiceSelector(BuildContext context) {
    final colors = context.colors;

    final services = [
      {
        'type': ServicesType.anilist,
        'desc': 'Track anime & manga'
      },
      {
        'type': ServicesType.mal,
        'desc': 'The largest database of anime & manga'
      },
      {
        'type': ServicesType.simkl,
        'desc': 'Track movies, series & anime'
      },
      {
        'type': ServicesType.trakt,
        'desc': 'Track movies & TV shows'
      },
      {
        'type': ServicesType.mangabaka,
        'desc': 'Track manga, manhwa, manhua & novels'
      },
      {
        'type': ServicesType.mangaupdates,
        'desc': 'Track manga, manhwa, manhua & novels'
      },
      {
        'type': ServicesType.kitsu,
        'desc': 'Track anime, manga & novels'
      },
      {
        'type': ServicesType.extensions,
        'desc': 'Third-party community plugins'
      },
      {
        'type': ServicesType.offline,
        'desc': context.l10n.offlineMode,
      },
    ];

    AnymeXSheet(
      showDragHandle: true,
      headerIcon: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            HugeIcons.strokeRoundedAiSetting,
            size: 20,
            color: colors.primary,
          ),
        ),
      ),
      heroTitle: context.l10n.contentSource,
      heroSubtitle: context.l10n.selectPreferredTrackingAndMediaProvider,
      customWidget: Column(
        mainAxisSize: MainAxisSize.min,
        children: services.asMap().entries.map((entry) {
          final index = entry.key;
          final service = entry.value;
          final isSelected =
              serviceHandler.serviceType.value == service['type'];

          final isFirst = index == 0;
          final isLast = index == services.length - 1;
          final radius = isSelected
              ? BorderRadius.circular(28)
              : BorderRadius.vertical(
                  top: Radius.circular(isFirst ? 18 : 4),
                  bottom: Radius.circular(isLast ? 18 : 4),
                );
          final type = service['type'] as ServicesType;
          final iconAsset = type.iconAsset;
          final fgColor = isSelected
              ? colors.onPrimaryContainer
              : colors.onSurface;
          return Padding(
            padding: EdgeInsets.only(
              top: isSelected && !isFirst ? 4 : 0,
              bottom: isLast ? 0 : (isSelected ? 6 : 2),
            ),
            child: AnymeXTile(
              style: TileStyle.modern,
              borderRadius: radius,
              backgroundColor: isSelected
                  ? colors.primaryContainer
                  : colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
              leading: iconAsset != null
                  ? Image.asset(
                      iconAsset,
                      width: 22,
                      height: 22,
                      color: type.tintIcon ? fgColor : null,
                    )
                  : Icon(
                      type == ServicesType.offline
                          ? Icons.folder_copy_outlined
                          : Icons.extension_rounded,
                      size: 22,
                      color: fgColor,
                    ),
              title: type == ServicesType.offline
                  ? context.l10n.media
                  : type.displayName,
              subtitle: service['desc'] as String,
              titleStyle: TextStyle(color: fgColor),
              subtitleStyle: TextStyle(
                color: fgColor.opaque(0.75, iReallyMeanIt: true),
              ),
              showChevron: false,
              trailing: IconButton(
                icon: Icon(
                  Icons.settings_outlined,
                  size: 20,
                  color: fgColor.opaque(0.85, iReallyMeanIt: true),
                ),
                tooltip: context.l10n.serviceSettings,
                onPressed: () {
                  Get.back();
                  switch (type) {
                    case ServicesType.anilist:
                      navigate(() => const SettingsServices(initialTab: 1));
                    case ServicesType.mal:
                      navigate(() => const SettingsServices(initialTab: 2));
                    case ServicesType.simkl:
                      navigate(() => const SettingsServices(initialTab: 3));
                    case ServicesType.trakt:
                      navigate(() => const SettingsServices(initialTab: 4));
                    case ServicesType.mangabaka:
                      navigate(() => const SettingsServices(initialTab: 5));
                    case ServicesType.mangaupdates:
                      navigate(() => const SettingsServices(initialTab: 6));
                    case ServicesType.kitsu:
                      navigate(() => const SettingsServices(initialTab: 7));
                    case ServicesType.extensions:
                      navigate(() => const SettingsExtensions());
                    case ServicesType.offline:
                      navigate(() => const LocalLibraryPage());
                  }
                },
              ),
              onTap: () {
                serviceHandler.changeService(
                  service['type'] as ServicesType,
                );
                Get.back();
              },
            ),
          );
        }).toList(),
      ),
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeroHeader(context),
        const SizedBox(height: 14),
        _buildQuickActionButtons(context),
        const SizedBox(height: 14),
        _buildTileGroup(context),
      ],
    );
  }

  Widget _buildHeroHeader(BuildContext context) {
    final colors = context.colors;
    final currentService = serviceHandler.serviceType.value;
    final isLoggedIn = serviceHandler.isLoggedIn.value;
    final userName = serviceHandler.profileData.value.name ?? 'Guest';
    final avatar = serviceHandler.profileData.value.avatar;
    final canAuth = currentService != ServicesType.extensions &&
        currentService != ServicesType.offline;
    final canOpenProfile =
        isLoggedIn && currentService == ServicesType.anilist;

    return Material(
      color: colors.surfaceContainer.opaque(0.55, iReallyMeanIt: true),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colors.outlineVariant.opaque(0.22, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canOpenProfile
            ? () {
                Get.back();
                navigate(() => const ProfilePage());
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isLoggedIn
                        ? colors.primary.opaque(0.65, iReallyMeanIt: true)
                        : colors.outlineVariant.opaque(0.3, iReallyMeanIt: true),
                    width: 1.8,
                  ),
                ),
                child: ClipOval(
                  child: isLoggedIn && avatar != null && avatar.isNotEmpty
                      ? AnymeXImage(
                          fit: BoxFit.cover,
                          width: 40,
                          height: 40,
                          radius: 0,
                          imageUrl: avatar,
                        )
                      : ColoredBox(
                          color: colors.surfaceContainerHighest
                              .opaque(0.7, iReallyMeanIt: true),
                          child: Center(
                            child: Icon(
                              Icons.person_rounded,
                              color: colors.onSurfaceVariant,
                              size: 22,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnymeXText(
                      userName,
                      size: 16,
                      variant: TextVariant.bold,
                      color: colors.onSurface,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (canOpenProfile) ...[
                      const SizedBox(height: 1),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnymeXText(
                            context.l10n.viewProfile,
                            size: 11.5,
                            variant: TextVariant.regular,
                            color: colors.onSurfaceVariant,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Obx(() {
                int unread = 0;
                if (Get.isRegistered<AnilistAuth>()) {
                  unread += Get.find<AnilistAuth>().unreadAnilistCount.value;
                }
                if (Get.isRegistered<CommentumService>()) {
                  unread += Get.find<CommentumService>()
                      .unreadNotificationCount
                      .value;
                }
                final notifRadius = canAuth
                    ? const BorderRadius.horizontal(
                        left: Radius.circular(16),
                        right: Radius.circular(6),
                      )
                    : BorderRadius.circular(16);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Material(
                      color: colors.surfaceContainerHighest
                          .opaque(0.7, iReallyMeanIt: true),
                      borderRadius: notifRadius,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(context);
                          if (!Get.isRegistered<NotificationController>()) {
                            Get.put(NotificationController());
                          } else {
                            final controller =
                                Get.find<NotificationController>();
                            if (controller.anilistNotifications.isEmpty) {
                              controller.loadAnilistNotifications();
                            }
                          }
                          Get.to(() => const NotificationScreen());
                        },
                        borderRadius: notifRadius,
                        child: SizedBox(
                          width: 38,
                          height: 38,
                          child: Icon(
                            Iconsax.notification,
                            size: 17,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                    if (unread > 0)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: colors.error,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            constraints:
                                const BoxConstraints(minWidth: 16, minHeight: 16),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: TextStyle(
                                color: colors.onError,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                height: 1.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              if (canAuth) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message:
                      isLoggedIn ? context.l10n.logoutAction : context.l10n.login,
                  child: Material(
                    color: isLoggedIn
                        ? colors.tertiaryContainer
                        : colors.primaryContainer,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(6),
                      right: Radius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        if (isLoggedIn) {
                          serviceHandler.logout();
                        } else {
                          await serviceHandler.login(context);
                        }
                        Get.back();
                      },
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(6),
                        right: Radius.circular(16),
                      ),
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(
                          isLoggedIn
                              ? Icons.logout_rounded
                              : Icons.login_rounded,
                          size: 17,
                          color: isLoggedIn
                              ? colors.onTertiaryContainer
                              : colors.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        ),
        ),
      ),
    );
  }

  Widget _buildQuickActionButtons(BuildContext context) {
    final colors = context.colors;
    final currentService = serviceHandler.serviceType.value;
    final showExtensions = (Platform.isAndroid || Platform.isIOS) ||
        (kDebugMode &&
            (Platform.isWindows || Platform.isMacOS || Platform.isLinux));
    final extensionCount =
        Get.find<SourceController>().extensionUpdatesCount.value;

    final buttons = <({
      String label,
      Widget icon,
      VoidCallback onTap,
      bool isPrimary,
      int badgeCount,
    })>[
      (
        label: currentService == ServicesType.offline
            ? context.l10n.media
            : currentService.displayName,
        icon: currentService.iconAsset != null
            ? Image.asset(
                currentService.iconAsset!,
                width: 20,
                height: 20,
                color: currentService.tintIcon
                    ? colors.onPrimaryContainer
                    : null,
              )
            : Icon(
                currentService == ServicesType.offline
                    ? Icons.folder_copy_outlined
                    : HugeIcons.strokeRoundedAiSetting,
                size: 20,
                color: colors.onPrimaryContainer,
              ),
        onTap: () {
          Get.back();
          showServiceSelector(context);
        },
        isPrimary: true,
        badgeCount: 0,
      ),
      if (showExtensions)
        (
          label: context.l10n.navExtensions,
          icon: Icon(
            Icons.extension_rounded,
            size: 20,
            color: colors.primary,
          ),
          onTap: () {
            Get.back();
            navigate(() => const ExtensionScreen());
          },
          isPrimary: false,
          badgeCount: extensionCount,
        ),
      (
        label: context.l10n.labelDownloads,
        icon: Icon(
          HugeIcons.strokeRoundedDownload04,
          size: 20,
          color: colors.primary,
        ),
        onTap: () {
          Get.back();
          navigate(() => const DownloadScreen());
        },
        isPrimary: false,
        badgeCount: 0,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Builder(
              builder: (context) {
                final btn = buttons[i];
                final isFirst = i == 0;
                final isLast = i == buttons.length - 1;
                final radius = BorderRadius.horizontal(
                  left: Radius.circular(isFirst ? 20 : 6),
                  right: Radius.circular(isLast ? 20 : 6),
                );
                final bgColor = btn.isPrimary
                    ? colors.primaryContainer
                    : colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true);
                final fgColor = btn.isPrimary
                    ? colors.onPrimaryContainer
                    : colors.onSurface;

                return Material(
                  color: bgColor,
                  borderRadius: radius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: btn.onTap,
                    borderRadius: radius,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 14,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              btn.icon,
                              if (btn.badgeCount > 0)
                                Positioned(
                                  right: -6,
                                  top: -4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.error,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: AnymeXText(
                                      '${btn.badgeCount}',
                                      size: 9,
                                      variant: TextVariant.bold,
                                      color: colors.onError,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          AnymeXText(
                            btn.label,
                            size: 12,
                            variant: TextVariant.semiBold,
                            color: fgColor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTileGroup(BuildContext context) {
    return AnymeXSectionBuilder(
      margin: EdgeInsets.zero,
      children: [
        AnymeXTile(
          icon: Iconsax.document_download,
          title: context.l10n.localMedia,
          subtitle: context.l10n.watchVideoFilesFromDeviceStorage,
          onTap: () {
            Get.back();
            navigate(() => const LocalLibraryPage());
          },
        ),
        AnymeXTile(
          icon: Icons.people_rounded,
          title: context.l10n.watchTogether,
          subtitle: context.l10n.syncWatchPartyWithFriends,
          onTap: () {
            Get.back();
            navigate(() => const WatchiumPage());
          },
        ),
        Obx(() => AnymeXTile.toggle(
              icon: settingsController.isIncognito.value
                  ? Iconsax.eye_slash
                  : Iconsax.eye,
              title: context.l10n.incognitoMode,
              subtitle: context.l10n.pauseWatchHistoryAndSync,
              value: settingsController.isIncognito.value,
              onChanged: (_) {
                settingsController.toggleIncognito();
                snackBar(
                  settingsController.isIncognito.value
                      ? context.l10n.incognitoEnabled2
                      : context.l10n.incognitoDisabled2,
                );
              },
            )),
        AnymeXTile(
          icon: Iconsax.setting,
          title: context.l10n.labelSettings,
          subtitle: context.l10n.appearancePlayerNetwork,
          onTap: () {
            Get.back();
            navigate(() => const SettingsPage());
          },
        ),
      ],
    );
  }
}
