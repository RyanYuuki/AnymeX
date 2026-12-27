import 'package:anymex/l10n/l10n_extension.dart';
import 'package:intl/intl.dart';
import 'package:anymex/database/comments/model/commentum_role.dart';
import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comment_preloader.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comments_controller.dart';
import 'package:anymex/screens/anime/widgets/comments/mention_autocomplete.dart';
import 'package:anymex/screens/settings/sub_settings/widgets/moderation_action_sheet.dart';
import 'package:anymex/utils/function.dart' hide StringExtensions;
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/policy_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:anymex/widgets/anymex_widgets/linked_accounts_badges.dart';
import 'package:anymex/widgets/anymex_widgets/discord_badge_widget.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/comments_replies_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/comment_input_bar.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/episode_picker_sheet.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/expandable_comment_text.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/user_comments_sheet.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/services/image_upload_service.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/widgets/common/translatable_text.dart';
import 'package:anymex/widgets/common/translation_language_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/screens/profile/profile_page.dart';
import 'package:anymex/screens/profile/user_profile_page.dart';

class CommentSection extends StatefulWidget {
  final Media media;
  final String? scrollToCommentId;
  final bool showInlineInput;
  final bool showHeader;
  final String? controllerTag;

  const CommentSection({
    super.key,
    required this.media,
    this.scrollToCommentId,
    this.showInlineInput = true,
    this.showHeader = true,
    this.controllerTag,
  });

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late CommentSectionController controller;
  String? lastMediaId;

  final Map<String, TextEditingController> _replyControllers = {};
  final Map<String, FocusNode> _replyFocusNodes = {};
  final Map<String, int> _visibleReplyCount = {};
  final Set<String> _collapsedThreads = <String>{};
  final Set<String> _uploadingReplies = <String>{};
  final GlobalKey _targetCommentKey = GlobalKey();
  bool _hasScrolledToTarget = false;

  /// The comments list renders with shrinkWrap + NeverScrollableScrollPhysics
  /// inside the page's CustomScrollView, so scroll notifications never reach
  /// the NotificationListener in build() — they bubble upward from the
  /// scrollable, away from its children. Load-more therefore has to observe
  /// the nearest ancestor Scrollable's position directly.
  ScrollPosition? _ancestorScrollPosition;

  @override
  void initState() {
    super.initState();
    lastMediaId = widget.media.uniqueId;

    if (widget.controllerTag != null) {
      if (Get.isRegistered<CommentSectionController>(tag: widget.controllerTag)) {
        controller = Get.find<CommentSectionController>(tag: widget.controllerTag);
      } else {
        controller = Get.put(
          CommentSectionController(media: widget.media),
          tag: widget.controllerTag,
        );
      }
    } else {
      final preloadedController =
          CommentPreloader.to.getPreloadedController(widget.media.uniqueId);
      if (preloadedController != null) {
        controller = preloadedController;
      } else {
        controller = Get.put(CommentSectionController(media: widget.media),
            tag: widget.media.uniqueId);
      }
    }

    _setupScrollToComment();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachAncestorScrollListener();
  }

  void _attachAncestorScrollListener() {
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _ancestorScrollPosition)) return;
    _ancestorScrollPosition?.removeListener(_onAncestorScroll);
    _ancestorScrollPosition = position;
    position?.addListener(_onAncestorScroll);
  }

  void _onAncestorScroll() {
    final position = _ancestorScrollPosition;
    if (position == null) return;
    if (position.extentAfter < 350 &&
        !controller.isLoadingMore.value &&
        controller.hasMore.value &&
        !controller.isLoading.value) {
      controller.loadMoreComments();
    }
  }

  /// After comments load, scroll to the target comment if specified
  void _setupScrollToComment() {
    if (widget.scrollToCommentId == null || widget.scrollToCommentId!.isEmpty) {
      return;
    }

    ever(controller.isLoading, (isLoading) {
      if (!isLoading &&
          !_hasScrolledToTarget &&
          controller.comments.isNotEmpty) {
        final targetId = widget.scrollToCommentId!;
        final root = _findRootThreadOfComment(targetId, controller.comments);

        // Redesigned UI: depth-1+ replies render inside the replies sheet, so
        // the inline target key can never mount for them — open the thread
        // sheet directly instead of scrolling.
        if (root != null && root.id != targetId) {
          _hasScrolledToTarget = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            CommentsRepliesSheet.show(
              context,
              rootComment: root,
              controller: controller,
              onShowContextMenu: (target) {
                final isOwnComment =
                    target.userId == controller.profile.id?.toString();
                _showCommentContextMenu(context, target, controller,
                    isOwnComment, controller.canModerate());
              },
            );
          });
          return;
        }

        // Auto-expand any collapsed threads that contain the target comment
        _expandThreadForComment(targetId, controller.comments);

        // Wait for the widget tree to rebuild with expanded threads
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollToTargetComment();
        });
      }
    });
  }

  /// Recursively find and expand collapsed threads containing the target comment
  void _expandThreadForComment(String targetId, List<Comment> comments,
      {int depth = 0}) {
    for (final comment in comments) {
      if (comment.id == targetId) return;
      if (comment.replies != null && comment.replies!.isNotEmpty) {
        if (_commentExistsInTree(comment.replies!, targetId)) {
          if (depth >= 3 ||
              _wouldBeCollapsed(comment.replies!, targetId, depth + 1)) {
            setState(() {
              _visibleReplyCount[comment.id] = 3;
            });
          }
          _expandThreadForComment(targetId, comment.replies!, depth: depth + 1);
        }
      }
    }
  }

  bool _commentExistsInTree(List<Comment> comments, String targetId) {
    for (final comment in comments) {
      if (comment.id == targetId) {
        return true;
      }
      if (comment.replies != null &&
          _commentExistsInTree(comment.replies!, targetId)) {
        return true;
      }
    }
    return false;
  }

  /// Returns the top-level comment that contains [targetId] in its reply
  /// tree, or the comment itself when it is top-level. Null when the target
  /// is not present in the currently loaded comments.
  Comment? _findRootThreadOfComment(String targetId, List<Comment> comments) {
    for (final comment in comments) {
      if (comment.id == targetId) return comment;
      if (_commentExistsInTree(comment.replies ?? [], targetId)) {
        return comment;
      }
    }
    return null;
  }

  bool _wouldBeCollapsed(List<Comment> comments, String targetId, int depth) {
    for (final comment in comments) {
      if (comment.id == targetId) {
        // This comment is at depth+1 relative to the current check
        // It would be collapsed if its depth >= 3
        return depth >= 3;
      }
      if (comment.replies != null) {
        if (_commentExistsInTree(comment.replies!, targetId)) {
          return _wouldBeCollapsed(comment.replies!, targetId, depth + 1);
        }
      }
    }
    return false;
  }

  void _scrollToTargetComment() {
    if (_hasScrolledToTarget) return;
    final keyContext = _targetCommentKey.currentContext;
    if (keyContext != null) {
      _hasScrolledToTarget = true;
      Scrollable.ensureVisible(
        keyContext,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        alignment: 0.3,
      );
    }
  }

  @override
  void didUpdateWidget(CommentSection oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.media.uniqueId != oldWidget.media.uniqueId) {
      final wasPreloaded =
          CommentPreloader.to.isPreloaded(oldWidget.media.uniqueId);
      if (!wasPreloaded) {
        Get.delete<CommentSectionController>(tag: oldWidget.media.uniqueId);
      }

      final preloadedController =
          CommentPreloader.to.getPreloadedController(widget.media.uniqueId);
      if (preloadedController != null) {
        controller = preloadedController;
      } else {
        controller = Get.put(CommentSectionController(media: widget.media),
            tag: widget.media.uniqueId);
      }
    }
  }

  FocusNode _getReplyFocusNode(String commentId) {
    return _replyFocusNodes.putIfAbsent(commentId, () => FocusNode());
  }

  @override
  void dispose() {
    _ancestorScrollPosition?.removeListener(_onAncestorScroll);
    for (final c in _replyControllers.values) {
      c.dispose();
    }
    for (final f in _replyFocusNodes.values) {
      f.dispose();
    }
    _replyControllers.clear();
    _replyFocusNodes.clear();
    super.dispose();
  }

  TextEditingController _getReplyController(String commentId) {
    return _replyControllers.putIfAbsent(
        commentId, () => TextEditingController());
  }

  void _handlePostComment() {
    if (!controller.isLoggedIn) {
      snackBar(context.l10n.youNeedToBeLoggedIn);
      return;
    }
    final bool hasAccepted = General.hasAcceptedCommentRules.get<bool>(false);

    if (hasAccepted) {
      controller.addComment();
    } else {
      _showRulesAcceptanceDialog();
    }
  }

  void _showRulesAcceptanceDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: AnymeXText(context.l10n.commentPolicy, maxLines: null),
        content: const AnymeXText(
          'To maintain a safe and friendly community, please read and accept our comment policy before posting.\n\nWe do not tolerate spam, harassment, or offensive content.',
          maxLines: null,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              showPolicySheet(context, PolicyType.commentRules);
            },
            child: AnymeXText(context.l10n.readFullRules, maxLines: null),
          ),
          FilledButton(
            onPressed: () {
              General.hasAcceptedCommentRules.set(true);
              Navigator.pop(context);
              controller.addComment();
            },
            child: AnymeXText(context.l10n.acceptPost, maxLines: null),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 350 &&
            !controller.isLoadingMore.value &&
            controller.hasMore.value &&
            !controller.isLoading.value) {
          controller.loadMoreComments();
        }
        return false;
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer.opaque(0.35, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.onSurface.opaque(0.08, iReallyMeanIt: true),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showHeader) _buildHeader(context, controller),
            if (widget.showInlineInput) ...[
              if (controller.isLoggedIn)
                _buildCommentInput(context, controller)
              else
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  alignment: Alignment.center,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .opaque(0.2, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.onSurface
                          .opaque(0.08, iReallyMeanIt: true),
                      width: 1,
                    ),
                  ),
                  child: AnymeXText(
                    context.l10n.needLoginToComment,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: null,
                  ),
                ),
            ],
            const SizedBox(height: 8),
            _buildCommentsList(context, controller),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodeFilterChip(
      BuildContext context, CommentSectionController controller) {
    final colorScheme = Theme.of(context).colorScheme;
    final isAnime = widget.media.mediaType.name == 'anime';
    final unit = isAnime ? context.l10n.playerEpisode : context.l10n.playerChapter;

    return Obx(() {
      final active = controller.activeTagFilter.value;
      final isFiltered = active != null;
      final formatted = active == null
          ? ''
          : (active % 1 == 0
              ? active.toInt().toString()
              : active.toString());
      final label = isFiltered ? '$unit $formatted' : context.l10n.all;

      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: isFiltered
                ? colorScheme.primary.opaque(0.18, iReallyMeanIt: true)
                : colorScheme.surfaceContainerHighest
                    .opaque(0.35, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                final initial = active?.round() ??
                    (controller.selectedEpisode.value > 0
                        ? controller.selectedEpisode.value
                        : 1);
                final max = controller.knownEpisodeTotal > 0
                    ? controller.knownEpisodeTotal
                    : null;
                final picked = await EpisodePickerSheet.show(
                  context,
                  isAnime: isAnime,
                  initial: initial,
                  max: max,
                );
                if (picked != null) {
                  controller.setTagFilter(picked.toDouble());
                }
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.dialpad_rounded,
                      color: isFiltered
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    AnymeXText(
                      label,
                      size: 12,
                      variant: TextVariant.semiBold,
                      color: isFiltered
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isFiltered) ...[
            const SizedBox(width: 4),
            Material(
              color: colorScheme.surfaceContainerHighest
                  .opaque(0.35, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => controller.setTagFilter(null),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    });
  }

  Widget _buildHeader(
      BuildContext context, CommentSectionController controller) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final formatName =
        StringExtensions(widget.media.mediaType.name).capitalize();

    return Obx(() => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest
                .opaque(0.25, iReallyMeanIt: true),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border(
              bottom: BorderSide(
                color: colorScheme.onSurface.opaque(0.08, iReallyMeanIt: true),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (widget.media.poster.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AnymeXImage(
                        imageUrl: widget.media.poster,
                        width: 40,
                        height: 54,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    AnymeXContainer(
                      width: 40,
                      height: 54,
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      child: Icon(
                        Icons.movie_outlined,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          widget.media.title.isNotEmpty
                              ? widget.media.title
                              : context.l10n.comments,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          size: 15,
                          variant: TextVariant.bold,
                          color: colorScheme.onSurface,
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            AnymeXContainer(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              color:
                                  colorScheme.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              child: AnymeXText(
                                formatName,
                                size: 10.5,
                                variant: TextVariant.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            AnymeXText(
                              controller.totalCommentsCount.value > 0
                                  ? '${controller.totalCommentsCount.value} comments'
                                  : _getTotalCommentCount(controller.comments),
                              color: colorScheme.onSurfaceVariant,
                              size: 12,
                              variant: TextVariant.semiBold,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.showInlineInput) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildSortChip(context, controller),
                    _buildEpisodeFilterChip(context, controller),
                    Material(
                      color: colorScheme.surfaceContainerHighest
                          .opaque(0.35, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => LeaderboardSheet.show(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.emoji_events_outlined,
                                color: colorScheme.primary,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              AnymeXText(
                                context.l10n.leaderboard,
                                size: 12,
                                variant: TextVariant.semiBold,
                                color: colorScheme.onSurface,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Material(
                      color: colorScheme.surfaceContainerHighest
                          .opaque(0.35, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () =>
                            showPolicySheet(context, PolicyType.commentRules),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.assignment_outlined,
                                color: colorScheme.primary,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              AnymeXText(
                                context.l10n.commentRules,
                                size: 12,
                                variant: TextVariant.semiBold,
                                color: colorScheme.onSurface,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Obx(() => Material(
                          color: colorScheme.surfaceContainerHighest
                              .opaque(0.35, iReallyMeanIt: true),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: controller.isRefreshing.value
                                ? null
                                : () => controller.forceRefresh(),
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Center(
                                child: controller.isRefreshing.value
                                    ? SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            colorScheme.primary,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        Icons.refresh_rounded,
                                        size: 17,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                              ),
                            ),
                          ),
                        )),
                  ],
                ),
              ],
            ],
          ),
        ));
  }

  Widget _buildSortChip(
      BuildContext context, CommentSectionController controller) {
    final colorScheme = context.colors;
    final sortOptions = [
      ('newest', context.l10n.sortNewest),
      ('oldest', context.l10n.sortOldest),
      ('top', context.l10n.sortTop),
      ('controversial', context.l10n.sortControversial),
    ];

    return Obx(() {
      final currentSort = controller.currentSort.value;
      final currentLabel =
          sortOptions.firstWhere((s) => s.$1 == currentSort).$2;
      return AnymeXPopupMenuButton<String>(
        title: context.l10n.sort,
        items: [
          for (final s in sortOptions)
            AnymeXMenuItem<String>(
              value: s.$1,
              title: s.$2,
              leadingIcon: currentSort == s.$1
                  ? Icons.check_rounded
                  : Icons.sort_rounded,
              color: currentSort == s.$1 ? colorScheme.primary : null,
            ),
        ],
        onSelected: (sort) {
          if (sort != null) controller.setSort(sort);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.opaque(0.4, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sort_rounded,
                  size: 16, color: colorScheme.onPrimaryContainer),
              const SizedBox(width: 5),
              AnymeXText(
                currentLabel,
                color: colorScheme.onPrimaryContainer,
                size: 12,
                variant: TextVariant.semiBold,
              ),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: 16, color: colorScheme.onPrimaryContainer),
            ],
          ),
        ),
      );
    });
  }

  final Map<String, LayerLink> _mentionLayerLinks = {};
  LayerLink _getMentionLayerLink(String key) {
    return _mentionLayerLinks.putIfAbsent(key, () => LayerLink());
  }

  List<Map<String, dynamic>> _extractLocalUsers(List<Comment> comments) {
    final list = <Map<String, dynamic>>[];
    final seen = <String>{};

    void extract(Comment c) {
      final name = c.username.trim();
      if (!c.deleted &&
          name.isNotEmpty &&
          name.toLowerCase() != '[deleted]' &&
          seen.add(name.toLowerCase())) {
        list.add({
          'username': name,
          'avatar': c.avatarUrl,
          'avatar_decoration': c.avatarDecoration,
        });
      }
      if (c.replies != null && c.replies!.isNotEmpty) {
        for (final reply in c.replies!) {
          extract(reply);
        }
      }
    }

    for (final c in comments) {
      extract(c);
    }
    return list;
  }

  Widget _buildCommentInput(
      BuildContext context, CommentSectionController controller) {
    return CommentInputBar(
      controller: controller,
      focusNode: controller.commentFocusNode,
    );
  }

  Widget _buildTagSelector(
      BuildContext context, CommentSectionController controller) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final quickTags = ['General', 'Spoiler', 'Theory', 'Review'];

    return Obx(() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXText(
            'Tag',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
            maxLines: null,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: quickTags.map((t) {
              final isSelected = controller.tag.value == t;
              return InkWell(
                onTap: () {
                  controller.tag.value = t;
                  controller.tagController.value.text = t;
                },
                borderRadius: BorderRadius.circular(10),
                child: AnymeXContainer(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: isSelected
                      ? colorScheme.primary.opaque(0.15, iReallyMeanIt: true)
                      : colorScheme.surfaceContainerLow.opaque(0.3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? colorScheme.primary.opaque(0.4)
                        : colorScheme.outlineVariant.opaque(0.2),
                    width: 1.5,
                  ),
                  child: AnymeXText(
                    t,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                    size: 13,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    maxLines: null,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller.tagController.value,
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: context.l10n.orTypeCustomTag,
              hintStyle: TextStyle(
                color: colorScheme.onSurfaceVariant.opaque(0.6),
                fontSize: 14,
              ),
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.opaque(0.15),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: colorScheme.outlineVariant.opaque(0.3),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: colorScheme.outlineVariant.opaque(0.3),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: colorScheme.primary.opaque(0.5),
                  width: 1.5,
                ),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildUserAvatar(
      ColorScheme colorScheme, CommentSectionController controller) {
    final deco = Get.isRegistered<CommentumService>()
        ? Get.find<CommentumService>().currentUserDecoration.value
        : null;
    return AnymeXDecoratedAvatar(
      avatarUrl: controller.profile.avatar,
      decorationUrl: (deco?.isNotEmpty == true) ? deco : null,
      size: 40,
    );
  }

  Widget _buildCommentsList(
      BuildContext context, CommentSectionController controller) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Obx(() {
      if (controller.isLoading.value) {
        return AnymeXContainer(
          padding: const EdgeInsets.all(60),
          child: Center(
            child: Column(
              children: [
                ExpressiveLoadingIndicator(
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 20),
                AnymeXText(
                  'Loading comments...',
                  color: colorScheme.onSurfaceVariant,
                  size: 16,
                  variant: TextVariant.semiBold,
                  maxLines: null,
                ),
              ],
            ),
          ),
        );
      }

      if (controller.comments.isEmpty) {
        return AnymeXContainer(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(60),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnymeXContainer(
                padding: const EdgeInsets.all(20),
                shape: BoxShape.circle,
                color: colorScheme.surfaceContainerLow,
                child: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 36,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              AnymeXText(
                'No comments yet',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: null,
              ),
              const SizedBox(height: 8),
              AnymeXText(
                'Start the conversation and share your thoughts!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: null,
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            itemCount: controller.comments.length,
            separatorBuilder: (context, index) => AnymeXContainer(
              height: 1,
              margin: const EdgeInsets.only(left: 48, top: 16, bottom: 16),
              color: colorScheme.outlineVariant.opaque(0.15),
            ),
            itemBuilder: (context, index) {
              return _buildCommentWithReplies(
                  context, controller.comments[index], controller, 0,
                  isParentLocked: false);
            },
          ),
          Obx(() {
            if (controller.isLoadingMore.value) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      AnymeXText(
                        'Loading more comments...',
                        size: 13,
                        color: colorScheme.onSurfaceVariant,
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: null,
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!controller.hasMore.value && controller.comments.isNotEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnymeXContainer(
                        width: 32,
                        height: 1,
                        color: colorScheme.outlineVariant.opaque(0.25),
                      ),
                      const SizedBox(width: 10),
                      AnymeXText(
                        "You're all caught up",
                        size: 12,
                        color: colorScheme.onSurfaceVariant.opaque(0.6),
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: null,
                      ),
                      const SizedBox(width: 10),
                      AnymeXContainer(
                        width: 32,
                        height: 1,
                        color: colorScheme.outlineVariant.opaque(0.25),
                      ),
                    ],
                  ),
                ),
              );
            }
            return const SizedBox.shrink();
          }),
        ],
      );
    });
  }

  String _getTotalCommentCount(List<Comment> comments) {
    int totalComments = comments.length;
    int totalReplies = 0;

    for (final comment in comments) {
      totalReplies += _countReplies(comment);
    }

    final total = totalComments + totalReplies;

    if (total == 1) {
      return Get.context!.l10n.commentsCount(1);
    } else if (totalReplies > 0) {
      return Get.context!.l10n
          .commentsWithRepliesCount('$total', '$totalReplies');
    } else {
      return Get.context!.l10n.commentsCount(total);
    }
  }

  int _countReplies(Comment comment) {
    int replyCount = 0;

    if (comment.replies != null) {
      replyCount += comment.replies!.length;
      for (final reply in comment.replies!) {
        replyCount += _countReplies(reply);
      }
    }

    return replyCount;
  }

  bool _isTargetComment(String commentId) {
    return widget.scrollToCommentId != null &&
        widget.scrollToCommentId!.isNotEmpty &&
        commentId == widget.scrollToCommentId;
  }

  List<Comment> _flattenReplies(Comment comment) {
    final List<Comment> flat = [];
    if (comment.replies == null) return flat;
    for (final reply in comment.replies!) {
      flat.add(reply);
      flat.addAll(_flattenReplies(reply));
    }
    return flat;
  }

  String _formatTimestampShort(String isoString) {
    return CommentSectionController.formatCommentTimestamp(isoString);
  }

  Widget _buildCommentWithReplies(BuildContext context, Comment comment,
      CommentSectionController controller, int depth,
      {bool isParentLocked = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final effectiveLocked = comment.locked == true || isParentLocked;
    final isTarget = _isTargetComment(comment.id);

    // Deleted comments render statically (avoiding Obx with zero subscriptions).
    // If they have replies, the replies section is preserved so users can open the thread.
    if (comment.deleted) {
      final hasReplies = comment.replies != null && comment.replies!.isNotEmpty;
      return Column(
        key: isTarget ? _targetCommentKey : null,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isTarget)
            AnymeXContainer(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: colorScheme.primary.opaque(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colorScheme.primary.opaque(0.3),
              ),
              child: Row(
                children: [
                  Icon(Icons.notifications_active_rounded,
                      size: 14, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  AnymeXText(
                    'Notification Target',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    maxLines: null,
                  ),
                ],
              ),
            ),
          if (comment.pinned == true && depth == 0)
            AnymeXContainer(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: colorScheme.primary.opaque(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colorScheme.primary.opaque(0.2),
              ),
              child: Row(
                children: [
                  Icon(Icons.push_pin_rounded,
                      size: 14, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  AnymeXText(
                    'Pinned',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    maxLines: null,
                  ),
                ],
              ),
            ),
          _buildDeletedComment(context, comment, depth),
          if (hasReplies)
            _buildRepliesSection(context, comment, controller, effectiveLocked,
                depth: depth),
        ],
      );
    }

    return Obx(() => Column(
          key: isTarget ? _targetCommentKey : null,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTarget)
              AnymeXContainer(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: colorScheme.primary.opaque(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colorScheme.primary.opaque(0.3),
                ),
                child: Row(
                  children: [
                    Icon(Icons.notifications_active_rounded,
                        size: 14, color: colorScheme.primary),
                    const SizedBox(width: 6),
                    AnymeXText(
                      'Notification Target',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      maxLines: null,
                    ),
                  ],
                ),
              ),
            if (comment.pinned == true && depth == 0)
              AnymeXContainer(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: colorScheme.primary.opaque(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colorScheme.primary.opaque(0.2),
                ),
                child: Row(
                  children: [
                    Icon(Icons.push_pin_rounded,
                        size: 14, color: colorScheme.primary),
                    const SizedBox(width: 6),
                    AnymeXText(
                      'Pinned',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      maxLines: null,
                    ),
                  ],
                ),
              ),
            _buildCommentItem(context, comment, controller,
                effectiveLocked: effectiveLocked, depth: depth),
            if (widget.showInlineInput &&
                controller.isReplyingTo(comment.id) &&
                !effectiveLocked) ...[
              const SizedBox(height: 8),
              _buildReplyInput(context, comment, controller, depth,
                  isParentLocked: isParentLocked),
            ],
            if (comment.replies != null && comment.replies!.isNotEmpty)
              _buildRepliesSection(
                  context, comment, controller, effectiveLocked),
          ],
        ));
  }

  Widget _buildRepliesSection(BuildContext context, Comment comment,
      CommentSectionController controller, bool effectiveLocked,
      {int depth = 0}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final replies = comment.replies ?? [];
    final totalReplies = _countReplies(comment);
    final isCollapsed = _collapsedThreads.contains(comment.id);

    if (replies.isEmpty) return const SizedBox.shrink();

    if (depth == 0) {
      return Padding(
        padding: const EdgeInsets.only(left: 46, top: 4),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            CommentsRepliesSheet.show(
              context,
              rootComment: comment,
              controller: controller,
              onShowContextMenu: (target) {
                final isOwnComment =
                    target.userId == controller.profile.id?.toString();
                _showCommentContextMenu(context, target, controller,
                    isOwnComment, controller.canModerate());
              },
            );
          },
          child: AnymeXContainer(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            color: colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 4),
                AnymeXText(
                  '$totalReplies ${totalReplies == 1 ? "reply" : "replies"}',
                  size: 12,
                  variant: TextVariant.bold,
                  color: colorScheme.primary,
                  maxLines: null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.only(left: 14, top: 8),
        child: InkWell(
          onTap: () => setState(() => _collapsedThreads.remove(comment.id)),
          borderRadius: BorderRadius.circular(8),
          child: AnymeXContainer(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: colorScheme.surfaceContainerLow.opaque(0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: colorScheme.outlineVariant.opaque(0.2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.unfold_more_rounded,
                    size: 14, color: colorScheme.primary),
                const SizedBox(width: 6),
                AnymeXText(
                  context.l10n.repliesCollapsedCount('$totalReplies'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                  maxLines: null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final visibleCount = _visibleReplyCount[comment.id] ?? (depth >= 2 ? 2 : 4);
    final visibleReplies = replies.take(visibleCount).toList();
    final remainingCount = replies.length - visibleCount;

    // Indentation step clamped for deep nests to prevent narrow columns
    final indentLeft = depth >= 3 ? 4.0 : 10.0;

    return Padding(
      padding: EdgeInsets.only(left: indentLeft, top: 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Vertical thread connector line with tap-to-collapse
            GestureDetector(
              onTap: () => setState(() => _collapsedThreads.add(comment.id)),
              behavior: HitTestBehavior.opaque,
              child: AnymeXContainer(
                width: 18,
                alignment: Alignment.center,
                child: AnymeXContainer(
                  width: 2,
                  color: colorScheme.primary.opaque(0.3),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...visibleReplies.map((reply) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildCommentWithReplies(
                        context,
                        reply,
                        controller,
                        depth + 1,
                        isParentLocked: effectiveLocked,
                      ),
                    );
                  }),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: Row(
                      children: [
                        if (remainingCount > 0) ...[
                          InkWell(
                            onTap: () => setState(() {
                              _visibleReplyCount[comment.id] =
                                  (_visibleReplyCount[comment.id] ?? 4) + 4;
                            }),
                            borderRadius: BorderRadius.circular(8),
                            child: AnymeXContainer(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              color:
                                  colorScheme.surfaceContainerLow.opaque(0.4),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: colorScheme.outlineVariant.opaque(0.2),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnymeXText(
                                    context.l10n.showMoreRepliesCount(
                                        '$remainingCount'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                    maxLines: null,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        InkWell(
                          onTap: () =>
                              setState(() => _collapsedThreads.add(comment.id)),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.remove_circle_outline_rounded,
                                    size: 13,
                                    color: colorScheme.onSurfaceVariant
                                        .opaque(0.7)),
                                const SizedBox(width: 4),
                                AnymeXText(
                                  'Collapse',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant
                                        .opaque(0.7),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _findParentUsername(Comment reply, Comment topLevelComment) {
    if (reply.parentId != null && topLevelComment.replies != null) {
      for (final r in topLevelComment.replies!) {
        if (r.id == reply.parentId.toString()) return r.username;
        if (r.replies != null) {
          for (final rr in r.replies!) {
            if (rr.id == reply.parentId.toString()) return rr.username;
          }
        }
      }
    }
    return topLevelComment.username;
  }

  String? _findParentRole(Comment reply, Comment topLevelComment) {
    if (reply.parentId != null && topLevelComment.replies != null) {
      for (final r in topLevelComment.replies!) {
        if (r.id == reply.parentId.toString()) return r.userRole;
        if (r.replies != null) {
          for (final rr in r.replies!) {
            if (rr.id == reply.parentId.toString()) return rr.userRole;
          }
        }
      }
    }
    return topLevelComment.userRole;
  }

  Widget _buildReplyItem(
      BuildContext context,
      Comment reply,
      CommentSectionController controller,
      String parentUsername,
      bool effectiveLocked,
      {int depth = 0,
      String? parentRole}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSpoiler = reply.tag.toLowerCase().contains('spoiler');
    final isLocked = reply.locked == true || effectiveLocked;
    final isOwnComment = reply.userId == controller.profile.id?.toString();
    final canModerate = controller.canModerate();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            final currentUserId =
                Get.find<ServiceHandler>().profileData.value.id;
            if (reply.userId == currentUserId) {
              navigate(() => const ProfilePage());
            } else {
              navigate(() =>
                  UserProfilePage(userId: int.tryParse(reply.userId) ?? 0));
            }
          },
          child: _buildCommentAvatar(context, reply, size: 28),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: () => _showUserProfileSheet(context, reply),
                            child: AnymeXText(
                              reply.username,
                              color: reply.userRole.hasModRole
                                  ? _getRoleColor(reply.userRole!)
                                  : colorScheme.onSurface,
                              size: 13,
                              variant: TextVariant.bold,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ),
                        if ((reply.badges != null &&
                                reply.badges!.isNotEmpty) ||
                            reply.userRole.hasModRole) ...[
                          const SizedBox(width: 4),
                          DiscordBadgesRow(
                            badges: reply.badges,
                            role: reply.userRole,
                            size: 13.0,
                          ),
                        ],
                        Icon(Icons.arrow_right,
                            size: 18, color: colorScheme.primary),
                        const SizedBox(width: 2),
                        Flexible(
                          child: AnymeXText(
                            parentUsername,
                            color: parentRole.hasModRole
                                ? _getRoleColor(parentRole!)
                                : colorScheme.primary,
                            size: 13,
                            variant: TextVariant.bold,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        if (reply.edited == true) ...[
                          const SizedBox(width: 4),
                          AnymeXText(
                            '(edited)',
                            color: colorScheme.onSurfaceVariant.opaque(0.6),
                            size: 10,
                            fontStyle: FontStyle.italic,
                            maxLines: 1,
                          ),
                        ],
                        const SizedBox(width: 6),
                        AnymeXText(
                          _formatTimestampShort(reply.createdAt),
                          size: 11,
                          color: colorScheme.onSurfaceVariant.opaque(0.6),
                          maxLines: 1,
                        ),
                        if (isLocked) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.lock_rounded,
                              size: 11, color: colorScheme.error),
                        ],
                      ],
                    ),
                  ),
                  if (reply.tag.isNotEmpty && reply.tag != 'General') ...[
                    const SizedBox(width: 8),
                    _buildTag(context, reply.tag),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              GestureDetector(
                onLongPress: () => _showCommentContextMenu(
                    context, reply, controller, isOwnComment, canModerate),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSpoilerText(
                      text: reply.commentText,
                      isSpoiler: isSpoiler,
                      theme: theme,
                      colorScheme: colorScheme,
                      fontSize: 13,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (!isLocked) ...[
                          GestureDetector(
                            onTap: () {
                              if (!controller.isLoggedIn) {
                                snackBar(context.l10n.youNeedToBeLoggedIn2);
                                return;
                              }
                              if (!widget.showInlineInput) {
                                HapticFeedback.lightImpact();
                                controller.setReplyTarget(reply);
                                controller.focusCommentInput();
                              } else {
                                controller.toggleReply(reply.id);
                              }
                            },
                            child: AnymeXText(
                              'Reply',
                              color: colorScheme.onSurfaceVariant,
                              size: 11,
                              variant: TextVariant.semiBold,
                              maxLines: null,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        const Spacer(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildCompactVoteButton(
                              context: context,
                              icon: Icons.arrow_upward_rounded,
                              count: reply.likes,
                              isActive: reply.userVote == 1,
                              isUpvote: true,
                              onTap: () => controller.handleVote(reply, 1),
                              colorScheme: colorScheme,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(999),
                                right: Radius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 2),
                            _buildCompactVoteButton(
                              context: context,
                              icon: Icons.arrow_downward_rounded,
                              count: reply.dislikes,
                              isActive: reply.userVote == -1,
                              isUpvote: false,
                              onTap: () => controller.handleVote(reply, -1),
                              colorScheme: colorScheme,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(4),
                                right: Radius.circular(999),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _showCommentContextMenu(context, reply,
                              controller, isOwnComment, canModerate),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 4),
                            child: Icon(
                              Icons.more_horiz_rounded,
                              size: 14,
                              color: colorScheme.onSurfaceVariant.opaque(0.6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (widget.showInlineInput &&
                  controller.isReplyingTo(reply.id) &&
                  !isLocked) ...[
                const SizedBox(height: 8),
                _buildReplyInput(context, reply, controller, depth,
                    isParentLocked: effectiveLocked),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReplyInput(BuildContext context, Comment comment,
      CommentSectionController controller, int depth,
      {bool isParentLocked = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final replyController = _getReplyController(comment.id);
    final replyFocusNode = _getReplyFocusNode(comment.id);
    final replyLayerLink = _getMentionLayerLink('reply_${comment.id}');

    if (comment.locked == true || isParentLocked) {
      return const SizedBox.shrink();
    }

    return StatefulBuilder(
      builder: (context, setReplyState) {
        final hasText = replyController.text.trim().isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            CompositedTransformTarget(
              link: replyLayerLink,
              child: AnymeXContainer(
                margin: const EdgeInsets.only(left: 16, right: 16),
                padding: const EdgeInsets.all(12),
                color: colorScheme.surfaceContainerLowest.opaque(0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.primary.opaque(0.3, iReallyMeanIt: true),
                  width: 1.5,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.reply_rounded,
                            size: 16, color: colorScheme.primary),
                        const SizedBox(width: 6),
                        AnymeXText(
                          context.l10n.replyingToUsername(comment.username),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: null,
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () {
                            controller.toggleReply(comment.id);
                            replyController.clear();
                          },
                          child: Icon(Icons.close_rounded,
                              size: 18, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: replyController,
                      focusNode: replyFocusNode,
                      maxLines: 3,
                      minLines: 1,
                      inputFormatters: [MarkdownListInputFormatter()],
                      style: TextStyle(
                        color: colorScheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      onChanged: (_) => setReplyState(() {}),
                      decoration: InputDecoration(
                        hintText: context.l10n.writeAReply,
                        hintStyle: TextStyle(
                          color: colorScheme.onSurfaceVariant.opaque(0.5),
                          fontSize: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: colorScheme.outlineVariant.opaque(0.3),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: colorScheme.outlineVariant.opaque(0.3),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: colorScheme.primary.opaque(0.5),
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: context.l10n.attachImage,
                          icon: _uploadingReplies.contains(comment.id)
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.add_photo_alternate_rounded),
                          onPressed: _uploadingReplies.contains(comment.id)
                              ? null
                              : () async {
                                  final l10n = context.l10n;
                                  _uploadingReplies.add(comment.id);
                                  setReplyState(() {});
                                  try {
                                    final outcome = await ImageAttachmentHelper
                                        .pickAndUpload(
                                      onPicked: () =>
                                          snackBar(l10n.uploadingImage),
                                    );
                                    if (outcome != null && mounted) {
                                      ImageAttachmentHelper.insertInto(
                                        replyController,
                                        outcome.url,
                                        ImageEmbedFlavor.comment,
                                        mimeType: outcome.mimeType,
                                      );
                                      setReplyState(() {});
                                    }
                                  } catch (e) {
                                    snackBar(
                                        ImageAttachmentHelper.message(e, l10n));
                                  } finally {
                                    _uploadingReplies.remove(comment.id);
                                    if (mounted) setReplyState(() {});
                                  }
                                },
                        ),
                        Obx(() => FilledButton.tonal(
                              onPressed: controller.isSubmitting.value ||
                                      !hasText
                                  ? null
                                  : () {
                                      controller.addReply(
                                          comment, replyController.text.trim());
                                      replyController.clear();
                                      setReplyState(() {});
                                    },
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: controller.isSubmitting.value
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: ExpressiveLoadingIndicator(),
                                    )
                                  : const AnymeXText(
                                      'Reply',
                                      variant: TextVariant.bold,
                                      size: 13,
                                      maxLines: null,
                                    ),
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            MentionAutocomplete(
              controller: replyController,
              layerLink: replyLayerLink,
              focusNode: replyFocusNode,
              localUsers: _extractLocalUsers(controller.comments),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCommentItem(BuildContext context, Comment comment,
      CommentSectionController controller,
      {bool effectiveLocked = false, int depth = 0}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isSpoiler = comment.tag.toLowerCase().contains('spoiler');
    final isOwnComment = comment.userId == controller.profile.id?.toString();
    final canModerate = controller.canModerate();
    final isLocked = comment.locked == true || effectiveLocked;

    final commentContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _showUserProfileSheet(context, comment),
          child: _buildCommentAvatar(context, comment,
              size: depth == 0 ? 36.0 : (depth == 1 ? 28.0 : 22.0)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: () =>
                                _showUserProfileSheet(context, comment),
                            child: AnymeXText(
                              comment.username,
                              color: comment.userRole.hasModRole
                                  ? _getRoleColor(comment.userRole!)
                                  : colorScheme.onSurface,
                              size: depth == 0 ? 14 : 13,
                              variant: TextVariant.bold,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ),
                        if ((comment.badges != null &&
                                comment.badges!.isNotEmpty) ||
                            comment.userRole.hasModRole) ...[
                          const SizedBox(width: 4),
                          DiscordBadgesRow(
                            badges: comment.badges,
                            role: comment.userRole,
                            size: depth == 0 ? 15.0 : 13.0,
                          ),
                        ],
                        if (comment.edited == true) ...[
                          const SizedBox(width: 4),
                          AnymeXText(
                            '(edited)',
                            color: colorScheme.onSurfaceVariant.opaque(0.6),
                            size: 10,
                            fontStyle: FontStyle.italic,
                            maxLines: 1,
                          ),
                        ],
                        const SizedBox(width: 6),
                        AnymeXText(
                          _formatTimestampShort(comment.createdAt),
                          size: 11,
                          color: colorScheme.onSurfaceVariant.opaque(0.6),
                          maxLines: 1,
                        ),
                        if (isLocked) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.lock_rounded,
                              size: 12, color: colorScheme.error),
                        ],
                      ],
                    ),
                  ),
                  if (comment.tag.isNotEmpty && comment.tag != 'General') ...[
                    const SizedBox(width: 8),
                    _buildTag(context, comment.tag),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              GestureDetector(
                onLongPress: () => _showCommentContextMenu(
                    context, comment, controller, isOwnComment, canModerate),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (comment.commentText.trim().isNotEmpty)
                      TranslatableSynopsis(
                        text: comment.commentText,
                        autoTranslate: TranslationService.autoTranslateComments,
                        contentBuilder: (ctx, text) => _buildSpoilerText(
                          text: text,
                          isSpoiler: isSpoiler,
                          theme: theme,
                          colorScheme: colorScheme,
                          fontSize: 14,
                        ),
                      )
                    else
                      _buildSpoilerText(
                        text: comment.commentText,
                        isSpoiler: isSpoiler,
                        theme: theme,
                        colorScheme: colorScheme,
                        fontSize: 14,
                      ),
                    if (effectiveLocked)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Icon(Icons.lock_rounded,
                                size: 12, color: colorScheme.error),
                            const SizedBox(width: 4),
                            AnymeXText(
                              'Thread is locked',
                              color: colorScheme.error,
                              size: 11,
                              variant: TextVariant.semiBold,
                              maxLines: null,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (!effectiveLocked) ...[
                          Material(
                            color: colorScheme.surfaceContainerHighest
                                .opaque(0.45, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(999),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                if (!controller.isLoggedIn) {
                                  snackBar(context.l10n.youNeedToBeLoggedIn2);
                                  return;
                                }
                                if (!widget.showInlineInput) {
                                  HapticFeedback.lightImpact();
                                  controller.setReplyTarget(comment);
                                  controller.focusCommentInput();
                                } else {
                                  controller.toggleReply(comment.id);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.reply_rounded,
                                      size: 14,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 4),
                                    AnymeXText(
                                      'Reply',
                                      color: colorScheme.onSurfaceVariant,
                                      size: 11.5,
                                      variant: TextVariant.semiBold,
                                      maxLines: null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (isOwnComment) ...[
                          Obx(() {
                            final isEditingThis =
                                controller.activeEditComment.value?.id ==
                                    comment.id;
                            return Material(
                              color: isEditingThis
                                  ? colorScheme.errorContainer
                                      .opaque(0.55, iReallyMeanIt: true)
                                  : colorScheme.surfaceContainerHighest
                                      .opaque(0.45, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(999),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  if (isEditingThis) {
                                    controller.cancelEdit();
                                  } else {
                                    controller.setEditTarget(comment);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  child: AnymeXText(
                                    isEditingThis ? 'Cancel' : 'Edit',
                                    size: 11.5,
                                    variant: TextVariant.semiBold,
                                    color: isEditingThis
                                        ? colorScheme.onErrorContainer
                                        : colorScheme.onSurfaceVariant,
                                    maxLines: null,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                        const Spacer(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildCompactVoteButton(
                              context: context,
                              icon: Icons.arrow_upward_rounded,
                              count: comment.likes,
                              isActive: comment.userVote == 1,
                              isUpvote: true,
                              onTap: () => controller.handleVote(comment, 1),
                              colorScheme: colorScheme,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(999),
                                right: Radius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 2),
                            _buildCompactVoteButton(
                              context: context,
                              icon: Icons.arrow_downward_rounded,
                              count: comment.dislikes,
                              isActive: comment.userVote == -1,
                              isUpvote: false,
                              onTap: () => controller.handleVote(comment, -1),
                              colorScheme: colorScheme,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(4),
                                right: Radius.circular(999),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: colorScheme.surfaceContainerHighest
                              .opaque(0.4, iReallyMeanIt: true),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _showCommentContextMenu(
                                context,
                                comment,
                                controller,
                                isOwnComment,
                                canModerate),
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: Icon(
                                Icons.more_horiz_rounded,
                                size: 16,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final commentum = Get.isRegistered<CommentumService>()
        ? Get.find<CommentumService>()
        : null;
    final hasNameplate = (commentum?.renderNameplates.value ?? true) &&
        comment.nameplateTheme != null &&
        comment.nameplateTheme!.trim().isNotEmpty;

    final cardRadius = BorderRadius.circular(depth == 0 ? 22 : 18);

    if (hasNameplate) {
      String nameplateImg = comment.nameplateTheme!.trim();
      if (nameplateImg.endsWith('.webm')) {
        nameplateImg = nameplateImg
            .replaceAll('asset.webm', 'static.png')
            .replaceAll('.webm', '.png');
      }

      return AnymeXContainer(
        margin: const EdgeInsets.symmetric(vertical: 4),
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: cardRadius,
          image: DecorationImage(
            image: CachedNetworkImageProvider(nameplateImg),
            fit: BoxFit.cover,
          ),
          border: Border.all(
            color: Colors.white.withOpacity(0.14),
            width: 0.8,
          ),
        ),
        child: AnymeXContainer(
          padding: EdgeInsets.all(depth == 0 ? 14 : 12),
          color: Colors.black.withOpacity(0.55),
          child: commentContent,
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: EdgeInsets.all(depth == 0 ? 14 : 12),
      decoration: BoxDecoration(
        color: depth == 0
            ? colorScheme.surfaceContainerHigh
                .opaque(0.45, iReallyMeanIt: true)
            : colorScheme.surfaceContainer
                .opaque(0.38, iReallyMeanIt: true),
        borderRadius: cardRadius,
        border: Border.all(
          color: colorScheme.outlineVariant.opaque(0.16, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      child: commentContent,
    );
  }

  Widget _buildCompactVoteButton({
    required BuildContext context,
    required IconData icon,
    required int count,
    required bool isActive,
    required bool isUpvote,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
    required BorderRadius borderRadius,
  }) {
    final activeBg = isUpvote ? colorScheme.primary : colorScheme.tertiary;
    final activeFg = isUpvote ? colorScheme.onPrimary : colorScheme.onTertiary;
    final bgColor = isActive
        ? activeBg
        : colorScheme.surfaceContainerHighest.opaque(0.45, iReallyMeanIt: true);
    final fgColor = isActive ? activeFg : colorScheme.onSurfaceVariant;

    return Material(
      color: bgColor,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: fgColor,
              ),
              const SizedBox(width: 4),
              AnymeXText(
                count > 999
                    ? '${(count / 1000).toStringAsFixed(1)}k'
                    : '$count',
                size: 11.5,
                variant: TextVariant.bold,
                color: fgColor,
                maxLines: null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeletedComment(
      BuildContext context, Comment comment, int depth) {
    final colorScheme = context.colors;
    final isCompact = depth >= 2;
    final avatarSize = isCompact ? 28.0 : 40.0;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: isCompact ? 4.0 : 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AnymeXContainer(
            width: avatarSize,
            height: avatarSize,
            shape: BoxShape.circle,
            color: colorScheme.surfaceContainerHighest.opaque(0.4),
            border: Border.all(
              color: colorScheme.outlineVariant.opaque(0.2),
              width: 0.8,
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              size: avatarSize * 0.5,
              color: colorScheme.onSurfaceVariant.opaque(0.5),
            ),
          ),
          SizedBox(width: isCompact ? 8 : 12),
          Expanded(
            child: AnymeXText(
              '[This comment was deleted]',
              color: colorScheme.onSurfaceVariant.opaque(0.5),
              size: isCompact ? 12.0 : 13.5,
              fontStyle: FontStyle.italic,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentAvatar(BuildContext context, Comment comment,
      {double size = 40}) {
    return AnymeXDecoratedAvatar(
      avatarUrl: comment.avatarUrl,
      decorationUrl: comment.avatarDecoration,
      size: size,
    );
  }

  Color _getRoleColor(String role) {
    return CommentumRoleConfig.getRoleColor(context, role);
  }

  void _showCommentContextMenu(
      BuildContext context,
      Comment comment,
      CommentSectionController controller,
      bool isOwnComment,
      bool canModerate) {
    FocusManager.instance.primaryFocus?.unfocus();
    final colorScheme = Theme.of(context).colorScheme;

    AnymeXSheet.custom(
      Builder(
        builder: (ctx) {
          final generalItems = <(String, IconData, Color?, VoidCallback)>[
            (
              context.l10n.copy,
              Icons.copy_rounded,
              null,
              () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: comment.commentText));
                snackBar(context.l10n.commentCopiedToClipboard);
              },
            ),
            (
              context.l10n.translate,
              Icons.translate_rounded,
              null,
              () async {
                Navigator.pop(ctx);
                var lang = TranslationService.targetLanguage;
                if (lang.isEmpty) {
                  final picked = await showTranslationLanguagePicker(
                    context,
                    allowOff: false,
                  );
                  if (picked == null || picked.isEmpty) return;
                  lang = picked;
                }
                try {
                  final translated = await TranslationService.instance
                      .translate(comment.commentText, to: lang);
                  if (!context.mounted) return;
                  showDialog(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: AnymeXText(
                        dCtx.l10n.translatedLang(
                          TranslationService.languageName(lang),
                        ),
                        variant: TextVariant.bold,
                        maxLines: null,
                      ),
                      content: SingleChildScrollView(
                        child: SelectableText(translated),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.pop(dCtx);
                            showTranslationLanguagePicker(
                              context,
                              allowOff: false,
                            );
                          },
                          child: AnymeXText(dCtx.l10n.changeLanguage),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx),
                          child: AnymeXText(dCtx.l10n.close),
                        ),
                      ],
                    ),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  snackBar(context.l10n.translationFailed(e.toString()));
                }
              },
            ),
            if (isOwnComment)
              (
                context.l10n.delete,
                Icons.delete_outline_rounded,
                colorScheme.error,
                () {
                  Navigator.pop(ctx);
                  _showDeleteDialog(context, comment, controller);
                },
              ),
            if (!isOwnComment)
              (
                context.l10n.report,
                Icons.flag_outlined,
                colorScheme.error,
                () {
                  Navigator.pop(ctx);
                  _showReportDialog(context, comment, controller);
                },
              ),
            if (canModerate && !isOwnComment)
              (
                context.l10n.delete,
                Icons.delete_outline_rounded,
                colorScheme.error,
                () {
                  Navigator.pop(ctx);
                  _showReasonDialog(
                    context: context,
                    title: context.l10n.deleteComment,
                    isDestructive: true,
                    onConfirm: (reason) {
                      controller.deleteComment(comment);
                    },
                  );
                },
              ),
          ];

          final modItems = <(String, IconData, Color?, VoidCallback)>[
            if (canModerate) ...[
              (
                comment.pinned == true
                    ? context.l10n.unpinComment
                    : context.l10n.pinComment,
                comment.pinned == true
                    ? Icons.push_pin_outlined
                    : Icons.push_pin_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _showReasonDialog(
                    context: context,
                    title: comment.pinned == true
                        ? context.l10n.unpinComment
                        : context.l10n.pinComment,
                    onConfirm: (reason) {
                      controller.moderateComment(
                        comment: comment,
                        action: comment.pinned == true
                            ? 'unpin_comment'
                            : 'pin_comment',
                        reason: reason,
                      );
                    },
                  );
                },
              ),
              (
                comment.locked == true
                    ? context.l10n.unlockThread
                    : context.l10n.lockThread,
                comment.locked == true
                    ? Icons.lock_open_rounded
                    : Icons.lock_outline_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _showReasonDialog(
                    context: context,
                    title: comment.locked == true
                        ? context.l10n.unlockThread
                        : context.l10n.lockThread,
                    onConfirm: (reason) {
                      controller.moderateComment(
                        comment: comment,
                        action: comment.locked == true
                            ? 'unlock_thread'
                            : 'lock_thread',
                        reason: reason,
                      );
                    },
                  );
                },
              ),
            ],
          ];

          final userModItems = <(String, IconData, Color?, VoidCallback)>[
            if (canModerate && !isOwnComment) ...[
              (
                context.l10n.warnUser,
                Icons.warning_amber_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.warn);
                },
              ),
              (
                context.l10n.muteUser,
                Icons.volume_off_outlined,
                null,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.mute);
                },
              ),
              (
                context.l10n.banUser,
                Icons.block_rounded,
                colorScheme.error,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.ban);
                },
              ),
              (
                context.l10n.shadowBanUser,
                Icons.visibility_off_outlined,
                colorScheme.error,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.shadowBan);
                },
              ),
              (
                context.l10n.unmuteUser,
                Icons.volume_up_outlined,
                null,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.unmute);
                },
              ),
              (
                context.l10n.unbanUser,
                Icons.check_circle_outline_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _openUserModeration(comment, ModerationActionType.unban);
                },
              ),
              (
                context.l10n.userInfo,
                Icons.person_outline_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _showUserInfoDialog(context, comment.userId, controller);
                },
              ),
              (
                context.l10n.userHistory,
                Icons.history_rounded,
                null,
                () {
                  Navigator.pop(ctx);
                  _showUserHistoryDialog(context, comment.userId, controller);
                },
              ),
            ],
          ];

          Widget buildMenuGroup(
              List<(String, IconData, Color?, VoidCallback)> items) {
            return AnymeXTileBuilder<(String, IconData, Color?, VoidCallback)>(
              items: items,
              isSelection: false,
              showChevron: (_) => false,
              getTitle: (item) => item.$1,
              getIcon: (item) => item.$2,
              onItemPressed: (item) => item.$4(),
            );
          }

          return SafeArea(
            top: false,
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: AnymeXContainer(
                      width: 36,
                      height: 4,
                      color: colorScheme.outlineVariant
                          .opaque(0.45, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      M3EShapeContainer(
                        kind: getAppAccentShapeKind(),
                        width: 40,
                        height: 40,
                        color: colorScheme.primaryContainer,
                        child: Center(
                          child: Icon(
                            Icons.more_horiz_rounded,
                            color: colorScheme.onPrimaryContainer,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(
                              comment.username,
                              size: 16,
                              variant: TextVariant.bold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            AnymeXText(
                              comment.tag,
                              size: 11.5,
                              color: colorScheme.onSurfaceVariant,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  buildMenuGroup(generalItems),
                  if (modItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    buildMenuGroup(modItems),
                  ],
                  if (userModItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    buildMenuGroup(userModItems),
                  ],
                ],
              ),
            ),
          );
        },
      ),
      context,
    );
  }

  Widget _buildTextMenuOption({
    required BuildContext context,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final itemColor = isDestructive ? colorScheme.error : colorScheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: AnymeXText(
                  label,
                  color: itemColor,
                  size: 14,
                  variant: TextVariant.semiBold,
                  maxLines: null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditDialog(BuildContext context, Comment comment,
      CommentSectionController controller) {
    final TextEditingController editController =
        TextEditingController(text: comment.commentText);
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: AnymeXContainer(
          borderRadius: BorderRadius.circular(24),
          color: colorScheme.surfaceContainerHigh,
          border: Border.all(
            color: colorScheme.outlineVariant.withOpacity(0.2),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnymeXContainer(
                    width: 40,
                    height: 40,
                    borderRadius: BorderRadius.circular(12),
                    color: colorScheme.primary.withOpacity(0.12),
                    child: Center(
                      child: Icon(Icons.edit_outlined,
                          color: colorScheme.primary, size: 22),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: AnymeXText(
                      'Edit Comment',
                      size: 18,
                      variant: TextVariant.bold,
                      maxLines: null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: editController,
                maxLines: 5,
                minLines: 2,
                decoration: InputDecoration(
                  hintText: context.l10n.editYourComment,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: AnymeXText(context.l10n.actionCancel,
                        color: colorScheme.onSurfaceVariant, maxLines: null),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      if (editController.text.trim().isNotEmpty) {
                        controller.editComment(
                            comment, editController.text.trim());
                        Navigator.pop(dialogCtx);
                      }
                    },
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: AnymeXText(context.l10n.actionSave, maxLines: null),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, Comment comment,
      CommentSectionController controller) {
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: AnymeXContainer(
          borderRadius: BorderRadius.circular(24),
          color: colorScheme.surfaceContainerHigh,
          border: Border.all(
            color: colorScheme.outlineVariant.withOpacity(0.2),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnymeXContainer(
                    width: 40,
                    height: 40,
                    borderRadius: BorderRadius.circular(12),
                    color: colorScheme.error.withOpacity(0.12),
                    child: Center(
                      child: Icon(Icons.delete_outline_rounded,
                          color: colorScheme.error, size: 22),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: AnymeXText(
                      'Delete Comment',
                      size: 18,
                      variant: TextVariant.bold,
                      maxLines: null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AnymeXText(
                'Are you sure you want to delete this comment? This action cannot be undone.',
                color: colorScheme.onSurfaceVariant,
                size: 14,
                maxLines: null,
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: AnymeXText(context.l10n.actionCancel,
                        color: colorScheme.onSurfaceVariant, maxLines: null),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      controller.deleteComment(comment);
                      Navigator.pop(dialogCtx);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child:
                        AnymeXText(context.l10n.actionDelete, maxLines: null),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReportDialog(BuildContext context, Comment comment,
      CommentSectionController controller) {
    final notesController = TextEditingController();
    final selectedReason = RxnString();
    final colorScheme = Theme.of(context).colorScheme;
    final reasons = <(String, String, IconData)>[
      ('spam', context.l10n.spam, Icons.mark_email_read_outlined),
      ('offensive', context.l10n.offensive, Icons.sentiment_very_dissatisfied_rounded),
      ('harassment', context.l10n.harassment, Icons.warning_amber_rounded),
      ('spoiler', context.l10n.spoiler, Icons.visibility_off_outlined),
      ('nsfw', 'NSFW', Icons.no_adult_content_rounded),
      ('off_topic', context.l10n.offTopic, Icons.topic_outlined),
      ('other', context.l10n.other, Icons.more_horiz_rounded),
    ];

    AnymeXSheet.custom(
      Builder(
        builder: (sheetCtx) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: AnymeXContainer(
                    width: 40,
                    height: 4,
                    color: colorScheme.outlineVariant
                        .opaque(0.45, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    M3EShapeContainer(
                      kind: getAppAccentShapeKind(),
                      width: 44,
                      height: 44,
                      color: colorScheme.errorContainer,
                      child: Center(
                        child: Icon(
                          Icons.flag_rounded,
                          color: colorScheme.onErrorContainer,
                          size: 21,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            context.l10n.report,
                            size: 19,
                            variant: TextVariant.bold,
                          ),
                          AnymeXText(
                            context.l10n.selectReportCommentReason,
                            size: 12,
                            color: colorScheme.onSurfaceVariant,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Obx(() {
                  final current = selectedReason.value;
                  final selectedItem = current != null
                      ? reasons.firstWhere(
                          (r) => r.$1 == current,
                          orElse: () => reasons.first,
                        )
                      : null;
                  return AnymeXPopupMenuButton<String>(
                    title: context.l10n.reason,
                    items: [
                      for (final r in reasons)
                        AnymeXMenuItem<String>(
                          value: r.$1,
                          title: r.$2,
                          leadingIcon: current == r.$1
                              ? Icons.check_rounded
                              : r.$3,
                          color: current == r.$1 ? colorScheme.error : null,
                        ),
                    ],
                    onSelected: (value) {
                      if (value != null) selectedReason.value = value;
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selectedItem?.$3 ?? Icons.flag_outlined,
                            size: 20,
                            color: selectedItem != null
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AnymeXText(
                              selectedItem?.$2 ?? context.l10n.reason,
                              size: 14.5,
                              variant: selectedItem != null
                                  ? TextVariant.semiBold
                                  : TextVariant.regular,
                              color: selectedItem != null
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: context.l10n.additionalNotesOptional,
                    filled: true,
                    fillColor: colorScheme.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => Navigator.pop(sheetCtx),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        child: AnymeXText(
                          context.l10n.actionCancel,
                          size: 14.5,
                          variant: TextVariant.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Obx(() {
                        final canSubmit = selectedReason.value != null;
                        return FilledButton(
                          onPressed: canSubmit
                              ? () {
                                  controller.reportComment(
                                    comment,
                                    selectedReason.value!,
                                    notes: notesController.text.trim(),
                                  );
                                  Navigator.pop(sheetCtx);
                                }
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.error,
                            foregroundColor: colorScheme.onError,
                            minimumSize: const Size.fromHeight(50),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: AnymeXText(
                            context.l10n.report,
                            size: 14.5,
                            variant: TextVariant.bold,
                            color: colorScheme.onError,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      context,
    );
  }

  void _showModerationSheet(BuildContext context, Comment comment,
      CommentSectionController controller,
      {bool isOwnComment = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return AnymeXContainer(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: AnymeXContainer(
                  width: 40,
                  height: 4,
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              AnymeXText(
                'Moderate Comment',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                maxLines: null,
              ),
              const SizedBox(height: 8),
              AnymeXContainer(
                padding: const EdgeInsets.all(12),
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                child: AnymeXText(
                  '"${comment.commentText}"',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
              const SizedBox(height: 16),
              _buildModAction(
                context: context,
                icon: comment.pinned == true
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                label: comment.pinned == true
                    ? context.l10n.unpinComment
                    : context.l10n.pinComment,
                color: colorScheme.primary,
                onTap: () {
                  Navigator.pop(context);
                  _showReasonDialog(
                    context: context,
                    title: comment.pinned == true
                        ? context.l10n.unpinComment
                        : context.l10n.pinComment,
                    onConfirm: (reason) {
                      controller.moderateComment(
                        comment: comment,
                        action: comment.pinned == true
                            ? 'unpin_comment'
                            : 'pin_comment',
                        reason: reason,
                      );
                    },
                  );
                },
              ),
              _buildModAction(
                context: context,
                icon: comment.locked == true
                    ? Icons.lock_rounded
                    : Icons.lock_open_rounded,
                label: comment.locked == true
                    ? context.l10n.unlockThread
                    : context.l10n.lockThread,
                color: comment.locked == true
                    ? colorScheme.primary
                    : colorScheme.error,
                onTap: () {
                  Navigator.pop(context);
                  _showReasonDialog(
                    context: context,
                    title: comment.locked == true
                        ? context.l10n.unlockThread
                        : context.l10n.lockThread,
                    onConfirm: (reason) {
                      controller.moderateComment(
                        comment: comment,
                        action: comment.locked == true
                            ? 'unlock_thread'
                            : 'lock_thread',
                        reason: reason,
                      );
                    },
                  );
                },
              ),
              if (!isOwnComment) ...[
                _buildModAction(
                  context: context,
                  icon: Icons.delete_forever_rounded,
                  label: context.l10n.deleteCommentMod,
                  color: colorScheme.error,
                  onTap: () {
                    Navigator.pop(context);
                    _showReasonDialog(
                      context: context,
                      title: context.l10n.deleteComment,
                      isDestructive: true,
                      onConfirm: (reason) {
                        controller.deleteComment(comment);
                      },
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDivider(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Divider(
        color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.3),
        height: 1,
      ),
    );
  }

  Widget _buildModAction({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            AnymeXContainer(
              width: 40,
              height: 40,
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            AnymeXText(
              label,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
              maxLines: null,
            ),
          ],
        ),
      ),
    );
  }

  void _showReasonDialog({
    required BuildContext context,
    required String title,
    required Function(String reason) onConfirm,
    bool isDestructive = false,
  }) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: AnymeXText(title, maxLines: null),
        content: TextField(
          controller: reasonController,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            labelText: context.l10n.reason,
            hintText: context.l10n.provideAReasonForThisAction,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: AnymeXText(context.l10n.actionCancel, maxLines: null),
          ),
          FilledButton(
            onPressed: () {
              if (reasonController.text.trim().isNotEmpty) {
                onConfirm(reasonController.text.trim());
                Navigator.pop(context);
                HapticFeedback.lightImpact();
              }
            },
            style: isDestructive
                ? FilledButton.styleFrom(
                    backgroundColor: context.colors.error,
                    foregroundColor: context.colors.onError,
                  )
                : null,
            child: AnymeXText(
                isDestructive
                    ? context.l10n.actionDelete
                    : context.l10n.actionConfirm,
                maxLines: null),
          ),
        ],
      ),
    );
  }

  void _showUserManagementSheet(BuildContext context, Comment comment,
      CommentSectionController controller) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return AnymeXContainer(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: AnymeXContainer(
                  width: 40,
                  height: 4,
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              if (comment.bannerUrl != null &&
                  comment.bannerUrl!.trim().isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AnymeXContainer(
                    height: 90,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      image: DecorationImage(
                        image: CachedNetworkImageProvider(comment.bannerUrl!),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  AnymeXDecoratedAvatar(
                    avatarUrl: comment.avatarUrl,
                    decorationUrl: comment.avatarDecoration,
                    size: 48,
                    decorationScale: 1.25,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: AnymeXText(
                                comment.username,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (comment.linkedAccounts?.isNotEmpty == true) ...[
                              const SizedBox(width: 6),
                              LinkedAccountsBadges(
                                linkedAccounts: comment.linkedAccounts,
                                fontSize: 9.5,
                              ),
                            ],
                          ],
                        ),
                        AnymeXText(
                          'ID: ${comment.userId}',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                          maxLines: null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AnymeXText(
                'User Actions',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                    ),
                maxLines: null,
              ),
              const SizedBox(height: 8),
              _buildModAction(
                context: context,
                icon: Icons.warning_rounded,
                label: context.l10n.warnUser,
                color: Colors.orange,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.warn);
                },
              ),
              _buildModAction(
                context: context,
                icon: Icons.volume_off_rounded,
                label: context.l10n.muteUser,
                color: Colors.amber,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.mute);
                },
              ),
              _buildModAction(
                context: context,
                icon: Icons.block_rounded,
                label: context.l10n.banUser,
                color: colorScheme.error,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.ban);
                },
              ),
              _buildModAction(
                context: context,
                icon: Icons.visibility_off_rounded,
                label: context.l10n.shadowBanUser,
                color: Colors.purple,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.shadowBan);
                },
              ),
              const SizedBox(height: 8),
              _buildDivider(context),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: AnymeXText(
                  'Restore Actions',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Colors.teal,
                      ),
                  maxLines: null,
                ),
              ),
              _buildModAction(
                context: context,
                icon: Icons.check_circle_rounded,
                label: context.l10n.unbanUser,
                color: Colors.teal,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.unban);
                },
              ),
              _buildModAction(
                context: context,
                icon: Icons.notifications_active_rounded,
                label: context.l10n.unmuteUser,
                color: Colors.teal,
                onTap: () {
                  Navigator.pop(context);
                  _openUserModeration(comment, ModerationActionType.unmute);
                },
              ),
              const SizedBox(height: 8),
              _buildDivider(context),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: AnymeXText(
                  'Info',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurfaceVariant,
                      ),
                  maxLines: null,
                ),
              ),
              _buildModAction(
                context: context,
                icon: Icons.info_rounded,
                label: context.l10n.viewUserInfo,
                color: colorScheme.primary,
                onTap: () {
                  Navigator.pop(context);
                  _showUserInfoDialog(context, comment.userId, controller);
                },
              ),
              _buildModAction(
                context: context,
                icon: Icons.history_rounded,
                label: context.l10n.viewUserHistory,
                color: colorScheme.primary,
                onTap: () {
                  Navigator.pop(context);
                  _showUserHistoryDialog(context, comment.userId, controller);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _openUserModeration(Comment comment, ModerationActionType actionType) {
    AnymeXModerationActionSheet.show(
      context,
      targetUserId: comment.userId,
      targetUsername: comment.username,
      targetAvatar: comment.avatarUrl,
      targetDecoration: comment.avatarDecoration,
      targetRole: comment.userRole,
      initialAction: actionType,
      onConfirm: ({
        required String action,
        required String reason,
        int? duration,
        bool shadowBan = false,
      }) async {
        await controller.manageUser(
          targetUserId: comment.userId,
          action: action,
          reason: reason,
          duration: duration,
          shadowBan: shadowBan,
        );
        return true;
      },
    );
  }

  void _showUserInfoDialog(BuildContext context, String userId,
      CommentSectionController controller) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: AnymeXText(context.l10n.userInfo, maxLines: null),
        content: FutureBuilder(
          future: controller.getUserInfoFromDb(userId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: ExpressiveLoadingIndicator(),
                ),
              );
            }

            if (!snapshot.hasData || snapshot.data == null) {
              return AnymeXText(context.l10n.failedToLoadUserInfo,
                  maxLines: null);
            }

            final data = snapshot.data!;
            final users = data['users'] as List<dynamic>? ?? [];
            if (users.isEmpty) {
              return AnymeXText(context.l10n.noUserDataFound, maxLines: null);
            }

            final user = users.first as Map<String, dynamic>;
            final isBanned = user['banned']?.toString() == 'true' ||
                user['commentum_user_banned']?.toString() == 'true';
            final isMuted = user['muted']?.toString() == 'true' ||
                user['commentum_user_muted']?.toString() == 'true';
            final isShadowBanned =
                user['shadow_banned']?.toString() == 'true' ||
                    user['commentum_user_shadow_banned']?.toString() == 'true';
            final username = user['username']?.toString() ??
                user['commentum_username']?.toString() ??
                'Unknown';
            final avatar = user['avatar']?.toString() ??
                user['commentum_user_avatar']?.toString();
            final decoration = user['avatar_decoration']?.toString() ??
                user['commentum_user_avatar_decoration']?.toString();
            final role = user['role']?.toString() ??
                user['commentum_user_role']?.toString() ??
                'user';
            final warnings = user['warnings']?.toString() ??
                user['commentum_user_warnings']?.toString() ??
                '0';
            final mutedUntil = user['muted_until']?.toString() ??
                user['commentum_user_muted_until']?.toString();
            final notes = user['notes']?.toString() ??
                user['commentum_user_notes']?.toString();
            final clientType = user['client_type']?.toString() ??
                user['commentum_client_type']?.toString() ??
                '';
            final createdAt = user['created_at']?.toString() ?? '';
            final colorScheme = Theme.of(context).colorScheme;

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Column(
                      children: [
                        AnymeXDecoratedAvatar(
                          avatarUrl: avatar,
                          decorationUrl: decoration,
                          size: 64,
                        ),
                        const SizedBox(height: 10),
                        AnymeXText(
                          username,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                          maxLines: null,
                        ),
                        const SizedBox(height: 4),
                        AnymeXContainer(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          color: _getRoleColor(role).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _getRoleColor(role).withOpacity(0.3),
                          ),
                          child: AnymeXText(
                            role.toUpperCase(),
                            color: _getRoleColor(role),
                            size: 11,
                            variant: TextVariant.bold,
                            maxLines: null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  _buildInfoRow(context.l10n.userIdLabel, userId),
                  if (clientType.isNotEmpty)
                    _buildInfoRow(
                        context.l10n.clientLabel, clientType.toUpperCase()),
                  _buildInfoRow(
                      context.l10n.statusBanned, isBanned ? 'Yes' : 'No'),
                  _buildInfoRow(context.l10n.statusShadowBanned,
                      isShadowBanned ? 'Yes' : 'No'),
                  _buildInfoRow(
                      context.l10n.statusMuted, isMuted ? 'Yes' : 'No'),
                  _buildInfoRow(context.l10n.warningsLabel, warnings),
                  if (mutedUntil != null &&
                      mutedUntil.isNotEmpty &&
                      mutedUntil != 'null')
                    _buildInfoRow(context.l10n.mutedUntilLabel,
                        _formatTimestamp(mutedUntil)),
                  if (createdAt.isNotEmpty && createdAt != 'null')
                    _buildInfoRow(
                        context.l10n.joinedLabel, _formatTimestamp(createdAt)),
                  if (notes != null && notes.isNotEmpty && notes != 'null')
                    _buildInfoRow(context.l10n.notesLabel, notes),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        _showUserHistoryDialog(context, userId, controller);
                      },
                      icon: const Icon(Icons.history, size: 18),
                      label:
                          AnymeXText(context.l10n.viewHistory, maxLines: null),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.primary,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: AnymeXText(context.l10n.actionClose, maxLines: null),
          ),
        ],
      ),
    );
  }

  void _showUserCommentsSheet(BuildContext context, Comment comment,
      CommentSectionController controller) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final colorScheme = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.85,
          expand: false,
          builder: (context, scrollController) {
            return AnymeXContainer(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              color: colorScheme.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              child: Column(
                children: [
                  Center(
                    child: AnymeXContainer(
                      width: 40,
                      height: 4,
                      color: colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      AnymeXDecoratedAvatar(
                        avatarUrl: comment.avatarUrl,
                        decorationUrl: comment.avatarDecoration,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnymeXText(
                          context.l10n.usersComments(comment.username),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                          maxLines: null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: FutureBuilder(
                      future: controller.getUserHistoryFromDb(comment.userId),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: ExpressiveLoadingIndicator(),
                            ),
                          );
                        }

                        if (!snapshot.hasData || snapshot.data == null) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline,
                                    size: 40, color: Colors.grey),
                                const SizedBox(height: 8),
                                AnymeXText(context.l10n.failedToLoadComments,
                                    maxLines: null),
                              ],
                            ),
                          );
                        }

                        final data = snapshot.data!;
                        final history = data['history'] as List<dynamic>? ?? [];

                        final comments = history.where((e) {
                          final action = (e as Map<String, dynamic>)['action']
                                  ?.toString() ??
                              '';
                          return action == 'comment';
                        }).toList();

                        if (comments.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.comment_outlined,
                                    size: 40, color: Colors.grey),
                                const SizedBox(height: 8),
                                AnymeXText(context.l10n.noCommentsFound,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w500),
                                    maxLines: null),
                              ],
                            ),
                          );
                        }

                        return ListView.separated(
                          controller: scrollController,
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.of(context).viewInsets.bottom,
                          ),
                          itemCount: comments.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final entry =
                                comments[index] as Map<String, dynamic>;
                            final content = entry['content']?.toString() ?? '';
                            final mediaTitle =
                                entry['media_title']?.toString() ?? '';
                            final timestamp =
                                entry['created_at']?.toString() ?? '';
                            final deleted = entry['deleted'] == true;

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (deleted)
                                        AnymeXContainer(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          color: colorScheme.error
                                              .withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          child: AnymeXText(
                                              context.l10n.deleted2,
                                              color: colorScheme.error,
                                              size: 10,
                                              variant: TextVariant.bold,
                                              maxLines: null),
                                        )
                                      else
                                        AnymeXContainer(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          color: colorScheme.primary
                                              .withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          child: AnymeXText(
                                              context.l10n.comment,
                                              color: colorScheme.primary,
                                              size: 10,
                                              variant: TextVariant.bold,
                                              maxLines: null),
                                        ),
                                      const Spacer(),
                                      if (timestamp.isNotEmpty)
                                        AnymeXText(
                                          _formatTimestamp(timestamp),
                                          color: colorScheme.onSurfaceVariant,
                                          size: 10,
                                          maxLines: null,
                                        ),
                                    ],
                                  ),
                                  if (content.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    AnymeXText(
                                      content,
                                      size: 13,
                                      color: deleted
                                          ? colorScheme.onSurfaceVariant
                                              .withOpacity(0.5)
                                          : colorScheme.onSurface,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  if (mediaTitle.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(Icons.movie_outlined,
                                            size: 12,
                                            color: colorScheme.primary),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: AnymeXText(
                                            'On: $mediaTitle',
                                            size: 11,
                                            color: colorScheme.primary,
                                            variant: TextVariant.semiBold,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        );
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

  void _showUserProfileSheet(BuildContext context, Comment comment) {
    if (!context.mounted) return;
    UserCommentsSheet.show(
      context,
      comment: comment,
      controller: controller,
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: AnymeXText(
              label,
              size: 13,
              variant: TextVariant.semiBold,
              maxLines: null,
            ),
          ),
          Expanded(
            child: AnymeXText(
              value,
              size: 13,
              maxLines: null,
            ),
          ),
        ],
      ),
    );
  }

  void _showUserHistoryDialog(BuildContext context, String userId,
      CommentSectionController controller) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: AnymeXText(context.l10n.userHistory, maxLines: null),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder(
            future: controller.getUserHistoryFromDb(userId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: ExpressiveLoadingIndicator(),
                  ),
                );
              }

              if (!snapshot.hasData || snapshot.data == null) {
                return AnymeXText(context.l10n.failedToLoadUserHistory,
                    maxLines: null);
              }

              final data = snapshot.data!;
              final history = data['history'] as List<dynamic>? ?? [];

              if (history.isEmpty) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    const Icon(Icons.history, size: 48, color: Colors.grey),
                    const SizedBox(height: 12),
                    AnymeXText(context.l10n.noHistoryFound,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                        maxLines: null),
                  ],
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: history.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = history[index] as Map<String, dynamic>;
                    final action = entry['action']?.toString() ?? 'Unknown';
                    final content = entry['content']?.toString() ?? '';
                    final reason =
                        entry['reason']?.toString() ?? context.l10n.noReason;
                    final timestamp = entry['created_at']?.toString() ?? '';
                    final moderator = entry['moderator_username']?.toString() ??
                        context.l10n.themeSystem;
                    final mediaTitle = entry['media_title']?.toString() ?? '';
                    final deleted = entry['deleted'] == true;

                    final actionIcon = switch (action) {
                      'warn' => Icons.warning_rounded,
                      'mute' => Icons.volume_off_rounded,
                      'ban' => Icons.block_rounded,
                      'shadow_ban' => Icons.visibility_off_rounded,
                      'unban' => Icons.check_circle_rounded,
                      'unmute' => Icons.notifications_active_rounded,
                      'moderated' => Icons.gavel_rounded,
                      'comment' => Icons.chat_bubble_outline_rounded,
                      _ => Icons.info_rounded,
                    };

                    final actionColor = switch (action) {
                      'warn' => Colors.orange,
                      'mute' => Colors.amber,
                      'ban' ||
                      'shadow_ban' =>
                        Theme.of(context).colorScheme.error,
                      'unban' || 'unmute' => Colors.teal,
                      'moderated' => Colors.deepPurple,
                      'comment' => Theme.of(context).colorScheme.primary,
                      _ => Theme.of(context).colorScheme.primary,
                    };

                    final actionLabel = switch (action) {
                      'moderated' => 'MODERATED',
                      'comment' =>
                        deleted ? context.l10n.deletedCommentCaps : 'COMMENT',
                      _ => action.toUpperCase(),
                    };

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXContainer(
                            width: 32,
                            height: 32,
                            color: actionColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            child:
                                Icon(actionIcon, size: 16, color: actionColor),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AnymeXText(
                                      actionLabel,
                                      color: actionColor,
                                      size: 12,
                                      variant: TextVariant.bold,
                                      maxLines: null,
                                    ),
                                    const Spacer(),
                                    if (timestamp.isNotEmpty)
                                      AnymeXText(
                                        _formatTimestamp(timestamp),
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        size: 10,
                                        maxLines: null,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                if (content.isNotEmpty)
                                  AnymeXText(
                                    content,
                                    size: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (reason.isNotEmpty && reason != 'No reason')
                                  AnymeXText(
                                    'Reason: $reason',
                                    size: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                        .withOpacity(0.7),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (mediaTitle.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  AnymeXText(
                                    'On: $mediaTitle',
                                    size: 10,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                    variant: TextVariant.semiBold,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 2),
                                AnymeXText(
                                  'by $moderator',
                                  size: 10,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                      .withOpacity(0.6),
                                  fontStyle: FontStyle.italic,
                                  maxLines: null,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: AnymeXText(context.l10n.actionClose, maxLines: null),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 60) {
        return Get.context!.l10n.minutesAgoShort('${diff.inMinutes}');
      } else if (diff.inHours < 24) {
        return Get.context!.l10n.hoursAgoShort('${diff.inHours}');
      } else if (diff.inDays < 30) {
        return Get.context!.l10n.daysAgoShort('${diff.inDays}');
      } else {
        return DateFormat.yMMMd().format(dt);
      }
    } catch (_) {
      return isoString.length > 10 ? isoString.substring(0, 10) : isoString;
    }
  }

  Widget _buildTag(BuildContext context, String tag) {
    final colorScheme = context.colors;

    Color tagColor = colorScheme.primary;
    if (tag.toLowerCase().contains('spoiler')) {
      tagColor = Colors.red;
    } else if (tag.toLowerCase().contains('theory')) {
      tagColor = Colors.orange;
    } else if (tag.toLowerCase().contains('review')) {
      tagColor = Colors.teal;
    }

    return AnymeXContainer(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: tagColor.withOpacity(0.1),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: tagColor.withOpacity(0.2),
        width: 1,
      ),
      child: AnymeXText(
        tag,
        color: tagColor,
        size: 11,
        variant: TextVariant.bold,
        maxLines: null,
      ),
    );
  }
}

Widget _buildSpoilerText({
  required String text,
  required bool isSpoiler,
  required ThemeData theme,
  required ColorScheme colorScheme,
  double fontSize = 15,
}) {
  return ExpandableCommentText(
    text: text,
    isSpoiler: isSpoiler,
    colorScheme: colorScheme,
    fontSize: fontSize,
    baseStyle: theme.textTheme.bodyMedium?.copyWith(
      fontSize: fontSize,
      color: colorScheme.onSurface,
    ),
  );
}

Widget _buildUserProfileSheet(
  BuildContext context, {
  required String username,
  String? avatarUrl,
  String? decorationUrl,
  String? userRole,
}) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;
  final isMod = hasModRole(userRole);

  return AnymeXContainer(
    color: colorScheme.surface,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnymeXContainer(
          margin: const EdgeInsets.symmetric(vertical: 12),
          width: 40,
          height: 4,
          color: colorScheme.onSurfaceVariant.withOpacity(0.3),
          borderRadius: BorderRadius.circular(2),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            children: [
              AnymeXDecoratedAvatar(
                avatarUrl: avatarUrl,
                decorationUrl: decorationUrl,
                size: 72,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: AnymeXText(
                      username,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: null,
                    ),
                  ),
                  if (isMod)
                    AnymeXContainer(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      color: CommentumRoleConfig.getRoleColor(context, userRole)
                          .withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            CommentumRoleConfig.getRoleColor(context, userRole)
                                .withOpacity(0.3),
                      ),
                      child: AnymeXText(
                        CommentumRoleConfig.getRoleLabel(userRole),
                        size: 12,
                        variant: TextVariant.bold,
                        color:
                            CommentumRoleConfig.getRoleColor(context, userRole),
                        maxLines: null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
