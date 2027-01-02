import 'dart:math' as math;

import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/custom_card_style.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

IconData getIconForVariant(
    String extraData, DataVariant variant, ItemType type) {
  switch (variant) {
    case DataVariant.anilist:
    case DataVariant.offline:
      return type != ItemType.anime ? Iconsax.book : Iconsax.play5;
    case DataVariant.library:
      return Iconsax.star5;
    case DataVariant.relation:
      if (extraData == "MANGA" || extraData == "ANIME") {
        return extraData == "MANGA" ? Iconsax.book : Iconsax.play5;
      }
      return type != ItemType.anime ? Iconsax.book5 : Iconsax.play5;
    case DataVariant.extension:
      return Iconsax.status;
    default:
      return Iconsax.star5;
  }
}

String _formatCardScore(double parsed, {bool isPoint100 = false}) {
  if (Get.isRegistered<AnilistAuth>()) {
    return Get.find<AnilistAuth>().formatScore(parsed, isPoint100: isPoint100);
  }
  final normalized = isPoint100 ? parsed / 10.0 : parsed;
  return normalized.toStringAsFixed(1);
}

class CardScoreDisplay {
  final String text;
  final bool isUserScore;

  const CardScoreDisplay({
    required this.text,
    required this.isUserScore,
  });
}

CardScoreDisplay? resolveListCardScore(
    CarouselData itemData, DataVariant variant) {
  if (variant != DataVariant.anilist) return null;

  final userParsed = double.tryParse((itemData.userScore ?? '').trim());
  if (userParsed != null && userParsed > 0) {
    return CardScoreDisplay(
      text: _formatCardScore(userParsed, isPoint100: true),
      isUserScore: true,
    );
  }

  final avgParsed = double.tryParse((itemData.rating ?? '').trim());
  if (avgParsed != null && avgParsed > 0) {
    return CardScoreDisplay(
      text: _formatCardScore(avgParsed),
      isUserScore: false,
    );
  }

  return null;
}

class MediaScorePill extends StatelessWidget {
  final CardScoreDisplay score;

  const MediaScorePill({
    super.key,
    required this.score,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = score.isUserScore;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: isUser
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHighest.opaque(0.88, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(20),
        border: isUser
            ? null
            : Border.all(
                color: theme.colorScheme.outline.opaque(0.25, iReallyMeanIt: true),
                width: 0.8,
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUser ? Iconsax.star5 : Iconsax.star1,
            size: 13,
            color: isUser
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          AnymeXText(
            score.text,
            color: isUser
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            size: 11,
            variant: isUser ? TextVariant.bold : TextVariant.semiBold,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}

class MediaScoreBadge extends StatelessWidget {
  final CarouselData itemData;
  final DataVariant variant;
  final double top;
  final double right;
  final CardScoreDisplay? scoreOverride;

  const MediaScoreBadge({
    super.key,
    required this.itemData,
    required this.variant,
    this.top = 6,
    this.right = 6,
    this.scoreOverride,
  });

  @override
  Widget build(BuildContext context) {
    final score = scoreOverride ?? resolveListCardScore(itemData, variant);
    if (score == null) return const SizedBox.shrink();

    final position = Get.isRegistered<Settings>()
        ? Get.find<Settings>().cardCustomization.ratingPosition
        : 'top_right';

    return switch (position) {
      'hidden' => const SizedBox.shrink(),
      'top_left' => Positioned(
          top: top,
          left: right,
          child: MediaScorePill(score: score),
        ),
      'bottom_left' => Positioned(
          bottom: top,
          left: right,
          child: MediaScorePill(score: score),
        ),
      'bottom_right' => Positioned(
          bottom: top,
          right: right,
          child: MediaScorePill(score: score),
        ),
      _ => Positioned(
          top: top,
          right: right,
          child: MediaScorePill(score: score),
        ),
    };
  }
}

String getBadgeText(CarouselData itemData, DataVariant variant, ItemType type) {
  final text = itemData.extraData ?? '';
  final icon = getIconForVariant(text, variant, type);
  if (icon == Iconsax.star5) {
    final parsed = double.tryParse(text);
    if (parsed != null && parsed > 0) {
      return _formatCardScore(parsed);
    }
    return '';
  }
  return text.replaceAll('_', ' ');
}

class CardTitleMaxLinesScope extends InheritedWidget {
  final int maxLines;

  const CardTitleMaxLinesScope({
    super.key,
    required this.maxLines,
    required super.child,
  });

  static int? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<CardTitleMaxLinesScope>()
        ?.maxLines;
  }

  @override
  bool updateShouldNotify(CardTitleMaxLinesScope oldWidget) {
    return oldWidget.maxLines != maxLines;
  }
}

class MediaPoster extends StatelessWidget {
  final String imageUrl;
  final String heroTag;
  final double radius;
  final BoxBorder? border;
  final String? sourceId;
  final bool? isAnime;
  final int? cacheWidth;
  final int? cacheHeight;

  const MediaPoster({
    super.key,
    required this.imageUrl,
    required this.heroTag,
    this.radius = 12,
    this.border,
    this.sourceId,
    this.isAnime,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  Widget build(BuildContext context) {
    Widget innerImage = AnymeXImage(
      imageUrl: imageUrl,
      radius: radius,
      height: double.infinity,
      width: double.infinity,
      memCacheWidth: cacheWidth ?? 500,
      memCacheHeight: cacheHeight,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      sourceId: sourceId,
      isAnime: isAnime,
    );

    Widget clipWidget;
    if (border != null) {
      clipWidget = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius.multiplyRoundness()),
          border: border,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular((radius - 2)
              .clamp(0, double.infinity)
              .toDouble()
              .multiplyRoundness()),
          child: innerImage,
        ),
      );
    } else {
      clipWidget = ClipRRect(
        borderRadius: BorderRadius.circular(radius.multiplyRoundness()),
        child: innerImage,
      );
      if (radius > 0) {
        clipWidget = AnymeXBorder(
          radius: radius.multiplyRoundness(),
          child: clipWidget,
        );
      }
    }

    return Hero(
      tag: heroTag,
      transitionOnUserGestures: true,
      flightShuttleBuilder: AnymeXImage.heroFlightShuttleBuilder,
      child: clipWidget,
    );
  }
}

enum BadgePosition { bottomRight, topLeft }

class MediaBadge extends StatelessWidget {
  final CarouselData itemData;
  final DataVariant variant;
  final ItemType type;
  final BadgePosition position;
  final bool isBlurred;

  const MediaBadge({
    super.key,
    required this.itemData,
    required this.variant,
    required this.type,
    this.position = BadgePosition.bottomRight,
    this.isBlurred = false,
  });

  Widget buildTopLeftPill(BuildContext context, {bool constrainText = false}) {
    final theme = Theme.of(context);
    final badgeText = getBadgeText(itemData, variant, type);
    final badgeIcon =
        getIconForVariant(itemData.extraData ?? '', variant, type);
    final textWidget = AnymeXText(
      badgeText,
      color:
          isBlurred ? theme.colorScheme.primary : theme.colorScheme.onPrimary,
      size: 11,
      variant: TextVariant.bold,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isBlurred
            ? context.colors.surfaceContainer.opaque(0.6, iReallyMeanIt: true)
            : theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            badgeIcon,
            size: 15,
            color: isBlurred
                ? theme.colorScheme.primary
                : theme.colorScheme.onPrimary,
          ),
          const SizedBox(width: 4),
          if (constrainText) Flexible(child: textWidget) else textWidget,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badgeText = getBadgeText(itemData, variant, type);
    final badgeIcon =
        getIconForVariant(itemData.extraData ?? '', variant, type);

    if (position == BadgePosition.bottomRight) {
      return Positioned(
        right: 0,
        bottom: 0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              bottomRight: Radius.circular(8),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(badgeIcon, size: 16, color: theme.colorScheme.onPrimary),
              const SizedBox(width: 4),
              AnymeXText(
                badgeText,
                color: theme.colorScheme.onPrimary,
                size: 12,
                variant: TextVariant.bold,
              ),
            ],
          ),
        ),
      );
    } else {
      return Positioned(
        top: 6,
        left: 6,
        child: buildTopLeftPill(context),
      );
    }
  }
}

class MediaTitle extends StatelessWidget {
  final String title;
  final bool isDesktop;
  final int maxLines;
  final bool overlay;
  final double? customHeight;

  const MediaTitle({
    super.key,
    required this.title,
    required this.isDesktop,
    this.maxLines = 2,
    this.overlay = false,
    this.customHeight,
  });

  @override
  Widget build(BuildContext context) {
    if (title.isEmpty || title == '?') {
      return const SizedBox.shrink();
    }

    if (overlay) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.opaque(0.5, iReallyMeanIt: true),
              Colors.black.opaque(0.7, iReallyMeanIt: true),
            ],
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: AnymeXText(
          title,
          maxLines: maxLines,
          size: isDesktop ? 14 : 12,
          variant: TextVariant.semiBold,
          overflow: TextOverflow.ellipsis,
          color: Colors.white,
          isMarquee: false,
        ),
      );
    }

    return SizedBox(
      height: customHeight ?? 50,
      child: AnymeXText(
        title,
        maxLines: maxLines,
        size: isDesktop ? 14 : 12,
        variant: TextVariant.semiBold,
        overflow: TextOverflow.ellipsis,
        isMarquee: false,
      ),
    );
  }
}

class MediaProgress extends StatelessWidget {
  final String progressText;

  const MediaProgress({
    super.key,
    required this.progressText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Positioned(
      top: 0,
      left: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(8),
            bottomRight: Radius.circular(8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Iconsax.play5,
              size: 16,
              color: theme.colorScheme.onPrimary,
            ),
            const SizedBox(width: 4),
            AnymeXText(
              progressText,
              color: theme.colorScheme.onPrimary,
              size: 12,
              variant: TextVariant.bold,
            ),
          ],
        ),
      ),
    );
  }
}

class CardProgressInfo {
  final int? current;
  final int? released;
  final int? total;
  final String? fallbackLabel;

  const CardProgressInfo({
    this.current,
    this.released,
    this.total,
    this.fallbackLabel,
  });

  double get ratio {
    if (current != null && total != null && total! > 0) {
      return (current! / total!).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  int? get remaining {
    if (current != null && total != null && total! >= current!) {
      return total! - current!;
    }
    return null;
  }

  String shortLabel() {
    if (current != null) {
      if (released != null && total != null && total! > 0) {
        return '$current | $released | $total';
      }
      if (released != null) return '$current | $released';
      if (total != null && total! > 0) return '$current | $total';
      return '$current';
    }
    return fallbackLabel ?? '';
  }

  String longLabel(ItemType type) {
    final unit = type == ItemType.anime ? 'Episode' : 'Chapter';
    if (current != null && total != null && total! > 0) {
      return '$unit $current of $total';
    }
    if (current != null) return '$unit $current';
    if (fallbackLabel != null && fallbackLabel!.isNotEmpty) {
      return fallbackLabel!;
    }
    return '';
  }

  String ofTotalLabel() {
    if (total != null && total! > 0) return 'of $total';
    return '';
  }

  String leftLabel() {
    final rem = remaining;
    if (rem != null) return '$rem left';
    if (current != null) return '$current';
    return fallbackLabel ?? '';
  }
}

CardProgressInfo parseCardProgress(
    CarouselData itemData, DataVariant variant, ItemType type) {
  if (itemData.progress != null ||
      itemData.releasedCount != null ||
      itemData.totalCount != null) {
    return CardProgressInfo(
      current: itemData.progress,
      released: itemData.releasedCount,
      total: itemData.totalCount,
    );
  }
  final extra = (itemData.extraData ?? '').trim();
  final src = (itemData.source ?? '').trim();

  final pipeMatch = RegExp(r'(\d+)\s*[|/]\s*(\d+)').firstMatch(extra);
  if (pipeMatch != null) {
    final total = int.tryParse(pipeMatch.group(2)!);
    return CardProgressInfo(
      current: int.tryParse(pipeMatch.group(1)!),
      total: (total != null && total > 0) ? total : null,
    );
  }

  final pipeUnknownMatch = RegExp(r'(\d+)\s*[|/]\s*\?+').firstMatch(extra);
  if (pipeUnknownMatch != null) {
    return CardProgressInfo(
      current: int.tryParse(pipeUnknownMatch.group(1)!),
    );
  }

  final srcPipeMatch = RegExp(r'(\d+)\s*[|/]\s*(\d+)').firstMatch(src);
  if (srcPipeMatch != null) {
    final total = int.tryParse(srcPipeMatch.group(2)!);
    return CardProgressInfo(
      current: int.tryParse(srcPipeMatch.group(1)!),
      total: (total != null && total > 0) ? total : null,
    );
  }

  final srcPipeUnknownMatch = RegExp(r'(\d+)\s*[|/]\s*\?+').firstMatch(src);
  if (srcPipeUnknownMatch != null) {
    return CardProgressInfo(
      current: int.tryParse(srcPipeUnknownMatch.group(1)!),
    );
  }

  final extraInt = int.tryParse(extra);
  final srcInt = int.tryParse(src);
  if (variant == DataVariant.library && srcInt != null) {
    return CardProgressInfo(current: srcInt);
  }
  if (srcInt != null && extraInt != null && extraInt >= srcInt) {
    return CardProgressInfo(
      current: srcInt,
      total: extraInt > 0 ? extraInt : null,
    );
  }
  if (srcInt != null) {
    return CardProgressInfo(current: srcInt);
  }

  final prefixedMatch =
      RegExp(r'(?:ep|episode|ch|chapter)\s*(\d+)', caseSensitive: false)
          .firstMatch(extra.isNotEmpty ? extra : src);
  if (prefixedMatch != null) {
    return CardProgressInfo(
      current: int.tryParse(prefixedMatch.group(1)!),
    );
  }

  final fallback = extra.isNotEmpty
      ? extra.replaceAll('_', ' ')
      : (src.isNotEmpty ? src : null);
  return CardProgressInfo(fallbackLabel: fallback);
}

bool shouldHideCardScore() {
  if (!Get.isRegistered<Settings>()) return false;
  return Get.find<Settings>().cardCustomization.ratingPosition == 'hidden';
}

String getCardScorePosition() {
  if (!Get.isRegistered<Settings>()) return 'top_right';
  return Get.find<Settings>().cardCustomization.ratingPosition;
}

bool isPersonalListVariant(DataVariant variant) {
  return variant == DataVariant.anilist ||
      variant == DataVariant.offline ||
      variant == DataVariant.library;
}

bool hasCardUserProgress(DataVariant variant, CardProgressInfo progress) {
  return isPersonalListVariant(variant) && progress.current != null;
}

CardScoreDisplay? resolveOverlayScore(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
) {
  final listScore = resolveListCardScore(itemData, variant);
  if (listScore != null) return listScore;
  if (variant == DataVariant.relation) {
    return null;
  }
  final extra = (itemData.extraData ?? '').trim();
  if (extra.isEmpty) return null;
  if (getIconForVariant(extra, variant, type) == Iconsax.star5) {
    final parsed = double.tryParse(extra);
    if (parsed != null && parsed > 0) {
      return CardScoreDisplay(
        text: _formatCardScore(parsed),
        isUserScore: false,
      );
    }
  }
  return null;
}

bool _isDuplicateOfVisibleScore(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
  String candidate,
) {
  if (candidate.isEmpty || shouldHideCardScore()) return false;
  final score = resolveOverlayScore(itemData, variant, type);
  if (score == null) return false;
  final cleanCandidate = candidate.replaceAll('★', '').trim();
  return cleanCandidate == score.text.trim();
}

String buildCardMetaSubtitle(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
  CardProgressInfo progress, {
  String? excludeText,
}) {
  if (isPersonalListVariant(variant)) return '';

  final raw = getBadgeText(itemData, variant, type).trim();
  if (raw.isEmpty) return '';
  if (_isDuplicateOfVisibleScore(itemData, variant, type, raw)) return '';

  if (excludeText != null &&
      excludeText.trim().isNotEmpty &&
      raw.toLowerCase() == excludeText.trim().toLowerCase()) {
    return '';
  }

  return raw;
}

class CardProgressText extends StatelessWidget {
  final String text;
  final double size;
  final TextVariant variant;
  final Color? color;
  final TextAlign? textAlign;
  final int maxLines;
  final TextOverflow overflow;

  const CardProgressText(
    this.text, {
    super.key,
    this.size = 12,
    this.variant = TextVariant.regular,
    this.color,
    this.textAlign,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  @override
  Widget build(BuildContext context) {
    if (!text.contains(' | ')) {
      return AnymeXText(
        text,
        size: size,
        variant: variant,
        color: color,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final parts = text.split(' | ');
    final effectiveColor = color ?? context.colors.onSurface;
    final align = switch (textAlign) {
      TextAlign.center => MainAxisAlignment.center,
      TextAlign.right || TextAlign.end => MainAxisAlignment.end,
      _ => MainAxisAlignment.start,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: align,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            Container(
              width: 1.2,
              height: (size * 0.72).clamp(7.0, 11.0),
              margin: const EdgeInsets.symmetric(horizontal: 4.5),
              decoration: BoxDecoration(
                color: effectiveColor.opaque(0.55, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          AnymeXText(
            parts[i],
            size: size,
            variant: variant,
            color: color,
            maxLines: maxLines,
            overflow: overflow,
          ),
        ],
      ],
    );
  }
}

class CardProgressBar extends StatelessWidget {
  final CardProgressInfo progress;
  final double height;
  final Color? trackColor;

  const CardProgressBar({
    super.key,
    required this.progress,
    this.height = 6,
    this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final current = (progress.current ?? 0).clamp(0, 1 << 30);
    final released = progress.released ?? 0;
    final total = progress.total ?? 0;
    final scale = total > 0
        ? total
        : (released > 0 ? released : (current > 0 ? current : 0));

    final segments = <AnymeXSliderSegment>[];
    if (scale > 0) {
      final currentEnd = (current / scale).clamp(0.0, 1.0);
      if (currentEnd > 0) {
        segments.add(
          AnymeXSliderSegment(
            start: 0.0,
            end: currentEnd,
            color: colors.primary,
          ),
        );
      }
      if (released > current) {
        final releasedEnd = (released / scale).clamp(currentEnd, 1.0);
        if (releasedEnd > currentEnd) {
          segments.add(
            AnymeXSliderSegment(
              start: currentEnd,
              end: releasedEnd,
              color: colors.tertiary,
            ),
          );
        }
      }
    }

    return IgnorePointer(
      child: AnymeXSliderM3(
        min: 0,
        max: 1,
        value: 0,
        showValueIndicator: false,
        segments: segments,
        onChanged: (_) {},
        theme: AnymeXSliderM3Theme(
          height: height,
          trackHeight: height,
          outerRadius: height / 2,
          innerRadius: 2,
          thumbGap: 0,
          edgeInset: 0,
          thumbWidth: 0,
          thumbHeight: 0,
          thumbCornerRadius: 0,
          segmentGap: 2.5,
          activeColor: Colors.transparent,
          inactiveColor: trackColor ??
              colors.surfaceContainerHighest.opaque(0.65, iReallyMeanIt: true),
        ),
      ),
    );
  }
}

class CardOverlayPill extends StatelessWidget {
  final String text;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? textColor;

  const CardOverlayPill({
    super.key,
    required this.text,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    this.backgroundColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: padding,
      decoration: ShapeDecoration(
        color:
            backgroundColor ?? colors.surface.opaque(0.90, iReallyMeanIt: true),
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      child: CardProgressText(
        text,
        size: fontSize,
        variant: TextVariant.bold,
        color: textColor ?? colors.onSurface,
        maxLines: 1,
      ),
    );
  }
}

String buildCardTopChipText(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
  CardProgressInfo progress,
) {
  if (hasCardUserProgress(variant, progress)) {
    return '${type == ItemType.anime ? 'Ep' : 'Ch'} ${progress.current}';
  }
  final raw = getBadgeText(itemData, variant, type).trim();
  if (_isDuplicateOfVisibleScore(itemData, variant, type, raw)) return '';
  return raw;
}

class ResolvedCardData {
  final CardProgressInfo progress;
  final bool showProgress;
  final CardScoreDisplay? score;
  final String progressLabel;
  final String metaText;
  final String subtitleText;
  final String topOverlayText;

  const ResolvedCardData({
    required this.progress,
    required this.showProgress,
    required this.score,
    required this.progressLabel,
    required this.metaText,
    required this.subtitleText,
    required this.topOverlayText,
  });
}

ResolvedCardData resolveCardData(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
) {
  final progress = parseCardProgress(itemData, variant, type);
  final showProgress = hasCardUserProgress(variant, progress);
  final score = shouldHideCardScore()
      ? null
      : resolveOverlayScore(itemData, variant, type);

  final progressLabel = showProgress ? progress.shortLabel().trim() : '';
  final metaText = isPersonalListVariant(variant)
      ? ''
      : buildCardMetaSubtitle(itemData, variant, type, progress);
  final subtitleText = progressLabel.isNotEmpty ? progressLabel : metaText;

  return ResolvedCardData(
    progress: progress,
    showProgress: showProgress,
    score: score,
    progressLabel: progressLabel,
    metaText: metaText,
    subtitleText: subtitleText,
    topOverlayText: subtitleText,
  );
}

class ScallopedScoreBadge extends StatelessWidget {
  final String scoreText;
  final double size;
  final bool isUserScore;

  const ScallopedScoreBadge({
    super.key,
    required this.scoreText,
    required this.size,
    this.isUserScore = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bgColor = isUserScore ? colors.tertiary : colors.primary;
    final fgColor = isUserScore ? colors.onTertiary : colors.onPrimary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _ScallopedBadgePainter(color: bgColor),
          ),
          AnymeXText(
            scoreText,
            size: (size * 0.32).clamp(10.0, 16.5),
            variant: isUserScore ? TextVariant.bold : TextVariant.semiBold,
            color: fgColor,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}

class PositionedCardScoreBadge extends StatelessWidget {
  final String scoreText;
  final double size;
  final bool isUserScore;
  final double top;
  final double bottom;
  final double horizontal;

  const PositionedCardScoreBadge({
    super.key,
    required this.scoreText,
    required this.size,
    this.isUserScore = true,
    this.top = 8,
    this.bottom = 8,
    this.horizontal = 8,
  });

  @override
  Widget build(BuildContext context) {
    final position = getCardScorePosition();
    if (position == 'hidden') return const SizedBox.shrink();

    final badge = ScallopedScoreBadge(
      scoreText: scoreText,
      size: size,
      isUserScore: isUserScore,
    );
    return switch (position) {
      'top_left' => Positioned(top: top, left: horizontal, child: badge),
      'bottom_left' =>
        Positioned(bottom: bottom, left: horizontal, child: badge),
      'bottom_right' =>
        Positioned(bottom: bottom, right: horizontal, child: badge),
      _ => Positioned(top: top, right: horizontal, child: badge),
    };
  }
}

class _ScallopedBadgePainter extends CustomPainter {
  final Color color;

  const _ScallopedBadgePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 48.0;
    final sy = size.height / 48.0;
    final path = Path()
      ..moveTo(16.3 * sx, 5.5 * sy)
      ..quadraticBezierTo(24.0 * sx, -3.0 * sy, 31.7 * sx, 5.5 * sy)
      ..quadraticBezierTo(43.1 * sx, 4.9 * sy, 42.5 * sx, 16.3 * sy)
      ..quadraticBezierTo(51.0 * sx, 24.0 * sy, 42.5 * sx, 31.7 * sy)
      ..quadraticBezierTo(43.1 * sx, 43.1 * sy, 31.7 * sx, 42.5 * sy)
      ..quadraticBezierTo(24.0 * sx, 51.0 * sy, 16.3 * sx, 42.5 * sy)
      ..quadraticBezierTo(4.9 * sx, 43.1 * sy, 5.5 * sx, 31.7 * sy)
      ..quadraticBezierTo(-3.0 * sx, 24.0 * sy, 5.5 * sx, 16.3 * sy)
      ..quadraticBezierTo(4.9 * sx, 4.9 * sy, 16.3 * sx, 5.5 * sy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ScallopedBadgePainter oldDelegate) =>
      oldDelegate.color != color;
}

class CloverProgressPlayButton extends StatelessWidget {
  final double size;
  final double cloverSize;
  final double strokeWidth;
  final double iconSize;
  final double progress;
  final bool showRing;
  final ItemType type;
  final Color? cloverColor;
  final Color? iconColor;
  final Color? ringColor;

  const CloverProgressPlayButton({
    super.key,
    required this.size,
    required this.cloverSize,
    required this.strokeWidth,
    required this.iconSize,
    required this.progress,
    required this.showRing,
    required this.type,
    this.cloverColor,
    this.iconColor,
    this.ringColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (showRing)
            CustomPaint(
              size: Size(size, size),
              painter: ProgressRingPainter(
                progress: progress > 0 ? progress : 0.0,
                activeColor: ringColor ?? colors.primary,
                trackColor: colors.surfaceContainerHighest
                    .opaque(0.75, iReallyMeanIt: true),
                strokeWidth: strokeWidth,
              ),
            ),
          M3EShapeContainer(
            kind: getAppAccentShapeKind(),
            width: cloverSize,
            height: cloverSize,
            color: cloverColor ??
                colors.surfaceContainerLowest.opaque(0.92, iReallyMeanIt: true),
            child: Center(
              child: CardMediaIcon(
                isAnime: type == ItemType.anime,
                filled: true,
                size: iconSize,
                color: iconColor ?? colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CardMediaIcon extends StatelessWidget {
  final bool isAnime;
  final bool filled;
  final double size;
  final Color color;
  final double? strokeWidth;

  const CardMediaIcon({
    super.key,
    required this.isAnime,
    required this.color,
    this.filled = true,
    this.size = 18,
    this.strokeWidth,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _CardMediaIconPainter(
        isAnime: isAnime,
        filled: filled,
        color: color,
        strokeWidth: strokeWidth ?? (size * 0.105).clamp(1.3, 2.6),
      ),
    );
  }
}

class _CardMediaIconPainter extends CustomPainter {
  final bool isAnime;
  final bool filled;
  final Color color;
  final double strokeWidth;

  const _CardMediaIconPainter({
    required this.isAnime,
    required this.filled,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isAnime) {
      _paintPlay(canvas, size);
    } else {
      _paintBook(canvas, size);
    }
  }

  void _paintPlay(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p1 = Offset(w * 0.28, h * 0.18);
    final p2 = Offset(w * 0.84, h * 0.50);
    final p3 = Offset(w * 0.28, h * 0.82);

    final path = _roundedTrianglePath(p1, p2, p3, radius: w * 0.14);
    final paint = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, paint);
  }

  Path _roundedTrianglePath(
    Offset a,
    Offset b,
    Offset c, {
    required double radius,
  }) {
    final points = [a, b, c];
    final path = Path();
    for (var i = 0; i < 3; i++) {
      final prev = points[(i + 2) % 3];
      final curr = points[i];
      final next = points[(i + 1) % 3];
      final vPrev = curr - prev;
      final vNext = next - curr;
      final dPrev = vPrev.distance;
      final dNext = vNext.distance;
      final r = radius.clamp(0.0, math.min(dPrev, dNext) * 0.35);
      final start = curr - (vPrev / dPrev) * r;
      final end = curr + (vNext / dNext) * r;
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, end.dx, end.dy);
    }
    path.close();
    return path;
  }

  void _paintBook(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (filled) {
      final leftPage = Path()
        ..moveTo(w * 0.47, h * 0.27)
        ..quadraticBezierTo(w * 0.31, h * 0.18, w * 0.14, h * 0.21)
        ..quadraticBezierTo(w * 0.10, h * 0.22, w * 0.10, h * 0.27)
        ..lineTo(w * 0.10, h * 0.72)
        ..quadraticBezierTo(w * 0.10, h * 0.77, w * 0.15, h * 0.77)
        ..quadraticBezierTo(w * 0.32, h * 0.75, w * 0.47, h * 0.83)
        ..close();

      final rightPage = Path()
        ..moveTo(w * 0.53, h * 0.27)
        ..quadraticBezierTo(w * 0.69, h * 0.18, w * 0.86, h * 0.21)
        ..quadraticBezierTo(w * 0.90, h * 0.22, w * 0.90, h * 0.27)
        ..lineTo(w * 0.90, h * 0.72)
        ..quadraticBezierTo(w * 0.90, h * 0.77, w * 0.85, h * 0.77)
        ..quadraticBezierTo(w * 0.68, h * 0.75, w * 0.53, h * 0.83)
        ..close();

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawPath(leftPage, paint);
      canvas.drawPath(rightPage, paint);
      return;
    }

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final outline = Path()
      ..moveTo(w * 0.50, h * 0.29)
      ..quadraticBezierTo(w * 0.33, h * 0.19, w * 0.15, h * 0.22)
      ..quadraticBezierTo(w * 0.11, h * 0.23, w * 0.11, h * 0.28)
      ..lineTo(w * 0.11, h * 0.72)
      ..quadraticBezierTo(w * 0.11, h * 0.77, w * 0.16, h * 0.77)
      ..quadraticBezierTo(w * 0.34, h * 0.75, w * 0.50, h * 0.83)
      ..quadraticBezierTo(w * 0.66, h * 0.75, w * 0.84, h * 0.77)
      ..quadraticBezierTo(w * 0.89, h * 0.77, w * 0.89, h * 0.72)
      ..lineTo(w * 0.89, h * 0.28)
      ..quadraticBezierTo(w * 0.89, h * 0.23, w * 0.85, h * 0.22)
      ..quadraticBezierTo(w * 0.67, h * 0.19, w * 0.50, h * 0.29);

    canvas.drawPath(outline, strokePaint);
    canvas.drawLine(
      Offset(w * 0.50, h * 0.29),
      Offset(w * 0.50, h * 0.82),
      strokePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CardMediaIconPainter oldDelegate) {
    return oldDelegate.isAnime != isAnime ||
        oldDelegate.filled != filled ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class ProgressRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  const ProgressRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

Widget buildCardSkeleton(BuildContext context, {bool isList = false}) {
  return _BlinkingSkeletonCard(isList: isList);
}

class _BlinkingSkeletonCard extends StatefulWidget {
  final bool isList;

  const _BlinkingSkeletonCard({required this.isList});

  @override
  State<_BlinkingSkeletonCard> createState() => _BlinkingSkeletonCardState();
}

class _BlinkingSkeletonCardState extends State<_BlinkingSkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blockColor = colors.surfaceContainerHighest
        .opaque(isDark ? 0.34 : 0.45, iReallyMeanIt: true);

    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 0.85).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.isList
          ? Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: blockColor.opaque(0.18, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    width: 72,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 28),
                          child: Container(
                            height: 12,
                            decoration: BoxDecoration(
                              color: blockColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 10,
                          width: 96,
                          decoration: BoxDecoration(
                            color: blockColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
