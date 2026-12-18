import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:get/get.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:flutter/material.dart';

class SocialSection extends StatelessWidget {
  final List<TrackedMedia> friends;
  final String? totalEpisodes;

  /// The logged-in user's current chapter/episode progress on this
  /// media. Used for their own entry so the info page shows the same
  /// number as current (comment-section) progress instead of the
  /// possibly lagging server value.
  final int? currentProgress;
  const SocialSection({
    super.key,
    required this.friends,
    this.totalEpisodes,
    this.currentProgress,
  });

  @override
  Widget build(BuildContext context) {
    if (friends.isEmpty) return const SizedBox.shrink();
    final theme = context.colors;

    return Column(
      children: [
        SizedBox(
          height: 185,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            scrollDirection: Axis.horizontal,
            itemCount: friends.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final user = friends[index];
              return _buildFriendItem(user, theme);
            },
          ),
        ),
      ],
    );
  }

  /// Progress to show for [user]: the AniList server value, except
  /// for the logged-in user's own entry, where the current local
  /// progress wins when it is further ahead — the server number can
  /// lag by one or more chapters when a tracking push was missed.
  int? _displayProgress(TrackedMedia user) {
    final serverProgress = user.userProgress;
    final current = currentProgress;
    if (current == null) return serverProgress;
    if (!Get.isRegistered<ServiceHandler>()) return serverProgress;
    final ownUserId = serviceHandler.profileData.value.id;
    final isOwnEntry =
        ownUserId != null && user.userId?.toString() == ownUserId;
    if (!isOwnEntry) return serverProgress;
    if (serverProgress == null || current > serverProgress) {
      return current;
    }
    return serverProgress;
  }

  Widget _buildFriendItem(TrackedMedia user, dynamic theme) {
    String status = (user.watchingStatus ?? '').toLowerCase();
    status =
        status.isNotEmpty ? status[0].toUpperCase() + status.substring(1) : '';

    return SizedBox(
      width: 100,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: user.userId == null
            ? null
            : () {
                final currentUserId =
                    Get.find<ServiceHandler>().profileData.value.id;
                if (user.userId.toString() == currentUserId) {
                  navigateWithSlide(() => const ProfilePage());
                } else {
                  navigateWithSlide(
                      () => UserProfilePage(userId: user.userId!));
                }
              },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: CommentumAvatar(
                    userId: user.userId?.toString(),
                    avatarUrl: (user.userAvatar != null &&
                            user.userAvatar!.isNotEmpty)
                        ? user.userAvatar
                        : 'https://s4.anilist.co/file/anilistcdn/user/avatar/large/default.png',
                    size: 75,
                  ),
                ),
                if (user.userScore != null && user.userScore! > 0)
                  Positioned(
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: theme.primary,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            )
                          ]),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_rounded,
                              size: 12, color: theme.onPrimary),
                          const SizedBox(width: 4),
                          AnymeXText(
                            Get.find<AnilistAuth>().isLoggedIn.value
                                ? Get.find<AnilistAuth>()
                                    .formatScore(user.userScore)
                                : (user.userScore! > 10.0
                                        ? user.userScore! / 10.0
                                        : user.userScore!)
                                    .toStringAsFixed(1),
                            size: 11,
                            color: theme.onPrimary,
                            variant: TextVariant.bold,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (status.isNotEmpty)
              AnymeXText(
                status,
                size: 12,
                color: theme.onSurface.withOpacity(0.7),
                fontStyle: FontStyle.italic,
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 2),
            AnymeXText(
              user.userName ?? 'Unknown',
              size: 13,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              isMarquee: true,
              variant: TextVariant.bold,
              color: theme.onSurface,
            ),
            const SizedBox(height: 2),
            if (_displayProgress(user) != null)
              Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Linotte',
                  ),
                  children: [
                    TextSpan(
                      text: "${_displayProgress(user)}",
                      style: TextStyle(color: theme.primary),
                    ),
                    TextSpan(
                      text: " | ${totalEpisodes ?? '?'}",
                      style: TextStyle(color: theme.onSurface.withOpacity(0.9)),
                    ),
                  ],
                ),
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}
