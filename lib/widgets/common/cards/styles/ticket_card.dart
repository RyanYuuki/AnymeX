import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';

class TicketCardStyle implements MediaCardStyle {
  @override
  String get id => 'ticket';
  @override
  String get displayName => 'Ticket';
  @override
  String get description =>
      'Ticket stub card with perforated divider, transparent side notches, and scalloped score badge.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(5, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(5, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(5, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return TicketCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class TicketCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const TicketCard({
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
    final cardW = config.cardWidth(desktop, 5);
    final s = cardW / 208.0;
    final bottomH = config.getBottomHeight(5, desktop);
    final progress = parseCardProgress(itemData, variant, type);
    final score = resolveOverlayScore(itemData, variant, type);
    final isPersonalList = isPersonalListVariant(variant);
    final shortProgress = progress.shortLabel();
    final epPrefix = type == ItemType.anime ? 'Ep' : 'Ch';
    final rawBadgeCandidate = isPersonalList
        ? (shortProgress.isNotEmpty ? '$epPrefix $shortProgress' : '')
        : getBadgeText(itemData, variant, type).trim();
    final rawBadge =
        (score != null && !shouldHideCardScore() && rawBadgeCandidate == score.text)
            ? ''
            : rawBadgeCandidate;
    final radius = (18.0 * s).clamp(12.0, 20.0);
    final notchSize = (24.0 * s).clamp(16.0, 26.0);
    final badgeSize = (46.0 * s).clamp(32.0, 48.0);
    final inset = (8.0 * s).clamp(5.0, 10.0);

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: ClipPath(
        clipper: _TicketClipper(
          outerRadius: radius,
          bottomHeight: bottomH,
          notchRadius: notchSize / 2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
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
            SizedBox(
              height: bottomH,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      color: colors.primaryFixed,
                      padding: EdgeInsets.symmetric(
                        horizontal: (14.0 * s).clamp(10.0, 16.0),
                        vertical: (10.0 * s).clamp(8.0, 14.0),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            itemData.title ?? '?',
                            size: (16.5 * s).clamp(12.0, 17.5),
                            variant: TextVariant.bold,
                            color: colors.onPrimaryFixed,
                            maxLines:
                                CardTitleMaxLinesScope.maybeOf(context) ?? config.titleLines,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (rawBadge.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            AnymeXText(
                              rawBadge,
                              size: (12.5 * s).clamp(10.0, 13.0),
                              color: colors.onPrimaryFixed
                                  .opaque(0.82, iReallyMeanIt: true),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: notchSize / 2,
                    right: notchSize / 2,
                    top: 0,
                    child: CustomPaint(
                      size: Size(cardW - notchSize, 3),
                      painter: _TicketDashPainter(
                        color: colors.onPrimaryFixed
                            .opaque(0.42, iReallyMeanIt: true),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  final double outerRadius;
  final double bottomHeight;
  final double notchRadius;

  const _TicketClipper({
    required this.outerRadius,
    required this.bottomHeight,
    required this.notchRadius,
  });

  @override
  Path getClip(Size size) {
    final seamY = size.height - bottomHeight;
    final outer = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Radius.circular(outerRadius),
        ),
      );
    final notches = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(0, seamY), radius: notchRadius),
      )
      ..addOval(
        Rect.fromCircle(
            center: Offset(size.width, seamY), radius: notchRadius),
      );
    return Path.combine(PathOperation.difference, outer, notches);
  }

  @override
  bool shouldReclip(covariant _TicketClipper oldClipper) =>
      oldClipper.outerRadius != outerRadius ||
      oldClipper.bottomHeight != bottomHeight ||
      oldClipper.notchRadius != notchRadius;
}

class _TicketDashPainter extends CustomPainter {
  final Color color;

  const _TicketDashPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.butt;
    const dash = 5.0;
    const gap = 4.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset((x + dash).clamp(0.0, size.width), size.height / 2),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketDashPainter oldDelegate) =>
      oldDelegate.color != color;
}
