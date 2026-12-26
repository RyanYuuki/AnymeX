import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/screens/profile/widgets/profile_common.dart';
import 'package:anymex/utils/al_about_me.dart';
import 'package:anymex/utils/markdown.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';

class ServiceActivityTab extends StatefulWidget {
  final ServicesType serviceType;
  final Profile user;

  const ServiceActivityTab({
    super.key,
    required this.serviceType,
    required this.user,
  });

  @override
  State<ServiceActivityTab> createState() => _ServiceActivityTabState();
}

class _ServiceActivityTabState extends State<ServiceActivityTab> {
  bool _loading = true;
  List<_ActivityItem> _items = [];
  final Map<String, String> _kitsuLikeIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServiceActivityTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceType != widget.serviceType ||
        oldWidget.user.id != widget.user.id) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final handler = Get.find<ServiceHandler>();
    final items = <_ActivityItem>[];

    try {
      switch (widget.serviceType) {
        case ServicesType.kitsu:
          final uid = widget.user.id ?? handler.kitsuService.auth.userId;
          if (uid != null && uid.isNotEmpty) {
            final res = await handler.kitsuService.api.fetchUserPosts(uid);
            final data = (res?['data'] as List<dynamic>?) ?? const [];
            final included = (res?['included'] as List<dynamic>?) ?? const [];
            final userMap = <String, Map<String, dynamic>>{};
            for (final inc in included.whereType<Map<String, dynamic>>()) {
              if (inc['type'] == 'users' && inc['id'] != null) {
                userMap[inc['id'].toString()] = inc;
              }
            }
            for (final raw in data.whereType<Map<String, dynamic>>()) {
              final attrs = (raw['attributes'] as Map<String, dynamic>?) ?? const {};
              final relUserId = raw['relationships']?['user']?['data']?['id']?.toString();
              final userObj = relUserId != null ? userMap[relUserId] : null;
              final uAttrs = (userObj?['attributes'] as Map<String, dynamic>?) ?? const {};
              final avatarMap = uAttrs['avatar'] as Map<String, dynamic>?;
              items.add(_ActivityItem(
                id: raw['id']?.toString() ?? '',
                title: uAttrs['name']?.toString() ?? widget.user.name ?? 'User',
                body: (attrs['contentFormatted']?.toString().isNotEmpty == true)
                    ? attrs['contentFormatted'].toString()
                    : (attrs['content']?.toString() ?? ''),
                imageUrl: avatarMap?['small']?.toString() ??
                    avatarMap?['medium']?.toString() ??
                    widget.user.avatar,
                timestamp: attrs['createdAt']?.toString() ?? '',
                likeCount: (attrs['postLikesCount'] as num?)?.toInt() ?? 0,
                commentCount: (attrs['commentsCount'] as num?)?.toInt() ?? 0,
                canDelete: relUserId != null && relUserId == uid,
              ));
            }
          }
          break;
        case ServicesType.trakt:
          final results = await Future.wait([
            handler.traktService.api.fetchUserHistory('me', isMovie: true, limit: 15),
            handler.traktService.api.fetchUserHistory('me', isMovie: false, limit: 15),
          ]);
          for (final raw in [...results[0], ...results[1]]) {
            final isMovie = raw['movie'] is Map;
            final media = (isMovie ? raw['movie'] : raw['show']) as Map<String, dynamic>? ?? const {};
            final ep = raw['episode'] as Map<String, dynamic>?;
            final title = media['title']?.toString() ?? 'Unknown';
            final subtitle = ep != null
                ? 'Watched S${ep['season'] ?? '?'}E${ep['number'] ?? '?'}'
                    '${ep['title'] != null ? ' · ${ep['title']}' : ''}'
                : 'Watched ${isMovie ? 'movie' : 'show'}';
            items.add(_ActivityItem(
              id: raw['id']?.toString() ?? title,
              title: title,
              body: subtitle,
              imageUrl: _traktPoster(media),
              timestamp: raw['watched_at']?.toString() ?? '',
            ));
          }
          items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          break;
        case ServicesType.mangabaka:
          final data = await handler.mangabakaService.api.fetchMyActivityV2();
          for (final raw in data) {
            final series = raw['series'] as Map<String, dynamic>?;
            final cover = series?['cover'] is Map
                ? (series!['cover']['raw']?['url']?.toString() ??
                    series['cover']['x250']?['x1']?.toString())
                : null;
            final title = series?['title']?.toString() ??
                raw['title']?.toString() ??
                'Reading update';
            final action = raw['type']?.toString() ??
                raw['action']?.toString() ??
                raw['status']?.toString() ??
                'Updated';
            final chapter = raw['progress_chapter'] ?? raw['chapter'];
            items.add(_ActivityItem(
              id: raw['id']?.toString() ?? title,
              title: title,
              body: chapter != null ? '$action · Ch. $chapter' : action,
              imageUrl: cover,
              timestamp: raw['created_at']?.toString() ??
                  raw['updated_at']?.toString() ??
                  '',
            ));
          }
          break;
        default:
          break;
      }
    } catch (_) {
    }

    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  String? _traktPoster(Map<String, dynamic> media) {
    final posters = media['images']?['poster'];
    if (posters is List && posters.isNotEmpty) {
      final first = posters.first.toString();
      return first.startsWith('http') ? first : 'https://$first';
    }
    return null;
  }

  Future<void> _showCreateKitsuPostDialog() async {
    final composerKey = GlobalKey<ActivityComposerSheetState>();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: context.theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final discard = await confirmDiscardComposer(
              sheetCtx,
              composerKey: composerKey,
              discardTitle: sheetCtx.l10n.discardStatus,
              discardMessage: sheetCtx.l10n.youHaveUnsentTextClosingNowWillLose,
            );
            if (discard && sheetCtx.mounted) {
              Navigator.pop(sheetCtx);
            }
          },
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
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
                      sheetCtx.l10n.serviceNewKitsuPost,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: sheetCtx.theme.colorScheme.onSurface,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        final discard = await confirmDiscardComposer(
                          sheetCtx,
                          composerKey: composerKey,
                          discardTitle: sheetCtx.l10n.discardStatus,
                          discardMessage:
                              sheetCtx.l10n.youHaveUnsentTextClosingNowWillLose,
                        );
                        if (discard && sheetCtx.mounted) {
                          Navigator.pop(sheetCtx);
                        }
                      },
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
                    color: sheetCtx.theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ActivityComposerSheet(
                    key: composerKey,
                    isModal: true,
                    flavor: ComposerFlavor.comment,
                    hintText: sheetCtx.l10n.whatsOnYourMind,
                    onSubmit: (text, {isPrivate = false}) async {
                      final trimmed = text.trim();
                      if (trimmed.isEmpty) return false;
                      final handler = Get.find<ServiceHandler>();
                      final uid = widget.user.id ?? handler.kitsuService.auth.userId;
                      if (uid == null || uid.isEmpty) return false;
                      final res = await handler.kitsuService.api.createPost(
                        userId: uid,
                        content: trimmed,
                      );
                      if (res != null) {
                        if (mounted) snackBar(context.l10n.servicePostCreated);
                        _load();
                        return true;
                      }
                      if (mounted) errorSnackBar(context.l10n.servicePostFailed);
                      return false;
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleKitsuLike(_ActivityItem item) async {
    final handler = Get.find<ServiceHandler>();
    final uid = widget.user.id ?? handler.kitsuService.auth.userId;
    if (uid == null || uid.isEmpty) return;

    final existingLikeId = _kitsuLikeIds[item.id];
    if (existingLikeId != null) {
      final ok = await handler.kitsuService.api.unlikePost(existingLikeId);
      if (ok && mounted) {
        setState(() {
          _kitsuLikeIds.remove(item.id);
          item.likeCount = (item.likeCount - 1).clamp(0, 999999);
        });
      }
    } else {
      final likeId = await handler.kitsuService.api.likePost(
        userId: uid,
        postId: item.id,
      );
      if (likeId != null && mounted) {
        setState(() {
          _kitsuLikeIds[item.id] = likeId;
          item.likeCount++;
        });
      }
    }
  }

  Future<void> _deleteKitsuPost(_ActivityItem item) async {
    final handler = Get.find<ServiceHandler>();
    final ok = await handler.kitsuService.api.deletePost(item.id);
    if (ok && mounted) {
      setState(() => _items.removeWhere((e) => e.id == item.id));
      snackBar(context.l10n.servicePostDeleted);
    }
  }

  Future<void> _showKitsuCommentsSheet(_ActivityItem item) async {
    final handler = Get.find<ServiceHandler>();
    final res = await handler.kitsuService.api.fetchPostComments(item.id);
    final data = (res?['data'] as List<dynamic>?) ?? const [];
    final included = (res?['included'] as List<dynamic>?) ?? const [];
    final users = <String, String>{};
    for (final inc in included.whereType<Map<String, dynamic>>()) {
      if (inc['type'] == 'users' && inc['id'] != null) {
        users[inc['id'].toString()] =
            inc['attributes']?['name']?.toString() ?? 'User';
      }
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXText('${context.l10n.comments} (${data.length})', variant: TextVariant.bold, size: 16),
              const SizedBox(height: 12),
              Expanded(
                child: data.isEmpty
                    ? Center(child: AnymeXText(context.l10n.noCommentsYet))
                    : ListView.separated(
                        itemCount: data.length,
                        separatorBuilder: (_, __) => const Divider(height: 12),
                        itemBuilder: (_, i) {
                          final raw = data[i] as Map<String, dynamic>;
                          final attrs = (raw['attributes'] as Map<String, dynamic>?) ?? const {};
                          final uid = raw['relationships']?['user']?['data']?['id']?.toString();
                          final body = attrs['contentFormatted']?.toString().isNotEmpty == true
                              ? attrs['contentFormatted'].toString()
                              : (attrs['content']?.toString() ?? '');
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnymeXText(
                                uid != null ? (users[uid] ?? 'User') : 'User',
                                variant: TextVariant.semiBold,
                                size: 13,
                              ),
                              const SizedBox(height: 4),
                              _renderRichBody(body, ctx),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: ctx.theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ActivityComposerSheet(
                  flavor: ComposerFlavor.comment,
                  hintText: ctx.l10n.serviceWriteComment,
                  onSubmit: (text, {isPrivate = false}) async {
                    final trimmed = text.trim();
                    final uid = widget.user.id ?? handler.kitsuService.auth.userId;
                    if (trimmed.isEmpty || uid == null) return false;
                    final created = await handler.kitsuService.api.createComment(
                      userId: uid,
                      postId: item.id,
                      content: trimmed,
                    );
                    if (created != null) {
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) snackBar(context.l10n.serviceCommentPosted);
                      _load();
                      return true;
                    }
                    return false;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _renderRichBody(String body, BuildContext context) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();
    final hasHtml = RegExp(r'<[^>]+>').hasMatch(trimmed);
    final html = hasHtml ? trimmed : parseMarkdown(trimmed);
    return AnilistAboutMe(about: html);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canPost = widget.serviceType.profileCapabilities.supportsPostActivity;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(IconlyLight.activity, size: 18, color: colors.primary),
                  const SizedBox(width: 8),
                  AnymeXText(
                    widget.serviceType == ServicesType.trakt
                        ? context.l10n.watchHistoryTitle
                        : context.l10n.recentActivity,
                    size: 16,
                    variant: TextVariant.bold,
                  ),
                ],
              ),
              Row(
                children: [
                  if (canPost && widget.serviceType == ServicesType.kitsu)
                    IconButton(
                      icon: const Icon(Icons.add_rounded),
                      tooltip: context.l10n.serviceNewKitsuPost,
                      style: IconButton.styleFrom(
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.primary,
                      ),
                      onPressed: _showCreateKitsuPostDialog,
                    ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    onPressed: _load,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: AnymeXText(
                  context.l10n.serviceNoRecentActivity,
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            ..._items.map((item) => _buildCard(context, item)),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, _ActivityItem item) {
    final colors = context.colors;
    final isKitsu = widget.serviceType == ServicesType.kitsu;
    final liked = _kitsuLikeIds.containsKey(item.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.opaque(0.25, iReallyMeanIt: true),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.imageUrl != null && item.imageUrl!.isNotEmpty) ...[
                AnymeXImage(
                  imageUrl: item.imageUrl!,
                  width: 42,
                  height: isKitsu ? 42 : 58,
                  radius: isKitsu ? 21 : 8,
                  fit: BoxFit.cover,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      item.title,
                      variant: TextVariant.semiBold,
                      size: 14,
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      isKitsu
                          ? _renderRichBody(item.body, context)
                          : AnymeXText(
                              item.body,
                              size: 13,
                              color: colors.onSurfaceVariant,
                              maxLines: 6,
                            ),
                    ],
                    if (item.timestamp.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      AnymeXText(
                        item.timestamp.split('T').first,
                        size: 11,
                        color: colors.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
                      ),
                    ],
                  ],
                ),
              ),
              if (isKitsu && item.canDelete)
                IconButton(
                  icon: Icon(Icons.delete_outline_rounded, size: 18, color: colors.error),
                  onPressed: () => _deleteKitsuPost(item),
                ),
            ],
          ),
          if (isKitsu) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _toggleKitsuLike(item),
                  icon: Icon(
                    liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    size: 16,
                    color: liked ? colors.error : colors.onSurfaceVariant,
                  ),
                  label: AnymeXText('${item.likeCount}', size: 12),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _showKitsuCommentsSheet(item),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  label: AnymeXText('${item.commentCount}', size: 12),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivityItem {
  final String id;
  final String title;
  final String body;
  final String? imageUrl;
  final String timestamp;
  int likeCount;
  final int commentCount;
  final bool canDelete;

  _ActivityItem({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl,
    required this.timestamp,
    this.likeCount = 0,
    this.commentCount = 0,
    this.canDelete = false,
  });
}
