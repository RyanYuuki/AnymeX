import 'dart:ui';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

enum AutoScrollTheme { material, ios }

class ReaderAutoScrollMenu extends StatelessWidget {
  final AutoScrollTheme theme;
  const ReaderAutoScrollMenu({super.key, this.theme = AutoScrollTheme.ios});

  static const double _minAutoScrollSpeed = 1.0;
  static const double _maxAutoScrollSpeed = 10.0;
  static const double _speedStep = 0.5;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ReaderController>();
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 20;
    final isMaterial = theme == AutoScrollTheme.material;

    return Obx(() {
      final isVisible = controller.showAutoScrollControls.value ||
          controller.autoScrollEnabled.value;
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(40),
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: isMaterial ? 0 : 18,
                    sigmaY: isMaterial ? 0 : 18,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isMaterial
                          ? context.colors.surfaceContainer
                          : context.colors.surfaceContainer.opaque(0.55),
                      borderRadius: BorderRadius.circular(40),
                      border: Border.all(
                        color: isMaterial
                            ? context.colors.outlineVariant.opaque(0.5)
                            : context.colors.onSurface.opaque(0.16),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _pillButton(
                          context: context,
                          width: 52,
                          height: 52,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(26),
                            bottomLeft: Radius.circular(26),
                            topRight: Radius.circular(8),
                            bottomRight: Radius.circular(8),
                          ),
                          backgroundColor: isMaterial
                              ? context.colors.surfaceContainerHigh
                              : context.colors.surface.opaque(0.5),
                          foregroundColor: context.colors.onSurface,
                          icon: isMaterial
                              ? Icons.remove_rounded
                              : CupertinoIcons.minus,
                          iconSize: isMaterial ? 22 : 18,
                          tooltip: context.l10n.decreaseAutoScrollSpeed,
                          onPressed: () =>
                              _changeSpeed(controller, _speedStep),
                        ),
                        const SizedBox(width: 3),
                        _pillButton(
                          context: context,
                          width: 56,
                          height: 52,
                          borderRadius: BorderRadius.circular(isMaterial ? 8 : 16),
                          backgroundColor: controller.autoScrollEnabled.value
                              ? context.colors.primaryContainer
                              : (isMaterial
                                  ? context.colors.surfaceContainerHigh
                                  : context.colors.surface.opaque(0.5)),
                          foregroundColor: controller.autoScrollEnabled.value
                              ? context.colors.onPrimaryContainer
                              : context.colors.onSurface,
                          icon: controller.autoScrollEnabled.value
                              ? (isMaterial
                                  ? Icons.pause_rounded
                                  : CupertinoIcons.pause_fill)
                              : (isMaterial
                                  ? Icons.play_arrow_rounded
                                  : CupertinoIcons.play_fill),
                          iconSize: isMaterial ? 22 : 18,
                          tooltip: controller.autoScrollEnabled.value
                              ? context.l10n.pauseAutoScroll
                              : context.l10n.startAutoScroll,
                          onPressed: controller.toggleAutoScroll,
                        ),
                        const SizedBox(width: 3),
                        _pillButton(
                          context: context,
                          width: 52,
                          height: 52,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(8),
                            bottomLeft: Radius.circular(8),
                            topRight: Radius.circular(26),
                            bottomRight: Radius.circular(26),
                          ),
                          backgroundColor: isMaterial
                              ? context.colors.surfaceContainerHigh
                              : context.colors.surface.opaque(0.5),
                          foregroundColor: context.colors.onSurface,
                          icon: isMaterial
                              ? Icons.add_rounded
                              : CupertinoIcons.plus,
                          iconSize: isMaterial ? 22 : 18,
                          tooltip: context.l10n.increaseAutoScrollSpeed,
                          onPressed: () =>
                              _changeSpeed(controller, -_speedStep),
                        ),
                        const SizedBox(width: 8),
                        _pillButton(
                          context: context,
                          width: 72,
                          height: 52,
                          borderRadius:
                              BorderRadius.circular(isMaterial ? 18 : 26),
                          backgroundColor: context.colors.primary,
                          foregroundColor: context.colors.onPrimary,
                          icon: isMaterial
                              ? Icons.stop_rounded
                              : CupertinoIcons.stop_fill,
                          iconSize: isMaterial ? 22 : 18,
                          tooltip: context.l10n.cancel,
                          onPressed: controller.stopAutoScrollMode,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  void _changeSpeed(ReaderController controller, double delta) {
    final next = (controller.autoScrollSpeed.value + delta)
        .clamp(_minAutoScrollSpeed, _maxAutoScrollSpeed)
        .toDouble();
    controller.setAutoScrollSpeed(next);
  }

  Widget _pillButton({
    required BuildContext context,
    required double width,
    required double height,
    required BorderRadius borderRadius,
    required Color backgroundColor,
    required Color foregroundColor,
    required IconData icon,
    required double iconSize,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: borderRadius,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: borderRadius,
            ),
            child: Icon(icon, size: iconSize, color: foregroundColor),
          ),
        ),
      ),
    );
  }
}
