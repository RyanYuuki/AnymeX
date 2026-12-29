import 'package:anymex/l10n/l10n_extension.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/models/Anilist/anilist_activity.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/utils/al_about_me.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/markdown.dart';
import 'package:anymex/widgets/common/marquee_text.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:anymex/screens/anime/widgets/list_editor.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';

class ActivityCard extends StatefulWidget {
  final AnilistActivity activity;
  final VoidCallback? onTap;
  final VoidCallback? onReplyTap;
  final VoidCallback? onDeleted;
  final bool isOwnProfile;
  final int index;
  final int totalCount;

  const ActivityCard({
    super.key,
    required this.activity,
    this.onTap,
    this.onReplyTap,
    this.onDeleted,
    this.isOwnProfile = false,
    this.index = 0,
    this.totalCount = 1,
  });

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  final userProfile = Get.find<ServiceHandler>().profileData.value;
  
  Widget _buildFallbackAvatar(BuildContext context, double radius) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.transparent,
      child: Icon(Icons.person, size: radius * 0.8, color: context.theme.colorScheme.onSurfaceVariant),
    );
  }

  void _showListEditor(BuildContext context, AnilistActivity activity) {
    if (activity.mediaId == null || !Get.find<AnilistAuth>().isLoggedIn.value) return;

    final isManga = activity.type == 'MANGA_LIST';
    final service = Get.find<ServiceHandler>().onlineService;
    final media = Media(
      id: activity.mediaId.toString(),
      title: activity.mediaTitle ?? 'Unknown',
      poster: activity.mediaCoverUrl ?? '',
      cover: activity.mediaCoverUrl,
      mediaType: isManga ? ItemType.manga : ItemType.anime,
      serviceType: Get.find<ServiceHandler>().serviceType.value,
    );

    service.setCurrentMedia(media.id, isManga: isManga);
    final tracked = service.currentMedia.value;
    final animeStatus = (tracked.watchingStatus ?? '').obs;
    final animeScore = (double.tryParse(tracked.score ?? '') ?? 0.0).obs;
    final animeProgress = (int.tryParse(tracked.episodeCount ?? '') ?? 0).obs;

    AnymeXSheet.custom(
      ListEditorModal(
        animeStatus: animeStatus,
        isManga: isManga,
        animeScore: animeScore,
        animeProgress: animeProgress,
        currentAnime: service.currentMedia,
        media: media,
        onUpdate: (id, score, status, progress, season, startedAt, completedAt, isPrivate) async {
          final listId = service.currentMedia.value.id ?? media.id;
          await service.updateListEntry(UpdateListEntryParams(
            listId: listId,
            isAnime: !isManga,
            score: score,
            status: status,
            season: season,
            progress: progress,
            startedAt: startedAt,
            completedAt: completedAt,
            isPrivate: isPrivate,
          ));
          service.currentMedia.value.score = score.toString();
          service.currentMedia.value.watchingStatus = status;
          service.currentMedia.value.episodeCount = progress.toString();
          service.currentMedia.value.startedAt = startedAt;
          service.currentMedia.value.completedAt = completedAt;
          service.currentMedia.value.isPrivate = isPrivate;
          if (mounted) setState(() {});
        },
        onDelete: (s) async {
          final listId = service.currentMedia.value.mediaListId ?? media.id;
          await service.deleteListEntry(listId, isAnime: !isManga);
          if (mounted) setState(() {});
        },
      ),
      context,
    );
  }

  void _toggleLike() async {
    final anilistAuth = Get.find<AnilistAuth>();
    if (!anilistAuth.isLoggedIn.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AnymeXText(context.l10n.pleaseLoginFirst),
          duration: const Duration(milliseconds: 1500),
        ),
      );
      return;
    }

    final activity = widget.activity;
    setState(() {
      activity.isLiked = !activity.isLiked;
      activity.likeCount += activity.isLiked ? 1 : -1;
    });

    String mutationType = 'ACTIVITY';
    if (activity.type == 'MESSAGE') mutationType = 'MESSAGE';

    final success = await anilistAuth.toggleLike(activity.id, mutationType);

    if (!success && mounted) {
      setState(() {
        activity.isLiked = !activity.isLiked;
        activity.likeCount += activity.isLiked ? 1 : -1;
      });
    }
  }

  void _showActivityOptions() {
    final activity = widget.activity;
    final handler = Get.find<ServiceHandler>();
    final currentUserId = handler.profileData.value.id;
    final currentUserIdInt =
        currentUserId == null ? null : int.tryParse(currentUserId);
    final isOwner =
        currentUserIdInt != null && activity.authorId == currentUserIdInt;

    AnymeXSheet.custom(
      Builder(builder: (sheetContext) {
        final options = <({IconData icon, String title, VoidCallback onTap})>[
          if (isOwner && widget.isOwnProfile)
            (
              icon: activity.isPinned
                  ? Icons.push_pin
                  : Icons.push_pin_outlined,
              title: activity.isPinned
                  ? context.l10n.unpin
                  : context.l10n.pinActivity,
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final auth = Get.find<AnilistAuth>();
                setState(() => activity.isPinned = !activity.isPinned);
                final error = await auth.toggleActivityPin(
                    activity.id, activity.isPinned);
                if (error != null && mounted) {
                  setState(() => activity.isPinned = !activity.isPinned);
                  snackBar(error);
                }
              },
            ),
          (
            icon: activity.isSubscribed
                ? Icons.notifications_off_outlined
                : Icons.notifications_active_outlined,
            title: activity.isSubscribed
                ? context.l10n.unsubscribe
                : context.l10n.subscribeToThread,
            onTap: () async {
              Navigator.of(sheetContext).pop();
              final auth = Get.find<AnilistAuth>();
              setState(
                  () => activity.isSubscribed = !activity.isSubscribed);
              final success = await auth.toggleActivitySubscription(
                  activity.id, activity.isSubscribed);
              if (!success && mounted) {
                setState(
                    () => activity.isSubscribed = !activity.isSubscribed);
              }
            },
          ),
          (
            icon: Icons.open_in_browser,
            title: context.l10n.openInBrowser,
            onTap: () {
              Navigator.of(sheetContext).pop();
              launchUrlString('https://anilist.co/activity/${activity.id}');
            },
          ),
          if (isOwner &&
              (activity.type == 'TEXT' || activity.type == 'MESSAGE'))
            (
              icon: Icons.edit_outlined,
              title: context.l10n.editActivity,
              onTap: () {
                Navigator.of(sheetContext).pop();
                _showEditSheet();
              },
            ),
        ];

        return AnymeXTileBuilder<
            ({IconData icon, String title, VoidCallback onTap})>(
          items: options,
          isSelection: false,
          getIcon: (item) => item.icon,
          getTitle: (item) => item.title,
          onItemPressed: (item) => item.onTap(),
          footerChildren: [
            if (isOwner)
              AnymeXTile(
                icon: Icons.delete_outline,
                iconColor: Colors.red,
                title: context.l10n.deleteActivity,
                titleStyle: const TextStyle(color: Colors.red),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final auth = Get.find<AnilistAuth>();
                  final success = await auth.deleteActivity(activity.id);
                  if (success) {
                    widget.onDeleted?.call();
                  }
                },
              ),
          ],
        );
      }),
      context,
      showDragHandle: true,
      useRootNavigator: true,
    );
  }

  void _showLikedBySheet(BuildContext context) {
    final activity = widget.activity;
    if (activity.likes.isEmpty) return;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final likeCount = activity.likes.length;
        final contentHeight = 70.0 + (likeCount * 90.0) + 16.0;
        final screenHeight = MediaQuery.of(sheetContext).size.height;
        final initialFraction =
            (contentHeight / screenHeight).clamp(0.25, 0.9);
        return DraggableScrollableSheet(
          initialChildSize: initialFraction,
          minChildSize: 0.25,
          maxChildSize: 0.9,
          expand: false,
          builder: (dragContext, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: dragContext.theme.colorScheme.surfaceContainer,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        const Icon(Icons.favorite,
                            color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        AnymeXText(
                          context.l10n.likedBy,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: dragContext.theme.colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        AnymeXText(
                          '${activity.likeCount}',
                          style: TextStyle(
                            fontSize: 14,
                            color: dragContext
                                .theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: dragContext.theme.colorScheme.outlineVariant
                        .withOpacity(0.3),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: activity.likes.length,
                      itemBuilder: (_, index) {
                        final liker = activity.likes[index];
                        return _buildLikerTile(dragContext, liker);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLikerTile(BuildContext context, ActivityLiker liker) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: GestureDetector(
        onTap: () {
          Navigator.of(context).pop();
          final currentUserId = Get.find<ServiceHandler>().profileData.value.id;
          if (liker.id.toString() == currentUserId) {
            navigate(() => const ProfilePage());
          } else {
            navigate(() => UserProfilePage(userId: liker.id));
          }
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 80,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (liker.bannerImage != null)
                  CachedNetworkImage(
                    imageUrl: liker.bannerImage!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      color: context.theme.colorScheme.surfaceContainerHigh,
                    ),
                  )
                else
                  Container(
                    color: context.theme.colorScheme.surfaceContainerHigh,
                  ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        context.theme.colorScheme.surface.withOpacity(0.92),
                        context.theme.colorScheme.surface.withOpacity(0.4),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      if (liker.avatarUrl != null)
                        ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: liker.avatarUrl!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorWidget: (context, url, error) => _buildFallbackAvatar(context, 24),
                          ),
                        )
                      else
                        _buildFallbackAvatar(context, 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AnymeXText(
                          liker.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontFamily: 'Linotte',
                            fontWeight: FontWeight.w600,
                            color: context.theme.colorScheme.onSurface,
                          ),
                        ),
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
  }

  void _showEditSheet() {
    final activity = widget.activity;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AnymeXText(
                    context.l10n.editActivity,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: context.theme.colorScheme.onSurface,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.only(
                  left: 12,
                  right: 12,
                  top: 8,
                  bottom: 12,
                ),
                decoration: BoxDecoration(
                  color: context.theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ActivityComposerSheet(
                  initialText: activity.text,
                  isModal: true,
                  hintText: context.l10n.updateYourActivity,
                  onSubmit: (text, {isPrivate = false}) async {
                    final success = await Get.find<AnilistAuth>()
                        .editActivity(activity.id, text.trim());
                    if (success && mounted) {
                      setState(() {
                        activity.text = text.trim();
                      });
                    }
                    return success;
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activity = widget.activity;
    final colorScheme = context.theme.colorScheme;
    final isListActivity =
        activity.type == 'ANIME_LIST' || activity.type == 'MANGA_LIST';
    final subtleText = colorScheme.onSurface.withValues(alpha: 0.62);

    final avatarWidget = GestureDetector(
      onTap: () {
        if (activity.authorId != null) {
          final currentUserId = Get.find<ServiceHandler>().profileData.value.id;
          if (activity.authorId.toString() == currentUserId) {
            navigateWithSlide(() => const ProfilePage());
          } else {
            navigateWithSlide(
                () => UserProfilePage(userId: activity.authorId!));
          }
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          activity.authorAvatarUrl != null
              ? ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: activity.authorAvatarUrl!,
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) =>
                        _buildFallbackAvatar(context, 11),
                  ),
                )
              : CircleAvatar(
                  radius: 11,
                  backgroundColor: colorScheme.primaryContainer,
                  child: AnymeXText(
                    (activity.authorName ?? 'U').characters.first.toUpperCase(),
                    size: 11,
                    variant: TextVariant.bold,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
          const SizedBox(width: 8),
          Flexible(
            child: AnymeXText(
              activity.authorName ?? 'User',
              size: 13,
              variant: TextVariant.bold,
              color: colorScheme.onSurface,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          AnymeXText(
            activity.timeAgo,
            size: 12,
            color: subtleText,
            maxLines: 1,
          ),
          if (activity.isPinned) ...[
            const SizedBox(width: 6),
            Icon(Icons.push_pin_rounded, size: 12, color: subtleText),
          ],
          if (activity.isPrivate) ...[
            const SizedBox(width: 6),
            Icon(Icons.lock_rounded, size: 11, color: subtleText),
          ],
        ],
      ),
    );

    final actionRow = Row(
      children: [
        _ActivityActionChip(
          icon: activity.isLiked
              ? Icons.favorite_rounded
              : Icons.favorite_outline_rounded,
          count: '${activity.likeCount}',
          isLikedHighlight: activity.isLiked,
          foreground: activity.isLiked
              ? const Color(0xFF2B1119)
              : colorScheme.onSurfaceVariant,
          onTap: _toggleLike,
          onLongPress: () => _showLikedBySheet(context),
        ),
        const SizedBox(width: 8),
        _ActivityActionChip(
          icon: Icons.chat_bubble_outline_rounded,
          count: '${activity.replyCount}',
          foreground: colorScheme.onSurfaceVariant,
          onTap: widget.onReplyTap,
        ),
        const Spacer(),
        InkWell(
          onTap: _showActivityOptions,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(6.0),
            child: Icon(Icons.more_horiz_rounded, size: 20, color: subtleText),
          ),
        ),
      ],
    );

    final mediaAccent = parseActivityMediaColor(activity.mediaColor);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseSurface = colorScheme.surfaceContainer.withValues(alpha: 0.42);
    final cardBg = mediaAccent != null
        ? Color.alphaBlend(
            mediaAccent.withValues(alpha: isDark ? 0.22 : 0.16),
            baseSurface,
          )
        : baseSurface;
    final statusColor = mediaAccent != null
        ? Color.lerp(
            mediaAccent,
            isDark ? Colors.white : Colors.black,
            isDark ? 0.42 : 0.25,
          )!
        : colorScheme.primary;
    final isFirst = widget.index == 0;
    final isLast = widget.index >= widget.totalCount - 1;
    final cardBorderRadius = BorderRadius.vertical(
      top: Radius.circular(isFirst ? 24 : 8),
      bottom: Radius.circular(isLast ? 24 : 8),
    );
    const posterRadius = 14.0;

    return Container(
      margin: EdgeInsets.fromLTRB(
        16.0,
        isFirst ? 4.0 : 2.0,
        16.0,
        isLast ? 4.0 : 2.0,
      ),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: cardBorderRadius,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.16),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress:
              isListActivity && Get.find<AnilistAuth>().isLoggedIn.value
                  ? () => _showListEditor(context, activity)
                  : null,
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: isListActivity
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(posterRadius),
                        child: activity.mediaCoverUrl != null
                            ? CachedNetworkImage(
                                imageUrl: activity.mediaCoverUrl!,
                                width: 82,
                                height: 114,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) =>
                                    _buildFallbackPoster(context, activity),
                              )
                            : _buildFallbackPoster(context, activity),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            avatarWidget,
                            const SizedBox(height: 8),
                            if (_formatListStatusLine(activity).isNotEmpty)
                              AnymeXText(
                                _formatListStatusLine(activity),
                                size: 12.5,
                                variant: TextVariant.semiBold,
                                color: statusColor,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            const SizedBox(height: 2),
                            AnymeXText(
                              activity.mediaTitle ?? '',
                              size: 15,
                              variant: TextVariant.bold,
                              color: colorScheme.onSurface,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 12),
                            actionRow,
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      avatarWidget,
                      const SizedBox(height: 10),
                      _buildRichActivityContent(activity),
                      const SizedBox(height: 12),
                      actionRow,
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackPoster(BuildContext context, AnilistActivity activity) {
    final colorScheme = context.theme.colorScheme;
    final words = (activity.mediaTitle ?? 'AN')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final initials = words.length >= 2
        ? '${words[0][0]}${words[1][0]}'.toUpperCase()
        : (words.isNotEmpty ? words[0].substring(0, words[0].length >= 2 ? 2 : 1).toUpperCase() : 'AN');

    return Container(
      width: 82,
      height: 114,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colorScheme.primaryContainer,
            colorScheme.surfaceContainerHighest,
          ],
        ),
      ),
      alignment: Alignment.bottomLeft,
      child: AnymeXText(
        initials,
        size: 18,
        variant: TextVariant.bold,
        color: colorScheme.onPrimaryContainer,
      ),
    );
  }

  String _formatListStatusLine(AnilistActivity activity) {
    final status = (activity.status ?? '').trim();
    final progress = (activity.progress ?? '').trim();
    if (progress.isNotEmpty) {
      final capStatus = status.isNotEmpty
          ? '${status[0].toUpperCase()}${status.substring(1)}'
          : (activity.type == 'MANGA_LIST' ? 'Read chapter' : 'Watched episode');
      return '$capStatus $progress';
    }
    if (status.isEmpty) return '';
    return '${status[0].toUpperCase()}${status.substring(1)}';
  }

  Widget _buildRichActivityContent(AnilistActivity activity) {
    final raw = activity.text ?? '';
    if (raw.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    try {
      final normalized = raw
          .replaceAllMapped(
            RegExp(r'img(?:\d+%?)?\(([^)]+)\)', caseSensitive: false),
            (m) => '![](${m.group(1) ?? ''})',
          )
          .replaceAllMapped(
            RegExp(r'youtube\(([^)]+)\)', caseSensitive: false),
            (m) => '[YouTube](${m.group(1) ?? ''})',
          )
          .replaceAllMapped(
            RegExp(r'webm\(([^)]+)\)', caseSensitive: false),
            (m) => '[Video](${m.group(1) ?? ''})',
          );

      final hasHtml = RegExp(r'<[^>]+>').hasMatch(normalized);
      final html = hasHtml ? normalized : parseMarkdown(normalized);

      return _buildHtmlWithInlineCards(html);
    } catch (_) {
      try {
        return _buildHtmlWithInlineCards(parseMarkdown(raw));
      } catch (_) {
        return AnymeXText(
          activity.displayText,
          style: TextStyle(
            fontSize: 14,
            color: context.theme.colorScheme.onSurface,
          ),
        );
      }
    }
  }

  Widget _buildHtmlWithInlineCards(String html) {
    final linkPattern = RegExp(
      "<a[^>]*href=['\\\"]https?://(?:www\\.)?anilist\\.co/(anime|manga)/(\\d+)[^'\\\"]*['\\\"][^>]*>[\\s\\S]*?<\\/a>|https?://(?:www\\.)?anilist\\.co/(anime|manga)/(\\d+)[^\\s<]*",
      caseSensitive: false,
    );

    final matches = linkPattern.allMatches(html).toList();
    if (matches.isEmpty) {
      return AnilistAboutMe(about: html);
    }

    final widgets = <Widget>[];
    var cursor = 0;

    for (final match in matches) {
      final start = match.start;
      final end = match.end;

      if (start > cursor) {
        final segment = html.substring(cursor, start);
        if (segment.trim().isNotEmpty) {
          widgets.add(AnilistAboutMe(about: segment));
        }
      }

      final type = ((match.group(1) ?? match.group(3)) ?? '').toLowerCase();
      final id = int.tryParse((match.group(2) ?? match.group(4)) ?? '');
      if (id != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: _ActivityAnilistCard(id: id, isManga: type == 'manga'),
          ),
        );
      }

      cursor = end;
    }

    if (cursor < html.length) {
      final tail = html.substring(cursor);
      if (tail.trim().isNotEmpty) {
        widgets.add(AnilistAboutMe(about: tail));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

Color? parseActivityMediaColor(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final cleaned = hex.replaceFirst('#', '').trim();
  if (cleaned.length != 6 && cleaned.length != 8) return null;
  final value =
      int.tryParse(cleaned.length == 6 ? 'FF$cleaned' : cleaned, radix: 16);
  if (value == null) return null;
  return Color(value);
}

class _ActivityAnilistCard extends StatefulWidget {
  final int id;
  final bool isManga;

  const _ActivityAnilistCard({required this.id, required this.isManga});

  @override
  State<_ActivityAnilistCard> createState() => _ActivityAnilistCardState();
}

class _ActivityActionChip extends StatelessWidget {
  const _ActivityActionChip({
    required this.icon,
    required this.count,
    required this.foreground,
    this.isLikedHighlight = false,
    this.onTap,
    this.onLongPress,
  });

  final IconData icon;
  final String count;
  final Color foreground;
  final bool isLikedHighlight;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.theme.colorScheme;
    final radius = BorderRadius.circular(isLikedHighlight ? 14 : 999);
    final bgColor = isLikedHighlight
        ? const Color(0xFFF6B7C8)
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.45);

    return Material(
      color: bgColor,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: 6),
              AnymeXText(
                count,
                size: 13,
                variant: TextVariant.bold,
                color: foreground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityAnilistCardState extends State<_ActivityAnilistCard> {
  Future<dynamic>? _dataFuture;

  @override
  void initState() {
    super.initState();
    final handler = Get.find<ServiceHandler>();
    _dataFuture = handler.anilistService.fetchDetails(
      FetchDetailsParams(
        id: widget.id.toString(),
        type: widget.isManga ? ItemType.manga : ItemType.anime,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 92,
            width: 260,
            decoration: BoxDecoration(
              color: context.theme.colorScheme.surfaceContainerHighest
                  .withOpacity(0.42),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: context.theme.colorScheme.outlineVariant.withOpacity(0.22),
              ),
            ),
          );
        }

        final media = snapshot.data;
        if (media == null) {
          return const SizedBox.shrink();
        }

        final String title = (media.title?.toString().trim().isNotEmpty == true)
            ? media.title.toString()
            : (media.romajiTitle?.toString() ?? 'AniList');
        final String poster = media.poster?.toString() ?? '';
        final String format = media.format?.toString() ?? '';

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (widget.isManga) {
              if (media.mediaType == ItemType.novel) {
              navigate(() => NovelDetailsPage(media: media));
            } else {
              navigate(() => MangaDetailsPage(media: media, tag: title));
            }
            } else {
              navigate(() => AnimeDetailsPage(media: media, tag: title));
            }
          },
          child: Container(
            width: 260,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.theme.colorScheme.surfaceContainerHighest
                  .withOpacity(0.52),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color:
                    context.theme.colorScheme.outlineVariant.withOpacity(0.28),
              ),
              boxShadow: [
                BoxShadow(
                  color: context.theme.colorScheme.shadow.withOpacity(0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: poster,
                    width: 54,
                    height: 76,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      width: 54,
                      height: 76,
                      color: context.theme.colorScheme.surfaceContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnymeXText(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.theme.colorScheme.onSurface,
                        ),
                      ),
                      if (format.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        AnymeXText(
                          format,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: context.theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
