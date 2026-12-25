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

class SegmentsCardStyle implements MediaCardStyle {
  @override
  String get id => 'segments';
  @override
  String get displayName => 'Segmented';
  @override
  String get description =>
      'Rounded poster with remaining pill, scalloped badge, and segmented episode bar.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(4, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(4, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(4, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return SegmentsCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class SegmentsCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const SegmentsCard({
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
    final cardW = config.cardWidth(desktop, 4);
    final s = cardW / 208.0;
    final bottomH = config.getBottomHeight(4, desktop);
    final progress = parseCardProgress(itemData, variant, type);
    final isPersonal = isPersonalListVariant(variant);
    final showProgress = hasCardUserProgress(variant, progress);
    final score = resolveOverlayScore(itemData, variant, type);
    final leftLabel = isPersonal
        ? (progress.remaining != null
            ? progress.leftLabel()
            : (progress.current != null
                ? '${type == ItemType.anime ? 'Ep' : 'Ch'} ${progress.current}'
                : ''))
        : buildCardTopChipText(itemData, variant, type, progress);
    final metaSubtitle = buildCardMetaSubtitle(
      itemData,
      variant,
      type,
      progress,
      excludeText: leftLabel,
    );
    final posterR = (24.0 * s).clamp(16.0, 24.0);
    final pillInset = (10.0 * s).clamp(6.0, 10.0);
    final badgeSize = (46.0 * s).clamp(32.0, 48.0);
    final inset = (8.0 * s).clamp(5.0, 10.0);
    final hasKnownTotal = progress.total != null && progress.total! > 0;
    final totalSegments = hasKnownTotal
        ? progress.total!.clamp(1, 14)
        : (isPersonal ? 10 : 0);
    final filledSegments = (showProgress && hasKnownTotal)
        ? (progress.ratio * totalSegments).round().clamp(0, totalSegments)
        : 0;

    return Container(
      width: cardW,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AnymeXBorder(
              radius: posterR,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(posterR),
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
                  if (leftLabel.isNotEmpty)
                    Positioned(
                      left: pillInset,
                      bottom: pillInset,
                      child: CardOverlayPill(
                        text: leftLabel,
                        fontSize: (12.5 * s).clamp(10.0, 13.0),
                        padding: EdgeInsets.symmetric(
                          horizontal: (11.0 * s).clamp(8.0, 12.0),
                          vertical: (5.5 * s).clamp(4.0, 6.0),
                        ),
                      ),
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
                    maxLines:
                        CardTitleMaxLinesScope.maybeOf(context) ?? config.titleLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (isPersonal && totalSegments > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < totalSegments; i++) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Expanded(
                            child: Container(
                              height: 6,
                              decoration: BoxDecoration(
                                color: i < filledSegments
                                    ? colors.primary
                                    : colors.surfaceContainerHighest
                                        .opaque(0.75, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ],
                      ],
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
