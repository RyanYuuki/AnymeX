import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_linear_indicator.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_data.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

enum MediaEntryTileTheme {
  expressive,
  ticket,
  notch,
  grid,
  segmented;

  String get displayName => switch (this) {
        MediaEntryTileTheme.expressive => 'Expressive',
        MediaEntryTileTheme.ticket => 'Ticket',
        MediaEntryTileTheme.notch => 'Notch',
        MediaEntryTileTheme.grid => 'Grid',
        MediaEntryTileTheme.segmented => 'Segmented',
      };

  String get description => switch (this) {
        MediaEntryTileTheme.expressive =>
          'Thumbnail card with clover progress ring and connective status pills',
        MediaEntryTileTheme.ticket =>
          'Perforated ticket stub with number badge and dashed divider',
        MediaEntryTileTheme.notch =>
          'Concave corner cutout with clover play button and connective pills',
        MediaEntryTileTheme.grid =>
          'Compact 8-leaf clover grid showing episode or chapter numbers',
        MediaEntryTileTheme.segmented =>
          'Segmented progress bar with clover action badge and connective pills',
      };

  static MediaEntryTileTheme fromId(String? id) {
    if (id == null || id.isEmpty) return MediaEntryTileTheme.expressive;
    for (final value in MediaEntryTileTheme.values) {
      if (value.name == id) return value;
    }
    return MediaEntryTileTheme.expressive;
  }
}

enum MediaEntryTileMode {
  minimal,
  simple,
  detailed;

  String get displayName => switch (this) {
        MediaEntryTileMode.minimal => 'Minimal',
        MediaEntryTileMode.simple => 'Simple',
        MediaEntryTileMode.detailed => 'Detailed',
      };

  static MediaEntryTileMode fromId(String? id) {
    if (id == null || id.isEmpty) return MediaEntryTileMode.detailed;
    for (final value in MediaEntryTileMode.values) {
      if (value.name == id) return value;
    }
    return MediaEntryTileMode.detailed;
  }
}

Widget buildMediaEntryTile(
  BuildContext context, {
  required MediaEntryTileTheme theme,
  required MediaEntryTileData data,
  MediaEntryTileMode mode = MediaEntryTileMode.detailed,
  bool isFirst = true,
  bool isLast = true,
}) {
  return switch (theme) {
    MediaEntryTileTheme.expressive => _buildExpressiveTile(
        context,
        data,
        mode,
        isFirst: isFirst,
        isLast: isLast,
      ),
    MediaEntryTileTheme.ticket => _buildTicketTile(
        context,
        data,
        mode,
        isFirst: isFirst,
        isLast: isLast,
      ),
    MediaEntryTileTheme.notch => _buildNotchTile(
        context,
        data,
        mode,
        isFirst: isFirst,
        isLast: isLast,
      ),
    MediaEntryTileTheme.grid => _buildGridTile(context, data),
    MediaEntryTileTheme.segmented => _buildSegmentedTile(
        context,
        data,
        mode,
        isFirst: isFirst,
        isLast: isLast,
      ),
  };
}

BorderRadius _resolveEntryRadius(
  double outer, {
  required bool isFirst,
  required bool isLast,
}) {
  final top = isFirst ? outer : 6.0;
  final bottom = isLast ? outer : 6.0;
  return BorderRadius.vertical(
    top: Radius.circular(top),
    bottom: Radius.circular(bottom),
  );
}

SliverGridDelegate buildMediaEntryGridDelegate(BuildContext context) {
  return const SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 76,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    mainAxisExtent: 68,
  );
}

class _PillSpec {
  final String text;
  final IconData? icon;
  final Color bg;
  final Color fg;

  const _PillSpec({
    required this.text,
    this.icon,
    required this.bg,
    required this.fg,
  });
}

Widget _buildConnectivePillRow(
  BuildContext context,
  MediaEntryTileData data, {
  required MediaEntryTileMode mode,
  bool includeRating = true,
}) {
  if (mode == MediaEntryTileMode.minimal) return const SizedBox.shrink();

  final colors = context.colors;
  final isDetailed = mode == MediaEntryTileMode.detailed;
  final specs = <_PillSpec>[
    if (data.isCurrent)
      _PillSpec(
        text: data.isAnime ? 'Watching' : 'Reading',
        bg: colors.tertiary,
        fg: colors.onTertiary,
      ),
    if (isDetailed && data.hasMusic)
      _PillSpec(
        text: 'BGM',
        icon: Icons.music_note_rounded,
        bg: colors.tertiaryContainer,
        fg: colors.onTertiaryContainer,
      ),
    if (data.metaLabel != null && data.metaLabel!.isNotEmpty)
      _PillSpec(
        text: data.metaLabel!,
        icon: data.isAnime ? Icons.schedule_rounded : Icons.translate_rounded,
        bg: colors.secondaryContainer,
        fg: colors.onSecondaryContainer,
      ),
    if (data.dateLabel != null && data.dateLabel!.isNotEmpty)
      _PillSpec(
        text: data.dateLabel!,
        icon: Icons.calendar_today_rounded,
        bg: colors.primaryContainer,
        fg: colors.onPrimaryContainer,
      ),
    if (isDetailed && data.isFiller)
      _PillSpec(
        text: 'Filler',
        bg: colors.tertiaryContainer,
        fg: colors.onTertiaryContainer,
      ),
    if (isDetailed && data.isRecap)
      _PillSpec(
        text: 'Recap',
        bg: colors.secondaryContainer,
        fg: colors.onSecondaryContainer,
      ),
    if (data.isLocked)
      _PillSpec(
        text: 'Locked',
        icon: Icons.lock_rounded,
        bg: colors.tertiary,
        fg: colors.onTertiary,
      ),
    if (isDetailed &&
        includeRating &&
        data.ratingText != null &&
        data.ratingText!.isNotEmpty)
      _PillSpec(
        text: '★ ${data.ratingText}',
        bg: colors.primary,
        fg: colors.onPrimary,
      ),
  ];

  if (specs.isEmpty) return const SizedBox.shrink();

  return Wrap(
    spacing: 3,
    runSpacing: 4,
    children: [
      for (var i = 0; i < specs.length; i++)
        _buildConnectivePill(
          specs[i],
          isFirst: i == 0,
          isLast: i == specs.length - 1,
        ),
    ],
  );
}

Widget _buildConnectivePill(
  _PillSpec spec, {
  required bool isFirst,
  required bool isLast,
}) {
  final leftR = isFirst ? 14.0 : 4.0;
  final rightR = isLast ? 14.0 : 4.0;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
    decoration: BoxDecoration(
      color: spec.bg,
      borderRadius: BorderRadius.horizontal(
        left: Radius.circular(leftR),
        right: Radius.circular(rightR),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (spec.icon != null) ...[
          Icon(spec.icon, size: 11, color: spec.fg),
          const SizedBox(width: 4),
        ],
        AnymeXText(
          spec.text,
          size: 10.5,
          variant: TextVariant.bold,
          color: spec.fg,
          maxLines: 1,
        ),
      ],
    ),
  );
}

Widget _buildExpressiveTile(
  BuildContext context,
  MediaEntryTileData data,
  MediaEntryTileMode mode, {
  bool isFirst = true,
  bool isLast = true,
}) {
  final colors = context.colors;
  final activeColor = data.isCurrent ? colors.tertiary : colors.primary;
  final onActiveColor = data.isCurrent ? colors.onTertiary : colors.onPrimary;
  final unit = data.isAnime ? 'EP' : 'CH';
  final itemType = data.isAnime ? ItemType.anime : ItemType.manga;
  final showThumb = mode != MediaEntryTileMode.minimal && data.hasThumbnail;
  final showDesc = mode == MediaEntryTileMode.detailed &&
      data.description != null &&
      data.description!.trim().isNotEmpty;
  final tileRadius = BorderRadius.circular(22);

  return Opacity(
    opacity: data.isCompleted && !data.isCurrent ? 0.65 : 1.0,
    child: AnymeXBorder(
      borderRadius: tileRadius,
      child: Material(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: tileRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: data.onTap,
          onLongPress: data.onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (showThumb) ...[
                      SizedBox(
                        width: 118,
                        height: 76,
                        child: AnymeXBorder(
                          radius: 16,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AnymeXImage(
                                  imageUrl: data.thumbnail!,
                                  radius: 0,
                                  height: double.infinity,
                                  width: double.infinity,
                                ),
                                Positioned(
                                  left: 6,
                                  top: 6,
                                  child: CardOverlayPill(
                                    text: '$unit ${data.numberLabel}',
                                    fontSize: 10.5,
                                    backgroundColor: activeColor,
                                    textColor: onActiveColor,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ] else ...[
                      M3EShapeContainer(
                        kind: getAppAccentShapeKind(),
                        width: 44,
                        height: 44,
                        color: data.isCurrent
                            ? colors.tertiary
                            : colors.primaryContainer,
                        child: Center(
                          child: AnymeXText(
                            data.numberLabel,
                            size: 13.5,
                            variant: TextVariant.bold,
                            color: data.isCurrent
                                ? colors.onTertiary
                                : colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            data.title?.isNotEmpty == true
                                ? data.title!
                                : '${data.isAnime ? 'Episode' : 'Chapter'} ${data.numberLabel}',
                            size: 15,
                            variant: TextVariant.bold,
                            maxLines: mode == MediaEntryTileMode.minimal ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (showDesc) ...[
                            const SizedBox(height: 3),
                            AnymeXText(
                              data.description!.trim(),
                              size: 12,
                              color: colors.onSurfaceVariant,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (mode == MediaEntryTileMode.simple) ...[
                            const SizedBox(height: 6),
                            _buildConnectivePillRow(context, data, mode: mode),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    data.trailingAction ??
                        CloverProgressPlayButton(
                          size: 46,
                          cloverSize: 36,
                          strokeWidth: 3.5,
                          iconSize: 19,
                          progress: data.progress,
                          showRing: data.progress > 0,
                          type: itemType,
                        ),
                  ],
                ),
                if (mode == MediaEntryTileMode.detailed) ...[
                  const SizedBox(height: 10),
                  _buildConnectivePillRow(context, data, mode: mode),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildTicketTile(
  BuildContext context,
  MediaEntryTileData data,
  MediaEntryTileMode mode, {
  bool isFirst = true,
  bool isLast = true,
}) {
  final colors = context.colors;
  const stubWidth = 72.0;
  final unit = data.isAnime ? 'EP' : 'CH';
  final showDesc = mode == MediaEntryTileMode.detailed &&
      data.description != null &&
      data.description!.trim().isNotEmpty;
  final showPills = mode != MediaEntryTileMode.minimal;
  final tileRadius = _resolveEntryRadius(18, isFirst: isFirst, isLast: isLast);

  return Opacity(
    opacity: data.isCompleted && !data.isCurrent ? 0.65 : 1.0,
    child: ClipPath(
      clipper: _HorizontalTicketClipper(
        borderRadius: tileRadius,
        seamX: stubWidth,
        notchRadius: 10,
      ),
      child: Material(
        color: colors.surfaceContainerHighest.opaque(0.28, iReallyMeanIt: true),
        child: InkWell(
          onTap: data.onTap,
          onLongPress: data.onLongPress,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: stubWidth,
                  color: data.isCurrent ? colors.tertiary : colors.primaryFixed,
                  padding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: mode == MediaEntryTileMode.minimal ? 10 : 14,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnymeXText(
                        unit,
                        size: 10.5,
                        variant: TextVariant.bold,
                        color: (data.isCurrent
                                ? colors.onTertiary
                                : colors.onPrimaryFixed)
                            .opaque(0.75, iReallyMeanIt: true),
                      ),
                      AnymeXText(
                        data.numberLabel,
                        size: 22,
                        variant: TextVariant.bold,
                        color: data.isCurrent
                            ? colors.onTertiary
                            : colors.onPrimaryFixed,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                CustomPaint(
                  size: const Size(2, double.infinity),
                  painter: _VerticalDashPainter(
                    color: colors.onSurfaceVariant
                        .opaque(0.35, iReallyMeanIt: true),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      mode == MediaEntryTileMode.minimal ? 10 : 12,
                      14,
                      mode == MediaEntryTileMode.minimal ? 10 : 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnymeXText(
                          data.title?.isNotEmpty == true
                              ? data.title!
                              : '${data.isAnime ? 'Episode' : 'Chapter'} ${data.numberLabel}',
                          size: 15,
                          variant: TextVariant.bold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (showDesc) ...[
                          const SizedBox(height: 3),
                          AnymeXText(
                            data.description!.trim(),
                            size: 12,
                            color: colors.onSurfaceVariant,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        if (showPills) ...[
                          const SizedBox(height: 8),
                          _buildConnectivePillRow(context, data, mode: mode),
                        ],
                        if (mode != MediaEntryTileMode.minimal &&
                            data.progress > 0) ...[
                          const SizedBox(height: 8),
                          AnymeXLinearIndicator(
                            value: data.progress.clamp(0.0, 1.0),
                            minHeight: 4,
                            color: data.isCurrent
                                ? colors.tertiary
                                : colors.primary,
                            backgroundColor: colors.surfaceContainerHighest
                                .opaque(0.65, iReallyMeanIt: true),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (data.trailingAction != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Center(child: data.trailingAction!),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildNotchTile(
  BuildContext context,
  MediaEntryTileData data,
  MediaEntryTileMode mode, {
  bool isFirst = true,
  bool isLast = true,
}) {
  final colors = context.colors;
  final activeColor = data.isCurrent ? colors.tertiary : colors.primary;
  final onActiveColor = data.isCurrent ? colors.onTertiary : colors.onPrimary;
  final unit = data.isAnime ? 'EP' : 'CH';
  final itemType = data.isAnime ? ItemType.anime : ItemType.manga;
  final showThumb = mode != MediaEntryTileMode.minimal && data.hasThumbnail;
  final showDesc = mode == MediaEntryTileMode.detailed &&
      data.description != null &&
      data.description!.trim().isNotEmpty;
  final showPills = mode != MediaEntryTileMode.minimal;
  final topR = isFirst ? 22.0 : 6.0;
  final bottomLeftR = isLast ? 22.0 : 6.0;

  return Opacity(
    opacity: data.isCompleted && !data.isCurrent ? 0.65 : 1.0,
    child: Stack(
      children: [
        ClipPath(
          clipper: _TileNotchClipper(
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(topR),
              topRight: Radius.circular(topR),
              bottomLeft: Radius.circular(bottomLeftR),
              bottomRight: const Radius.circular(22),
            ),
            notchSize: 54,
            innerRadius: 20,
            filletRadius: 14,
          ),
          child: Material(
            color: colors.surfaceContainerHighest
                .opaque(0.28, iReallyMeanIt: true),
            child: InkWell(
              onTap: data.onTap,
              onLongPress: data.onLongPress,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 60, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (showThumb) ...[
                          SizedBox(
                            width: 104,
                            height: 68,
                            child: AnymeXBorder(
                              radius: 14,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    AnymeXImage(
                                      imageUrl: data.thumbnail!,
                                      radius: 0,
                                      height: double.infinity,
                                      width: double.infinity,
                                    ),
                                    Positioned(
                                      left: 5,
                                      top: 5,
                                      child: CardOverlayPill(
                                        text: '$unit ${data.numberLabel}',
                                        fontSize: 10,
                                        backgroundColor: activeColor,
                                        textColor: onActiveColor,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!showThumb) ...[
                                CardOverlayPill(
                                  text: '$unit ${data.numberLabel}',
                                  fontSize: 10.5,
                                  backgroundColor: activeColor,
                                  textColor: onActiveColor,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2.5,
                                  ),
                                ),
                                const SizedBox(height: 5),
                              ],
                              AnymeXText(
                                data.title?.isNotEmpty == true
                                    ? data.title!
                                    : '${data.isAnime ? 'Episode' : 'Chapter'} ${data.numberLabel}',
                                size: 14.5,
                                variant: TextVariant.bold,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (showPills) ...[
                                const SizedBox(height: 6),
                                _buildConnectivePillRow(
                                  context,
                                  data,
                                  mode: mode,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (showDesc) ...[
                      const SizedBox(height: 8),
                      AnymeXText(
                        data.description!.trim(),
                        size: 12,
                        color: colors.onSurfaceVariant,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: GestureDetector(
            onTap: data.onTap,
            child: CloverProgressPlayButton(
              size: 46,
              cloverSize: 38,
              strokeWidth: 3.5,
              iconSize: 20,
              progress: data.progress,
              showRing: data.progress > 0,
              type: itemType,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _buildGridTile(
  BuildContext context,
  MediaEntryTileData data,
) {
  final colors = context.colors;
  final bg = data.isCurrent ? colors.tertiary : colors.primaryContainer;
  final fg = data.isCurrent ? colors.onTertiary : colors.onPrimaryContainer;
  final ringColor = data.isCurrent ? colors.tertiary : colors.primary;

  return Opacity(
    opacity: data.isCompleted && !data.isCurrent ? 0.6 : 1.0,
    child: Center(
      child: GestureDetector(
        onTap: data.onTap,
        onLongPress: data.onLongPress,
        child: SizedBox(
          width: 64,
          height: 64,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (data.progress > 0)
                CustomPaint(
                  size: const Size(64, 64),
                  painter: ProgressRingPainter(
                    progress: data.progress.clamp(0.0, 1.0),
                    activeColor: ringColor,
                    trackColor: colors.surfaceContainerHighest
                        .opaque(0.75, iReallyMeanIt: true),
                    strokeWidth: 3.5,
                  ),
                ),
              M3EShapeContainer(
                kind: getAppAccentShapeKind(),
                width: 52,
                height: 52,
                color: bg,
                child: Center(
                  child: AnymeXText(
                    data.numberLabel,
                    size: data.numberLabel.length > 3 ? 11.5 : 13.5,
                    variant: TextVariant.bold,
                    color: fg,
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _buildSegmentedTile(
  BuildContext context,
  MediaEntryTileData data,
  MediaEntryTileMode mode, {
  bool isFirst = true,
  bool isLast = true,
}) {
  final colors = context.colors;
  final activeColor = data.isCurrent ? colors.tertiary : colors.primary;
  final onActiveColor = data.isCurrent ? colors.onTertiary : colors.onPrimary;
  const totalSegments = 10;
  final filledSegments =
      (data.progress.clamp(0.0, 1.0) * totalSegments).round();
  final unit = data.isAnime ? 'Episode' : 'Chapter';
  final shortUnit = data.isAnime ? 'EP' : 'CH';
  final itemType = data.isAnime ? ItemType.anime : ItemType.manga;
  final showThumb = mode != MediaEntryTileMode.minimal && data.hasThumbnail;
  final showDesc = mode == MediaEntryTileMode.detailed &&
      data.description != null &&
      data.description!.trim().isNotEmpty;
  final showPills = mode != MediaEntryTileMode.minimal;
  final tileRadius = BorderRadius.circular(20);

  return Opacity(
    opacity: data.isCompleted && !data.isCurrent ? 0.65 : 1.0,
    child: AnymeXBorder(
      borderRadius: tileRadius,
      child: Material(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: tileRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: data.onTap,
          onLongPress: data.onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (showThumb) ...[
                      SizedBox(
                        width: 84,
                        height: 54,
                        child: AnymeXBorder(
                          radius: 12,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AnymeXImage(
                                  imageUrl: data.thumbnail!,
                                  radius: 0,
                                  height: double.infinity,
                                  width: double.infinity,
                                ),
                                Positioned(
                                  left: 4,
                                  top: 4,
                                  child: CardOverlayPill(
                                    text: '$shortUnit ${data.numberLabel}',
                                    fontSize: 9.5,
                                    backgroundColor: activeColor,
                                    textColor: onActiveColor,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ] else
                      CloverProgressPlayButton(
                        size: 42,
                        cloverSize: 32,
                        strokeWidth: 3.5,
                        iconSize: 17,
                        progress: data.progress,
                        showRing: data.progress > 0,
                        type: itemType,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!showThumb)
                            AnymeXText(
                              '$unit ${data.numberLabel}',
                              size: 11.5,
                              variant: TextVariant.bold,
                              color: activeColor,
                            ),
                          AnymeXText(
                            data.title?.isNotEmpty == true
                                ? data.title!
                                : '$unit ${data.numberLabel}',
                            size: 14.5,
                            variant: TextVariant.bold,
                            maxLines: showThumb ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (showPills) ...[
                            const SizedBox(height: 6),
                            _buildConnectivePillRow(context, data, mode: mode),
                          ],
                        ],
                      ),
                    ),
                    if (data.trailingAction != null) ...[
                      const SizedBox(width: 8),
                      data.trailingAction!,
                    ],
                  ],
                ),
                if (showDesc) ...[
                  const SizedBox(height: 8),
                  AnymeXText(
                    data.description!.trim(),
                    size: 12,
                    color: colors.onSurfaceVariant,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (mode != MediaEntryTileMode.minimal) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < totalSegments; i++) ...[
                        if (i > 0) const SizedBox(width: 3),
                        Expanded(
                          child: Container(
                            height: 5,
                            decoration: BoxDecoration(
                              color: i < filledSegments
                                  ? activeColor
                                  : colors.surfaceContainerHighest
                                      .opaque(0.7, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _HorizontalTicketClipper extends CustomClipper<Path> {
  final BorderRadius borderRadius;
  final double seamX;
  final double notchRadius;

  const _HorizontalTicketClipper({
    required this.borderRadius,
    required this.seamX,
    required this.notchRadius,
  });

  @override
  Path getClip(Size size) {
    final outer = Path()
      ..addRRect(borderRadius.toRRect(Rect.fromLTWH(0, 0, size.width, size.height)));
    final notches = Path()
      ..addOval(Rect.fromCircle(center: Offset(seamX, 0), radius: notchRadius))
      ..addOval(Rect.fromCircle(
          center: Offset(seamX, size.height), radius: notchRadius));
    return Path.combine(PathOperation.difference, outer, notches);
  }

  @override
  bool shouldReclip(covariant _HorizontalTicketClipper oldClipper) =>
      oldClipper.borderRadius != borderRadius ||
      oldClipper.seamX != seamX ||
      oldClipper.notchRadius != notchRadius;
}

class _VerticalDashPainter extends CustomPainter {
  final Color color;

  const _VerticalDashPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    const dash = 4.0;
    const gap = 3.0;
    double y = 10;
    while (y < size.height - 10) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + dash).clamp(0.0, size.height - 10)),
        paint,
      );
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalDashPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TileNotchClipper extends CustomClipper<Path> {
  final BorderRadius borderRadius;
  final double notchSize;
  final double innerRadius;
  final double filletRadius;

  const _TileNotchClipper({
    required this.borderRadius,
    required this.notchSize,
    required this.innerRadius,
    required this.filletRadius,
  });

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final x0 = w - notchSize;
    final y0 = h - notchSize;
    final r = innerRadius;
    final f = filletRadius;

    final base = Path()
      ..addRRect(borderRadius.toRRect(Rect.fromLTWH(0, 0, w, h)));

    final cutout = Path()
      ..moveTo(w, y0 - f)
      ..arcToPoint(
        Offset(w - f, y0),
        radius: Radius.circular(f),
        clockwise: true,
      )
      ..lineTo(x0 + r, y0)
      ..arcToPoint(
        Offset(x0, y0 + r),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(x0, h - f)
      ..arcToPoint(
        Offset(x0 - f, h),
        radius: Radius.circular(f),
        clockwise: true,
      )
      ..lineTo(w, h)
      ..close();

    return Path.combine(PathOperation.difference, base, cutout);
  }

  @override
  bool shouldReclip(covariant _TileNotchClipper oldClipper) =>
      oldClipper.borderRadius != borderRadius ||
      oldClipper.notchSize != notchSize ||
      oldClipper.innerRadius != innerRadius ||
      oldClipper.filletRadius != filletRadius;
}
