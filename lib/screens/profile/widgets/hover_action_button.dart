import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';

class HoverActionButton extends StatefulWidget {
  final Widget? child;
  final IconData? icon;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const HoverActionButton({
    super.key,
    this.child,
    this.icon,
    this.onTap,
    this.padding = const EdgeInsets.all(10),
  });

  @override
  State<HoverActionButton> createState() => _HoverActionButtonState();
}

class _HoverActionButtonState extends State<HoverActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnymexOnTap(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: _isHovered
                ? context.colors.primaryContainer.opaque(0.4, iReallyMeanIt: true)
                : Colors.black.opaque(0.4, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(10.multiplyRadius()),
            border: _isHovered
                ? Border.all(
                    color: context.colors.primary.opaque(0.5, iReallyMeanIt: true),
                  )
                : null,
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: context.colors.primary.opaque(0.3, iReallyMeanIt: true),
                      blurRadius: 10.multiplyBlur(),
                      spreadRadius: 1.multiplyGlow(),
                    )
                  ]
                : [],
          ),
          child: widget.child ??
              Icon(
                widget.icon,
                size: 18,
                color: _isHovered ? context.colors.primary : Colors.white,
              ),
        ),
      ),
    );
  }
}
