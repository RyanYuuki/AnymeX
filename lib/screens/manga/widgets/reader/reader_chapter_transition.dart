import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

class ReaderChapterTransition extends StatelessWidget {
  const ReaderChapterTransition({
    super.key,
    required this.isNext,
    required this.currentChapter,
    required this.targetChapter,
    required this.posterUrl,
    this.isLoading = false,
  });

  final bool isNext;
  final Chapter currentChapter;
  final Chapter? targetChapter;
  final String posterUrl;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final topChapter = isNext ? currentChapter : targetChapter;
    final bottomChapter = isNext ? targetChapter : currentChapter;
    final topLabel = isNext ? 'Finished' : 'Previous Chapter';
    final bottomLabel =
        isNext ? context.l10n.nextChapter : context.l10n.currentChapter;
    final fallback =
        isNext ? context.l10n.noNextChapter : context.l10n.noPreviousChapter;
    final gap = _calculateGap(currentChapter, targetChapter, isNext);
    final scheme = context.colors;

    return ClipRRect(
      borderRadius: BorderRadius.circular(0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (posterUrl.isNotEmpty && posterUrl != '?')
            AnymeXImage(
              imageUrl: posterUrl,
              width: double.infinity,
              height: double.infinity,
              radius: 0,
              fit: BoxFit.cover,
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.opaque(0.78, iReallyMeanIt: true),
                  scheme.surface.opaque(0.86, iReallyMeanIt: true),
                  Colors.black.opaque(0.82, iReallyMeanIt: true),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.opaque(0.08, iReallyMeanIt: true),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: scheme.surface.opaque(0.72, iReallyMeanIt: true),
                    border: Border.all(
                      color: Colors.white.opaque(0.14, iReallyMeanIt: true),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.opaque(0.35, iReallyMeanIt: true),
                        blurRadius: 26,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [

                        topChapter != null
                            ? _buildChapterCard(
                                context,
                                label: topLabel,
                                chapter: topChapter,
                                isTarget: !isNext,
                                icon: !isNext
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.check_rounded,
                              )
                            : _buildNoChapterCard(context, fallback),
                        const SizedBox(height: 12),
                        _buildDirectionDivider(context),
                        const SizedBox(height: 12),
                        if (gap > 0) ...[
                          _buildGapWarning(context, gap),
                          const SizedBox(height: 12),
                        ],
                        bottomChapter != null
                            ? _buildChapterCard(
                                context,
                                label: bottomLabel,
                                chapter: bottomChapter,
                                isTarget: isNext,
                                icon: isNext
                                    ? Icons.keyboard_arrow_down_rounded
                                    : Icons.play_arrow_rounded,
                              )
                            : _buildNoChapterCard(context, fallback),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChapterCard(
    BuildContext context, {
    required String label,
    required Chapter chapter,
    required bool isTarget,
    required IconData icon,
  }) {
    final scheme = context.colors;
    final title = chapter.title?.trim().isNotEmpty == true
        ? chapter.title!.trim()
        : 'Chapter ${chapter.formattedNumber}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(16),
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: isTarget
            ? scheme.primary.opaque(0.16, iReallyMeanIt: true)
            : scheme.onSurface.opaque(0.06, iReallyMeanIt: true),
        border: Border.all(
          color: isTarget
              ? scheme.primary.opaque(0.5, iReallyMeanIt: true)
              : Colors.white.opaque(0.12, iReallyMeanIt: true),
          width: isTarget ? 1.3 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isTarget
                  ? scheme.primary.opaque(0.14, iReallyMeanIt: true)
                  : scheme.onSurface.opaque(0.06, iReallyMeanIt: true),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isTarget ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText.semiBold(label.toUpperCase(),
                  size: 11,
                  color: isTarget ? scheme.primary : scheme.onSurfaceVariant,
                  maxLines: 1,
                ),
                const SizedBox(height: 6),
                AnymeXText.bold(title,
                  size: 18,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (chapter.scanlator?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 4),
                  AnymeXText(chapter.scanlator!,
                    size: 12,
                    color: scheme.onSurface.opaque(0.58, iReallyMeanIt: true),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (isTarget && isLoading) ...[
            const SizedBox(width: 14),
            Align(
              alignment: Alignment.center,
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNoChapterCard(BuildContext context, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: context.colors.outline.opaque(0.08, iReallyMeanIt: true),
        border: Border.all(color: Colors.white.opaque(0.12, iReallyMeanIt: true)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: context.colors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnymeXText(text,
              color: context.colors.onSurface.opaque(0.82, iReallyMeanIt: true),
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGapWarning(BuildContext context, int gap) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: context.colors.error.opaque(0.08, iReallyMeanIt: true),
        border: Border.all(color: context.colors.error.opaque(0.3, iReallyMeanIt: true)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: context.colors.error,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnymeXText.semiBold(
              context.l10n.missingChaptersBetween(gap),
              color: context.colors.error,
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDirectionDivider(BuildContext context) {
    final scheme = context.colors;
    return Center(
      child: Icon(
        isNext
            ? Icons.keyboard_double_arrow_down_rounded
            : Icons.keyboard_double_arrow_up_rounded,
        size: 22,
        color: scheme.onSurface.opaque(0.25, iReallyMeanIt: true),
      ),
    );
  }

  static int _calculateGap(Chapter from, Chapter? to, bool isNext) {
    if (to == null) return 0;
    final fromNum = from.number;
    final toNum = to.number;
    if (fromNum == null || toNum == null) return 0;
    final gap =
        isNext ? (toNum - fromNum - 1).toInt() : (fromNum - toNum - 1).toInt();
    return gap > 0 ? gap : 0;
  }
}
