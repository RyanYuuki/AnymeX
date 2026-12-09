import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/anime/widgets/custom_list_dialog.dart';
import 'package:anymex/screens/downloads/widgets/track_sheet.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

class LocalLibraryPage extends StatefulWidget {
  final ItemType initialType;

  const LocalLibraryPage({
    super.key,
    this.initialType = ItemType.anime,
  });

  @override
  State<LocalLibraryPage> createState() => _LocalLibraryPageState();
}

class _LocalLibraryPageState extends State<LocalLibraryPage> {
  final LocalLibraryController _controller = LocalLibraryController.to;
  final TextEditingController _searchController = TextEditingController();
  late final RxInt _selectedTab;

  static const List<ItemType> _tabTypes = [
    ItemType.anime,
    ItemType.manga,
    ItemType.novel,
  ];

  @override
  void initState() {
    super.initState();
    final safeIdx = _tabTypes.indexOf(widget.initialType);
    _selectedTab = (safeIdx == -1 ? 0 : safeIdx).obs;
    _controller.searchQuery.value = '';
    _controller.ensureInitializedScan();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _controller.searchQuery.value = '';
    super.dispose();
  }

  ItemType get _activeType => _tabTypes[_selectedTab.value];

  Future<void> _openEntryDetails(OfflineMedia entry, ItemType type) async {
    final media = Media.fromOfflineMedia(entry, type);
    final tag = '${entry.mediaId}-local-${type.name}';
    if (type == ItemType.anime) {
      await navigateWithAnimation(() =>
          AnimeDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    } else if (type == ItemType.manga) {
      await navigateWithAnimation(() =>
          MangaDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    } else {
      await navigateWithAnimation(() =>
          NovelDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    }
  }

  Future<void> _addToCustomList(OfflineMedia entry, ItemType type) async {
    final media = Media.fromOfflineMedia(entry, type);
    await showCustomListDialog(context, media);
    await _controller.syncSingleEntryWithIsar(entry);
  }

  Future<void> _openTrackSheet(OfflineMedia entry, ItemType type) async {
    final mediaId = entry.mediaId ?? '';
    if (mediaId.isEmpty) return;
    await showTrackSheetForMedia(
      context,
      mediaId: mediaId,
      title: entry.name ?? 'Local Entry',
      poster: entry.poster ?? entry.cover,
      isManga: type != ItemType.anime,
    );
  }

  Future<void> _pickCustomFolder(ItemType type) async {
    try {
      final picked = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Select Local ${type.name.toUpperCase()} Folder',
      );
      if (picked == null || picked.trim().isEmpty) return;
      await _controller.addCustomFolder(type, picked);
      snackBar('Added local folder: ${p.basename(picked)}');
    } catch (e) {
      errorSnackBar('Could not select folder: $e');
    }
  }

  void _showFoldersDialog() {
    final type = _activeType;
    _controller.refreshNoMediaStates();
    showDialog(
      context: context,
      builder: (dialogCtx) => Obx(() {
        final root = _controller.defaultRootPath.value;
        final defaultPath = root.isEmpty
            ? LocalLibraryPaths.typeSubfolderName(type)
            : p.join(root, LocalLibraryPaths.typeSubfolderName(type));
        final customFolders = _controller.customFoldersForType(type);
        final hideDefault = _controller.isDefaultHiddenFromGallery(type);

        return AnymeXDialog(
          title: 'Local Folders (${type.name.toUpperCase()})',
          showCancelButton: false,
          confirmText: context.l10n.actionClose,
          onConfirm: () {},
          contentWidget: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.55,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnymeXSectionBuilder(
                    title: 'Default Folder',
                    margin: EdgeInsets.zero,
                    children: [
                      AnymeXTile(
                        icon: Icons.folder_special_rounded,
                        title: 'AnymeX/local/${LocalLibraryPaths.typeSubfolderName(type)}',
                        subtitle: defaultPath,
                        showChevron: false,
                      ),
                      if (Platform.isAndroid)
                        AnymeXTile.toggle(
                          icon: Icons.visibility_off_outlined,
                          title: 'Hide from Gallery (.nomedia)',
                          subtitle:
                              'Prevents Android Gallery from scanning ${type.name} files',
                          value: hideDefault,
                          onChanged: (value) => _controller
                              .setDefaultHiddenFromGallery(type, value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnymeXSectionBuilder(
                    title: 'Custom Folders',
                    margin: EdgeInsets.zero,
                    children: [
                      if (customFolders.isEmpty)
                        const AnymeXTile(
                          icon: Icons.folder_off_outlined,
                          title: 'No custom folders added',
                          subtitle: 'Tap Add Custom Folder below to include another directory',
                          showChevron: false,
                        )
                      else
                        for (final folder in customFolders)
                          AnymeXTile(
                            icon: Icons.folder_rounded,
                            title: p.basename(folder),
                            subtitle: folder,
                            showChevron: false,
                            trailing: IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: context.colors.error,
                              ),
                              onPressed: () {
                                _controller.removeCustomFolder(type, folder);
                              },
                            ),
                            customContent: Platform.isAndroid
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: AnymeXText(
                                            'Hide from Gallery (.nomedia)',
                                            size: 12,
                                            color:
                                                context.colors.onSurfaceVariant,
                                          ),
                                        ),
                                        Switch(
                                          value: _controller
                                              .isCustomFolderHiddenFromGallery(
                                                  folder),
                                          onChanged: (value) => _controller
                                              .setCustomFolderNoMedia(
                                                  folder, value),
                                        ),
                                      ],
                                    ),
                                  )
                                : null,
                          ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => _pickCustomFolder(type),
                    icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                    label: const AnymeXText('Add Custom Folder', size: 13),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Obx(() {
      final activeType = _activeType;
      final items = _controller.filteredEntries(activeType);
      final isScanning = _controller.isScanning.value;
      final hasPerm = _controller.hasPermission.value;

      return AnymeXScaffold(
        showHeader: true,
        headerTitle: 'Local Files',
        headerSubtitle: '${items.length} ${activeType.name} entries',
        headerEnableSearch: true,
        headerSearchController: _searchController,
        headerSearchHint: 'Search local ${activeType.name}...',
        onHeaderSearchChanged: (val) => _controller.searchQuery.value = val,
        onHeaderSearchClear: () => _controller.searchQuery.value = '',
        headerBottomHeight: 54,
        headerBottom: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: AnymeXTabBar(
            selectTabs: [
              context.l10n.anime,
              context.l10n.manga,
              context.l10n.novel,
            ],
            icons: const [
              Icons.movie_creation_outlined,
              Icons.menu_book_outlined,
              Icons.auto_stories_outlined,
            ],
            selectedIndex: _selectedTab.value,
            onTabSelected: (index) => _selectedTab.value = index,
          ),
        ),
        headerAction: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Manage Folders',
              onPressed: _showFoldersDialog,
              icon: Icon(
                Icons.create_new_folder_outlined,
                color: colors.onSurface,
              ),
            ),
            IconButton(
              tooltip: 'Rescan Local Folders',
              onPressed: isScanning ? null : () => _controller.scanType(activeType),
              icon: isScanning
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.refresh_rounded, color: colors.onSurface),
            ),
          ],
        ),
        body: Builder(
          builder: (ctx) {
            final topPad = AnymeXHeaderScope.of(ctx);

            if (!hasPerm && Platform.isAndroid) {
              return _buildPermissionView(context, topPad);
            }

            if (isScanning && items.isEmpty) {
              return Padding(
                padding: EdgeInsets.only(top: topPad + 48),
                child: const Center(child: AnymeXProgressIndicator()),
              );
            }

            if (items.isEmpty) {
              return _buildEmptyState(context, activeType, topPad);
            }

            final isDesktop = getPlatform(context);
            return RefreshIndicator(
              onRefresh: () => _controller.scanType(activeType),
              child: GridView.builder(
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 40),
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: isDesktop ? 190 : 165,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.58,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  return _buildEntryCard(context, items[index], activeType);
                },
              ),
            );
          },
        ),
      );
    });
  }

  Widget _buildEntryCard(
      BuildContext context, OfflineMedia entry, ItemType type) {
    final colors = context.colors;
    final count = type == ItemType.anime
        ? (entry.episodes?.length ?? 0)
        : (entry.chapters?.length ?? 0);
    final unit = type == ItemType.anime ? 'Eps' : 'Chs';
    final poster = entry.poster ?? entry.cover ?? '';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openEntryDetails(entry, type),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (poster.isNotEmpty)
                    AnymeXImage(
                      imageUrl: poster,
                      radius: 14,
                      fit: BoxFit.cover,
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest
                            .opaque(0.5, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colors.outlineVariant
                              .opaque(0.25, iReallyMeanIt: true),
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          type == ItemType.anime
                              ? Icons.movie_creation_outlined
                              : (type == ItemType.manga
                                  ? Icons.menu_book_outlined
                                  : Icons.auto_stories_outlined),
                          size: 38,
                          color: colors.primary
                              .opaque(0.7, iReallyMeanIt: true),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.opaque(0.7, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: AnymeXText(
                        '$count $unit',
                        size: 10.5,
                        variant: TextVariant.semiBold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (Get.isRegistered<TrackBindingController>() &&
                      (entry.mediaId?.isNotEmpty ?? false))
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Obx(() {
                        final trackCtrl = Get.find<TrackBindingController>();
                        trackCtrl.bindingsVersion.value;
                        final bound = trackCtrl.bindingCount(entry.mediaId!);
                        if (bound == 0) return const SizedBox.shrink();
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.opaque(0.65, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.track_changes_rounded,
                                  size: 11, color: Colors.white),
                              const SizedBox(width: 3),
                              AnymeXText(
                                '$bound',
                                size: 10,
                                variant: TextVariant.bold,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (Get.isRegistered<TrackBindingController>()) ...[
                          Material(
                            color: colors.surfaceContainer
                                .opaque(0.88, iReallyMeanIt: true),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _openTrackSheet(entry, type),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Obx(() {
                                  final trackCtrl =
                                      Get.find<TrackBindingController>();
                                  trackCtrl.bindingsVersion.value;
                                  final isBound = (entry.mediaId != null &&
                                      trackCtrl.hasAnyBinding(entry.mediaId!));
                                  return Icon(
                                    Icons.track_changes_rounded,
                                    size: 17,
                                    color: isBound
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  );
                                }),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Material(
                          color: colors.surfaceContainer
                              .opaque(0.88, iReallyMeanIt: true),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _addToCustomList(entry, type),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.playlist_add_rounded,
                                size: 18,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            AnymeXText(
              entry.name ?? 'Local Entry',
              size: 13,
              maxLines: 2,
              variant: TextVariant.semiBold,
              color: colors.onSurface,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionView(BuildContext context, double topPad) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(28, topPad + 20, 28, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_off_rounded,
              size: 56,
              color: colors.primary,
            ),
            const SizedBox(height: 14),
            AnymeXText(
              'Storage Permission Required',
              size: 17,
              variant: TextVariant.bold,
              color: colors.onSurface,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            AnymeXText(
              'Grant storage access so AnymeX can scan Download/AnymeX/local/ and any custom folders you add.',
              size: 13,
              maxLines: 4,
              color: colors.onSurfaceVariant,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _controller.requestPermissionAndScan,
              icon: const Icon(Icons.lock_open_rounded),
              label: const AnymeXText('Grant Storage Permission', size: 13.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
      BuildContext context, ItemType type, double topPad) {
    final colors = context.colors;
    final root = _controller.defaultRootPath.value;
    final sub = LocalLibraryPaths.typeSubfolderName(type);
    final activePath = root.isEmpty ? 'AnymeX/local/$sub' : p.join(root, sub);

    final formatHint = switch (type) {
      ItemType.anime =>
        '$sub/\n  └── Show Name/\n      ├── cover.jpg (optional)\n      ├── Episode 01.mkv (.mp4, .mkv, .mov...)\n      └── Episode 01.srt (optional)',
      ItemType.manga =>
        '$sub/\n  └── Manga Name/\n      ├── cover.jpg (optional)\n      ├── Chapter 01/ (image files)\n      └── Chapter 02.cbz (.cbz, .cbr, .rar, .zip, .cbt, .tar)',
      ItemType.novel =>
        '$sub/\n  └── Novel Name/\n      ├── cover.jpg (optional)\n      ├── Volume 01.epub\n      └── Chapter 01.txt / .html',
    };

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, topPad + 28, 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.primary.opaque(0.1, iReallyMeanIt: true),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.folder_open_rounded,
                  size: 48,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 16),
              AnymeXText(
                'No Local ${type.name.toUpperCase()} Found',
                size: 18,
                variant: TextVariant.bold,
                color: colors.onSurface,
              ),
              const SizedBox(height: 8),
              AnymeXText(
                'Place your ${type.name} folders inside:',
                size: 13,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 6),
              SelectableText(
                activePath,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer
                      .opaque(0.55, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.outlineVariant
                        .opaque(0.2, iReallyMeanIt: true),
                  ),
                ),
                child: Text(
                  formatHint,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    height: 1.45,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _pickCustomFolder(type),
                    icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                    label: const AnymeXText('Add Custom Folder', size: 13),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _controller.scanType(type),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const AnymeXText('Rescan', size: 13),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
