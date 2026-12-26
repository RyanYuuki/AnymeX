import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

enum ClipMode {
  fastCopy,
  shareBurnSubs,
  ytDlpSection,
}

class ClipJobResult {
  final bool success;
  final String outputPath;
  final String? errorMessage;

  const ClipJobResult({
    required this.success,
    required this.outputPath,
    this.errorMessage,
  });
}

class ClipSubtitleSource {
  /// Local file path or HTTP(S) URL for an external subtitle track.
  final String? externalPathOrUrl;

  /// Zero-based embedded subtitle stream index (`:si=<idx>`) when burning
  /// an embedded subtitle track from the source video.
  final int? embeddedIndex;

  /// Display label for the UI.
  final String label;

  const ClipSubtitleSource({
    this.externalPathOrUrl,
    this.embeddedIndex,
    required this.label,
  });

  bool get hasTrack =>
      (externalPathOrUrl != null && externalPathOrUrl!.trim().isNotEmpty) ||
      embeddedIndex != null;
}

/// Runs anime-only clip exports asynchronously using `ffmpeg.exe` or
/// `yt-dlp.exe --download-sections` without blocking MPV playback.
class ClipRecorderService {
  ClipRecorderService._();

  static final ClipRecorderService instance = ClipRecorderService._();
  Process? _activeProcess;

  bool get isBusy => _activeProcess != null;

  void cancelActive() {
    final proc = _activeProcess;
    _activeProcess = null;
    proc?.kill();
  }

  static String buildDefaultFileName({
    required String animeTitle,
    required String episodeNumber,
    required double startSec,
    required double endSec,
  }) {
    final safeTitle = ExternalToolsService.sanitizeFileName(animeTitle);
    final safeEp = ExternalToolsService.sanitizeFileName(episodeNumber);
    final startLabel =
        ExternalToolsService.formatTimestamp(startSec, fileSafe: true);
    final endLabel =
        ExternalToolsService.formatTimestamp(endSec, fileSafe: true);
    return '${safeTitle}_EP${safeEp}_$startLabel-$endLabel.mp4';
  }

  /// Escapes a local file path for FFmpeg's `subtitles=` filter on Windows.
  static String _escapePathForFfmpegFilter(String rawPath) {
    final forward = p.normalize(rawPath).replaceAll('\\', '/');
    return forward
        .replaceAll(':', r'\:')
        .replaceAll("'", r"\'")
        .replaceAll('[', r'\[')
        .replaceAll(']', r'\]')
        .replaceAll(',', r'\,');
  }

  static bool _isRemoteUrl(String source) {
    final lower = source.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  static bool _isHlsUrl(String source) {
    final lower = source.trim().toLowerCase();
    final pathOnly = Uri.tryParse(lower)?.path ?? lower;
    return pathOnly.endsWith('.m3u8') ||
        pathOnly.contains('.m3u8') ||
        lower.contains('m3u8');
  }

  static Future<File?> _prepareExternalSubtitleFile(
    String rawSub,
    Map<String, String>? headers,
  ) async {
    final cleaned = rawSub.trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.startsWith('file://')) {
      final localPath = Uri.parse(cleaned).toFilePath();
      final f = File(localPath);
      return await f.exists() ? f : null;
    }

    if (!_isRemoteUrl(cleaned)) {
      final f = File(cleaned);
      return await f.exists() ? f : null;
    }

    try {
      final res = await http
          .get(Uri.parse(cleaned), headers: headers)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return null;
      }
      final ext = p.extension(Uri.parse(cleaned).path).toLowerCase();
      final safeExt =
          const {'.srt', '.ass', '.ssa', '.vtt'}.contains(ext) ? ext : '.srt';
      final tmp = File(p.join(
        Directory.systemTemp.path,
        'anymex_clip_sub_${DateTime.now().millisecondsSinceEpoch}$safeExt',
      ));
      await tmp.writeAsBytes(res.bodyBytes);
      return tmp;
    } catch (e) {
      Logger.e('Failed to download subtitle for clip burn-in: $e');
      return null;
    }
  }

  static String _extractShortError(String errText, int exitCode) {
    final lines = errText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return 'Process exited with code $exitCode';
    }
    final priority = lines.lastWhere(
      (l) => RegExp(
        r'(Invalid data|403|404|Forbidden|Server returned|ERROR:|Error opening|Option .* not found|failed|Unable to)',
        caseSensitive: false,
      ).hasMatch(l),
      orElse: () => lines.last,
    );
    return priority;
  }

  /// Builds FFmpeg CLI arguments for a clip export.
  ///
  /// Uses input `-ss` with output `-t <duration>`, strips chapters/subtitles/data
  /// tracks (`-map_chapters -1 -sn -dn`), and omits `-avoid_negative_ts make_zero`
  /// so MP4 edit lists and container durations match the cut range instead of the
  /// remaining full episode length or keyframe pre-roll.
  static List<String> buildFfmpegArgs({
    required String sourceUrlOrPath,
    required double startSec,
    required double endSec,
    required ClipMode mode,
    required String outputPath,
    String headersArg = '',
    String? vfFilter,
  }) {
    final clippedStart = startSec < 0 ? 0.0 : startSec;
    final durationSec = endSec - clippedStart;
    final startStamp = ExternalToolsService.formatFfmpegTime(clippedStart);
    final durationStamp = ExternalToolsService.formatFfmpegTime(durationSec);
    final isHls = _isHlsUrl(sourceUrlOrPath);

    if (mode == ClipMode.fastCopy) {
      return [
        '-y',
        '-ss',
        startStamp,
        if (headersArg.isNotEmpty) ...['-headers', headersArg],
        if (isHls) ...['-allowed_extensions', 'ALL'],
        '-i',
        sourceUrlOrPath,
        '-t',
        durationStamp,
        '-map_chapters',
        '-1',
        '-sn',
        '-dn',
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        outputPath,
      ];
    }

    return [
      '-y',
      '-ss',
      startStamp,
      if (headersArg.isNotEmpty) ...['-headers', headersArg],
      if (isHls) ...['-allowed_extensions', 'ALL'],
      '-i',
      sourceUrlOrPath,
      '-t',
      durationStamp,
      '-map_chapters',
      '-1',
      '-sn',
      '-dn',
      if (vfFilter != null) ...['-vf', vfFilter],
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '22',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      outputPath,
    ];
  }

  Future<ClipJobResult> createClip({
    required String sourceUrlOrPath,
    required double startSec,
    required double endSec,
    required ClipMode mode,
    required String outputFileName,
    String? customOutputDir,
    Map<String, String>? headers,
    ClipSubtitleSource? subtitle,
    bool showToasts = true,
  }) async {
    final clippedStart = startSec < 0 ? 0.0 : startSec;
    if (endSec <= clippedStart) {
      return const ClipJobResult(
        success: false,
        outputPath: '',
        errorMessage: 'OUT timestamp must be after IN timestamp.',
      );
    }

    final normalizedSource = sourceUrlOrPath.startsWith('file://')
        ? Uri.parse(sourceUrlOrPath).toFilePath()
        : sourceUrlOrPath;
    final isRemote = _isRemoteUrl(normalizedSource);
    final trimmedCustomDir = customOutputDir?.trim() ?? '';
    final Directory clipsDir;
    if (trimmedCustomDir.isNotEmpty) {
      clipsDir = Directory(trimmedCustomDir);
      if (!await clipsDir.exists()) {
        await clipsDir.create(recursive: true);
      }
    } else {
      clipsDir = await ExternalToolsService.resolveClipsDir();
    }

    var finalName = ExternalToolsService.sanitizeFileName(outputFileName);
    if (!finalName.toLowerCase().endsWith('.mp4')) {
      finalName = '$finalName.mp4';
    }
    final outputPath = p.join(clipsDir.path, finalName);

    File? tempSubFile;
    final stderrBuf = StringBuffer();

    try {
      String executable;
      List<String> args;

      if (mode == ClipMode.ytDlpSection) {
        executable = ExternalToolsService.resolveYtDlpPath();
        final startStamp = ExternalToolsService.formatFfmpegTime(clippedStart);
        final endStamp = ExternalToolsService.formatFfmpegTime(endSec);
        final ffmpegDir = ExternalToolsService.resolveFfmpegDir();
        final isHls = _isHlsUrl(normalizedSource);
        args = [
          '--impersonate',
          'chrome',
          '--force-overwrites',
          '--no-playlist',
          '--download-sections',
          '*$startStamp-$endStamp',
          if (ffmpegDir != null) ...['--ffmpeg-location', ffmpegDir],
          if (isHls) ...[
            '--downloader-args',
            'ffmpeg_i:-allowed_extensions ALL',
          ],
          '--downloader-args',
          'ffmpeg_o:-map_chapters -1 -sn -dn -movflags +faststart',
          '--postprocessor-args',
          'ffmpeg:-map_chapters -1 -movflags +faststart',
          '--merge-output-format',
          'mp4',
          if (isRemote) ...ExternalToolsService.buildYtDlpHeaderArgs(headers),
          '-o',
          outputPath,
          normalizedSource,
        ];
      } else {
        executable = ExternalToolsService.resolveFfmpegPath();
        final headersArg =
            isRemote ? ExternalToolsService.buildFfmpegHeadersArg(headers) : '';

        String? vfFilter;
        if (mode == ClipMode.shareBurnSubs &&
            subtitle != null &&
            subtitle.hasTrack) {
          if (subtitle.externalPathOrUrl != null &&
              subtitle.externalPathOrUrl!.trim().isNotEmpty) {
            tempSubFile = await _prepareExternalSubtitleFile(
              subtitle.externalPathOrUrl!,
              headers,
            );
            if (tempSubFile != null) {
              final escaped = _escapePathForFfmpegFilter(tempSubFile.path);
              vfFilter = "subtitles='$escaped'";
            }
          } else if (subtitle.embeddedIndex != null && !isRemote) {
            final escaped = _escapePathForFfmpegFilter(normalizedSource);
            vfFilter =
                "subtitles='$escaped':si=${subtitle.embeddedIndex!}";
          }
        }

        args = buildFfmpegArgs(
          sourceUrlOrPath: normalizedSource,
          startSec: clippedStart,
          endSec: endSec,
          mode: mode,
          outputPath: outputPath,
          headersArg: headersArg,
          vfFilter: vfFilter,
        );
      }

      if (showToasts) {
        ExternalToolsService.showActionToast(
          title: 'Recording Clip',
          message:
              '${ExternalToolsService.formatTimestamp(clippedStart)} → ${ExternalToolsService.formatTimestamp(endSec)} ($finalName)',
          icon: Icons.movie_creation_outlined,
          duration: const Duration(seconds: 3),
        );
      }

      Logger.i('Running clip command: $executable ${args.join(' ')}');
      final proc = await Process.start(executable, args, runInShell: false);
      _activeProcess = proc;

      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (stderrBuf.length < 4000) {
          stderrBuf.writeln(line);
        }
      });
      proc.stdout.drain<void>();

      final exitCode = await proc.exitCode;
      if (identical(_activeProcess, proc)) {
        _activeProcess = null;
      }

      if (exitCode == 0 && await File(outputPath).exists()) {
        if (showToasts) {
          ExternalToolsService.showActionToast(
            title: 'Clip Saved',
            message: finalName,
            icon: Icons.check_circle_rounded,
            iconColor: Colors.greenAccent,
            actionLabel: 'Open Folder',
            onAction: () =>
                ExternalToolsService.openFolderInExplorer(outputPath),
            duration: const Duration(seconds: 7),
          );
        }
        return ClipJobResult(success: true, outputPath: outputPath);
      }

      final errText = stderrBuf.toString().trim();
      final shortErr = _extractShortError(errText, exitCode);
      Logger.e('Clip export failed ($exitCode): $errText');

      if (showToasts) {
        ExternalToolsService.showActionToast(
          title: 'Clip Failed',
          message: shortErr,
          icon: Icons.error_outline_rounded,
          iconColor: Colors.redAccent,
          duration: const Duration(seconds: 6),
        );
      }
      return ClipJobResult(
        success: false,
        outputPath: outputPath,
        errorMessage: shortErr,
      );
    } catch (e) {
      _activeProcess = null;
      Logger.e('Clip export exception: $e');
      if (showToasts) {
        ExternalToolsService.showActionToast(
          title: 'Clip Failed',
          message: e.toString(),
          icon: Icons.error_outline_rounded,
          iconColor: Colors.redAccent,
          duration: const Duration(seconds: 6),
        );
      }
      return ClipJobResult(
        success: false,
        outputPath: outputPath,
        errorMessage: e.toString(),
      );
    } finally {
      if (tempSubFile != null) {
        try {
          if (await tempSubFile.exists()) {
            await tempSubFile.delete();
          }
        } catch (_) {}
      }
    }
  }
}
