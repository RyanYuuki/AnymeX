import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/manga/widgets/chapter_ranges.dart';
import 'package:anymex/screens/novel/details/controller/details_controller.dart';
import 'package:anymex/screens/novel/details/widgets/chapter_item.dart';
import 'package:anymex/screens/anime/widgets/wrongtitle_modal.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/source_selector.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class ChapterSliverSection extends StatefulWidget {
  final NovelDetailsController controller;

  const ChapterSliverSection({
    super.key,
    required this.controller,
  });

  @override
  State<ChapterSliverSection> createState() => _ChapterSliverSectionState();
}

class _ChapterSliverSectionState extends State<ChapterSliverSection> {
  final chunkedChapters = <List<Chapter>>[].obs;
  final filteredChapters = <Chapter>[].obs;
  final selectedChunkIndex = 1.obs;
  bool _initializedChunk = false;
  Worker? _selectedChunkWorker;
  Worker? _chaptersWorker;
  late final SourceController _sourceController;

  @override
  void initState() {
    super.initState();
    _sourceController = Get.find<SourceController>();
    _initializeChapterChunking();
  }

  void _initializeChapterChunking() {
    _chunkChapters();

    _selectedChunkWorker = ever(selectedChunkIndex, (_) {
      _updateFilteredChapters();
    });

    _chaptersWorker = ever(widget.controller.chapters, (_) {
      _chunkChapters();
    });
  }

  void _chunkChapters() {
    final chaptersForChunking =
        widget.controller.chapters.where((e) => e.number != null).toList();

    if (chaptersForChunking.isEmpty) {
      chunkedChapters.clear();
      filteredChapters.clear();
      _initializedChunk = false;
      return;
    }

    chunkedChapters.value = chunkChapter(
      chaptersForChunking,
      calculateChapterChunkSize(chaptersForChunking),
    );

    if (chunkedChapters.isNotEmpty && !_initializedChunk) {
      final auth = Get.find<ServiceHandler>();
      final userProgress = _getUserProgress(
        auth,
        widget.controller.media.value.id,
      );

      final chunkIndex = findChapterChunkIndexFromProgress(
        userProgress,
        chunkedChapters.toList(growable: false),
      );
      final maxIndex = chunkedChapters.length - 1;
      selectedChunkIndex.value =
          maxIndex < 1 ? 0 : chunkIndex.clamp(1, maxIndex);
      _initializedChunk = true;
    }

    _updateFilteredChapters();
  }

  void _updateFilteredChapters() {
    if (chunkedChapters.isEmpty) {
      filteredChapters.clear();
      return;
    }

    final safeIndex =
        selectedChunkIndex.value.clamp(0, chunkedChapters.length - 1);
    if (selectedChunkIndex.value != safeIndex) {
      selectedChunkIndex.value = safeIndex;
      return;
    }
    filteredChapters.value = chunkedChapters[safeIndex];
  }

  int _getUserProgress(ServiceHandler auth, String mediaId) {
    if (auth.isLoggedIn.value &&
        auth.serviceType.value != ServicesType.extensions) {
      final tracked =
          auth.onlineService.mangaList.firstWhereOrNull((e) => e.id == mediaId);
      return int.tryParse(tracked?.chapterCount.toString() ?? '') ?? 0;
    }

    final offlineStorage = Get.find<OfflineStorageController>();
    final saved = offlineStorage.getMangaById(mediaId) ??
        offlineStorage.getNovelById(mediaId);
    final currentChapter = saved?.currentChapter;
    final progress = currentChapter?.number?.toInt();

    bool isCompleted = false;
    if (currentChapter != null) {
      if (currentChapter.currentOffset != null &&
          currentChapter.maxOffset != null &&
          currentChapter.maxOffset! > 0) {
        isCompleted =
            (currentChapter.currentOffset! / currentChapter.maxOffset!) >= 0.95;
      } else if (currentChapter.pageNumber != null &&
          currentChapter.totalPages != null &&
          currentChapter.totalPages! > 0) {
        final pageNum = currentChapter.pageNumber!;
        final totalPgs = currentChapter.totalPages!;
        isCompleted = pageNum >= totalPgs ||
            pageNum >= totalPgs - 1 ||
            (pageNum / totalPgs) >= 0.95;
      }
    }

    return progress != null
        ? (isCompleted ? progress : (progress > 0 ? progress - 1 : 0))
        : 0;
  }

  bool _isChapterCompleted(Chapter? chapter) {
    if (chapter == null) return false;
    final pageNum = chapter.pageNumber;
    final totalPgs = chapter.totalPages;
    if (pageNum != null && totalPgs != null && totalPgs > 0) {
      return pageNum >= totalPgs ||
          pageNum >= totalPgs - 1 ||
          (pageNum / totalPgs) >= 0.95;
    }
    final currentOffset = chapter.currentOffset;
    final maxOffset = chapter.maxOffset;
    if (currentOffset != null && maxOffset != null && maxOffset > 0) {
      return (currentOffset / maxOffset) >= 0.95;
    }
    return false;
  }

  Chapter? _findContinueChapter(
    List<Chapter> chapters,
    OfflineMedia? savedManga,
    ServiceHandler auth,
  ) {
    if (chapters.isEmpty) return null;

    if (auth.isLoggedIn.value &&
        auth.serviceType.value != ServicesType.extensions) {
      final temp = auth.onlineService.mangaList
          .firstWhereOrNull((e) => e.id.toString() == savedManga?.id.toString());
      final userProgress =
          double.tryParse(temp?.episodeCount ?? '')?.toInt() ?? 0;

      final lastRead = savedManga?.currentChapter;
      if (lastRead != null && !_isChapterCompleted(lastRead)) {
        final matching = chapters.firstWhereOrNull(
          (c) =>
              (c.link != null && c.link == lastRead.link) ||
              c.number == lastRead.number,
        );
        if (matching != null) return matching;
      }

      final nextCandidates = chapters
          .where((e) => (e.number?.toInt() ?? 0) > userProgress)
          .toList()
        ..sort((a, b) =>
            (a.number?.toInt() ?? 0).compareTo(b.number?.toInt() ?? 0));
      final candidate = nextCandidates.isNotEmpty ? nextCandidates.first : null;
      return candidate ??
          chapters
              .firstWhereOrNull((e) => e.number?.toInt() == userProgress) ??
          chapters.first;
    }

    final lastRead = savedManga?.currentChapter;
    if (lastRead == null) {
      return chapters.first;
    }

    final matchingIndex = chapters.indexWhere(
      (c) =>
          (c.link != null && c.link == lastRead.link) ||
          c.number == lastRead.number,
    );

    if (matchingIndex != -1) {
      if (_isChapterCompleted(lastRead)) {
        if (matchingIndex + 1 < chapters.length) {
          return chapters[matchingIndex + 1];
        } else {
          return chapters[matchingIndex];
        }
      } else {
        return chapters[matchingIndex];
      }
    }

    return chapters.first;
  }

  void sortToggle() {
    isDescending.value = !isDescending.value;
    filteredChapters.value = filteredChapters.reversed.toList();
  }

  final RxBool isDescending = false.obs;

  Widget _buildOrderPill(BuildContext context) {
    final colors = context.colors;
    return Obx(() {
      final desc = isDescending.value;
      final containerBg = Color.lerp(
              colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
          .opaque(0.3, iReallyMeanIt: true);
      return AnymeXPopupMenuButton<bool>(
        title: 'Order',
        theme: Theme.of(context),
        items: [
          AnymeXMenuItem<bool>(
            title: 'Ascending',
            value: false,
            leadingIcon: Icons.arrow_upward_rounded,
            trailing: !desc
                ? Icon(Icons.check_rounded, size: 16, color: colors.primary)
                : null,
            color: !desc ? colors.primary : null,
            onTap: () {
              if (isDescending.value) sortToggle();
            },
          ),
          AnymeXMenuItem<bool>(
            title: 'Descending',
            value: true,
            leadingIcon: Icons.arrow_downward_rounded,
            trailing: desc
                ? Icon(Icons.check_rounded, size: 16, color: colors.primary)
                : null,
            color: desc ? colors.primary : null,
            onTap: () {
              if (!isDescending.value) sortToggle();
            },
          ),
        ],
        child: Container(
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
                desc ? 'Descending' : 'Ascending',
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
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isLoading = widget.controller.isChaptersLoading.value;

      return CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color:
                    Theme.of(context).colorScheme.surfaceContainer.opaque(0.3),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color:
                      context.colors.outline.opaque(0.2, iReallyMeanIt: true),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context)
                      .colorScheme
                      .shadow
                      .opaque(0.08, iReallyMeanIt: true),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              sliver: SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(child: _buildHeader(context)),
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    if (isLoading)
                      const SliverToBoxAdapter(
                        child: SizedBox(
                          height: 500,
                          child: Center(child: AnymeXProgressIndicator()),
                        ),
                      )
                    else if (chunkedChapters.isEmpty)
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 240,
                          child: Center(
                            child: AnymeXText(context.l10n.noChaptersFound),
                          ),
                        ),
                      )
                    else ...[
                      SliverToBoxAdapter(child: _buildChapterRanges()),
                      const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      _buildChapterGrid(context),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 250)),
        ],
      );
    });
  }

  Widget _buildHeader(BuildContext context) {
    return Obx(() {
      final controller = widget.controller;
      final title = controller.searchedTitle.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SourceSelectorWidget(
            activeSource: controller.activeSource.value,
            installedSources: _sourceController.installedNovelExtensions,
            isManga: false,
            label: context.l10n.selectNovelSource,
            onSourceSelected: (source) {
              controller.switchSource(source);
            },
          ),
          const SizedBox(height: 10),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainer
                  .opaque(0.3),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: context.colors.outline.opaque(0.2, iReallyMeanIt: true),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: AnymeXText(title.isEmpty ? controller.initialMedia.title : title,
                    variant: TextVariant.semiBold,
                    size: 14,
                    color: title.contains('No Match Found')
                        ? context.colors.error
                        : context.colors.primary,
                    maxLines: 1,
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () {
                    showWrongTitleModal(
                      context,
                      controller.initialMedia.title,
                      (selected) async {
                        final media =
                            Media.froXMedia(selected, ItemType.novel);
                        await controller.getDetailsFromSource(media);
                        final key =
                            '${controller.activeSource.value?.id}-${controller.initialMedia.id}';
                        DynamicKeys.mappedMediaTitle
                            .set(key, selected.title);
                      },
                      isNovel: true,
                      mediaId: controller.initialMedia.id.toString(),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .opaque(0.4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context)
                            .colorScheme
                            .outline
                            .opaque(0.3),
                      ),
                    ),
                    child: AnymeXText(context.l10n.wrongTitle,
                      size: 12,
                      variant: TextVariant.semiBold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AnymeXText(context.l10n.chapters,
                variant: TextVariant.bold,
                size: 18,
              ),
              const Spacer(),
              if (controller.hasInitialSource)
                Obx(() => controller.isSyncing.value
                    ? const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        onPressed: controller.syncDetails,
                        tooltip: context.l10n.syncDetails,
                        icon: const Icon(Icons.sync_rounded),
                      )),
              IconButton(
                onPressed: sortToggle,
                icon: const Icon(Icons.sort_rounded),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _buildChapterRanges() {
    return Row(
      children: [
        Flexible(
          child: ChapterRanges(
            selectedChunkIndex: selectedChunkIndex,
            onChunkSelected: (v) => selectedChunkIndex.value = v,
            chunks: chunkedChapters.toList(growable: false),
          ),
        ),
        const SizedBox(width: 8),
        _buildOrderPill(context),
      ],
    );
  }

  Widget _buildChapterGrid(BuildContext context) {
    final auth = Get.find<ServiceHandler>();
    final userProgress =
        _getUserProgress(auth, widget.controller.media.value.id);
    final offlineStorage = Get.find<OfflineStorageController>();
    final savedManga =
        offlineStorage.getMangaById(widget.controller.media.value.id) ??
            offlineStorage.getNovelById(widget.controller.media.value.id);
    final readChaptersList = savedManga?.readChapters ?? <Chapter>[];

    final readChapter = readChaptersList.firstWhereOrNull(
      (c) => c.number == userProgress.toDouble(),
    );

    final continueChapter = _findContinueChapter(
      filteredChapters,
      savedManga,
      auth,
    );

    return SuperSliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final chapter = filteredChapters[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ChapterListItem(
              controller: widget.controller,
              onTap: () {
                widget.controller.goToReader(
                  chapter,
                  filteredChapters: filteredChapters,
                );
              },
              chapter: chapter,
              readChapter: readChapter,
              continueChapter: continueChapter,
            ),
          );
        },
        childCount: filteredChapters.length,
      ),
    );
  }

  @override
  void dispose() {
    _selectedChunkWorker?.dispose();
    _chaptersWorker?.dispose();
    super.dispose();
  }
}

extension ChapterMapper on XEpisode {
  Chapter toChapter() {
    final chapterNumber =
        double.tryParse(episodeNumber) ?? double.tryParse(number ?? '') ?? 0;

    return Chapter(
      title: name,
      link: url,
      number: chapterNumber,
      releaseDate: dateUpload != null && dateUpload!.isNotEmpty
          ? calcTime(dateUpload!)
          : "",
      scanlator: scanlator,
      thumbnail: thumbnail,
      scanlators: scanlators,
      volume: volume,
      language: language,
      contentAccess: contentAccess,
      unlockAt: unlockAt,
      note: note,
      hasMusic: hasMusic,
      stats: stats,
    );
  }
}
