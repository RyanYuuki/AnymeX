import 'dart:math' as math;

import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

IconData getIconForVariant(String extraData, DataVariant variant, ItemType type) {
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
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(20),
        border: isUser
            ? null
            : Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.25),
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

  const MediaScoreBadge({
    super.key,
    required this.itemData,
    required this.variant,
    this.top = 6,
    this.right = 6,
  });

  @override
  Widget build(BuildContext context) {
    final score = resolveListCardScore(itemData, variant);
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
          borderRadius: BorderRadius.circular((radius - 2).clamp(0, double.infinity).toDouble().multiplyRoundness()),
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
    final badgeIcon = getIconForVariant(itemData.extraData ?? '', variant, type);
    final textWidget = AnymeXText(
      badgeText,
      color: isBlurred ? theme.colorScheme.primary : theme.colorScheme.onPrimary,
      size: 11,
      variant: TextVariant.bold,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isBlurred
            ? context.colors.surfaceContainer.withOpacity(0.6)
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
    final badgeIcon = getIconForVariant(itemData.extraData ?? '', variant, type);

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
              AnymeXText(badgeText,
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
        child: AnymeXText(title,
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
      child: AnymeXText(title,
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
            AnymeXText(progressText,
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
  final int? total;
  final String? fallbackLabel;

  const CardProgressInfo({
    this.current,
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
    if (current != null && total != null && total! > 0) {
      return '$current/$total';
    }
    if (current != null) return '$current';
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
    if (current != null) return 'Ep $current';
    return fallbackLabel ?? '';
  }
}

CardProgressInfo parseCardProgress(
    CarouselData itemData, DataVariant variant, ItemType type) {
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

bool hasCardUserProgress(
    DataVariant variant, CardProgressInfo progress) {
  return isPersonalListVariant(variant) && progress.current != null;
}

CardScoreDisplay? resolveOverlayScore(
  CarouselData itemData,
  DataVariant variant,
  ItemType type,
) {
  final listScore = resolveListCardScore(itemData, variant);
  if (listScore != null) return listScore;
  if (variant == DataVariant.staff || variant == DataVariant.relation) {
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
      child: AnymeXText(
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
      'bottom_left' => Positioned(bottom: bottom, left: horizontal, child: badge),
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
                trackColor:
                    colors.surfaceContainerHighest.opaque(0.75, iReallyMeanIt: true),
                strokeWidth: strokeWidth,
              ),
            ),
          M3EShapeContainer(
            kind: M3EShapeKind.clover8Leaf,
            width: cloverSize,
            height: cloverSize,
            color: cloverColor ??
                colors.surfaceContainerLowest.opaque(0.92, iReallyMeanIt: true),
            child: Center(
              child: Icon(
                type == ItemType.anime
                    ? Icons.play_arrow_rounded
                    : Icons.menu_book_rounded,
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
    final colors = Theme.of(context).colorScheme;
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
                color: blockColor.withValues(alpha: 0.18),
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
