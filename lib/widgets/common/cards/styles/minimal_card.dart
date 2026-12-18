import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';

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
      showTitle: props.showTitle,
    );
  }
}

class MinimalCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  /// The media name is shown only where the caller asks for it, which is the
  /// search page. Every other page stays poster only.
  final bool showTitle;

  const MinimalCard({
    super.key,
    required super.itemData,
    required super.tag,
    required this.variant,
    required this.type,
    this.showTitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final config = settingsController.customCardStyle;
    final cardW = config.cardWidth(desktop, 5);
    final showName = showTitle && shouldShowTitle();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      constraints: BoxConstraints(maxWidth: cardW),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12.toDouble().multiplyRoundness()),
        child: Stack(
          children: [
            MediaPoster(
              imageUrl: itemData.poster ?? '',
              heroTag: tag,
              radius: 12,
              sourceId: itemData.source,
              isAnime: type == ItemType.anime,
              cacheWidth: (cardW * 3.0).round(),
            ),
            if (showName) ...[
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MediaTitle(
                  title: itemData.title ?? '?',
                  isDesktop: desktop,
                  overlay: true,
                  maxLines: config.titleLines.clamp(1, 2),
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: MediaBadge(
                  itemData: itemData,
                  variant: variant,
                  type: type,
                  position: BadgePosition.topLeft,
                ).buildTopLeftPill(context),
              ),
            ] else
              buildCardBadge(context, variant, type),
          ],
        ),
      ),
    );
  }
}
