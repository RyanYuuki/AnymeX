import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NovelChaptersPanel extends StatelessWidget {
  final NovelReaderController controller;

  const NovelChaptersPanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      return ReaderChaptersPanel(
        isVisible: controller.showChapters.value,
        onClose: () => controller.showChapters.value = false,
        chapters: controller.chapters,
        currentChapter: controller.currentChapter.value,
        onChapterTap: (originalIndex, _) =>
            controller.navigateToChapter(originalIndex),
        bookmarksTab: _buildSavedTab(context),
      );
    });
  }

  Widget _buildSavedTab(BuildContext context) {
    final bookmarks = controller.bookmarks;
    final highlights = controller.highlights;

    if (bookmarks.isEmpty && highlights.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bookmarks_outlined,
                size: 36,
                color: context.colors.onSurfaceVariant.opaque(0.5),
              ),
              const SizedBox(height: 10),
              AnymeXText(
                'No bookmarks or highlights yet',
                size: 13,
                color: context.colors.onSurfaceVariant,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => controller.addBookmark(),
                icon: const Icon(Icons.bookmark_add_rounded, size: 18),
                label: const Text('Bookmark Current Spot'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FilledButton.tonalIcon(
            onPressed: () => controller.addBookmark(),
            icon: const Icon(Icons.bookmark_add_rounded, size: 18),
            label: const Text('Bookmark Current Spot'),
          ),
        ),
        for (int i = 0; i < bookmarks.length; i++)
          _buildAnnotationTile(
            context,
            icon: Icons.bookmark_rounded,
            title: (bookmarks[i]['chapterTitle'] ?? '').toString(),
            subtitle: (bookmarks[i]['preview'] ?? '').toString(),
            onTap: () {
              controller.showChapters.value = false;
              controller.jumpToAnnotation(bookmarks[i]);
            },
            onDelete: () => controller.removeBookmark(i),
          ),
        for (int i = 0; i < highlights.length; i++)
          _buildAnnotationTile(
            context,
            icon: Icons.format_quote_rounded,
            title: (highlights[i]['chapterTitle'] ?? '').toString(),
            subtitle: (highlights[i]['text'] ?? '').toString(),
            onTap: () {
              controller.showChapters.value = false;
              controller.jumpToAnnotation(highlights[i]);
            },
            onDelete: () => controller.removeHighlight(i),
          ),
      ],
    );
  }

  Widget _buildAnnotationTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required VoidCallback onDelete,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            decoration: BoxDecoration(
              color: context.colors.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: context.colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        title,
                        size: 12,
                        variant: TextVariant.semiBold,
                        color: context.colors.onSurface,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      AnymeXText(
                        subtitle,
                        size: 11,
                        color: context.colors.onSurfaceVariant,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: context.colors.onSurfaceVariant,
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
