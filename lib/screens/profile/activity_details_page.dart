import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:flutter/material.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:get/get.dart';
import 'package:anymex/models/Anilist/anilist_activity.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/widgets/non_widgets/activity_card.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/utils/al_about_me.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:anymex/screens/profile/widgets/profile_common.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/utils/theme_extensions.dart';

Future<void> showActivityDetailsSheet(
    BuildContext context, AnilistActivity activity) {
  return AnymeXSheet(
    customWidget: ActivityDetailsSheet(activity: activity),
  ).show<void>(
    context,
    useRootNavigator: true,
    isDismissible: false,
    enableDrag: false,
  );
}

class ActivityDetailsSheet extends StatefulWidget {
  final AnilistActivity activity;

  const ActivityDetailsSheet({super.key, required this.activity});

  @override
  State<ActivityDetailsSheet> createState() => _ActivityDetailsSheetState();
}

class _ActivityDetailsSheetState extends State<ActivityDetailsSheet> {
  List<ActivityReply>? replies;
  final GlobalKey<ActivityComposerSheetState> _composerKey =
      GlobalKey<ActivityComposerSheetState>();
  int? _editingReplyId;
  bool _isReplying = false;

  @override
  void initState() {
    super.initState();
    _fetchReplies();
  }

  Future<void> _fetchReplies() async {
    final fetched =
        await Get.find<AnilistAuth>().fetchActivityReplies(widget.activity.id);
    if (mounted) {
      setState(() {
        replies = fetched;
      });
      if (Get.isRegistered<CommentumService>()) {
        Get.find<CommentumService>().prefetchCustomizations(
            [for (final r in fetched) r.authorId?.toString()]);
      }
    }
  }

  Future<bool> _postReply(String text) async {
    if (!Get.find<AnilistAuth>().isLoggedIn.value) {
      infoSnackBar(context.l10n.pleaseLoginFirst, duration: 1500);
      return false;
    }

    if (_editingReplyId != null) {
      final success = await Get.find<AnilistAuth>()
          .editActivityReply(_editingReplyId!, text);
      if (success && mounted) {
        setState(() {
          _editingReplyId = null;
        });
        await _fetchReplies();
        return true;
      }
      return false;
    }

    final success = await Get.find<AnilistAuth>()
        .postActivityReply(widget.activity.id, text);

    if (success && mounted) {
      setState(() {
        widget.activity.replyCount++;
      });
      await _fetchReplies();
      return true;
    }
    return false;
  }

  void _toggleReplyLike(ActivityReply reply) async {
    if (!Get.find<AnilistAuth>().isLoggedIn.value) {
      infoSnackBar(context.l10n.pleaseLoginFirst, duration: 1500);
      return;
    }

    setState(() {
      reply.isLiked = !reply.isLiked;
      reply.likeCount += reply.isLiked ? 1 : -1;
    });

    final success =
        await Get.find<AnilistAuth>().toggleLike(reply.id, 'ACTIVITY_REPLY');

    if (!success && mounted) {
      setState(() {
        reply.isLiked = !reply.isLiked;
        reply.likeCount += reply.isLiked ? 1 : -1;
      });
    }
  }

  Future<void> _deleteReply(ActivityReply reply) async {
    bool confirmed = false;
    await AnymeXDialog(
      title: context.l10n.deleteReply,
      message: context.l10n.areYouSureYouWantToDeleteThisReply,
      confirmText: context.l10n.delete,
      cancelText: context.l10n.cancel,
      onConfirm: () => confirmed = true,
    ).show(context);

    if (confirmed) {
      final success =
          await Get.find<AnilistAuth>().deleteActivityReply(reply.id);
      if (success && mounted) {
        setState(() {
          widget.activity.replyCount = (widget.activity.replyCount > 0)
              ? widget.activity.replyCount - 1
              : 0;
        });
        await _fetchReplies();
      }
    }
  }

  Future<void> _editReply(ActivityReply reply) async {
    final rawText =
        reply.text.replaceAll('<br>', '\n').replaceAll(RegExp(r'<[^>]*>'), '');

    setState(() {
      _editingReplyId = reply.id;
    });

    _focusComposer(rawText);
  }

  void _focusComposer([String? initialText]) {
    final state = _composerKey.currentState;
    if (state != null) {
      if (initialText != null) {
        if (_editingReplyId != null) {
          state.setText(initialText);
        } else {
          final currentText = state.text;
          if (!currentText.contains(initialText.trim())) {
            state.appendText(initialText);
          }
          setState(() {
            _isReplying = true;
          });
        }
      }
      state.requestFocus();
    }
  }

  Future<bool> _confirmDiscardReply() async {
    return confirmDiscardComposer(
      context,
      composerKey: _composerKey,
      discardTitle: context.l10n.discardReply,
      discardMessage: context.l10n.youHaveUnsentTextClosingNowWill,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final replyList = replies;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscardReply();
        if (discard && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.80,
        child: Builder(
          builder: (context) {
            return Container(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(28.multiplyRadius()),
                ),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Row(
                      children: [
                        AnymeXText(
                          context.l10n.repliesLabel,
                          size: 24,
                          variant: TextVariant.bold,
                          color: colors.onSurface,
                        ),
                        const Spacer(),
                        Material(
                          color: colors.surfaceContainerHigh,
                          borderRadius:
                              BorderRadius.circular(24.multiplyRadius()),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () async {
                              final discard = await _confirmDiscardReply();
                              if (discard && context.mounted) {
                                Navigator.pop(context);
                              }
                            },
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.close_rounded,
                                size: 22,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _fetchReplies,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                        physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics()),
                        children: [
                          _buildHeroCard(context),
                          const SizedBox(height: 14),
                          if (replyList == null)
                            const Padding(
                              padding: EdgeInsets.all(32.0),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (replyList.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Center(
                                child: AnymeXText(
                                  context.l10n.noRepliesYetBeTheFirst,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            ...replyList.asMap().entries.map((entry) {
                              final index = entry.key;
                              final reply = entry.value;
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: index == replyList.length - 1 ? 0 : 4,
                                ),
                                child: _buildReplyCard(
                                  reply,
                                  index: index,
                                  total: replyList.length,
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      12 + MediaQuery.paddingOf(context).bottom,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
                      border: Border(
                        top: BorderSide(
                          color: colors.outlineVariant.opaque(0.14, iReallyMeanIt: true),
                        ),
                      ),
                    ),
                    child: ActivityComposerSheet(
                      key: _composerKey,
                      hintText: _editingReplyId != null
                          ? context.l10n.editReplyHint
                          : 'Write a reply',
                      showCancelButton: _editingReplyId != null || _isReplying,
                      onCancel: () {
                        setState(() {
                          _editingReplyId = null;
                          _isReplying = false;
                        });
                      },
                      onSubmit: (text, {isPrivate = false}) => _postReply(text),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _toggleActivityLike() async {
    final anilistAuth = Get.find<AnilistAuth>();
    if (!anilistAuth.isLoggedIn.value) {
      infoSnackBar(context.l10n.pleaseLoginFirst, duration: 1500);
      return;
    }

    final activity = widget.activity;
    setState(() {
      activity.isLiked = !activity.isLiked;
      activity.likeCount += activity.isLiked ? 1 : -1;
    });

    final mutationType = activity.type == 'MESSAGE' ? 'MESSAGE' : 'ACTIVITY';
    final success = await anilistAuth.toggleLike(activity.id, mutationType);

    if (!success && mounted) {
      setState(() {
        activity.isLiked = !activity.isLiked;
        activity.likeCount += activity.isLiked ? 1 : -1;
      });
    }
  }

  void _openActivityMedia() {
    final activity = widget.activity;
    if (activity.mediaId == null) return;
    final isManga = activity.type == 'MANGA_LIST';
    final media = Media(
      id: activity.mediaId!.toString(),
      title: activity.mediaTitle ?? '',
      poster: activity.mediaCoverUrl ?? '',
      serviceType: ServicesType.anilist,
      mediaType: isManga ? ItemType.manga : ItemType.anime,
    );
    if (isManga) {
      navigateWithSlide(
          () => MangaDetailsPage(media: media, tag: 'activity-${activity.id}'));
    } else {
      navigateWithSlide(
          () => AnimeDetailsPage(media: media, tag: 'activity-${activity.id}'));
    }
  }

  String _heroStatusLine(AnilistActivity activity) {
    final status = (activity.status ?? '').trim();
    final progress = (activity.progress ?? '').trim();
    if (progress.isNotEmpty) {
      final capStatus = status.isNotEmpty
          ? '${status[0].toUpperCase()}${status.substring(1)}'
          : (activity.type == 'MANGA_LIST'
              ? 'Read chapter'
              : 'Watched episode');
      return '$capStatus $progress';
    }
    if (status.isEmpty) return '';
    return '${status[0].toUpperCase()}${status.substring(1)}';
  }

  Widget _buildHeroCard(BuildContext context) {
    final activity = widget.activity;
    final colorScheme = context.colors;
    final isListActivity =
        activity.type == 'ANIME_LIST' || activity.type == 'MANGA_LIST';
    final subtleText = colorScheme.onSurface.opaque(0.65, iReallyMeanIt: true);

    if (!isListActivity) {
      return ActivityCard(
        activity: activity,
        onTap: () {},
        onReplyTap: () => _focusComposer(),
      );
    }

    final liked = activity.isLiked;
    final mediaAccent = parseActivityMediaColor(activity.mediaColor);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseSurface = colorScheme.surfaceContainer.opaque(0.42, iReallyMeanIt: true);
    final cardBg = mediaAccent != null
        ? Color.alphaBlend(
            mediaAccent.opaque(isDark ? 0.22 : 0.16, iReallyMeanIt: true),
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
    final outerRadius = 28.multiplyRadius();
    final innerRadius = 14.multiplyRadius();
    final midRadius = 8.multiplyRadius();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(outerRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20.multiplyRadius()),
                child: activity.mediaCoverUrl != null
                    ? AnymeXImage(
                        imageUrl: activity.mediaCoverUrl!,
                        width: 92,
                        height: 132,
                        fit: BoxFit.cover,
                        radius: 0,
                      )
                    : Container(
                        width: 92,
                        height: 132,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              mediaAccent ?? colorScheme.primaryContainer,
                              cardBg,
                            ],
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnymeXText(
                      '${activity.authorName ?? 'User'} · ${activity.timeAgo}',
                      size: 13,
                      color: subtleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    if (_heroStatusLine(activity).isNotEmpty)
                      AnymeXText(
                        _heroStatusLine(activity),
                        size: 13,
                        variant: TextVariant.bold,
                        color: statusColor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 6),
                    AnymeXText(
                      activity.mediaTitle ?? '',
                      size: 21,
                      variant: TextVariant.bold,
                      color: colorScheme.onSurface,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: liked
                      ? const Color(0xFFFFB1C8)
                      : Colors.white.opaque(isDark ? 0.08 : 0.14, iReallyMeanIt: true),
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(innerRadius),
                    right: Radius.circular(midRadius),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _toggleActivityLike,
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: AnymeXText(
                          liked
                              ? '♥ ${activity.likeCount} liked'
                              : '♡ ${activity.likeCount} likes',
                          size: 14,
                          variant: TextVariant.bold,
                          color: liked
                              ? const Color(0xFF4A1028)
                              : colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Material(
                  color: Colors.white.opaque(isDark ? 0.08 : 0.14, iReallyMeanIt: true),
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(midRadius),
                    right: Radius.circular(innerRadius),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _openActivityMedia,
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: AnymeXText(
                          activity.type == 'MANGA_LIST'
                              ? 'Open manga'
                              : 'Open anime',
                          size: 14,
                          variant: TextVariant.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReplyCard(
    ActivityReply reply, {
    required int index,
    required int total,
  }) {
    final colorScheme = context.colors;
    final subtleText = colorScheme.onSurface.opaque(0.62, iReallyMeanIt: true);
    final currentUserId =
        Get.find<AnilistAuth>().profileData.value.id.toString();
    final isFirst = index == 0;
    final isLast = index == total - 1;
    final outer = 24.multiplyRadius();
    final inner = 8.multiplyRadius();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(isFirst ? outer : inner),
          bottom: Radius.circular(isLast ? outer : inner),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (reply.authorId != null) {
                    Navigator.pop(context);
                    final meId =
                        Get.find<ServiceHandler>().profileData.value.id;
                    if (reply.authorId.toString() == meId) {
                      navigateWithSlide(() => const ProfilePage());
                    } else {
                      navigateWithSlide(
                          () => UserProfilePage(userId: reply.authorId!));
                    }
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnymeXText(
                      reply.authorName ?? 'User',
                      size: 13,
                      variant: TextVariant.bold,
                      color: colorScheme.onSurface,
                    ),
                    const SizedBox(width: 4),
                    AnymeXText(
                      '· ${reply.timeAgo}',
                      size: 13,
                      color: subtleText,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (reply.authorId.toString() == currentUserId) ...[
                InkWell(
                  onTap: () => _editReply(reply),
                  borderRadius: BorderRadius.circular(12.multiplyRadius()),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.edit_outlined,
                        size: 15, color: subtleText),
                  ),
                ),
                InkWell(
                  onTap: () => _deleteReply(reply),
                  borderRadius: BorderRadius.circular(12.multiplyRadius()),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.delete_outline_rounded,
                        size: 15, color: colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          AnilistAboutMe(about: reply.text),
          const SizedBox(height: 4),
          Row(
            children: [
              InkWell(
                onTap: () => _toggleReplyLike(reply),
                onLongPress: () => _showReplyLikedBySheet(context, reply),
                borderRadius: BorderRadius.circular(12.multiplyRadius()),
                child: SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        reply.isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 15,
                        color: reply.isLiked
                            ? const Color(0xFFFFB1C8)
                            : colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      AnymeXText(
                        '${reply.likeCount}',
                        size: 13,
                        variant: TextVariant.bold,
                        color: reply.isLiked
                            ? const Color(0xFFFFB1C8)
                            : colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              InkWell(
                onTap: () {
                  if (_editingReplyId != null) {
                    setState(() => _editingReplyId = null);
                  }
                  _focusComposer('@${reply.authorName} ');
                },
                borderRadius: BorderRadius.circular(12.multiplyRadius()),
                child: SizedBox(
                  height: 40,
                  child: Center(
                    child: AnymeXText(
                      context.l10n.reply2,
                      size: 13,
                      variant: TextVariant.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showReplyLikedBySheet(BuildContext context, ActivityReply reply) {
    if (reply.likes.isEmpty) return;

    AnymeXSheet.custom(
      Builder(
        builder: (sheetContext) {
          final likeCount = reply.likes.length;
          final contentHeight = 70.0 + (likeCount * 90.0) + 16.0;
          final screenHeight = MediaQuery.sizeOf(sheetContext).height;
          final sheetHeight = contentHeight.clamp(220.0, screenHeight * 0.72);
          return SizedBox(
            height: sheetHeight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.favorite, color: Colors.red, size: 20),
                    const SizedBox(width: 8),
                    AnymeXText(
                      context.l10n.likedBy,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: sheetContext.theme.colorScheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    AnymeXText(
                      '${reply.likeCount}',
                      style: TextStyle(
                        fontSize: 14,
                        color: sheetContext.theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: sheetContext.theme.colorScheme.outlineVariant
                      .opaque(0.3, iReallyMeanIt: true),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: reply.likes.length,
                    itemBuilder: (_, index) {
                      final liker = reply.likes[index];
                      return _buildLikerTile(sheetContext, liker);
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
      context,
      showDragHandle: true,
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
                  AnymeXImage(
                    imageUrl: liker.bannerImage!,
                    fit: BoxFit.cover,
                    radius: 0,
                  )
                else
                  Container(
                    color: context.colors.surfaceContainerHigh,
                  ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        context.colors.surfaceContainer
                            .opaque(0.95, iReallyMeanIt: true),
                        context.colors.surfaceContainer
                            .opaque(0.8, iReallyMeanIt: true),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      CommentumAvatar(
                        userId: liker.id.toString(),
                        avatarUrl: liker.avatarUrl,
                        size: 40,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: AnymeXText(
                          liker.name,
                          size: 16,
                          variant: TextVariant.bold,
                          color: context.colors.onSurface,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          isMarquee: true,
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
}
