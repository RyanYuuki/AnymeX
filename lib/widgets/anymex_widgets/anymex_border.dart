import 'package:flutter/material.dart';

import 'package:anymex/utils/theme_extensions.dart';
class Ios27BoxBorder extends BoxBorder {
  final double width;
  final double edgeWidth;
  final bool isDark;
  final Alignment lightSource;
  final Color? specularColor;
  final Color? shadowColor;

  const Ios27BoxBorder({
    this.width = 0.75,
    this.edgeWidth = 1.0,
    this.isDark = true,
    this.lightSource = Alignment.topCenter,
    this.specularColor,
    this.shadowColor,
  });

  @override
  BorderSide get top => BorderSide(width: width);

  @override
  BorderSide get bottom => BorderSide(width: width);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(width);

  @override
  bool get isUniform => true;

  @override
  Ios27BoxBorder scale(double t) {
    return Ios27BoxBorder(
      width: width * t,
      edgeWidth: edgeWidth * t,
      isDark: isDark,
      lightSource: lightSource,
      specularColor: specularColor,
      shadowColor: shadowColor,
    );
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    if (width <= 0.0 || rect.isEmpty) return;

    final outer = shape == BoxShape.circle
        ? RRect.fromRectAndRadius(
            Rect.fromCircle(center: rect.center, radius: rect.shortestSide / 2),
            Radius.circular(rect.shortestSide / 2),
          )
        : (borderRadius ?? BorderRadius.zero).toRRect(rect).scaleRadii();

    if (edgeWidth > 0.0) {
      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = edgeWidth
        ..color =
            shadowColor ?? Colors.black.opaque(isDark ? 0.18 : 0.08, iReallyMeanIt: true);

      canvas.drawRRect(outer.deflate(width + edgeWidth / 2), edgePaint);
    }

    final peak =
        specularColor ?? Colors.white.opaque(isDark ? 0.40 : 0.85, iReallyMeanIt: true);

    Color fade(double factor) => peak.opaque(peak.a * factor, iReallyMeanIt: true);

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: lightSource,
        end: Alignment(-lightSource.x, -lightSource.y),
        colors: [
          peak,
          fade(isDark ? 0.20 : 0.35),
          fade(isDark ? 0.12 : 0.25),
          fade(isDark ? 0.60 : 0.70),
        ],
        stops: const [0.0, 0.35, 0.65, 1.0],
      ).createShader(outer.outerRect);

    canvas.drawRRect(outer.deflate(width / 2), rimPaint);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Ios27BoxBorder &&
        other.width == width &&
        other.edgeWidth == edgeWidth &&
        other.isDark == isDark &&
        other.lightSource == lightSource &&
        other.specularColor == specularColor &&
        other.shadowColor == shadowColor;
  }

  @override
  int get hashCode => Object.hash(
        width,
        edgeWidth,
        isDark,
        lightSource,
        specularColor,
        shadowColor,
      );
}

class AnymeXBorder extends StatelessWidget {
  final Widget child;
  final double radius;
  final double width;
  final BorderRadius? borderRadius;
  final Alignment lightSource;
  final Color? specularColor;
  final Color? shadowColor;

  const AnymeXBorder({
    super.key,
    required this.child,
    this.radius = 16.0,
    this.width = 0.75,
    this.borderRadius,
    this.lightSource = Alignment.topCenter,
    this.specularColor,
    this.shadowColor,
  });

  static Ios27BoxBorder boxBorder(
    BuildContext context, {
    double width = 0.75,
    Alignment lightSource = Alignment.topCenter,
    Color? specularColor,
    Color? shadowColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Ios27BoxBorder(
      width: width,
      isDark: isDark,
      lightSource: lightSource,
      specularColor: specularColor,
      shadowColor: shadowColor,
    );
  }

  static BoxDecoration decoration(
    BuildContext context, {
    Color? color,
    double radius = 16.0,
    BorderRadius? borderRadius,
    double width = 0.75,
    List<BoxShadow>? boxShadow,
    BoxShape shape = BoxShape.rectangle,
    Alignment lightSource = Alignment.topCenter,
    Color? specularColor,
    Color? shadowColor,
  }) {
    final effectiveRadius = shape == BoxShape.circle
        ? null
        : (borderRadius ?? BorderRadius.circular(radius));

    return BoxDecoration(
      color: color,
      shape: shape,
      borderRadius: effectiveRadius,
      border: boxBorder(
        context,
        width: width,
        lightSource: lightSource,
        specularColor: specularColor,
        shadowColor: shadowColor,
      ),
      boxShadow: boxShadow,
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? BorderRadius.circular(radius);
    final border = boxBorder(
      context,
      width: width,
      lightSource: lightSource,
      specularColor: specularColor,
      shadowColor: shadowColor,
    );

    return CustomPaint(
      foregroundPainter: _Ios27BorderCustomPainter(
        border: border,
        borderRadius: effectiveRadius,
      ),
      child: child,
    );
  }
}

class _Ios27BorderCustomPainter extends CustomPainter {
  final Ios27BoxBorder border;
  final BorderRadius borderRadius;

  const _Ios27BorderCustomPainter({
    required this.border,
    required this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    border.paint(
      canvas,
      Offset.zero & size,
      borderRadius: borderRadius,
    );
  }

  @override
  bool shouldRepaint(covariant _Ios27BorderCustomPainter oldDelegate) {
    return oldDelegate.border != border ||
        oldDelegate.borderRadius != borderRadius;
  }
}

extension Ios27BorderExtension on Widget {
  Widget withIos27Border({
    double radius = 16.0,
    double width = 0.75,
    BorderRadius? borderRadius,
    Alignment lightSource = Alignment.topCenter,
    Color? specularColor,
    Color? shadowColor,
  }) {
    return AnymeXBorder(
      radius: radius,
      width: width,
      borderRadius: borderRadius,
      lightSource: lightSource,
      specularColor: specularColor,
      shadowColor: shadowColor,
      child: this,
    );
  }

  Widget ios27Border({
    double radius = 16.0,
    double width = 0.75,
    BorderRadius? borderRadius,
    Alignment lightSource = Alignment.topCenter,
    Color? specularColor,
    Color? shadowColor,
  }) {
    return withIos27Border(
      radius: radius,
      width: width,
      borderRadius: borderRadius,
      lightSource: lightSource,
      specularColor: specularColor,
      shadowColor: shadowColor,
    );
  }
}
