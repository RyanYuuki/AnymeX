import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/downloads/widgets/downloaded_watch_page.dart';
import 'package:anymex/screens/downloads/widgets/fix_match_dialog.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/local_folder_metadata_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

/// Displays all `.mkv`/`.mp4` files inside a local AnymeX Downloader folder
/// with direct playback (MPV + sidecar subtitles), Explorer reveal, and delete.
class LocalDownloadFolderView extends StatefulWidget {
  final LocalDownloadFolder folder;

  const LocalDownloadFolderView({
    super.key,
    required this.folder,
  });

  @override
  State<LocalDownloadFolderView> createState() =>
      _LocalDownloadFolderViewState();
}

class _LocalDownloadFolderViewState extends State<LocalDownloadFolderView> {
  late List<DownloadedEpisodeMeta> _episodes;
  int _totalBytes = 0;

  @override
  void initState() {
    super.initState();
    _episodes = List<DownloadedEpisodeMeta>.from(widget.folder.episodes);
    _recomputeSize();
  }

  void _recomputeSize() {
    int total = 0;
    for (final ep in _episodes) {
      total += widget.folder.fileSizes[ep.filePath] ?? 0;
    }
    _totalBytes = total;
  }

  String _formatDate(int epochMs) {
    if (epochMs <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _play(DownloadedEpisodeMeta ep) async {
    final displayTitle =
        LocalFolderMetadataService.to.getDisplayTitle(widget.folder);
    final summary = DownloadedMediaSummary(
      title: displayTitle,
      extensionName: 'AnymeX Downloader',
      folderName: widget.folder.title,
      mediaType: 'Anime',
    );
    final meta = DownloadedMediaMeta(episodes: _episodes);
    await navigate(() => DownloadedWatchPage(
          episode: ep,
          allEpisodes: _episodes,
          meta: meta,
          summary: summary,
        ));
  }

  void _confirmDelete(DownloadedEpisodeMeta ep) {
    AnymeXDialog(
      title: 'Delete file?',
      message: 'Remove "${ep.fileName}" and any sidecar subtitle from disk?',
      onConfirm: () async {
        await YtDlpDownloaderService.to.deleteLocalYtDlpFile(ep.filePath);
        if (!mounted) return;
        setState(() {
          _episodes.removeWhere((e) => e.filePath == ep.filePath);
          _recomputeSize();
        });
      },
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final metaSvc = LocalFolderMetadataService.to;

    return AnymeXScaffold(
      body: Obx(() {
        metaSvc.revision.value;
        final meta = metaSvc.getMetadataSync(widget.folder.folderPath);
        final displayTitle = metaSvc.getDisplayTitle(widget.folder);
        final cover = meta?.effectiveImage;
        final navMedia = meta != null
            ? metaSvc.buildMediaForNavigation(widget.folder, meta)
            : null;
        final watchedInfo = metaSvc.getWatchedInfo(widget.folder, meta);
        final formatSummary = metaSvc.summarizeFormat(widget.folder);

        final detailParts = <String>[
          '${_episodes.length} file${_episodes.length == 1 ? '' : 's'}',
          YtDlpDownloaderService.formatBytes(_totalBytes),
          if (formatSummary != 'AnymeX Downloader') formatSummary,
          if (watchedInfo != null && watchedInfo.watched > 0)
            watchedInfo.total != null
                ? 'Watched ${watchedInfo.watched}/${watchedInfo.total}'
                : 'Watched ${watchedInfo.watched}',
        ];

        return Column(
          children: [
            NestedHeader(
              title: displayTitle,
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (navMedia != null)
                    IconButton(
                      tooltip: 'Open series page',
                      onPressed: () => navigate(() => AnimeDetailsPage(
                            media: navMedia,
                            tag: 'local_dl_${navMedia.id}',
                          )),
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        color: theme.onSurface.opaque(0.85),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Fix match / cover',
                    onPressed: () => FixMatchDialog.show(
                      context,
                      folder: widget.folder,
                      existing: meta,
                    ),
                    icon: Icon(
                      Icons.image_search_rounded,
                      color: theme.onSurface.opaque(0.85),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Open folder in Explorer',
                    onPressed: () => ExternalToolsService.openFolderInExplorer(
                      widget.folder.folderPath,
                    ),
                    icon: Icon(
                      Icons.folder_open_rounded,
                      color: theme.primary,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (cover != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 56,
                        height: 80,
                        child: AnymeXImage(
                          imageUrl: cover,
                          width: 56,
                          height: 80,
                          fit: BoxFit.cover,
                          radius: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (displayTitle != widget.folder.title) ...[
                          AnymeXText(
                            widget.folder.title,
                            size: 12.5,
                            variant: TextVariant.semiBold,
                            color: theme.onSurface.opaque(0.8),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                        ],
                        AnymeXText(
                          widget.folder.folderPath,
                          size: 11.5,
                          color: theme.onSurface.opaque(0.55),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        AnymeXText(
                          detailParts.join(' · '),
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: theme.onSurface.opaque(0.82),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: theme.outline.opaque(0.12), height: 1),
            Expanded(
              child: _episodes.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.video_library_outlined,
                              size: 48,
                              color: theme.onSurface.opaque(0.25),
                            ),
                            const SizedBox(height: 12),
                            AnymeXText(
                              'No video files left in this folder.',
                              variant: TextVariant.semiBold,
                              color: theme.onSurface.opaque(0.7),
                            ),
                            const SizedBox(height: 6),
                            AnymeXText(
                              'Go back to Downloads to view other folders.',
                              size: 12.5,
                              color: theme.onSurface.opaque(0.5),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      itemCount: _episodes.length,
                      separatorBuilder: (_, __) =>
                          Divider(color: theme.outline.opaque(0.1), height: 1),
                      itemBuilder: (_, index) {
                        final ep = _episodes[index];
                        final ext = p
                            .extension(ep.filePath)
                            .replaceFirst('.', '')
                            .toUpperCase();
                        final hasSidecar = (ep.subtitles?.isNotEmpty ?? false);
                        final sizeBytes =
                            widget.folder.fileSizes[ep.filePath] ?? 0;
                        final metaParts = [
                          'EP ${ep.number}',
                          if (ext.isNotEmpty) ext,
                          if (sizeBytes > 0)
                            YtDlpDownloaderService.formatBytes(sizeBytes),
                          if (hasSidecar) 'External sub',
                          if (ep.downloadedAt > 0) _formatDate(ep.downloadedAt),
                        ];

                        return InkWell(
                          onTap: () => _play(ep),
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: theme.surfaceContainerHighest
                                        .opaque(0.5),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: theme.primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AnymeXText(
                                        ep.fileName,
                                        size: 13.5,
                                        variant: TextVariant.semiBold,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      AnymeXText(
                                        metaParts.join(' · '),
                                        size: 11.5,
                                        color: theme.onSurface.opaque(0.6),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'Show in Explorer',
                                  onPressed: () =>
                                      ExternalToolsService.openFolderInExplorer(
                                    ep.filePath,
                                  ),
                                  icon: Icon(
                                    Icons.folder_open_rounded,
                                    size: 18,
                                    color: theme.onSurface.opaque(0.7),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete file',
                                  onPressed: () => _confirmDelete(ep),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: theme.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      }),
    );
  }
}
