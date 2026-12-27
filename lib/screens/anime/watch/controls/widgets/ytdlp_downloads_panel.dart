import 'dart:io';

import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

/// Compact dialog/panel listing active and recent AnymeX Downloader tasks
/// with live percentage, speed, cancel, "Open Folder", and "Open Page" controls.
class YtDlpDownloadsPanel extends StatelessWidget {
  const YtDlpDownloadsPanel({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const YtDlpDownloadsPanel(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = YtDlpDownloaderService.to;
    final primary = context.theme.colorScheme.primary;

    return Dialog(
      backgroundColor: const Color(0xF014151B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 420),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.downloading_rounded, color: primary, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'AnymeX Downloader',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      navigate(() => const DownloadScreen(initialTab: 1));
                    },
                    child: Text(
                      'Open Page',
                      style: TextStyle(
                        color: primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: service.clearFinished,
                    child: Text(
                      'Clear Done',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white70, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: Obx(() {
                  if (service.tasks.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No downloads in AnymeX Downloader yet.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: service.tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final task = service.tasks[index];
                      return Obx(() {
                        final st = task.status.value;
                        final pct = task.progress.value;
                        final spd = task.speed.value;
                        final eta = task.eta.value;
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${task.title} (EP ${task.episodeNumber})',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (st == YtDlpTaskStatus.downloading)
                                    IconButton(
                                      onPressed: () =>
                                          service.cancelTask(task.id),
                                      icon: const Icon(Icons.close_rounded,
                                          size: 16, color: Colors.white70),
                                      tooltip: 'Cancel',
                                      visualDensity: VisualDensity.compact,
                                    )
                                  else if (st == YtDlpTaskStatus.failed ||
                                      st == YtDlpTaskStatus.cancelled)
                                    TextButton.icon(
                                      onPressed: () => service.retryTask(task),
                                      style: TextButton.styleFrom(
                                        foregroundColor: primary,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      icon: const Icon(Icons.refresh_rounded,
                                          size: 14),
                                      label: const Text(
                                        'Retry',
                                        style: TextStyle(fontSize: 11.5),
                                      ),
                                    )
                                  else if (st == YtDlpTaskStatus.completed)
                                    TextButton(
                                      onPressed: () => ExternalToolsService
                                          .openFolderInExplorer(
                                        File(task.outputPath).existsSync()
                                            ? task.outputPath
                                            : p.dirname(task.outputPath),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: primary,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        'Open Folder',
                                        style: TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                ],
                              ),
                              if (st == YtDlpTaskStatus.downloading) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: pct > 0 ? pct / 100.0 : null,
                                    minHeight: 4,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.12),
                                    color: primary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  task.statusNote.value.isNotEmpty
                                      ? task.statusNote.value
                                      : [
                                          '${pct.toStringAsFixed(1)}%',
                                          if (task.fragInfo.value.isNotEmpty)
                                            task.fragInfo.value,
                                          if (spd.isNotEmpty) spd,
                                          if (eta.isNotEmpty) 'ETA $eta',
                                          '-N ${task.currentConnections}',
                                        ].join(' • '),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 11,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ] else if (st == YtDlpTaskStatus.completed)
                                Text(
                                  'Completed',
                                  style: TextStyle(
                                    color: Colors.greenAccent
                                        .withValues(alpha: 0.9),
                                    fontSize: 11,
                                  ),
                                )
                              else if (st == YtDlpTaskStatus.failed)
                                Text(
                                  task.errorMessage.value.isNotEmpty
                                      ? task.errorMessage.value
                                      : 'Download failed',
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 11,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                )
                              else
                                Text(
                                  'Cancelled',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        );
                      });
                    },
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
