import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/comments/model/commentum_role.dart';
import 'package:anymex/database/comments/model/leaderboard_entry.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/discord_badge_widget.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:anymex/utils/theme_extensions.dart';

class LeaderboardSheet extends StatefulWidget {
  const LeaderboardSheet({super.key});

  static void show(BuildContext context) {
    AnymeXSheet.custom(
      const LeaderboardSheet(),
      context,
    );
  }

  @override
  State<LeaderboardSheet> createState() => _LeaderboardSheetState();
}

class _LeaderboardSheetState extends State<LeaderboardSheet> {
  final CommentumService _commentumService = Get.find<CommentumService>();
  bool _isLoading = true;
  List<LeaderboardEntry> _entries = [];
  LeaderboardEntry? _currentUserEntry;

  @override
  void initState() {
    super.initState();
    _fetchLeaderboard();
  }

  Future<void> _fetchLeaderboard() async {
    setState(() => _isLoading = true);
    final result = await _commentumService.getLeaderboard(limit: 100);
    final list = (result['entries'] as List<LeaderboardEntry>?) ?? [];

    final myId = _commentumService.currentUserId;
    LeaderboardEntry? myEntry;
    if (myId != null) {
      for (final e in list) {
        if (e.userId == myId) {
          myEntry = e;
          break;
        }
      }
    }

    if (mounted) {
      setState(() {
        _entries = list;
        _currentUserEntry = myEntry;
        _isLoading = false;
      });
    }
  }

  void _onUserTapped(LeaderboardEntry entry) {
    Navigator.pop(context);
    final currentUserId = Get.find<ServiceHandler>().profileData.value.id;
    if (entry.userId == currentUserId) {
      navigate(() => const ProfilePage());
    } else {
      final parsedId = int.tryParse(entry.userId);
      if (parsedId != null && parsedId > 0) {
        navigate(() => UserProfilePage(userId: parsedId));
      }
    }
  }

  String _resolveNameplateUrl(String url) {
    if (url.endsWith('.webm')) {
      return url
          .replaceAll('asset.webm', 'static.png')
          .replaceAll('.webm', '.png');
    }
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          const SizedBox(height: 6),
          Center(
            child: AnymeXContainer(
              width: 40,
              height: 4,
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              radius: 2,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                M3EShapeContainer(
                  kind: getAppAccentShapeKind(),
                  width: 46,
                  height: 46,
                  color: colorScheme.primaryContainer,
                  child: Center(
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: colorScheme.onPrimaryContainer,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        context.l10n.communityLeaderboard,
                        size: 19,
                        variant: TextVariant.bold,
                        color: colorScheme.onSurface,
                      ),
                      const SizedBox(height: 2),
                      AnymeXText(
                        context.l10n.topCommentersPointsRanking,
                        size: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                Material(
                  color: colorScheme.surfaceContainerHighest,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _isLoading ? null : _fetchLeaderboard,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 19,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: colorScheme.surfaceContainerHighest,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(context),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: ExpressiveLoadingIndicator(),
                  )
                : _entries.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.leaderboard_outlined,
                                size: 48,
                                color: colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.4)),
                            const SizedBox(height: 10),
                            AnymeXText(
                              context.l10n.noRankingsAvailableYet,
                              color: colorScheme.onSurfaceVariant,
                              size: 14,
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 3),
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          return _buildLeaderboardTile(
                            context,
                            entry,
                            index,
                            _entries.length,
                          );
                        },
                      ),
          ),
          if (_currentUserEntry != null)
            Obx(() {
              final renderNameplate =
                  _commentumService.renderNameplates.value &&
                      _currentUserEntry!.nameplateTheme != null &&
                      _currentUserEntry!.nameplateTheme!.isNotEmpty;
              final nameplateImg = renderNameplate
                  ? _resolveNameplateUrl(
                      _currentUserEntry!.nameplateTheme!)
                  : null;

              return SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer
                          .withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(22),
                      image: nameplateImg != null
                          ? DecorationImage(
                              image: CachedNetworkImageProvider(nameplateImg),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: AnymeXContainer(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      color: nameplateImg != null
                          ? Colors.black.withValues(alpha: 0.55)
                          : Colors.transparent,
                      child: Row(
                        children: [
                          AnymeXContainer(
                            width: 34,
                            height: 34,
                            color: colorScheme.primary.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                            alignment: Alignment.center,
                            child: Builder(
                              builder: (context) {
                                final myRank = '#${_currentUserEntry!.rank}';
                                return AnymeXText(
                                  myRank,
                                  variant: TextVariant.bold,
                                  size: myRank.length > 5
                                      ? 9.0
                                      : myRank.length > 4
                                          ? 10.0
                                          : 12,
                                  color: colorScheme.onPrimaryContainer,
                                  maxLines: 1,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          AnymeXDecoratedAvatar(
                            avatarUrl: _currentUserEntry!.avatarUrl,
                            decorationUrl:
                                _currentUserEntry!.avatarDecoration,
                            size: 36,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: AnymeXText(
                                        context.l10n.youWithName(
                                            _currentUserEntry!.username),
                                        variant: TextVariant.bold,
                                        size: 13.5,
                                        color: colorScheme.onPrimaryContainer,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (_currentUserEntry!.badges != null &&
                                        _currentUserEntry!
                                            .badges!.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      DiscordBadgesRow(
                                        badges: _currentUserEntry!.badges,
                                        size: 14.0,
                                      ),
                                    ],
                                  ],
                                ),
                                AnymeXText(
                                  context.l10n.pts(
                                    _currentUserEntry!.tierEmoji,
                                    _currentUserEntry!.tierLabel,
                                    _currentUserEntry!.displayPoints,
                                  ),
                                  size: 11.5,
                                  color: colorScheme.onPrimaryContainer
                                      .withValues(alpha: 0.78),
                                ),
                              ],
                            ),
                          ),
                          if (_currentUserEntry!.currentStreak > 0)
                            AnymeXContainer(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 5),
                              color: Colors.orange.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                              child: Row(
                                children: [
                                  const AnymeXText('🔥', size: 11),
                                  const SizedBox(width: 3),
                                  AnymeXText(
                                    '${_currentUserEntry!.currentStreak}d',
                                    variant: TextVariant.bold,
                                    size: 11,
                                    color: Colors.orange,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  BorderRadius _tileRadiusFor(int index, int total) {
    if (total <= 1) return BorderRadius.circular(22);
    if (index == 0) {
      return const BorderRadius.vertical(
        top: Radius.circular(22),
        bottom: Radius.circular(6),
      );
    }
    if (index == total - 1) {
      return const BorderRadius.vertical(
        top: Radius.circular(6),
        bottom: Radius.circular(22),
      );
    }
    return BorderRadius.circular(6);
  }

  Widget _buildLeaderboardTile(
    BuildContext context,
    LeaderboardEntry entry,
    int index,
    int total,
  ) {
    final colorScheme = context.colors;
    final isTop3 = index < 3;
    final tileRadius = _tileRadiusFor(index, total);

    Color rankColor;
    Color? rankBgColor;
    String rankBadge;

    if (index == 0) {
      rankColor = const Color(0xFFFFD700);
      rankBgColor = const Color(0xFFFFD700).withValues(alpha: 0.15);
      rankBadge = '🥇';
    } else if (index == 1) {
      rankColor = const Color(0xFFC0C0C0);
      rankBgColor = const Color(0xFFC0C0C0).withValues(alpha: 0.15);
      rankBadge = '🥈';
    } else if (index == 2) {
      rankColor = const Color(0xFFCD7F32);
      rankBgColor = const Color(0xFFCD7F32).withValues(alpha: 0.15);
      rankBadge = '🥉';
    } else {
      rankColor = colorScheme.onSurfaceVariant;
      rankBgColor = null;
      rankBadge = '#${entry.rank}';
    }

    final isMyEntry = entry.userId == _commentumService.currentUserId;

    return Obx(() {
      final renderNameplate = _commentumService.renderNameplates.value &&
          entry.nameplateTheme != null &&
          entry.nameplateTheme!.isNotEmpty;
      final nameplateImg = renderNameplate
          ? _resolveNameplateUrl(entry.nameplateTheme!)
          : null;

      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: tileRadius,
          onTap: () => _onUserTapped(entry),
          child: AnymeXContainer(
            borderRadius: tileRadius,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isMyEntry
                  ? colorScheme.primary.withValues(alpha: 0.12)
                  : colorScheme.surfaceContainerHigh.withValues(alpha: 0.65),
              image: nameplateImg != null
                  ? DecorationImage(
                      image: CachedNetworkImageProvider(nameplateImg),
                      fit: BoxFit.cover,
                    )
                  : null,
              borderRadius: tileRadius,
            ),
            child: AnymeXContainer(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: nameplateImg != null
                  ? Colors.black.withValues(alpha: 0.52)
                  : Colors.transparent,
              child: Row(
                children: [
                  // Rank indicator
                  AnymeXContainer(
                    width: 36,
                    height: 36,
                    color: rankBgColor ??
                        colorScheme.surface.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                    alignment: Alignment.center,
                    child: isTop3
                        ? AnymeXText(rankBadge, size: 16)
                        : AnymeXText(
                            rankBadge,
                            variant: TextVariant.bold,
                            size: rankBadge.length > 5
                                ? 9.0
                                : rankBadge.length > 4
                                    ? 10.0
                                    : 12,
                            color: rankColor,
                            maxLines: 1,
                          ),
                  ),
                  const SizedBox(width: 12),

                  // Avatar
                  AnymeXDecoratedAvatar(
                    avatarUrl: entry.avatarUrl,
                    decorationUrl: entry.avatarDecoration,
                    size: 38,
                  ),
                  const SizedBox(width: 12),

                  // User Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: AnymeXText(
                                entry.username,
                                variant: TextVariant.bold,
                                size: 14,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (entry.badges != null &&
                                entry.badges!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              DiscordBadgesRow(
                                  badges: entry.badges, size: 14.0),
                            ] else if (entry.role.hasModRole) ...[
                              const SizedBox(width: 6),
                              AnymeXContainer(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                color: colorScheme.primary
                                    .withValues(alpha: 0.15),
                                radius: 4,
                                child: AnymeXText(
                                  entry.role!,
                                  size: 9.5,
                                  variant: TextVariant.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (entry.tierEmoji.isNotEmpty) ...[
                              AnymeXText(entry.tierEmoji, size: 11),
                              const SizedBox(width: 4),
                            ],
                            AnymeXText(
                              entry.tierLabel,
                              size: 11,
                              variant: TextVariant.semiBold,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            if (entry.currentStreak > 0) ...[
                              const SizedBox(width: 8),
                              const AnymeXText('🔥', size: 10),
                              const SizedBox(width: 2),
                              AnymeXText(
                                '${entry.currentStreak}d',
                                size: 10.5,
                                color: Colors.orange,
                                variant: TextVariant.semiBold,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Points badge & bonus tag button
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnymeXContainer(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        color: isTop3
                            ? rankColor.withValues(alpha: 0.12)
                            : colorScheme.surface.withValues(alpha: 0.5),
                        radius: 10,
                        border: Border.all(
                          color: isTop3
                              ? rankColor.withValues(alpha: 0.3)
                              : colorScheme.outlineVariant
                                    .withValues(alpha: 0.15),
                            width: 0.8,
                          ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.stars_rounded,
                              size: 13,
                              color: isTop3 ? rankColor : colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            AnymeXText(
                              entry.displayPoints,
                              variant: TextVariant.bold,
                              size: 12,
                              color: isTop3 ? rankColor : colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                      if (entry.bonusTag != null) ...[
                        const SizedBox(width: 6),
                        _buildBonusTagButton(context, entry),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildBonusTagButton(BuildContext context, LeaderboardEntry entry) {
    final tag = entry.bonusTag!;
    Color tagColor = const Color(0xFF5865F2);
    try {
      final hex = tag.color.replaceAll('#', '');
      tagColor = Color(int.parse('0xFF$hex'));
    } catch (_) {}

    return GestureDetector(
      onTap: () {
        if (entry.isInfinite) {
          snackBar(context.l10n.pointsRankingIsBasedOnReal(entry.username.toString(), tag.label.toString(), entry.realPoints.toString()));
        } else {
          snackBar(context.l10n.earnedPtsRoleBonusRankingIs(entry.username.toString(), entry.realPoints.toString(), tag.text.toString(), tag.label.toString()));
        }
      },
      child: AnymeXContainer(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        color: tagColor.withValues(alpha: 0.15),
        radius: 8,
        border: Border.all(color: tagColor.withValues(alpha: 0.4), width: 0.8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (entry.isInfinite) ...[
              const Icon(Icons.workspace_premium_rounded, size: 11, color: Color(0xFFFFD700)),
              const SizedBox(width: 2),
            ],
            AnymeXText(
              tag.text,
              variant: TextVariant.bold,
              size: 11,
              color: tagColor,
            ),
          ],
        ),
      ),
    );
  }
}
