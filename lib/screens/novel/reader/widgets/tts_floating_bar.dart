import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NovelTtsFloatingBar extends StatelessWidget {
  final NovelReaderController controller;

  const NovelTtsFloatingBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 20;

    return Obx(() {
      final isVisible =
          controller.ttsEnabled.value || controller.ttsPlaying.value;
      final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
      final leftInset =
          isDesktop && controller.showChapters.value ? paneWidth + 24.0 : 0.0;
      final rightInset =
          isDesktop && controller.showSettings.value ? paneWidth + 24.0 : 0.0;

      return AnimatedPositioned(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        bottom: isVisible ? bottomInset : -110,
        left: leftInset,
        right: rightInset,
        child: IgnorePointer(
          ignoring: !isVisible,
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: isVisible ? 1.0 : 0.0,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(
                    color: context.colors.outlineVariant.opaque(0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _pillButton(
                      context,
                      width: 44,
                      height: 52,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(26),
                        bottomLeft: Radius.circular(26),
                        topRight: Radius.circular(8),
                        bottomRight: Radius.circular(8),
                      ),
                      backgroundColor: context.colors.surfaceContainerHigh,
                      foregroundColor: context.colors.onSurface,
                      icon: Icons.skip_previous_rounded,
                      onTap: controller.ttsPrevious,
                    ),
                    const SizedBox(width: 3),
                    _pillButton(
                      context,
                      width: 44,
                      height: 52,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: context.colors.surfaceContainerHigh,
                      foregroundColor: context.colors.onSurface,
                      icon: Icons.remove_rounded,
                      onTap: () => controller.setTtsSpeed(
                        (controller.ttsSpeed.value - 0.1).clamp(0.1, 1.0),
                      ),
                    ),
                    const SizedBox(width: 3),
                    _pillButton(
                      context,
                      width: 52,
                      height: 52,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: controller.ttsPlaying.value
                          ? context.colors.primaryContainer
                          : context.colors.surfaceContainerHigh,
                      foregroundColor: controller.ttsPlaying.value
                          ? context.colors.onPrimaryContainer
                          : context.colors.onSurface,
                      icon: controller.ttsPlaying.value
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      onTap: controller.toggleTtsPlayback,
                    ),
                    const SizedBox(width: 3),
                    _pillButton(
                      context,
                      width: 44,
                      height: 52,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: context.colors.surfaceContainerHigh,
                      foregroundColor: context.colors.onSurface,
                      icon: Icons.add_rounded,
                      onTap: () => controller.setTtsSpeed(
                        (controller.ttsSpeed.value + 0.1).clamp(0.1, 1.0),
                      ),
                    ),
                    const SizedBox(width: 3),
                    _pillButton(
                      context,
                      width: 44,
                      height: 52,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(8),
                        bottomLeft: Radius.circular(8),
                        topRight: Radius.circular(26),
                        bottomRight: Radius.circular(26),
                      ),
                      backgroundColor: context.colors.surfaceContainerHigh,
                      foregroundColor: context.colors.onSurface,
                      icon: Icons.skip_next_rounded,
                      onTap: controller.ttsNext,
                    ),
                    const SizedBox(width: 8),
                    _pillButton(
                      context,
                      width: 64,
                      height: 52,
                      borderRadius: BorderRadius.circular(18),
                      backgroundColor: context.colors.primary,
                      foregroundColor: context.colors.onPrimary,
                      icon: Icons.stop_rounded,
                      tooltip: context.l10n.cancel,
                      onTap: () => controller.setTtsEnabled(false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _pillButton(
    BuildContext context, {
    required double width,
    required double height,
    required BorderRadius borderRadius,
    required Color backgroundColor,
    required Color foregroundColor,
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final btn = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: borderRadius,
          ),
          child: Icon(icon, size: 22, color: foregroundColor),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip, child: btn) : btn;
  }
}
