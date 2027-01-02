import 'dart:math' as math;

import 'package:flutter/material.dart';

const double kUiScaleMin = 0.75;
const double kUiScaleMax = 1.25;
const double kUiScaleDefault = 1.0;
const double kUiScaleStep = 0.05;

double snapUiScale(double value) {
  final clamped = value.clamp(kUiScaleMin, kUiScaleMax);
  final snapped = kUiScaleMin +
      ((clamped - kUiScaleMin) / kUiScaleStep).round() * kUiScaleStep;
  return double.parse(snapped.toStringAsFixed(2));
}

int uiScalePercent(double value) => (value * 100).round();

/// Scales the entire Flutter subtree (layout, cards, icons, spacing, sheets,
/// dialogs, and menus) live without restarting the app.
class UiScaleViewport extends StatelessWidget {
  final double scale;
  final double fontScale;
  final bool ignoreSystemFontScale;
  final Widget child;

  const UiScaleViewport({
    super.key,
    required this.scale,
    required this.fontScale,
    required this.ignoreSystemFontScale,
    required this.child,
  });

  static TextScaler resolveTextScaler(
    MediaQueryData mq, {
    required double fontScale,
    required bool ignoreSystemFontScale,
  }) {
    final base = ignoreSystemFontScale ? 1.0 : mq.textScaler.scale(1.0);
    return TextScaler.linear((base * fontScale).clamp(0.70, 1.80));
  }

  static EdgeInsets _scaleInsets(EdgeInsets insets, double factor) {
    return EdgeInsets.fromLTRB(
      insets.left / factor,
      insets.top / factor,
      insets.right / factor,
      insets.bottom / factor,
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveScale = snapUiScale(scale);
    final isDefaultUiScale = (effectiveScale - 1.0).abs() < 0.001;
    final mq = MediaQuery.of(context);
    final resolvedTextScaler = resolveTextScaler(
      mq,
      fontScale: fontScale,
      ignoreSystemFontScale: ignoreSystemFontScale,
    );

    if (isDefaultUiScale) {
      if (!ignoreSystemFontScale && (fontScale - 1.0).abs() < 0.001) {
        return child;
      }
      return MediaQuery(
        data: mq.copyWith(textScaler: resolvedTextScaler),
        child: child,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedSize = constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth.isFinite &&
            constraints.maxHeight.isFinite &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0;

        final outerWidth = hasBoundedSize ? constraints.maxWidth : mq.size.width;
        final outerHeight =
            hasBoundedSize ? constraints.maxHeight : mq.size.height;
        final logicalWidth = outerWidth / effectiveScale;
        final logicalHeight = outerHeight / effectiveScale;

        final scaledMq = mq.copyWith(
          size: Size(logicalWidth, logicalHeight),
          devicePixelRatio: mq.devicePixelRatio * effectiveScale,
          padding: _scaleInsets(mq.padding, effectiveScale),
          viewPadding: _scaleInsets(mq.viewPadding, effectiveScale),
          viewInsets: _scaleInsets(mq.viewInsets, effectiveScale),
          systemGestureInsets:
              _scaleInsets(mq.systemGestureInsets, effectiveScale),
          textScaler: resolvedTextScaler,
        );

        return SizedBox(
          width: outerWidth,
          height: outerHeight,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: logicalWidth,
              maxWidth: logicalWidth,
              minHeight: logicalHeight,
              maxHeight: logicalHeight,
              child: Transform.scale(
                scale: effectiveScale,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: logicalWidth,
                  height: logicalHeight,
                  child: MediaQuery(
                    data: scaledMq,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Renders a non-interactive preview box scaled by [relativeScale] relative to
/// the currently applied interface scale.
class UiScalePreviewBox extends StatelessWidget {
  final double relativeScale;
  final double fontScale;
  final bool ignoreSystemFontScale;
  final Widget child;

  const UiScalePreviewBox({
    super.key,
    required this.relativeScale,
    required this.fontScale,
    required this.ignoreSystemFontScale,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final safeScale = relativeScale.clamp(0.5, 2.0);
    final mq = MediaQuery.of(context);
    final resolvedTextScaler = UiScaleViewport.resolveTextScaler(
      mq,
      fontScale: fontScale,
      ignoreSystemFontScale: ignoreSystemFontScale,
    );

    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : mq.size.width;
            final logicalWidth = math.max(1.0, maxWidth / safeScale);

            return SizedBox(
              width: maxWidth,
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: logicalWidth,
                  child: MediaQuery(
                    data: mq.copyWith(
                      size: Size(logicalWidth, mq.size.height),
                      devicePixelRatio: mq.devicePixelRatio * safeScale,
                      textScaler: resolvedTextScaler,
                    ),
                    child: child,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
