import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_data.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

enum EpisodeStyleType {
  minimal,
  compact,
  detailed,
}

class EpisodeStyle {
  final String id;
  final String name;
  final String description;
  final EpisodeStyleType styleType;
  final Widget Function(
    BuildContext context,
    Episode episode,
    bool isSelected,
    bool isWatched,
    double progress,
    Media? media,
    VoidCallback? onTap,
    VoidCallback? onLongPress, {
    Widget? downloadButton,
    bool isFirst,
    bool isLast,
  }) builder;

  const EpisodeStyle({
    required this.id,
    required this.name,
    required this.description,
    required this.styleType,
    required this.builder,
  });

  bool get isGrid => id == MediaEntryTileTheme.grid.name;
}

class EpisodeStyleRegistry {
  static final RxString currentStyleId =
      PlayerUiKeys.episodeStyle.get<String>('expressive').obs;

  static void setStyle(String id) {
    currentStyleId.value = id;
    PlayerUiKeys.episodeStyle.set(id);
  }

  static EpisodeStyle get activeStyle => getStyle(currentStyleId.value);

  static final List<EpisodeStyle> _styles = [
    for (final theme in MediaEntryTileTheme.values)
      EpisodeStyle(
        id: theme.name,
        name: theme.displayName,
        description: theme.description,
        styleType: theme == MediaEntryTileTheme.grid
            ? EpisodeStyleType.minimal
            : EpisodeStyleType.detailed,
        builder: (
          BuildContext context,
          Episode episode,
          bool isSelected,
          bool isWatched,
          double progress,
          Media? media,
          VoidCallback? onTap,
          VoidCallback? onLongPress, {
          Widget? downloadButton,
          bool isFirst = true,
          bool isLast = true,
        }) {
          String? durationLabel;
          if (episode.runtimeMinutes != null && episode.runtimeMinutes! > 0) {
            durationLabel = '${episode.runtimeMinutes}m';
          } else if (episode.durationInMilliseconds != null &&
              episode.durationInMilliseconds! > 0) {
            final mins = (episode.durationInMilliseconds! / 60000).round();
            if (mins > 0) durationLabel = '${mins}m';
          }
          final rating = (episode.rating != null && episode.rating! > 0)
              ? episode.rating!.toStringAsFixed(1)
              : null;
          final thumb = (episode.thumbnail != null &&
                  episode.thumbnail!.trim().isNotEmpty)
              ? episode.thumbnail
              : media?.cover ?? media?.poster;

          final epNum =
              formatEpisodeNumberLabel(episode.number, title: episode.title);
          final rawTitle = episode.title?.trim();
          final isGenericTitle = rawTitle == null ||
              rawTitle.isEmpty ||
              rawTitle.toLowerCase() == 'movie' ||
              rawTitle.toLowerCase() == 'full movie';
          final resolvedTitle = (isGenericTitle &&
                  media?.title != null &&
                  media!.title.trim().isNotEmpty)
              ? media.title.trim()
              : (rawTitle != null && rawTitle.isNotEmpty
                  ? rawTitle
                  : 'Episode $epNum');

          final data = MediaEntryTileData(
            numberLabel: epNum,
            title: resolvedTitle,
            description: episode.desc,
            thumbnail: thumb,
            dateLabel: episode.dateUpload,
            metaLabel: durationLabel,
            ratingText: rating,
            progress: progress,
            isCompleted: isWatched,
            isCurrent: isSelected,
            isFiller: episode.filler == true,
            isRecap: episode.isRecap == true,
            isAnime: true,
            onTap: onTap,
            onLongPress: onLongPress,
            trailingAction: downloadButton,
          );

          return buildMediaEntryTile(
            context,
            theme: theme,
            mode: MediaEntryTileMode.fromId(settingsController.entryTileMode),
            data: data,
            isFirst: isFirst,
            isLast: isLast,
          );
        },
      ),
  ];

  static List<EpisodeStyle> get styles => List.unmodifiable(_styles);

  static EpisodeStyle getStyle(String? id) {
    final resolved = MediaEntryTileTheme.fromId(id);
    return _styles.firstWhere(
      (s) => s.id == resolved.name,
      orElse: () => _styles.first,
    );
  }
}
