import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/screens/extensions/widgets/cs_uitree_dialog.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/controller/media_details_controller.dart';
import 'package:anymex/screens/extensions/ExtensionSettings/ExtensionSettings.dart';
import 'package:anymex/screens/manga/widgets/chapter_list_builder.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/screens/anime/widgets/wrongtitle_modal.dart';
import 'package:anymex/widgets/common/content_error_widget.dart';
import 'package:anymex/widgets/common/no_source.dart';
import 'package:anymex/widgets/common/unified_source_section.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex_extension_runtime_bridge/Services/Aniyomi/Models/Source.dart';
import 'package:anymex_extension_runtime_bridge/Services/CloudStream/CloudStreamSourceMethods.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ChapterSection extends StatelessWidget {
  final dynamic searchedTitle;
  final dynamic anilistData;
  final RxList<Chapter>? chapterList;
  final RxBool chapterError;
  final String tag;

  const ChapterSection({
    super.key,
    required this.searchedTitle,
    required this.anilistData,
    required this.chapterList,
    required this.chapterError,
    required this.tag,
  });

  void openSourcePreferences(BuildContext context, Source active) async {
    if (active is CloudStreamSource) {
      if (Platform.isAndroid && active.hasSettings) {
        await CloudStreamSourceMethods(active).openNativeSettings();
      } else if (!Platform.isAndroid) {
        await showCsUiTreeSettings(context, active);
      }
      return;
    }
    navigate(() => SourcePreferenceScreen(source: active));
  }

  Future<void> handleLanguageChange(BuildContext context, String? value,
      MediaDetailsController controller) async {
    if (value == null) return;
    final activeSource = controller.activeSource.value as ASource?;
    if (activeSource == null || activeSource.langs == null) return;

    final newSubSource =
        activeSource.langs!.firstWhere((s) => s.id.toString() == value);
    controller.switchSource(newSubSource);
  }

  bool get _isLocalMedia =>
      anilistData is Media &&
      LocalLibraryPaths.isLocalMediaId((anilistData as Media).id);

  Widget _buildHeader(BuildContext context) {
    if (_isLocalMedia) {
      final controller = Get.find<MediaDetailsController>(tag: tag);
      final colors = context.colors;
      final mediaType = (anilistData as Media).mediaType;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainer.opaque(0.55, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.folder_rounded, size: 20, color: colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Obx(() => AnymeXText(
                    controller.searchedTitle.value.isNotEmpty
                        ? controller.searchedTitle.value
                        : 'Local Source',
                    size: 13,
                    variant: TextVariant.semiBold,
                    color: colors.onSurface,
                  )),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Rescan Local Folder',
              icon: Icon(Icons.refresh_rounded, size: 20, color: colors.primary),
              onPressed: () async {
                await LocalLibraryController.to.scanType(mediaType);
                controller.retryFetch();
              },
            ),
          ],
        ),
      );
    }

    final sourceController = Get.find<SourceController>();
    final isNovel = anilistData is Media &&
        (anilistData as Media).mediaType == ItemType.novel;

    return Obx(() {
      final installed = isNovel
          ? sourceController.installedNovelExtensions
          : sourceController.installedMangaExtensions;

      if (installed.isEmpty) {
        return const NoSourceSelectedWidget();
      }

      final activeSource = (isNovel
              ? sourceController.activeNovelSource.value
              : sourceController.activeMangaSource.value) ??
          installed.first;

      final titleText = searchedTitle is RxString
          ? searchedTitle.value
          : searchedTitle.toString();
      final controller = Get.find<MediaDetailsController>(tag: tag);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          UnifiedSourceSection(
            media: anilistData is Media
                ? anilistData
                : Media(serviceType: ServicesType.extensions),
            searchedTitle: titleText,
            activeSource: activeSource,
            installedSources: installed,
            onSourceSelected: (source) {
              controller.switchSource(source);
            },
            onSubSourceSelected: (sub) {
              handleLanguageChange(context, sub.id.toString(), controller);
            },
            onWrongTitleMapped: (manga) async {
              controller.chapterList.clear();
              await controller.fetchSourceDetailsFromMedia(
                Media.froXMedia(manga, (anilistData as Media).mediaType),
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      );
    });
  }

  Widget _buildChapterListSliver(BuildContext context) {
    return Obx(() {
      final controller = Get.find<MediaDetailsController>(tag: tag);
      final chapters = chapterList ?? controller.chapterList;
      final isLoading = controller.isLoading.value;
      final hasError = chapterError.value || controller.episodeError.value;

      if (isLoading) {
        return const SliverToBoxAdapter(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: AnymeXProgressIndicator(),
            ),
          ),
        );
      }

      if (hasError || chapters.isEmpty) {
        final isNovel = anilistData is Media &&
            (anilistData as Media).mediaType == ItemType.novel;
        return SliverToBoxAdapter(
          child: ContentErrorWidget(
            errorType: controller.errorType.value,
            errorMessage: controller.errorMessage.value,
            isManga: !isNovel,
            onRetry: () => controller.retryFetch(),
            onWrongTitle: () {
              final media = anilistData is Media
                  ? anilistData as Media
                  : controller.media.value;
              showWrongTitleModal(
                context,
                media.title,
                (manga) async {
                  controller.chapterList.clear();
                  await controller.fetchSourceDetailsFromMedia(
                    Media.froXMedia(manga, media.mediaType),
                  );
                },
                isManga: !isNovel,
                isNovel: isNovel,
                mediaId: media.id.toString(),
              );
            },
          ),
        );
      }

      return ChapterListBuilder(
        chapterList: chapters,
        anilistData: anilistData is Media ? anilistData : null,
        selectedScanlatorIndex: controller.selectedScanlatorIndex,
        onSettingsTap: () => _showChapterSettingsDialog(context),
        onChapterOpened: (chapter) {
          if (Get.isRegistered<MediaDetailsController>(tag: tag)) {
            Get.find<MediaDetailsController>(tag: tag)
                .bumpCurrentContentProgress(chapter.number?.toInt() ?? 0);
          }
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isNovel = anilistData is Media &&
        (anilistData as Media).mediaType == ItemType.novel;
    final installed = isNovel
        ? sourceController.installedNovelExtensions
        : sourceController.installedMangaExtensions;
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          sliver: SliverToBoxAdapter(child: _buildHeader(context)),
        ),
        if (installed.isNotEmpty || _isLocalMedia)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: _buildChapterListSliver(context),
          ),
      ],
    );
  }

  void _showChapterSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        final settings = Get.find<Settings>();
        return Obx(
          () => AnymeXDialog(
            title: context.l10n.chapterListSettings,
            onConfirm: () {},
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  context.l10n.layoutStyle,
                  variant: TextVariant.bold,
                  size: 14,
                ),
                const SizedBox(height: 8),
                for (final theme in MediaEntryTileTheme.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ProviderOptionTile(
                      title: theme.displayName,
                      subtitle: theme.description,
                      isSelected: MediaEntryTileTheme.fromId(
                            settings.chapterStyle,
                          ) ==
                          theme,
                      onTap: () {
                        settings.chapterStyle = theme.name;
                      },
                    ),
                  ),
                if (MediaEntryTileTheme.fromId(settings.chapterStyle) !=
                    MediaEntryTileTheme.grid) ...[
                  const SizedBox(height: 8),
                  const AnymeXText(
                    'Detail Mode',
                    variant: TextVariant.bold,
                    size: 14,
                  ),
                  const SizedBox(height: 8),
                  AnymeXSelectableGrid<MediaEntryTileMode>(
                    selectedValue: MediaEntryTileMode.fromId(
                      settings.entryTileMode,
                    ),
                    itemHeight: 40,
                    onSelected: (mode) {
                      settings.entryTileMode = mode.name;
                    },
                    items: [
                      for (final mode in MediaEntryTileMode.values)
                        AnymeXGridItem(value: mode, label: mode.displayName),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProviderOptionTile extends StatelessWidget {
  const _ProviderOptionTile({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primaryContainer.opaque(0.35, iReallyMeanIt: true)
                : colors.surfaceContainerHighest
                    .opaque(0.3, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colors.primary.opaque(0.4, iReallyMeanIt: true)
                  : colors.onSurface.opaque(0.1, iReallyMeanIt: true),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      title,
                      variant: TextVariant.semiBold,
                      size: 13,
                    ),
                    const SizedBox(height: 2),
                    AnymeXText(
                      subtitle,
                      size: 11,
                      color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  color: colors.primary,
                  size: 20,
                )
              else
                Icon(
                  Icons.circle_outlined,
                  color: colors.onSurface.opaque(0.4, iReallyMeanIt: true),
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
