import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/downloads/download_screen.dart';
import 'package:anymex/screens/downloads/services/download_paths.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

class SettingsDownloads extends StatefulWidget {
  const SettingsDownloads({super.key});

  @override
  State<SettingsDownloads> createState() => _SettingsDownloadsState();
}

class _SettingsDownloadsState extends State<SettingsDownloads> {
  bool _updatingYtDlp = false;

  Future<void> _handleUpdateYtDlp() async {
    if (_updatingYtDlp) return;
    setState(() => _updatingYtDlp = true);
    final res = await ExternalToolsService.updateYtDlp();
    if (mounted) {
      setState(() => _updatingYtDlp = false);
    }
    ExternalToolsService.showActionToast(
      title: res.success
          ? 'AnymeX Downloader Updated'
          : 'AnymeX Downloader Update Failed',
      message: res.output.split('\n').first,
      icon: res.success
          ? Icons.check_circle_rounded
          : Icons.error_outline_rounded,
      iconColor: res.success ? Colors.greenAccent : Colors.redAccent,
      duration: const Duration(seconds: 6),
    );
  }

  Future<void> _pickYtDlpOption({
    required String title,
    required String current,
    required List<(String value, String label, String desc)> options,
    required ValueChanged<String> onSelected,
  }) async {
    final primary = context.theme.colorScheme.primary;
    final picked = await showDialog<String>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xF214151B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final (value, label, desc) in options) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(ctx).pop(value),
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: value == current
                            ? primary.withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: value == current
                              ? primary.withValues(alpha: 0.7)
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: value == current ? primary : Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            desc,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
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
    if (picked != null) onSelected(picked);
  }

  String _audioPrefLabel(String pref) {
    switch (YtDlpDownloaderService.normalizeAudioPref(pref)) {
      case 'sub':
        return 'Sub (Original Audio)';
      case 'dub':
        return 'Dub (English Audio)';
      default:
        return 'Auto (First Match)';
    }
  }

  String _subModeLabel(String mode) {
    switch (YtDlpDownloaderService.normalizeSubMode(mode)) {
      case 'embed':
        return 'Embed Soft Sub (Lossless)';
      case 'hard':
        return 'Hard Sub (Stream or FFmpeg Burn)';
      case 'none':
        return 'Off (No Subtitles)';
      default:
        return 'Separate Sidecar File';
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<Settings>();

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.downloadSettings,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
                  child: Obx(
                    () => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXSectionBuilder(
                          title: context.l10n.storagePath,
                          children: [
                            AnymeXTile(
                              icon: Iconsax.folder_open,
                              title: context.l10n.downloadPath,
                              subtitle: settings.downloadPath.value.isEmpty
                                  ? context.l10n.defaultInternalStorage
                                  : settings.downloadPath.value,
                              onTap: () async {
                                String? result = await FilePicker.platform
                                    .getDirectoryPath();
                                if (result != null) {
                                  settings.saveDownloadPath(result);
                                }
                              },
                            ),
                            if (settings.downloadPath.value.isNotEmpty)
                              AnymeXTile(
                                icon: Icons.refresh_rounded,
                                title: context.l10n.resetDownloadPath,
                                subtitle: context.l10n.restoreToDefaultInternalStorage,
                                showChevron: false,
                                onTap: () => settings.saveDownloadPath(''),
                              ),
                            AnymeXTile.toggle(
                              icon: Icons.visibility_off_outlined,
                              title: 'Hide Anime from Gallery',
                              subtitle:
                                  'Add a .nomedia file in the Anime downloads folder so videos stay hidden from your gallery',
                              value: DownloadKeys.hideAnimeFromGallery
                                  .get<bool>(true),
                              onChanged: (v) async {
                                DownloadKeys.hideAnimeFromGallery.set(v);
                                setState(() {});
                                final root = await DownloadPaths.getRootDir();
                                await DownloadPaths.ensureNoMediaInDownloadDirs(
                                  root.path,
                                  hideAnime: v,
                                );
                              },
                            ),
                          ],
                        ),
                        AnymeXSectionBuilder(
                          title: context.l10n.concurrencyLimits,
                          children: [
                            AnymeXTile.slider(
                              icon: Iconsax.arrow_right_1,
                              title: context.l10n.globalConcurrencyLimit,
                              subtitle: context.l10n.numberOfActiveDownloadTasks,
                              value: settings.concurrentDownloads.value.toDouble(),
                              min: 1,
                              max: 10,
                              divisions: 9,
                              valueTransformer: (v) => v.toInt().toString(),
                              onChanged: (v) =>
                                  settings.saveConcurrentDownloads(v.toInt()),
                            ),
                            AnymeXTile.slider(
                              icon: Iconsax.video,
                              title: context.l10n.hlsParallelSegments,
                              subtitle:
                                  context.l10n.parallelSegmentsForVideoDownloader,
                              value: settings.hlsParallelSegments.value
                                  .toDouble(),
                              min: 1,
                              max: 10,
                              divisions: 9,
                              valueTransformer: (v) => v.toInt().toString(),
                              onChanged: (v) =>
                                  settings.saveHlsParallelSegments(v.toInt()),
                            ),
                            AnymeXTile.slider(
                              icon: Iconsax.document_download,
                              title: context.l10n.downloadChunks,
                              subtitle: context.l10n.numberOfParallelChunksPerDownload,
                              value: settings.downloadChunks.value
                                  .toDouble(),
                              min: 1,
                              max: 8,
                              divisions: 7,
                              valueTransformer: (v) => v.toInt().toString(),
                              onChanged: (v) =>
                                  settings.saveDownloadChunks(v.toInt()),
                            ),
                          ],
                        ),
                        AnymeXSectionBuilder(
                          title: 'AnymeX Downloader & Clips (Windows)',
                          children: [
                            AnymeXTile(
                              icon: Icons.movie_creation_outlined,
                              title: 'FFmpeg Path',
                              subtitle: settings.ffmpegPath.value.isNotEmpty
                                  ? settings.ffmpegPath.value
                                  : 'Auto: ${ExternalToolsService.resolveFfmpegPath()}',
                              onTap: () async {
                                final result =
                                    await FilePicker.platform.pickFiles(
                                  type: FileType.custom,
                                  allowedExtensions: ['exe'],
                                );
                                final path = result?.files.single.path;
                                if (path != null && path.isNotEmpty) {
                                  settings.saveFfmpegPath(path);
                                }
                              },
                            ),
                            if (settings.ffmpegPath.value.isNotEmpty)
                              AnymeXTile(
                                icon: Icons.refresh_rounded,
                                title: 'Reset FFmpeg Path',
                                subtitle: 'Use auto-detected or bundled ffmpeg.exe',
                                showChevron: false,
                                onTap: () => settings.saveFfmpegPath(''),
                              ),
                            AnymeXTile(
                              icon: Icons.terminal_rounded,
                              title: 'AnymeX Downloader Engine Path',
                              subtitle: settings.ytDlpPath.value.isNotEmpty
                                  ? settings.ytDlpPath.value
                                  : 'Auto: ${ExternalToolsService.resolveYtDlpPath()}',
                              onTap: () async {
                                final result =
                                    await FilePicker.platform.pickFiles(
                                  type: FileType.custom,
                                  allowedExtensions: ['exe'],
                                );
                                final path = result?.files.single.path;
                                if (path != null && path.isNotEmpty) {
                                  settings.saveYtDlpPath(path);
                                }
                              },
                            ),
                            if (settings.ytDlpPath.value.isNotEmpty)
                              AnymeXTile(
                                icon: Icons.refresh_rounded,
                                title: 'Reset Engine Path',
                                subtitle: 'Use auto-detected or bundled yt-dlp.exe',
                                showChevron: false,
                                onTap: () => settings.saveYtDlpPath(''),
                              ),
                            AnymeXTile(
                              icon: Iconsax.folder_open,
                              title: 'Clips Folder',
                              subtitle: settings.clipsPath.value.isNotEmpty
                                  ? settings.clipsPath.value
                                  : r'Default: Documents\AnymeX\Clips',
                              onTap: () async {
                                final result = await FilePicker.platform
                                    .getDirectoryPath();
                                if (result != null) {
                                  settings.saveClipsPath(result);
                                }
                              },
                            ),
                            AnymeXTile(
                              icon: Iconsax.folder_open,
                              title: 'AnymeX Downloader Folder',
                              subtitle: settings.ytDlpDownloadsPath.value.isNotEmpty
                                  ? settings.ytDlpDownloadsPath.value
                                  : r'Default: Documents\AnymeX\Downloads',
                              onTap: () async {
                                final result = await FilePicker.platform
                                    .getDirectoryPath();
                                if (result != null) {
                                  settings.saveYtDlpDownloadsPath(result);
                                }
                              },
                            ),
                            AnymeXTile.slider(
                              icon: Icons.speed_rounded,
                              title: 'Concurrent Connections (-N)',
                              subtitle:
                                  'Higher = faster speed (up to 64; 4 to 8 recommended on strict CDNs)',
                              value: settings.ytDlpConnections.value
                                  .toDouble()
                                  .clamp(1, 64),
                              min: 1,
                              max: 64,
                              divisions: 63,
                              valueTransformer: (v) => v.toInt().toString(),
                              onChanged: (v) =>
                                  settings.saveYtDlpConnections(v.toInt()),
                            ),
                            AnymeXTile.toggle(
                              icon: Icons.create_new_folder_outlined,
                              title: 'Create Anime Name Subfolder',
                              subtitle:
                                  r'Save episodes inside <Download Folder>\<Anime Name>\',
                              value: settings.ytDlpCreateAnimeFolder.value,
                              onChanged: (v) =>
                                  settings.saveYtDlpCreateAnimeFolder(v),
                            ),
                            AnymeXTile.toggle(
                              icon: Icons.video_file_outlined,
                              title: 'Download Directly as MKV (Lossless)',
                              subtitle:
                                  'Merge stream directly into .mkv (zero quality loss, no MP4→MKV convert). Turn off for .mp4.',
                              value: settings.ytDlpContainerFormat.value == 'mkv',
                              onChanged: (v) => settings
                                  .saveYtDlpContainerFormat(v ? 'mkv' : 'mp4'),
                            ),
                            AnymeXTile(
                              icon: Icons.record_voice_over_outlined,
                              title: 'Preferred Audio (AnymeX Downloader)',
                              subtitle:
                                  _audioPrefLabel(settings.ytDlpAudioPref.value),
                              onTap: () => _pickYtDlpOption(
                                title: 'Preferred Audio (AnymeX Downloader)',
                                current: YtDlpDownloaderService.normalizeAudioPref(
                                  settings.ytDlpAudioPref.value,
                                ),
                                options: const [
                                  (
                                    'auto',
                                    'Auto',
                                    'No audio bias; picks best quality & subtitle match.'
                                  ),
                                  (
                                    'sub',
                                    'Sub',
                                    'Prefers Japanese/subbed streams (or dual audio).'
                                  ),
                                  (
                                    'dub',
                                    'Dub',
                                    'Prefers English dub streams (or dual audio).'
                                  ),
                                ],
                                onSelected: settings.saveYtDlpAudioPref,
                              ),
                            ),
                            AnymeXTile(
                              icon: Icons.subtitles_outlined,
                              title: 'Subtitle Mode (AnymeX Downloader)',
                              subtitle:
                                  _subModeLabel(settings.ytDlpSubMode.value),
                              onTap: () => _pickYtDlpOption(
                                title: 'Subtitle Mode (AnymeX Downloader)',
                                current: YtDlpDownloaderService.normalizeSubMode(
                                  settings.ytDlpSubMode.value,
                                ),
                                options: const [
                                  (
                                    'separate',
                                    'Separate File',
                                    'Prefers softsub streams & saves .ass/.srt/.vtt beside video.'
                                  ),
                                  (
                                    'embed',
                                    'Soft Sub (Embedded)',
                                    'Prefers softsub streams & muxes toggleable subtitles (lossless).'
                                  ),
                                  (
                                    'hard',
                                    'Hard Sub',
                                    'Prefers native hardsub stream; burns subtitles with FFmpeg if needed.'
                                  ),
                                  (
                                    'none',
                                    'Off',
                                    'No subtitles saved or muxed (avoids hardsub streams when possible).'
                                  ),
                                ],
                                onSelected: settings.saveYtDlpSubMode,
                              ),
                            ),
                            AnymeXTile(
                              icon: _updatingYtDlp
                                  ? Icons.hourglass_top_rounded
                                  : Icons.system_update_alt_rounded,
                              title: _updatingYtDlp
                                  ? 'Updating AnymeX Downloader engine...'
                                  : 'Update AnymeX Downloader Engine',
                              subtitle: 'Runs yt-dlp.exe -U in the background',
                              showChevron: false,
                              onTap: _updatingYtDlp ? null : _handleUpdateYtDlp,
                            ),
                            AnymeXTile(
                              icon: Icons.downloading_rounded,
                              title: 'Open Downloads Page',
                              subtitle:
                                  'View all downloaded files, active queue, and retry failed items',
                              onTap: () => navigate(
                                () => const DownloadScreen(initialTab: 1),
                              ),
                            ),
                          ],
                        ),
                        AnymeXSectionBuilder(
                          title: context.l10n.notifications,
                          children: [
                            AnymeXTile.toggle(
                              icon: Icons.notifications_active_outlined,
                              title: context.l10n.downloadNotifications,
                              subtitle:
                                  context.l10n.showRichNotificationWithPoster,
                              value: KvHelper.get<bool>(
                                  'download_notifications_enabled',
                                  defaultVal: true),
                              onChanged: (v) {
                                KvHelper.set(
                                    'download_notifications_enabled', v);
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
      ),
    );
  }
}
