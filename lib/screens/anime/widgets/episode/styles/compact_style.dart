import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/episode/episode_tile_helpers.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

class CompactEpisodeWidget extends StatelessWidget {
  final Episode episode;
  final bool isSelected;
  final bool isWatched;
  final double progress;
  final Media? media;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? downloadButton;

  const CompactEpisodeWidget({
    super.key,
    required this.episode,
    required this.isSelected,
    required this.isWatched,
    required this.progress,
    this.media,
    this.onTap,
    this.onLongPress,
    this.downloadButton,
  });

  @override
  Widget build(BuildContext context) {
    final isFiller = episode.filler ?? false;
    final bgColor = resolveEpisodeBackgroundColor(
      context,
      isSelected: isSelected,
      isFiller: isFiller,
      normalOpacity: 0.4,
    );
    final metaRow = buildEpisodeMetaRow(
      context,
      episode,
      singleLine: true,
      fontSize: 10.5,
    );

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Opacity(
        opacity: isWatched ? 0.5 : 1.0,
        child: buildEpisodeCardContainer(
          context,
          color: bgColor,
          radius: 16,
          padding: const EdgeInsets.all(6),
          child: Row(
            children: [
              buildEpisodeThumbnail(
                context,
                episode: episode,
                progress: progress,
                media: media,
                width: 156,
                height: 92,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      resolveEpisodeTitle(episode, media),
                      variant: TextVariant.bold,
                      size: 14,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      isMarquee: true,
                    ),
                    if (metaRow is! SizedBox) ...[
                      const SizedBox(height: 6),
                      metaRow,
                    ],
                  ],
                ),
              ),
              if (downloadButton != null) ...[
                const SizedBox(width: 4),
                downloadButton!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget buildCompactEpisodeStyle(
  BuildContext context,
  Episode episode,
  bool isSelected,
  bool isWatched,
  double progress,
  Media? media,
  VoidCallback? onTap,
  VoidCallback? onLongPress, {
  Widget? downloadButton,
}) {
  return CompactEpisodeWidget(
    episode: episode,
    isSelected: isSelected,
    isWatched: isWatched,
    progress: progress,
    media: media,
    onTap: onTap,
    onLongPress: onLongPress,
    downloadButton: downloadButton,
  );
}
