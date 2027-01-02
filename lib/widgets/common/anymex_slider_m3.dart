import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';

@immutable
class AnymeXSliderSegment {
  final double start;
  final double end;
  final Color color;

  const AnymeXSliderSegment({
    required this.start,
    required this.end,
    required this.color,
  });
}

@immutable
class AnymeXSliderM3Theme {
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? secondaryActiveColor;
  final double height;
  final double trackHeight;
  final double outerRadius;
  final double innerRadius;
  final double thumbGap;
  final double edgeInset;
  final double thumbWidth;
  final double thumbHeight;
  final double thumbCornerRadius;
  final double segmentGap;

  const AnymeXSliderM3Theme({
    this.activeColor,
    this.inactiveColor,
    this.secondaryActiveColor,
    this.height = 32,
    this.trackHeight = 32,
    this.outerRadius = 12,
    this.innerRadius = 2,
    this.thumbGap = 12,
    this.edgeInset = 6,
    this.thumbWidth = 4,
    this.thumbHeight = 40,
    this.thumbCornerRadius = 2,
    this.segmentGap = 4,
  });

  AnymeXSliderM3Theme _resolve(BuildContext context) {
    final scheme = context.colors;
    final resolvedActive = activeColor ?? scheme.primary;
    return AnymeXSliderM3Theme(
      activeColor: resolvedActive,
      inactiveColor: inactiveColor ?? resolvedActive.opaque(0.2, iReallyMeanIt: true),
      secondaryActiveColor:
          secondaryActiveColor ?? resolvedActive.opaque(0.4, iReallyMeanIt: true),
      height: height,
      trackHeight: trackHeight,
      outerRadius: outerRadius,
      innerRadius: innerRadius,
      thumbGap: thumbGap,
      edgeInset: edgeInset,
      thumbWidth: thumbWidth,
      thumbHeight: thumbHeight,
      thumbCornerRadius: thumbCornerRadius,
      segmentGap: segmentGap,
    );
  }

  AnymeXSliderM3Theme copyWith({
    Color? activeColor,
    Color? inactiveColor,
    Color? secondaryActiveColor,
    double? height,
    double? trackHeight,
    double? outerRadius,
    double? innerRadius,
    double? thumbGap,
    double? edgeInset,
    double? thumbWidth,
    double? thumbHeight,
    double? thumbCornerRadius,
    double? segmentGap,
  }) {
    return AnymeXSliderM3Theme(
      activeColor: activeColor ?? this.activeColor,
      inactiveColor: inactiveColor ?? this.inactiveColor,
      secondaryActiveColor: secondaryActiveColor ?? this.secondaryActiveColor,
      height: height ?? this.height,
      trackHeight: trackHeight ?? this.trackHeight,
      outerRadius: outerRadius ?? this.outerRadius,
      innerRadius: innerRadius ?? this.innerRadius,
      thumbGap: thumbGap ?? this.thumbGap,
      edgeInset: edgeInset ?? this.edgeInset,
      thumbWidth: thumbWidth ?? this.thumbWidth,
      thumbHeight: thumbHeight ?? this.thumbHeight,
      thumbCornerRadius: thumbCornerRadius ?? this.thumbCornerRadius,
      segmentGap: segmentGap ?? this.segmentGap,
    );
  }
}

class AnymeXSliderM3 extends StatelessWidget {
  final double value;
  final double? secondaryTrackValue;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final bool showValueIndicator;
  final FocusNode? focusNode;
  final AnymeXSliderM3Theme theme;
  final List<AnymeXSliderSegment> segments;

  const AnymeXSliderM3({
    super.key,
    required this.value,
    this.secondaryTrackValue,
    this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.showValueIndicator = true,
    this.focusNode,
    this.theme = const AnymeXSliderM3Theme(),
    this.segments = const [],
  });

  @override
  Widget build(BuildContext context) {
    final resolvedTheme = theme._resolve(context);

    return SliderTheme(
      data: SliderThemeData(
        trackHeight: resolvedTheme.trackHeight,
        activeTrackColor: resolvedTheme.activeColor,
        inactiveTrackColor: resolvedTheme.inactiveColor,
        secondaryActiveTrackColor: resolvedTheme.secondaryActiveColor,
        disabledActiveTrackColor: resolvedTheme.activeColor,
        disabledInactiveTrackColor: resolvedTheme.inactiveColor,
        disabledSecondaryActiveTrackColor: resolvedTheme.secondaryActiveColor,
        thumbColor: resolvedTheme.activeColor,
        disabledThumbColor: resolvedTheme.activeColor,
        overlayShape: SliderComponentShape.noOverlay,
        showValueIndicator: showValueIndicator
            ? ShowValueIndicator.always
            : ShowValueIndicator.never,
        trackShape: _AnymeXSliderM3TrackShape(
          outerRadius: resolvedTheme.outerRadius,
          innerRadius: resolvedTheme.innerRadius,
          thumbGap: resolvedTheme.thumbGap,
          edgeInset: resolvedTheme.edgeInset,
          segmentGap: resolvedTheme.segmentGap,
          segments: segments,
        ),
        thumbShape: _AnymeXSliderM3ThumbShape(
          width: resolvedTheme.thumbWidth,
          height: resolvedTheme.thumbHeight,
          cornerRadius: resolvedTheme.thumbCornerRadius,
        ),
        tickMarkShape: SliderTickMarkShape.noTickMark,
        padding: EdgeInsets.zero,
      ),
      child: Slider(
        focusNode:
            focusNode ?? FocusNode(canRequestFocus: false, skipTraversal: true),
        value: value,
        secondaryTrackValue: secondaryTrackValue,
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
        min: min,
        max: max,
        divisions: divisions,
        label: label ?? value.toStringAsFixed(1),
      ),
    );
  }
}

class _AnymeXSliderM3TrackShape extends SliderTrackShape {
  const _AnymeXSliderM3TrackShape({
    required this.outerRadius,
    required this.innerRadius,
    this.thumbGap = 10,
    this.edgeInset = 6,
    this.segmentGap = 4,
    this.segments = const [],
  });

  final double outerRadius;
  final double innerRadius;
  final double thumbGap;
  final double edgeInset;
  final double segmentGap;
  final List<AnymeXSliderSegment> segments;

  Rect _baseTrackRect({
    required RenderBox parentBox,
    required Offset offset,
    required SliderThemeData sliderTheme,
    required bool isEnabled,
    required bool isDiscrete,
  }) {
    final thumbWidth =
        sliderTheme.thumbShape?.getPreferredSize(isEnabled, isDiscrete).width ??
            0;
    final trackHeight = sliderTheme.trackHeight ?? 0;
    final trackLeft = offset.dx + thumbWidth / 2;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    final trackWidth = parentBox.size.width - thumbWidth;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final baseTrackRect = _baseTrackRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );

    final safeInset = edgeInset.clamp(0.0, baseTrackRect.width / 2).toDouble();
    return Rect.fromLTRB(
      baseTrackRect.left + safeInset,
      baseTrackRect.top,
      baseTrackRect.right - safeInset,
      baseTrackRect.bottom,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final canvas = context.canvas;
    final baseTrackRect = _baseTrackRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final effectiveTrackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );

    final activeColor = ColorTween(
          begin: sliderTheme.disabledActiveTrackColor,
          end: sliderTheme.activeTrackColor,
        ).evaluate(enableAnimation) ??
        Colors.transparent;
    final inactiveColor = ColorTween(
          begin: sliderTheme.disabledInactiveTrackColor,
          end: sliderTheme.inactiveTrackColor,
        ).evaluate(enableAnimation) ??
        Colors.transparent;

    final thumbX = thumbCenter.dx.clamp(
      effectiveTrackRect.left,
      effectiveTrackRect.right,
    );
    var halfGap = thumbGap / 2;
    final leftRoom = thumbX - baseTrackRect.left;
    final rightRoom = baseTrackRect.right - thumbX;
    if (halfGap > leftRoom) {
      halfGap = leftRoom;
    }
    if (halfGap > rightRoom) {
      halfGap = rightRoom;
    }

    final leftEnd = (thumbX - halfGap).clamp(
      baseTrackRect.left,
      baseTrackRect.right,
    );
    final rightStart = (thumbX + halfGap).clamp(
      baseTrackRect.left,
      baseTrackRect.right,
    );

    final secondaryX = secondaryOffset?.dx.clamp(
      baseTrackRect.left,
      baseTrackRect.right,
    );

    final leftColor =
        textDirection == TextDirection.ltr ? activeColor : inactiveColor;
    final rightColor =
        textDirection == TextDirection.ltr ? inactiveColor : activeColor;

    final trackLeft = baseTrackRect.left;
    final trackRight = baseTrackRect.right;
    final trackWidth = trackRight - trackLeft;
    final hasSegments = segments.isNotEmpty && trackWidth > 0;

    if (!hasSegments) {
      if (secondaryX != null &&
          sliderTheme.secondaryActiveTrackColor != null &&
          secondaryX > trackLeft) {
        final secondaryRect = Rect.fromLTRB(
          trackLeft,
          baseTrackRect.top,
          secondaryX,
          baseTrackRect.bottom,
        );
        _paintSegment(
          canvas: canvas,
          segmentRect: secondaryRect,
          color: sliderTheme.secondaryActiveTrackColor!,
          startRadius: outerRadius,
          endRadius: innerRadius,
          anchorToStart: true,
        );
      }

      final leftRect = Rect.fromLTRB(
        trackLeft,
        baseTrackRect.top,
        leftEnd,
        baseTrackRect.bottom,
      );
      final rightRect = Rect.fromLTRB(
        rightStart,
        baseTrackRect.top,
        trackRight,
        baseTrackRect.bottom,
      );

      if (leftRect.width > 0) {
        _paintSegment(
          canvas: canvas,
          segmentRect: leftRect,
          color: leftColor,
          startRadius: outerRadius,
          endRadius: innerRadius,
          anchorToStart: true,
        );
      }

      if (rightRect.width > 0) {
        _paintSegment(
          canvas: canvas,
          segmentRect: rightRect,
          color: rightColor,
          startRadius: innerRadius,
          endRadius: outerRadius,
          anchorToStart: false,
        );
      }
      return;
    }

    final normalized = <({double startX, double endX, Color color})>[];
    for (final seg in segments) {
      final s = seg.start.clamp(0.0, 1.0);
      final e = seg.end.clamp(0.0, 1.0);
      if (e <= s) continue;
      final sx = trackLeft + s * trackWidth;
      final ex = trackLeft + e * trackWidth;
      if (ex > sx) {
        normalized.add((startX: sx, endX: ex, color: seg.color));
      }
    }
    normalized.sort((a, b) => a.startX.compareTo(b.startX));

    final mergedSegments = <({double startX, double endX, Color color})>[];
    for (final seg in normalized) {
      if (mergedSegments.isEmpty || seg.startX >= mergedSegments.last.endX) {
        mergedSegments.add(seg);
      } else {
        final prev = mergedSegments.removeLast();
        mergedSegments.add((
          startX: prev.startX,
          endX: prev.endX > seg.endX ? prev.endX : seg.endX,
          color: prev.color,
        ));
      }
    }

    final halfSegGap = segmentGap / 2;

    void paintSubRange(double startX, double endX, Color color,
        {bool paintSecondary = false}) {
      if (endX <= startX) return;

      void drawPiece(double a, double b, bool isLeftOfThumb) {
        if (b <= a) return;
        final sR = (a - trackLeft).abs() < 0.5 ? outerRadius : innerRadius;
        final eR = (trackRight - b).abs() < 0.5 ? outerRadius : innerRadius;
        final rect = Rect.fromLTRB(
          a,
          baseTrackRect.top,
          b,
          baseTrackRect.bottom,
        );
        if (paintSecondary &&
            secondaryX != null &&
            sliderTheme.secondaryActiveTrackColor != null &&
            secondaryX > a) {
          final secEnd = secondaryX < b ? secondaryX : b;
          final secRect = Rect.fromLTRB(
            a,
            baseTrackRect.top,
            secEnd,
            baseTrackRect.bottom,
          );
          _paintSegment(
            canvas: canvas,
            segmentRect: secRect,
            color: sliderTheme.secondaryActiveTrackColor!,
            startRadius: sR,
            endRadius: (secEnd - b).abs() < 0.5 ? eR : innerRadius,
            anchorToStart: isLeftOfThumb,
          );
        }
        _paintSegment(
          canvas: canvas,
          segmentRect: rect,
          color: color,
          startRadius: sR,
          endRadius: eR,
          anchorToStart: isLeftOfThumb,
        );
      }

      if (endX <= leftEnd) {
        drawPiece(startX, endX, true);
      } else if (startX >= rightStart) {
        drawPiece(startX, endX, false);
      } else {
        if (startX < leftEnd) {
          drawPiece(startX, leftEnd, true);
        }
        if (rightStart < endX) {
          drawPiece(rightStart, endX, false);
        }
      }
    }

    double cursor = trackLeft;
    for (final seg in mergedSegments) {
      final touchesLeftEdge = (seg.startX - trackLeft).abs() < 0.5;
      final touchesRightEdge = (trackRight - seg.endX).abs() < 0.5;

      final normalEnd = touchesLeftEdge ? cursor : seg.startX - halfSegGap;
      if (normalEnd > cursor) {
        if (cursor < leftEnd) {
          final aEnd = normalEnd < leftEnd ? normalEnd : leftEnd;
          paintSubRange(cursor, aEnd, leftColor);
        }
        if (normalEnd > rightStart) {
          final iStart = cursor > rightStart ? cursor : rightStart;
          paintSubRange(iStart, normalEnd, rightColor, paintSecondary: true);
        }
      }

      final segDrawStart = touchesLeftEdge ? seg.startX : seg.startX + halfSegGap;
      final segDrawEnd = touchesRightEdge ? seg.endX : seg.endX - halfSegGap;
      if (segDrawEnd > segDrawStart) {
        paintSubRange(segDrawStart, segDrawEnd, seg.color);
      }

      cursor = touchesRightEdge ? trackRight : seg.endX + halfSegGap;
    }

    if (cursor < trackRight) {
      if (cursor < leftEnd) {
        final aEnd = trackRight < leftEnd ? trackRight : leftEnd;
        paintSubRange(cursor, aEnd, leftColor);
      }
      if (trackRight > rightStart) {
        final iStart = cursor > rightStart ? cursor : rightStart;
        paintSubRange(iStart, trackRight, rightColor, paintSecondary: true);
      }
    }
  }

  void _paintSegment({
    required Canvas canvas,
    required Rect segmentRect,
    required Color color,
    required double startRadius,
    required double endRadius,
    required bool anchorToStart,
  }) {
    if (segmentRect.width <= 0) {
      return;
    }

    final minTemplateWidth = startRadius + endRadius;
    final templateWidth = segmentRect.width < minTemplateWidth
        ? minTemplateWidth
        : segmentRect.width;
    final templateRect = anchorToStart
        ? Rect.fromLTWH(
            segmentRect.left,
            segmentRect.top,
            templateWidth,
            segmentRect.height,
          )
        : Rect.fromLTWH(
            segmentRect.right - templateWidth,
            segmentRect.top,
            templateWidth,
            segmentRect.height,
          );

    canvas.save();
    canvas.clipRect(segmentRect);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        templateRect,
        topLeft: Radius.circular(startRadius),
        bottomLeft: Radius.circular(startRadius),
        topRight: Radius.circular(endRadius),
        bottomRight: Radius.circular(endRadius),
      ),
      Paint()..color = color,
    );
    canvas.restore();
  }
}

class _AnymeXSliderM3ThumbShape extends SliderComponentShape {
  const _AnymeXSliderM3ThumbShape({
    required this.width,
    required this.height,
    required this.cornerRadius,
  });

  final double width;
  final double height;
  final double cornerRadius;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    return Size(width, height);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final thumbColor = ColorTween(
          begin: sliderTheme.disabledThumbColor,
          end: sliderTheme.thumbColor,
        ).evaluate(enableAnimation) ??
        Colors.transparent;
    final canvas = context.canvas;

    final thumbRect = Rect.fromCenter(
      center: center,
      width: width,
      height: height,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        thumbRect,
        Radius.circular(cornerRadius),
      ),
      Paint()..color = thumbColor,
    );
  }
}
