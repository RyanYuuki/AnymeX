import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

class AnymeXGridItem<T> {
  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onLongPress;
  final Widget Function(BuildContext context, bool selected)? childBuilder;

  const AnymeXGridItem({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.onLongPress,
    this.childBuilder,
  });
}

class AnymeXSelectableGrid<T> extends StatelessWidget {
  final List<AnymeXGridItem<T>> items;
  final T? selectedValue;
  final ValueChanged<T> onSelected;
  final int? columns;
  final double spacing;
  final double runSpacing;
  final double itemHeight;
  final double unselectedRadius;
  final double selectedRadius;
  final EdgeInsetsGeometry? itemPadding;
  final AlignmentGeometry contentAlignment;

  const AnymeXSelectableGrid({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onSelected,
    this.columns,
    this.spacing = 6,
    this.runSpacing = 6,
    this.itemHeight = 46,
    this.unselectedRadius = 14,
    this.selectedRadius = 999,
    this.itemPadding,
    this.contentAlignment = Alignment.center,
  });

  static const Curve _morphCurve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final cols = columns ?? (items.length <= 2 ? items.length : 3);
    final rows = <Widget>[];

    for (var i = 0; i < items.length; i += cols) {
      final slice = items.sublist(i, (i + cols).clamp(0, items.length));
      if (i > 0) rows.add(SizedBox(height: runSpacing));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < slice.length; j++) ...[
              if (j > 0) SizedBox(width: spacing),
              Expanded(
                child: _buildCell(context, slice[j]),
              ),
            ],
            for (var k = slice.length; k < cols; k++) ...[
              SizedBox(width: spacing),
              const Expanded(child: SizedBox.shrink()),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  Widget _buildCell(BuildContext context, AnymeXGridItem<T> item) {
    final colors = context.colors;
    final selected = selectedValue != null && item.value == selectedValue;
    bool isPressed = false;

    return StatefulBuilder(
      builder: (context, setCellState) {
        final targetRadius = isPressed
            ? BorderRadius.circular(selected ? 18 : 10)
            : BorderRadius.circular(
                selected ? selectedRadius : unselectedRadius);
        final duration = Duration(milliseconds: isPressed ? 90 : 220);
        const curve = _morphCurve;
        final fgColor = selected ? colors.onPrimary : colors.onSurface;
        final subColor = selected
            ? colors.onPrimary.opaque(0.8, iReallyMeanIt: true)
            : colors.onSurfaceVariant;

        return GestureDetector(
          onTapDown: (_) => setCellState(() => isPressed = true),
          onTapUp: (_) => setCellState(() => isPressed = false),
          onTapCancel: () => setCellState(() => isPressed = false),
          onLongPress: item.onLongPress,
          onTap: () {
            if (!selected) {
              onSelected(item.value);
            }
          },
          child: AnimatedScale(
            scale: isPressed ? 0.94 : 1.0,
            duration: duration,
            curve: curve,
            child: AnimatedContainer(
              duration: duration,
              curve: curve,
              height: itemHeight,
              padding: itemPadding ??
                  EdgeInsets.symmetric(
                    horizontal: item.subtitle != null ? 16 : 8,
                  ),
              alignment: contentAlignment,
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary
                    : colors.surfaceContainerHighest
                        .opaque(0.5, iReallyMeanIt: true),
                borderRadius: targetRadius,
              ),
              child: item.childBuilder != null
                  ? item.childBuilder!(context, selected)
                  : item.subtitle != null
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(
                              item.label,
                              size: 14.5,
                              variant: selected
                                  ? TextVariant.bold
                                  : TextVariant.semiBold,
                              color: fgColor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            AnymeXText(
                              item.subtitle!,
                              size: 12,
                              color: subColor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (item.icon != null) ...[
                              Icon(item.icon, size: 16, color: fgColor),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: AnymeXText(
                                item.label,
                                size: 13.5,
                                variant: selected
                                    ? TextVariant.bold
                                    : TextVariant.semiBold,
                                color: fgColor,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
            ),
          ),
        );
      },
    );
  }
}
