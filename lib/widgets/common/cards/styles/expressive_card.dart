import 'dart:math' as math;

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class ExpressiveCardStyle implements MediaCardStyle {
  @override
  String get id => 'expressive';
  @override
  String get displayName => 'Clover';
  @override
  String get description =>
      'Asymmetric corners with scalloped score badge and clover progress play ring.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(0, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(0, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(0, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return ExpressiveCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class ExpressiveCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const ExpressiveCard({
    super.key,
    required super.itemData,
    required super.tag,
    required this.variant,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final colors = context.colors;
    final config = settingsController.customCardStyle;
    final cardW = config.cardWidth(desktop, 0);
    final s = cardW / 208.0;
    final bottomH = config.getBottomHeight(0, desktop);
    final progress = parseCardProgress(itemData, variant, type);
    final showProgress = hasCardUserProgress(variant, progress);
    final score = resolveOverlayScore(itemData, variant, type);
    final subtitle = showProgress
        ? progress.longLabel(type)
        : buildCardMetaSubtitle(itemData, variant, type, progress);
    final bigR = (40.0 * s).clamp(24.0, 42.0);
    final smallR = (16.0 * s).clamp(10.0, 18.0);
    final badgeSize = (46.0 * s).clamp(32.0, 48.0);
    final ringSize = (50.0 * s).clamp(36.0, 52.0);
    final cloverSize = ringSize - (10.0 * s).clamp(7.0, 11.0);
    final inset = (8.0 * s).clamp(5.0, 10.0);

    final posterRadius = BorderRadius.only(
      topLeft: Radius.circular(bigR),
      topRight: Radius.circular(smallR),
      bottomRight: Radius.circular(bigR),
      bottomLeft: Radius.circular(smallR),
    );

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AnymeXBorder(
              borderRadius: posterRadius,
              child: ClipRRect(
                borderRadius: posterRadius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaPoster(
                      imageUrl: itemData.displayImage,
                      heroTag: tag,
                      radius: 0,
                      sourceId: itemData.source,
                      isAnime: type == ItemType.anime,
                      cacheWidth: (cardW * 3.0).round(),
                    ),
                    if (score != null)
                      PositionedCardScoreBadge(
                        scoreText: score.text,
                        isUserScore: score.isUserScore,
                        size: badgeSize,
                        top: inset,
                        bottom: inset,
                        horizontal: inset,
                      ),
                    if (variant != DataVariant.staff)
                      Positioned(
                        right: (12.0 * s).clamp(8.0, 14.0),
                        bottom: (12.0 * s).clamp(8.0, 14.0),
                        child: SizedBox(
                          width: ringSize,
                          height: ringSize,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (showProgress)
                                CustomPaint(
                                  size: Size(ringSize, ringSize),
                                  painter: _ProgressRingPainter(
                                    progress: progress.ratio > 0
                                        ? progress.ratio
                                        : 0.0,
                                    activeColor: colors.primary,
                                    trackColor: colors.surfaceContainerHighest
                                        .opaque(0.75, iReallyMeanIt: true),
                                    strokeWidth: (4.0 * s).clamp(3.0, 4.5),
                                  ),
                                ),
                              M3EShapeContainer(
                                kind: M3EShapeKind.clover8Leaf,
                                width: cloverSize,
                                height: cloverSize,
                                color: colors.surfaceContainerLowest
                                    .opaque(0.92, iReallyMeanIt: true),
                                child: Center(
                                  child: Icon(
                                    type == ItemType.anime
                                        ? Icons.play_arrow_rounded
                                        : Icons.menu_book_rounded,
                                    size: (20.0 * s).clamp(14.0, 22.0),
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: bottomH,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  AnymeXText(
                    itemData.title ?? '?',
                    size: (17.0 * s).clamp(12.5, 18.0),
                    variant: TextVariant.bold,
                    maxLines: config.titleLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    AnymeXText(
                      subtitle,
                      size: (13.5 * s).clamp(10.5, 14.0),
                      color: colors.onSurfaceVariant,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  const _ProgressRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}
