import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/notification/announcement.dart';
import 'package:anymex/screens/anime/widgets/comments/discord_markdown.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:anymex/utils/theme_extensions.dart';

class AnnouncementSheet extends StatefulWidget {
  final String announcementId;
  final String? fallbackTitle;
  final String? fallbackBody;

  const AnnouncementSheet({
    super.key,
    required this.announcementId,
    this.fallbackTitle,
    this.fallbackBody,
  });

  static Future<void> show(
    BuildContext context, {
    required String announcementId,
    String? fallbackTitle,
    String? fallbackBody,
  }) {
    return AnymeXSheet.custom(
      AnnouncementSheet(
        announcementId: announcementId,
        fallbackTitle: fallbackTitle,
        fallbackBody: fallbackBody,
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  State<AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends State<AnnouncementSheet> {
  late Future<Announcement?> _future;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Announcement?> _load() async {
    try {
      // Legacy push without an id: show the push content immediately.
      if (widget.announcementId.isEmpty) return null;
      if (!Get.isRegistered<CommentumService>()) return null;
      final service = Get.find<CommentumService>();
      final announcement = await service.fetchAnnouncement(widget.announcementId);
      // Read receipt for dashboard stats — fire and forget, never blocks UI.
      if (announcement != null) {
        service.markAnnouncementRead('${announcement.id}', announcement.appId);
      } else {
        _loadFailed = true;
      }
      return announcement;
    } catch (e) {
      Logger.i('AnnouncementSheet load error: $e');
      _loadFailed = true;
      return null;
    }
  }

  void _retry() {
    setState(() {
      _loadFailed = false;
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color:
                      colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(
                    Icons.campaign_rounded,
                    size: 20,
                    color: colors.tertiary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnymeXText(
                  context.l10n.announcement,
                  size: 17,
                  variant: TextVariant.bold,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: colors.surfaceContainerHighest
                    .opaque(0.6, iReallyMeanIt: true),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: FutureBuilder<Announcement?>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: AnymeXProgressIndicator(),
                  );
                }

                final announcement = snapshot.data;
                if (announcement == null) {
                  return _buildFallback(context);
                }

                return _buildAnnouncementContent(context, announcement);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementContent(BuildContext context, Announcement announcement) {
    final colors = context.colors;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(context, announcement.category.toUpperCase(),
                  colors.tertiary, Icons.campaign_outlined),
              if (announcement.pinned)
                _chip(context, 'PINNED', colors.primary, Icons.push_pin_rounded),
              if (announcement.featured)
                _chip(context, 'FEATURED', colors.tertiary, Icons.star_rounded),
            ],
          ),
          const SizedBox(height: 12),
          AnymeXText(
            announcement.title,
            size: 20,
            variant: TextVariant.bold,
            maxLines: 20,
            softWrap: true,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if ((announcement.authorName ?? '').isNotEmpty) ...[
                Icon(Icons.person_outline_rounded,
                    size: 14, color: colors.onSurface.opaque(0.5, iReallyMeanIt: true)),
                const SizedBox(width: 4),
                AnymeXText(
                  announcement.authorName!,
                  size: 12,
                  color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                ),
                const SizedBox(width: 6),
                AnymeXText('•',
                    size: 12, color: colors.onSurface.opaque(0.4, iReallyMeanIt: true)),
                const SizedBox(width: 6),
              ],
              Icon(Icons.schedule_rounded,
                  size: 14, color: colors.onSurface.opaque(0.5, iReallyMeanIt: true)),
              const SizedBox(width: 4),
              AnymeXText(
                announcement.publishedAt != null
                    ? timeago.format(announcement.publishedAt!)
                    : '',
                size: 12,
                color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
              ),
              const SizedBox(width: 6),
              AnymeXText('•',
                  size: 12, color: colors.onSurface.opaque(0.4, iReallyMeanIt: true)),
              const SizedBox(width: 6),
              Icon(Icons.visibility_outlined,
                  size: 14, color: colors.onSurface.opaque(0.5, iReallyMeanIt: true)),
              const SizedBox(width: 4),
              AnymeXText(
                '${announcement.viewCount}',
                size: 12,
                color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
              ),
            ],
          ),
          const SizedBox(height: 18),
          DiscordMarkdown(
            text: _normalizeAnnouncementMarkdown(announcement.fullContent),
            colorScheme: colors,
            baseStyle: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// The dashboard editor writes Discord-flavored markdown (bold, italic,
  /// ||spoilers||, images, GIFs, links) plus headings and bullet lists that
  /// the comment renderer treats as plain text. Normalize those two into
  /// DiscordMarkdown-friendly lines so announcements match comment styling.
  String _normalizeAnnouncementMarkdown(String raw) {
    final out = <String>[];
    for (final line in raw.split('\n')) {
      final trimmed = line.trimLeft();
      final header = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(trimmed);
      if (header != null) {
        out.add('**${header.group(2)}**');
        continue;
      }
      final bullet = RegExp(r'^[-*+]\s+(.*)$').firstMatch(trimmed);
      if (bullet != null) {
        out.add('• ${bullet.group(1)}');
        continue;
      }
      out.add(line);
    }
    return out.join('\n');
  }

  Widget _chip(BuildContext context, String label, Color color, IconData icon) {
    return AnymeXContainer(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      color: color.opaque(0.12, iReallyMeanIt: true),
      radius: 20,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          AnymeXText(
            label,
            size: 11,
            variant: TextVariant.semiBold,
            color: color,
          ),
        ],
      ),
    );
  }

  /// Shown when the full announcement can't be loaded (no id in legacy push,
  /// network error, or deleted announcement). Falls back to the push content
  /// itself instead of mixing into the comments flow.
  Widget _buildFallback(BuildContext context) {
    final colors = context.colors;
    final hasFallback =
        (widget.fallbackTitle ?? widget.fallbackBody ?? '').isNotEmpty;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasFallback) ...[
            AnymeXText(
              widget.fallbackTitle ?? 'Announcement',
              size: 20,
              variant: TextVariant.bold,
              maxLines: 20,
              softWrap: true,
            ),
            const SizedBox(height: 12),
            DiscordMarkdown(
              text: _normalizeAnnouncementMarkdown(widget.fallbackBody ?? ''),
              colorScheme: colors,
              baseStyle: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: colors.onSurface,
              ),
            ),
          ] else ...[
            const SizedBox(height: 24),
            Center(
              child: Column(
                children: [
                  Icon(Icons.campaign_outlined,
                      size: 44, color: colors.onSurface.opaque(0.3, iReallyMeanIt: true)),
                  const SizedBox(height: 12),
                  AnymeXText(context.l10n.announcementUnavailable, size: 16,
                      variant: TextVariant.semiBold),
                  const SizedBox(height: 6),
                  AnymeXText(
                    _loadFailed
                        ? context.l10n.couldNotLoadAnnouncement
                        : context.l10n.announcementNoLongerAvailable,
                    size: 12,
                    color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                    textAlign: TextAlign.center,
                  ),
                  if (_loadFailed) ...[
                    const SizedBox(height: 16),
                    AnymeXButton(
                      onTap: _retry,
                      height: 48,
                      elevation: 0,
                      backgroundColor: colors.primary,
                      foregroundColor: colors.onPrimary,
                      borderRadius: BorderRadius.circular(24),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded,
                              size: 18, color: colors.onPrimary),
                          const SizedBox(width: 8),
                          AnymeXText(
                            context.l10n.retry,
                            size: 14,
                            variant: TextVariant.semiBold,
                            color: colors.onPrimary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
