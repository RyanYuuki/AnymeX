import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/database/comments/model/commentum_role.dart';
import 'package:anymex/database/comments/model/user_points.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comments_controller.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/discord_badge_widget.dart';
import 'package:anymex/widgets/anymex_widgets/linked_accounts_badges.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:anymex/utils/theme_extensions.dart';

/// Modern, premium server-data profile card shown when tapping a username/avatar in comments.
///
/// Features:
/// - Full-width hero banner header with gradient fade and smooth profile effects
/// - Depth-elevated avatar overlapping the banner
/// - Nameplate pill or bold typography with Discord & linked accounts badges
/// - Glassmorphic pills for points, rank, role, and active streak
/// - Theme-reactive activity stats grid with crisp tinted icons
/// - Private moderation records (visible only to user & moderators)
/// - Themed primary action button linking to full profile
class UserCommentsSheet {
  static void show(
    BuildContext context, {
    required Comment comment,
    required CommentSectionController controller,
  }) {
    AnymeXSheet.custom(
      _UserCommentsSheetContent(
        comment: comment,
        controller: controller,
      ),
      context,
    );
  }
}

class _UserCommentsSheetContent extends StatefulWidget {
  final Comment comment;
  final CommentSectionController controller;

  const _UserCommentsSheetContent({
    required this.comment,
    required this.controller,
  });

  @override
  State<_UserCommentsSheetContent> createState() =>
      _UserCommentsSheetContentState();
}

class _UserCommentsSheetContentState extends State<_UserCommentsSheetContent> {
  late final Future<List<dynamic>> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = Future.wait([
      widget.controller.fetchUserPoints(widget.comment.userId),
      Get.isRegistered<CommentumService>()
          ? Get.find<CommentumService>()
              .fetchUserProfile(widget.comment.userId)
          : Future.value(null),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colors;
    final currentUserId =
        Get.find<ServiceHandler>().profileData.value.id?.toString();
    final isSelf = widget.comment.userId == currentUserId;
    final canViewPrivate = isSelf || widget.controller.canModerate();

    return AnymeXContainer(
      height: MediaQuery.of(context).size.height * 0.82,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      color: colorScheme.surface,
      border: Border.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.2),
        width: 1,
      ),
      child: FutureBuilder<List<dynamic>>(
        future: _dataFuture,
        builder: (context, snapshot) {
          final isLoading =
              snapshot.connectionState == ConnectionState.waiting;
          final points = (!isLoading && snapshot.hasData)
              ? snapshot.data![0] as UserPoints?
              : null;
          final profile = (!isLoading && snapshot.hasData)
              ? snapshot.data![1] as Map<String, dynamic>?
              : null;

          return Column(
            children: [
              // 1. Hero Banner + Avatar Header
              _buildHeroHeader(
                context,
                colorScheme: colorScheme,
                comment: widget.comment,
                profile: profile,
              ),

              // 2. Scrollable Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    children: [
                      // Username, Badges & Nameplate
                      _buildNameSection(
                        context,
                        colorScheme: colorScheme,
                        comment: widget.comment,
                        profile: profile,
                      ),
                      const SizedBox(height: 12),

                      // Points, Rank, Role & Streak Pills
                      if (isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: ExpressiveLoadingIndicator(),
                          ),
                        )
                      else if (points != null)
                        _buildPillsWrap(
                          context,
                          colorScheme: colorScheme,
                          points: points,
                        )
                      else
                        Center(
                          child: AnymeXText(
                            context.l10n.statsUnavailable,
                            size: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 18),

                      // Activity & Public Stats Grid
                      if (!isLoading && points != null) ...[
                        _buildSectionHeader(
                          icon: Icons.bar_chart_rounded,
                          title: context.l10n.activityStats,
                          colorScheme: colorScheme,
                        ),
                        const SizedBox(height: 10),
                        _buildStatsGrid(
                          context,
                          colorScheme: colorScheme,
                          points: points,
                          profile: profile,
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Points Breakdown
                      if (!isLoading &&
                          points != null &&
                          _breakdownChips(context, points).isNotEmpty) ...[
                        _buildSectionHeader(
                          icon: Icons.pie_chart_outline_rounded,
                          title: context.l10n.pointsBreakdown,
                          colorScheme: colorScheme,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: _breakdownChips(context, points),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Moderation Record (Self + Mods Only)
                      if (!isLoading &&
                          canViewPrivate &&
                          _hasPrivateInfo(points, profile)) ...[
                        _buildSectionHeader(
                          icon: Icons.shield_outlined,
                          title: isSelf
                              ? context.l10n.yourModerationRecord
                              : context.l10n.moderationRecord,
                          colorScheme: colorScheme,
                          iconColor: colorScheme.error,
                        ),
                        const SizedBox(height: 8),
                        AnymeXContainer(
                          radius: 16,
                          color: colorScheme.errorContainer.withValues(alpha: 0.08),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.25),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Column(
                            children: _privateRows(context, points, profile),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      const SizedBox(height: 8),

                      // Full Profile Button
                      AnymeXButton(
                        width: double.infinity,
                        height: 48,
                        borderRadius: BorderRadius.circular(14),
                        backgroundColor: colorScheme.primary,
                        onTap: () {
                          Navigator.pop(context);
                          final parsedId = int.tryParse(widget.comment.userId);
                          if (isSelf) {
                            navigate(() => const ProfilePage());
                          } else if (parsedId != null && parsedId > 0) {
                            navigate(
                                () => UserProfilePage(userId: parsedId));
                          }
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.person_outline_rounded,
                                size: 18, color: colorScheme.onPrimary),
                            const SizedBox(width: 8),
                            AnymeXText(
                              context.l10n.viewFullProfile,
                              variant: TextVariant.bold,
                              size: 14,
                              color: colorScheme.onPrimary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Hero Header with Banner, Scrim, Handle, and Depth-Elevated Avatar
  // ---------------------------------------------------------------------------
  static Widget _buildHeroHeader(
    BuildContext context, {
    required ColorScheme colorScheme,
    required Comment comment,
    required Map<String, dynamic>? profile,
  }) {
    final banner = _bannerUrl(profile);
    final effect = _effectUrl(profile);
    final renderEffects = Get.isRegistered<CommentumService>() &&
        Get.find<CommentumService>().renderProfileEffects.value;

    return SizedBox(
      height: 155,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Banner Image or Themed Gradient Scrim
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 115,
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (banner != null)
                    AnymeXImage(
                      imageUrl: banner,
                      fit: BoxFit.cover,
                      radius: 0,
                    )
                  else
                    _buildDefaultBanner(colorScheme),

                  // Smooth dark gradient overlay for text and depth contrast
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.transparent,
                            colorScheme.surface.withValues(alpha: 0.7),
                            colorScheme.surface,
                          ],
                          stops: const [0.0, 0.3, 0.75, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Profile Effect Overlay
                  if (renderEffects && effect != null && effect.isNotEmpty)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: 0.65,
                          child: AnymeXImage(
                            imageUrl: effect,
                            fit: BoxFit.cover,
                            radius: 0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Floating Drag Handle
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: AnymeXContainer(
                width: 38,
                height: 4.5,
                radius: 3,
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
          ),

          // Depth-Elevated Avatar Overlapping the Banner
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Center(
              child: AnymeXContainer(
                padding: const EdgeInsets.all(3.5),
                shape: BoxShape.circle,
                color: colorScheme.surface,
                shadow: BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
                child: AnymeXDecoratedAvatar(
                  avatarUrl: comment.avatarUrl,
                  decorationUrl: comment.avatarDecoration,
                  size: 78,
                  decorationScale: 1.25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildDefaultBanner(ColorScheme colorScheme) {
    return AnymeXContainer(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primary.withValues(alpha: 0.3),
            colorScheme.secondary.withValues(alpha: 0.2),
            colorScheme.surfaceContainerHigh,
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Name, Badges & Nameplate Section
  // ---------------------------------------------------------------------------
  static Widget _buildNameSection(
    BuildContext context, {
    required ColorScheme colorScheme,
    required Comment comment,
    required Map<String, dynamic>? profile,
  }) {
    final rawNameplate = comment.nameplateTheme ?? _nameplateUrl(profile);
    final commentum = Get.isRegistered<CommentumService>()
        ? Get.find<CommentumService>()
        : null;
    final hasNameplate = (commentum?.renderNameplates.value ?? true) &&
        rawNameplate != null &&
        rawNameplate.trim().isNotEmpty;

    final nameRow = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: AnymeXText(
            comment.username,
            variant: TextVariant.bold,
            size: hasNameplate ? 16 : 19,
            color: hasNameplate ? Colors.white : colorScheme.onSurface,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ),
        if (comment.badges != null && comment.badges!.isNotEmpty) ...[
          const SizedBox(width: 8),
          DiscordBadgesRow(badges: comment.badges, size: 17.0),
        ],
        if (comment.linkedAccounts?.isNotEmpty == true) ...[
          const SizedBox(width: 8),
          LinkedAccountsBadges(
            linkedAccounts: comment.linkedAccounts,
            fontSize: 9.0,
          ),
        ],
      ],
    );

    if (hasNameplate) {
      final resolvedUrl = _resolveNameplateUrl(rawNameplate.trim());
      return Center(
        child: AnymeXContainer(
          radius: 12,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 1,
            ),
            image: DecorationImage(
              image: CachedNetworkImageProvider(resolvedUrl),
              fit: BoxFit.cover,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: AnymeXContainer(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            color: Colors.black.withValues(alpha: 0.38),
            child: nameRow,
          ),
        ),
      );
    }

    return Center(child: nameRow);
  }

  // ---------------------------------------------------------------------------
  // Points, Rank, Role & Streak Pills Wrap
  // ---------------------------------------------------------------------------
  static Widget _buildPillsWrap(
    BuildContext context, {
    required ColorScheme colorScheme,
    required UserPoints points,
  }) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _chip(
          context,
          '${points.displayPoints} pts',
          colorScheme.primary,
          icon: Icons.stars_rounded,
        ),
        if (points.rank != null && points.rank! > 0)
          _chip(
            context,
            '#${points.rank}',
            const Color(0xFFFFD700),
            icon: Icons.leaderboard_rounded,
          ),
        if (points.role.hasModRole)
          _chip(
            context,
            points.role!.replaceAll('_', ' ').toUpperCase(),
            _roleColor(points.role!),
            icon: Icons.verified_user_rounded,
          ),
        if (points.currentStreak > 0)
          _chip(
            context,
            context.l10n.daysStreakShort('${points.currentStreak}'),
            Colors.orange,
            icon: Icons.local_fire_department_rounded,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Public Activity Stats Grid
  // ---------------------------------------------------------------------------
  static Widget _buildStatsGrid(
    BuildContext context, {
    required ColorScheme colorScheme,
    required UserPoints points,
    required Map<String, dynamic>? profile,
  }) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.98,
      children: [
        _statTile(
          context,
          Icons.chat_bubble_outline_rounded,
          '${points.stats.totalComments}',
          'Comments',
          colorScheme.primary,
        ),
        _statTile(
          context,
          Icons.reply_rounded,
          '${points.stats.totalReplies}',
          context.l10n.repliesLabel,
          colorScheme.secondary,
        ),
        _statTile(
          context,
          Icons.thumb_up_alt_outlined,
          '${points.stats.totalUpvotesReceived}',
          context.l10n.upvotesLabel,
          Colors.green,
        ),
        _statTile(
          context,
          Icons.how_to_vote_outlined,
          '${points.stats.totalVotesCast}',
          context.l10n.votesCastLabel,
          Colors.amber.shade700,
        ),
        _statTile(
          context,
          Icons.local_fire_department_outlined,
          '${points.longestStreak}d',
          context.l10n.bestStreakLabel,
          Colors.orange,
        ),
        _memberSinceTile(context, profile),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Section Header Helper
  // ---------------------------------------------------------------------------
  static Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required ColorScheme colorScheme,
    Color? iconColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: iconColor ?? colorScheme.primary),
        const SizedBox(width: 8),
        AnymeXText(
          title,
          size: 13,
          variant: TextVariant.bold,
          color: colorScheme.onSurface,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Modern Themed Pill Chip
  // ---------------------------------------------------------------------------
  static Widget _chip(
    BuildContext context,
    String label,
    Color color, {
    IconData? icon,
  }) {
    return AnymeXContainer(
      radius: 20,
      color: color.withValues(alpha: 0.12),
      border: Border.all(color: color.withValues(alpha: 0.35)),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          AnymeXText(
            label,
            size: 11.5,
            variant: TextVariant.bold,
            color: color,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Themed Stat Tile
  // ---------------------------------------------------------------------------
  static Widget _statTile(
    BuildContext context,
    IconData icon,
    String value,
    String label,
    Color color,
  ) {
    final colorScheme = context.colors;

    return AnymeXContainer(
      radius: 16,
      color: colorScheme.surfaceContainerLow,
      border: Border.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.2),
        width: 1,
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnymeXContainer(
            width: 32,
            height: 32,
            radius: 16,
            color: color.withValues(alpha: 0.12),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 6),
          AnymeXText(
            value,
            size: 16,
            variant: TextVariant.bold,
            color: colorScheme.onSurface,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          AnymeXText(
            label,
            size: 11,
            color: colorScheme.onSurfaceVariant,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Member Since Stat Tile
  // ---------------------------------------------------------------------------
  static Widget _memberSinceTile(
    BuildContext context,
    Map<String, dynamic>? profile,
  ) {
    final raw = profile?['created_at']?.toString();
    String value = '—';
    if (raw != null && raw.isNotEmpty && raw != 'null') {
      try {
        value = DateFormat('MMM y').format(DateTime.parse(raw).toLocal());
      } catch (_) {}
    }
    final colorScheme = context.colors;

    return AnymeXContainer(
      radius: 16,
      color: colorScheme.surfaceContainerLow,
      border: Border.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.2),
        width: 1,
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnymeXContainer(
            width: 32,
            height: 32,
            radius: 16,
            color: colorScheme.tertiary.withValues(alpha: 0.12),
            child: Icon(Icons.cake_outlined,
                size: 18, color: colorScheme.tertiary),
          ),
          const SizedBox(height: 6),
          AnymeXText(
            value,
            size: 16,
            variant: TextVariant.bold,
            color: colorScheme.onSurface,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          AnymeXText(
            context.l10n.memberSince,
            size: 11,
            color: colorScheme.onSurfaceVariant,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Points Breakdown Chips
  // ---------------------------------------------------------------------------
  static List<Widget> _breakdownChips(BuildContext context, UserPoints points) {
    final colorScheme = context.colors;
    final b = points.breakdown;
    final parts = <MapEntry<String, int>>[
      MapEntry('Comments', b.commentsPoints),
      MapEntry(context.l10n.repliesLabel, b.repliesPoints),
      MapEntry(context.l10n.upvotesLabel, b.upvotesReceivedPoints),
      MapEntry(context.l10n.votesCastLabel, b.votesCastPoints),
      MapEntry('Pinned', b.pinnedPoints),
      MapEntry(context.l10n.streakBonus, b.streakBonus),
      MapEntry(context.l10n.roleBonus, b.roleBonus),
    ];

    return [
      for (final p in parts)
        if (p.value > 0)
          AnymeXContainer(
            radius: 10,
            color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.5),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: AnymeXText(
              '${p.key} +${p.value}',
              size: 11.5,
              variant: TextVariant.semiBold,
              color: colorScheme.onSurface,
            ),
          ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Moderation / Private Section Helpers
  // ---------------------------------------------------------------------------
  static bool _hasPrivateInfo(
      UserPoints? points, Map<String, dynamic>? profile) {
    if (points == null) return false;
    if ((points.breakdown.warningsPoints.abs()) > 0) return true;
    if ((points.breakdown.deletedPoints.abs()) > 0) return true;
    if ((points.breakdown.bannedPoints.abs()) > 0) return true;
    if (points.stats.totalDownvotesReceived > 0) return true;
    if (profile == null) return false;
    if (profile['banned'] == true ||
        profile['muted'] == true ||
        profile['shadow_banned'] == true) {
      return true;
    }
    final notes = profile['notes']?.toString() ?? '';
    if (notes.isNotEmpty && notes != 'null') return true;
    return false;
  }

  static List<Widget> _privateRows(
      BuildContext context, UserPoints? points, Map<String, dynamic>? profile) {
    final rows = <Widget>[];
    if (points != null) {
      if (points.stats.totalDownvotesReceived > 0) {
        rows.add(_infoRow(
          context,
          Icons.thumb_down_outlined,
          context.l10n.downvotesReceived,
          '${points.stats.totalDownvotesReceived}',
          Colors.grey,
        ));
      }
      if (points.breakdown.warningsPoints.abs() > 0) {
        rows.add(_infoRow(
          context,
          Icons.warning_amber_rounded,
          context.l10n.warningsLabel,
          '${points.breakdown.warningsPoints.abs()}',
          Colors.orange,
        ));
      }
      if (points.breakdown.deletedPoints.abs() > 0) {
        rows.add(_infoRow(
          context,
          Icons.delete_outline_rounded,
          context.l10n.commentsRemovedByMods,
          '${points.breakdown.deletedPoints.abs()}',
          Colors.red,
        ));
      }
      if (points.breakdown.bannedPoints.abs() > 0) {
        rows.add(_infoRow(
          context,
          Icons.block_rounded,
          context.l10n.banPenalties,
          '${points.breakdown.bannedPoints.abs()}',
          Colors.red,
        ));
      }
    }
    if (profile != null) {
      if (profile['banned'] == true) {
        rows.add(_infoRow(
          context,
          Icons.gavel_rounded,
          context.l10n.statusBanned,
          _until(profile['banned_until']),
          Colors.red,
        ));
      }
      if (profile['muted'] == true) {
        rows.add(_infoRow(
          context,
          Icons.volume_off_rounded,
          context.l10n.statusMuted,
          _until(profile['muted_until']),
          Colors.orange,
        ));
      }
      if (profile['shadow_banned'] == true) {
        rows.add(_infoRow(
          context,
          Icons.visibility_off_rounded,
          context.l10n.statusShadowBanned,
          '',
          Colors.purple,
        ));
      }
      final notes = profile['notes']?.toString() ?? '';
      if (notes.isNotEmpty && notes != 'null') {
        rows.add(_infoRow(
          context,
          Icons.sticky_note_2_outlined,
          context.l10n.modNotes,
          notes,
          Colors.teal,
        ));
      }
    }
    return rows;
  }

  static Widget _infoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    final colorScheme = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: AnymeXText(
              label,
              size: 13,
              color: colorScheme.onSurface,
            ),
          ),
          if (value.isNotEmpty)
            AnymeXText(
              value,
              size: 12,
              variant: TextVariant.bold,
              color: color,
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // URL & Style Utilities
  // ---------------------------------------------------------------------------
  static String? _bannerUrl(Map<String, dynamic>? profile) {
    final raw = profile?['banner_url']?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return null;
    return raw;
  }

  static String? _effectUrl(Map<String, dynamic>? profile) {
    final raw = profile?['profile_effect_url']?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return null;
    return raw;
  }

  static String? _nameplateUrl(Map<String, dynamic>? profile) {
    final raw = profile?['nameplate_theme']?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return null;
    return raw;
  }

  static String _resolveNameplateUrl(String url) {
    if (url.endsWith('.webm')) {
      return url
          .replaceAll('asset.webm', 'static.png')
          .replaceAll('.webm', '.png');
    }
    return url;
  }

  static Color _roleColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
      case 'app_owner':
      case 'appowner':
        return Colors.amber.shade800;
      case 'super_admin':
      case 'superadmin':
        return Colors.red;
      case 'admin':
        return Colors.orange;
      case 'moderator':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }

  static String _until(dynamic raw) {
    if (raw == null) return 'active';
    final s = raw.toString();
    if (s.isEmpty || s == 'null') return 'active';
    try {
      return 'until ${DateFormat('MMM d, y').format(DateTime.parse(s).toLocal())}';
    } catch (_) {
      return 'active';
    }
  }
}
