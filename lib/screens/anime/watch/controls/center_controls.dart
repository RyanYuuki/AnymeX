import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/control_button.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class CenterControls extends StatelessWidget {
  final bool useCloverStyle;

  const CenterControls({
    super.key,
    this.useCloverStyle = false,
  });

  Widget _buildPlayPauseButton(
    ThemeData theme,
    PlayerController controller, {
    required double containerSize,
    required double iconSize,
    Color? fallbackColor,
  }) {
    final icon = Icon(
      controller.isPlaying.value
          ? Icons.pause_rounded
          : Icons.play_arrow_rounded,
      key: ValueKey(controller.isPlaying.value),
      size: iconSize,
      color: useCloverStyle ? theme.colorScheme.onPrimaryContainer : fallbackColor,
    );
    if (!useCloverStyle) return icon;
    return M3EShapeContainer(
      key: ValueKey('clover_${controller.isPlaying.value}'),
      kind: getAppAccentShapeKind(),
      width: containerSize,
      height: containerSize,
      color: theme.colorScheme.primaryContainer
          .opaque(0.92, iReallyMeanIt: true),
      child: Center(child: icon),
    );
  }

  bool _isFollowMode() {
    try {
      final watchium = Get.find<WatchiumService>();
      return watchium.inRoom.value && watchium.followHost.value && !watchium.isHost.value;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<PlayerController>();
    final isDesktop = !Platform.isAndroid && !Platform.isIOS;
    final theme = Theme.of(context);

    return Obx(() {
      if (controller.isLocked.value) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        ignoring: !controller.showControls.value,
        child: Align(
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: controller.showControls.value ? 1.0 : 0.8,
            duration: controller.overlayAnimationDuration(400),
            curve: Curves.easeOutBack,
            child: AnimatedOpacity(
              opacity: controller.showControls.value ? 1.0 : 0.0,
              duration: controller.overlayAnimationDuration(300),
              curve: Curves.easeOut,
              child: isDesktop
                  ? _buildDesktopLayout(theme)
                  : _buildMobileLayout(theme),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildMobileLayout(ThemeData theme) {
    final controller = Get.find<PlayerController>();

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ControlButton(
          icon: Icons.skip_previous_rounded,
          onPressed: () => controller.navigator(false),
          tooltip: Get.context!.l10n.previousEpisode,
        ),
        const SizedBox(width: 32),
        Obx(() {
          final isFollow = _isFollowMode();
          return IgnorePointer(
            ignoring: isFollow,
            child: GestureDetector(
              onTap: controller.togglePlayPause,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: 80,
                height: 80,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 100),
                  transitionBuilder: (child, animation) {
                    return ScaleTransition(
                      scale: animation,
                      child: child,
                    );
                  },
                  child: controller.isBuffering.value
                      ? const ExpressiveLoadingIndicator()
                      : _buildPlayPauseButton(
                          theme,
                          controller,
                          containerSize: 68,
                          iconSize: 38,
                        ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(width: 32),
        ControlButton(
          icon: Icons.skip_next_rounded,
          onPressed: () => controller.navigator(true),
          tooltip: Get.context!.l10n.nextEpisode,
        ),
      ],
    );
  }

  Widget _buildDesktopLayout(ThemeData theme) {
    final controller = Get.find<PlayerController>();

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Opacity(
          opacity: controller.canGoBackward.value ? 1 : 0.5,
          child: ControlButton(
            icon: Icons.skip_previous_rounded,
            onPressed: () => controller.navigator(false),
            tooltip: Get.context!.l10n.previousEpisode,
          ),
        ),
        const SizedBox(width: 28),
        ControlButton(
          icon: Icons.replay_30_rounded,
          onPressed: _isFollowMode()
              ? null
              : () {
                  final currentPos = controller.currentPosition.value;
                  final newPos = currentPos - const Duration(seconds: 30);
                  controller.seekTo(newPos.isNegative ? Duration.zero : newPos);
                },
          tooltip: Get.context!.l10n.replay30s,
        ),
        const SizedBox(width: 32),
        Obx(() {
          final isFollow = _isFollowMode();
          return IgnorePointer(
            ignoring: isFollow,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: controller.togglePlayPause,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 100),
                    transitionBuilder: (child, animation) {
                      return ScaleTransition(
                        scale: animation,
                        child: child,
                      );
                    },
                    child: controller.isBuffering.value
                        ? const ExpressiveLoadingIndicator()
                        : _buildPlayPauseButton(
                            theme,
                            controller,
                            containerSize: 76,
                            iconSize: 40,
                            fallbackColor: Colors.white,
                          ),
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(width: 32),
        ControlButton(
          icon: Icons.forward_30_rounded,
          onPressed: _isFollowMode()
              ? null
              : () {
                  final currentPos = controller.currentPosition.value;
                  final duration = controller.episodeDuration.value;
                  final newPos = currentPos + const Duration(seconds: 30);
                  controller.seekTo(newPos > duration ? duration : newPos);
                },
          tooltip: Get.context!.l10n.forward30s,
        ),
        const SizedBox(width: 28),
        Opacity(
          opacity: controller.canGoForward.value ? 1 : 0.5,
          child: ControlButton(
            icon: Icons.skip_next_rounded,
            onPressed: () => controller.navigator(true),
            tooltip: Get.context!.l10n.nextEpisode,
          ),
        ),
      ],
    );
  }
}
