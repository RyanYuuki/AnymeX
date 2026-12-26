import 'dart:math' as math;

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class AnymeXBadge extends StatelessWidget {
  final Widget child;
  final String label;
  final Color? backgroundColor;
  final Color? textColor;
  final double? fontSize;
  final Offset offset;
  final bool visible;

  const AnymeXBadge({
    super.key,
    required this.child,
    required this.label,
    this.backgroundColor,
    this.textColor,
    this.fontSize,
    this.offset = const Offset(-2, -2),
    this.visible = true,
  });

  static Widget newBadge(BuildContext context, {bool inverted = false}) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = inverted
        ? cs.onPrimary.opaque(0.22, iReallyMeanIt: true)
        : cs.primary.opaque(0.16, iReallyMeanIt: true);
    final borderColor = inverted
        ? cs.onPrimary.opaque(0.45, iReallyMeanIt: true)
        : cs.primary.opaque(0.35, iReallyMeanIt: true);
    final fgColor = inverted ? cs.onPrimary : cs.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: borderColor,
          width: 1,
        ),
      ),
      child: AnymeXText(
        context.l10n.newLabel.toUpperCase(),
        size: 8.5,
        variant: TextVariant.bold,
        color: fgColor,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          height: 1.1,
          color: fgColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!visible || label.isEmpty || label == '0') {
      return child;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bgColor = backgroundColor ?? colors.primary;
    final resolvedTextColor = textColor ?? _resolveForeground(colors, bgColor);
    final resolvedFontSize = fontSize ?? 9.0;
    final badgeSize = math.max(
      20.0,
      resolvedFontSize * (label.length <= 1 ? 2.1 : (label.length == 2 ? 2.4 : 2.9)),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: offset.dy,
          right: offset.dx,
          child: M3EShapeContainer(
            kind: getAppAccentShapeKind(),
            width: badgeSize,
            height: badgeSize,
            color: bgColor,
            child: Center(
              child: AnymeXText(
                label,
                variant: TextVariant.bold,
                size: resolvedFontSize,
                color: resolvedTextColor,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Color _resolveForeground(ColorScheme colors, Color bg) {
    if (bg == colors.error) return colors.onError;
    if (bg == colors.primary) return colors.onPrimary;
    if (bg == colors.secondary) return colors.onSecondary;
    if (bg == colors.tertiary) return colors.onTertiary;
    if (bg == colors.errorContainer) return colors.onErrorContainer;
    if (bg == colors.primaryContainer) return colors.onPrimaryContainer;
    if (bg == colors.secondaryContainer) return colors.onSecondaryContainer;
    if (bg == colors.tertiaryContainer) return colors.onTertiaryContainer;
    return ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
        ? Colors.white
        : Colors.black;
  }
}
