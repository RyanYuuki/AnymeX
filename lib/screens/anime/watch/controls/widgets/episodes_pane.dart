import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:anymex/controllers/services/torrent/torrent_service.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex_extension_runtime_bridge/Engines/TorrentEngine/Models/TorrentInfo.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/watch_settings_pane.dart';
import 'package:anymex/screens/anime/widgets/episode/episode_style_registry.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

class EpisodeSidePane extends StatefulWidget {
  final Widget child;
  final Duration animationDuration;
  final Curve animationCurve;
  final Color? backgroundColor;
  final Color? shadowColor;
  final bool isVisible;
  final VoidCallback? onOverlayTap;

  const EpisodeSidePane({
    super.key,
    required this.child,
    required this.isVisible,
    this.animationDuration = const Duration(milliseconds: 300),
    this.animationCurve = Curves.easeOutCubic,
    this.backgroundColor,
    this.shadowColor,
    this.onOverlayTap,
  });

  @override
  State<EpisodeSidePane> createState() => _EpisodeSidePaneState();
}

class _EpisodeSidePaneState extends State<EpisodeSidePane>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _overlayAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: widget.animationDuration,
      vsync: this,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: widget.animationCurve,
    ));

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    ));

    _overlayAnimation = Tween<double>(
      begin: 0.0,
      end: 0.5,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    ));

    if (widget.isVisible) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(EpisodeSidePane oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isVisible != oldWidget.isVisible) {
      if (widget.isVisible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isDesktop = !Platform.isAndroid && !Platform.isIOS;
    final panelWidth = size.width * (isDesktop ? 0.4 : 0.6);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (_controller.isDismissed && !widget.isVisible) {
          return const SizedBox.shrink();
        }
        return Visibility(
          visible: _controller.value > 0 || widget.isVisible,
          child: Stack(
            children: [
              GestureDetector(
                onTap: widget.onOverlayTap,
                child: Container(
                  width: double.infinity,
                  height: double.infinity,
                  color: context.theme.colorScheme.scrim
                      .withValues(alpha: _overlayAnimation.value),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AnymeXTitleBar.isFullScreen,
                builder: (context, isFullScreen, child) {
                  final topInset = (isDesktop && !isFullScreen) ? 44.0 : 0.0;
                  return Positioned(
                    right: 0,
                    top: topInset,
                    bottom: 0,
                    child: child!,
                  );
                },
                child: SlideTransition(
                  position: _slideAnimation,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: Container(
                      width: panelWidth,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        color: widget.backgroundColor ??
                            context.theme.colorScheme.surfaceContainer
                                .withValues(alpha: 0.82),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(24),
                          bottomLeft: Radius.circular(24),
                        ),
                        border: Border(
                          left: BorderSide(
                            color: context.theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.2),
                            width: 1.0,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: widget.shadowColor ??
                                context.theme.colorScheme.shadow
                                    .withValues(alpha: 0.3),
                            blurRadius: 20,
                            offset: const Offset(-4, 0),
                          ),
                          BoxShadow(
                            color: context.theme.colorScheme.primary
                                .withValues(alpha: 0.1),
                            blurRadius: 30,
                            offset: const Offset(-8, 0),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(24),
                          bottomLeft: Radius.circular(24),
                        ),
                        child: _controller.status == AnimationStatus.completed
                            ? BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 16.0,
                                  sigmaY: 16.0,
                                ),
                                child: widget.child,
                              )
                            : widget.child,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class EpisodesPane extends StatefulWidget {
  final PlayerController controller;

  const EpisodesPane({
    super.key,
    required this.controller,
  });

  @override
  State<EpisodesPane> createState() => _EpisodesPaneState();
}

class _EpisodesPaneState extends State<EpisodesPane> {
  final ScrollController _scrollController = ScrollController();
  GlobalKey _currentEpisodeKey = GlobalKey();
  int _selectedChunkIndex = 0;
  bool _initializedForOpen = false;
  bool _isDescending = false;
  String? _lastScrollSignature;
  int _scrollGeneration = 0;

  PlayerController get controller => widget.controller;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _closePane() {
    controller.isEpisodePaneOpened.value = false;
  }

  void _scheduleScrollToCurrent({
    required int targetIndex,
    required int totalCount,
    required bool isGrid,
    required double estimatedItemHeight,
    required bool animate,
    int attempt = 0,
    int? generation,
  }) {
    final activeGen = generation ?? ++_scrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          activeGen != _scrollGeneration ||
          !controller.isEpisodePaneOpened.value ||
          totalCount <= 0) {
        return;
      }
      if (!_scrollController.hasClients) {
        if (attempt < 5) {
          _scheduleScrollToCurrent(
            targetIndex: targetIndex,
            totalCount: totalCount,
            isGrid: isGrid,
            estimatedItemHeight: estimatedItemHeight,
            animate: animate,
            attempt: attempt + 1,
            generation: activeGen,
          );
        }
        return;
      }

      final targetCtx = _currentEpisodeKey.currentContext;
      if (targetCtx != null && targetCtx.mounted) {
        Scrollable.ensureVisible(
          targetCtx,
          alignment: 0.35,
          duration:
              animate ? const Duration(milliseconds: 260) : Duration.zero,
          curve: Curves.easeOutCubic,
        );
        return;
      }

      final position = _scrollController.position;
      final viewport = position.viewportDimension;
      double estimatedOffset;
      if (isGrid) {
        final isDesktop = !Platform.isAndroid && !Platform.isIOS;
        final panelWidth =
            MediaQuery.sizeOf(context).width * (isDesktop ? 0.4 : 0.6);
        final availableWidth = (panelWidth - 32).clamp(76.0, double.infinity);
        final crossAxisCount =
            ((availableWidth + 10.0) / (76.0 + 10.0)).ceil().clamp(1, 50);
        final row = targetIndex ~/ crossAxisCount;
        estimatedOffset = row * 78.0 - viewport * 0.35;
      } else {
        estimatedOffset = targetIndex * estimatedItemHeight - viewport * 0.35;
      }

      final clamped = estimatedOffset.clamp(0.0, position.maxScrollExtent);
      _scrollController.jumpTo(clamped);

      if (attempt < 3) {
        _scheduleScrollToCurrent(
          targetIndex: targetIndex,
          totalCount: totalCount,
          isGrid: isGrid,
          estimatedItemHeight: estimatedItemHeight,
          animate: false,
          attempt: attempt + 1,
          generation: activeGen,
        );
      }
    });
  }

  int _findChunkIndexForCurrent(
    List<List<Episode>> chunkedEpisodes,
    Episode current,
  ) {
    for (var i = 1; i < chunkedEpisodes.length; i++) {
      final found = chunkedEpisodes[i].any((e) =>
          controller.isOffline.value
              ? e.link == controller.selectedVideo.value?.url
              : e.isSameEpisode(current));
      if (found) return i;
    }
    return 0;
  }

  Widget _buildDropdownPill({
    required BuildContext context,
    required String label,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.outline.opaque(0.12, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnymeXText(
            label,
            size: 12.5,
            variant: TextVariant.semiBold,
            color: colors.onSurface,
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    var i = 0;
    var size = bytes.toDouble();
    while (size >= 1024 && i < suffixes.length - 1) {
      size /= 1024;
      i++;
    }
    return '${size.toStringAsFixed(1)} ${suffixes[i]}';
  }

  Widget _buildTorrentFileTile(
    BuildContext context,
    TorrentFileStat file,
    int index,
    int? activeFileId,
  ) {
    final currentStyle = EpisodeStyleRegistry.activeStyle;
    final isSelected = activeFileId == file.id;
    final sizeLabel = _formatFileSize(file.length);
    final episode = Episode(
      number: '${index + 1}',
      title: p.basenameWithoutExtension(file.path),
      link: file.path,
      source: 'torrent',
      desc: sizeLabel.isNotEmpty ? sizeLabel : null,
    );

    return currentStyle.builder(
      context,
      episode,
      isSelected,
      false,
      0.0,
      controller.anilistData,
      () => controller.switchTorrentFile(file),
      null,
    );
  }

  Widget _buildTorrentFileCollection(
    BuildContext context,
    List<TorrentFileStat> files,
    int? activeFileId, {
    required bool nested,
  }) {
    final currentStyle = EpisodeStyleRegistry.activeStyle;
    if (currentStyle.isGrid) {
      final crossAxisCount = getResponsiveCrossAxisCount(
        context,
        baseColumns: 3,
        maxColumns: 6,
        mobileItemWidth: 76,
        tabletItemWidth: 76,
        desktopItemWidth: 76,
      );
      const extent = 68.0;
      if (nested) {
        final rows = <Widget>[];
        for (var i = 0; i < files.length; i += crossAxisCount) {
          final children = <Widget>[];
          for (var j = 0; j < crossAxisCount; j++) {
            final idx = i + j;
            if (j > 0) {
              children.add(const SizedBox(width: 10));
            }
            children.add(
              Expanded(
                child: idx < files.length
                    ? SizedBox(
                        height: extent,
                        child: _buildTorrentFileTile(
                          context,
                          files[idx],
                          idx,
                          activeFileId,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            );
          }
          rows.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: children),
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: rows,
        );
      }

      return GridView.builder(
        key: const PageStorageKey<String>('torrent_files_grid'),
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: extent,
        ),
        itemCount: files.length,
        itemBuilder: (context, index) => _buildTorrentFileTile(
          context,
          files[index],
          index,
          activeFileId,
        ),
      );
    }

    if (nested) {
      return Column(
        children: List.generate(
          files.length,
          (index) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTorrentFileTile(
              context,
              files[index],
              index,
              activeFileId,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      key: const PageStorageKey<String>('torrent_files_list'),
      padding: const EdgeInsets.all(16),
      itemCount: files.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _buildTorrentFileTile(
          context,
          files[index],
          index,
          activeFileId,
        ),
      ),
    );
  }

  Widget _buildTorrentFolderList(
    BuildContext context,
    List<TorrentFileStat> torrentFiles,
  ) {
    final colors = context.theme.colorScheme;
    final activeFileId = controller.currentTorrentFile.value?.id;
    final splitPaths = torrentFiles
        .map((f) => f.path
            .split(RegExp(r'[/\\]'))
            .where((part) => part.isNotEmpty)
            .toList())
        .toList();

    var commonPrefixLength = 0;
    if (splitPaths.isNotEmpty && splitPaths.every((parts) => parts.length > 1)) {
      final first = splitPaths.first;
      while (commonPrefixLength < first.length - 1) {
        final segment = first[commonPrefixLength];
        final allMatch = splitPaths.every(
          (parts) =>
              parts.length - 1 > commonPrefixLength &&
              parts[commonPrefixLength] == segment,
        );
        if (!allMatch) break;
        commonPrefixLength++;
      }
    }

    final folders = <String, List<TorrentFileStat>>{};
    final rootFiles = <TorrentFileStat>[];

    for (var i = 0; i < torrentFiles.length; i++) {
      final file = torrentFiles[i];
      final relativeParts = splitPaths[i].sublist(commonPrefixLength);
      if (relativeParts.length <= 1) {
        rootFiles.add(file);
      } else {
        final folderName =
            relativeParts.sublist(0, relativeParts.length - 1).join(' / ');
        folders.putIfAbsent(folderName, () => []).add(file);
      }
    }

    if (folders.isEmpty) {
      return _buildTorrentFileCollection(
        context,
        torrentFiles,
        activeFileId,
        nested: false,
      );
    }

    final entries = <Widget>[
      ...folders.entries.map((entry) {
        final folderFiles = entry.value;
        final containsActive =
            folderFiles.any((file) => file.id == activeFileId);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
              ),
              child: ExpansionTile(
                key: PageStorageKey<String>('torrent_folder_${entry.key}'),
                initiallyExpanded: containsActive,
                maintainState: false,
                backgroundColor:
                    colors.surfaceContainerHigh.withValues(alpha: 0.55),
                collapsedBackgroundColor:
                    colors.surfaceContainerHigh.withValues(alpha: 0.35),
                tilePadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                childrenPadding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                leading: Icon(
                  containsActive
                      ? Icons.folder_open_rounded
                      : Icons.folder_rounded,
                  color: containsActive
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                title: AnymeXText(
                  entry.key,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  variant: TextVariant.semiBold,
                  size: 14,
                  color: containsActive ? colors.primary : colors.onSurface,
                ),
                subtitle: AnymeXText(
                  '${folderFiles.length} ${folderFiles.length == 1 ? 'file' : 'files'}',
                  size: 12,
                  color: colors.onSurfaceVariant,
                ),
                children: [
                  _buildTorrentFileCollection(
                    context,
                    folderFiles,
                    activeFileId,
                    nested: true,
                  ),
                ],
              ),
            ),
          ),
        );
      }),
      if (rootFiles.isNotEmpty)
        _buildTorrentFileCollection(
          context,
          rootFiles,
          activeFileId,
          nested: true,
        ),
    ];

    return ListView(
      key: const PageStorageKey<String>('torrent_folders_list'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: entries,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() => EpisodeSidePane(
          isVisible: controller.isEpisodePaneOpened.value,
          onOverlayTap: _closePane,
          child: WatchSettingsPane(
            title: context.l10n.episodes,
            onClose: _closePane,
            child: Obx(() {
              final _ = controller.episodeListVersion.value;
              final torrentFiles = TorrentService.instance.activeTorrentFiles;
              final isTorrentPlaylist =
                  controller.currentTorrentFile.value != null &&
                      controller.episodeList.length <= 1 &&
                      torrentFiles.length > 1;
              if (isTorrentPlaylist) {
                return _buildTorrentFolderList(context, torrentFiles);
              }
              if (controller.episodeList.isEmpty) {
                return const SizedBox.shrink();
              }
              final currentStyle = EpisodeStyleRegistry.activeStyle;
              final currentDetailMode = settingsController.entryTileMode;
              final allEpisodes = controller.episodeList;
              final chunkSize = calculateChunkSize(allEpisodes);
              final chunkedEpisodes = chunkEpisodes(allEpisodes, chunkSize);
              final isOpen = controller.isEpisodePaneOpened.value;

              if (!isOpen) {
                _initializedForOpen = false;
                _lastScrollSignature = null;
              } else if (!_initializedForOpen && chunkedEpisodes.isNotEmpty) {
                _initializedForOpen = true;
                _selectedChunkIndex = _findChunkIndexForCurrent(
                  chunkedEpisodes,
                  controller.currentEpisode.value,
                );
              }

              final safeChunkIndex = chunkedEpisodes.isNotEmpty
                  ? _selectedChunkIndex.clamp(0, chunkedEpisodes.length - 1)
                  : 0;
              final rawEpisodes = chunkedEpisodes.isNotEmpty
                  ? chunkedEpisodes[safeChunkIndex]
                  : allEpisodes;
              final episodes =
                  _isDescending ? rawEpisodes.reversed.toList() : rawEpisodes;

              final matchedIndex = episodes.indexWhere((e) =>
                  controller.isOffline.value
                      ? e.link == controller.selectedVideo.value?.url
                      : e.isSameEpisode(controller.currentEpisode.value));
              final hasCurrentInView = matchedIndex >= 0;
              final initialIndex = hasCurrentInView ? matchedIndex : 0;

              final double estimatedItemHeight =
                  currentDetailMode == MediaEntryTileMode.minimal.name
                      ? 72.0
                      : currentDetailMode == MediaEntryTileMode.simple.name
                          ? 96.0
                          : 120.0;

              final currentKeyId = controller.isOffline.value
                  ? (controller.selectedVideo.value?.url ?? '')
                  : '${controller.currentEpisode.value.number}_${controller.currentEpisode.value.link ?? ''}';
              final scrollSignature =
                  '$isOpen|$currentKeyId|$safeChunkIndex|$_isDescending|${currentStyle.id}|$currentDetailMode|${controller.episodeListVersion.value}';

              if (isOpen && scrollSignature != _lastScrollSignature) {
                final hadPrevious = _lastScrollSignature != null;
                _lastScrollSignature = scrollSignature;
                _currentEpisodeKey = GlobalKey();
                if (hasCurrentInView) {
                  _scheduleScrollToCurrent(
                    targetIndex: initialIndex,
                    totalCount: episodes.length,
                    isGrid: currentStyle.isGrid,
                    estimatedItemHeight: estimatedItemHeight,
                    animate: hadPrevious,
                  );
                }
              }

              final Widget listWidget;
              if (currentStyle.isGrid) {
                listWidget = GridView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  gridDelegate: buildMediaEntryGridDelegate(context),
                  itemCount: episodes.length,
                  itemBuilder: (context, index) {
                    final episode = episodes[index];
                    final isSelected = controller.isOffline.value
                        ? episode.link == controller.selectedVideo.value?.url
                        : episode.isSameEpisode(
                            controller.currentEpisode.value);
                    final watchedEpisodes = controller.offlineStorage
                        .getAnimeById(controller.anilistData.id)
                        ?.watchedEpisodes;
                    final isWatched = (watchedEpisodes ?? [])
                        .any((e) => e.isSameEpisode(episode));

                    double progress = 0.0;
                    if (watchedEpisodes != null) {
                      final matching = watchedEpisodes.firstWhereOrNull(
                          (e) => e.isSameEpisode(episode));
                      if (matching != null &&
                          matching.durationInMilliseconds != null &&
                          matching.durationInMilliseconds! > 0) {
                        progress = (matching.timeStampInMilliseconds ?? 0) /
                            matching.durationInMilliseconds!;
                      }
                    }

                    final tile = currentStyle.builder(
                      context,
                      episode,
                      isSelected,
                      isWatched,
                      progress,
                      controller.anilistData,
                      () => controller.changeEpisode(episode),
                      null,
                    );
                    if (hasCurrentInView && index == initialIndex) {
                      return KeyedSubtree(
                        key: _currentEpisodeKey,
                        child: tile,
                      );
                    }
                    return tile;
                  },
                );
              } else {
                listWidget = ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: episodes.length,
                  itemBuilder: (context, index) {
                    final episode = episodes[index];
                    final isSelected = controller.isOffline.value
                        ? episode.link == controller.selectedVideo.value?.url
                        : episode.isSameEpisode(
                            controller.currentEpisode.value);
                    final watchedEpisodes = controller.offlineStorage
                        .getAnimeById(controller.anilistData.id)
                        ?.watchedEpisodes;
                    final isWatched = (watchedEpisodes ?? [])
                        .any((e) => e.isSameEpisode(episode));

                    double progress = 0.0;
                    if (watchedEpisodes != null) {
                      final matching = watchedEpisodes.firstWhereOrNull(
                          (e) => e.isSameEpisode(episode));
                      if (matching != null &&
                          matching.durationInMilliseconds != null &&
                          matching.durationInMilliseconds! > 0) {
                        progress = (matching.timeStampInMilliseconds ?? 0) /
                            matching.durationInMilliseconds!;
                      }
                    }

                    final isLast = index == episodes.length - 1;
                    final tile = Padding(
                      padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
                      child: currentStyle.builder(
                        context,
                        episode,
                        isSelected,
                        isWatched,
                        progress,
                        controller.anilistData,
                        () => controller.changeEpisode(episode),
                        null,
                        isFirst: index == 0,
                        isLast: isLast,
                      ),
                    );
                    if (hasCurrentInView && index == initialIndex) {
                      return KeyedSubtree(
                        key: _currentEpisodeKey,
                        child: tile,
                      );
                    }
                    return tile;
                  },
                );
              }

              if (chunkedEpisodes.isEmpty) {
                return listWidget;
              }

              final chunkLabel = safeChunkIndex == 0
                  ? context.l10n.all
                  : context.l10n.epRange(
                      formatEpisodeNumberLabel(
                          chunkedEpisodes[safeChunkIndex].first.number),
                      formatEpisodeNumberLabel(
                          chunkedEpisodes[safeChunkIndex].last.number),
                    );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          AnymeXPopupMenuButton<int>(
                            title: context.l10n.episodeRange,
                            theme: Theme.of(context),
                            items: List.generate(chunkedEpisodes.length,
                                (index) {
                              final isSelected = safeChunkIndex == index;
                              final label = index == 0
                                  ? context.l10n
                                      .allWithCount('${allEpisodes.length}')
                                  : context.l10n.epRangeWithCount(
                                      formatEpisodeNumberLabel(
                                          chunkedEpisodes[index].first.number),
                                      formatEpisodeNumberLabel(
                                          chunkedEpisodes[index].last.number),
                                      '${chunkedEpisodes[index].length}',
                                    );
                              return AnymeXMenuItem<int>(
                                title: label,
                                value: index,
                                trailing: isSelected
                                    ? Icon(Icons.check_rounded,
                                        size: 16,
                                        color: context.colors.primary)
                                    : null,
                                color:
                                    isSelected ? context.colors.primary : null,
                                onTap: () {
                                  if (_selectedChunkIndex != index) {
                                    setState(() => _selectedChunkIndex = index);
                                  }
                                },
                              );
                            }),
                            child: _buildDropdownPill(
                              context: context,
                              label: chunkLabel,
                            ),
                          ),
                          const SizedBox(width: 8),
                          AnymeXPopupMenuButton<bool>(
                            title: 'Order',
                            theme: Theme.of(context),
                            items: [
                              AnymeXMenuItem<bool>(
                                title: 'Ascending',
                                value: false,
                                leadingIcon: Icons.arrow_upward_rounded,
                                trailing: !_isDescending
                                    ? Icon(Icons.check_rounded,
                                        size: 16,
                                        color: context.colors.primary)
                                    : null,
                                color: !_isDescending
                                    ? context.colors.primary
                                    : null,
                                onTap: () {
                                  if (_isDescending) {
                                    setState(() => _isDescending = false);
                                  }
                                },
                              ),
                              AnymeXMenuItem<bool>(
                                title: 'Descending',
                                value: true,
                                leadingIcon: Icons.arrow_downward_rounded,
                                trailing: _isDescending
                                    ? Icon(Icons.check_rounded,
                                        size: 16,
                                        color: context.colors.primary)
                                    : null,
                                color: _isDescending
                                    ? context.colors.primary
                                    : null,
                                onTap: () {
                                  if (!_isDescending) {
                                    setState(() => _isDescending = true);
                                  }
                                },
                              ),
                            ],
                            child: _buildDropdownPill(
                              context: context,
                              label: _isDescending ? 'Descending' : 'Ascending',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Obx(() {
                            final activeTheme = MediaEntryTileTheme.fromId(
                              EpisodeStyleRegistry.currentStyleId.value,
                            );
                            final activeMode = MediaEntryTileMode.fromId(
                              settingsController.entryTileMode,
                            );
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (activeTheme != MediaEntryTileTheme.grid) ...[
                                  AnymeXPopupMenuButton<MediaEntryTileMode>(
                                    title: 'Detail Mode',
                                    theme: Theme.of(context),
                                    items: MediaEntryTileMode.values.map((mode) {
                                      final isSelected = activeMode == mode;
                                      return AnymeXMenuItem<MediaEntryTileMode>(
                                        title: mode.displayName,
                                        value: mode,
                                        trailing: isSelected
                                            ? Icon(Icons.check_rounded,
                                                size: 16,
                                                color: context.colors.primary)
                                            : null,
                                        color: isSelected
                                            ? context.colors.primary
                                            : null,
                                        onTap: () {
                                          settingsController.entryTileMode =
                                              mode.name;
                                        },
                                      );
                                    }).toList(),
                                    child: _buildDropdownPill(
                                      context: context,
                                      label: activeMode.displayName,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                AnymeXPopupMenuButton<MediaEntryTileTheme>(
                                  title: context.l10n.layoutStyle,
                                  theme: Theme.of(context),
                                  items:
                                      MediaEntryTileTheme.values.map((theme) {
                                    final isSelected = activeTheme == theme;
                                    return AnymeXMenuItem<MediaEntryTileTheme>(
                                      title: theme.displayName,
                                      value: theme,
                                      trailing: isSelected
                                          ? Icon(Icons.check_rounded,
                                              size: 16,
                                              color: context.colors.primary)
                                          : null,
                                      color: isSelected
                                          ? context.colors.primary
                                          : null,
                                      onTap: () {
                                        EpisodeStyleRegistry.setStyle(
                                            theme.name);
                                      },
                                    );
                                  }).toList(),
                                  child: _buildDropdownPill(
                                    context: context,
                                    label: activeTheme.displayName,
                                  ),
                                ),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: listWidget),
                ],
              );
            }),
          ),
        ));
  }
}
