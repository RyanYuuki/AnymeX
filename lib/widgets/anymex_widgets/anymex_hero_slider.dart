import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class AnymeXHeroSlider extends StatefulWidget {
  final String label;
  final String valueLabel;
  final String badgeText;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final Color? backgroundColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final M3EShapeKind badgeShape;

  const AnymeXHeroSlider({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.badgeText,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    this.onChanged,
    this.backgroundColor,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.all(18),
    this.badgeShape = M3EShapeKind.cookie9Sided,
  });

  @override
  State<AnymeXHeroSlider> createState() => _AnymeXHeroSliderState();
}

class _AnymeXHeroSliderState extends State<AnymeXHeroSlider> {
  static const Cubic _springCurve = Cubic(0.34, 1.56, 0.64, 1.0);
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bg = widget.backgroundColor ??
        colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true);

    return Container(
      width: double.infinity,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      widget.label,
                      size: 12.5,
                      variant: TextVariant.semiBold,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: _springCurve,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      ),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.2),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: AnymeXText(
                        widget.valueLabel,
                        key: ValueKey<String>(widget.valueLabel),
                        size: 20,
                        variant: TextVariant.bold,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedScale(
                scale: _isDragging ? 1.12 : 1.0,
                duration: Duration(milliseconds: _isDragging ? 140 : 380),
                curve: _isDragging ? Curves.easeOutCubic : _springCurve,
                child: M3EShapeContainer(
                  kind: widget.badgeShape,
                  width: 48,
                  height: 48,
                  color: colors.primary,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      switchInCurve: _springCurve,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween<double>(begin: 0.7, end: 1.0)
                            .animate(animation),
                        child: FadeTransition(
                          opacity: animation,
                          child: child,
                        ),
                      ),
                      child: AnymeXText(
                        widget.badgeText,
                        key: ValueKey<String>(widget.badgeText),
                        size: widget.badgeText.length > 3 ? 12 : 15,
                        variant: TextVariant.bold,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnymeXSliderM3(
            value: widget.value.clamp(widget.min, widget.max),
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            onChangeStart: (_) => setState(() => _isDragging = true),
            onChangeEnd: (_) => setState(() => _isDragging = false),
            onChanged: widget.onChanged,
          ),
        ],
      ),
    );
  }
}
