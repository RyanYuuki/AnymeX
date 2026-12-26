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
  final double labelSize;
  final bool wrap;
  final bool scrollable;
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
    this.labelSize = 13.5,
    this.wrap = false,
    this.scrollable = false,
    this.itemPadding,
    this.contentAlignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    if (wrap) {
      return Wrap(
        spacing: spacing,
        runSpacing: runSpacing,
        children: [
          for (final item in items) _buildItem(item, intrinsic: true),
        ],
      );
    }
    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              _buildItem(items[i], intrinsic: true),
            ],
          ],
        ),
      );
    }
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
                child: _buildItem(slice[j]),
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

  Widget _buildItem(AnymeXGridItem<T> item, {bool intrinsic = false}) {
    final selected = selectedValue != null && item.value == selectedValue;
    return _SelectableGridCell<T>(
      key: ValueKey<T>(item.value),
      item: item,
      selected: selected,
      intrinsic: intrinsic,
      itemHeight: itemHeight,
      unselectedRadius: unselectedRadius,
      selectedRadius: selectedRadius,
      labelSize: labelSize,
      itemPadding: itemPadding,
      contentAlignment: contentAlignment,
      onSelected: onSelected,
    );
  }
}

class _SelectableGridCell<T> extends StatefulWidget {
  final AnymeXGridItem<T> item;
  final bool selected;
  final bool intrinsic;
  final double itemHeight;
  final double unselectedRadius;
  final double selectedRadius;
  final double labelSize;
  final EdgeInsetsGeometry? itemPadding;
  final AlignmentGeometry contentAlignment;
  final ValueChanged<T> onSelected;

  const _SelectableGridCell({
    super.key,
    required this.item,
    required this.selected,
    required this.intrinsic,
    required this.itemHeight,
    required this.unselectedRadius,
    required this.selectedRadius,
    required this.labelSize,
    required this.itemPadding,
    required this.contentAlignment,
    required this.onSelected,
  });

  @override
  State<_SelectableGridCell<T>> createState() => _SelectableGridCellState<T>();
}

class _SelectableGridCellState<T> extends State<_SelectableGridCell<T>> {
  static const Curve _springCurve = Cubic(0.34, 1.56, 0.64, 1.0);
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = widget.selected;
    final maxRadius = widget.itemHeight / 2;
    final pillRadius = widget.selectedRadius.clamp(0.0, maxRadius);
    final baseRadius = widget.unselectedRadius.clamp(0.0, maxRadius);
    final activeRadius =
        BorderRadius.circular(selected ? pillRadius : baseRadius);
    final pressedRadius = (selected ? 18.0 : 8.0).clamp(0.0, maxRadius);
    final targetRadius =
        _isPressed ? BorderRadius.circular(pressedRadius) : activeRadius;
    final duration = Duration(milliseconds: _isPressed ? 110 : 420);
    final curve = _isPressed ? Curves.easeOutCubic : _springCurve;
    final fgColor = selected ? colors.onPrimary : colors.onSurface;
    final subColor = selected
        ? colors.onPrimary.opaque(0.8, iReallyMeanIt: true)
        : colors.onSurfaceVariant;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onLongPress: widget.item.onLongPress,
      onTap: () {
        if (!selected) {
          widget.onSelected(widget.item.value);
        }
      },
      child: AnimatedScale(
        scale: _isPressed ? 0.94 : 1.0,
        duration: duration,
        curve: curve,
        child: AnimatedContainer(
          duration: duration,
          curve: curve,
          height: widget.itemHeight,
          padding: widget.itemPadding ??
              EdgeInsets.symmetric(
                horizontal: widget.item.subtitle != null ? 16 : 8,
              ),
          alignment: widget.intrinsic ? null : widget.contentAlignment,
          decoration: BoxDecoration(
            color: selected
                ? colors.primary
                : colors.surfaceContainerHighest
                    .opaque(0.5, iReallyMeanIt: true),
            borderRadius: targetRadius,
          ),
          child: Center(
            widthFactor: widget.intrinsic ? 1.0 : null,
            child: widget.item.childBuilder != null
                ? widget.item.childBuilder!(context, selected)
                : widget.item.subtitle != null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            widget.item.label,
                            size: widget.labelSize + 1,
                            variant: selected
                                ? TextVariant.bold
                                : TextVariant.semiBold,
                            color: fgColor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          AnymeXText(
                            widget.item.subtitle!,
                            size: (widget.labelSize - 1.5).clamp(10.0, 14.0),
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
                          if (widget.item.icon != null) ...[
                            Icon(widget.item.icon, size: 16, color: fgColor),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: AnymeXText(
                              widget.item.label,
                              size: widget.labelSize,
                              variant: selected
                                  ? TextVariant.bold
                                  : TextVariant.semiBold,
                              color: fgColor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}
