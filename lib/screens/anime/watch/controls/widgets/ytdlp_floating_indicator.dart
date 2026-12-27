import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/services/player/mini_player_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Persistent floating AnymeX Downloader pill pinned to the bottom-right
/// corner on Windows so live download percentage is visible on every screen.
class YtDlpFloatingIndicator extends StatelessWidget {
  const YtDlpFloatingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<YtDlpDownloaderService>()) {
      return const SizedBox.shrink();
    }
    final service = Get.find<YtDlpDownloaderService>();

    return ValueListenableBuilder<bool>(
      valueListenable: AnymeXTitleBar.isFullScreen,
      builder: (context, isFullScreen, _) {
        if (isFullScreen) return const SizedBox.shrink();

        return Obx(() {
          if (service.tasks.isEmpty) return const SizedBox.shrink();

          final activeTasks = service.tasks
              .where((t) => t.status.value == YtDlpTaskStatus.downloading)
              .toList();
          final failedCount = service.tasks
              .where((t) => t.status.value == YtDlpTaskStatus.failed)
              .length;
          final completedCount = service.tasks
              .where((t) => t.status.value == YtDlpTaskStatus.completed)
              .length;

          final isActive = activeTasks.isNotEmpty;
          final avgPct = isActive
              ? activeTasks
                      .map((t) => t.progress.value)
                      .reduce((a, b) => a + b) /
                  activeTasks.length
              : 100.0;
          final speed = isActive ? activeTasks.first.speed.value : '';

          final primary = Theme.of(context).colorScheme.primary;
          final accent = isActive
              ? primary
              : (failedCount > 0 ? Colors.redAccent : Colors.greenAccent);

          final label = isActive
              ? [
                  '${avgPct.toStringAsFixed(1)}%',
                  if (activeTasks.length > 1) '${activeTasks.length} active',
                  if (speed.isNotEmpty) speed,
                ].join(' • ')
              : (failedCount > 0
                  ? '$failedCount failed'
                  : '$completedCount downloaded');

          final miniService = Get.isRegistered<MiniPlayerService>()
              ? Get.find<MiniPlayerService>()
              : null;
          final miniPlayerOpen = miniService?.isMinimized.value ?? false;
          final miniHeight =
              (miniService?.isLargeSize.value ?? false) ? 279.0 : 196.0;
          final bottomOffset = miniPlayerOpen ? miniHeight + 28.0 : 18.0;

          return Positioned(
            right: 18,
            bottom: bottomOffset,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  navigate(() => const DownloadScreen(initialTab: 1));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xEC16171F),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isActive)
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CircularProgressIndicator(
                                value: avgPct > 0 ? avgPct / 100.0 : null,
                                strokeWidth: 2.5,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.14),
                                color: accent,
                              ),
                              Icon(
                                Icons.download_rounded,
                                size: 13,
                                color: accent,
                              ),
                            ],
                          ),
                        )
                      else
                        Icon(
                          failedCount > 0
                              ? Icons.error_outline_rounded
                              : Icons.download_done_rounded,
                          size: 20,
                          color: accent,
                        ),
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (!isActive) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: service.clearFinished,
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
  }
}
