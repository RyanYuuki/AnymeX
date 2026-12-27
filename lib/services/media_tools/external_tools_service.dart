import 'dart:async';
import 'dart:io';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

class ExternalToolUpdateResult {
  final bool success;
  final String output;

  const ExternalToolUpdateResult({
    required this.success,
    required this.output,
  });
}

/// Resolves and manages external Windows binaries (`ffmpeg.exe`, `yt-dlp.exe`)
/// and output directories for clipping and episode downloading.
class ExternalToolsService {
  ExternalToolsService._();

  static String get _exeDir => p.dirname(Platform.resolvedExecutable);

  /// Resolves the `ffmpeg.exe` path:
  /// 1. User-configured path in Settings (`DownloadKeys.ffmpegPath`)
  /// 2. Bundled next to the app executable (`<exe_dir>\ffmpeg.exe`, `<exe_dir>\bin\ffmpeg.exe`, or `<exe_dir>\tools\ffmpeg.exe`)
  /// 3. Falls back to `ffmpeg` on system PATH
  static String resolveFfmpegPath() {
    final configured = DownloadKeys.ffmpegPath.get<String>('').trim();
    if (configured.isNotEmpty && File(configured).existsSync()) {
      return configured;
    }

    final bundledCandidates = [
      p.join(_exeDir, 'ffmpeg.exe'),
      p.join(_exeDir, 'bin', 'ffmpeg.exe'),
      p.join(_exeDir, 'tools', 'ffmpeg.exe'),
    ];
    for (final candidate in bundledCandidates) {
      if (File(candidate).existsSync()) return candidate;
    }

    return configured.isNotEmpty ? configured : 'ffmpeg';
  }

  /// Resolves the directory containing `ffmpeg.exe` for `--ffmpeg-location`.
  static String? resolveFfmpegDir() {
    final ffmpeg = resolveFfmpegPath();
    if (ffmpeg == 'ffmpeg') return null;
    if (File(ffmpeg).existsSync()) {
      return p.dirname(ffmpeg);
    }
    return null;
  }

  /// Resolves the `yt-dlp.exe` path:
  /// 1. User-configured path in Settings (`DownloadKeys.ytDlpPath`)
  /// 2. Bundled next to the app executable (`<exe_dir>\yt-dlp.exe`, `<exe_dir>\yt-dlp\yt-dlp.exe`, or `<exe_dir>\tools\yt-dlp.exe`)
  /// 3. Falls back to `yt-dlp` on system PATH
  static String resolveYtDlpPath() {
    final configured = DownloadKeys.ytDlpPath.get<String>('').trim();
    if (configured.isNotEmpty && File(configured).existsSync()) {
      return configured;
    }

    final bundledCandidates = [
      p.join(_exeDir, 'yt-dlp.exe'),
      p.join(_exeDir, 'yt-dlp', 'yt-dlp.exe'),
      p.join(_exeDir, 'tools', 'yt-dlp.exe'),
    ];
    for (final candidate in bundledCandidates) {
      if (File(candidate).existsSync()) return candidate;
    }

    return configured.isNotEmpty ? configured : 'yt-dlp';
  }

  static Future<Directory> resolveClipsDir() async {
    final configured = DownloadKeys.clipsPath.get<String>('').trim();
    final dir = configured.isNotEmpty
        ? Directory(configured)
        : Directory(p.join((await getAppDocumentsDirectory()).path, 'AnymeX', 'Clips'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<Directory> resolveYtDlpDownloadsDir() async {
    final configured = DownloadKeys.ytDlpDownloadsPath.get<String>('').trim();
    final dir = configured.isNotEmpty
        ? Directory(configured)
        : Directory(p.join((await getAppDocumentsDirectory()).path, 'AnymeX', 'Downloads'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String sanitizeFileName(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty) return 'anime_clip';
    return cleaned.length > 120 ? cleaned.substring(0, 120).trimRight() : cleaned;
  }

  static String formatTimestamp(double seconds, {bool fileSafe = false}) {
    final clamped = seconds.isFinite && seconds >= 0 ? seconds.floor() : 0;
    final h = clamped ~/ 3600;
    final m = (clamped % 3600) ~/ 60;
    final s = clamped % 60;
    final sep = fileSafe ? '-' : ':';
    String two(int n) => n.toString().padLeft(2, '0');
    if (h > 0) {
      return '${two(h)}$sep${two(m)}$sep${two(s)}';
    }
    return '${two(m)}$sep${two(s)}';
  }

  static String formatFfmpegTime(double seconds) {
    final clamped = seconds.isFinite && seconds >= 0 ? seconds : 0.0;
    final totalMs = (clamped * 1000).round();
    final h = totalMs ~/ 3600000;
    final m = (totalMs % 3600000) ~/ 60000;
    final s = (totalMs % 60000) ~/ 1000;
    final ms = totalMs % 1000;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(h)}:${two(m)}:${two(s)}.${ms.toString().padLeft(3, '0')}';
  }

  static const String _defaultBrowserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36';

  static const Set<String> _blockedHeaderNames = {
    'host',
    'content-length',
    'connection',
    'accept-encoding',
    'transfer-encoding',
    'keep-alive',
    'te',
    'upgrade',
  };

  static String buildFfmpegHeadersArg(Map<String, String>? headers) {
    final buffer = StringBuffer();
    bool hasUserAgent = false;
    headers?.forEach((key, value) {
      final k = key.trim();
      final v = value.trim();
      if (k.isEmpty || v.isEmpty) return;
      final lower = k.toLowerCase();
      if (_blockedHeaderNames.contains(lower)) return;
      if (lower == 'user-agent') hasUserAgent = true;
      buffer.write('$k: $v\r\n');
    });
    if (!hasUserAgent) {
      buffer.write('User-Agent: $_defaultBrowserUserAgent\r\n');
    }
    return buffer.toString();
  }

  static List<String> buildYtDlpHeaderArgs(Map<String, String>? headers) {
    final args = <String>[];
    bool hasUserAgent = false;
    headers?.forEach((key, value) {
      final k = key.trim();
      final v = value.trim();
      if (k.isEmpty || v.isEmpty) return;
      final lower = k.toLowerCase();
      if (_blockedHeaderNames.contains(lower)) return;
      if (lower == 'user-agent') {
        hasUserAgent = true;
        args.addAll(['--user-agent', v]);
        return;
      }
      if (lower == 'referer') {
        args.addAll(['--referer', v]);
        return;
      }
      args.addAll(['--add-header', '$k:$v']);
    });
    if (!hasUserAgent) {
      args.addAll(['--user-agent', _defaultBrowserUserAgent]);
    }
    return args;
  }

  static Future<void> openFolderInExplorer(String targetPath) async {
    try {
      final normalized = p.normalize(targetPath);
      if (Platform.isWindows) {
        if (File(normalized).existsSync()) {
          await Process.run('explorer.exe', ['/select,', normalized]);
          return;
        }
        final dir = Directory(normalized);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        await Process.run('explorer.exe', [dir.path]);
      } else if (Platform.isMacOS) {
        final dir = File(normalized).existsSync() ? p.dirname(normalized) : normalized;
        await Process.run('open', [dir]);
      } else {
        final dir = File(normalized).existsSync() ? p.dirname(normalized) : normalized;
        await Process.run('xdg-open', [dir]);
      }
    } catch (e) {
      Logger.e('Failed to open folder $targetPath: $e');
    }
  }

  /// Runs `yt-dlp.exe -U` asynchronously and returns stdout/stderr summary.
  static Future<ExternalToolUpdateResult> updateYtDlp() async {
    final ytDlp = resolveYtDlpPath();
    try {
      final result = await Process.run(
        ytDlp,
        ['-U'],
        runInShell: false,
      );
      final combined = [
        result.stdout?.toString().trim() ?? '',
        result.stderr?.toString().trim() ?? '',
      ].where((s) => s.isNotEmpty).join('\n');
      return ExternalToolUpdateResult(
        success: result.exitCode == 0,
        output: combined.isNotEmpty
            ? combined
            : (result.exitCode == 0
                ? 'AnymeX Downloader engine updated successfully.'
                : 'AnymeX Downloader engine update exited with code ${result.exitCode}.'),
      );
    } catch (e) {
      return ExternalToolUpdateResult(
        success: false,
        output: 'Failed to run AnymeX Downloader engine ($ytDlp): $e',
      );
    }
  }

  /// Shows a non-intrusive dark pill toast notification in the top-right corner
  /// with an optional action button (e.g. "Open Folder").
  static void showActionToast({
    required String message,
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    IconData icon = Icons.check_circle_rounded,
    Color? iconColor,
    Duration duration = const Duration(seconds: 5),
  }) {
    final overlayContext = Get.overlayContext;
    final navigatorContext = Get.key.currentContext ?? Get.context;
    final overlay = Get.key.currentState?.overlay ??
        (overlayContext != null
            ? Overlay.maybeOf(overlayContext, rootOverlay: true)
            : null) ??
        (navigatorContext != null
            ? Overlay.maybeOf(navigatorContext, rootOverlay: true)
            : null);

    if (overlay == null) {
      Logger.i('${title != null ? '$title: ' : ''}$message');
      return;
    }

    OverlayEntry? entry;
    Timer? timer;

    void dismiss() {
      timer?.cancel();
      timer = null;
      if (entry != null && entry!.mounted) {
        entry!.remove();
      }
      entry = null;
    }

    entry = OverlayEntry(
      builder: (ctx) {
        final primary = Theme.of(ctx).colorScheme.primary;
        return Positioned(
          top: 24,
          right: 24,
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xE8121318),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: iconColor ?? primary),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (title != null && title.isNotEmpty)
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          Text(
                            message,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (actionLabel != null && onAction != null) ...[
                      const SizedBox(width: 10),
                      TextButton(
                        onPressed: () {
                          dismiss();
                          onAction();
                        },
                        style: TextButton.styleFrom(
                          backgroundColor: primary.withValues(alpha: 0.18),
                          foregroundColor: primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          actionLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: dismiss,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(entry!);
    timer = Timer(duration, dismiss);
  }
}
