import 'dart:async';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/services/media_tools/clip_recorder_service.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ClipPopup extends StatefulWidget {
  final PlayerController controller;
  final double startSec;
  final double endSec;

  const ClipPopup({
    super.key,
    required this.controller,
    required this.startSec,
    required this.endSec,
  });

  static Future<void> show(BuildContext context, PlayerController controller) async {
    final start = controller.clipStartSec.value;
    final currentPos = controller.currentPosition.value.inMilliseconds / 1000.0;
    final end = controller.clipEndSec.value ?? currentPos;

    if (start == null) {
      ExternalToolsService.showActionToast(
        title: 'Clip Recorder',
        message: 'Press [ IN first to set the clip start timestamp.',
        icon: Icons.info_outline_rounded,
        iconColor: Colors.amberAccent,
        duration: const Duration(seconds: 3),
      );
      return;
    }

    if (end <= start) {
      ExternalToolsService.showActionToast(
        title: 'Clip Recorder',
        message: 'OUT timestamp must be after IN timestamp.',
        icon: Icons.warning_amber_rounded,
        iconColor: Colors.amberAccent,
        duration: const Duration(seconds: 3),
      );
      return;
    }

    controller.clipEndSec.value = end;

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => ClipPopup(
        controller: controller,
        startSec: start,
        endSec: end,
      ),
    );
  }

  @override
  State<ClipPopup> createState() => _ClipPopupState();
}

class _ClipPopupState extends State<ClipPopup> {
  late final TextEditingController _nameController;
  ClipMode _mode = ClipMode.fastCopy;
  String _clipsDirPreview = '';

  @override
  void initState() {
    super.initState();
    final title = widget.controller.anilistData.title.isNotEmpty
        ? widget.controller.anilistData.title
        : (widget.controller.itemName ?? widget.controller.folderName ?? 'Anime');
    final epNum = widget.controller.currentEpisode.value.number;
    final defaultName = ClipRecorderService.buildDefaultFileName(
      animeTitle: title,
      episodeNumber: epNum,
      startSec: widget.startSec,
      endSec: widget.endSec,
    );
    _nameController = TextEditingController(text: defaultName);
    ExternalToolsService.resolveClipsDir().then((dir) {
      if (mounted) {
        setState(() => _clipsDirPreview = dir.path);
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickOutputFolder() async {
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose Clip Output Folder',
      initialDirectory: _clipsDirPreview.isNotEmpty ? _clipsDirPreview : null,
    );
    final trimmed = picked?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    setState(() => _clipsDirPreview = trimmed);
    if (Get.isRegistered<Settings>()) {
      Get.find<Settings>().saveClipsPath(trimmed);
    } else {
      DownloadKeys.clipsPath.set(trimmed);
    }
  }

  void _startClip() {
    final c = widget.controller;
    final source = c.isOffline.value
        ? (c.offlineVideoPath ?? c.selectedVideo.value?.url ?? '')
        : (c.selectedVideo.value?.url ?? '');
    if (source.trim().isEmpty) {
      ExternalToolsService.showActionToast(
        title: 'Clip Failed',
        message: 'No active video source found.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      return;
    }

    final headers = c.selectedVideo.value?.headers;
    final subtitle = c.resolveActiveClipSubtitle();
    final fileName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : ClipRecorderService.buildDefaultFileName(
            animeTitle: c.anilistData.title,
            episodeNumber: c.currentEpisode.value.number,
            startSec: widget.startSec,
            endSec: widget.endSec,
          );
    final outputDir =
        _clipsDirPreview.trim().isNotEmpty ? _clipsDirPreview.trim() : null;

    Navigator.of(context).pop();

    unawaited(ClipRecorderService.instance.createClip(
      sourceUrlOrPath: source,
      startSec: widget.startSec,
      endSec: widget.endSec,
      mode: _mode,
      outputFileName: fileName,
      customOutputDir: outputDir,
      headers: headers,
      subtitle: _mode == ClipMode.shareBurnSubs ? subtitle : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final primary = theme.colorScheme.primary;
    final dur = (widget.endSec - widget.startSec).clamp(0.0, double.infinity);
    final rangeLabel =
        '${ExternalToolsService.formatTimestamp(widget.startSec)} → '
        '${ExternalToolsService.formatTimestamp(widget.endSec)} '
        '(${dur.toStringAsFixed(0)}s)';
    final activeSub = widget.controller.resolveActiveClipSubtitle();
    final isRemote = (widget.controller.selectedVideo.value?.url ?? '')
        .toLowerCase()
        .startsWith('http');

    return Dialog(
      backgroundColor: const Color(0xF014151B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.content_cut_rounded, color: primary, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'Save Anime Clip',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      rangeLabel,
                      style: TextStyle(
                        color: primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _ModeTile(
                selected: _mode == ClipMode.fastCopy,
                title: 'Fast Mode (Lossless Copy)',
                subtitle: 'Stream copy via FFmpeg (-c copy). Instant, zero quality loss.',
                icon: Icons.bolt_rounded,
                onTap: () => setState(() => _mode = ClipMode.fastCopy),
              ),
              const SizedBox(height: 8),
              _ModeTile(
                selected: _mode == ClipMode.shareBurnSubs,
                title: 'Share Mode (Burned Subtitles)',
                subtitle: activeSub.hasTrack
                    ? 'Re-encode segment with "${activeSub.label}" burned in (Discord/iPhone ready).'
                    : 'Re-encode segment for Discord/iPhone (no active subtitle track detected).',
                icon: Icons.subtitles_rounded,
                onTap: () => setState(() => _mode = ClipMode.shareBurnSubs),
              ),
              if (isRemote) ...[
                const SizedBox(height: 8),
                _ModeTile(
                  selected: _mode == ClipMode.ytDlpSection,
                  title: 'AnymeX Downloader Section Fallback',
                  subtitle: 'Use --download-sections for HLS/M3U8 streams if FFmpeg struggles.',
                  icon: Icons.cloud_download_rounded,
                  onTap: () => setState(() => _mode = ClipMode.ytDlpSection),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Output Folder',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Text(
                        _clipsDirPreview.isEmpty
                            ? 'Loading...'
                            : _clipsDirPreview,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _pickOutputFolder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primary,
                      side: BorderSide(color: primary.withValues(alpha: 0.55)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: const Text(
                      'Browse',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Filename',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primary),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancel',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _startClip,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('Save Clip'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _ModeTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = context.theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? primary.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? primary : Colors.white70,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 18,
              color: selected ? primary : Colors.white38,
            ),
          ],
        ),
      ),
    );
  }
}
