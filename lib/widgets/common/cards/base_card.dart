import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';

class PosterOnlyCards extends InheritedWidget {
  final bool posterOnly;

  const PosterOnlyCards({
    super.key,
    required this.posterOnly,
    required super.child,
  });

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<PosterOnlyCards>()
            ?.posterOnly ??
        false;
  }

  @override
  bool updateShouldNotify(PosterOnlyCards oldWidget) =>
      posterOnly != oldWidget.posterOnly;
}

abstract class CarouselCard extends StatelessWidget {
  final CarouselData itemData;
  final String tag;

  const CarouselCard({
    super.key,
    required this.itemData,
    required this.tag,
  });

  bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width > 600;

  bool shouldShowTitle() {
    return itemData.title != null &&
        itemData.title!.isNotEmpty &&
        itemData.title != '?';
  }

  Widget buildCardTitle(bool isDesktop) {
    return MediaTitle(
      title: itemData.title ?? '?',
      isDesktop: isDesktop,
    );
  }

  String getBadgeText(DataVariant variant, ItemType type) {
    return getBadgeTextHelper(itemData, variant, type);
  }

  Widget buildCardBadgeV2(
      BuildContext context, DataVariant variant, ItemType type) {
    return MediaBadge(
      itemData: itemData,
      variant: variant,
      type: type,
      position: BadgePosition.topLeft,
    );
  }

  Widget buildCardBadge(
      BuildContext context, DataVariant variant, ItemType type) {
    return MediaBadge(
      itemData: itemData,
      variant: variant,
      type: type,
      position: BadgePosition.bottomRight,
    );
  }

  Widget buildScoreBadge(
    BuildContext context,
    DataVariant variant, {
    double top = 6,
    double right = 6,
  }) {
    return MediaScoreBadge(
      itemData: itemData,
      variant: variant,
      top: top,
      right: right,
    );
  }

  Widget buildTopBadgeRow(
      BuildContext context, DataVariant variant, ItemType type) {
    final leftBadge = MediaBadge(
      itemData: itemData,
      variant: variant,
      type: type,
      position: BadgePosition.topLeft,
    );
    final score = resolveListCardScore(itemData, variant);

    return Positioned(
      top: 6,
      left: 6,
      right: 6,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(child: leftBadge.buildTopLeftPill(context, constrainText: true)),
          if (score != null) ...[
            const SizedBox(width: 4),
            MediaScorePill(score: score),
          ],
        ],
      ),
    );
  }

  IconData getIconForVariant(
      String extraData, DataVariant variant, ItemType type) {
    return getIconForVariantHelper(extraData, variant, type);
  }
}

String getBadgeTextHelper(CarouselData itemData, DataVariant variant, ItemType type) =>
    getBadgeText(itemData, variant, type);

IconData getIconForVariantHelper(String extraData, DataVariant variant, ItemType type) =>
    getIconForVariant(extraData, variant, type);
