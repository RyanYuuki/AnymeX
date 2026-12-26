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
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

class LegacyCardStyle implements MediaCardStyle {
  @override
  String get id => 'legacy';

  @override
  String get displayName => 'Legacy';

  @override
  String get description =>
      'Classic AnymeX card with top-right score badge, title, and bottom pill.';

  @override
  double getHeight(bool isDesktop) =>
      settingsController.customCardStyle.getCardHeight(6, isDesktop);

  @override
  double getExtraHeight(bool isDesktop) =>
      settingsController.customCardStyle.getExtraHeight(6, isDesktop);

  @override
  double getAspectRatio(bool isDesktop) =>
      settingsController.customCardStyle.getCardAspectRatio(6, isDesktop);

  @override
  Widget buildCard(BuildContext context, MediaCardProps props) {
    return LegacyCard(
      itemData: props.itemData,
      tag: props.tag,
      variant: props.variant,
      type: props.type,
    );
  }
}

class LegacyCard extends CarouselCard {
  final DataVariant variant;
  final ItemType type;

  const LegacyCard({
    super.key,
    required super.itemData,
    required super.tag,
    required this.variant,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final desktop = isDesktop(context);
      final theme = context.colors;
      final config = settingsController.customCardStyle;

      final resolved = resolveCardData(itemData, variant, type);
      final isLibrary = variant == DataVariant.library;
      final progress = (itemData.source != null && itemData.source!.isNotEmpty)
          ? itemData.source!
          : '1';
      final rawExtra = (itemData.extraData ?? '').trim();
      final formattedExtra = rawExtra.replaceAll('_', ' ');
      final rawBadgeText = getBadgeText(itemData, variant, type).trim();
      final String badgeText;
      if (isLibrary) {
        badgeText = progress;
      } else if (variant == DataVariant.relation) {
        badgeText = formattedExtra;
      } else if (isPersonalListVariant(variant)) {
        badgeText = resolved.subtitleText.isNotEmpty
            ? resolved.subtitleText
            : formattedExtra;
      } else {
        badgeText = rawBadgeText.isNotEmpty
            ? rawBadgeText
            : (double.tryParse(rawExtra) == null ? formattedExtra : '');
      }

      final relationMediaType = (itemData.source ?? itemData.args ?? '').toUpperCase();
      final badgeIcon = isLibrary
          ? (type == ItemType.anime ? Iconsax.play5 : Iconsax.book)
          : (variant == DataVariant.relation &&
                  (relationMediaType == 'MANGA' ||
                      relationMediaType == 'NOVEL' ||
                      relationMediaType == 'ANIME'))
              ? (relationMediaType == 'ANIME' ? Iconsax.play5 : Iconsax.book)
              : getIconForVariant(itemData.extraData ?? '', variant, type);

      final cardW = config.cardWidth(desktop, 6);
      final bottomH = config.getBottomHeight(6, desktop);
      final titleLines =
          CardTitleMaxLinesScope.maybeOf(context) ?? config.titleLines;

      return Container(
        width: cardW,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: theme.surfaceContainer.opaque(0.3, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(16),
          border: AnymeXBorder.boxBorder(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaPoster(
                      imageUrl: config.isLandscape
                          ? itemData.displayImage
                          : (itemData.poster ?? ''),
                      heroTag: tag,
                      radius: 0,
                      sourceId: itemData.source,
                      isAnime: type == ItemType.anime,
                      cacheWidth: (cardW * 3.0).round(),
                    ),
                    buildScoreBadge(context, variant),
                  ],
                ),
              ),
            ),
            Container(
              height: bottomH,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: AnymeXText(
                        itemData.title ?? '?',
                        variant: TextVariant.semiBold,
                        size: 13,
                        maxLines: titleLines,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (badgeText.isNotEmpty)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: theme.primary.opaque(0.1, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (badgeIcon == Iconsax.play5 ||
                              badgeIcon == Iconsax.book ||
                              badgeIcon == Iconsax.book5)
                            CardMediaIcon(
                              isAnime: badgeIcon == Iconsax.play5,
                              filled: true,
                              size: 14,
                              color: theme.primary,
                            )
                          else
                            Icon(
                              badgeIcon,
                              size: 15,
                              color: theme.primary,
                            ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: CardProgressText(
                              badgeText,
                              size: 10,
                              color: theme.primary,
                              variant: TextVariant.semiBold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}
