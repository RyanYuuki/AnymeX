import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class AnymeXChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Function(bool e) onSelected;
  final bool showCheck;
  final Widget? avatar;

  const AnymeXChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onSelected,
    this.showCheck = true,
    this.avatar,
  });

  BoxShadow glowingShadow(BuildContext context) {
    final controller = Get.find<Settings>();
    if (controller.glowMultiplier == 0.0) {
      return BoxShadow(color: context.colors.surface.opaque(0, iReallyMeanIt: true));
    } else {
      return BoxShadow(
        color: context.colors.primary.opaque(
            Theme.of(context).brightness == Brightness.dark ? 0.1 : 0.2,
            iReallyMeanIt: true),
        blurRadius: 20.0.multiplyBlur(),
        spreadRadius: -1.0.multiplyGlow(),
        offset: const Offset(0, 0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXBorder(
      radius: 20,
      specularColor: isSelected
          ? context.colors.onPrimary.opaque(0.45, iReallyMeanIt: true)
          : null,
      child: Container(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [glowingShadow(context)]),
        child: FilterChip(
          selected: isSelected,
          onSelected: onSelected,
          avatar: avatar,
          label: AnymeXText(label),
          labelStyle: TextStyle(
            color: isSelected
                ? context.colors.onPrimary
                : context.colors.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
          checkmarkColor: isSelected
              ? context.colors.onPrimary
              : context.colors.onSurfaceVariant,
          backgroundColor: context.colors.secondaryContainer,
          selectedColor: context.colors.primary,
          side: BorderSide.none,
          showCheckmark: showCheck,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}

class AnymeXIconChip extends StatelessWidget {
  final Widget icon;
  final bool isSelected;
  final Function(bool e) onSelected;
  final bool showCheck;

  const AnymeXIconChip(
      {super.key,
      required this.icon,
      required this.isSelected,
      required this.onSelected,
      this.showCheck = true});

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      selected: isSelected,
      onSelected: onSelected,
      showCheckmark: showCheck,
      label: icon,
      checkmarkColor: isSelected
          ? context.colors.onPrimary
          : context.colors.onSurfaceVariant,
      labelStyle: TextStyle(
        color: isSelected
            ? context.colors.onPrimary
            : context.colors.onSurfaceVariant,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
      backgroundColor: context.colors.secondaryContainer,
      selectedColor: context.colors.primary,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
}
