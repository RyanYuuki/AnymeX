import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class NotchCardStyle implements MediaCardStyle {
  @override
  String get id => 'notch';
  @override
  String get displayName => 'Cutout';
  @override
  String get description =>
      'True concave corner cutout with clover play button and progress bar.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(2, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(2, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(2, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return NotchCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class NotchCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const NotchCard({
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
    final cardW = config.cardWidth(desktop, 2);
    final s = cardW / 208.0;
    final bottomH = config.getBottomHeight(2, desktop);
    final progress = parseCardProgress(itemData, variant, type);
    final showProgress = hasCardUserProgress(variant, progress);
    final score = resolveOverlayScore(itemData, variant, type);
    final shortProgress = progress.shortLabel();
    final metaSubtitle =
        buildCardMetaSubtitle(itemData, variant, type, progress);
    final radius = (28.0 * s).clamp(18.0, 28.0);
    final notchBox = (72.0 * s).clamp(50.0, 74.0);
    final innerR = (32.0 * s).clamp(20.0, 32.0);
    final fillet = (22.0 * s).clamp(14.0, 22.0);
    final btnSize = (60.0 * s).clamp(42.0, 62.0);
    final badgeSize = (46.0 * s).clamp(32.0, 48.0);
    final inset = (8.0 * s).clamp(5.0, 10.0);

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipPath(
                  clipper: _NotchPosterClipper(
                    outerRadius: radius,
                    notchSize: variant == DataVariant.staff ? 0 : notchBox,
                    innerRadius: innerR,
                    filletRadius: fillet,
                  ),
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
                    ],
                  ),
                ),
                if (variant != DataVariant.staff)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: M3EShapeContainer(
                    kind: M3EShapeKind.clover8Leaf,
                    width: btnSize,
                    height: btnSize,
                    color: colors.primary,
                    child: Center(
                      child: Icon(
                        type == ItemType.anime
                            ? Icons.play_arrow_rounded
                            : Icons.menu_book_rounded,
                        size: (28.0 * s).clamp(20.0, 30.0),
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: bottomH,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(
                    itemData.title ?? '?',
                    size: (17.5 * s).clamp(12.5, 18.0),
                    variant: TextVariant.bold,
                    maxLines: config.titleLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showProgress && shortProgress.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      height: 6,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: colors.surfaceContainerHighest
                                  .opaque(0.75, iReallyMeanIt: true),
                            ),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor:
                                  progress.ratio > 0 ? progress.ratio : 0.0,
                              child: ColoredBox(color: colors.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else if (metaSubtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    AnymeXText(
                      metaSubtitle,
                      size: (12.5 * s).clamp(10.0, 13.0),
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

class _NotchPosterClipper extends CustomClipper<Path> {
  final double outerRadius;
  final double notchSize;
  final double innerRadius;
  final double filletRadius;

  const _NotchPosterClipper({
    required this.outerRadius,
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
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, w, h),
          Radius.circular(outerRadius),
        ),
      );

    if (notchSize <= 0) return base;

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
  bool shouldReclip(covariant _NotchPosterClipper oldClipper) =>
      oldClipper.outerRadius != outerRadius ||
      oldClipper.notchSize != notchSize ||
      oldClipper.innerRadius != innerRadius ||
      oldClipper.filletRadius != filletRadius;
}
