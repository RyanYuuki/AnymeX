import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/manga/reading_page.dart';
import 'package:anymex/screens/novel/reader/novel_reader.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/animation/widget_animations.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_data.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/downloads/widgets/manga_chapter_download_confirm.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/screens/manga/widgets/track_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

typedef _BatchOption = ({
  String title,
  String subtitle,
  IconData icon,
  bool enabled,
  VoidCallback onTap,
});

class _ChapterTileData {
  final double progressValue;
  final int progressPercentage;
  final bool isRead;
  final bool isSelected;

  const _ChapterTileData({
    required this.progressValue,
    required this.progressPercentage,
    required this.isRead,
    required this.isSelected,
  });
}

_ChapterTileData _computeTileData({
  required Chapter chapter,
  required List<Chapter> allChapters,
  required OfflineMedia? savedMedia,
  required int onlineProgress,
  required bool isLoggedInOnline,
}) {
  final readChaptersList = savedMedia?.readChapters ?? <Chapter>[];
  Chapter? savedChap;
  if (chapter.link != null && chapter.link!.isNotEmpty) {
    savedChap =
        readChaptersList.firstWhereOrNull((c) => c.link == chapter.link);
  }
  savedChap ??=
      readChaptersList.firstWhereOrNull((c) => c.number == chapter.number) ??
          chapter;

  final totalPages = savedChap.totalPages ?? 0;
  final currentPage = savedChap.pageNumber ?? 0;
  final progressValue =
      totalPages > 0 ? (currentPage / totalPages).clamp(0.0, 1.0) : 0.0;
  final progressPercentage = (progressValue * 100).toInt();

  final savedPage = savedChap.pageNumber;
  final savedTotal = savedChap.totalPages;
  final isPageComplete = savedPage != null &&
      savedTotal != null &&
      savedTotal > 0 &&
      (savedPage >= savedTotal ||
          savedPage >= savedTotal - 1 ||
          (savedPage / savedTotal) >= 0.95);

  final isReadInHistory = readChaptersList.any((c) =>
      (c.link != null && c.link!.isNotEmpty && c.link == chapter.link) ||
      (c.number != null && c.number == chapter.number));

  final bool isRead;
  if (isLoggedInOnline) {
    isRead = (chapter.number != null && chapter.number! <= onlineProgress) ||
        isPageComplete ||
        isReadInHistory;
  } else {
    isRead = isPageComplete || isReadInHistory;
  }

  final lastRead = savedMedia?.currentChapter;
  Chapter? continueChapter;
  if (lastRead != null) {
    if (lastRead.link != null && lastRead.link!.isNotEmpty) {
      continueChapter =
          allChapters.firstWhereOrNull((c) => c.link == lastRead.link);
    }
    continueChapter ??=
        allChapters.firstWhereOrNull((c) => c.number == lastRead.number);
  }
  continueChapter ??= allChapters.isNotEmpty ? allChapters.first : null;

  final isSelected = (continueChapter != null &&
          chapter.link != null &&
          chapter.link!.isNotEmpty &&
          continueChapter.link != null &&
          continueChapter.link!.isNotEmpty)
      ? chapter.link == continueChapter.link
      : (chapter.number == continueChapter?.number &&
          chapter.scanlator == continueChapter?.scanlator);

  return _ChapterTileData(
    progressValue: progressValue,
    progressPercentage: progressPercentage,
    isRead: isRead,
    isSelected: isSelected,
  );
}

class ChapterListBuilder extends StatefulWidget {
  final List<Chapter> chapterList;
  final Media? anilistData;
  final RxInt? selectedScanlatorIndex;
  final VoidCallback? onSettingsTap;

  const ChapterListBuilder({
    super.key,
    required this.chapterList,
    required this.anilistData,
    this.selectedScanlatorIndex,
    this.onSettingsTap,
    this.onChapterOpened,
  });

  /// Called when the user opens a chapter, so the details page can keep
  /// the current chapter number in sync.
  final ValueChanged<Chapter>? onChapterOpened;

  @override
  State<ChapterListBuilder> createState() => _ChapterListBuilderState();
}

class _ChapterListBuilderState extends State<ChapterListBuilder>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final RxInt selectedChunkIndex = 0.obs;
  final RxBool isDescending = false.obs;
  final RxInt selectedViewTab = 0.obs;
  late final RxInt selectedScanlatorIndex;
  final _offlineStorage = Get.find<OfflineStorageController>();
  final _auth = Get.find<ServiceHandler>();
  final _sourceController = Get.find<SourceController>();
  late final DownloadController _downloadController;

  OfflineMedia? _savedMedia;
  int _onlineProgress = 0;
  bool _isLoggedInOnline = false;
  VoidCallback? _offlineStorageListener;
  Worker? _scanlatorWorker;

  List<String> _cachedScanlatorsList = const [];
  List<Chapter> _cachedFilteredChapters = const [];
  List<List<Chapter>> _cachedChunks = const [];
  int _cachedScanIndex = -1;

  bool get _isLocalMedia {
    final media = widget.anilistData;
    return media != null &&
        (LocalLibraryPaths.isLocalMediaId(media.id) ||
            media.serviceType == ServicesType.offline);
  }

  @override
  void initState() {
    super.initState();
    selectedScanlatorIndex = widget.selectedScanlatorIndex ?? 0.obs;
    _downloadController = Get.isRegistered<DownloadController>()
        ? Get.find<DownloadController>()
        : Get.put(DownloadController());
    final mediaTitle = widget.anilistData?.title ?? '';
    final isNovel = widget.anilistData?.mediaType == ItemType.novel;
    final extName = (isNovel
            ? _sourceController.activeNovelSource.value?.name
            : _sourceController.activeMangaSource.value?.name) ??
        '';
    if (extName.isNotEmpty && mediaTitle.isNotEmpty) {
      _downloadController.ensureMangaMetaLoaded(extName, mediaTitle);
    }
    _resolveComputedState();
    _scanlatorWorker = ever(selectedScanlatorIndex, (_) {
      _recomputeFilteredAndChunks();
      if (mounted) setState(() {});
    });
    _offlineStorageListener = () {
      _resolveComputedState();
      if (mounted) setState(() {});
    };
    _offlineStorage.addListener(_offlineStorageListener!);
  }

  @override
  void dispose() {
    _scanlatorWorker?.dispose();
    if (_offlineStorageListener != null) {
      _offlineStorage.removeListener(_offlineStorageListener!);
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(ChapterListBuilder old) {
    super.didUpdateWidget(old);
    if (old.chapterList != widget.chapterList ||
        old.anilistData != widget.anilistData) {
      _resolveComputedState();
    }
  }

  void _resolveComputedState() {
    final id = widget.anilistData?.id ?? '';
    _savedMedia =
        _offlineStorage.getMangaById(id) ?? _offlineStorage.getNovelById(id);

    _isLoggedInOnline = _auth.isLoggedIn.value &&
        _auth.serviceType.value != ServicesType.extensions;

    if (_isLoggedInOnline && widget.anilistData != null) {
      final item = _auth.onlineService.mangaList
          .firstWhereOrNull((e) => e.id == widget.anilistData!.id);
      _onlineProgress = double.tryParse(item?.episodeCount ?? '')?.toInt() ?? 0;
    } else {
      _onlineProgress = 0;
    }

    final Set<String> scanlatorsSet = {};
    for (final ch in widget.chapterList) {
      if (ch.scanlators != null && ch.scanlators!.isNotEmpty) {
        for (final group in ch.scanlators!) {
          if (group.trim().isNotEmpty) scanlatorsSet.add(group.trim());
        }
      } else if (ch.scanlator?.isNotEmpty == true) {
        scanlatorsSet.add(ch.scanlator!);
      }
    }
    _cachedScanlatorsList = scanlatorsSet.toList();
    _recomputeFilteredAndChunks();
  }

  void _recomputeFilteredAndChunks() {
    final scanIndex = selectedScanlatorIndex.value;
    _cachedScanIndex = scanIndex;
    _cachedFilteredChapters = (scanIndex == 0 ||
            _cachedScanlatorsList.isEmpty ||
            scanIndex - 1 >= _cachedScanlatorsList.length)
        ? widget.chapterList
        : widget.chapterList.where((c) {
            final selected = _cachedScanlatorsList[scanIndex - 1];
            if (c.scanlators != null && c.scanlators!.isNotEmpty) {
              return c.scanlators!.any((g) => g.trim() == selected);
            }
            return c.scanlator == selected;
          }).toList();

    final chunkSize = calculateChapterChunkSize(_cachedFilteredChapters);
    _cachedChunks = chunkChapter(_cachedFilteredChapters, chunkSize);
  }

  void _onTap(Chapter chapter) async {
    widget.onChapterOpened?.call(chapter);
    final isNovel = widget.anilistData?.mediaType == ItemType.novel;
    final isLocal = LocalLibraryPaths.isLocalMediaId(widget.anilistData?.id) ||
        chapter.sourceName == 'local';
    final activeSource = isNovel
        ? _sourceController.activeNovelSource.value
        : _sourceController.activeMangaSource.value;

    if (widget.anilistData == null) return;
    if (!isLocal && activeSource == null) return;

    if (isNovel) {
      await navigate(() => NovelReader(
            chapter: chapter,
            media: widget.anilistData!,
            chapters: widget.chapterList,
            source: activeSource,
          ));
      _resolveComputedState();
      if (mounted) setState(() {});
    } else {
      final mediaData = widget.anilistData!;
      final shouldTrackValue = await TrackBindingController.resolveShouldTrack(
        media: mediaData,
        context: context,
        askDialog: (ctx, id) => showTrackingDialog(ctx, dbId: id),
      );

      final filteredChapters = _cachedFilteredChapters.isNotEmpty
          ? _cachedFilteredChapters
          : widget.chapterList;

      await navigate(() => ReadingPage(
            anilistData: mediaData,
            chapterList: filteredChapters,
            currentChapter: chapter,
            shouldTrack: shouldTrackValue ?? false,
          ));
      _resolveComputedState();
      if (mounted) setState(() {});
    }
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
          const SizedBox(width: 5),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: colors.onSurface.opaque(0.7, iReallyMeanIt: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs({
    required BuildContext context,
    required int onlineCount,
    required int downloadedCount,
    required bool isDownloadedTab,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    final activeTabBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.15)!
        .opaque(0.65, iReallyMeanIt: true);

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outline.opaque(0.12, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => selectedViewTab.value = 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: !isDownloadedTab ? activeTabBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: AnymeXText(
                  context.l10n.onlineCount(onlineCount),
                  size: 12,
                  variant:
                      !isDownloadedTab ? TextVariant.bold : TextVariant.regular,
                  color: !isDownloadedTab
                      ? colors.onSurface
                      : colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => selectedViewTab.value = 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDownloadedTab ? activeTabBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: AnymeXText(
                  context.l10n.downloadedCount(downloadedCount),
                  size: 12,
                  variant:
                      isDownloadedTab ? TextVariant.bold : TextVariant.regular,
                  color: isDownloadedTab
                      ? colors.onSurface
                      : colors.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderActionButton({
    required BuildContext context,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          width: 38,
          decoration: BoxDecoration(
            color: containerBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.outline.opaque(0.12, iReallyMeanIt: true),
            ),
          ),
          child: Icon(
            icon,
            size: 18,
            color: colors.onSurface.opaque(0.85, iReallyMeanIt: true),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.chapterList.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AnymeXText(context.l10n.noChaptersFound2),
          ),
        ),
      );
    }

    final scanlatorsList = _cachedScanlatorsList;

    return Obx(() {
      if (_cachedScanIndex != selectedScanlatorIndex.value) {
        _recomputeFilteredAndChunks();
      }
      final isNovel = widget.anilistData?.mediaType == ItemType.novel;
      final extName = (isNovel
              ? _sourceController.activeNovelSource.value?.name
              : _sourceController.activeMangaSource.value?.name) ??
          '';
      final mediaTitle = widget.anilistData?.title ?? '';
      final downloadedChapters =
          _downloadController.getDownloadedChapters(extName, mediaTitle);
      final isDownloadedTab = !_isLocalMedia && selectedViewTab.value == 1;

      final filtered = _cachedFilteredChapters;
      final chunks = _cachedChunks;
      final validChunkIndex = selectedChunkIndex.value
          .clamp(0, chunks.isEmpty ? 0 : chunks.length - 1);
      final rawCurrentChapters =
          chunks.isNotEmpty ? chunks[validChunkIndex] : filtered;
      final currentChapters = isDescending.value
          ? rawCurrentChapters.reversed.toList()
          : rawCurrentChapters;
      final settings = Get.find<Settings>();

      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_isLocalMedia || widget.onSettingsTap != null)
                    Row(
                      children: [
                        if (!_isLocalMedia) ...[
                          Expanded(
                            child: _buildSegmentedTabs(
                              context: context,
                              onlineCount: widget.chapterList.length,
                              downloadedCount: downloadedChapters.length,
                              isDownloadedTab: isDownloadedTab,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildHeaderActionButton(
                            context: context,
                            icon: Icons.file_download_outlined,
                            onTap: () => _showBatchDownloadSheet(
                              context,
                              extName: extName,
                              mediaTitle: mediaTitle,
                              filteredChapters: filtered,
                              currentChunkChapters: currentChapters,
                            ),
                          ),
                        ] else
                          const Spacer(),
                        if (widget.onSettingsTap != null) ...[
                          const SizedBox(width: 8),
                          _buildHeaderActionButton(
                            context: context,
                            icon: Icons.tune_rounded,
                            onTap: widget.onSettingsTap!,
                          ),
                        ],
                      ],
                    ),
                  if (!isDownloadedTab) ...[
                    if (!_isLocalMedia || widget.onSettingsTap != null)
                      const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (scanlatorsList.length > 1) ...[
                                  Builder(builder: (context) {
                                    final safeScanIndex = selectedScanlatorIndex
                                        .value
                                        .clamp(0, scanlatorsList.length);
                                    final scanlatorLabel = safeScanIndex == 0
                                        ? context.l10n.all
                                        : scanlatorsList[safeScanIndex - 1];
                                    return AnymeXPopupMenuButton<int>(
                                      title: context.l10n.scanlators,
                                      theme: Theme.of(context),
                                      items: [
                                        AnymeXMenuItem<int>(
                                          title: context.l10n.all,
                                          value: 0,
                                          trailing: safeScanIndex == 0
                                              ? Icon(Icons.check_rounded,
                                                  size: 16,
                                                  color: context.colors.primary)
                                              : null,
                                          color: safeScanIndex == 0
                                              ? context.colors.primary
                                              : null,
                                          onTap: () {
                                            selectedScanlatorIndex.value = 0;
                                            selectedChunkIndex.value = 0;
                                          },
                                        ),
                                        ...List.generate(scanlatorsList.length,
                                            (i) {
                                          final menuIndex = i + 1;
                                          final isSelected =
                                              safeScanIndex == menuIndex;
                                          return AnymeXMenuItem<int>(
                                            title: scanlatorsList[i],
                                            value: menuIndex,
                                            trailing: isSelected
                                                ? Icon(Icons.check_rounded,
                                                    size: 16,
                                                    color:
                                                        context.colors.primary)
                                                : null,
                                            color: isSelected
                                                ? context.colors.primary
                                                : null,
                                            onTap: () {
                                              selectedScanlatorIndex.value =
                                                  menuIndex;
                                              selectedChunkIndex.value = 0;
                                            },
                                          );
                                        }),
                                      ],
                                      child: _buildDropdownPill(
                                        context: context,
                                        label: scanlatorLabel,
                                      ),
                                    );
                                  }),
                                  const SizedBox(width: 8),
                                ],
                                if (chunks.isNotEmpty) ...[
                                  Builder(builder: (context) {
                                    final safeChunkIndex = selectedChunkIndex
                                        .value
                                        .clamp(0, chunks.length - 1);
                                    final chunkLabel = safeChunkIndex == 0
                                        ? 'All'
                                        : context.l10n.chRange(
                                            chunks[safeChunkIndex]
                                                .first
                                                .formattedNumber,
                                            chunks[safeChunkIndex]
                                                .last
                                                .formattedNumber,
                                          );

                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: AnymeXPopupMenuButton<int>(
                                        title: context.l10n.chapterRange,
                                        theme: Theme.of(context),
                                        items: List.generate(chunks.length,
                                            (index) {
                                          final isSelected =
                                              safeChunkIndex == index;
                                          final label = index == 0
                                              ? context.l10n.allWithCount(
                                                  '${filtered.length}')
                                              : context.l10n.chRangeWithCount(
                                                  chunks[index]
                                                      .first
                                                      .formattedNumber,
                                                  chunks[index]
                                                      .last
                                                      .formattedNumber,
                                                  '${chunks[index].length}',
                                                );
                                          return AnymeXMenuItem<int>(
                                            title: label,
                                            value: index,
                                            trailing: isSelected
                                                ? Icon(Icons.check_rounded,
                                                    size: 16,
                                                    color:
                                                        context.colors.primary)
                                                : null,
                                            color: isSelected
                                                ? context.colors.primary
                                                : null,
                                            onTap: () {
                                              selectedChunkIndex.value = index;
                                            },
                                          );
                                        }),
                                        child: _buildDropdownPill(
                                          context: context,
                                          label: chunkLabel,
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                                Obx(() {
                                  final desc = isDescending.value;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: AnymeXPopupMenuButton<bool>(
                                      title: 'Order',
                                      theme: Theme.of(context),
                                      items: [
                                        AnymeXMenuItem<bool>(
                                          title: 'Ascending',
                                          value: false,
                                          leadingIcon:
                                              Icons.arrow_upward_rounded,
                                          trailing: !desc
                                              ? Icon(Icons.check_rounded,
                                                  size: 16,
                                                  color: context.colors.primary)
                                              : null,
                                          color: !desc
                                              ? context.colors.primary
                                              : null,
                                          onTap: () =>
                                              isDescending.value = false,
                                        ),
                                        AnymeXMenuItem<bool>(
                                          title: 'Descending',
                                          value: true,
                                          leadingIcon:
                                              Icons.arrow_downward_rounded,
                                          trailing: desc
                                              ? Icon(Icons.check_rounded,
                                                  size: 16,
                                                  color: context.colors.primary)
                                              : null,
                                          color: desc
                                              ? context.colors.primary
                                              : null,
                                          onTap: () =>
                                              isDescending.value = true,
                                        ),
                                      ],
                                      child: _buildDropdownPill(
                                        context: context,
                                        label:
                                            desc ? 'Descending' : 'Ascending',
                                      ),
                                    ),
                                  );
                                }),
                                Obx(() {
                                  final activeTheme =
                                      MediaEntryTileTheme.fromId(
                                    settings.chapterStyle,
                                  );
                                  final activeMode = MediaEntryTileMode.fromId(
                                    settings.entryTileMode,
                                  );
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (activeTheme !=
                                          MediaEntryTileTheme.grid) ...[
                                        AnymeXPopupMenuButton<
                                            MediaEntryTileMode>(
                                          title: 'Detail Mode',
                                          theme: Theme.of(context),
                                          items: MediaEntryTileMode.values
                                              .map((mode) {
                                            final isSelected =
                                                activeMode == mode;
                                            return AnymeXMenuItem<
                                                MediaEntryTileMode>(
                                              title: mode.displayName,
                                              value: mode,
                                              trailing: isSelected
                                                  ? Icon(Icons.check_rounded,
                                                      size: 16,
                                                      color: context
                                                          .colors.primary)
                                                  : null,
                                              color: isSelected
                                                  ? context.colors.primary
                                                  : null,
                                              onTap: () {
                                                settings.entryTileMode =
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
                                      AnymeXPopupMenuButton<
                                          MediaEntryTileTheme>(
                                        title: context.l10n.layoutStyle,
                                        theme: Theme.of(context),
                                        items: MediaEntryTileTheme.values
                                            .map((theme) {
                                          final isSelected =
                                              activeTheme == theme;
                                          return AnymeXMenuItem<
                                              MediaEntryTileTheme>(
                                            title: theme.displayName,
                                            value: theme,
                                            trailing: isSelected
                                                ? Icon(Icons.check_rounded,
                                                    size: 16,
                                                    color:
                                                        context.colors.primary)
                                                : null,
                                            color: isSelected
                                                ? context.colors.primary
                                                : null,
                                            onTap: () {
                                              settings.chapterStyle =
                                                  theme.name;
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
                        const SizedBox(width: 8),
                        AnymeXText(
                          context.l10n.chaptersCount(filtered.length),
                          size: 12,
                          variant: TextVariant.regular,
                          color: context.colors.primary
                              .opaque(0.85, iReallyMeanIt: true),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (isDownloadedTab)
            if (downloadedChapters.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_download_outlined,
                          size: 48,
                          color: context.colors.onSurface.opaque(0.4),
                        ),
                        const SizedBox(height: 12),
                        AnymeXText(
                          context.l10n.noDownloadedChaptersFoundForThis,
                          size: 14,
                          variant: TextVariant.semiBold,
                          color: context.colors.onSurface.opaque(0.7),
                        ),
                        const SizedBox(height: 16),
                        AnymeXContainerButton(
                          onTap: () => selectedViewTab.value = 0,
                          radius: 12,
                          color: context.colors.primary,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            child: AnymeXText(
                              context.l10n.switchToOnline,
                              color: context.colors.onPrimary,
                              variant: TextVariant.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (MediaEntryTileTheme.fromId(settings.chapterStyle) ==
                MediaEntryTileTheme.grid)
              SliverGrid.builder(
                gridDelegate: buildMediaEntryGridDelegate(context),
                itemCount: downloadedChapters.length,
                itemBuilder: (context, index) {
                  final chMeta = downloadedChapters[index];
                  return _buildTile(
                    context,
                    index,
                    chMeta.chapter,
                    settings,
                    isFirst: index == 0,
                    isLast: index == downloadedChapters.length - 1,
                    customOnTap: () =>
                        _playDownloadedChapter(chMeta, downloadedChapters),
                  );
                },
              )
            else
              SliverList.builder(
                itemCount: downloadedChapters.length,
                itemBuilder: (context, index) {
                  final chMeta = downloadedChapters[index];
                  return _buildTile(
                    context,
                    index,
                    chMeta.chapter,
                    settings,
                    isFirst: index == 0,
                    isLast: index == downloadedChapters.length - 1,
                    customOnTap: () =>
                        _playDownloadedChapter(chMeta, downloadedChapters),
                    downloadButton: IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: context.colors.error,
                        size: 20,
                      ),
                      onPressed: () => _confirmDeleteChapter(
                          context, chMeta, extName, mediaTitle),
                    ),
                  );
                },
              )
          else if (MediaEntryTileTheme.fromId(settings.chapterStyle) ==
              MediaEntryTileTheme.grid)
            SliverGrid.builder(
              gridDelegate: buildMediaEntryGridDelegate(context),
              itemCount: currentChapters.length,
              itemBuilder: (context, index) {
                final chapter = currentChapters[index];
                return _buildTile(
                  context,
                  index,
                  chapter,
                  settings,
                );
              },
            )
          else
            SliverList.builder(
              itemCount: currentChapters.length,
              itemBuilder: (context, index) {
                final chapter = currentChapters[index];
                return _buildTile(
                  context,
                  index,
                  chapter,
                  settings,
                  isFirst: index == 0,
                  isLast: index == currentChapters.length - 1,
                  downloadButton: _isLocalMedia
                      ? null
                      : _buildChapterDownloadButton(
                          context,
                          chapter,
                          extName,
                          mediaTitle,
                        ),
                );
              },
            ),
        ],
      );
    });
  }

  String _chapterMetaSummary(Chapter chapter) {
    final parts = <String>[];
    if (chapter.volume != null && chapter.volume!.trim().isNotEmpty) {
      parts.add('Vol. ${chapter.volume!.trim()}');
    }
    if (chapter.scanlator != null && chapter.scanlator!.trim().isNotEmpty) {
      parts.add(chapter.scanlator!.trim());
    }
    if (chapter.language != null && chapter.language!.trim().isNotEmpty) {
      parts.add(chapter.language!.trim().toUpperCase());
    }
    final access = chapter.contentAccess?.trim().toLowerCase() ?? '???';
    if (access == 'locked' || access == 'scheduled') {
      parts.add(access[0].toUpperCase() + access.substring(1));
    }
    if (chapter.note != null && chapter.note!.trim().isNotEmpty) {
      parts.add(chapter.note!.trim());
    }
    return parts.join(' • ');
  }

  bool _isChapterLocked(Chapter chapter) {
    final access = chapter.contentAccess?.trim().toLowerCase();
    if (access != 'locked' && access != 'scheduled') return false;
    final unlockAt = chapter.unlockAt;
    if (unlockAt != null && unlockAt > 0) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final unlockMs = unlockAt < 100000000000 ? unlockAt * 1000 : unlockAt;
      if (nowMs >= unlockMs) return false;
    }
    return true;
  }

  Widget _buildChapterMetaRow(
    BuildContext context,
    Chapter chapter, {
    double fontSize = 10,
  }) {
    final colors = context.colors;
    final metaText = _chapterMetaSummary(chapter);
    final isLocked = _isChapterLocked(chapter);
    final hasMusic = chapter.hasMusic == true;
    if (metaText.isEmpty && !isLocked && !hasMusic) {
      return const SizedBox.shrink();
    }
    final muted = colors.onSurface.opaque(0.6, iReallyMeanIt: true);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLocked) ...[
            Icon(Icons.lock_rounded, size: fontSize + 1, color: colors.error),
            const SizedBox(width: 4),
          ],
          if (hasMusic) ...[
            Icon(Icons.music_note_rounded,
                size: fontSize + 1, color: colors.primary),
            const SizedBox(width: 4),
          ],
          if (metaText.isNotEmpty)
            Flexible(
              child: AnymeXText(
                metaText,
                size: fontSize,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                color: muted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTile(
    BuildContext context,
    int index,
    Chapter chapter,
    Settings settings, {
    Widget? downloadButton,
    VoidCallback? customOnTap,
    bool isFirst = true,
    bool isLast = true,
  }) {
    final data = _computeTileData(
      chapter: chapter,
      allChapters: widget.chapterList,
      savedMedia: _savedMedia,
      onlineProgress: _onlineProgress,
      isLoggedInOnline: _isLoggedInOnline,
    );

    final onTap = customOnTap ?? () => _onTap(chapter);
    final scanlator = chapter.scanlator?.trim();
    final meta = (scanlator != null && scanlator.isNotEmpty)
        ? scanlator
        : ((chapter.scanlators?.isNotEmpty ?? false)
            ? chapter.scanlators!.first.trim()
            : null);

    final entryData = MediaEntryTileData(
      numberLabel: chapter.formattedNumber,
      title: chapter.title,
      description: chapter.note,
      thumbnail: chapter.thumbnail,
      dateLabel: chapter.releaseDate,
      metaLabel: meta,
      progress: data.progressValue,
      isCompleted: data.isRead,
      isCurrent: data.isSelected,
      isLocked: _isChapterLocked(chapter),
      hasMusic: chapter.hasMusic == true,
      isAnime: false,
      onTap: onTap,
      onLongPress: () => _showChapterOptionsSheet(context, chapter, data.isRead),
      trailingAction: downloadButton,
    );

    final theme = MediaEntryTileTheme.fromId(settings.chapterStyle);
    final tile = buildMediaEntryTile(
      context,
      theme: theme,
      mode: MediaEntryTileMode.fromId(settings.entryTileMode),
      data: entryData,
      isFirst: isFirst,
      isLast: isLast,
    );
    if (theme == MediaEntryTileTheme.grid) {
      return tile.animatePop(index: index, isGrid: true, slideX: 0.0, slideY: 1.0);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 4),
      child: tile,
    ).animatePop(index: index, slideX: 0.0, slideY: 1.0);
  }

  Widget _buildCompactTile(
    BuildContext context,
    Chapter chapter,
    _ChapterTileData data,
    ColorScheme colors,
    VoidCallback onTap, {
    Widget? downloadButton,
  }) {
    final chNum = chapter.formattedNumber;
    final chTitle = (chapter.title?.trim().isNotEmpty ?? false)
        ? chapter.title!.trim()
        : 'Chapter $chNum';

    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showChapterOptionsSheet(context, chapter, data.isRead),
      child: Opacity(
        opacity: data.isRead ? 0.5 : 1.0,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: data.isSelected
                ? colors.primaryContainer.opaque(0.4, iReallyMeanIt: true)
                : colors.surfaceContainerHighest
                    .opaque(0.35, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: data.isSelected
                  ? colors.primary.opaque(0.5, iReallyMeanIt: true)
                  : colors.onSurface.opaque(0.08, iReallyMeanIt: true),
            ),
          ),
          child: Row(
            children: [
              if (chapter.thumbnail != null && chapter.thumbnail!.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AnymeXImage(
                    imageUrl: chapter.thumbnail!,
                    width: 44,
                    height: 44,
                    radius: 8,
                    fit: BoxFit.cover,
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: data.isSelected
                        ? colors.primary
                        : colors.primaryContainer
                            .opaque(0.3, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: AnymeXText(
                    chNum,
                    size: 13,
                    variant: TextVariant.bold,
                    color: data.isSelected ? colors.onPrimary : colors.primary,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(
                      chTitle,
                      size: 13,
                      variant: TextVariant.semiBold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    _buildChapterMetaRow(context, chapter),
                  ],
                ),
              ),
              if (downloadButton != null) ...[
                const SizedBox(width: 4),
                downloadButton,
              ],
              if (data.progressValue > 0 && data.progressValue < 0.95) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    value: data.progressValue,
                    strokeWidth: 2.0,
                    backgroundColor: colors.primary.withOpacity(0.15),
                    color: colors.primary,
                  ),
                ),
              ] else if (data.isRead || data.progressValue >= 0.95) ...[
                const SizedBox(width: 10),
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: colors.primary.opaque(0.7, iReallyMeanIt: true),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGridTile(
    Chapter chapter,
    _ChapterTileData data,
    ColorScheme colors,
    VoidCallback onTap, {
    Widget? downloadButton,
  }) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showChapterOptionsSheet(context, chapter, data.isRead),
      child: Opacity(
        opacity: data.isRead ? 0.5 : 1.0,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: data.isSelected
                ? colors.primary
                : colors.surfaceContainerHighest.opaque(0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: data.isSelected
                  ? colors.primary
                  : colors.onSurface.opaque(0.08),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnymeXText(
                chapter.formattedNumber,
                variant: TextVariant.bold,
                size: 13,
                color: data.isSelected ? colors.onPrimary : colors.onSurface,
              ),
              if (downloadButton != null)
                Positioned(
                  top: 2,
                  right: 2,
                  child: downloadButton,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedTile(
    BuildContext context,
    Chapter chapter,
    _ChapterTileData data,
    ColorScheme colors,
    VoidCallback onTap, {
    Widget? downloadButton,
  }) {
    final progressText = data.progressPercentage > 0
        ? ' (${(data.progressValue * 100).toInt()}%)'
        : '';
    final chapterMetaLabel = (chapter.scanlator?.isNotEmpty ?? false)
        ? chapter.scanlator!
        : (chapter.sourceName?.isNotEmpty ?? false)
            ? chapter.sourceName!
            : _sourceController.activeMangaSource.value?.name ?? '';
    final chapterMetaText = [
      if (chapter.releaseDate?.isNotEmpty ?? false) chapter.releaseDate!,
      if (chapterMetaLabel.isNotEmpty) chapterMetaLabel,
    ].join(' • ');

    return AnymexOnTap(
      onTap: onTap,
      onLongPress: () => _showChapterOptionsSheet(context, chapter, data.isRead),
      child: Opacity(
        opacity: data.isRead ? 0.5 : 1,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: data.isSelected
                ? colors.secondary.withValues(alpha: 0.4)
                : colors.surfaceContainerHighest.opaque(0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.onSurface.opaque(0.08),
            ),
          ),
          child: Row(
            children: [
              if (data.progressPercentage > 0)
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16.multiplyRadius()),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surfaceContainerHighest,
                        ),
                      ),
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: AnymeXProgressIndicator(
                          value: data.progressValue,
                          strokeWidth: 4,
                          backgroundColor: colors.surfaceContainer,
                        ),
                      ),
                      AnymeXText(
                        '${data.progressPercentage}%',
                        size: 9,
                        variant: TextVariant.bold,
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(16.multiplyRadius()),
                    boxShadow: [glowingShadow(context)],
                  ),
                  child: AnymeXText(
                    chapter.formattedNumber,
                    variant: TextVariant.bold,
                    color: colors.onPrimary,
                  ),
                ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(
                      '${chapter.title}$progressText',
                      variant: TextVariant.semiBold,
                      size: 13,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    AnymeXText(
                      chapterMetaText,
                      size: 11,
                      color: colors.inverseSurface.opaque(0.7),
                      fontStyle: FontStyle.italic,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (downloadButton != null) ...[
                const SizedBox(width: 8),
                downloadButton,
              ],
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(boxShadow: [glowingShadow(context)]),
                child: AnymeXContainerButton(
                  onTap: onTap,
                  radius: 12,
                  width: 90,
                  height: 38,
                  color: colors.primary,
                  child: AnymeXText(
                    context.l10n.read,
                    variant: TextVariant.semiBold,
                    color: colors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDefaultTile(
    Chapter chapter,
    _ChapterTileData data,
    ColorScheme colors,
    VoidCallback onTap, {
    Widget? downloadButton,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: data.isRead
            ? colors.surfaceContainerHighest.opaque(0.2, iReallyMeanIt: true)
            : colors.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.onSurface.opaque(0.08, iReallyMeanIt: true),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: data.progressPercentage > 0
            ? SizedBox(
                width: 32,
                height: 32,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: data.progressValue,
                      strokeWidth: 3,
                      backgroundColor: colors.surfaceContainer,
                      color: colors.primary,
                    ),
                    AnymeXText(
                      '${data.progressPercentage}%',
                      size: 9,
                      variant: TextVariant.bold,
                    ),
                  ],
                ),
              )
            : Icon(
                HugeIcons.strokeRoundedBookOpen01,
                color: data.isRead
                    ? colors.onSurface.opaque(0.4, iReallyMeanIt: true)
                    : colors.primary,
                size: 20,
              ),
        title: AnymeXText(
          context.l10n.chapterNumberTitle(
            chapter.formattedNumber,
            chapter.title?.isNotEmpty == true
                ? chapter.title!
                : "Chapter ${chapter.formattedNumber}",
          ),
          size: 13,
          variant: TextVariant.semiBold,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          color: data.isSelected ? colors.primary : null,
        ),
        subtitle: chapter.scanlator?.isNotEmpty == true
            ? AnymeXText(
                chapter.scanlator!,
                size: 11,
                color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (downloadButton != null) ...[
              downloadButton,
              const SizedBox(width: 4),
            ],
            data.isRead
                ? Icon(Icons.check_circle_rounded,
                    color: colors.primary, size: 20)
                : Icon(Icons.circle_outlined,
                    color: colors.onSurface.opaque(0.3, iReallyMeanIt: true),
                    size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildChapterDownloadButton(
    BuildContext context,
    Chapter chapter,
    String extName,
    String mediaTitle, {
    bool isGrid = false,
  }) {
    if (extName.isEmpty || mediaTitle.isEmpty) {
      return const SizedBox.shrink();
    }
    return Obx(() {
      final state = _downloadController.getChapterState(
        extName,
        mediaTitle,
        chapter.number,
      );
      final colors = context.colors;

      if (isGrid) {
        switch (state.status) {
          case DownloadItemStatus.downloaded:
            return Icon(
              Icons.check_circle_rounded,
              color: colors.primary,
              size: 12,
            );
          case DownloadItemStatus.downloading:
            return SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                value: state.progress > 0 ? state.progress : null,
                strokeWidth: 2,
                color: colors.primary,
              ),
            );
          case DownloadItemStatus.queued:
            return Icon(
              Icons.access_time_rounded,
              size: 12,
              color: colors.primary.opaque(0.7),
            );
          case DownloadItemStatus.failed:
            return GestureDetector(
              onTap: () {
                if (state.errorMessage != null &&
                    state.errorMessage!.isNotEmpty) {
                  snackBar(context.l10n
                      .downloadFailed2(state.errorMessage.toString()));
                }
                _startMangaDownload(context, [chapter]);
              },
              child: Tooltip(
                message:
                    state.errorMessage != null && state.errorMessage!.isNotEmpty
                        ? context.l10n
                            .downloadFailedMessageTapRetry(state.errorMessage!)
                        : 'Download failed. Tap to retry.',
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 12,
                  color: colors.error,
                ),
              ),
            );
          case DownloadItemStatus.notDownloaded:
            return GestureDetector(
              onTap: () => _startMangaDownload(context, [chapter]),
              child: Icon(
                Icons.download_for_offline_outlined,
                size: 12,
                color: colors.onSurface.opaque(0.4),
              ),
            );
        }
      }

      switch (state.status) {
        case DownloadItemStatus.downloaded:
          return Tooltip(
            message: context.l10n.downloaded2,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  snackBar(context.l10n
                      .chapterIsDownloaded(chapter.formattedNumber.toString()));
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.15, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.opaque(0.35, iReallyMeanIt: true),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: colors.primary,
                    size: 16,
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.downloading:
          return Tooltip(
            message: context.l10n
                .downloading2(((state.progress * 100).toInt()).toString()),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (state.taskId != null) {
                    _downloadController.cancelMangaDownload(state.taskId!);
                  }
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.1, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.opaque(0.25, iReallyMeanIt: true),
                      width: 0.8,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          value: state.progress > 0 ? state.progress : null,
                          strokeWidth: 2,
                          color: colors.primary,
                        ),
                      ),
                      Icon(
                        Icons.pause_rounded,
                        size: 12,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.queued:
          return Tooltip(
            message: context.l10n.queuedForDownload,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest
                    .opaque(0.3, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.outline.opaque(0.12, iReallyMeanIt: true),
                  width: 0.8,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: colors.primary.opaque(0.6),
                    ),
                  ),
                  Icon(
                    Icons.access_time_rounded,
                    size: 11,
                    color: colors.primary.opaque(0.6),
                  ),
                ],
              ),
            ),
          );
        case DownloadItemStatus.failed:
          return Tooltip(
            message:
                state.errorMessage != null && state.errorMessage!.isNotEmpty
                    ? context.l10n
                        .downloadFailedMessageTapRetry(state.errorMessage!)
                    : 'Download failed. Tap to retry.',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (state.errorMessage != null &&
                      state.errorMessage!.isNotEmpty) {
                    snackBar(context.l10n
                        .downloadFailed2(state.errorMessage.toString()));
                  }
                  _startMangaDownload(context, [chapter]);
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.error.opaque(0.15, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.error.opaque(0.35, iReallyMeanIt: true),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    Icons.refresh_rounded,
                    color: colors.error,
                    size: 16,
                  ),
                ),
              ),
            ),
          );
        case DownloadItemStatus.notDownloaded:
          return Tooltip(
            message: context.l10n.downloadChapter,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  _startMangaDownload(context, [chapter]);
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest
                        .opaque(0.3, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.outline.opaque(0.12, iReallyMeanIt: true),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    Icons.download_rounded,
                    color: colors.onSurface.opaque(0.7),
                    size: 16,
                  ),
                ),
              ),
            ),
          );
      }
    });
  }

  void _startMangaDownload(BuildContext context, List<Chapter> chapters) {
    final isNovel = widget.anilistData?.mediaType == ItemType.novel;
    final activeSrc = isNovel
        ? _sourceController.activeNovelSource.value
        : _sourceController.activeMangaSource.value;
    if (activeSrc == null || widget.anilistData == null) {
      snackBar(context.l10n.noActiveSourceOrMediaFound);
      return;
    }
    MangaChapterDownloadConfirm.show(
      context,
      chapters: chapters,
      source: activeSrc,
      media: widget.anilistData!.toOfflineMedia(),
    );
  }

  Future<void> _playDownloadedChapter(
    DownloadedChapterMeta ch,
    List<DownloadedChapterMeta> allDownloaded,
  ) async {
    final chapterList = allDownloaded.map((meta) {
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
          anilistData: widget.anilistData!,
          chapterList: chapterList,
          currentChapter: currentChapter,
          shouldTrack: false,
        ));
    _resolveComputedState();
    if (mounted) setState(() {});
  }

  Future<void> _confirmDeleteChapter(
    BuildContext context,
    DownloadedChapterMeta chMeta,
    String extName,
    String mediaTitle,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:
            AnymeXText(context.l10n.deleteChapter, variant: TextVariant.bold),
        content: AnymeXText(
            context.l10n.confirmDeleteChapter(chMeta.chapter.formattedNumber)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: AnymeXText(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: AnymeXText(context.l10n.delete, color: ctx.colors.error),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _downloadController.deleteChapter(
        extName,
        mediaTitle,
        chMeta.chapter.number,
      );
    }
  }

  Future<void> _toggleChapterRead(
    Chapter chapter, {
    required bool markRead,
  }) async {
    final mediaId = widget.anilistData?.id;
    if (mediaId == null || mediaId.isEmpty) return;

    if (markRead) {
      final exists = _offlineStorage.getMangaById(mediaId) ??
          _offlineStorage.getNovelById(mediaId);
      if (exists == null && widget.anilistData != null) {
        final isNovel = widget.anilistData!.mediaType == ItemType.novel;
        if (isNovel) {
          await _offlineStorage.addOrUpdateNovel(
            widget.anilistData!,
            widget.chapterList,
            chapter,
            _sourceController.activeMangaSource.value,
          );
        } else {
          await _offlineStorage.addOrUpdateManga(
            widget.anilistData!,
            widget.chapterList,
            chapter,
          );
        }
      }
      final copy = Chapter.fromJson(chapter.toJson());
      final total = (copy.totalPages ?? 0) > 0 ? copy.totalPages! : 1;
      copy.totalPages = total;
      copy.pageNumber = total;
      await _offlineStorage.addOrUpdateReadChapter(
        mediaId,
        copy,
        source: _sourceController.activeMangaSource.value,
      );
    } else {
      await _offlineStorage.removeReadChapter(mediaId, chapter);
    }

    if (!mounted) return;
    setState(_resolveComputedState);
  }

  void _showChapterOptionsSheet(
    BuildContext context,
    Chapter chapter,
    bool isRead,
  ) {
    final options = <_BatchOption>[
      (
        title: isRead ? 'Mark as unread' : 'Mark as read',
        subtitle: isRead
            ? 'Remove Chapter ${chapter.formattedNumber} from read history'
            : 'Save Chapter ${chapter.formattedNumber} as read',
        icon: isRead
            ? Icons.visibility_off_rounded
            : Icons.check_circle_outline_rounded,
        enabled: widget.anilistData?.id.isNotEmpty ?? false,
        onTap: () => _toggleChapterRead(chapter, markRead: !isRead),
      ),
    ];

    AnymeXSheet(
      title: 'Chapter ${chapter.formattedNumber}',
      message: chapter.title?.trim().isNotEmpty == true
          ? chapter.title!.trim()
          : widget.anilistData?.title,
      showDragHandle: true,
      contentWidget: AnymeXTileBuilder<_BatchOption>(
        items: options,
        isSelection: false,
        isEnabled: (item) => item.enabled,
        getTitle: (item) => item.title,
        getSubtitle: (item) => item.subtitle,
        getIcon: (item) => item.icon,
        showChevron: (item) => item.enabled,
        onItemPressed: (item) {
          if (item.enabled) {
            Navigator.pop(context);
            item.onTap();
          }
        },
      ),
    ).show(context);
  }

  void _showBatchDownloadSheet(
    BuildContext context, {
    required String extName,
    required String mediaTitle,
    required List<Chapter> filteredChapters,
    required List<Chapter> currentChunkChapters,
  }) {
    final isNovel = widget.anilistData?.mediaType == ItemType.novel;
    final activeSrc = isNovel
        ? _sourceController.activeNovelSource.value
        : _sourceController.activeMangaSource.value;
    if (activeSrc == null || widget.anilistData == null) {
      snackBar(context.l10n.noActiveSourceSelected);
      return;
    }

    final unread = filteredChapters.where((c) {
      final tileData = _computeTileData(
        chapter: c,
        allChapters: widget.chapterList,
        savedMedia: _savedMedia,
        onlineProgress: _onlineProgress,
        isLoggedInOnline: _isLoggedInOnline,
      );
      final isDownloaded = _downloadController.isChapterDownloaded(
          extName, mediaTitle, c.number);
      return !tileData.isRead && !isDownloaded;
    }).toList();

    final chunkNotDownloaded = currentChunkChapters.where((c) {
      return !_downloadController.isChapterDownloaded(
          extName, mediaTitle, c.number);
    }).toList();

    final allNotDownloaded = filteredChapters.where((c) {
      return !_downloadController.isChapterDownloaded(
          extName, mediaTitle, c.number);
    }).toList();

    final options = <_BatchOption>[
      (
        title: context.l10n.downloadUnreadChapters,
        subtitle: context.l10n.chapters2(unread.length.toString()),
        icon: Icons.playlist_play_rounded,
        enabled: unread.isNotEmpty,
        onTap: () => _startMangaDownload(context, unread),
      ),
      (
        title: context.l10n.downloadCurrentSection,
        subtitle: context.l10n.chapters2(chunkNotDownloaded.length.toString()),
        icon: Icons.view_carousel_outlined,
        enabled: chunkNotDownloaded.isNotEmpty,
        onTap: () => _startMangaDownload(context, chunkNotDownloaded),
      ),
      (
        title: context.l10n.downloadAllChapters,
        subtitle: context.l10n.chapters2(allNotDownloaded.length.toString()),
        icon: Icons.file_download_outlined,
        enabled: allNotDownloaded.isNotEmpty,
        onTap: () => _startMangaDownload(context, allNotDownloaded),
      ),
    ];

    AnymeXSheet(
      title: context.l10n.batchDownload,
      message: mediaTitle,
      showDragHandle: true,
      contentWidget: AnymeXTileBuilder<_BatchOption>(
        items: options,
        isSelection: false,
        isEnabled: (item) => item.enabled,
        getTitle: (item) => item.title,
        getSubtitle: (item) => item.subtitle,
        getIcon: (item) => item.icon,
        showChevron: (item) => item.enabled,
        onItemPressed: (item) {
          if (item.enabled) {
            Navigator.pop(context);
            item.onTap();
          }
        },
      ),
    ).show(context);
  }
}
