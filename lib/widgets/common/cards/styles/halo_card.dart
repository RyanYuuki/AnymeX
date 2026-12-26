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

class HaloCardStyle implements MediaCardStyle {
  @override
  String get id => 'halo';
  @override
  String get displayName => 'Floating';
  @override
  String get description =>
      'Inset framed poster with cutout pill straddling the bottom edge and centered text.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(3, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(3, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(3, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return HaloCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class HaloCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const HaloCard({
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
    final cardW = config.cardWidth(desktop, 3);
    final s = cardW / 208.0;
    final bottomH = config.getBottomHeight(3, desktop);
    final resolved = resolveCardData(itemData, variant, type);
    final progress = resolved.progress;
    final showProgress = resolved.showProgress;
    final score = resolved.score;
    final overlayLabel = showProgress ? '' : resolved.metaText;
    final ringSize = (44.0 * s).clamp(32.0, 46.0);
    final cloverSize = ringSize - (9.0 * s).clamp(6.0, 10.0);
    final posterR = (24.0 * s).clamp(16.0, 24.0);
    final pillH = (32.0 * s).clamp(24.0, 32.0);
    final pillW = (88.0 * s).clamp(62.0, 88.0);
    final insetH = (8.0 * s).clamp(4.0, 8.0);
    final topInset = (10.0 * s).clamp(6.0, 10.0);
    const cutoutGap = 4.0;

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: insetH,
                  right: insetH,
                  top: 4,
                  bottom: 0,
                  child: ClipPath(
                    clipper: _HaloPosterClipper(
                      outerRadius: posterR,
                      cutoutWidth: score != null ? pillW + (cutoutGap * 2) : 0,
                      cutoutHeight:
                          score != null ? pillH + (cutoutGap * 2) : 0,
                    ),
                    child: AnymeXBorder(
                      radius: posterR,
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
                          if (showProgress)
                            Positioned(
                              left: topInset,
                              top: topInset,
                              child: CloverProgressPlayButton(
                                size: ringSize,
                                cloverSize: cloverSize,
                                strokeWidth: (3.5 * s).clamp(2.5, 4.0),
                                iconSize: (18.0 * s).clamp(13.0, 20.0),
                                progress: progress.ratio,
                                showRing: true,
                                type: type,
                              ),
                            )
                          else if (overlayLabel.isNotEmpty)
                            Positioned(
                              left: topInset,
                              top: topInset,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: cardW - (insetH * 2) - (topInset * 2),
                                ),
                                child: CardOverlayPill(
                                  text: overlayLabel,
                                  fontSize: (11.5 * s).clamp(9.5, 12.0),
                                  backgroundColor: colors.primary,
                                  textColor: colors.onPrimary,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: (10.0 * s).clamp(7.0, 11.0),
                                    vertical: (4.5 * s).clamp(3.5, 5.5),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (score != null)
                  Positioned(
                    bottom: -(pillH / 2),
                    left: (cardW - pillW) / 2,
                    child: Container(
                      width: pillW,
                      height: pillH,
                      decoration: BoxDecoration(
                        color: score.isUserScore
                            ? colors.tertiary
                            : colors.primary,
                        borderRadius: BorderRadius.circular(pillH / 2),
                      ),
                      alignment: Alignment.center,
                      child: AnymeXText(
                        '★ ${score.text}',
                        size: (14.0 * s).clamp(10.5, 14.0),
                        variant: score.isUserScore
                            ? TextVariant.bold
                            : TextVariant.semiBold,
                        color: score.isUserScore
                            ? colors.onTertiary
                            : colors.onPrimary,
                        maxLines: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: bottomH,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                4,
                (pillH / 2) + 8,
                4,
                0,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  AnymeXText(
                    itemData.title ?? '?',
                    size: (17.5 * s).clamp(12.5, 18.0),
                    variant: TextVariant.bold,
                    textAlign: TextAlign.center,
                    maxLines:
                        CardTitleMaxLinesScope.maybeOf(context) ?? config.titleLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (resolved.subtitleText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    CardProgressText(
                      resolved.subtitleText,
                      size: (12.0 * s).clamp(9.5, 12.5),
                      color: colors.onSurfaceVariant,
                      textAlign: TextAlign.center,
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

class _HaloPosterClipper extends CustomClipper<Path> {
  final double outerRadius;
  final double cutoutWidth;
  final double cutoutHeight;

  const _HaloPosterClipper({
    required this.outerRadius,
    required this.cutoutWidth,
    required this.cutoutHeight,
  });

  @override
  Path getClip(Size size) {
    final base = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Radius.circular(outerRadius),
        ),
      );

    if (cutoutWidth <= 0 || cutoutHeight <= 0) return base;

    final cutout = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height),
            width: cutoutWidth,
            height: cutoutHeight,
          ),
          Radius.circular(cutoutHeight / 2),
        ),
      );

    return Path.combine(PathOperation.difference, base, cutout);
  }

  @override
  bool shouldReclip(covariant _HaloPosterClipper oldClipper) =>
      oldClipper.outerRadius != outerRadius ||
      oldClipper.cutoutWidth != cutoutWidth ||
      oldClipper.cutoutHeight != cutoutHeight;
}
