import 'package:anymex/services/player/mini_player_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Floating, draggable YouTube-style mini-player overlay rendered inside the
/// desktop root Stack while a video player route is minimized.
class MiniPlayerOverlay extends StatefulWidget {
  const MiniPlayerOverlay({super.key});

  @override
  State<MiniPlayerOverlay> createState() => _MiniPlayerOverlayState();
}

class _MiniPlayerOverlayState extends State<MiniPlayerOverlay> {
  bool _hovered = false;

  static const double _compactWidth = 348.0;
  static const double _largeWidth = 496.0;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<MiniPlayerService>()) {
      return const SizedBox.shrink();
    }
    final service = Get.find<MiniPlayerService>();

    return Obx(() {
      final controller = service.activeController.value;
      if (!service.isMinimized.value ||
          controller == null ||
          controller.isClosed) {
        return const SizedBox.shrink();
      }

      final viewport = MediaQuery.sizeOf(context);
      final width = service.isLargeSize.value ? _largeWidth : _compactWidth;
      final height = width * 9.0 / 16.0;
      final cardSize = Size(width, height);

      final defaultLeft = (viewport.width - width - 18.0).clamp(12.0, viewport.width);
      final defaultTop = (viewport.height - height - 18.0).clamp(52.0, viewport.height);
      final pos = service.customOffset.value;
      final left = pos != null
          ? pos.dx.clamp(12.0, (viewport.width - width - 12.0).clamp(12.0, double.infinity))
          : defaultLeft;
      final top = pos != null
          ? pos.dy.clamp(52.0, (viewport.height - height - 12.0).clamp(52.0, double.infinity))
          : defaultTop;

      final primary = Theme.of(context).colorScheme.primary;
      final isPlaying = controller.isPlaying.value;
      final durationMs = controller.episodeDuration.value.inMilliseconds;
      final positionMs = controller.currentPosition.value.inMilliseconds;
      final progress = durationMs > 0
          ? (positionMs / durationMs).clamp(0.0, 1.0)
          : 0.0;
      final epNum = controller.currentEpisode.value.number;
      final seriesTitle = (controller.anilistData.title == '?'
              ? controller.folderName
              : controller.anilistData.title) ??
          controller.itemName ??
          'Playing';
      final showOverlayControls = _hovered || !isPlaying;

      return Positioned(
        left: left,
        top: top,
        width: width,
        height: height,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: service.restore,
            onPanUpdate: (details) =>
                service.updateOffset(details.delta, viewport, cardSize),
            child: Material(
              elevation: 18,
              color: Colors.black,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: _hovered ? 0.28 : 0.14),
                    width: 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: Obx(
                        () => KeyedSubtree(
                          key: ValueKey('mini_${controller.playerReloadVersion.value}'),
                          child: controller.videoWidget,
                        ),
                      ),
                    ),
                    // Subtle hover/paused controls scrim
                    AnimatedOpacity(
                      opacity: showOverlayControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 160),
                      child: IgnorePointer(
                        ignoring: !showOverlayControls,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.72),
                                Colors.black.withValues(alpha: 0.25),
                                Colors.black.withValues(alpha: 0.78),
                              ],
                            ),
                          ),
                          child: Stack(
                            children: [
                              // Top bar: title + resize + expand + close
                              Positioned(
                                top: 6,
                                left: 8,
                                right: 6,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        epNum.isNotEmpty && epNum != 'Offline'
                                            ? '$seriesTitle • EP $epNum'
                                            : seriesTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    _MiniIconBtn(
                                      icon: service.isLargeSize.value
                                          ? Icons.close_fullscreen_rounded
                                          : Icons.aspect_ratio_rounded,
                                      tooltip: service.isLargeSize.value
                                          ? 'Compact size'
                                          : 'Larger size',
                                      onPressed: service.toggleSize,
                                    ),
                                    _MiniIconBtn(
                                      icon: Icons.open_in_full_rounded,
                                      tooltip: 'Return to player',
                                      onPressed: service.restore,
                                    ),
                                    _MiniIconBtn(
                                      icon: Icons.close_rounded,
                                      tooltip: 'Close mini-player',
                                      onPressed: service.close,
                                    ),
                                  ],
                                ),
                              ),
                              // Center playback controls
                              Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _MiniIconBtn(
                                      icon: Icons.replay_10_rounded,
                                      tooltip: 'Back 10s',
                                      size: 22,
                                      onPressed: () => controller.megaSeek(-10),
                                    ),
                                    const SizedBox(width: 12),
                                    Material(
                                      color: Colors.black.withValues(alpha: 0.65),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: controller.togglePlayPause,
                                        child: Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Icon(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    _MiniIconBtn(
                                      icon: Icons.forward_10_rounded,
                                      tooltip: 'Forward 10s',
                                      size: 22,
                                      onPressed: () => controller.megaSeek(10),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Thin always-visible progress bar along the bottom edge
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SizedBox(
                        height: 3.5,
                        child: LinearProgressIndicator(
                          value: progress,
                          backgroundColor: Colors.white.withValues(alpha: 0.22),
                          valueColor: AlwaysStoppedAnimation<Color>(primary),
                        ),
                      ),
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
}

class _MiniIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;

  const _MiniIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tooltip,
      button: true,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(icon, color: Colors.white, size: size),
          ),
        ),
      ),
    );
  }
}
