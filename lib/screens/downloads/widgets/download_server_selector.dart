import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:io';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_download_dialog.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/screens/downloads/widgets/download_permission_dialog.dart';
import 'package:anymex/screens/downloads/widgets/torrent_file_selector_sheet.dart';
import 'package:anymex/controllers/services/torrent/torrent_service.dart';
import 'package:anymex/widgets/non_widgets/torrent_server_overlay.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:hugeicons/hugeicons.dart';

class DownloadServerSelector extends StatefulWidget {
  final List<Episode> episodes;
  final Source source;
  final OfflineMedia media;
  final bool isFromMetadataPage;

  const DownloadServerSelector({
    super.key,
    required this.episodes,
    required this.source,
    required this.media,
    this.isFromMetadataPage = true,
  });

  static Future<bool> show(
    BuildContext context, {
    required List<Episode> episodes,
    required Source source,
    required OfflineMedia media,
    bool isFromMetadataPage = true,
  }) async {
    if (!await DownloadPermissionDialog.checkAndPrompt(context)) {
      return false;
    }
    if (!context.mounted) return false;
    final result = await AnymeXSheet.custom<bool>(
      DownloadServerSelector(
        episodes: episodes,
        source: source,
        media: media,
        isFromMetadataPage: isFromMetadataPage,
      ),
      context,
      showDragHandle: true,
    );
    return result ?? false;
  }

  @override
  State<DownloadServerSelector> createState() => _DownloadServerSelectorState();
}

class _DownloadServerSelectorState extends State<DownloadServerSelector> {
  final _servers = <hive.Video>[].obs;
  final _isLoading = true.obs;
  final _errorMsg = Rxn<String>();
  final _selectedQuality = RxnString();
  final _selectedAudioIndices = <int>{}.obs;
  bool _isDisposed = false;

  void _selectQuality(String quality) {
    _selectedQuality.value = quality;
    _selectedAudioIndices.clear();
    final video = _servers.firstWhereOrNull((v) => v.quality == quality);
    if (video?.audios != null && video!.audios!.isNotEmpty) {
      _selectedAudioIndices.add(0);
    }
  }
  String? _cancelToken;
  StreamSubscription? _streamSubscription;

  @override
  void initState() {
    super.initState();
    _fetchServers();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _streamSubscription?.cancel();
    if (_cancelToken != null) {
      widget.source.cancelRequest(_cancelToken!);
    }
    super.dispose();
  }

  Future<void> _fetchServers() async {
    _isLoading.value = true;
    _errorMsg.value = null;
    _servers.clear();
    _selectedQuality.value = null;
    try {
      if (widget.episodes.isEmpty) {
        throw Exception('No episodes selected for download.');
      }

      final firstEp = widget.episodes.first;
      final deEpisode = XEpisode(
        episodeNumber: firstEp.number,
        url: firstEp.link,
        sortMap: firstEp.sortMap.isEmpty ? null : firstEp.sortMap,
      );
      final token =
          'dl_scrape_${DateTime.now().millisecondsSinceEpoch}_${firstEp.number}';
      _cancelToken = token;

      final videoStream = widget.source.methods.getVideoListStream(deEpisode,
          parameters: SourceParams(cancelToken: token));

      if (videoStream != null) {
        _streamSubscription = videoStream.listen(
          (v) {
            if (_isDisposed) return;
            final nextVideo = hive.Video.fromVideo(v);
            final exists = _servers.any((existing) =>
                existing.quality == nextVideo.quality &&
                existing.originalUrl == nextVideo.originalUrl);
            if (!exists) {
              _servers.add(nextVideo);
              if (_selectedQuality.value == null) {
                _selectedQuality.value = nextVideo.quality;
              }
            }
          },
          onError: (e) {
            _errorMsg.value = e.toString();
            _isLoading.value = false;
          },
          onDone: () {
            _isLoading.value = false;
          },
        );
      } else {
        final rawVideos = await widget.source.methods.getVideoList(deEpisode,
            parameters: SourceParams(cancelToken: token));
        final vids = rawVideos.map((v) => hive.Video.fromVideo(v)).toList();
        _servers.value = vids;
        if (vids.isNotEmpty) {
          _selectQuality(vids.first.quality ?? 'Unknown');
        }
        _isLoading.value = false;
      }
    } catch (e, s) {
      _errorMsg.value = e.toString();
      print('Error fetching servers: $e - $s');
      _isLoading.value = false;
    }
  }

  Future<void> _startDownload() async {
    final downloadController = Get.find<DownloadController>();
    if (_selectedQuality.value == null) return;

    if (_cancelToken != null) {
      widget.source.cancelRequest(_cancelToken!);
    }

    final selectedVideo = _servers
        .firstWhereOrNull((v) => v.quality == _selectedQuality.value);
    final videoUrl = selectedVideo?.url ?? selectedVideo?.originalUrl ?? '';
    final isTorrent = isTorrentUrl(videoUrl);
    String? finalVideoUrl = widget.episodes.length == 1 ? videoUrl : null;

    if (isTorrent) {
      try {
        final addon = await TorrentService.instance.ensureTorrServerReady(
          contextMessage: Get.context!.l10n.preparingTorrentForDownload,
        );
        TorrentServerOverlay.dismiss();

        if (context.mounted) {
          final chosenFile = await AnymeXSheet.custom<int>(
            TorrentFileSelectorSheet(
              addon: addon,
              url: videoUrl,
              title: widget.media.name ?? '',
            ),
            context,
            showDragHandle: true,
          );
          if (chosenFile != null && chosenFile != torrentFileAuto) {
            final info = await addon.addForDownload(
                url: videoUrl, title: widget.media.name ?? '');
            finalVideoUrl = addon.fileUrl(info.hash, chosenFile).toString();
          }
        }
      } catch (e) {
        TorrentServerOverlay.dismiss();
        snackBar(Get.context!.l10n.failedToPrepareTorrent(e.toString()));
        return;
      }
    }

    if (!context.mounted) return;
    Navigator.pop(context, true);

    final availableAudios = selectedVideo?.audios ?? const [];
    final chosenAudios = widget.episodes.length == 1 && availableAudios.isNotEmpty
        ? [
            for (final idx in _selectedAudioIndices)
              if (idx >= 0 && idx < availableAudios.length) availableAudios[idx],
          ]
        : null;

    await downloadController.enqueueDownloadBatch(
      episodes: widget.episodes,
      source: widget.source,
      media: widget.media,
      preferredQuality: _selectedQuality.value!,
      firstEpisodeVideoUrl: finalVideoUrl,
      firstEpisodeHeaders:
          widget.episodes.length == 1 ? selectedVideo?.headers : null,
      firstEpisodeSubtitles:
          widget.episodes.length == 1 ? selectedVideo?.subtitles : null,
      firstEpisodeAudios: chosenAudios,
      isFromMetadataPage: widget.isFromMetadataPage,
    );
    snackBar(
      Get.context!.l10n.downloadingEpisodesCount(widget.episodes.length),
      title: Get.context!.l10n.downloadStarted,
    );
  }

  Future<void> _startYtDlpDownload() async {
    if (_selectedQuality.value == null || widget.episodes.isEmpty) return;
    if (_cancelToken != null) {
      widget.source.cancelRequest(_cancelToken!);
    }
    final selectedVideo = _servers
        .firstWhereOrNull((v) => v.quality == _selectedQuality.value);
    final videoUrl = selectedVideo?.url ?? selectedVideo?.originalUrl ?? '';
    if (videoUrl.trim().isEmpty) return;

    final firstEp = widget.episodes.first;
    final title = widget.media.name ?? 'Anime';
    if (!mounted) return;
    final rootCtx = Get.key.currentContext ?? context;
    Navigator.pop(context, true);

    final svcIndex = widget.media.serviceIndex;
    final svcName = (svcIndex != null &&
            svcIndex >= 0 &&
            svcIndex < ServicesType.values.length)
        ? ServicesType.values[svcIndex].name
        : null;

    await YtDlpDownloadDialog.show(
      rootCtx,
      animeTitle: title,
      episodeNumber: firstEp.number,
      streamUrl: videoUrl,
      headers: selectedVideo?.headers,
      subtitles: selectedVideo?.subtitles,
      isHardSubStream: selectedVideo != null &&
          YtDlpDownloaderService.isHardSubStream(selectedVideo),
      posterUrl: widget.media.poster,
      mediaId: widget.media.mediaId,
      idMal: widget.media.idMal,
      serviceType: svcName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(theme),
          const Divider(height: 1, thickness: 0.5),
          Flexible(child: _buildBody(theme)),
          _buildFooter(theme),
        ],
      ),
    );
  }

  Widget _buildHeader(ColorScheme theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.primaryContainer.opaque(0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(HugeIcons.strokeRoundedPlay,
                size: 20, color: theme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(context.l10n.chooseQuality,
                    variant: TextVariant.bold,
                    size: 16),
                AnymeXText(
                  context.l10n.autoMatchedForBatch(
                    '${widget.source.name ?? 'Unknown'}${widget.source.lang != null && widget.source.lang!.isNotEmpty ? ' (${completeLanguageName(widget.source.lang!)})' : ''}',
                  ),
                  size: 12,
                  color: theme.onSurface.opaque(0.5),
                ),
              ],
            ),
          ),
          AnymexOnTap(
            onTap: () => Navigator.pop(context),
            child:
                Icon(Icons.close_rounded, color: theme.onSurface.opaque(0.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme theme) {
    return Obx(() {
      if (_isLoading.value && _servers.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ExpressiveLoadingIndicator(),
              const SizedBox(height: 16),
              AnymeXText(context.l10n.fetchingAvailableServers,
                  style: const TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 6),
              AnymeXText(context.l10n.thisMayTakeUpTo30,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        );
      }

      if (_errorMsg.value != null) {
        return Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 48, color: theme.error.opaque(0.6)),
              const SizedBox(height: 12),
              AnymeXText(context.l10n.failedToFetchServers,
                  variant: TextVariant.semiBold,
                  size: 15),
              const SizedBox(height: 6),
              AnymeXText(_errorMsg.value!,
                  style: TextStyle(color: theme.error, fontSize: 12),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              AnymexOnTap(
                onTap: _fetchServers,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: theme.primaryContainer.opaque(0.3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.primary.opaque(0.4)),
                  ),
                  child:
                      AnymeXText(context.l10n.retry, size: 14, color: theme.primary),
                ),
              ),
            ],
          ),
        );
      }

      if (_servers.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded,
                  size: 48, color: theme.onSurface.opaque(0.2)),
              const SizedBox(height: 12),
              AnymeXText(context.l10n.noServersAvailable,
                  variant: TextVariant.semiBold,
                  size: 15,
                  color: theme.onSurface.opaque(0.4)),
            ],
          ),
        );
      }

      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.45,
        ),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          shrinkWrap: true,
          itemCount: _servers.length + (_isLoading.value ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == _servers.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                        width: 16,
                        height: 16,
                        child: ExpressiveLoadingIndicator()),
                    const SizedBox(width: 8),
                    AnymeXText(context.l10n.scanningForMoreServers,
                        size: 12,
                        color: theme.onSurface.opaque(0.5)),
                  ],
                ),
              );
            }

            final video = _servers[index];
            final quality = video.quality ?? 'Unknown';
            return Obx(() {
              final isSelected = _selectedQuality.value == quality;
              final linkType =
                  detectLinkType(video.url ?? video.originalUrl ?? '');
              final isHls = linkType == VideoLinkType.hls;

                        final subCount = video.subtitles?.length ?? 0;
                        final audioCount = video.audios?.length ?? 0;
                        final hasTracksInfo = subCount > 0 || audioCount > 0;

                        return AnymexOnTap(
                            onTap: () => _selectQuality(quality),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? theme.primaryContainer.opaque(0.35)
                                    : theme.surfaceContainer.opaque(0.3),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? theme.primary.opaque(0.5)
                                      : theme.outline.opaque(0.15),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          isSelected ? theme.primary : Colors.transparent,
                                      border: Border.all(
                                        color: isSelected
                                            ? theme.primary
                                            : theme.outline.opaque(0.4),
                                        width: 2,
                                      ),
                                    ),
                                    child: isSelected
                                        ? Icon(Icons.check_rounded,
                                            size: 14, color: theme.onPrimary)
                                        : null,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: AnymeXText(quality,
                                      variant: TextVariant.semiBold,
                                      size: 14,
                                      color: isSelected ? theme.primary : theme.onSurface,
                                    ),
                                  ),
                                  if (subCount > 0) ...[
                                    GestureDetector(
                                      onTap: () =>
                                          _showTracksDialog(context, video, theme),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: theme.primary.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: theme.primary.withOpacity(0.3)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.subtitles,
                                                size: 11, color: theme.primary),
                                            const SizedBox(width: 3),
                                            AnymeXText(
                                              '$subCount',
                                              style: TextStyle(
                                                  fontSize: 10,
                                                  color: theme.primary,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  if (audioCount > 0) ...[
                                    GestureDetector(
                                      onTap: () =>
                                          _showTracksDialog(context, video, theme),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.purple.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: Colors.purple.withOpacity(0.3)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.audiotrack,
                                                size: 11, color: Colors.purple),
                                            const SizedBox(width: 3),
                                            AnymeXText(
                                              '$audioCount',
                                              style: const TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.purple,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  if (hasTracksInfo) ...[
                                    GestureDetector(
                                      onTap: () =>
                                          _showTracksDialog(context, video, theme),
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.symmetric(horizontal: 2),
                                        child: Icon(Icons.info_outline_rounded,
                                            size: 16,
                                            color: theme.onSurface.opaque(0.5)),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  if (isHls)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: Colors.orange.withOpacity(0.3)),
                                      ),
                                      child: AnymeXText(context.l10n.hls,
                                          style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.orange,
                                              fontWeight: FontWeight.w600)),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.green.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: Colors.green.withOpacity(0.3)),
                                      ),
                                      child: AnymeXText(context.l10n.direct,
                                          style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.green,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                ],
                              ),
                            ));
            });
          },
        ),
      );
    });
  }

  Widget _buildFooter(ColorScheme theme) {
    return Obx(() {
      final canDownload = _selectedQuality.value != null && _servers.isNotEmpty;
      final selectedVideo = _servers
          .firstWhereOrNull((v) => v.quality == _selectedQuality.value);
      final audios = widget.episodes.length == 1
          ? (selectedVideo?.audios ?? const [])
          : const [];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (audios.isNotEmpty) ...[
                AnymeXText(
                  'Audio tracks to download',
                  size: 12,
                  variant: TextVariant.semiBold,
                  color: theme.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < audios.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        FilterChip(
                          label: AnymeXText(
                            audios[i].label ?? 'Track ${i + 1}',
                            size: 12,
                            variant: TextVariant.semiBold,
                          ),
                          selected: _selectedAudioIndices.contains(i),
                          onSelected: (selected) {
                            if (selected) {
                              _selectedAudioIndices.add(i);
                            } else {
                              _selectedAudioIndices.remove(i);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AnymexOnTap(
            onTap: canDownload ? _startDownload : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                color: canDownload ? theme.primary : theme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(HugeIcons.strokeRoundedDownload04,
                      size: 20,
                      color: canDownload
                          ? theme.onPrimary
                          : theme.onSurface.opaque(0.4)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnymeXText(
                      canDownload
                          ? '${context.l10n.downloadEpsCount(widget.episodes.length)} · ${_selectedQuality.value}'
                          : context.l10n.loadingServersEllipsis,
                      size: 14,
                      variant: TextVariant.semiBold,
                      isMarquee: true,
                      textAlign: TextAlign.center,
                      color: canDownload
                          ? theme.onPrimary
                          : theme.onSurface.opaque(0.4),
                    ),
                  ),
                ],
              ),
            ),
              ),
              if (Platform.isWindows && widget.episodes.length == 1) ...[
                const SizedBox(height: 8),
                AnymexOnTap(
                  onTap: canDownload ? _startYtDlpDownload : null,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 11, horizontal: 16),
                    decoration: BoxDecoration(
                      color: theme.surfaceContainerHigh
                          .opaque(canDownload ? 0.85 : 0.4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.primary
                            .opaque(canDownload ? 0.45 : 0.15),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.terminal_rounded,
                          size: 17,
                          color: canDownload
                              ? theme.primary
                              : theme.onSurface.opaque(0.35),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: AnymeXText(
                            canDownload
                                ? 'AnymeX Downloader (MKV) · ${_selectedQuality.value}'
                                : 'Waiting for stream...',
                            size: 13,
                            variant: TextVariant.semiBold,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            color: canDownload
                                ? theme.primary
                                : theme.onSurface.opaque(0.35),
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
      );
    });
  }

  void _showTracksDialog(
      BuildContext context, hive.Video video, ColorScheme theme) {
    final subtitles = video.subtitles ?? [];
    final audios = video.audios ?? [];

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: theme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          padding: const EdgeInsets.all(20),
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.video_library_rounded,
                      color: theme.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnymeXText(
                      video.quality ?? context.l10n.serverTracks,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: theme.onSurface,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Icon(Icons.close_rounded,
                        color: theme.onSurface.opaque(0.5)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        context.l10n.subtitlesCount(subtitles.length),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: theme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (subtitles.isEmpty)
                        AnymeXText(
                          context.l10n.noSubtitleTracksAvailable,
                          style: TextStyle(
                              fontSize: 12, color: theme.onSurface.opaque(0.5)),
                        )
                      else
                        ...subtitles.map((s) => Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: theme.surfaceContainer.opaque(0.4),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.subtitles_rounded,
                                      size: 16, color: theme.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AnymeXText(
                                      s.label ?? s.file ?? 'Unknown',
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: theme.onSurface),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      const SizedBox(height: 16),
                      AnymeXText(
                        context.l10n.audioTracksCount(audios.length),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: theme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (audios.isEmpty)
                        AnymeXText(
                          context.l10n.noAudioTracksAvailable,
                          style: TextStyle(
                              fontSize: 12, color: theme.onSurface.opaque(0.5)),
                        )
                      else
                        ...audios.map((a) => Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: theme.surfaceContainer.opaque(0.4),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.audiotrack_rounded,
                                      size: 16, color: theme.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AnymeXText(
                                      a.label ?? a.file ?? 'Unknown',
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: theme.onSurface),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
