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

class ExoticCardStyle implements MediaCardStyle {
  @override
  String get id => 'exotic';
  @override
  String get displayName => 'Exotic';
  @override
  String get description => Get.context!.l10n.cardExoticDesc;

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
    return ExoticCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class ExoticCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const ExoticCard({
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
    final cardW = config.cardWidth(desktop, 2);
    final titleLines = config.titleLines;
    final lineHeight = desktop ? 22.0 : 20.0;
    final titleH = titleLines * lineHeight;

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
            child: Stack(
              fit: StackFit.expand,
              children: [
                MediaPoster(
                  imageUrl: itemData.poster ?? '',
                  heroTag: tag,
                  radius: 12,
                  border: AnymeXBorder.boxBorder(
                    context,
                    width: 1.5,
                    specularColor: primaryColor.opaque(0.7, iReallyMeanIt: true),
                  ),
                  sourceId: itemData.source,
                  isAnime: type == ItemType.anime,
                  cacheWidth: (cardW * 3.0).round(),
                ),
                buildScoreBadge(context, variant, top: 8, right: 8),
              ],
            ),
          ),
          if (shouldShowTitle()) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: SizedBox(
                height: titleH,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: AnymeXText(
                    itemData.title ?? '?',
                    maxLines: titleLines,
                    size: desktop ? 14 : 12,
                    variant: TextVariant.semiBold,
                    overflow: TextOverflow.ellipsis,
                    isMarquee: false,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildBottomBanner(context),
            const SizedBox(height: 6),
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
              getIconForVariant(itemData.extraData ?? '', variant, type),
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
