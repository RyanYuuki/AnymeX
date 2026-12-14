import 'package:get/get.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class MinimalCardStyle implements MediaCardStyle {
  @override
  String get id => 'minimal';
  @override
  String get displayName => 'Minimal';
  @override
  String get description => Get.context!.l10n.cardMinimalDesc;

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
    return MinimalCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

String? _cleanNumber(String? value, {bool allowZero = false}) {
  final text = (value ?? '').trim();
  if (text.isEmpty || text == '?' || text == '??' || text == 'N/A') {
    return null;
  }
  if (!allowZero && text == '0') return null;
  return text;
}

class MinimalCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const MinimalCard({
    super.key,
    required super.itemData,
    required super.tag,
    required this.variant,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final config = settingsController.customCardStyle;
    final cardW = config.cardWidth(desktop, 5);
    final total = _cleanNumber(itemData.episodeCount);
    final watched = _cleanNumber(itemData.progress, allowZero: true);
    final count = total == null
        ? (watched ?? '')
        : (watched == null ? total : '$watched/$total');
    final showCount = count.isNotEmpty;
    final title = (itemData.title ?? '').trim();
    final showTitle =
        !PosterOnlyCards.of(context) && title.isNotEmpty && title != '?';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      constraints: BoxConstraints(maxWidth: cardW),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MediaPoster(
            imageUrl: itemData.poster ?? '',
            heroTag: tag,
            radius: 12,
            sourceId: itemData.source,
            isAnime: type == ItemType.anime,
            cacheWidth: (cardW * 3.0).round(),
          ),
          if (showTitle)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Padding(
                padding: EdgeInsets.only(right: showCount ? 46 : 0),
                child: MediaTitle(
                  title: title,
                  isDesktop: desktop,
                  overlay: true,
                  maxLines: config.titleLines,
                ),
              ),
            ),
          if (showCount)
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      context.colors.primary.opaque(0.9, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: AnymeXText(
                  count,
                  size: 11,
                  variant: TextVariant.bold,
                  color: context.colors.onPrimary,
                  maxLines: 1,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
