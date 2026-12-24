import 'dart:ui';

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

class FrostedCardStyle implements MediaCardStyle {
  @override
  String get id => 'frosted';
  @override
  String get displayName => 'Glass';
  @override
  String get description =>
      'Full-bleed poster with frosted glass progress bar and floating score badge.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(1, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(1, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(1, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return FrostedCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class FrostedCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const FrostedCard({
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
    final cardW = config.cardWidth(desktop, 1);
    final s = cardW / 208.0;
    final progress = parseCardProgress(itemData, variant, type);
    final showProgress = hasCardUserProgress(variant, progress);
    final score = resolveOverlayScore(itemData, variant, type);
    final shortProgress = progress.shortLabel();
    final topBadgeText =
        buildCardTopChipText(itemData, variant, type, progress);
    final metaSubtitle = buildCardMetaSubtitle(
      itemData,
      variant,
      type,
      progress,
      excludeText: topBadgeText,
    );
    final radius = (28.0 * s).clamp(18.0, 28.0);
    final inset = (12.0 * s).clamp(8.0, 12.0);
    final barInset = (8.0 * s).clamp(6.0, 8.0);
    final badgeSize = (46.0 * s).clamp(32.0, 48.0);

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: AnymeXBorder(
        radius: radius,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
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
            if (topBadgeText.isNotEmpty)
              Positioned(
                left: inset,
                top: inset,
                child: CardOverlayPill(
                  text: topBadgeText,
                  fontSize: (12.0 * s).clamp(9.5, 12.5),
                  padding: EdgeInsets.symmetric(
                    horizontal: (11.0 * s).clamp(8.0, 12.0),
                    vertical: (5.0 * s).clamp(4.0, 6.0),
                  ),
                ),
              ),
            if (score != null)
              PositionedCardScoreBadge(
                scoreText: score.text,
                isUserScore: score.isUserScore,
                size: badgeSize,
                top: (8.0 * s).clamp(5.0, 10.0),
                bottom: (8.0 * s).clamp(5.0, 10.0),
                horizontal: (8.0 * s).clamp(5.0, 10.0),
              ),
            Positioned(
              left: barInset,
              right: barInset,
              bottom: barInset,
              child: ClipRRect(
                borderRadius:
                    BorderRadius.circular((20.0 * s).clamp(14.0, 20.0)),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    padding: EdgeInsets.all((12.0 * s).clamp(8.0, 12.0)),
                    decoration: BoxDecoration(
                      color: colors.surface.opaque(0.82, iReallyMeanIt: true),
                      borderRadius:
                          BorderRadius.circular((20.0 * s).clamp(14.0, 20.0)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          itemData.title ?? '?',
                          size: (16.5 * s).clamp(12.0, 17.5),
                          variant: TextVariant.bold,
                          color: colors.onSurface,
                          maxLines: config.titleLines,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (showProgress && shortProgress.isNotEmpty) ...[
                          SizedBox(height: (8.0 * s).clamp(5.0, 8.0)),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: SizedBox(
                              height: 4,
                              width: double.infinity,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ColoredBox(
                                    color: colors.onSurface
                                        .opaque(0.24, iReallyMeanIt: true),
                                  ),
                                  FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: progress.ratio > 0
                                        ? progress.ratio
                                        : 0.0,
                                    child: ColoredBox(color: colors.primary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ] else if (metaSubtitle.isNotEmpty) ...[
                          SizedBox(height: (4.0 * s).clamp(2.0, 4.0)),
                          AnymeXText(
                            metaSubtitle,
                            size: (12.0 * s).clamp(9.5, 12.5),
                            variant: TextVariant.semiBold,
                            color: colors.onSurfaceVariant,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
