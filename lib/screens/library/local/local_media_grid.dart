import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:flutter/material.dart';

class LocalMediaGrid extends StatelessWidget {
  final List<OfflineMedia> entries;
  final ItemType type;
  final String? title;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;
  final String tagPrefix;
  final Future<void> Function()? onDeleted;

  const LocalMediaGrid({
    super.key,
    required this.entries,
    required this.type,
    this.title,
    this.shrinkWrap = false,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 24),
    this.tagPrefix = 'local',
    this.onDeleted,
  });

  int _columnCountForWidth(double width) {
    if (width < 600) return 3;
    return (width / 155).floor().clamp(3, 8);
  }

  Future<void> _openEntry(OfflineMedia entry) async {
    final media = Media.fromOfflineMedia(entry, type);
    final tag = '${entry.mediaId}-$tagPrefix-${type.name}';
    if (type == ItemType.anime) {
      await navigateWithAnimation(
          () => AnimeDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    } else if (type == ItemType.manga) {
      await navigateWithAnimation(
          () => MangaDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    } else {
      await navigateWithAnimation(
          () => NovelDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    }
  }

  Future<void> _confirmDelete(BuildContext context, OfflineMedia entry) async {
    final entryTitle = entry.name ?? context.l10n.media;
    await showDialog(
      context: context,
      builder: (dlgCtx) => AnymeXDialog(
        title: context.l10n.deleteEntry,
        message: context.l10n.deleteEntryConfirm(entryTitle),
        confirmText: context.l10n.delete,
        onConfirm: () async {
          final ok =
              await LocalLibraryController.to.deleteLocalEntry(entry, type);
          if (ok && context.mounted) {
            snackBar(context.l10n.entryDeleted(entryTitle));
            await onDeleted?.call();
          }
        },
      ),
    );
  }

  Widget _buildCard(BuildContext context, OfflineMedia entry) {
    final media = Media.fromOfflineMedia(entry, type);
    final itemData = CarouselData(
      id: media.id,
      title: media.title,
      romajiTitle: media.romajiTitle,
      englishTitle: media.englishTitle ?? media.title,
      poster: media.poster,
      extraData: type == ItemType.anime
          ? '${entry.episodes?.length ?? 0} Eps'
          : '${entry.chapters?.length ?? 0} Chs',
      source: type == ItemType.anime
          ? '${entry.episodes?.length ?? 0}'
          : '${entry.chapters?.length ?? 0}',
      releasing: false,
      servicesType: media.serviceType,
    );
    final tag = '${entry.mediaId}-$tagPrefix-${type.name}';

    return GestureDetector(
      onTap: () => _openEntry(entry),
      onLongPress: () => _confirmDelete(context, entry),
      child: MediaCardGate(
        itemData: itemData,
        tag: tag,
        variant: DataVariant.offline,
        type: type,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = _columnCountForWidth(constraints.maxWidth);
        final grid = GridView.builder(
          shrinkWrap: shrinkWrap,
          physics: shrinkWrap
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: title != null ? EdgeInsets.zero : padding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
            childAspectRatio: getGridCardAspectRatio(
              context: context,
              crossAxisCount: crossAxisCount,
              spacing: 12,
              padding: 32,
            ),
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) => _buildCard(context, entries[index]),
        );

        if (title == null) return grid;

        return Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AnymeXText(
                      title!,
                      variant: TextVariant.bold,
                      size: 16,
                    ),
                  ),
                  AnymeXText(
                    context.l10n.folderItemCount(entries.length),
                    size: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              grid,
            ],
          ),
        );
      },
    );
  }
}
