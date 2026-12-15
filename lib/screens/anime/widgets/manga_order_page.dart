import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/mangaupdates/manga_order.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/utils/anime_adaptation_util.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';

class MangaOrderPage extends StatefulWidget {
  final Media media;
  final List<MangaOrderSeason>? initialData;

  const MangaOrderPage({
    super.key,
    required this.media,
    this.initialData,
  });

  @override
  State<MangaOrderPage> createState() => _MangaOrderPageState();
}

class _MangaOrderPageState extends State<MangaOrderPage> {
  bool isLoading = true;
  List<MangaOrderSeason> seasons = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      seasons = widget.initialData!;
      isLoading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final data = await MangaAnimeUtil.getMangaOrder(widget.media);
    if (!mounted) return;
    setState(() {
      seasons = data;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      body: Column(
        children: [
          NestedHeader(title: context.l10n.mangaOrder),
          Expanded(
            child: Builder(
              builder: (context) {
                if (isLoading) {
                  return const Center(child: AnymeXProgressIndicator());
                }
                if (seasons.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: AnymeXText(
                        context.l10n.noMangaOrderFound,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  children: [
                    for (var i = 0; i < seasons.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10.0),
                        child: _buildSeasonCard(context, seasons[i], i + 1),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 8),
                      child: AnymeXText(
                        context.l10n.mangaOrderNote,
                        size: 11,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeasonCard(
      BuildContext context, MangaOrderSeason season, int index) {
    final colors = context.colors;
    final nextChapter = season.nextChapter;
    final start = season.startChapterLabel;
    final end = season.endChapterLabel;

    final adaptedText = (start != null && end != null)
        ? context.l10n.mangaOrderAdaptedChapters(start, end)
        : (start != null)
            ? context.l10n.mangaOrderAdaptedFromChapter(start)
            : (end != null)
                ? context.l10n.mangaOrderChapterStopped(end)
                : '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainer.opaque(0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant.opaque(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: AnymeXText(
                  '$index',
                  size: 12,
                  variant: TextVariant.bold,
                  color: colors.onPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AnymeXText(
                  season.label.isNotEmpty ? season.label : context.l10n.season,
                  variant: TextVariant.bold,
                  size: 15,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (nextChapter != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: AnymeXText(
                    'Ch. $nextChapter',
                    size: 11,
                    variant: TextVariant.bold,
                    color: colors.onPrimaryContainer,
                  ),
                ),
            ],
          ),
          if (nextChapter != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.menu_book_rounded, size: 16, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: AnymeXText(
                    context.l10n.startReadingFromChapter(nextChapter),
                    size: 14,
                    variant: TextVariant.semiBold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ],
          if (adaptedText.isNotEmpty) ...[
            const SizedBox(height: 6),
            AnymeXText(
              adaptedText,
              size: 12,
              color: colors.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
  }
}
