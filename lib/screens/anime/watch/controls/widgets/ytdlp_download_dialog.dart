import 'dart:async';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/track.dart' as model;
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

/// Compact dialog shown before starting a `yt-dlp` download so the user can
/// pick the destination folder, create an anime-named subfolder, choose direct
/// MKV/MP4 merge (lossless, no re-encoding), and save subtitles separately
/// (default) or as a toggleable soft subtitle track.
class YtDlpDownloadDialog extends StatefulWidget {
  final String animeTitle;
  final String episodeNumber;
  final String streamUrl;
  final Map<String, String>? headers;
  final List<model.Track> subtitles;
  final model.Track? initialSubtitle;
  final bool isHardSubStream;
  final String? posterUrl;
  final String? mediaId;
  final String? idMal;
  final String? serviceType;

  const YtDlpDownloadDialog({
    super.key,
    required this.animeTitle,
    required this.episodeNumber,
    required this.streamUrl,
    this.headers,
    this.subtitles = const [],
    this.initialSubtitle,
    this.isHardSubStream = false,
    this.posterUrl,
    this.mediaId,
    this.idMal,
    this.serviceType,
  });

  static Future<void> show(
    BuildContext context, {
    required String animeTitle,
    required String episodeNumber,
    required String streamUrl,
    Map<String, String>? headers,
    List<model.Track>? subtitles,
    model.Track? initialSubtitle,
    bool isHardSubStream = false,
    String? posterUrl,
    String? mediaId,
    String? idMal,
    String? serviceType,
  }) async {
    if (streamUrl.trim().isEmpty) {
      ExternalToolsService.showActionToast(
        title: 'Download Failed',
        message: 'No active stream URL found.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      return;
    }

    final cleanSubs = (subtitles ?? const <model.Track>[])
        .where((t) => (t.file ?? '').trim().isNotEmpty)
        .toList();

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => YtDlpDownloadDialog(
        animeTitle: animeTitle,
        episodeNumber: episodeNumber,
        streamUrl: streamUrl,
        headers: headers,
        subtitles: cleanSubs,
        initialSubtitle: initialSubtitle,
        isHardSubStream: isHardSubStream,
        posterUrl: posterUrl,
        mediaId: mediaId,
        idMal: idMal,
        serviceType: serviceType,
      ),
    );
  }

  @override
  State<YtDlpDownloadDialog> createState() => _YtDlpDownloadDialogState();
}

class _YtDlpDownloadDialogState extends State<YtDlpDownloadDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _connectionsCtrl;
  String _baseDir = '';
  bool _createAnimeFolder = true;
  String _containerFormat = 'mkv';
  String _subMode = 'separate'; // 'separate' | 'embed' | 'hard' | 'none'
  int _connections = 4;
  model.Track? _selectedSub;

  @override
  void initState() {
    super.initState();
    _containerFormat =
        DownloadKeys.ytDlpContainerFormat.get<String>('mkv') == 'mp4'
            ? 'mp4'
            : 'mkv';
    _subMode = YtDlpDownloaderService.normalizeSubMode(
      DownloadKeys.ytDlpSubMode.get<String>('separate'),
    );
    _createAnimeFolder = DownloadKeys.ytDlpCreateAnimeFolder.get<bool>(true);
    _connections = DownloadKeys.ytDlpConnections.get<int>(4).clamp(1, 64);
    _connectionsCtrl = TextEditingController(text: _connections.toString());

    final safeTitle = ExternalToolsService.sanitizeFileName(widget.animeTitle);
    final safeEp = ExternalToolsService.sanitizeFileName(widget.episodeNumber);
    _nameController = TextEditingController(
      text: '${safeTitle}_EP$safeEp.$_containerFormat',
    );
    _selectedSub = _pickInitialSubtitle();

    ExternalToolsService.resolveYtDlpDownloadsDir().then((dir) {
      if (mounted) {
        setState(() => _baseDir = dir.path);
      }
    });
  }

  model.Track? _pickInitialSubtitle() {
    if (widget.initialSubtitle != null &&
        (widget.initialSubtitle!.file ?? '').trim().isNotEmpty) {
      final match = widget.subtitles.firstWhereOrNull(
        (t) => t.file == widget.initialSubtitle!.file,
      );
      return match ?? widget.initialSubtitle;
    }
    if (widget.subtitles.isEmpty) return null;
    final eng = widget.subtitles.firstWhereOrNull((t) {
      final l = (t.label ?? '').toLowerCase();
      return l.contains('english') ||
          l == 'en' ||
          l == 'eng' ||
          l.startsWith('en ');
    });
    return eng ?? widget.subtitles.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _connectionsCtrl.dispose();
    super.dispose();
  }

  void _setContainerFormat(String format) {
    if (_containerFormat == format) return;
    setState(() {
      _containerFormat = format;
      final current = _nameController.text.trim();
      if (current.isNotEmpty) {
        final lower = current.toLowerCase();
        final base = (lower.endsWith('.mkv') || lower.endsWith('.mp4'))
            ? p.withoutExtension(current)
            : current;
        _nameController.text = '$base.$format';
      }
    });
  }

  Future<void> _pickFolder() async {
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose Download Folder',
      initialDirectory: _baseDir.isNotEmpty ? _baseDir : null,
    );
    if (picked != null && picked.trim().isNotEmpty && mounted) {
      setState(() => _baseDir = picked.trim());
      DownloadKeys.ytDlpDownloadsPath.set(picked.trim());
    }
  }

  String _previewPath() {
    if (_baseDir.isEmpty) return '';
    final fileName = _nameController.text.trim().isEmpty
        ? 'episode.$_containerFormat'
        : _nameController.text.trim();
    if (_createAnimeFolder) {
      final folder = ExternalToolsService.sanitizeFileName(widget.animeTitle);
      return p.join(_baseDir, folder, fileName);
    }
    return p.join(_baseDir, fileName);
  }

  void _start() {
    _connections =
        (int.tryParse(_connectionsCtrl.text.trim()) ?? _connections).clamp(1, 64);
    DownloadKeys.ytDlpCreateAnimeFolder.set(_createAnimeFolder);
    DownloadKeys.ytDlpContainerFormat.set(_containerFormat);
    DownloadKeys.ytDlpSubMode.set(_subMode);
    DownloadKeys.ytDlpEmbedSubs.set(_subMode != 'none');
    DownloadKeys.ytDlpConnections.set(_connections);
    if (_baseDir.isNotEmpty) {
      DownloadKeys.ytDlpDownloadsPath.set(_baseDir);
    }

    final fileName = _nameController.text.trim();
    Navigator.of(context).pop();

    unawaited(YtDlpDownloaderService.to.downloadEpisode(
      animeTitle: widget.animeTitle,
      episodeNumber: widget.episodeNumber,
      streamUrl: widget.streamUrl,
      headers: widget.headers,
      containerFormat: _containerFormat,
      subMode: _subMode,
      alreadyHardSubbed: widget.isHardSubStream,
      connections: _connections,
      customOutputDir: _baseDir.isNotEmpty ? _baseDir : null,
      createAnimeSubfolder: _createAnimeFolder,
      customFileName: fileName.isNotEmpty ? fileName : null,
      externalSubtitles: widget.subtitles,
      preferredSubtitle: _subMode == 'none' ? null : _selectedSub,
      posterUrl: widget.posterUrl,
      mediaId: widget.mediaId,
      idMal: widget.idMal,
      serviceType: widget.serviceType,
    ));
  }

  String _subModeHint() {
    if (widget.isHardSubStream && _subMode == 'hard') {
      return 'Selected stream is already hardsubbed — downloads losslessly with no re-encoding.';
    }
    switch (_subMode) {
      case 'embed':
        return 'Muxes toggleable soft subtitle track (zero video re-encoding).';
      case 'hard':
        return 'Burns subtitle permanently into video via FFmpeg (re-encodes video, keeps audio lossless).';
      case 'none':
        return 'No external subtitles downloaded or muxed.';
      default:
        return 'Saves .ass/.srt/.vtt sidecar beside the video file.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final primary = theme.colorScheme.primary;
    final availableSubs = <model.Track>[
      ...widget.subtitles,
      if (_selectedSub != null &&
          !widget.subtitles.any((t) => t.file == _selectedSub!.file))
        _selectedSub!,
    ];

    return Dialog(
      backgroundColor: const Color(0xF214151B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 470),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.download_rounded, color: primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Download EP ${widget.episodeNumber} (AnymeX Downloader)',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Download Folder',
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
                          _baseDir.isEmpty ? 'Loading...' : _baseDir,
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
                      onPressed: _pickFolder,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        side:
                            BorderSide(color: primary.withValues(alpha: 0.55)),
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
                const SizedBox(height: 10),
                _CompactSwitchTile(
                  label: 'Create subfolder named after anime',
                  subtitle:
                      ExternalToolsService.sanitizeFileName(widget.animeTitle),
                  value: _createAnimeFolder,
                  primary: primary,
                  onChanged: (v) => setState(() => _createAnimeFolder = v),
                ),
                const SizedBox(height: 10),
                Text(
                  'Container (direct lossless merge — no MP4→MKV convert)',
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
                      child: _ChoicePill(
                        label: 'MKV (Lossless)',
                        selected: _containerFormat == 'mkv',
                        primary: primary,
                        onTap: () => _setContainerFormat('mkv'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ChoicePill(
                        label: 'MP4',
                        selected: _containerFormat == 'mp4',
                        primary: primary,
                        onTap: () => _setContainerFormat('mp4'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Subtitles',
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
                      child: _ChoicePill(
                        label: 'Separate',
                        selected: _subMode == 'separate',
                        primary: primary,
                        onTap: () => setState(() => _subMode = 'separate'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ChoicePill(
                        label: 'Soft Sub',
                        selected: _subMode == 'embed',
                        primary: primary,
                        onTap: () => setState(() => _subMode = 'embed'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ChoicePill(
                        label: 'Hard Sub',
                        selected: _subMode == 'hard',
                        primary: primary,
                        onTap: () => setState(() => _subMode = 'hard'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ChoicePill(
                        label: 'None',
                        selected: _subMode == 'none',
                        primary: primary,
                        onTap: () => setState(() => _subMode = 'none'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  _subModeHint(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 10.5,
                  ),
                ),
                if (_subMode != 'none' &&
                    !(widget.isHardSubStream && _subMode == 'hard') &&
                    availableSubs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _selectedSub?.file,
                    dropdownColor: const Color(0xFF1D1F28),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: _subMode == 'separate'
                          ? 'Subtitle File to Save'
                          : (_subMode == 'hard'
                              ? 'Subtitle Track to Burn In'
                              : 'Soft Subtitle Track to Mux'),
                      labelStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 12,
                      ),
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    items: availableSubs.map((t) {
                      final file = t.file ?? '';
                      final label = (t.label?.trim().isNotEmpty ?? false)
                          ? t.label!.trim()
                          : p.basename(file);
                      return DropdownMenuItem<String>(
                        value: file,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedSub = availableSubs
                            .firstWhereOrNull((t) => t.file == val);
                      });
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Concurrent Connections (-N, type 1–64)',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    SizedBox(
                      width: 68,
                      child: TextField(
                        controller: _connectionsCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textAlign: TextAlign.center,
                        onChanged: (v) {
                          final pVal = int.tryParse(v.trim());
                          if (pVal != null) {
                            setState(() => _connections = pVal.clamp(1, 64));
                          }
                        },
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final n in const [4, 8, 16, 32]) ...[
                      if (n != 4) const SizedBox(width: 5),
                      Expanded(
                        child: _ChoicePill(
                          label: '$n',
                          selected: _connections == n,
                          primary: primary,
                          onTap: () => setState(() {
                            _connections = n;
                            _connectionsCtrl.text = n.toString();
                          }),
                        ),
                      ),
                    ],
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
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: primary),
                    ),
                  ),
                ),
                if (_baseDir.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Saves to: ${_previewPath()}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 11,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _start,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Start Download'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color primary;
  final VoidCallback onTap;

  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? primary.withValues(alpha: 0.75)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? primary : Colors.white.withValues(alpha: 0.8),
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _CompactSwitchTile extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool value;
  final Color primary;
  final ValueChanged<bool> onChanged;

  const _CompactSwitchTile({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.primary,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              activeColor: primary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
