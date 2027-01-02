import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';

class ShaderOsd extends StatelessWidget {
  final PlayerController controller;
  const ShaderOsd({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!controller.showShaderOsd.value) return const SizedBox.shrink();
      final shaderName = controller.activeShaderName.value;
      final isCleared = shaderName.isEmpty || shaderName == "Default";
      return Positioned(
        right: 24,
        top: 80,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: controller.showShaderOsd.value ? 1.0 : 0.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.opaque(0.75, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCleared
                    ? Colors.white24
                    : context.colors.primary.opaque(0.5, iReallyMeanIt: true),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.opaque(0.3, iReallyMeanIt: true),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCleared ? Icons.blur_off_rounded : Icons.photo_filter_rounded,
                  color: isCleared
                      ? Colors.white70
                      : context.colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                AnymeXText(
                  isCleared ? context.l10n.shadersDisabled : shaderName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
