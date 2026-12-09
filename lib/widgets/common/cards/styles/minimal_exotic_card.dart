import 'package:get/get.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/cards/base_card.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class MinimalExoticCardStyle implements MediaCardStyle {
  @override
  String get id => 'minimalExotic';
  @override
  String get displayName => 'Minimal Exotic';
  @override
  String get description => Get.context!.l10n.cardMinimalExoticDesc;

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
    return MinimalExoticCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class MinimalExoticCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const MinimalExoticCard({
    super.key,
    required super.itemData,
    required super.tag,
    required this.variant,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = context.colors.primary;
    final desktop = isDesktop(context);
    final config = settingsController.customCardStyle;
    final cardW = config.cardWidth(desktop, 3);
    final titleLines = config.titleLines;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      constraints: BoxConstraints(maxWidth: cardW),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12.toDouble().multiplyRoundness()),
        boxShadow: [
          BoxShadow(
            color: primaryColor.opaque(0.15, iReallyMeanIt: true),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12.toDouble().multiplyRoundness()),
                border: AnymeXBorder.boxBorder(
                  context,
                  width: 1.5,
                  specularColor: primaryColor.opaque(0.7, iReallyMeanIt: true),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10.toDouble().multiplyRoundness()),
                child: Stack(
                  children: [
                    MediaPoster(
                      imageUrl: itemData.poster ?? '',
                      heroTag: tag,
                      radius: 10,
                      sourceId: itemData.source,
                      isAnime: type == ItemType.anime,
                      cacheWidth: (cardW * 3.0).round(),
                    ),
                    if (variant == DataVariant.library)
                      buildCardBadgeV2(context, variant, type),
                    buildScoreBadge(context, variant),
                    if (shouldShowTitle())
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: MediaTitle(
                          title: itemData.title ?? '?',
                          isDesktop: desktop,
                          overlay: true,
                          maxLines: titleLines,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (shouldShowTitle()) ...[
            const SizedBox(height: 10),
            _buildBottomBanner(context),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (variant == DataVariant.library) ...[
            AnymeXText(!type.isAnime ? context.l10n.chapter : context.l10n.episode5,
              size: 12,
              color: context.colors.onPrimary,
              variant: TextVariant.bold,
            ),
            const SizedBox(width: 4),
            AnymeXText(itemData.source ?? '',
              color: context.colors.onPrimary,
              size: 12,
              variant: TextVariant.bold,
            ),
          ] else ...[
            Icon(
              getIconForVariant(
                  variant == DataVariant.relation
                      ? itemData.args ?? ''
                      : itemData.extraData ?? '',
                  variant,
                  type),
              size: 16,
              color: context.colors.onPrimary,
            ),
            const SizedBox(width: 4),
            AnymeXText((itemData.extraData ?? '').replaceAll('_', ' '),
              color: context.colors.onPrimary,
              size: 12,
              variant: TextVariant.bold,
            ),
          ],
        ],
      ),
    );
  }
}
