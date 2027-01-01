import 'dart:async';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/comments/comments_db.dart';
import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/database/comments/model/commentum_role.dart';
import 'package:anymex/database/comments/model/user_points.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/logger.dart';

class CommentSectionController extends GetxController
    with GetTickerProviderStateMixin {
  final Media media;
  int initialProgress;

  CommentSectionController({
    required this.media,
    this.initialProgress = 0,
    double? initialTagFilter,
  }) {
    if (initialProgress > 0) {
      selectedEpisode.value = initialProgress;
    }
    if (initialTagFilter != null && initialTagFilter > 0) {
      activeTagFilter.value = initialTagFilter;
    }
  }

  final profile = serviceHandler.onlineService.profileData.value;
  final commentsDB = CommentsDatabase();
  final commentumService = Get.find<CommentumService>();

  bool get isLoggedIn => serviceHandler.onlineService.isLoggedIn.value;

  static String getAutoProgressTag(Media media, int progress) {
    if (media.mediaType == ItemType.anime) {
      return 'Episode ${progress > 0 ? progress : 1}';
    } else {
      return 'Chapter ${progress > 0 ? progress : 1}';
    }
  }

  final TextEditingController commentController = TextEditingController();
  late Rx<TextEditingController> tagController = Rx(TextEditingController(
      text: getAutoProgressTag(media, initialProgress)));
  final Rx<String> tag = ''.obs;
  final RxInt selectedEpisode = 1.obs;
  final RxnString quickTag = RxnString();
  final Rx<String> commentContent = ''.obs;
  final FocusNode commentFocusNode = FocusNode();
  bool _isDisposed = false;

  final RxList<Comment> comments = <Comment>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isSubmitting = false.obs;
  final RxBool isInputExpanded = false.obs;
  final RxBool isRefreshing = false.obs;

  final RxInt currentPage = 1.obs;
  final RxInt totalPages = 1.obs;
  final RxInt totalCommentsCount = 0.obs;
  RxInt get commentCount => totalCommentsCount;
  final RxBool hasMore = false.obs;
  final RxBool isLoadingMore = false.obs;
  final List<Comment> _rawCommentsPool = [];

  final RxSet<String> votingComments = <String>{}.obs;
  final RxString currentSort = 'newest'.obs;
  final RxnDouble activeTagFilter = RxnDouble();

  String? get _activeTagParam {
    final val = activeTagFilter.value;
    if (val == null || val <= 0) return null;
    if (val % 1 == 0) return val.toInt().toString();
    var str = val.toStringAsFixed(4);
    while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
      str = str.substring(0, str.length - 1);
    }
    return str;
  }

  void setTagFilter(double? number) {
    final normalized = (number != null && number > 0) ? number : null;
    if (activeTagFilter.value == normalized) return;
    activeTagFilter.value = normalized;
    loadComments();
  }
  final RxString replyingToCommentId = ''.obs;
  final Rxn<Comment> activeReplyComment = Rxn<Comment>();
  final Rxn<Comment> activeEditComment = Rxn<Comment>();
  String? _preEditDraft;

  void setReplyTarget(Comment comment) {
    if (!isLoggedIn) {
      snackBar(Get.context!.l10n.youNeedToBeLoggedIn2);
      return;
    }
    if (activeEditComment.value != null) {
      cancelEdit();
    }
    activeReplyComment.value = comment;
    replyingToCommentId.value = comment.id;
  }

  void setEditTarget(Comment comment) {
    clearReplyTarget();
    activeEditComment.value = comment;
    _preEditDraft = commentController.text;
    commentController.text = comment.commentText;
    commentController.selection = TextSelection.fromPosition(
      TextPosition(offset: commentController.text.length),
    );
    focusCommentInput();
  }

  void cancelEdit() {
    activeEditComment.value = null;
    commentController.text = _preEditDraft ?? '';
    _preEditDraft = null;
    try {
      if (!_isDisposed && !isClosed && commentFocusNode.hasFocus) {
        commentFocusNode.unfocus();
      }
    } catch (_) {}
  }

  Future<void> submitEdit() async {
    if (!isLoggedIn) {
      snackBar(Get.context!.l10n.youNeedToBeLoggedIn3);
      return;
    }
    final comment = activeEditComment.value;
    if (comment == null) return;
    final newContent = commentController.text.trim();
    if (newContent.isEmpty) {
      snackBar(Get.context!.l10n.commentCannotBeEmpty);
      return;
    }
    if (newContent == comment.commentText) {
      cancelEdit();
      return;
    }
    isSubmitting.value = true;
    try {
      await editComment(comment, newContent);
      activeEditComment.value = null;
      commentController.clear();
      _preEditDraft = null;
      try {
        if (!_isDisposed && !isClosed) {
          commentFocusNode.unfocus();
        }
      } catch (_) {}
    } finally {
      isSubmitting.value = false;
    }
  }

  void focusCommentInput([FocusNode? targetNode]) {
    if (_isDisposed || isClosed) return;
    final node = targetNode ?? commentFocusNode;
    try {
      if (node.hasFocus) {
        node.unfocus();
      }
    } catch (_) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed || isClosed) return;
      try {
        if (node.canRequestFocus) {
          node.requestFocus();
          SystemChannels.textInput.invokeMethod('TextInput.show');
        }
      } catch (_) {}
    });
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_isDisposed || isClosed) return;
      try {
        if (node.canRequestFocus) {
          node.requestFocus();
          SystemChannels.textInput.invokeMethod('TextInput.show');
        }
      } catch (_) {}
    });
  }

  void clearReplyTarget() {
    activeReplyComment.value = null;
    replyingToCommentId.value = '';
  }

  int get knownEpisodeTotal {
    final raw = media.mediaType == ItemType.anime
        ? media.totalEpisodes
        : media.totalChapters;
    final parsed = int.tryParse(raw ?? '');
    return (parsed != null && parsed > 0) ? parsed : 0;
  }

  void _syncTag() {
    final episode = getAutoProgressTag(
      media,
      selectedEpisode.value < 1 ? 1 : selectedEpisode.value,
    );
    final quick = quickTag.value;
    final composed = (quick == null || quick.isEmpty) ? episode : '$episode · $quick';
    tagController.value.text = composed;
    tag.value = composed;
  }

  void setEpisode(int number) {
    selectedEpisode.value = number < 1 ? 1 : number;
    _syncTag();
  }

  void setQuickTag(String? value) {
    quickTag.value = (quickTag.value == value) ? null : value;
    _syncTag();
  }

  void updateProgress(int progress) {
    if (progress == initialProgress) return;
    final previousAutoTag = getAutoProgressTag(media, initialProgress);
    initialProgress = progress;
    final currentTag = tagController.value.text.trim();
    // Keep a tag the user picked or typed; only refresh the auto chapter tag.
    final shouldRefreshTag =
        currentTag.isEmpty || currentTag.startsWith(previousAutoTag);
    selectedEpisode.value = progress < 1 ? 1 : progress;
    if (shouldRefreshTag) _syncTag();
  }

  final RxBool isModerator = false.obs;
  final RxBool isAdmin = false.obs;
  final RxBool isSuperAdmin = false.obs;
  final RxString currentUserRole = 'user'.obs;

  final RxMap<String, UserPoints> userPointsCache = <String, UserPoints>{}.obs;

  late AnimationController expandController;
  late AnimationController fadeController;

  @override
  void onInit() {
    super.onInit();
    selectedEpisode.value = initialProgress > 0 ? initialProgress : 1;
    tag.value = tagController.value.text;
    tagController.value.addListener(() {
      tag.value = tagController.value.text;
    });
    _syncTag();
    commentController.addListener(() {
      commentContent.value = commentController.text;
    });
    _initializeAnimations();
    _setupFocusListener();
    _checkUserRole();
    loadComments();
  }

  @override
  void onClose() {
    _isDisposed = true;
    try {
      commentFocusNode.removeListener(_handleFocusChange);
    } catch (_) {}
    expandController.dispose();
    fadeController.dispose();
    commentController.dispose();
    commentFocusNode.dispose();
    super.onClose();
  }

  void _initializeAnimations() {
    expandController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    fadeController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
  }

  void _setupFocusListener() {
    commentFocusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (_isDisposed || isClosed) return;
    try {
      if (commentFocusNode.hasFocus && !isInputExpanded.value) {
        isInputExpanded.value = true;
        expandController.forward();
        fadeController.forward();
      }
    } catch (_) {}
  }

  Future<void> _checkUserRole() async {
    if (commentumService.currentUserId == null) {
      currentUserRole.value = 'user';
      isModerator.value = false;
      isAdmin.value = false;
      isSuperAdmin.value = false;
      return;
    }

    try {
      final role = await commentumService.getUserRole();
      currentUserRole.value = role;
      isModerator.value = isModeratorRole(role);
      isAdmin.value = isAdminRole(role);
      isSuperAdmin.value = isSuperAdminRole(role);
    } catch (_) {
      currentUserRole.value = 'user';
      isModerator.value = false;
      isAdmin.value = false;
      isSuperAdmin.value = false;
    }
  }

  Future<void> loadComments() async {
    if (media.uniqueId.isEmpty) return;

    isLoading.value = true;
    currentPage.value = 1;
    _rawCommentsPool.clear();

    try {
      final pageResult = await commentsDB.fetchCommentsPageResult(
        media.uniqueId,
        sort: currentSort.value,
        page: 1,
        limit: 50,
        tag: _activeTagParam,
      );

      final existingIds = <String>{};
      _rawCommentsPool.clear();
      for (final comment in pageResult.comments) {
        if (existingIds.add(comment.id)) {
          _rawCommentsPool.add(comment);
        }
      }
      currentPage.value = pageResult.page;
      totalPages.value = pageResult.totalPages;
      totalCommentsCount.value = pageResult.total;
      hasMore.value = pageResult.hasMore;

      final organized = commentsDB.organizeComments(_rawCommentsPool,
          sort: currentSort.value);
      comments.assignAll(organized);

      // Pinned comments render first but their replies may sit on later
      // pages (backend paginates flat). Without this the "N replies" pill
      // only appears after the user scrolls (which triggers loadMore).
      // Prefetch one extra page silently when a visible pinned thread
      // has no replies yet.
      if (hasMore.value &&
          organized.any((c) =>
              c.pinned == true &&
              (c.replies == null || c.replies!.isEmpty))) {
        loadMoreComments();
      }
    } catch (e) {
      Logger.i('Error loading comments: $e');
      snackBar(Get.context!.l10n.failedToLoadCommentsPleaseTry);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadMoreComments() async {
    if (media.uniqueId.isEmpty ||
        isLoading.value ||
        isLoadingMore.value ||
        !hasMore.value) {
      return;
    }

    isLoadingMore.value = true;
    final nextPage = currentPage.value + 1;

    try {
      final pageResult = await commentsDB.commentumService.fetchCommentsPage(
        media.uniqueId,
        page: nextPage,
        limit: 50,
        sort: currentSort.value,
        tag: _activeTagParam,
      );

      currentPage.value = pageResult.page;
      totalPages.value = pageResult.totalPages;
      totalCommentsCount.value = pageResult.total;
      hasMore.value = pageResult.hasMore;

      final existingIds = _rawCommentsPool.map((c) => c.id).toSet();
      var added = 0;
      for (final comment in pageResult.comments) {
        if (!existingIds.contains(comment.id)) {
          _rawCommentsPool.add(comment);
          existingIds.add(comment.id);
          added++;
        }
      }

      // Backend totalPages counts replies too, so it can report more pages
      // than exist for top-level comments (and windows shift after
      // backgroundRefresh). Stop once a page yields nothing new instead of
      // endlessly fetching empty/duplicate pages.
      hasMore.value = pageResult.hasMore && added > 0;

      final organized = commentsDB.organizeComments(_rawCommentsPool,
          sort: currentSort.value);
      comments.assignAll(organized);
    } catch (e) {
      Logger.i('Error loading more comments: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  Future<void> refreshComments({bool silent = false}) async {
    if (media.uniqueId.isEmpty) return;

    if (!silent) {
      isRefreshing.value = true;
    }

    try {
      await _checkUserRole();

      currentPage.value = 1;
      _rawCommentsPool.clear();

      final pageResult = await commentsDB.fetchCommentsPageResult(
        media.uniqueId,
        sort: currentSort.value,
        page: 1,
        limit: 50,
        tag: _activeTagParam,
      );

      _rawCommentsPool.addAll(pageResult.comments);
      currentPage.value = pageResult.page;
      totalPages.value = pageResult.totalPages;
      totalCommentsCount.value = pageResult.total;
      hasMore.value = pageResult.hasMore;

      final organized = commentsDB.organizeComments(_rawCommentsPool,
          sort: currentSort.value);
      comments.assignAll(organized);

      if (!silent) {
        snackBar(Get.context!.l10n.commentsLoaded(totalCommentsCount.value.toString()));
      }
    } catch (e) {
      Logger.i('Error refreshing comments: $e');
      if (!silent) {
        snackBar(Get.context!.l10n.failedToRefreshCommentsPleaseTry);
      }
    } finally {
      if (!silent) {
        isRefreshing.value = false;
      }
    }
  }

  Future<void> backgroundRefresh() async {
    if (media.uniqueId.isEmpty) return;

    try {
      final pageResult = await commentsDB.fetchCommentsPageResult(
        media.uniqueId,
        sort: currentSort.value,
        page: 1,
        limit: (currentPage.value * 50).clamp(50, 200),
        tag: _activeTagParam,
      );

      _rawCommentsPool.clear();
      _rawCommentsPool.addAll(pageResult.comments);
      totalCommentsCount.value = pageResult.total;
      totalPages.value = pageResult.totalPages;
      hasMore.value = pageResult.hasMore;

      final organized = commentsDB.organizeComments(_rawCommentsPool,
          sort: currentSort.value);
      comments.assignAll(organized);
    } catch (e) {
      Logger.i('Error in background refresh: $e');
    }
  }

  Future<void> forceRefresh() async {
    await _checkUserRole();
    await refreshComments(silent: false);
  }

  static String formatCommentMedia(String text) {
    // NOTE: Dart RegExp does NOT support lookbehind (?<!...) — it throws
    // FormatException at construction time, which made every comment/reply
    // fail before the request was even sent. The "don't double-wrap URLs
    // that are already inside src=... or markdown syntax" check is done in the callback below.
    final imgUrlPattern = RegExp(
      r'''(https?:\/\/[^\s<>"{}|\\^`\[\]]+\.(?:png|jpg|jpeg|gif|webp|webm)(?:\?[^\s<>"{}|\\^`\[\]]*)?|https?:\/\/(?:media\.)?(?:tenor|giphy)\.com\/[^\s<>"{}|\\^`\[\]]+)''',
      caseSensitive: false,
    );

    return text.replaceAllMapped(imgUrlPattern, (match) {
      final url = match.group(0)!;
      final before = text.substring(0, match.start);
      final after = text.substring(match.end);

      final alreadyInTag = before.endsWith('src="') || before.endsWith("src='");
      final alreadyInMarkdown = RegExp(r'!?\[[^\]]*\]\(\s*$').hasMatch(before) &&
          RegExp(r'^\s*\)').hasMatch(after);

      if (alreadyInTag || alreadyInMarkdown) return url;
      return '<img src="$url" width="auto" height="auto">';
    });
  }

  static String formatCommentTimestamp(String timestamp) {
    if (timestamp.isEmpty) return '';
    try {
      var str = timestamp.trim();
      // Ensure backend timestamp without explicit timezone is parsed as UTC:
      if (!str.endsWith('Z') && !RegExp(r'[+-]\d{2}(?::?\d{2})?$').hasMatch(str)) {
        str = '${str}Z';
      }
      final utc = DateTime.parse(str);
      final local = utc.toLocal();
      final now = DateTime.now();
      final diff = now.difference(local);

      if (diff.isNegative || diff.inSeconds < 45) {
        return Get.context!.l10n.justNow;
      }
      if (diff.inMinutes < 60) {
        return Get.context!.l10n.minutesAgoShort('${diff.inMinutes}');
      }
      if (diff.inHours < 24) {
        return Get.context!.l10n.hoursAgoShort('${diff.inHours}');
      }

      // Check if it happened on the local calendar day before
      final yesterday = now.subtract(const Duration(days: 1));
      if (local.year == yesterday.year &&
          local.month == yesterday.month &&
          local.day == yesterday.day) {
        return 'yesterday';
      }

      if (diff.inDays < 7) {
        return Get.context!.l10n.daysAgoShort('${diff.inDays}');
      }
      if (diff.inDays < 30) {
        final weeks = (diff.inDays / 7).floor();
        return Get.context!.l10n.weeksAgoShort('$weeks');
      }
      if (diff.inDays < 365) {
        final months = (diff.inDays / 30).floor();
        return Get.context!.l10n.monthsAgoShort('$months');
      }
      final years = (diff.inDays / 365).floor();
      return Get.context!.l10n.yearsAgoShort('$years');
    } catch (_) {
      return '';
    }
  }

  Future<void> addReply(Comment parentComment, String replyContent) async {
    if (!isLoggedIn) {
      snackBar(Get.context!.l10n.youNeedToBeLoggedIn2);
      return;
    }
    if (replyContent.trim().isEmpty || isSubmitting.value) return;

    isSubmitting.value = true;
    try {
      final parentCommentId = int.tryParse(parentComment.id) ?? 0;
      if (parentCommentId == 0) {
        snackBar(Get.context!.l10n.invalidParentCommentId);
        return;
      }

      final formattedReply = formatCommentMedia(replyContent.trim());
      final newComment = await commentsDB.addComment(
        comment: formattedReply,
        mediaId: media.uniqueId,
        media: media,
        tag: tagController.value.text.trim(),
        parentId: parentCommentId,
      );

      if (newComment != null) {
        await backgroundRefresh();
        snackBar(Get.context!.l10n.replyPostedSuccessfully);
      } else {
        snackBar(Get.context!.l10n.failedToPostReply);
      }

      HapticFeedback.lightImpact();
    } catch (e) {
      snackBar(Get.context!.l10n.failedToPostReplyPleaseTry);
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<void> addComment() async {
    if (!isLoggedIn) {
      snackBar(Get.context!.l10n.youNeedToBeLoggedIn);
      return;
    }
    if (commentController.text.trim().isEmpty || isSubmitting.value) return;

    isSubmitting.value = true;
    try {
      final formattedComment = formatCommentMedia(commentController.text.trim());
      final newComment = await commentsDB.addComment(
        comment: formattedComment,
        mediaId: media.uniqueId,
        media: media,
        tag: tagController.value.text.trim(),
      );

      if (newComment != null) {
        await backgroundRefresh();
        snackBar(Get.context!.l10n.commentPostedSuccessfully);
      }

      HapticFeedback.lightImpact();
      clearInputs();
    } catch (e) {
      snackBar(Get.context!.l10n.failedToAddCommentPleaseTry);
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<void> submitCurrentText() async {
    if (!isLoggedIn) {
      snackBar(Get.context!.l10n.youNeedToBeLoggedIn);
      return;
    }
    final text = commentController.text.trim();
    if (text.isEmpty || isSubmitting.value) return;

    if (activeEditComment.value != null) {
      await submitEdit();
    } else if (activeReplyComment.value != null) {
      final parent = activeReplyComment.value!;
      await addReply(parent, text);
      clearInputs();
    } else {
      await addComment();
    }
  }

  void clearInputs() {
    commentController.clear();
    isInputExpanded.value = false;
    replyingToCommentId.value = '';
    activeReplyComment.value = null;
    activeEditComment.value = null;
    _preEditDraft = null;
    expandController.reverse();
    fadeController.reverse();
    try {
      if (!_isDisposed && !isClosed && commentFocusNode.hasFocus) {
        commentFocusNode.unfocus();
      }
    } catch (_) {}
  }

  void setSort(String sort) {
    currentSort.value = sort;
    refreshComments(silent: false);
  }

  void toggleReply(String commentId) {
    if (replyingToCommentId.value == commentId) {
      replyingToCommentId.value = '';
    } else {
      replyingToCommentId.value = commentId;
    }
  }

  bool isReplyingTo(String commentId) {
    return replyingToCommentId.value == commentId;
  }

  Comment? findCommentById(String commentId) {
    for (final comment in comments) {
      if (comment.id == commentId) return comment;
      if (comment.replies != null) {
        final found = _findReplyById(comment.replies!, commentId);
        if (found != null) return found;
      }
    }
    return null;
  }

  Comment? _findReplyById(List<Comment> replies, String commentId) {
    for (final reply in replies) {
      if (reply.id == commentId) return reply;
      if (reply.replies != null) {
        final found = _findReplyById(reply.replies!, commentId);
        if (found != null) return found;
      }
    }
    return null;
  }

  Future<void> handleVote(Comment comment, int newVote) async {
    if (votingComments.contains(comment.id)) {
      return;
    }

    if (comment.userVote == newVote) {
      newVote = 0;
    }

    HapticFeedback.selectionClick();

    votingComments.add(comment.id);

    final found = findCommentById(comment.id);
    if (found == null) {
      votingComments.remove(comment.id);
      return;
    }

    final originalLikes = found.likes;
    final originalDislikes = found.dislikes;
    final originalUserVote = found.userVote;

    _updateCommentVoteInPlace(found, newVote);

    try {
      final commentId = int.tryParse(found.id) ?? 0;
      if (commentId == 0) {
        throw Exception("Invalid comment ID: ${found.id}");
      }

      final result = await commentsDB.likeOrDislikeComment(
          commentId, originalUserVote, newVote);

      if (result == null) {
        found.likes = originalLikes;
        found.dislikes = originalDislikes;
        found.userVote = originalUserVote;
        comments.refresh();
        snackBar(Get.context!.l10n.failedToUpdateVotePleaseTry);
      } else {
        await backgroundRefresh();
      }
    } catch (e) {
      found.likes = originalLikes;
      found.dislikes = originalDislikes;
      found.userVote = originalUserVote;
      comments.refresh();
      snackBar(Get.context!.l10n.failedToUpdateVotePleaseTry);
    } finally {
      votingComments.remove(comment.id);
    }
  }

  void _updateCommentVoteInPlace(Comment comment, int newVote) {
    int newLikes = comment.likes;
    int newDislikes = comment.dislikes;

    if (comment.userVote == 1) {
      newLikes--;
    } else if (comment.userVote == -1) {
      newDislikes--;
    }

    if (newVote == 1) {
      newLikes++;
    } else if (newVote == -1) {
      newDislikes++;
    }

    comment.likes = newLikes < 0 ? 0 : newLikes;
    comment.dislikes = newDislikes < 0 ? 0 : newDislikes;
    comment.userVote = newVote;
    comments.refresh();
  }

  Future<void> editComment(Comment comment, String newContent) async {
    try {
      final commentId = int.tryParse(comment.id) ?? 0;
      if (commentId == 0) {
        snackBar(Get.context!.l10n.invalidCommentId);
        return;
      }

      final updatedComment =
          await commentsDB.editComment(commentId, newContent);

      if (updatedComment != null) {
        await backgroundRefresh();
        snackBar(Get.context!.l10n.commentEditedSuccessfully);
      } else {
        snackBar(Get.context!.l10n.failedToEditComment);
      }
    } catch (e) {
      snackBar(Get.context!.l10n.failedToEditComment);
    }
  }

  Future<void> deleteComment(Comment comment) async {
    try {
      final commentId = int.tryParse(comment.id) ?? 0;
      if (commentId == 0) {
        snackBar(Get.context!.l10n.invalidCommentId);
        return;
      }

      // If mod+ deleting someone else's comment, pass their userId for mod_delete
      final isOwnComment = comment.userId == profile.id?.toString();
      final shouldModDelete = !isOwnComment && canModerate();
      final targetUserId = shouldModDelete ? comment.userId : null;

      final success = await commentsDB.deleteComment(
        commentId,
        userId: targetUserId,
      );

      if (success) {
        await backgroundRefresh();
        snackBar(Get.context!.l10n.commentDeletedSuccessfully);
      } else {
        snackBar(Get.context!.l10n.failedToDeleteComment);
      }
    } catch (e) {
      snackBar(Get.context!.l10n.failedToDeleteComment);
    }
  }

  Future<void> reportComment(Comment comment, String reason,
      {String? notes}) async {
    try {
      final commentId = int.tryParse(comment.id) ?? 0;
      if (commentId == 0) {
        snackBar(Get.context!.l10n.invalidCommentId);
        return;
      }

      final success =
          await commentsDB.reportComment(commentId, reason, notes: notes);

      if (success) {
        final index = comments.indexWhere((c) => c.id == comment.id);
        if (index != -1) {
          comments[index] = comments[index].copyWith(
            reported: true,
            reportCount: (comments[index].reportCount ?? 0) + 1,
          );
        }
      }
    } catch (e) {
      snackBar(Get.context!.l10n.failedToReportComment);
    }
  }

  Future<void> moderateComment({
    required Comment comment,
    required String action,
    required String reason,
  }) async {
    try {
      final commentId = int.tryParse(comment.id) ?? 0;
      if (commentId == 0) {
        snackBar(Get.context!.l10n.invalidCommentId);
        return;
      }

      final success = await commentsDB.moderateComment(
        action: action,
        commentId: commentId,
        reason: reason,
      );

      if (success) {
        await loadComments();
      }
    } catch (e) {
      snackBar(Get.context!.l10n.failedToModerateComment);
    }
  }

  Future<void> manageUser({
    required String targetUserId,
    required String action,
    required String reason,
    String? severity,
    int? duration,
    bool shadowBan = false,
    String? role,
    String? targetClientType,
  }) async {
    try {
      final success = await commentsDB.manageUser(
        action: action,
        targetUserId: targetUserId,
        reason: reason,
        severity: severity,
        duration: duration,
        shadowBan: shadowBan,
        role: role,
        targetClientType: targetClientType,
      );

      if (success) {
        await loadComments();
      }
    } catch (e) {
      snackBar(Get.context!.l10n.failedToManageUser);
    }
  }

  Future<List<Map<String, dynamic>>> getReportsQueue() async {
    return await commentsDB.getReportsQueue();
  }

  Future<bool> resolveReport({
    required int commentId,
    String? reporterId,
    required String resolution,
    String? reviewNotes,
    bool deleteComment = false,
  }) async {
    return await commentsDB.resolveReport(
      commentId: commentId,
      reporterId: reporterId,
      resolution: resolution,
      reviewNotes: reviewNotes,
      deleteComment: deleteComment,
    );
  }

  Future<Map<String, dynamic>?> getUserInfoFromDb(String targetUserId,
      {String? targetClientType}) async {
    return await commentsDB.getUserInfo(
      targetUserId: targetUserId,
      targetClientType: targetClientType ?? serviceHandler.serviceType.value.name,
    );
  }

  Future<Map<String, dynamic>?> getUserHistoryFromDb(String targetUserId,
      {String? targetClientType}) async {
    return await commentsDB.getUserHistory(
      targetUserId: targetUserId,
      targetClientType: targetClientType ?? serviceHandler.serviceType.value.name,
    );
  }

  Future<Map<String, dynamic>?> getUserStatsFromDb() async {
    return await commentsDB.getUserStats();
  }

  bool canEditComment(Comment comment) {
    return comment.userId == profile.id?.toString();
  }

  bool canDeleteComment(Comment comment) {
    if (comment.userId == profile.id?.toString()) {
      return true;
    }
    return canModerate();
  }

  bool canModerate() {
    return isModerator.value;
  }

  bool canManageUsers() {
    return isAdmin.value || isSuperAdmin.value;
  }

  void onMediaChanged(Media newMedia, TrackedMedia trackedMedia) {
    if (newMedia.uniqueId != media.uniqueId) {
      comments.clear();
      votingComments.clear();

      loadComments();

      Logger.i('Media changed to: ${newMedia.uniqueId}, refreshing comments');
    }
  }

  void onUserAuthChanged() {
    _checkUserRole();
    refreshComments(silent: false);
  }

  UserPoints? getUserPoints(String userId) {
    return userPointsCache[userId];
  }

  Future<UserPoints?> fetchUserPoints(String userId) async {
    if (userPointsCache.containsKey(userId)) {
      return userPointsCache[userId];
    }
    try {
      final points = await commentsDB.getUserPoints(targetUserId: userId);
      if (points != null) {
        userPointsCache[userId] = points;
      }
      return points;
    } catch (_) {
      return null;
    }
  }
}
