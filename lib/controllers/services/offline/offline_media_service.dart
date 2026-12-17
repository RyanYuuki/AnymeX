import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/screens/library/local/local_library_page.dart';
import 'package:anymex/screens/library/local/local_media_grid.dart';
import 'package:anymex/screens/library/local/media_launchers.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/local_library/local_library_scanner.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_linear_indicator.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

class OfflineMediaService extends GetxController implements BaseService {
  @override
  bool get isDataLoaded => true;

  @override
  Future<void> fetchHomePage() async {
    await LocalLibraryController.to.ensureInitializedScan();
  }

  @override
  Future<void> refresh() => LocalLibraryController.to.scanAll();

  @override
  Future<Media> fetchDetails(FetchDetailsParams params) async {
    final controller = LocalLibraryController.to;
    final found = controller.findById(params.id);
    if (found != null) {
      final type = found.chapters?.isNotEmpty == true
          ? (found.mediaId?.contains('::novel::') == true
              ? ItemType.novel
              : ItemType.manga)
          : ItemType.anime;
      return Media.fromOfflineMedia(found, type);
    }
    return Media(
      id: params.id,
      title: 'Media',
      serviceType: ServicesType.offline,
    );
  }

  @override
  Future<List<Media>> search(SearchParams params) async {
    final q = params.query.trim().toLowerCase();
    final controller = LocalLibraryController.to;
    final results = <Media>[];
    void collect(List<OfflineMedia> list, ItemType type) {
      for (final entry in list) {
        final name = (entry.name ?? '').toLowerCase();
        if (q.isEmpty || name.contains(q)) {
          results.add(Media.fromOfflineMedia(entry, type));
        }
      }
    }

    if (params.isManga) {
      collect(controller.mangaEntries, ItemType.manga);
    } else {
      collect(controller.animeEntries, ItemType.anime);
    }
    return results;
  }

  @override
  void clearState() {}

  Widget _buildQuickActionsSection(BuildContext context) {
    final controller = LocalLibraryController.to;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AnymeXSectionBuilder(
        title: context.l10n.quickActions,
        margin: EdgeInsets.zero,
        children: [
          AnymeXTile(
            icon: Icons.add_circle_outline_rounded,
            title: context.l10n.addEntry,
            onTap: () => showAddLocalEntrySheet(context, ItemType.anime),
          ),
          AnymeXTile(
            icon: Icons.link_rounded,
            title: context.l10n.playUrlHeaders,
            onTap: () => showPlayUrlHeadersSheet(context, controller),
          ),
          AnymeXTile(
            icon: Icons.bolt_rounded,
            title: context.l10n.playMagnetTorrent,
            onTap: () => showPlayMagnetSheet(context),
          ),
          AnymeXTile(
            icon: Icons.video_file_outlined,
            title: context.l10n.pickMediaFile,
            onTap: () => pickAndPlayLocalMediaFile(context),
          ),
          AnymeXTile(
            icon: Icons.folder_copy_outlined,
            title: context.l10n.manageFolders,
            onTap: () => navigate(() => const LocalLibraryPage()),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentStreamsSection(BuildContext context) {
    final controller = LocalLibraryController.to;
    return Obx(() {
      final streams = controller.streamHistory;
      if (streams.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: AnymeXSectionBuilder(
          title: context.l10n.recentStreams,
          margin: EdgeInsets.zero,
          children: [
            for (final entry in streams.take(6))
              AnymeXTile(
                icon: Icons.play_circle_outline_rounded,
                title: entry.title.isNotEmpty ? entry.title : entry.url,
                subtitle: entry.url,
                onTap: () => showPlayUrlHeadersSheet(
                  context,
                  controller,
                  initial: entry,
                ),
              ),
          ],
        ),
      );
    });
  }

  Widget _buildGridSection(
    BuildContext context,
    String title,
    RxList<OfflineMedia> entries,
    ItemType type,
  ) {
    return Obx(() {
      if (entries.isEmpty) return const SizedBox.shrink();
      return LocalMediaGrid(
        entries: entries.toList(),
        type: type,
        title: title,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        tagPrefix: 'offline-service',
      );
    });
  }

  Widget _buildTypeTabWidget(BuildContext context, ItemType type) {
    final controller = LocalLibraryController.to;
    controller.ensureInitializedScan();
    return Obx(() {
      final groups = controller.foldersForType(type);
      final isAllMode = controller.isAllFoldersMode.value;
      final isScanning = controller.isScanning.value;
      final scanProgress = controller.scanProgress.value;
      final scanFolder = controller.scanStatusFolder.value;
      final colors = context.colors;

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isScanning) ...[
              AnymeXLinearIndicator(
                value: scanProgress > 0 && scanProgress < 1
                    ? scanProgress
                    : null,
              ),
              if (scanFolder.isNotEmpty) ...[
                const SizedBox(height: 6),
                AnymeXText(
                  scanFolder,
                  size: 12,
                  color: colors.onSurfaceVariant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: AnymeXPills(
                    style: PillStyle.connective,
                    scrollable: false,
                    expandEqually: true,
                    items: [
                      PillItem(
                        label: context.l10n.allFolders,
                        icon: Icons.folder_copy_outlined,
                        isSelected: isAllMode,
                        onTap: () => controller.setFolderScanMode(true),
                      ),
                      PillItem(
                        label: context.l10n.selectedFolders,
                        icon: Icons.folder_special_outlined,
                        isSelected: !isAllMode,
                        onTap: () => controller.setFolderScanMode(false),
                      ),
                    ],
                  ),
                ),
                if (isAllMode && groups.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: context.l10n.selectAllFolders,
                    icon: Icon(Icons.done_all_rounded, color: colors.primary),
                    onPressed: () => controller.selectAllFolders(type),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (groups.isEmpty)
              AnymeXTile(
                icon: Icons.folder_off_outlined,
                title: context.l10n.noMediaFoldersFound,
                subtitle: context.l10n.manageFolders,
                onTap: () => navigate(() => LocalLibraryPage(initialType: type)),
              )
            else
              AnymeXSectionBuilder(
                title: isAllMode
                    ? context.l10n.allFolders
                    : context.l10n.selectedFolders,
                margin: EdgeInsets.zero,
                children: [
                  for (final LocalFolderGroup group in groups)
                    AnymeXTile(
                      icon: group.isDefault
                          ? Icons.folder_special_rounded
                          : Icons.folder_rounded,
                      title: group.name,
                      subtitle: group.path,
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer
                              .opaque(0.6, iReallyMeanIt: true),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: AnymeXText(
                          context.l10n.folderItemCount(group.itemCount),
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      onTap: () =>
                          navigate(() => LocalLibraryPage(initialType: type)),
                    ),
                ],
              ),
          ],
        ),
      );
    });
  }

  Widget _buildSimpleEntriesWidget(
    BuildContext context,
    ItemType type,
    String title,
  ) {
    final controller = LocalLibraryController.to;
    controller.ensureInitializedScan();
    Future<void> addFolder() async {
      try {
        final picked = await FilePicker.platform.getDirectoryPath();
        if (picked == null || picked.trim().isEmpty) return;
        await controller.addCustomFolder(type, picked);
        if (context.mounted) {
          snackBar(context.l10n.addedFolder(p.basename(picked)));
        }
      } catch (e) {
        if (context.mounted) {
          errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
        }
      }
    }

    return Obx(() {
      final entries = controller.entriesForType(type);
      final pills = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: AnymeXPills(
          style: PillStyle.standalone,
          items: [
            PillItem(
              label: context.l10n.addEntry,
              icon: Icons.add_circle_outline_rounded,
              isSelected: false,
              onTap: () => showAddLocalEntrySheet(context, type),
            ),
            PillItem(
              label: context.l10n.addCustomFolder,
              icon: Icons.create_new_folder_outlined,
              isSelected: false,
              onTap: addFolder,
            ),
            PillItem(
              label: context.l10n.pickMediaFile,
              icon: Icons.file_open_outlined,
              isSelected: false,
              onTap: () => pickAndOpenDocumentFile(context, type),
            ),
          ],
        ),
      );
      if (entries.isEmpty) {
        final root = controller.defaultRootPath.value;
        final sub = LocalLibraryPaths.typeSubfolderName(type);
        final activePath = root.isEmpty ? 'AnymeX/local/$sub' : p.join(root, sub);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pills,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: buildLocalStructureEmptyState(
                context,
                type,
                activePath: activePath,
                onAddFolder: addFolder,
                onPickFile: () => pickAndOpenDocumentFile(context, type),
                onRescan: () => controller.scanType(type),
              ),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pills,
          _buildGridSection(context, title, entries, type),
        ],
      );
    });
  }

  Widget _buildContinueSection(BuildContext context) {
    if (!Get.isRegistered<OfflineStorageController>()) {
      return const SizedBox.shrink();
    }
    final storage = Get.find<OfflineStorageController>();

    final localController = LocalLibraryController.to;

    bool hasValidLocalFile(OfflineMedia item, ItemType type) {
      final path = type == ItemType.anime
          ? item.currentEpisode?.link ?? item.episodes?.firstOrNull?.link
          : item.currentChapter?.localPath ??
              item.chapters?.firstOrNull?.localPath ??
              item.chapters?.firstOrNull?.link;
      if (path == null || path.isEmpty) return false;
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return true;
      }
      if (!File(path).existsSync()) return false;
      final id = item.mediaId ?? '';
      final isPicked = id.contains('#');
      if (isPicked) return true;
      return localController.entriesForType(type).any((e) => e.mediaId == id);
    }

    bool hasProgress(OfflineMedia item, ItemType type) {
      if (type == ItemType.anime) {
        return (item.currentEpisode?.timeStampInMilliseconds ?? 0) > 0 ||
            (item.watchedEpisodes?.isNotEmpty ?? false);
      }
      return (item.currentChapter?.pageNumber ?? 0) > 0 ||
          (item.currentChapter?.currentOffset ?? 0) > 0 ||
          (item.readChapters?.isNotEmpty ?? false);
    }

    return Obx(() {
      storage.customListsRevision.value;
      final anime = storage
          .getAnimeLibrarySync()
          .where((e) =>
              LocalLibraryPaths.isLocalMediaId(e.mediaId) &&
              hasProgress(e, ItemType.anime) &&
              hasValidLocalFile(e, ItemType.anime))
          .toList();
      final manga = storage
          .getMangaLibrarySync()
          .where((e) =>
              LocalLibraryPaths.isLocalMediaId(e.mediaId) &&
              hasProgress(e, ItemType.manga) &&
              hasValidLocalFile(e, ItemType.manga))
          .toList();
      final novel = storage
          .getNovelLibrarySync()
          .where((e) =>
              LocalLibraryPaths.isLocalMediaId(e.mediaId) &&
              hasProgress(e, ItemType.novel) &&
              hasValidLocalFile(e, ItemType.novel))
          .toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReusableCarousel(
            data: anime,
            title: context.l10n.continueWatching,
            type: ItemType.anime,
            variant: DataVariant.offline,
          ),
          ReusableCarousel(
            data: manga,
            title: context.l10n.continueReading,
            type: ItemType.manga,
            variant: DataVariant.offline,
          ),
          ReusableCarousel(
            data: novel,
            title: '${context.l10n.continueReading} (${context.l10n.novel})',
            type: ItemType.novel,
            variant: DataVariant.offline,
          ),
        ],
      );
    });
  }

  @override
  RxList<Widget> homeWidgets(BuildContext context) {
    final controller = LocalLibraryController.to;
    controller.ensureInitializedScan();
    return <Widget>[
      _buildQuickActionsSection(context),
      _buildContinueSection(context),
      _buildRecentStreamsSection(context),
      _buildGridSection(
        context,
        context.l10n.media,
        controller.animeEntries,
        ItemType.anime,
      ),
      _buildGridSection(
        context,
        context.l10n.manga,
        controller.mangaEntries,
        ItemType.manga,
      ),
    ].obs;
  }

  @override
  RxList<Widget> animeWidgets(BuildContext context) => <Widget>[
        _buildQuickActionsSection(context),
        _buildTypeTabWidget(context, ItemType.anime),
      ].obs;

  @override
  RxList<Widget> mangaWidgets(BuildContext context) => <Widget>[
        _buildSimpleEntriesWidget(context, ItemType.manga, context.l10n.manga),
      ].obs;

  @override
  RxList<Widget> novelWidgets(BuildContext context) => <Widget>[
        _buildSimpleEntriesWidget(context, ItemType.novel, context.l10n.novel),
      ].obs;
}
