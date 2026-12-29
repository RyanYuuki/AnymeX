import 'dart:io';
import 'dart:ui';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/downloads/widgets/downloaded_watch_page.dart';
import 'package:anymex/screens/downloads/widgets/track_sheet.dart';
import 'package:anymex/screens/downloads/widgets/video_thumbnail_widget.dart';
import 'package:anymex/screens/manga/reading_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

class DownloadedMediaView extends StatefulWidget {
  final DownloadedMediaSummary summary;
  const DownloadedMediaView({super.key, required this.summary});

  @override
  State<DownloadedMediaView> createState() => _DownloadedMediaViewState();
}

class _DownloadedMediaViewState extends State<DownloadedMediaView> {
  DownloadedMediaMeta? _meta;
  DownloadedMangaMeta? _mangaMeta;
  final downloadController = Get.find<DownloadController>();

  DownloadedMediaSummary get _currentSummary =>
      downloadController.downloadedMedia.firstWhereOrNull((s) =>
          s.folderName == widget.summary.folderName &&
          s.extensionName == widget.summary.extensionName &&
          s.mediaType == widget.summary.mediaType) ??
      downloadController.downloadedMedia.firstWhereOrNull((s) =>
          s.folderName == widget.summary.folderName &&
          s.mediaType == widget.summary.mediaType) ??
      widget.summary;

  bool get _isManga => _currentSummary.mediaType == 'Manga';

  String get _displaySourceName {
    final summaryExt = _currentSummary.extensionName.trim();
    if (summaryExt.isNotEmpty && summaryExt.toLowerCase() != 'anymex') {
      return summaryExt;
    }
    if (_isManga) {
      final fromChapter = _mangaMeta?.chapters
          .map((c) => c.chapter.sourceName?.trim() ?? '')
          .where((s) => s.isNotEmpty)
          .firstOrNull;
      if (fromChapter != null) return fromChapter;
    } else {
      final fromEpisode = _meta?.episodes
          .map((e) => e.episode.source?.trim() ?? '')
          .where((s) => s.isNotEmpty)
          .firstOrNull;
      if (fromEpisode != null) return fromEpisode;
    }
    return summaryExt;
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_isManga) {
      final fresh = await downloadController.getMangaMeta(
        _currentSummary.extensionName,
        _currentSummary.folderName,
      );
      if (mounted) setState(() => _mangaMeta = fresh);
    } else {
      final fresh = await downloadController.getMediaMeta(
        _currentSummary.extensionName,
        _currentSummary.folderName,
      );
      if (mounted) setState(() => _meta = fresh);
    }
  }

  String _relativeTime(int epochMs) {
    if (epochMs == 0) return 'Unknown';
    final diff =
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(epochMs));
    if (diff.inMinutes < 1) return Get.context!.l10n.justNow;
    if (diff.inHours < 1) {
      return Get.context!.l10n.minutesAgoShort('${diff.inMinutes}');
    }
    if (diff.inDays < 1) {
      return Get.context!.l10n.hoursAgoShort('${diff.inHours}');
    }
    if (diff.inDays == 1) return Get.context!.l10n.yesterdayLabel;
    if (diff.inDays < 7) {
      return Get.context!.l10n.daysAgoShort('${diff.inDays}');
    }
    return Get.context!.l10n.weeksAgoShort('${diff.inDays ~/ 7}');
  }

  void _showLoadingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: Theme.of(ctx).colorScheme.surfaceContainer,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AnymeXProgressIndicator(),
                const SizedBox(width: 20),
                Expanded(
                  child: AnymeXText(
                    message,
                    size: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteEpisodeDialog(
      BuildContext context, DownloadedEpisodeMeta ep) {
    AnymeXDialog(
      title: context.l10n.deleteEpisodeQuestion,
      message:
          context.l10n.episodeNumber(ep.number),
      onConfirm: () async {
        _showLoadingDialog(context, context.l10n.deletingEpisodeEllipsis);
        try {
          await downloadController.deleteEpisode(
            _currentSummary.extensionName,
            _currentSummary.folderName,
            ep.number,
            ep.sortMap,
          );
          await _refresh();
        } catch (e) {
          snackBar(Get.context!.l10n.failedToDeleteEpisode);
        } finally {
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        }
      },
    ).show(context);
  }

  void _showDeleteChapterDialog(
      BuildContext context, DownloadedChapterMeta ch) {
    final display = ch.displayTitle;
    AnymeXDialog(
      title: context.l10n.deleteChapterQuestion,
      message: context.l10n.willBePermanentlyRemovedFromYour(display.toString()),
      onConfirm: () async {
        _showLoadingDialog(context, context.l10n.deletingChapterEllipsis);
        try {
          await downloadController.deleteChapter(
            _currentSummary.extensionName,
            _currentSummary.folderName,
            ch.chapter.number,
          );
          await _refresh();
        } catch (e) {
          snackBar(Get.context!.l10n.failedToDeleteChapter);
        } finally {
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        }
      },
    ).show(context);
  }

  void _showDeleteAllDialog(BuildContext context) {
    final count = _isManga
        ? (_mangaMeta?.chapters.length ?? 0)
        : (_meta?.episodes.length ?? 0);
    AnymeXDialog(
      title: _isManga
          ? context.l10n.deleteAllChaptersQuestion
          : context.l10n.deleteAllEpisodesQuestion,
      message:
          '"${widget.summary.title}" — ${_isManga ? context.l10n.chaptersCountRemoved(count) : context.l10n.episodesCountRemoved(count)}',
      onConfirm: () async {
        _showLoadingDialog(
            context,
            _isManga
                ? context.l10n.deletingMangaEllipsis
                : context.l10n.deletingAnimeEllipsis);
        try {
          await downloadController.deleteMedia(
              _currentSummary.extensionName, _currentSummary.folderName,
              mediaType: _currentSummary.mediaType);
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
            Navigator.of(this.context).pop();
          }
        } catch (e) {
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
            snackBar(context.l10n.failedToDeleteMedia);
          }
        }
      },
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final summary = _currentSummary;
    final hasPoster = summary.poster != null && summary.poster!.isNotEmpty;
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final isLoading = _isManga ? _mangaMeta == null : _meta == null;
    final isEmpty = _isManga
        ? (_mangaMeta?.chapters.isEmpty ?? true)
        : (_meta?.episodes.isEmpty ?? true);
    final itemCount =
        _isManga ? _mangaMeta?.chapters.length ?? 0 : _meta?.episodes.length ?? 0;

    return AnymeXScaffold(
      disabled: true,
      extendBehindTitleBar: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: theme.surface),
          ),
          if (hasPoster)
            Positioned.fill(
              child: RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                  child: AnymeXImage(
                    imageUrl: summary.poster!,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    radius: 0,
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.4, 0.85, 1.0],
                  colors: [
                    theme.surface.withValues(alpha: 0.62),
                    theme.surface.withValues(alpha: 0.78),
                    theme.surface.withValues(alpha: 0.94),
                    theme.surface,
                  ],
                ),
              ),
            ),
          ),
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _buildHero(context, theme),
              ),
              SliverToBoxAdapter(
                child: _buildSectionHeader(theme),
              ),
              if (isLoading)
                const SliverToBoxAdapter(
                  child: SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (isEmpty)
                SliverToBoxAdapter(
                  child: _buildEmptyState(theme),
                )
              else if (isDesktop)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 480,
                      mainAxisExtent: 106,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildItemTile(context, theme, index),
                      childCount: itemCount,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  sliver: SliverList.separated(
                    itemCount: itemCount,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        _buildItemTile(context, theme, index),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItemTile(BuildContext context, ColorScheme theme, int index) {
    if (_isManga) {
      final ch = _mangaMeta!.chapters[index];
      return _buildChapterTile(
        context: context,
        theme: theme,
        chapter: ch,
        relativeTime: _relativeTime(ch.downloadedAt),
        onPlay: () => _playChapter(ch),
        onDelete: () => _showDeleteChapterDialog(context, ch),
      );
    }
    final ep = _meta!.episodes[index];
    return _buildEpisodeTile(
      context: context,
      theme: theme,
      episode: ep,
      relativeTime: _relativeTime(ep.downloadedAt),
      onPlay: () => _playEpisode(ep),
      onDelete: () => _showDeleteEpisodeDialog(context, ep),
    );
  }

  ({String label, String subtitle, IconData icon, VoidCallback onTap})?
      _resolveContinueAction() {
    if (_isManga) {
      if (_mangaMeta == null || _mangaMeta!.chapters.isEmpty) return null;
      final chapters = _mangaMeta!.chapters;
      final offlineStorage = Get.find<OfflineStorageController>();
      final offlineManga =
          offlineStorage.getMangaById(widget.summary.folderName);
      final currentCh = offlineManga?.currentChapter;

      DownloadedChapterMeta? target;
      if (currentCh != null) {
        final matchIdx = chapters.indexWhere((c) =>
            (c.chapter.number != null &&
                c.chapter.number == currentCh.number) ||
            (c.chapter.link != null &&
                c.chapter.link!.isNotEmpty &&
                c.chapter.link == currentCh.link));
        if (matchIdx != -1) {
          final matched = chapters[matchIdx];
          final page = currentCh.pageNumber ?? matched.chapter.pageNumber ?? 0;
          final total = currentCh.totalPages ?? matched.chapter.totalPages ?? 0;
          final isComplete = total > 0 && page >= total;
          if (isComplete && matchIdx + 1 < chapters.length) {
            target = chapters[matchIdx + 1];
          } else {
            target = matched;
          }
        }
      }

      if (target == null) {
        final readChapters = chapters.where((c) {
          final lastRead = c.chapter.lastReadTime ?? 0;
          final page = c.chapter.pageNumber ?? 0;
          return lastRead > 0 || page > 0;
        }).toList();

        if (readChapters.isNotEmpty) {
          readChapters.sort((a, b) => (b.chapter.lastReadTime ?? 0)
              .compareTo(a.chapter.lastReadTime ?? 0));
          final latestRead = readChapters.first;
          final latestIdx = chapters.indexOf(latestRead);
          final page = latestRead.chapter.pageNumber ?? 0;
          final total = latestRead.chapter.totalPages ?? 0;
          final isComplete = total > 0 && page >= total;
          if (isComplete && latestIdx + 1 < chapters.length) {
            target = chapters[latestIdx + 1];
          } else {
            target = latestRead;
          }
        }
      }

      target ??= chapters.first;

      return (
        label: context.l10n.continueReading,
        subtitle: target.displayTitle,
        icon: HugeIcons.strokeRoundedBookOpen01,
        onTap: () => _playChapter(target!),
      );
    }

    if (_meta == null || _meta!.episodes.isEmpty) return null;

    final inProgress = _meta!.episodes.where((ep) {
      final ts = ep.episode.timeStampInMilliseconds;
      final dur = ep.episode.durationInMilliseconds;
      if (ts == null || dur == null || dur <= 0) return false;
      final ratio = ts / dur;
      return ratio > 0.01 && ratio < 0.9;
    }).toList();

    DownloadedEpisodeMeta? target;
    if (inProgress.isNotEmpty) {
      inProgress.sort((a, b) => (b.episode.lastWatchedTime ?? 0)
          .compareTo(a.episode.lastWatchedTime ?? 0));
      target = inProgress.first;
    } else {
      final unwatched = _meta!.episodes.where((ep) {
        final ts = ep.episode.timeStampInMilliseconds;
        final dur = ep.episode.durationInMilliseconds;
        if (ts == null || dur == null || dur <= 0) return true;
        return (ts / dur) < 0.9;
      }).toList();
      if (unwatched.isNotEmpty) target = unwatched.first;
    }

    target ??= _meta!.episodes.first;

    final ts = target.episode.timeStampInMilliseconds;
    final dur = target.episode.durationInMilliseconds;
    String subtitle = target.displayId;
    if (ts != null && dur != null && dur > 0 && ts > 0) {
      final leftMs = (dur - ts).clamp(0, dur);
      final minutes = leftMs ~/ 60000;
      if (minutes > 0) {
        subtitle += context.l10n.minutesLeftSuffix('$minutes');
      }
    }

    return (
      label: context.l10n.continueWatching,
      subtitle: subtitle,
      icon: Icons.play_arrow_rounded,
      onTap: () => _playEpisode(target!),
    );
  }

  Future<void> _playEpisode(DownloadedEpisodeMeta ep) async {
    await navigate(() => DownloadedWatchPage(
          episode: ep,
          allEpisodes: _meta!.episodes,
          meta: _meta!,
          summary: widget.summary,
        ));
    await Future.delayed(const Duration(milliseconds: 300));
    await _refresh();
    await _syncBoundTrackersAfterPlay();
  }

  Future<void> _playChapter(DownloadedChapterMeta ch) async {
    final media = Media.fromOfflineMedia(
      OfflineMedia(
        mediaId: widget.summary.folderName,
        name: widget.summary.title,
        poster: widget.summary.poster,
      ),
      ItemType.manga,
    );

    final chapterList = _mangaMeta!.chapters.map((meta) {
      final baseChapter = meta.chapter;
      baseChapter.localPath = meta.imageDir;
      if (baseChapter.link == null || baseChapter.link!.isEmpty) {
        baseChapter.link = meta.imageDir;
      }
      return baseChapter;
    }).toList();

    final currentChapter = ch.chapter;
    currentChapter.localPath = ch.imageDir;
    if (currentChapter.link == null || currentChapter.link!.isEmpty) {
      currentChapter.link = ch.imageDir;
    }

    await navigate(() => ReadingPage(
          anilistData: media,
          chapterList: chapterList,
          currentChapter: currentChapter,
          shouldTrack: false,
        ));
    final offlineStorage = Get.find<OfflineStorageController>();
    final updatedManga = offlineStorage.getMangaById(widget.summary.folderName);
    final cur = updatedManga?.currentChapter;
    if (cur != null && cur.number != null) {
      await downloadController.updateChapterProgress(
        _currentSummary.extensionName,
        _currentSummary.folderName,
        cur.number.toString(),
        cur.pageNumber ?? 0,
        cur.totalPages ?? 0,
      );
    }
    await Future.delayed(const Duration(milliseconds: 300));
    await _refresh();
    await _syncBoundTrackersAfterPlay();
  }

  Future<void> _syncBoundTrackersAfterPlay() async {
    try {
      final trackCtrl = Get.find<TrackBindingController>();
      final mediaId = widget.summary.folderName;
      if (!trackCtrl.hasAnyBinding(mediaId)) return;

      int progress = 0;
      final threshold = settingsController.markAsCompleted;
      if (!_isManga && _meta != null) {
        for (final e in _meta!.episodes) {
          final n = int.tryParse(e.number) ?? 0;
          if (n == 0) continue;
          final ts = e.episode.timeStampInMilliseconds ?? 0;
          final dur = e.episode.durationInMilliseconds ?? 0;
          final watched = dur > 0 && ts >= dur * (threshold / 100);
          if (watched && n > progress) progress = n;
        }
      } else if (_isManga && _mangaMeta != null) {
        final offlineStorage = Get.find<OfflineStorageController>();
        final readChs =
            offlineStorage.getMangaById(mediaId)?.readChapters ?? [];
        for (final c in _mangaMeta!.chapters) {
          final num = c.chapter.number;
          if (num == null) continue;
          final isReadLocally = (c.chapter.lastReadTime ?? 0) > 0 ||
              (c.chapter.totalPages != null &&
                  c.chapter.pageNumber != null &&
                  c.chapter.totalPages! > 0 &&
                  c.chapter.pageNumber! >= c.chapter.totalPages!);
          final isReadInDb = readChs.any((r) => r.number == num);
          if ((isReadLocally || isReadInDb) && num.toInt() > progress) {
            progress = num.toInt();
          }
        }
      }

      if (progress <= 0) return;
      await trackCtrl.pushProgress(mediaId, progress, isAnime: !_isManga);
    } catch (e) {
      debugPrint('post-play track sync skipped: $e');
    }
  }

  Widget _buildHero(BuildContext context, ColorScheme theme) {
    final summary = _currentSummary;
    final hasPoster = summary.poster != null && summary.poster!.isNotEmpty;
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final count = _isManga
        ? (_mangaMeta?.chapters.length ?? 0)
        : (_meta?.episodes.length ?? 0);
    final countLabel = _isManga
        ? '$count ${count == 1 ? 'Chapter' : 'Chapters'}'
        : '$count ${count == 1 ? 'Episode' : 'Episodes'}';
    final topPad = MediaQuery.paddingOf(context).top;
    final headerHeight = isDesktop ? (320.0 + topPad) : (topPad + 320.0);
    final posterWidth = isDesktop ? 158.0 : 122.0;
    final posterHeight = isDesktop ? 236.0 : 182.0;
    final posterRadius =
        isDesktop ? 24.multiplyRoundness() : 18.multiplyRoundness();
    final quickActions = _buildQuickActions(context, theme);

    return SizedBox(
      height: headerHeight,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, isDesktop ? 20 : 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: posterWidth,
                      height: posterHeight,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(posterRadius),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(posterRadius),
                        child: hasPoster
                            ? AnymeXImage(
                                imageUrl: summary.poster!,
                                width: posterWidth,
                                height: posterHeight,
                                fit: BoxFit.cover,
                                radius: posterRadius,
                              )
                            : Container(
                                width: posterWidth,
                                height: posterHeight,
                                color: theme.surfaceContainerHighest
                                    .opaque(0.6, iReallyMeanIt: true),
                                child: Icon(
                                  _isManga
                                      ? HugeIcons.strokeRoundedBook02
                                      : HugeIcons.strokeRoundedPlay,
                                  color: theme.onSurfaceVariant,
                                  size: 36,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (_displaySourceName.isNotEmpty)
                                _buildHeroMetaPill(
                                  theme,
                                  _displaySourceName,
                                  icon: Icons.extension_rounded,
                                ),
                              _buildHeroMetaPill(
                                theme,
                                context.l10n.downloaded,
                                dotColor: theme.primary,
                              ),
                              _buildHeroMetaPill(
                                theme,
                                countLabel,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          AnymeXText(
                            summary.title,
                            variant: TextVariant.bold,
                            size: isDesktop ? 30 : 21,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (isDesktop) ...[
                            const SizedBox(height: 12),
                            quickActions,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (!isDesktop) ...[
                  const SizedBox(height: 12),
                  quickActions,
                ],
              ],
            ),
          ),
          Positioned(
            top: topPad + 12,
            left: 16,
            right: 16,
            child: _buildTopBar(context, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildFrostedPill(
    BuildContext context, {
    required BorderRadius borderRadius,
    required Widget child,
    EdgeInsetsGeometry? padding,
    double? width,
    double? height,
  }) {
    final colors = context.colors;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest
                .opaque(0.45, iReallyMeanIt: true),
            borderRadius: borderRadius,
            border: AnymeXBorder.boxBorder(context),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, ColorScheme theme) {
    return Row(
      children: [
        _buildFrostedPill(
          context,
          width: 40,
          height: 40,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.pop(context),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 16,
              color: theme.onSurface,
            ),
          ),
        ),
        const Spacer(),
        _buildFrostedPill(
          context,
          height: 40,
          borderRadius: BorderRadius.circular(20),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _refresh,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: theme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _showDeleteAllDialog(context),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.delete_sweep_rounded,
                    size: 18,
                    color: theme.error,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context, ColorScheme theme) {
    final continueAction = _resolveContinueAction();
    final trackCtrl = Get.find<TrackBindingController>();
    final mediaId = _currentSummary.folderName;

    return Row(
      children: [
        if (continueAction != null) ...[
          Expanded(
            child: _buildActionPill(
              context,
              theme,
              icon: continueAction.icon,
              label: continueAction.label,
              highlighted: true,
              onTap: continueAction.onTap,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Obx(() {
            trackCtrl.bindingsVersion.value;
            trackCtrl.loggedInTrackers();
            final bound = trackCtrl.bindingCount(mediaId);
            final total = trackCtrl.loggedInTrackers().length;
            final label = total == 0
                ? context.l10n.track
                : '${context.l10n.track} ($bound/$total)';
            return _buildActionPill(
              context,
              theme,
              icon: Icons.track_changes_rounded,
              label: label,
              highlighted: false,
              onTap: () async {
                await showTrackSheet(context, summary: _currentSummary);
                if (mounted) setState(() {});
              },
            );
          }),
        ),
      ],
    );
  }

  Widget _buildActionPill(
    BuildContext context,
    ColorScheme theme, {
    required IconData icon,
    required String label,
    required bool highlighted,
    required VoidCallback onTap,
  }) {
    final bg = highlighted
        ? theme.primary.opaque(0.14, iReallyMeanIt: true)
        : theme.onSurface.opaque(0.06, iReallyMeanIt: true);
    final borderColor = highlighted
        ? theme.primary.opaque(0.32, iReallyMeanIt: true)
        : theme.onSurface.opaque(0.14, iReallyMeanIt: true);
    final fg = highlighted ? theme.primary : theme.onSurface;

    return Material(
      color: bg,
      shape: StadiumBorder(
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 8),
                Flexible(
                  child: AnymeXText(
                    label,
                    variant: TextVariant.semiBold,
                    size: 13.5,
                    color: fg,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroMetaPill(
    ColorScheme theme,
    String label, {
    IconData? icon,
    Color? dotColor,
  }) {
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final height = isDesktop ? 36.0 : 32.0;
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 13),
      decoration: BoxDecoration(
        color: theme.onSurface.opaque(0.08, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(
              icon,
              size: isDesktop ? 16 : 14,
              color: theme.primary,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: AnymeXText(
              label,
              variant: TextVariant.semiBold,
              size: isDesktop ? 14 : 12.5,
              color: theme.onSurface,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ColorScheme theme) {
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final count =
        _isManga ? (_mangaMeta?.chapters.length) : (_meta?.episodes.length);
    return Padding(
      padding: EdgeInsets.fromLTRB(isDesktop ? 20 : 16, 12, isDesktop ? 20 : 16, 12),
      child: Row(
        children: [
          AnymeXText(
            _isManga
                ? context.l10n.downloadedChapters
                : context.l10n.downloadedEpisodes,
            variant: TextVariant.bold,
            size: 16,
            color: theme.onSurface,
          ),
          const Spacer(),
          if (count != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: theme.onSurface.opaque(0.08, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(20),
              ),
              child: AnymeXText(
                '$count',
                size: 12,
                variant: TextVariant.bold,
                color: theme.primary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoBadge(ColorScheme theme, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.15), width: 0.5),
      ),
      child: AnymeXText(
        text,
        style: TextStyle(
          color: color.withOpacity(0.85),
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildEpisodeTile({
    required BuildContext context,
    required ColorScheme theme,
    required DownloadedEpisodeMeta episode,
    required String relativeTime,
    required VoidCallback onPlay,
    required VoidCallback onDelete,
  }) {
    final hasThumbnail =
        episode.thumbnail != null && episode.thumbnail!.contains('http');

    final ts = episode.episode.timeStampInMilliseconds;
    final dur = episode.episode.durationInMilliseconds;
    final progress = (ts != null && dur != null && dur > 0)
        ? (ts / dur).clamp(0.0, 1.0)
        : 0.0;
    final isWatched =
        (ts != null && dur != null && dur > 0) && ts >= (dur * 0.9);
    final hasProgress = progress > 0 && !isWatched;

    return Material(
      color: theme.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.outlineVariant.opaque(0.22, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnymexOnTap(
                  onTap: onPlay,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Stack(
                        children: [
                          hasThumbnail
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: AnymeXImage(
                                    imageUrl: episode.thumbnail!,
                                    width: 120,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    radius: 10,
                                  ),
                                )
                              : VideoThumbnailWidget(
                                  videoPath: episode.filePath,
                                  width: 120,
                                  height: 68,
                                  borderRadius: BorderRadius.circular(10),
                                  fallback: Container(
                                    width: 120,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      color: theme.surfaceContainer
                                          .withOpacity(0.5),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Center(
                                      child: AnymeXText(
                                        episode.number,
                                        style: TextStyle(
                                          color:
                                              theme.onSurface.withOpacity(0.3),
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.45),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 6,
                            top: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.75),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: AnymeXText(
                                'EP ${episode.number}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                          if (hasProgress)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: ClipRRect(
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(10),
                                  bottomRight: Radius.circular(10),
                                ),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 3,
                                  backgroundColor:
                                      Colors.white.withOpacity(0.2),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      theme.primary),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnymeXText(
                              episode.title != null && episode.title!.isNotEmpty
                                  ? episode.title!
                                  : 'Episode ${episode.number}',
                              style: TextStyle(
                                color: isWatched
                                    ? theme.onSurface.withOpacity(0.4)
                                    : theme.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: theme.secondary,
                                          borderRadius:
                                              const BorderRadius.horizontal(
                                            left: Radius.circular(8),
                                            right: Radius.circular(5),
                                          ),
                                        ),
                                        child: AnymeXText.semiBold(
                                          relativeTime.toUpperCase(),
                                          size: 9.0,
                                          color: theme.secondary
                                                      .computeLuminance() >
                                                  0.5
                                              ? Colors.black
                                              : Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Flexible(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: theme.tertiary,
                                            borderRadius:
                                                const BorderRadius.horizontal(
                                              left: Radius.circular(5),
                                              right: Radius.circular(8),
                                            ),
                                          ),
                                          child: AnymeXText.semiBold(
                                            (episode.quality ?? 'VIDEO')
                                                .toUpperCase(),
                                            maxLines: 1,
                                            size: 9.0,
                                            color: theme.tertiary
                                                        .computeLuminance() >
                                                    0.5
                                                ? Colors.black
                                                : Colors.white,
                                          ),
                                        ),
                                      )
                                    ],
                                  ),
                                ),
                                if (episode.episode.filler == true) ...[
                                  const SizedBox(width: 6),
                                  _buildInfoBadge(
                                      theme, 'Filler', theme.secondary),
                                ],
                                if (isWatched) ...[
                                  const SizedBox(width: 6),
                                  _buildInfoBadge(
                                      theme, 'Watched', theme.primary),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_rounded, size: 16),
                color: theme.error.withOpacity(0.85),
                onPressed: onDelete,
                style: IconButton.styleFrom(
                  backgroundColor: theme.error.withOpacity(0.06),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(36, 36),
                  side: BorderSide(
                    color: theme.error.withOpacity(0.18),
                    width: 1,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          if (episode.episode.desc != null &&
              episode.episode.desc!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.onSurface.withOpacity(0.04),
                borderRadius: BorderRadius.circular(8),
              ),
              child: AnymeXText(
                episode.episode.desc!,
                style: TextStyle(
                  color: theme.onSurface.withOpacity(0.55),
                  fontSize: 11.5,
                  height: 1.3,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildChapterTile({
    required BuildContext context,
    required ColorScheme theme,
    required DownloadedChapterMeta chapter,
    required String relativeTime,
    required VoidCallback onPlay,
    required VoidCallback onDelete,
  }) {
    File? firstImageFile;
    if (chapter.imageDir.isNotEmpty) {
      try {
        final dir = Directory(chapter.imageDir);
        if (dir.existsSync()) {
          final files = dir
              .listSync()
              .whereType<File>()
              .where((f) =>
                  f.path.endsWith('.jpg') ||
                  f.path.endsWith('.jpeg') ||
                  f.path.endsWith('.png') ||
                  f.path.endsWith('.webp'))
              .toList();
          if (files.isNotEmpty) {
            files.sort((a, b) => a.path.compareTo(b.path));
            firstImageFile = files.first;
          }
        }
      } catch (_) {}
    }

    return Material(
      color: theme.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.outlineVariant.opaque(0.22, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: AnymexOnTap(
                  onTap: onPlay,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 52,
                        height: 76,
                        decoration: BoxDecoration(
                          color: theme.surfaceContainer.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(10),
                          image: firstImageFile != null
                              ? DecorationImage(
                                  image: FileImage(firstImageFile),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: firstImageFile == null
                            ? Center(
                                child: Icon(
                                  HugeIcons.strokeRoundedBook02,
                                  size: 24,
                                  color: theme.primary.withOpacity(0.4),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnymeXText(
                              chapter.displayTitle,
                              style: TextStyle(
                                color: theme.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 2,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: theme.secondary,
                                    borderRadius: const BorderRadius.horizontal(
                                      left: Radius.circular(8),
                                      right: Radius.circular(5),
                                    ),
                                  ),
                                  child: AnymeXText(
                                    relativeTime.toUpperCase(),
                                    style: TextStyle(
                                      fontFamily: 'Linotte',
                                      fontSize: 9.0,
                                      color:
                                          theme.secondary.computeLuminance() >
                                                  0.5
                                              ? Colors.black
                                              : Colors.white,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: theme.tertiary,
                                    borderRadius: const BorderRadius.horizontal(
                                      left: Radius.circular(5),
                                      right: Radius.circular(8),
                                    ),
                                  ),
                                  child: AnymeXText(
                                    context.l10n.pages((chapter.pageCount).toString()),
                                    style: TextStyle(
                                      fontFamily: 'Linotte',
                                      fontSize: 9.0,
                                      color: theme.tertiary.computeLuminance() >
                                              0.5
                                          ? Colors.black
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_rounded, size: 16),
                color: theme.error.withOpacity(0.85),
                onPressed: onDelete,
                style: IconButton.styleFrom(
                  backgroundColor: theme.error.withOpacity(0.06),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(36, 36),
                  side: BorderSide(
                    color: theme.error.withOpacity(0.18),
                    width: 1,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme theme) {
    return SizedBox(
      height: 220,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              HugeIcons.strokeRoundedDownload04,
              size: 36,
              color: theme.onSurface.withOpacity(0.12),
            ),
            const SizedBox(height: 14),
            AnymeXText(
              context.l10n.nothingDownloadedYet,
              style: TextStyle(
                color: theme.onSurface.withOpacity(0.5),
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 4),
            AnymeXText(
              context.l10n.mediaYouDownloadWillAppearHere,
              style: TextStyle(
                color: theme.onSurface.withOpacity(0.28),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
