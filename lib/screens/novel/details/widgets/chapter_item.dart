import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/screens/downloads/services/novel_downloader.dart';
import 'package:anymex/screens/novel/details/controller/details_controller.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/animation/slide_scale.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:get/get.dart';

class ChapterListItem extends StatelessWidget {
  final NovelDetailsController controller;
  final VoidCallback onTap;
  final Chapter chapter;
  final Chapter? readChapter;
  final Chapter? continueChapter;

  const ChapterListItem({
    super.key,
    required this.onTap,
    required this.controller,
    required this.chapter,
    this.readChapter,
    this.continueChapter,
  });

  @override
  Widget build(BuildContext context) {
    final anilistData = controller.media.value;
    final offlineStorage = Get.find<OfflineStorageController>();

    final savedChaps =
        offlineStorage.getReadChapter(anilistData.id, chapter.number!);
    final isSelected = (chapter.link != null &&
            chapter.link!.isNotEmpty &&
            continueChapter?.link != null &&
            continueChapter!.link!.isNotEmpty)
        ? chapter.link == continueChapter!.link
        : (chapter.number == continueChapter?.number &&
            chapter.scanlator == continueChapter?.scanlator);
    final novSavedPage = savedChaps?.pageNumber;
    final novSavedTotal = savedChaps?.totalPages;
    final isPageComplete = novSavedPage != null &&
        novSavedTotal != null &&
        novSavedTotal > 0 &&
        (novSavedPage >= novSavedTotal ||
            novSavedPage >= novSavedTotal - 1 ||
            (novSavedPage / novSavedTotal) >= 0.95);
    final isOffsetComplete = savedChaps != null &&
        savedChaps.currentOffset != null &&
        savedChaps.maxOffset != null &&
        savedChaps.maxOffset! > 0 &&
        (savedChaps.currentOffset! / savedChaps.maxOffset!) >= 0.95;

    final bool alreadyRead;
    final auth = Get.find<ServiceHandler>();
    if (auth.isLoggedIn.value &&
        auth.serviceType.value != ServicesType.extensions) {
      final userProgress = auth.onlineService.mangaList
          .firstWhereOrNull((e) => e.id == anilistData.id)
          ?.episodeCount;
      final progressNum = double.tryParse(userProgress ?? '')?.toInt() ?? 0;
      alreadyRead = (chapter.number != null && chapter.number! <= progressNum) ||
          isPageComplete ||
          isOffsetComplete;
    } else {
      alreadyRead = isPageComplete || isOffsetComplete;
    }

    return SlideAndScaleAnimation(
      child: AnymexOnTap(
        onTap: onTap,
        onLongPress: () => _showChapterOptionsSheet(context, alreadyRead),
        child: Opacity(
          opacity: alreadyRead ? 0.5 : 1,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isSelected
                  ? context.colors.secondary.withAlpha(100)
                  : Theme.of(context)
                      .colorScheme
                      .secondaryContainer
                      .opaque(0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildChapterProgress(context, savedChaps ?? Chapter()),
                const SizedBox(width: 15),
                _buildChapterInfo(context, savedChaps),
                const Spacer(),
                _buildDownloadButton(context),
                const SizedBox(width: 6),
                _buildReadButton(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showChapterOptionsSheet(BuildContext context, bool alreadyRead) {
    final media = controller.media.value;
    final offlineStorage = Get.find<OfflineStorageController>();
    final items = <({
      String title,
      String subtitle,
      IconData icon,
      VoidCallback onTap,
    })>[
      (
        title: alreadyRead ? 'Mark as unread' : 'Mark as read',
        subtitle: alreadyRead
            ? 'Remove Chapter ${chapter.formattedNumber} from read history'
            : 'Save Chapter ${chapter.formattedNumber} as read',
        icon: alreadyRead
            ? Icons.visibility_off_rounded
            : Icons.check_circle_outline_rounded,
        onTap: () async {
          if (alreadyRead) {
            await offlineStorage.removeReadChapter(media.id, chapter);
          } else {
            if (offlineStorage.getNovelById(media.id) == null) {
              await offlineStorage.addOrUpdateNovel(
                media,
                controller.chapters,
                chapter,
                controller.activeSource.value,
              );
            }
            final copy = Chapter.fromJson(chapter.toJson());
            final total = (copy.totalPages ?? 0) > 0 ? copy.totalPages! : 1;
            copy.totalPages = total;
            copy.pageNumber = total;
            await offlineStorage.addOrUpdateReadChapter(
              media.id,
              copy,
              source: controller.activeSource.value,
            );
          }
        },
      ),
    ];

    AnymeXSheet(
      title: 'Chapter ${chapter.formattedNumber}',
      message: chapter.title?.trim().isNotEmpty == true
          ? chapter.title!.trim()
          : media.title,
      showDragHandle: true,
      contentWidget: AnymeXTileBuilder(
        items: items,
        isSelection: false,
        getTitle: (item) => item.title,
        getSubtitle: (item) => item.subtitle,
        getIcon: (item) => item.icon,
        showChevron: (_) => true,
        onItemPressed: (item) {
          Navigator.pop(context);
          item.onTap();
        },
      ),
    ).show(context);
  }

  Widget _buildDownloadButton(BuildContext context) {
    final source = controller.activeSource.value;
    final media = controller.media.value;
    final extName = source?.name ?? chapter.sourceName ?? 'Novel';
    final isDownloading = false.obs;
    final isDownloaded = false.obs;

    NovelDownloader.isChapterDownloaded(
      extensionName: extName,
      mediaTitle: media.title,
      chapter: chapter,
    ).then((exists) => isDownloaded.value = exists);

    if (source == null || (chapter.link?.isEmpty ?? true)) {
      return const SizedBox.shrink();
    }

    return Obx(() {
      if (isDownloading.value) {
        return const SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      return IconButton(
        visualDensity: VisualDensity.compact,
        icon: Icon(
          isDownloaded.value
              ? Icons.download_done_rounded
              : Icons.download_rounded,
          size: 20,
          color: isDownloaded.value
              ? context.colors.primary
              : context.colors.onSurfaceVariant,
        ),
        onPressed: () async {
          isDownloading.value = true;
          try {
            final saved = await NovelDownloader.downloadChapter(
              source: source,
              media: media.toOfflineMedia(),
              chapter: chapter,
              extensionName: extName,
            );
            isDownloaded.value = saved != null;
            if (saved != null) {
              snackBar('Downloaded ${chapter.title ?? 'chapter'}');
            } else {
              errorSnackBar('Could not download chapter');
            }
          } catch (e) {
            errorSnackBar('Download failed: $e');
          } finally {
            isDownloading.value = false;
          }
        },
      );
    });
  }

  Widget _buildChapterProgress(BuildContext context, Chapter savedChap) {
    final totalPages = savedChap.totalPages ?? 1;
    final currentPage = savedChap.pageNumber ?? 0;
    final progress =
        totalPages > 0 ? (currentPage / totalPages).clamp(0.0, 1.0) : 0.0;
    final progressPercentage = (progress * 100).toInt();

    if (progressPercentage > 0) {
      return _buildReadChapter(context, savedChap);
    }

    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: BorderRadius.circular(16.multiplyRadius()),
        boxShadow: [glowingShadow(context)],
      ),
      child: AnymeXText(chapter.formattedNumber,
        variant: TextVariant.bold,
        color: context.colors.onPrimary,
      ),
    );
  }

  Widget _buildReadChapter(BuildContext context, Chapter chapter) {
    final totalPages = chapter.totalPages ?? 1;
    final currentPage = chapter.pageNumber ?? 0;
    final progress =
        totalPages > 0 ? (currentPage / totalPages).clamp(0.0, 1.0) : 0.0;

    return Container(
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
              color: context.colors.surfaceContainerHighest,
            ),
          ),
          SizedBox(
            width: 40,
            height: 40,
            child: AnymeXProgressIndicator(
              value: progress,
              strokeWidth: 4,
              backgroundColor: context.colors.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChapterInfo(BuildContext context, Chapter? savedChaps) {
    final progressText = savedChaps?.pageNumber != null
        ? ' (${savedChaps?.pageNumber}/${savedChaps?.totalPages})'
        : '';
    final chapterMetaLabel =
        (chapter.scanlator?.isNotEmpty ?? false) ? chapter.scanlator! : '';
    final chapterMetaText = [
      if (chapter.releaseDate?.isNotEmpty ?? false) calcTime(chapter.releaseDate!),
      if (chapterMetaLabel.isNotEmpty) chapterMetaLabel,
    ].join(' • ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: getResponsiveSize(context,
              mobileSize: Get.width * 0.4, desktopSize: 200),
          child: AnymeXText('${chapter.title}$progressText',
            variant: TextVariant.semiBold,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: getResponsiveSize(context,
              mobileSize: Get.width * 0.4, desktopSize: 200),
          child: AnymeXText(chapterMetaText.isNotEmpty
                ? chapterMetaText
                : calcTime(chapter.releaseDate ?? '0'),
            color: context.colors.inverseSurface.opaque(0.9),
            fontStyle: FontStyle.italic,
            maxLines: 2,
          ),
        ),
      ],
    );
  }

  Widget _buildReadButton(BuildContext context) {
    return Container(
      decoration: BoxDecoration(boxShadow: [glowingShadow(context)]),
      child: AnymeXContainerButton(
        onTap: onTap,
        radius: 12,
        width: 100,
        height: 40,
        color: context.colors.primary,
        child: AnymeXText(context.l10n.read,
          variant: TextVariant.semiBold,
          color: context.colors.onPrimary,
        ),
      ),
    );
  }
}
