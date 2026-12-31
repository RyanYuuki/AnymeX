import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_fullscreen_image_viewer.dart';
import 'package:anymex/screens/profile/widgets/hover_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/screens/settings/sub_settings/settings_anilist_api.dart';
import 'package:anymex/screens/settings/sub_settings/settings_services.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/screens/profile/widgets/closet_page.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/screens/profile/compatibility/compatibility_input_page.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/linked_accounts_badges.dart';
import 'package:cached_network_image/cached_network_image.dart';

String _profileUrlFor(ServicesType serviceType, Profile user) {
  final name =
      (user.userName?.isNotEmpty == true ? user.userName! : (user.name ?? ''));
  final encoded = Uri.encodeComponent(name);
  switch (serviceType) {
    case ServicesType.anilist:
      return 'https://anilist.co/user/$encoded';
    case ServicesType.mal:
      return 'https://myanimelist.net/profile/$encoded';
    case ServicesType.simkl:
      return 'https://simkl.com/${user.id ?? encoded}/';
    case ServicesType.trakt:
      return 'https://trakt.tv/users/$encoded';
    case ServicesType.kitsu:
      return 'https://kitsu.app/users/${user.userName ?? user.id ?? ''}';
    case ServicesType.mangabaka:
      return 'https://mangabaka.org/u/$encoded';
    case ServicesType.mangaupdates:
      return 'https://www.mangaupdates.com/member/${user.id ?? ''}';
    case ServicesType.extensions:
    case ServicesType.offline:
      return '';
  }
}

String _memberBadgeLabel(
  BuildContext context,
  ServicesType serviceType,
  Profile user,
) {
  final donatorTier = user.donatorTier ?? 0;
  final donatorBadge = user.donatorBadge;
  if (serviceType.isAL &&
      donatorTier > 0 &&
      donatorBadge != null &&
      donatorBadge.isNotEmpty) {
    return donatorBadge;
  }
  if (serviceType.isAL) return context.l10n.aniListMember;
  return '${serviceType.displayName} Member';
}

void _openServiceSettings(ServicesType serviceType) {
  if (serviceType == ServicesType.anilist) {
    navigate(() => const SettingsAnilistApi());
    return;
  }
  if (serviceType == ServicesType.extensions ||
      serviceType == ServicesType.offline) {
    return;
  }
  navigate(
    () => SettingsServices(
      initialTab: SettingsServices.tabIndexFor(serviceType),
    ),
  );
}

void showProfileOptionsSheet(BuildContext context, Profile user) {
  final handler = Get.find<ServiceHandler>();
  final serviceType = handler.serviceType.value;
  final profileUrl = _profileUrlFor(serviceType, user);
  final commentum = Get.isRegistered<CommentumService>()
      ? Get.find<CommentumService>()
      : null;
  final colors = context.colors;

  final options = <(String, IconData, VoidCallback)>[
    if (commentum != null)
      (
        context.l10n.decorationCloset,
        Icons.checkroom_rounded,
        () {
          Navigator.pop(context);
          ClosetPage.push(context);
        },
      ),
    if (profileUrl.isNotEmpty) ...[
      (
        serviceType.isAL
            ? context.l10n.viewOnAnilist
            : 'View on ${serviceType.displayName}',
        Icons.north_east_rounded,
        () {
          Navigator.pop(context);
          launchUrlString(profileUrl);
        },
      ),
      (
        context.l10n.shareProfile,
        Iconsax.export,
        () {
          Navigator.pop(context);
          Share.share(profileUrl);
        },
      ),
    ],
    (
      context.l10n.copyUserId,
      Iconsax.copy,
      () async {
        Navigator.pop(context);
        await Clipboard.setData(
          ClipboardData(text: user.id.toString()),
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: AnymeXText(context.l10n.userIdCopiedToClipboard),
              backgroundColor: colors.surfaceContainerHighest,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
    ),
    (
      serviceType.isAL
          ? context.l10n.anilistSettings
          : '${serviceType.displayName} Settings',
      Iconsax.setting_2,
      () {
        Navigator.pop(context);
        _openServiceSettings(serviceType);
      },
    ),
    if (serviceType.isAL)
      (
        context.l10n.checkCompatibility,
        Iconsax.heart4,
        () {
          Navigator.pop(context);
          navigate(() => const CompatibilityInputPage());
        },
      ),
    (
      context.l10n.communityLeaderboard,
      Icons.emoji_events_outlined,
      () {
        Navigator.pop(context);
        LeaderboardSheet.show(context);
      },
    ),
  ];

  AnymeXSheet(
    showDragHandle: true,
    headerIcon: CircleAvatar(
      radius: 22,
      backgroundColor:
          colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      child: Icon(Icons.more_horiz_rounded, color: colors.primary, size: 22),
    ),
    heroTitle: context.l10n.moreOptions,
    heroSubtitle: user.name ?? serviceType.displayName,
    customWidget: AnymeXTileBuilder<(String, IconData, VoidCallback)>(
      items: options,
      isSelection: false,
      showChevron: (_) => true,
      getTitle: (item) => item.$1,
      getIcon: (item) => item.$2,
      onItemPressed: (item) => item.$3(),
    ),
  ).show(context);
}

class DesktopProfileHeader extends StatelessWidget {
  final Profile user;
  final Animation<Alignment> bannerAnim;
  final AnimationController bannerController;
  final Color? avatarDominantColor;

  const DesktopProfileHeader({
    super.key,
    required this.user,
    required this.bannerAnim,
    required this.bannerController,
    this.avatarDominantColor,
  });

  @override
  Widget build(BuildContext context) {
    final commentum = Get.isRegistered<CommentumService>()
        ? Get.find<CommentumService>()
        : null;
    final equippedBanner = commentum?.currentUserBanner.value;
    final equippedDeco = commentum?.currentUserDecoration.value;
    final effectiveCover = (equippedBanner != null && equippedBanner.isNotEmpty)
        ? equippedBanner
        : user.cover;
    final hasBanner =
        effectiveCover != null && effectiveCover.trim().isNotEmpty;
    final imageUrl = hasBanner ? effectiveCover : (user.avatar ?? '');
    final name = user.name ?? 'Guest';

    final handler = Get.find<ServiceHandler>();
    final serviceType = handler.serviceType.value;
    final profileUrl = _profileUrlFor(serviceType, user);
    final donatorTier = serviceType.isAL ? (user.donatorTier ?? 0) : 0;
    final badgeText = _memberBadgeLabel(context, serviceType, user);

    final isDesktop = getResponsiveValue(
      context,
      mobileValue: false,
      desktopValue: true,
    );

    final double topPad = MediaQuery.paddingOf(context).top;
    final double desktopTopPad = Platform.isWindows ? 40.0 : 0.0;
    final double headerHeight = 330.0 + desktopTopPad;

    return SizedBox(
      height: headerHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: headerHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.zero,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageUrl.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => AnymeXFullscreenImageViewer(
                              imageUrl: imageUrl,
                              tag: 'profile_banner_$name',
                            ),
                          ),
                        );
                      },
                      child: const SizedBox.expand(),
                    ),
                  Obx(() {
                    final commentum = Get.isRegistered<CommentumService>()
                        ? Get.find<CommentumService>()
                        : null;
                    final effectUrl = commentum?.currentUserProfileEffect.value;
                    final renderEffect =
                        (commentum?.renderProfileEffects.value ?? true) &&
                            effectUrl != null &&
                            effectUrl.isNotEmpty;
                    if (!renderEffect) return const SizedBox.shrink();

                    return Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: 0.6,
                          child: CachedNetworkImage(
                            imageUrl: effectUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1140),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 40.0 : 20.0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (user.avatar?.isNotEmpty == true) {
                            Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute(
                                builder: (_) => AnymeXFullscreenImageViewer(
                                  imageUrl: user.avatar!,
                                  tag: 'profile_avatar_$name',
                                ),
                              ),
                            );
                          }
                        },
                        child: AnymeXDecoratedAvatar(
                          avatarUrl: user.avatar,
                          decorationUrl: equippedDeco,
                          size: 190,
                          decorationScale: 1.25,
                          borderRadius: BorderRadius.circular(12),
                          shape: BoxShape.rectangle,
                          heroTag: 'profile_avatar_$name',
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnymeXText(
                                name,
                                style: TextStyle(
                                  fontSize: 28,
                                  fontFamily: 'Linotte',
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: context.theme.colorScheme.onSurface,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black.withOpacity(0.7),
                                      blurRadius: 12,
                                      offset: const Offset(0, 2),
                                    ),
                                    Shadow(
                                      color: Colors.black.withOpacity(0.4),
                                      blurRadius: 24,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                              ),
                              Flexible(
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.4),
                                        borderRadius: BorderRadius.circular(
                                          20,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (donatorTier > 0) ...[
                                            const Icon(
                                              Icons.favorite,
                                              size: 12,
                                              color: Color(0xFFE85D75),
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          AnymeXText(
                                            badgeText,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: donatorTier > 0
                                                  ? const Color(0xFFE85D75)
                                                  : Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (user.tokenExpiry != null) ...[
                                      Builder(
                                        builder: (context) {
                                          final remaining = user.tokenExpiry!
                                              .difference(DateTime.now());
                                          final days = remaining.inDays;
                                          final hours =
                                              remaining.inHours.remainder(24);
                                          final minutes =
                                              remaining.inMinutes.remainder(60);
                                          final countdownText = days > 0
                                              ? context.l10n.reconnectInDHM(
                                                  days, hours, minutes)
                                              : hours > 0
                                                  ? context.l10n.reconnectInHM(
                                                      hours, minutes)
                                                  : context.l10n
                                                      .reconnectInM(minutes);
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withOpacity(
                                                0.4,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.access_time,
                                                  size: 12,
                                                  color: Colors.white70,
                                                ),
                                                const SizedBox(width: 4),
                                                AnymeXText(
                                                  countdownText,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                    if (user.createdAt != null) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(
                                            0.4,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.calendar_today_rounded,
                                              size: 12,
                                              color: Colors.white70,
                                            ),
                                            const SizedBox(width: 4),
                                            AnymeXText(
                                              context.l10n.joined(DateTime
                                                      .fromMillisecondsSinceEpoch(
                                                          user.createdAt! *
                                                              1000)
                                                  .year),
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    if (commentum != null)
                                      Obx(() {
                                        final linked = commentum
                                            .currentUserLinkedAccounts.value;
                                        if (linked.isEmpty) {
                                          return const SizedBox.shrink();
                                        }
                                        return LinkedAccountsBadges(
                                          linkedAccounts: linked,
                                          fontSize: 10,
                                        );
                                      }),
                                  ],
                                ),
                              ),
                            ],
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
  }
}

class MobileProfileHeaderSliver extends StatelessWidget {
  final String avatarUrl;
  final String? bannerUrl;
  final Profile user;
  final Animation<Alignment> bannerAnim;
  final AnimationController bannerController;

  const MobileProfileHeaderSliver({
    super.key,
    required this.avatarUrl,
    required this.bannerUrl,
    required this.user,
    required this.bannerAnim,
    required this.bannerController,
  });

  @override
  Widget build(BuildContext context) {
    final commentum = Get.isRegistered<CommentumService>()
        ? Get.find<CommentumService>()
        : null;
    final equippedBanner = commentum?.currentUserBanner.value;
    final effectiveBanner =
        (equippedBanner != null && equippedBanner.isNotEmpty)
            ? equippedBanner
            : bannerUrl;
    final hasBanner =
        effectiveBanner != null && effectiveBanner.trim().isNotEmpty;
    final imageUrl = hasBanner ? effectiveBanner : avatarUrl;
    final equippedDeco = commentum?.currentUserDecoration.value;
    final name = user.name ?? 'Guest';
    final handler = Get.find<ServiceHandler>();
    final serviceType = handler.serviceType.value;
    final profileUrl = _profileUrlFor(serviceType, user);
    final donatorTier = serviceType.isAL ? (user.donatorTier ?? 0) : 0;
    final badgeText = _memberBadgeLabel(context, serviceType, user);

    String? expiryText;
    final expiry = handler.profileData.value.tokenExpiry;
    if (expiry != null) {
      final diff = expiry.difference(DateTime.now());
      if (diff.isNegative) {
        expiryText = context.l10n.tokenExpired;
      } else {
        int minutes = diff.inMinutes;
        int hours = minutes ~/ 60;
        minutes %= 60;
        int days = hours ~/ 24;
        hours %= 24;

        final daysStr = days < 1 ? '' : '${days}d ';
        final hoursStr = hours < 1 ? '' : '${hours}h ';
        final minutesStr = minutes < 1 ? '' : '${minutes}m';

        expiryText = context.l10n
            .reconnectInDuration('$daysStr$hoursStr$minutesStr'.trim());
      }
    }

    final double desktopTopPad = Platform.isWindows ? 40.0 : 0.0;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bannerHeight =
        (screenHeight * 0.36).clamp(250.0, 390.0) + desktopTopPad;

    return SliverAppBar(
      expandedHeight: bannerHeight,
      toolbarHeight: kToolbarHeight + desktopTopPad,
      automaticallyImplyLeading: false,
      floating: false,
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => AnymeXFullscreenImageViewer(
                        imageUrl: imageUrl,
                        tag: 'profile_banner_$name',
                      ),
                    ),
                  );
                },
                child: const SizedBox.expand(),
              ),
            Obx(() {
              final effectUrl = commentum?.currentUserProfileEffect.value;
              final renderEffect =
                  (commentum?.renderProfileEffects.value ?? true) &&
                      effectUrl != null &&
                      effectUrl.isNotEmpty;
              if (!renderEffect) return const SizedBox.shrink();

              return Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.6,
                    child: CachedNetworkImage(
                      imageUrl: effectUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              );
            }),
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (avatarUrl.isNotEmpty) {
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(
                              builder: (_) => AnymeXFullscreenImageViewer(
                                imageUrl: avatarUrl,
                                tag: 'profile_avatar_$name',
                              ),
                            ),
                          );
                        }
                      },
                      child: AnymeXDecoratedAvatar(
                        avatarUrl: avatarUrl,
                        decorationUrl: equippedDeco,
                        size: 110,
                        decorationScale: 1.25,
                        borderRadius: BorderRadius.circular(14),
                        shape: BoxShape.rectangle,
                        heroTag: 'profile_avatar_$name',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnymeXText(
                              name,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 15,
                                fontFamily: 'Linotte',
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                shadows: [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 8,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.4),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (donatorTier > 0) ...[
                                      const Icon(
                                        Icons.favorite,
                                        size: 12,
                                        color: Color(0xFFE85D75),
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    AnymeXText(
                                      badgeText,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: donatorTier > 0
                                            ? const Color(0xFFE85D75)
                                            : Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (expiryText != null && expiryText.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.4),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.access_time,
                                        size: 12,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(width: 4),
                                      AnymeXText(
                                        expiryText,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (user.createdAt != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.4),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_rounded,
                                        size: 12,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(width: 4),
                                      AnymeXText(
                                        context.l10n.joined(
                                            DateTime.fromMillisecondsSinceEpoch(
                                                    user.createdAt! * 1000)
                                                .year),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (commentum != null)
                                Obx(() {
                                  final linked =
                                      commentum.currentUserLinkedAccounts.value;
                                  if (linked.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return LinkedAccountsBadges(
                                    linkedAccounts: linked,
                                    fontSize: 10,
                                  );
                                }),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
