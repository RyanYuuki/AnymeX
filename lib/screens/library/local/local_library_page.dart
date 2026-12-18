import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/library/local/local_media_grid.dart';
import 'package:anymex/screens/library/local/media_launchers.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/local_library/local_library_scanner.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_linear_indicator.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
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
  bool _showFoldersView = true;
  String? _selectedFolderPath;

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

  Future<void> _pickCustomFolder(ItemType type) async {
    try {
      final picked = await FilePicker.platform.getDirectoryPath();
      if (picked == null || picked.trim().isEmpty) return;
      await _controller.addCustomFolder(type, picked);
      if (!mounted) return;
      snackBar(context.l10n.addedFolder(p.basename(picked)));
    } catch (e) {
      if (!mounted) return;
      errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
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
          title: '${context.l10n.manageFolders} (${type.name.toUpperCase()})',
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
                    title: context.l10n.defaultFolder,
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
                          title: context.l10n.hideFromGallery,
                          subtitle:
                              context.l10n.hideFromGalleryDesc(type.name),
                          value: hideDefault,
                          onChanged: (value) => _controller
                              .setDefaultHiddenFromGallery(type, value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnymeXSectionBuilder(
                    title: context.l10n.customFolders,
                    margin: EdgeInsets.zero,
                    children: [
                      if (customFolders.isEmpty)
                        AnymeXTile(
                          icon: Icons.folder_off_outlined,
                          title: context.l10n.noCustomFoldersAdded,
                          subtitle: context.l10n.tapAddCustomFolder,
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
                                            context.l10n.hideFromGallery,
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
                    label: AnymeXText(context.l10n.addCustomFolder, size: 13),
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
      final folderGroups = _controller.filteredFolders(activeType);
      final selectedGroup = _selectedFolderPath == null
          ? null
          : folderGroups.firstWhereOrNull((g) => g.path == _selectedFolderPath);
      final items = selectedGroup != null
          ? selectedGroup.entries
          : _controller.filteredEntries(activeType);
      final isScanning = _controller.isScanning.value;
      final hasPerm = _controller.hasPermission.value;
      final isAllMode = _controller.isAllFoldersMode.value;

      return AnymeXScaffold(
        showHeader: true,
        headerTitle: context.l10n.media,
        headerSubtitle: context.l10n.folderItemCount(items.length),
        headerEnableSearch: true,
        headerSearchController: _searchController,
        headerSearchHint: context.l10n.search,
        onHeaderSearchChanged: (val) => _controller.searchQuery.value = val,
        onHeaderSearchClear: () => _controller.searchQuery.value = '',
        headerBottomHeight: 42,
        headerBottom: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: AnymeXTabBar(
            selectTabs: [
              context.l10n.media,
              context.l10n.manga,
              context.l10n.novel,
            ],
            icons: const [
              Icons.movie_creation_outlined,
              Icons.menu_book_outlined,
              Icons.auto_stories_outlined,
            ],
            size: AnymeXTabBarSize.s,
            selectedIndex: _selectedTab.value,
            onTabSelected: (index) {
              setState(() => _selectedFolderPath = null);
              _selectedTab.value = index;
            },
          ),
        ),
        headerAction: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (activeType == ItemType.anime)
              IconButton(
                tooltip: context.l10n.manageFolders,
                onPressed: _showFoldersDialog,
                icon: Icon(
                  Icons.create_new_folder_outlined,
                  color: colors.primary,
                ),
              ),
            IconButton(
              tooltip: context.l10n.refresh,
              onPressed: isScanning ? null : () => _controller.scanType(activeType),
              icon: isScanning
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : Icon(Icons.refresh_rounded, color: colors.primary),
            ),
          ],
        ),
        body: Builder(
          builder: (ctx) {
            final topPad = AnymeXHeaderScope.of(ctx);

            if (!hasPerm && Platform.isAndroid) {
              return _buildPermissionView(context, topPad);
            }

            final isMediaTab = activeType == ItemType.anime;
            final scanProgress = _controller.scanProgress.value;
            final scanFolder = _controller.scanStatusFolder.value;
            final effectiveTopPad =
                (topPad - 30.0).clamp(0.0, double.infinity);

            return RefreshIndicator(
              onRefresh: () => _controller.scanType(activeType),
              child: CustomScrollView(
                slivers: [
                  if (isScanning)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          effectiveTopPad,
                          16,
                          isMediaTab ? 4 : 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                          ],
                        ),
                      ),
                    ),
                  if (isMediaTab)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          isScanning ? 4 : effectiveTopPad,
                          16,
                          8,
                        ),
                        child: _buildMediaControlsHeader(
                          context,
                          activeType,
                          folderGroups,
                          selectedGroup,
                          isAllMode,
                        ),
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          isScanning ? 4 : effectiveTopPad,
                          16,
                          8,
                        ),
                        child: AnymeXPills(
                          style: PillStyle.standalone,
                          items: [
                            PillItem(
                              label: context.l10n.addEntry,
                              icon: Icons.add_circle_outline_rounded,
                              isSelected: false,
                              onTap: () =>
                                  showAddLocalEntrySheet(context, activeType),
                            ),
                            PillItem(
                              label: context.l10n.addCustomFolder,
                              icon: Icons.create_new_folder_outlined,
                              isSelected: false,
                              onTap: () => _pickCustomFolder(activeType),
                            ),
                            PillItem(
                              label: context.l10n.pickMediaFile,
                              icon: Icons.file_open_outlined,
                              isSelected: false,
                              onTap: () =>
                                  pickAndOpenDocumentFile(context, activeType),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (isScanning &&
                      items.isEmpty &&
                      (!isMediaTab || folderGroups.isEmpty))
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: AnymeXProgressIndicator()),
                    )
                  else if (isMediaTab &&
                      _showFoldersView &&
                      selectedGroup == null) ...[
                    if (folderGroups.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: AnymeXText(
                            context.l10n.noMediaFoldersFound,
                            size: 15,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                          child: AnymeXSectionBuilder(
                            title: isAllMode
                                ? context.l10n.allFolders
                                : context.l10n.selectedFolders,
                            margin: EdgeInsets.zero,
                            children: [
                              for (final group in folderGroups)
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
                                      context.l10n
                                          .folderItemCount(group.itemCount),
                                      size: 12,
                                      variant: TextVariant.semiBold,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                  onTap: () => setState(
                                      () => _selectedFolderPath = group.path),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ] else if (items.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(context, activeType, 0),
                    )
                  else
                    SliverToBoxAdapter(
                      child: LocalMediaGrid(
                        entries: items,
                        type: activeType,
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                        tagPrefix: 'local-page',
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
    });
  }

  Widget _buildMediaControlsHeader(
    BuildContext context,
    ItemType activeType,
    List<LocalFolderGroup> folderGroups,
    LocalFolderGroup? selectedGroup,
    bool isAllMode,
  ) {
    final colors = context.colors;
    final streams = _controller.streamHistory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnymeXPills(
          style: PillStyle.standalone,
          items: [
            PillItem(
              label: context.l10n.addEntry,
              icon: Icons.add_circle_outline_rounded,
              isSelected: false,
              onTap: () => showAddLocalEntrySheet(context, activeType),
            ),
            PillItem(
              label: context.l10n.playUrlHeaders,
              icon: Icons.link_rounded,
              isSelected: false,
              onTap: () => showPlayUrlHeadersSheet(context, _controller),
            ),
            PillItem(
              label: context.l10n.playMagnetTorrent,
              icon: Icons.bolt_rounded,
              isSelected: false,
              onTap: () => showPlayMagnetSheet(context),
            ),
            PillItem(
              label: context.l10n.pickMediaFile,
              icon: Icons.video_file_outlined,
              isSelected: false,
              onTap: () => pickAndPlayLocalMediaFile(context),
            ),
            PillItem(
              label: context.l10n.manageFolders,
              icon: Icons.folder_open_rounded,
              isSelected: false,
              onTap: _showFoldersDialog,
            ),
          ],
        ),
        if (streams.isNotEmpty) ...[
          const SizedBox(height: 12),
          AnymeXSectionBuilder(
            title: context.l10n.recentStreams,
            margin: EdgeInsets.zero,
            children: [
              for (final entry in streams.take(5))
                AnymeXTile(
                  icon: Icons.play_circle_outline_rounded,
                  title: entry.title.isNotEmpty ? entry.title : entry.url,
                  subtitle: entry.url,
                  trailing: IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: () =>
                        _controller.removeStreamHistoryEntry(entry.url),
                  ),
                  showChevron: false,
                  onTap: () => showPlayUrlHeadersSheet(
                    context,
                    _controller,
                    initial: entry,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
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
                    onTap: () {
                      setState(() => _selectedFolderPath = null);
                      _controller.setFolderScanMode(true);
                    },
                  ),
                  PillItem(
                    label: context.l10n.selectedFolders,
                    icon: Icons.folder_special_outlined,
                    isSelected: !isAllMode,
                    onTap: () {
                      setState(() => _selectedFolderPath = null);
                      _controller.setFolderScanMode(false);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isAllMode && folderGroups.isNotEmpty)
              IconButton(
                tooltip: context.l10n.selectAllFolders,
                icon: Icon(Icons.done_all_rounded, color: colors.primary),
                onPressed: () => _controller.selectAllFolders(activeType),
              ),
            IconButton(
              tooltip: _showFoldersView
                  ? context.l10n.media
                  : context.l10n.allFolders,
              icon: Icon(
                _showFoldersView
                    ? Icons.grid_view_rounded
                    : Icons.folder_copy_outlined,
                color: colors.primary,
                size: 20,
              ),
              onPressed: () => setState(() {
                _selectedFolderPath = null;
                _showFoldersView = !_showFoldersView;
              }),
            ),
          ],
        ),
        if (selectedGroup != null) ...[
          const SizedBox(height: 8),
          AnymeXPills(
            style: PillStyle.standalone,
            items: [
              PillItem(
                label:
                    '${selectedGroup.name} • ${context.l10n.folderItemCount(selectedGroup.itemCount)}',
                icon: Icons.arrow_back_rounded,
                isSelected: true,
                onTap: () => setState(() => _selectedFolderPath = null),
              ),
            ],
          ),
        ],
      ],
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
    final root = _controller.defaultRootPath.value;
    final sub = LocalLibraryPaths.typeSubfolderName(type);
    final activePath = root.isEmpty ? 'AnymeX/local/$sub' : p.join(root, sub);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, topPad + 28, 24, 40),
      child: buildLocalStructureEmptyState(
        context,
        type,
        activePath: activePath,
        onAddFolder: () => _pickCustomFolder(type),
        onPickFile: type == ItemType.anime
            ? null
            : () => pickAndOpenDocumentFile(context, type),
        onRescan: () => _controller.scanType(type),
      ),
    );
  }
}
