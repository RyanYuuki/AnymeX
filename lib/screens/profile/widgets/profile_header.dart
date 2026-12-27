import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/sync/offline_sync_queue_service.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_fullscreen_image_viewer.dart';
import 'package:anymex/screens/profile/widgets/hover_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:iconsax/iconsax.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/screens/settings/sub_settings/settings_anilist_api.dart';
import 'package:anymex/screens/settings/sub_settings/settings_services.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/screens/profile/widgets/closet_page.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/screens/profile/compatibility/compatibility_input_page.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/linked_accounts_badges.dart';
import 'package:cached_network_image/cached_network_image.dart';

String _profileUrlFor(ServicesType serviceType, Profile user) {
  final name = (user.userName?.isNotEmpty == true ? user.userName! : (user.name ?? ''));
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

Widget _buildBottomSheetOption(
  BuildContext context, {
  required IconData icon,
  required String label,
  required VoidCallback onTap,
}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14.0, horizontal: 4.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: context.theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 14),
          AnymeXText(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontFamily: 'Linotte',
            ),
          ),
        ],
      ),
    ),
  );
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
                    final effectUrl =
                        commentum?.currentUserProfileEffect.value;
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
            top: topPad + desktopTopPad + 12,
            left: isDesktop ? 40.0 : 20.0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.4),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: Colors.white,
                ),
                onPressed: () => Navigator.of(context).pop(),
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
                                                  : context.l10n.reconnectInM(
                                                      minutes);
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
                                    const _OfflineSyncBadge(),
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
                                              context.l10n.joined(DateTime.fromMillisecondsSinceEpoch(user.createdAt! * 1000).year),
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
                      Padding(
                        padding: const EdgeInsets.only(bottom: 15.0),
                        child: Row(
                          children: [
                            if (Get.isRegistered<CommentumService>()) ...[
                              HoverActionButton(
                                icon: Icons.palette_outlined,
                                onTap: () =>
                                    ClosetPage.push(context),
                              ),
                              const SizedBox(width: 10),
                            ],
                            HoverActionButton(
                              icon: Icons.emoji_events_outlined,
                              onTap: () => LeaderboardSheet.show(context),
                            ),
                            const SizedBox(width: 10),
                            if (profileUrl.isNotEmpty) ...[
                              HoverActionButton(
                                icon: Icons.north_east_rounded,
                                onTap: () => launchUrlString(profileUrl),
                              ),
                              const SizedBox(width: 10),
                            ],
                            HoverActionButton(
                              icon: Icons.more_horiz,
                              onTap: () {
                                showModalBottomSheet(
                                  context: context,
                                  backgroundColor: context
                                      .theme.colorScheme.surfaceContainer,
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(20),
                                    ),
                                  ),
                                  builder: (ctx) => SafeArea(
                                    child: Padding(
                                      padding: const EdgeInsets.all(20.0),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Center(
                                            child: Container(
                                              width: 40,
                                              height: 4,
                                              decoration: BoxDecoration(
                                                color: context.theme.colorScheme
                                                    .onSurfaceVariant
                                                    .withOpacity(0.3),
                                                borderRadius:
                                                    BorderRadius.circular(2),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          AnymeXText(
                                            context.l10n.moreOptions,
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontFamily: 'Linotte',
                                              fontWeight: FontWeight.bold,
                                              color: context
                                                  .theme.colorScheme.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          if (profileUrl.isNotEmpty) ...[
                                            _buildBottomSheetOption(
                                              ctx,
                                              icon: Icons.north_east_rounded,
                                              label: serviceType.isAL
                                                  ? context.l10n.viewOnAnilist
                                                  : 'View on ${serviceType.displayName}',
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                launchUrlString(profileUrl);
                                              },
                                            ),
                                            _buildBottomSheetOption(
                                              ctx,
                                              icon: Iconsax.export,
                                              label: context.l10n.shareProfile,
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                Share.share(profileUrl);
                                              },
                                            ),
                                          ],
                                          _buildBottomSheetOption(
                                            ctx,
                                            icon: Iconsax.copy,
                                            label: context.l10n.copyUserId,
                                            onTap: () async {
                                              Navigator.pop(ctx);
                                              await Clipboard.setData(
                                                ClipboardData(
                                                  text: user.id.toString(),
                                                ),
                                              );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: AnymeXText(
                                                      context.l10n.userIdCopiedToClipboard,
                                                    ),
                                                    backgroundColor: context
                                                        .theme
                                                        .colorScheme
                                                        .surfaceContainerHighest,
                                                    behavior: SnackBarBehavior
                                                        .floating,
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                          _buildBottomSheetOption(
                                            ctx,
                                            icon: Iconsax.setting_2,
                                            label: serviceType.isAL
                                                ? context.l10n.anilistSettings
                                                : '${serviceType.displayName} Settings',
                                            onTap: () {
                                              Navigator.pop(ctx);
                                              _openServiceSettings(serviceType);
                                            },
                                          ),
                                          if (serviceType.isAL)
                                            _buildBottomSheetOption(
                                              ctx,
                                              icon: Iconsax.heart4,
                                              label: context.l10n.checkCompatibility,
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                navigate(() =>
                                                    const CompatibilityInputPage());
                                              },
                                            ),
                                          _buildBottomSheetOption(
                                            ctx,
                                            icon: Icons.emoji_events_outlined,
                                            label: context.l10n.communityLeaderboard,
                                            onTap: () {
                                              Navigator.pop(ctx);
                                              LeaderboardSheet.show(context);
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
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
      floating: false,
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      leading: Container(
        margin: EdgeInsets.only(
          top: 8 + desktopTopPad,
          bottom: 8,
          left: 8,
          right: 8,
        ),
        decoration: BoxDecoration(
          color: context.theme.colorScheme.surface.withOpacity(0.5),
          shape: BoxShape.circle,
        ),
        child: IconButton(
          icon: const Icon(IconlyLight.arrowLeft),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      actions: [
        const Center(
          child: Padding(
            padding: EdgeInsets.only(right: 4),
            child: _OfflineSyncBadge(compact: true),
          ),
        ),
        if (commentum != null)
          Container(
            margin: EdgeInsets.only(
              top: 8 + desktopTopPad,
              bottom: 8,
              left: 4,
              right: 8,
            ),
            decoration: BoxDecoration(
              color: context.theme.colorScheme.surface.withOpacity(0.5),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.palette_outlined),
              tooltip: context.l10n.decorationCloset,
              onPressed: () => ClosetPage.push(context),
            ),
          ),
        Container(
          margin: EdgeInsets.only(
            top: 8 + desktopTopPad,
            bottom: 8,
            left: 4,
            right: 8,
          ),
          decoration: BoxDecoration(
            color: context.theme.colorScheme.surface.withOpacity(0.5),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.emoji_events_outlined),
            tooltip: context.l10n.leaderboard,
            onPressed: () => LeaderboardSheet.show(context),
          ),
        ),
        Container(
          margin: EdgeInsets.only(
            top: 8 + desktopTopPad,
            bottom: 8,
            left: 4,
            right: 8,
          ),
          decoration: BoxDecoration(
            color: context.theme.colorScheme.surface.withOpacity(0.5),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                backgroundColor: context.theme.colorScheme.surfaceContainer,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                builder: (ctx) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: context.theme.colorScheme.onSurfaceVariant
                                  .withOpacity(0.3),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        AnymeXText(
                          context.l10n.moreOptions,
                          style: TextStyle(
                            fontSize: 18,
                            fontFamily: 'Linotte',
                            fontWeight: FontWeight.bold,
                            color: context.theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (commentum != null)
                          _buildBottomSheetOption(
                            ctx,
                            icon: Icons.checkroom_rounded,
                            label: context.l10n.decorationCloset,
                            onTap: () {
                              Navigator.pop(ctx);
                              ClosetPage.push(context);
                            },
                          ),
                        if (profileUrl.isNotEmpty) ...[
                          _buildBottomSheetOption(
                            ctx,
                            icon: Icons.north_east_rounded,
                            label: serviceType.isAL
                                ? context.l10n.viewOnAnilist
                                : 'View on ${serviceType.displayName}',
                            onTap: () {
                              Navigator.pop(ctx);
                              launchUrlString(profileUrl);
                            },
                          ),
                          _buildBottomSheetOption(
                            ctx,
                            icon: Iconsax.export,
                            label: context.l10n.shareProfile,
                            onTap: () {
                              Navigator.pop(ctx);
                              Share.share(profileUrl);
                            },
                          ),
                        ],
                        _buildBottomSheetOption(
                          ctx,
                          icon: Iconsax.copy,
                          label: context.l10n.copyUserId,
                          onTap: () async {
                            Navigator.pop(ctx);
                            await Clipboard.setData(
                              ClipboardData(text: user.id.toString()),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: AnymeXText(
                                    context.l10n.userIdCopiedToClipboard,
                                  ),
                                  backgroundColor: context.theme.colorScheme
                                      .surfaceContainerHighest,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                        ),
                        _buildBottomSheetOption(
                          ctx,
                          icon: Iconsax.setting_2,
                          label: serviceType.isAL
                              ? context.l10n.anilistSettings
                              : '${serviceType.displayName} Settings',
                          onTap: () {
                            Navigator.pop(ctx);
                            _openServiceSettings(serviceType);
                          },
                        ),
                        if (serviceType.isAL)
                          _buildBottomSheetOption(
                            ctx,
                            icon: Iconsax.heart4,
                            label: context.l10n.checkCompatibility,
                            onTap: () {
                              Navigator.pop(ctx);
                              navigate(() => const CompatibilityInputPage());
                            },
                          ),
                        _buildBottomSheetOption(
                          ctx,
                          icon: Icons.emoji_events_outlined,
                          label: context.l10n.communityLeaderboard,
                          onTap: () {
                            Navigator.pop(ctx);
                            LeaderboardSheet.show(context);
                          },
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
                                        context.l10n.joined(DateTime.fromMillisecondsSinceEpoch(user.createdAt! * 1000).year),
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

class _OfflineSyncBadge extends StatelessWidget {
  final bool compact;

  const _OfflineSyncBadge({this.compact = false});

  @override
  Widget build(BuildContext context) {
    final queue = OfflineSyncQueueService.to;
    return Obx(() {
      final pending = queue.entries.length;
      if (pending == 0) return const SizedBox.shrink();
      final syncing = queue.isSyncing.value;
      final conflicts =
          queue.entries.where((e) => e.conflictNote != null).length;

      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: conflicts > 0
              ? Colors.amber.withValues(alpha: 0.25)
              : Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: conflicts > 0
                ? Colors.amberAccent.withValues(alpha: 0.6)
                : Colors.white24,
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (syncing)
              const SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: Colors.white,
                ),
              )
            else
              Icon(
                conflicts > 0
                    ? Icons.sync_problem_rounded
                    : Icons.cloud_upload_outlined,
                size: 12,
                color: conflicts > 0 ? Colors.amberAccent : Colors.white70,
              ),
            const SizedBox(width: 5),
            AnymeXText(
              '$pending pending sync',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            if (!syncing) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: () => queue.syncNow(),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Sync Now',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}
