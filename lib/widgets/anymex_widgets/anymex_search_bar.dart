import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:get/get.dart';

class AnymeXSearchBar extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool autoFocus;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final List<Widget>? trailing;
  final double height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? contentPadding;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;

  const AnymeXSearchBar({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.onSubmitted,
    this.onChanged,
    this.onClear,
    this.onTap,
    this.readOnly = false,
    this.autoFocus = false,
    this.prefixIcon,
    this.suffixIcon,
    this.trailing,
    this.height = 44,
    this.padding,
    this.contentPadding,
    this.borderRadius = 22,
    this.backgroundColor,
    this.borderColor,
  });

  @override
  State<AnymeXSearchBar> createState() => _AnymeXSearchBarState();
}

class _AnymeXSearchBarState extends State<AnymeXSearchBar> {
  late TextEditingController _effectiveController;

  @override
  void initState() {
    super.initState();
    _effectiveController = widget.controller ?? TextEditingController();
  }

  @override
  void didUpdateWidget(AnymeXSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (oldWidget.controller == null) {
        _effectiveController.dispose();
      }
      _effectiveController = widget.controller ?? TextEditingController();
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _effectiveController.dispose();
    }
    super.dispose();
  }

  String? _resolveFontFamily() {
    final customFamily = Get.isRegistered<ThemeController>()
        ? Get.find<ThemeController>().appFontFamily
        : (Get.isRegistered<Settings>() ? settingsController.appFontFamily : '');
    if (customFamily.isEmpty) return 'Linotte';
    return customFamily == 'System' ? null : customFamily;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fontFamily = _resolveFontFamily();

    return Padding(
      padding: widget.padding ?? EdgeInsets.zero,
      child: SizedBox(
        height: widget.height,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _effectiveController,
          builder: (context, value, child) {
            final isNotEmpty = value.text.isNotEmpty;

            Widget? suffix;
            if (widget.suffixIcon != null) {
              suffix = widget.suffixIcon;
            } else if (isNotEmpty) {
              suffix = IconButton(
                onPressed: () {
                  _effectiveController.clear();
                  widget.onChanged?.call('');
                  widget.onClear?.call();
                },
                icon: Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              );
            }

            final hasTrailing = widget.trailing != null && widget.trailing!.isNotEmpty;

            Widget? effectiveSuffix;
            if (hasTrailing) {
              effectiveSuffix = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (suffix != null) suffix,
                  ...widget.trailing!,
                ],
              );
            } else {
              effectiveSuffix = suffix;
            }

            return TextField(
              controller: _effectiveController,
              focusNode: widget.focusNode,
              readOnly: widget.readOnly,
              onTap: widget.onTap,
              autofocus: widget.autoFocus,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              style: TextStyle(
                fontSize: 14,
                fontFamily: fontFamily,
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: widget.backgroundColor ??
                    colors.surfaceContainerHighest.opaque(0.35, iReallyMeanIt: true),
                hintText: widget.hintText ?? context.l10n.searchEllipsis,
                hintStyle: TextStyle(
                  fontSize: 13,
                  fontFamily: fontFamily,
                  color: colors.onSurface.opaque(0.45, iReallyMeanIt: true),
                ),
                prefixIcon: widget.prefixIcon ??
                    Icon(
                      IconlyLight.search,
                      size: 18,
                      color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                    ),
                suffixIcon: effectiveSuffix,
                contentPadding: widget.contentPadding ??
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  borderSide: BorderSide(
                    color: widget.borderColor ??
                        colors.onSurface.opaque(0.08, iReallyMeanIt: true),
                    width: 0.5,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  borderSide: BorderSide(
                    color: colors.primary.opaque(0.4, iReallyMeanIt: true),
                    width: 1.2,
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
