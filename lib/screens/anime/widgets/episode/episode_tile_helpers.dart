import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

String resolveEpisodeNumber(Episode episode) =>
    formatEpisodeNumberLabel(episode.number, title: episode.title);

String resolveEpisodeTitle(Episode episode, Media? media) {
  final epNum = resolveEpisodeNumber(episode);
  final raw = episode.title?.trim();
  final isGeneric = raw == null ||
      raw.isEmpty ||
      raw.toLowerCase() == 'movie' ||
      raw.toLowerCase() == 'full movie';
  if (isGeneric && media?.title != null && media!.title.trim().isNotEmpty) {
    return media.title.trim();
  }
  return (raw != null && raw.isNotEmpty) ? raw : 'Episode $epNum';
}

String resolveEpisodeFallbackImage(Media? media) {
  if (media == null) return '';
  return (media.cover?.isNotEmpty ?? false) ? media.cover! : media.poster;
}

String resolveEpisodeImage(Episode episode, Media? media) {
  final fallback = resolveEpisodeFallbackImage(media);
  return (episode.thumbnail?.isNotEmpty ?? false)
      ? episode.thumbnail!
      : fallback;
}

String? formatEpisodeDuration(Episode episode) {
  final mins = episode.runtimeMinutes;
  if (mins != null && mins > 0) return '${mins}m';
  final ms = episode.durationInMilliseconds;
  if (ms != null && ms > 0) {
    final totalMins = (ms / 60000).round();
    if (totalMins > 0) return '${totalMins}m';
  }
  return null;
}

String? formatEpisodeReleaseDate(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  DateTime? parsed;
  final epoch = int.tryParse(trimmed);
  if (epoch != null && epoch > 0) {
    if (trimmed.length == 10) {
      parsed = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
    } else if (trimmed.length == 13) {
      parsed = DateTime.fromMillisecondsSinceEpoch(epoch);
    } else if (trimmed.length == 16) {
      parsed = DateTime.fromMillisecondsSinceEpoch(epoch ~/ 1000);
    } else if (epoch > 9999999999) {
      parsed = DateTime.fromMillisecondsSinceEpoch(epoch);
    } else {
      parsed = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
    }
  } else {
    parsed = DateTime.tryParse(trimmed);
  }

  if (parsed != null) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[parsed.month - 1]} ${parsed.day}, ${parsed.year}';
  }
  return trimmed;
}

Color resolveEpisodeBackgroundColor(
  BuildContext context, {
  required bool isSelected,
  required bool isFiller,
  required double normalOpacity,
  double fillerOpacity = 0.15,
  bool usePrimaryContainerOnSelected = false,
  bool useSurfaceContainerHighest = false,
}) {
  final colors = context.colors;
  if (isSelected) {
    return (usePrimaryContainerOnSelected
            ? colors.primaryContainer
            : colors.primary)
        .opaque(0.4, iReallyMeanIt: true);
  }
  if (isFiller) {
    return colors.tertiary.opaque(fillerOpacity, iReallyMeanIt: true);
  }
  final base = useSurfaceContainerHighest
      ? colors.surfaceContainerHighest
      : colors.secondaryContainer;
  return base.opaque(normalOpacity, iReallyMeanIt: true);
}

Widget buildEpisodeCardContainer(
  BuildContext context, {
  required Color color,
  required double radius,
  required EdgeInsetsGeometry padding,
  required Widget child,
}) {
  return Container(
    clipBehavior: Clip.antiAlias,
    padding: padding,
    decoration: AnymeXBorder.decoration(
      context,
      color: color,
      radius: radius,
    ),
    child: child,
  );
}

Widget buildEpisodeStatChip(
  BuildContext context, {
  required Widget child,
  Color? color,
  double radius = 8,
  EdgeInsetsGeometry padding =
      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
}) {
  final colors = context.colors;
  return Container(
    clipBehavior: Clip.antiAlias,
    padding: padding,
    decoration: AnymeXBorder.decoration(
      context,
      color: color ??
          colors.secondaryContainer.opaque(0.3, iReallyMeanIt: true),
      radius: radius,
      width: 0.75,
    ),
    child: child,
  );
}

Widget buildEpisodeThumbnail(
  BuildContext context, {
  required Episode episode,
  required double progress,
  required Media? media,
  double width = 160.0,
  double height = 96.0,
  double progressBarHeight = 3.5,
}) {
  final colors = context.colors;
  final epNum = resolveEpisodeNumber(episode);
  final imageUrl = resolveEpisodeImage(episode, media);
  final fallbackUrl = resolveEpisodeFallbackImage(media);
  final hasProgress = progress > 0.0 && progress <= 1.0;

  return SizedBox(
    width: width,
    height: height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnymeXImage(
            imageUrl: imageUrl,
            width: width,
            height: height,
            radius: 0,
            errorImage: fallbackUrl,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.surface.opaque(0.0, iReallyMeanIt: true),
                  colors.surface.opaque(0.68, iReallyMeanIt: true),
                ],
                stops: const [0.45, 1.0],
              ),
            ),
          ),
          if (hasProgress)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: colors.primary,
                ),
                child: Icon(
                  Icons.remove_red_eye_rounded,
                  color: colors.onPrimary,
                  size: 14,
                ),
              ),
            ),
          Positioned(
            bottom: hasProgress ? 9 : 7,
            left: 7,
            right: 7,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: AnymeXBorder.decoration(
                  context,
                  color: colors.surfaceContainerHighest
                      .opaque(0.85, iReallyMeanIt: true),
                  radius: 8,
                  width: 0.75,
                ),
                child: AnymeXText(
                  'EP $epNum',
                  size: 11,
                  variant: TextVariant.bold,
                  color: colors.onSurface,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          if (hasProgress)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: progressBarHeight,
                color: colors.onSurface.opaque(0.18, iReallyMeanIt: true),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget buildEpisodeMetaRow(
  BuildContext context,
  Episode episode, {
  bool showBadges = true,
  bool singleLine = false,
  double fontSize = 11,
}) {
  final colors = context.colors;
  final isFiller = episode.filler ?? false;
  final isRecap = episode.isRecap ?? false;
  final rating = episode.rating;
  final durationText = formatEpisodeDuration(episode);
  final releaseDate = formatEpisodeReleaseDate(episode.dateUpload);

  final items = <Widget>[];

  if (showBadges && isFiller) {
    items.add(
      buildEpisodeStatChip(
        context,
        color: colors.tertiaryContainer.opaque(0.3, iReallyMeanIt: true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: fontSize + 1,
              color: colors.tertiary,
            ),
            const SizedBox(width: 3),
            AnymeXText(
              context.l10n.filler,
              size: fontSize,
              variant: TextVariant.bold,
              color: colors.tertiary,
            ),
          ],
        ),
      ),
    );
  }

  if (showBadges && isRecap) {
    items.add(
      buildEpisodeStatChip(
        context,
        color: colors.secondaryContainer.opaque(0.3, iReallyMeanIt: true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.replay_rounded,
              size: fontSize + 1,
              color: colors.secondary,
            ),
            const SizedBox(width: 3),
            AnymeXText(
              'Recap',
              size: fontSize,
              variant: TextVariant.bold,
              color: colors.secondary,
            ),
          ],
        ),
      ),
    );
  }

  if (rating != null && rating > 0) {
    items.add(
      buildEpisodeStatChip(
        context,
        color: colors.primaryContainer.opaque(0.3, iReallyMeanIt: true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: fontSize + 2, color: colors.primary),
            const SizedBox(width: 3),
            AnymeXText(
              rating.toStringAsFixed(1),
              size: fontSize,
              variant: TextVariant.semiBold,
              color: colors.onSurface.opaque(0.92, iReallyMeanIt: true),
            ),
          ],
        ),
      ),
    );
  }

  if (durationText != null) {
    items.add(
      buildEpisodeStatChip(
        context,
        color: colors.secondaryContainer.opaque(0.3, iReallyMeanIt: true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule_rounded,
              size: fontSize + 1,
              color: colors.primary,
            ),
            const SizedBox(width: 3),
            AnymeXText(
              durationText,
              size: fontSize,
              variant: TextVariant.semiBold,
              color: colors.onSurface.opaque(0.9, iReallyMeanIt: true),
            ),
          ],
        ),
      ),
    );
  }

  if (releaseDate != null) {
    items.add(
      buildEpisodeStatChip(
        context,
        color: colors.secondaryContainer.opaque(0.3, iReallyMeanIt: true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: fontSize,
              color: colors.primary,
            ),
            const SizedBox(width: 3),
            AnymeXText(
              releaseDate,
              size: fontSize,
              variant: TextVariant.semiBold,
              color: colors.onSurface.opaque(0.9, iReallyMeanIt: true),
            ),
          ],
        ),
      ),
    );
  }

  if (items.isEmpty) return const SizedBox.shrink();

  if (singleLine) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            items[i],
          ],
        ],
      ),
    );
  }

  return Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: items,
  );
}
