// screens/watch_offline.dart
// ignore_for_file: deprecated_member_use

import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/database/isar_models/video.dart' as h;
import 'package:anymex/screens/local_source/controller/local_source_controller.dart';
import 'package:anymex/screens/local_source/model/detail_result.dart';
import 'package:anymex/screens/local_source/player/offline_player.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/screens/downloads/widgets/video_thumbnail_widget.dart';
import 'package:path/path.dart' as path;

class WatchOffline extends StatefulWidget {
  const WatchOffline({super.key});

  @override
  State<WatchOffline> createState() => _WatchOfflineState();
}

class _WatchOfflineState extends State<WatchOffline> {
  final LocalSourceController controller = Get.put(LocalSourceController());
  final TextEditingController searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    controller.dispose();
    Get.delete<LocalSourceController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) {
        if (!didPop) {
          bool shouldPop = controller.handleBackButton();
          if (shouldPop) {
            Navigator.pop(context);
          }
        }
      },
      child: AnymeXScaffold(
  body: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.opaque(0.4),
            ),
            child: Column(
              children: [
                _buildAppBar(theme, controller),
                Expanded(
                  child: _buildContent(theme, controller),
                ),
              ],
            ),
          )
),
    );
  }

  Widget _buildAppBar(ThemeData theme, LocalSourceController controller) {
    return Obx(() {
      final mode = controller.viewMode.value;
      final subtitle = mode == ViewMode.search
          ? context.l10n.searchStuffToDownload
          : mode == ViewMode.download
              ? 'AnymeX Downloads'
              : controller.currentDirectoryName;
      final canGoUp =
          controller.canNavigateBack || controller.canNavigateBackDownload;
      final canChangeDir =
          mode == ViewMode.local && controller.hasSelectedDirectory.value;

      final actions = <Widget>[
        if (canGoUp)
          IconButton(
            onPressed: () => controller.handleBackButton(),
            tooltip: context.l10n.back,
            icon: Icon(
              Icons.arrow_upward_rounded,
              color: theme.colorScheme.onSurface,
              size: 20,
            ),
          ),
        if (canChangeDir)
          IconButton(
            onPressed: () => controller.handleTabSwitch(ViewMode.local),
            tooltip: context.l10n.selectDirectory,
            icon: Icon(
              Iconsax.folder_open,
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ),
      ];

      return AnymeXHeader(
        title: context.l10n.localLibrary,
        subtitle: subtitle,
        action: actions.isEmpty
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: actions,
              ),
      );
    });
  }

  Widget _buildContent(ThemeData theme, LocalSourceController controller) {
    return Obx(() {
      if (controller.viewMode.value == ViewMode.search) {
        return _buildSearchContent(theme, controller);
      }

      if (controller.viewMode.value == ViewMode.download) {
        return _buildItemGrid(theme, controller, isDownloads: true);
      }

      if (controller.isLoading.value) {
        return _buildLoadingState(theme);
      }

      if (!controller.hasPermission.value) {
        return _buildPermissionDeniedState(theme, controller);
      }

      if (!controller.hasSelectedDirectory.value) {
        return _buildNoDirectorySelectedState(theme, controller);
      }

      return _buildItemGrid(theme, controller);
    });
  }

  Widget _buildSearchContent(
      ThemeData theme, LocalSourceController controller) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              _buildModernViewSwitcher(controller),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _buildSearchBar(theme, controller)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSearchResults(theme, controller),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme, LocalSourceController controller) {
    return AnymeXSearchBar(
      controller: searchController,
      hintText: context.l10n.searchAnimeMovies,
      prefixIcon: Icon(
        Iconsax.search_normal,
        color: theme.colorScheme.onSurface.opaque(0.5),
        size: 20,
      ),
      height: 48,
      borderRadius: 16,
      backgroundColor: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
      borderColor: theme.colorScheme.outline.opaque(0.2),
      onSubmitted: (value) {
        if (value.isNotEmpty) {
          controller.search(value);
        }
      },
      trailing: [
        IconButton(
          onPressed: () {
            if (searchController.text.isNotEmpty) {
              controller.search(searchController.text);
            }
          },
          icon: Icon(
            Iconsax.search_normal,
            color: theme.colorScheme.primary,
            size: 20,
          ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(
      ThemeData theme, LocalSourceController controller) {
    return Obx(() {
      if (controller.isLoadingServers.value) {
        return _buildMediaLoadingState(theme);
      }

      if (controller.isLoadingMedia.value) {
        return _buildMediaLoadingState(theme);
      }
      if (controller.isSearching.value) {
        return _buildSearchLoadingState(theme);
      }

      if (controller.searchResults.isEmpty) {
        return _buildNoSearchResultsState(theme);
      }

      if (controller.selectedVideos.isNotEmpty) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:
                getResponsiveValue(context, mobileValue: 1, desktopValue: 2),
            mainAxisExtent: 130,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: controller.selectedVideos.length,
          itemBuilder: (context, index) {
            return _buildServerTile(
                theme, controller.selectedVideos[index]);
          },
        );
      }

      if (controller.selectedSeason.value != null) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:
                getResponsiveValue(context, mobileValue: 1, desktopValue: 2),
            mainAxisExtent: 130,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: controller.selectedSeason.value?.episodes.length,
          itemBuilder: (context, index) {
            return _buildEpisodesTile(
                theme, controller.selectedSeason.value!.episodes[index]);
          },
        );
      }

      if (controller.selectedMedia.value != null) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:
                getResponsiveValue(context, mobileValue: 1, desktopValue: 2),
            mainAxisExtent: 130,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: controller.selectedMedia.value?.seasons.length,
          itemBuilder: (context, index) {
            return _buildSeasonsTile(
                theme, controller.selectedMedia.value!.seasons[index]);
          },
        );
      }

      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:
              getResponsiveValue(context, mobileValue: 1, desktopValue: 2),
          mainAxisExtent: 130,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: controller.searchResults.length,
        itemBuilder: (context, index) {
          return _buildSearchResultTile(theme, controller.searchResults[index]);
        },
      );
    });
  }

  Widget _buildSearchLoadingState(ThemeData theme) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnymeXProgressIndicator(
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            AnymeXText(
              context.l10n.searching,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaLoadingState(ThemeData theme) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnymeXProgressIndicator(
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            AnymeXText(
              context.l10n.loadingMedia,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoSearchResultsState(ThemeData theme) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Iconsax.search_normal,
              size: 48,
              color: theme.colorScheme.onSurface.opaque(0.3),
            ),
            const SizedBox(height: 16),
            AnymeXText(
              searchController.text.isEmpty
                  ? context.l10n.searchSomething
                  : 'No results found',
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            AnymeXText(
              searchController.text.isEmpty
                  ? context.l10n.searchExamplesHint
                  : context.l10n.trySearchingDifferentKeywords,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.5),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResultTile(ThemeData theme, XMedia? searchResult) {
    String title = searchResult?.title ?? 'Unknown Title';
    String poster = searchResult?.cover ?? '';
    Map<String, dynamic> otherData = jsonDecode(searchResult?.author ?? '');

    return GestureDetector(
      onTap: () async => await controller.onSearchResultTap(searchResult),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: theme.colorScheme.outline.opaque(0.1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: theme.colorScheme.primary.opaque(0.1),
                  border: Border.all(
                    color: theme.colorScheme.primary.opaque(0.3),
                  ),
                ),
                child: _buildPosterWidget(theme, poster),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(title,
                      maxLines: 2,
                      size: 16,
                      variant: TextVariant.semiBold,
                      overflow: TextOverflow.ellipsis,
                      isMarquee: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (otherData['type'].isNotEmpty)
                          _buildInfoChip(
                            theme,
                            otherData['type'].toString().toUpperCase(),
                            Iconsax.document,
                          ),
                        5.width(),
                        if (otherData['rating'].isNotEmpty)
                          _buildInfoChip(
                            theme,
                            otherData['rating'].toString(),
                            Iconsax.star5,
                          ),
                        // 5.width(),
                        // if (otherData['year'].isNotEmpty)
                        //   _buildInfoChip(
                        //     theme,
                        //     otherData['year'].toString(),
                        //     Iconsax.calendar,
                        //   ),
                      ],
                    )
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: theme.colorScheme.onSurface.opaque(0.5),
                size: 16,
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeasonsTile(ThemeData theme, DetailSeasons season) {
    String title = season.title;

    return GestureDetector(
      onTap: () => controller.onSeasonTap(season),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: theme.colorScheme.outline.opaque(0.1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: theme.colorScheme.primary.opaque(0.1),
                  border: Border.all(
                    color: theme.colorScheme.primary.opaque(0.3),
                  ),
                ),
                child: _buildPosterWidget(theme, season.poster),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(title,
                      maxLines: 2,
                      size: 16,
                      variant: TextVariant.semiBold,
                      overflow: TextOverflow.ellipsis,
                      isMarquee: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildInfoChip(
                          theme,
                          controller.selectedMedia.value?.title ?? '',
                          Iconsax.archive,
                        ),
                      ],
                    )
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: theme.colorScheme.onSurface.opaque(0.5),
                size: 16,
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEpisodesTile(ThemeData theme, DetailEpisode? chapter) {
    String title = chapter?.title ?? 'Unknown Title';

    return GestureDetector(
      onTap: () async => await controller.onEpisodeTap(chapter),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: theme.colorScheme.outline.opaque(0.1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: theme.colorScheme.primary.opaque(0.1),
                  border: Border.all(
                    color: theme.colorScheme.primary.opaque(0.3),
                  ),
                ),
                child: _buildPosterWidget(theme, chapter!.poster),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(title,
                      maxLines: 2,
                      size: 16,
                      variant: TextVariant.semiBold,
                      overflow: TextOverflow.ellipsis,
                      isMarquee: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildInfoChip(
                          theme,
                          controller.selectedSeason.value?.title ?? '',
                          Iconsax.archive,
                        ),
                      ],
                    )
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: theme.colorScheme.onSurface.opaque(0.5),
                size: 16,
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServerTile(ThemeData theme, h.Video? video) {
    return GestureDetector(
      onTap: () async => await controller.downloadVideo(video!),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: theme.colorScheme.outline.opaque(0.1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: theme.colorScheme.primary.opaque(0.1),
                  border: Border.all(
                    color: theme.colorScheme.primary.opaque(0.3),
                  ),
                ),
                child: _buildPosterWidget(theme, ''),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(
                      video?.quality ?? 'Auto',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.download_rounded,
                color: theme.colorScheme.onSurface.opaque(0.5),
                size: 16,
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPosterWidget(ThemeData theme, String posterUrl) {
    if (posterUrl.isEmpty) {
      return Center(
        child: Icon(
          Iconsax.video_play,
          color: theme.colorScheme.primary,
          size: 32,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AnymeXImage(
        imageUrl: posterUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        radius: 0,
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return SizedBox(
      height: Get.height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnymeXProgressIndicator(
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.loadingMediaFiles,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionDeniedState(
      ThemeData theme, LocalSourceController controller) {
    return Container(
      height: Get.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_off_outlined,
              size: 64,
              color: theme.colorScheme.onSurface.opaque(0.5),
            ),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.storagePermissionRequired,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.pleaseGrantStoragePermissionToBrowse,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            AnymeXButton(
              onTap: controller.checkPermissionAndShowPicker,
              backgroundColor: theme.colorScheme.primary.opaque(0.4),
              foregroundColor: theme.colorScheme.onPrimary,
              borderRadius: BorderRadius.circular(12),
              height: 44,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.folder_open),
                  const SizedBox(width: 8),
                  AnymeXText(context.l10n.grantPermission),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoDirectorySelectedState(
      ThemeData theme, LocalSourceController controller) {
    return Container(
      height: Get.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_outlined,
              size: 64,
              color: theme.colorScheme.onSurface.opaque(0.5),
            ),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.selectMediaDirectory,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.chooseADirectoryToBrowseYour,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            AnymeXButton(
              onTap: controller.showDirectoryPicker,
              backgroundColor: theme.colorScheme.primary.opaque(0.4),
              foregroundColor: theme.colorScheme.onPrimary,
              borderRadius: BorderRadius.circular(12),
              height: 44,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.folder_open),
                  const SizedBox(width: 8),
                  AnymeXText(context.l10n.selectDirectory),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, LocalSourceController controller) {
    return Container(
      height: Get.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.movie_filter_outlined,
              size: 64,
              color: theme.colorScheme.onSurface.opaque(0.5),
            ),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.noMediaFilesFound,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.thisDirectoryContainsNoSupportedMedia,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurface.opaque(0.7),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemGrid(ThemeData theme, LocalSourceController controller,
      {bool isDownloads = false}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildModernViewSwitcher(controller),
          const SizedBox(height: 16),
          Obx(() {
            final items = isDownloads
                ? controller.downloadItems
                : controller.currentItems;

            if (items.isEmpty) {
              return _buildEmptyState(theme, controller);
            }

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: getResponsiveValue(context,
                    mobileValue: 1, desktopValue: 2),
                mainAxisExtent: 130,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return _buildItemTile(theme, controller, item, index);
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildModernViewSwitcher(LocalSourceController controller) {
    return Obx(() {
      final supportsDownloads = controller.supportsDownloads.value;
      final modes = <ViewMode>[
        if (supportsDownloads) ViewMode.search,
        if (supportsDownloads) ViewMode.download,
        ViewMode.local,
      ];
      final tabs = <String>[
        if (supportsDownloads) context.l10n.search,
        if (supportsDownloads) context.l10n.download,
        context.l10n.local,
      ];
      final icons = <IconData?>[
        if (supportsDownloads) Iconsax.search_normal,
        if (supportsDownloads) Icons.download_rounded,
        Iconsax.folder_open,
      ];
      final selectedIdx = modes.indexOf(controller.viewMode.value);

      return AnymeXTabBar(
        selectTabs: tabs,
        icons: icons,
        selectedIndex: selectedIdx < 0 ? 0 : selectedIdx,
        onTabSelected: (index) {
          controller.handleTabSwitch(modes[index]);
        },
      );
    });
  }

  Widget _buildItemTile(ThemeData theme, LocalSourceController controller,
      FileSystemEntity item, int index) {
    String itemName = path.basename(item.path);
    bool isDirectory = item is Directory;
    String extension = isDirectory ? '' : path.extension(item.path);
    String fileSize =
        !isDirectory && item is File ? controller.getFileSize(item) : '';
    bool isVideoFile = !isDirectory &&
        controller.watchableExtensions.contains(extension.toLowerCase());

    return GestureDetector(
      onTap: () {
        if (isDirectory) {
          controller.navigateToFolder(item.path);
        } else {
          // Build episode list from all video files in the current directory
          final allVideoFiles = controller.currentModeItems
              .whereType<File>()
              .where((f) => controller.watchableExtensions
                  .contains(path.extension(f.path).toLowerCase()))
              .toList();

          final episodeList = allVideoFiles
              .map((f) => LocalEpisode(
                    path: f.path,
                    name: path.basename(f.path),
                    folderName: controller.currentDirectoryName,
                  ))
              .toList();

          navigate(() => OfflineWatchPage(
              episodeList: episodeList,
              episode: LocalEpisode(
                  path: item.path,
                  name: itemName,
                  folderName: controller.currentDirectoryName)));
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: theme.colorScheme.outline.opaque(0.1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: isVideoFile ? 104 : 60,
                height: isVideoFile ? 60 : 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDirectory
                      ? theme.colorScheme.secondary
                          .opaque(0.1, iReallyMeanIt: true)
                      : theme.colorScheme.primary
                          .opaque(0.1, iReallyMeanIt: true),
                  border: Border.all(
                    color: isDirectory
                        ? theme.colorScheme.secondary
                            .opaque(0.3, iReallyMeanIt: true)
                        : theme.colorScheme.primary
                            .opaque(0.3, iReallyMeanIt: true),
                  ),
                ),
                child: _buildThumbnailWidget(
                    theme, controller, item, isDirectory, isVideoFile),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(
                      itemName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (!isDirectory) ...[
                          _buildInfoChip(
                            theme,
                            extension.toUpperCase().substring(1),
                            Iconsax.document_text,
                          ),
                          const SizedBox(width: 8),
                          _buildInfoChip(
                            theme,
                            fileSize,
                            Iconsax.archive,
                          ),
                          const SizedBox(width: 8),
                          _buildInfoChip(theme, 'Play', Iconsax.play5,
                              isFilled: true),
                        ] else ...[
                          _buildInfoChip(
                            theme,
                            'FOLDER',
                            Iconsax.folder,
                          ),
                        ]
                      ],
                    ),
                  ],
                ),
              ),
              isDirectory
                  ? Icon(
                      Iconsax.arrow_right_3,
                      color: theme.colorScheme.onSurface
                          .opaque(0.5, iReallyMeanIt: true),
                    )
                  : const SizedBox.shrink()
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(ThemeData theme, String text, IconData icon,
      {bool isFilled = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isFilled
            ? theme.colorScheme.primary
            : theme.colorScheme.secondary.opaque(0.1, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.secondary.opaque(0.3, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: isFilled
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.secondary,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: AnymeXText(
              text,
              style: theme.textTheme.labelSmall?.copyWith(
                color: isFilled
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.secondary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnailWidget(
      ThemeData theme,
      LocalSourceController controller,
      FileSystemEntity item,
      bool isDirectory,
      bool isVideoFile) {
    if (isDirectory) {
      return Center(
        child: Icon(
          Icons.folder_outlined,
          color: theme.colorScheme.secondary,
          size: 32,
        ),
      );
    }

    if (isVideoFile) {
      return VideoThumbnailWidget(
        videoPath: item.path,
        width: 104,
        height: 60,
        borderRadius: BorderRadius.circular(12),
        fallback: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.opaque(0.1, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Icon(
              Icons.movie_outlined,
              color: theme.colorScheme.primary,
              size: 32,
            ),
          ),
        ),
      );
    }

    return Center(
      child: Icon(
        Icons.movie_outlined,
        color: theme.colorScheme.primary,
        size: 32,
      ),
    );
  }
}
