import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Media/staff.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/anime/widgets/character_staff_sheet.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/animation/slide_scale.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/media_items/media_peek_popup.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/l10n/ui_labels.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class ReusableCarousel extends StatefulWidget {
  final List<dynamic> data;
  final String title;
  final ItemType type;
  final DataVariant variant;
  final bool isLoading;
  final Source? source;
  final void Function(dynamic item)? onItemTap;
  final double scale;
  final int? titleMaxLines;

  const ReusableCarousel({
    super.key,
    required this.data,
    required this.title,
    this.type = ItemType.anime,
    this.variant = DataVariant.regular,
    this.isLoading = false,
    this.source,
    this.onItemTap,
    this.scale = 1.0,
    this.titleMaxLines,
  });

  @override
  State<ReusableCarousel> createState() => _ReusableCarouselState();
}

class _ReusableCarouselState extends State<ReusableCarousel> {
  static int _nextInstanceId = 0;
  final int _instanceId = _nextInstanceId++;

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (_isEmptyOrOffline) {
      content = KeyedSubtree(
        key: const ValueKey('offline'),
        child: _buildOfflinePlaceholder(),
      );
    } else if (widget.data.isEmpty && !widget.isLoading) {
      content = const SizedBox.shrink(key: ValueKey('empty'));
    } else {
      content = KeyedSubtree(
        key: ValueKey(widget.isLoading ? 'loading' : 'data'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.title.trim().isNotEmpty) ...[
                _buildHeaderTitle(),
                const SizedBox(height: 10),
              ],
              widget.isLoading
                  ? _buildLoadingCarousel()
                  : _buildCarouselList(),
            ],
          ),
        ),
      );
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: content,
      ),
    );
  }

  Widget _buildLoadingCarousel() {
    return Obx(() {
      final cardStyleIndex = settingsController.cardStyle;
      final isDesktop = getPlatform(context);
      final cardW =
          settingsController.customCardStyle.cardWidth(isDesktop, cardStyleIndex);
      return SizedBox(
        height: getCardHeight(cardStyleIndex, isDesktop) + 15,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(left: 15, right: 15, top: 5, bottom: 10),
          itemCount: 12,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, _) => SizedBox(
            width: cardW,
            child: buildCardSkeleton(context),
          ),
        ),
      );
    });
  }

  bool get _isEmptyOrOffline =>
      widget.data.isEmpty && widget.variant == DataVariant.offline;

  Widget _buildHeaderTitle() {
    return Padding(
      padding: const EdgeInsets.only(left: 20.0, bottom: 2.0),
      child: AnymeXText(uiLabel(context.l10n, widget.title),
        variant: TextVariant.semiBold,
        size: 17,
        color: context.colors.primary,
        isMarquee: true,
      ),
    );
  }

  Widget _buildOfflinePlaceholder() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      children: [
        _buildHeaderTitle(),
        const SizedBox(height: 15, width: double.infinity),
        SizedBox(
          height: 280,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(widget.type != ItemType.anime
                  ? Iconsax.book
                  : Icons.movie_filter_rounded),
              const SizedBox(height: 10, width: double.infinity),
              AnymeXText(widget.type != ItemType.anime
                    ? context.l10n.whyArentYouReadingYet
                    : context.l10n.timeForBingeSesh,
                variant: TextVariant.semiBold,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCarouselList() {
    return Obx(() {
      final List<CarouselData> processedData =
          convertData(widget.data, variant: widget.variant);
      final enableAnimation = settingsController.enableAnimation;
      final cardStyleIndex = settingsController.cardStyle;
      final _ = settingsController.customCardStyle;

      final s = widget.scale;
      final isDesktop = getPlatform(context);
      final extraLines =
          (widget.titleMaxLines != null && widget.titleMaxLines! > 1)
              ? (widget.titleMaxLines! - 1) * 14.0
              : 0.0;
      final rawCardHeight =
          getCardHeight(cardStyleIndex, isDesktop) + extraLines;
      final rawCardWidth =
          settingsController.customCardStyle.cardWidth(isDesktop, cardStyleIndex) +
              10;
      final listHeight = (rawCardHeight + 15) * s;

      final listWidget = SizedBox(
        height: listHeight,
        child: ListView.builder(
          key: PageStorageKey<String>('carousel-${widget.title}'),
          itemCount: processedData.length,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 15, top: 5, bottom: 10),
          itemBuilder: (context, index) => _buildCarouselItem(
            processedData[index],
            enableAnimation,
            index,
            rawCardWidth,
            rawCardHeight,
          ),
        ),
      );
      if (widget.titleMaxLines != null) {
        return CardTitleMaxLinesScope(
          maxLines: widget.titleMaxLines!,
          child: listWidget,
        );
      }
      return listWidget;
    });
  }

  Widget _buildCarouselItem(
    CarouselData itemData,
    bool enableAnimation,
    int index,
    double rawCardWidth,
    double rawCardHeight,
  ) {
    final tag = '${widget.title}-${itemData.id}-$index-$_instanceId';
    final s = widget.scale;

    final rawCard = _buildCard(itemData, tag);
    final scaledCard = s == 1.0
        ? rawCard
        : SizedBox(
            width: rawCardWidth * s,
            height: rawCardHeight * s,
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: rawCardWidth,
                height: rawCardHeight,
                child: rawCard,
              ),
            ),
          );

    final card = enableAnimation
        ? SlideAndScaleAnimation(
            initialScale: 0.0,
            finalScale: 1.0,
            initialOffset: const Offset(1.0, 0.0),
            duration: Duration(milliseconds: getAnimationDuration()),
            child: scaledCard,
          )
        : scaledCard;

    final child = AnymexOnTap(
      onTap: () {
        if (widget.onItemTap != null) {
          widget.onItemTap!(widget.data[index]);
          return;
        }
        _navigateToDetailsPage(itemData, tag);
      },
      child: GestureDetector(
        onLongPress: () => widget.type == ItemType.novel ? {} : _showPeekPopup(context, itemData, tag),
        child: card,
      ),
    );
    return KeyedSubtree(
      key: ValueKey(tag),
      child: child,
    );
  }

  void _showPeekPopup(BuildContext context, CarouselData itemData, String tag) {
    if (widget.variant == DataVariant.staff) return;
    final ItemType mediaType = _determineItemType(itemData);
    final media = Media.fromCarouselData(itemData, mediaType);
    MediaPeekPopup.show(context, media, mediaType, tag);
  }

  MediaCardGate _buildCard(CarouselData itemData, String tag) {
    return MediaCardGate(
        itemData: itemData,
        tag: tag,
        variant: widget.variant,
        type: widget.type);
  }

  void _navigateToDetailsPage(CarouselData itemData, String tag) {
    if (widget.variant == DataVariant.staff) {
      final staffItem = widget.data.firstWhereOrNull(
            (element) =>
                element is Staff && element.id?.toString() == itemData.id,
          ) ??
          Staff(
            id: itemData.id,
            name: itemData.title,
            nativeName: itemData.romajiTitle,
            image: itemData.poster,
            role: itemData.extraData,
          );
      showCharacterStaffSheet(context,
          item: staffItem, isCharacter: false, heroTag: tag);
      return;
    }

    final controller = Get.find<SourceController>();
    final ItemType mediaType = _determineItemType(itemData);
    final media = Media.fromCarouselData(itemData, mediaType);

    void onTapHandler() {
      if (mediaType == ItemType.novel || widget.type == ItemType.novel) {
        final source = widget.source ??
            controller.activeNovelSource.value ??
            controller.installedNovelExtensions.firstOrNull;
        navigateWithAnimation(() => NovelDetailsPage(
              media: media,
              tag: tag,
              source: source,
            ));
      } else if (mediaType == ItemType.manga) {
        navigateWithAnimation(() => MangaDetailsPage(
              media: media,
              tag: tag,
            ));
      } else {
        navigateWithAnimation(() => AnimeDetailsPage(
              media: media,
              tag: tag,
            ));
      }
    }

    _setActiveSource(controller, itemData, mediaType);
    onTapHandler();
  }

  ItemType _determineItemType(CarouselData itemData) {
    if (widget.variant == DataVariant.staff) {
      return ItemType.anime;
    }
    if (widget.variant == DataVariant.recommendation) {
      return widget.type;
    }
    if ((widget.variant == DataVariant.relation &&
            itemData.source?.toUpperCase() == "NOVEL") ||
        widget.source?.itemType == ItemType.novel ||
        widget.type == ItemType.novel) {
      return ItemType.novel;
    }
    if ((widget.variant == DataVariant.relation &&
            itemData.source?.toUpperCase() == "MANGA") ||
        widget.source?.itemType == ItemType.manga ||
        widget.type == ItemType.manga) {
      return ItemType.manga;
    }
    return ItemType.anime;
  }

  void _setActiveSource(
      SourceController controller, CarouselData itemData, ItemType mediaType) {
    if (widget.source != null) {
      controller.setActiveSource(widget.source!);
    } else if (itemData.source != null) {
      if (mediaType == ItemType.novel || widget.type == ItemType.novel) {
        controller.getNovelExtensionByName(itemData.source!);
      } else if (mediaType == ItemType.manga || widget.type == ItemType.manga) {
        controller.getMangaExtensionByName(itemData.source!);
      } else {
        controller.getExtensionByValue(itemData.source!);
      }
    }
  }
}
