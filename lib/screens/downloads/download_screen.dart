import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/downloads/controller/download_search_controller.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/downloads/services/novel_downloader.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/screens/anime/widgets/episode_range.dart';
import 'package:anymex/screens/manga/widgets/scanlators_ranges.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/downloads/nested_screens/active_downloads/active_downloads.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/downloads/widgets/download_server_selector.dart';
import 'package:anymex/screens/downloads/widgets/downloaded_media_view.dart';
import 'package:anymex/screens/downloads/widgets/fix_match_dialog.dart';
import 'package:anymex/screens/downloads/widgets/local_download_folder_view.dart';
import 'package:anymex/screens/downloads/widgets/manga_chapter_download_confirm.dart';
import 'package:anymex/screens/settings/sub_settings/settings_downloads.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/local_folder_metadata_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/screens/search/widgets/search_view_kit.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/source_selector.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:window_manager/window_manager.dart';
import 'package:anymex/database/database.dart';
import 'package:path/path.dart' as p;
import 'dart:io';

Widget _buildDynamicTabBar({
  required ColorScheme colors,
  required List<({String label, IconData icon, int type})> tabs,
  required int currentTab,
  required ValueChanged<int> onChanged,
  double height = 54.0,
}) {
  final selectedIdx = tabs.indexWhere((t) => t.type == currentTab);
  final safeIndex = selectedIdx >= 0 ? selectedIdx : 0;

  return AnymeXTabBar(
    selectTabs: tabs.map((t) => t.label).toList(),
    icons: tabs.map((t) => t.icon).toList(),
    selectedIndex: safeIndex,
    onTabSelected: (index) {
      if (index >= 0 && index < tabs.length) {
        final nextType = tabs[index].type;
        if (nextType != currentTab) {
          HapticFeedback.lightImpact();
          onChanged(nextType);
        }
      }
    },
  );
}

class DownloadScreen extends StatefulWidget {
  final bool isTabScreen;
  final int initialTab;

  const DownloadScreen({
    super.key,
    this.isTabScreen = false,
    this.initialTab = 0,
  });

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  late int _currentTab;
  int _mediaTypeFilter = 0;
  final searchController = Get.put(DownloadSearchController());

  bool _isPermissionsGranted = false;
  bool _isCheckingPermissions = true;
  bool _hasDownloadDir = false;

  // Local AnymeX Downloader library scan state (Windows).
  List<LocalDownloadFolder> _localFolders = const [];
  bool _isScanningLocal = false;
  String? _localScanError;
  String _downloaderDirPath = '';
  Worker? _scanRevisionWorker;

  // Search and sort controls for Downloaded Media.
  final TextEditingController _downloadedSearchCtrl = TextEditingController();
  String _downloadedQuery = '';
  String _downloadedSort = 'recent';

  Settings get _settings => Get.find<Settings>();

  @override
  void initState() {
    super.initState();
    _currentTab = widget.initialTab.clamp(0, 2);
    _checkPermissions();
    if (Platform.isWindows) {
      final svc = YtDlpDownloaderService.to;
      _scanRevisionWorker = debounce<int>(
        svc.downloadedScanRevision,
        (_) => unawaited(_scanLocalDownloads()),
        time: const Duration(milliseconds: 400),
      );
      unawaited(LocalFolderMetadataService.to.ensureLoaded());
      unawaited(_scanLocalDownloads());
    }
  }

  @override
  void dispose() {
    _scanRevisionWorker?.dispose();
    _downloadedSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanLocalDownloads({bool forceRetryMisses = false}) async {
    if (!Platform.isWindows) return;
    if (mounted) {
      setState(() {
        _isScanningLocal = true;
        _localScanError = null;
      });
    }
    try {
      final dir = await ExternalToolsService.resolveYtDlpDownloadsDir();
      final res = await YtDlpDownloaderService.to.scanAllYtDlpDownloads();
      if (!mounted) return;
      setState(() {
        _downloaderDirPath = dir.path;
        _localFolders = res.folders;
        _localScanError = res.error;
        _isScanningLocal = false;
      });
      unawaited(LocalFolderMetadataService.to.refreshAll(
        res.folders,
        forceRetryMisses: forceRetryMisses,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localScanError = 'Could not scan downloads folder: $e';
        _isScanningLocal = false;
      });
    }
  }

  Future<void> _pickAnymeXDownloaderFolder() async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose AnymeX Downloader Folder',
      initialDirectory:
          _downloaderDirPath.isNotEmpty ? _downloaderDirPath : null,
    );
    if (result != null && result.trim().isNotEmpty && mounted) {
      final trimmed = result.trim();
      DownloadKeys.ytDlpDownloadsPath.set(trimmed);
      _settings.saveYtDlpDownloadsPath(trimmed);
      await _scanLocalDownloads();
    }
  }

  Future<void> _checkPermissions() async {
    if (mounted) setState(() => _isCheckingPermissions = true);

    final savedPath = _settings.downloadPath.value;
    final dirAlreadySet =
        savedPath.isNotEmpty && await Directory(savedPath).exists();

    if (!Platform.isAndroid) {
      if (mounted) {
        setState(() {
          _isPermissionsGranted = true;
          _hasDownloadDir = Platform.isIOS || dirAlreadySet;
          _isCheckingPermissions = false;
        });
      }
      return;
    }

    bool hasStorage = await Permission.storage.isGranted ||
        await Permission.manageExternalStorage.isGranted ||
        await Permission.videos.isGranted ||
        await Permission.photos.isGranted;

    if (!hasStorage) {
      hasStorage = await Database().requestPermission();
      if (!hasStorage) {
        hasStorage = await Permission.storage.isGranted ||
            await Permission.manageExternalStorage.isGranted ||
            await Permission.videos.isGranted ||
            await Permission.photos.isGranted;
      }
    }

    bool hasNotifications = await Permission.notification.isGranted;
    if (!hasNotifications) {
      hasNotifications = (await Permission.notification.request()).isGranted;
    }

    if (await FlutterForegroundTask.isIgnoringBatteryOptimizations == false) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }

    if (mounted) {
      setState(() {
        _isPermissionsGranted = hasStorage && hasNotifications;
        _hasDownloadDir = dirAlreadySet;
        _isCheckingPermissions = false;
      });
    }
  }

  Future<void> _pickDownloadDirectory() async {
    final result = await FilePicker.platform.getDirectoryPath();
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      await windowManager.show();
      await windowManager.focus();
    }
    if (result != null && mounted) {
      _settings.saveDownloadPath(result);
      setState(() => _hasDownloadDir = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    return AnymeXScaffold(
        isTabScreen: widget.isTabScreen,
        body: Column(
      children: [
        NestedHeader(
          title: context.l10n.downloads,
          disablePrefix: widget.isTabScreen,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (Platform.isWindows)
                IconButton(
                  tooltip: 'Refresh local downloads',
                  onPressed: () =>
                      _scanLocalDownloads(forceRetryMisses: true),
                  icon: Icon(
                    Icons.refresh_rounded,
                    color: theme.onSurface.opaque(0.8),
                    size: 20,
                  ),
                ),
              IconButton(
                tooltip: 'Download settings',
                onPressed: () => navigate(() => const SettingsDownloads()),
                icon: Icon(
                  Icons.tune_rounded,
                  color: theme.primary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
        if (_isCheckingPermissions)
          const Expanded(
            child: Center(child: CircularProgressIndicator()),
          )
        else if (!_isPermissionsGranted)
          Expanded(child: _buildPermissionRoadblock(theme))
        else if (!_hasDownloadDir && !Platform.isWindows)
          Expanded(child: _buildDirectoryPickerGate(theme))
        else ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildDynamicTabBar(
              colors: theme,
              tabs: [
                (
                  label: context.l10n.downloadedMedia,
                  icon: HugeIcons.strokeRoundedFolderLibrary,
                  type: 0
                ),
                (
                  label: 'Queue',
                  icon: Icons.downloading_rounded,
                  type: 1
                ),
                (
                  label: context.l10n.newDownload,
                  icon: HugeIcons.strokeRoundedAdd01,
                  type: 2
                ),
              ],
              currentTab: _currentTab,
              onChanged: (v) => setState(() => _currentTab = v),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: IndexedStack(
              index: _currentTab,
              children: [
                _buildMyDownloadsTab(context),
                _buildQueueTab(context),
                if (!_hasDownloadDir && Platform.isWindows)
                  _buildDirectoryPickerGate(theme)
                else
                  _buildNewDownloadTab(context),
              ],
            ),
          ),
        ]
      ],
    ));
  }

  Widget _buildDirectoryPickerGate(ColorScheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(HugeIcons.strokeRoundedFolder01,
                size: 64, color: theme.primary),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.chooseDownloadFolder,
              variant: TextVariant.bold,
              size: 20,
            ),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.selectAFolderWhereAnymexWill,
              textAlign: TextAlign.center,
              color: theme.onSurface.opaque(0.7),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _pickDownloadDirectory,
                icon: const Icon(Icons.folder_open_rounded),
                label: AnymeXText(
                  context.l10n.selectFolder,
                  variant: TextVariant.semiBold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionRoadblock(ColorScheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(HugeIcons.strokeRoundedSecurityLock,
                size: 64, color: theme.primary),
            const SizedBox(height: 24),
            AnymeXText(
              context.l10n.permissionsRequired,
              variant: TextVariant.bold,
              size: 20,
            ),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.manageDeviceStorageAndNotificationsTo,
              textAlign: TextAlign.center,
              color: theme.onSurface.opaque(0.7),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _checkPermissions,
                child: AnymeXText(context.l10n.grantPermissions,
                    variant: TextVariant.semiBold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadedNovelsView(ColorScheme theme) {
    return FutureBuilder(
      future: NovelDownloader.listDownloadedNovels(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final novels = snapshot.data ?? const [];
        if (novels.isEmpty) {
          return _buildEmptyState(
            theme: theme,
            icon: Icons.auto_stories_outlined,
            message: 'No downloaded novels',
            subtitle: 'Downloaded novel chapters appear here',
          );
        }
        final screenWidth = MediaQuery.of(context).size.width;
        final crossCount = getResponsiveCrossAxisVal(
          screenWidth,
          itemWidth: screenWidth > 600 ? 200 : 150,
        );
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossCount,
            childAspectRatio: 0.68,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: novels.length,
          itemBuilder: (context, index) {
            final item = novels[index];
            return Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: theme.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.outlineVariant.opaque(0.2, iReallyMeanIt: true),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: (item.poster?.isNotEmpty ?? false)
                        ? AnymeXImage(
                            imageUrl: item.poster!,
                            fit: BoxFit.cover,
                            radius: 0,
                          )
                        : ColoredBox(
                            color: theme.surfaceContainerHighest,
                            child: Icon(
                              Icons.auto_stories_rounded,
                              size: 36,
                              color: theme.onSurfaceVariant,
                            ),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnymeXText(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          variant: TextVariant.semiBold,
                          size: 12.5,
                        ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          '${item.chapterCount} ch · ${item.extensionName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          color: theme.onSurfaceVariant,
                          size: 11,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMyDownloadsTab(BuildContext context) {
    final theme = context.colors;
    final controller = Get.find<DownloadController>();
    return Obx(() {
      final metaSvc =
          Platform.isWindows ? LocalFolderMetadataService.to : null;
      metaSvc?.revision.value;
      final resolvingCovers = metaSvc?.isResolving.value ?? false;

      final allMedia = controller.downloadedMedia;
      final mediaRaw = _mediaTypeFilter == 0
          ? allMedia.where((m) => m.mediaType == 'Anime').toList()
          : allMedia.where((m) => m.mediaType == 'Manga').toList();

      final builtInKeys = mediaRaw
          .map((m) => YtDlpDownloaderService.extractTitleKey(m.folderName))
          .toSet();
      final showLocalFolders = Platform.isWindows && _mediaTypeFilter == 0;
      final rawLocalFolders = showLocalFolders
          ? _localFolders
              .where((f) => !builtInKeys.contains(
                    YtDlpDownloaderService.extractTitleKey(f.title),
                  ))
              .toList()
          : const <LocalDownloadFolder>[];

      final queryLower = _downloadedQuery.trim().toLowerCase();
      final hasAnyRaw = rawLocalFolders.isNotEmpty || mediaRaw.isNotEmpty;

      final localFolders = queryLower.isEmpty
          ? List<LocalDownloadFolder>.from(rawLocalFolders)
          : rawLocalFolders.where((f) {
              final title =
                  (metaSvc?.getDisplayTitle(f) ?? f.title).toLowerCase();
              return title.contains(queryLower) ||
                  f.title.toLowerCase().contains(queryLower);
            }).toList();

      final media = queryLower.isEmpty
          ? mediaRaw
          : mediaRaw
              .where((m) => m.folderName.toLowerCase().contains(queryLower))
              .toList();

      if (showLocalFolders) {
        switch (_downloadedSort) {
          case 'title':
            localFolders.sort((a, b) => (metaSvc?.getDisplayTitle(a) ?? a.title)
                .toLowerCase()
                .compareTo(
                    (metaSvc?.getDisplayTitle(b) ?? b.title).toLowerCase()));
            break;
          case 'size':
            localFolders.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
            break;
          case 'episodes':
            localFolders
                .sort((a, b) => b.episodes.length.compareTo(a.episodes.length));
            break;
          default:
            localFolders.sort(
                (a, b) => b.latestModifiedMs.compareTo(a.latestModifiedMs));
            break;
        }
      }

      final totalItems = localFolders.length + media.length;

      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildDynamicTabBar(
              colors: theme,
              height: 46,
              tabs: [
                (
                  label: context.l10n.anime,
                  icon: Icons.movie_creation_outlined,
                  type: 0
                ),
                (
                  label: context.l10n.manga,
                  icon: Icons.menu_book_outlined,
                  type: 1
                ),
                (
                  label: 'Novel',
                  icon: Icons.auto_stories_outlined,
                  type: 2
                ),
              ],
              currentTab: _mediaTypeFilter,
              onChanged: (v) => setState(() => _mediaTypeFilter = v),
            ),
          ),
          if (showLocalFolders) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.surfaceContainer.opaque(0.35),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.outline.opaque(0.12)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.folder_outlined,
                        size: 16, color: theme.onSurface.opaque(0.7)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            'AnymeX Downloader Folder',
                            size: 11,
                            color: theme.onSurface.opaque(0.55),
                          ),
                          AnymeXText(
                            _downloaderDirPath.isEmpty
                                ? 'Loading folder path...'
                                : _downloaderDirPath,
                            size: 12,
                            variant: TextVariant.semiBold,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _pickAnymeXDownloaderFolder,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: theme.primary,
                      ),
                      child: const Text('Change'),
                    ),
                    if (_downloaderDirPath.isNotEmpty)
                      IconButton(
                        tooltip: 'Open folder in Explorer',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            ExternalToolsService.openFolderInExplorer(
                          _downloaderDirPath,
                        ),
                        icon: Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                          color: theme.onSurface.opaque(0.75),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (showLocalFolders && hasAnyRaw) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: TextField(
                        controller: _downloadedSearchCtrl,
                        onChanged: (v) =>
                            setState(() => _downloadedQuery = v),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Filter downloaded series...',
                          hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: theme.onSurface.opaque(0.5),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 17,
                            color: theme.onSurface.opaque(0.6),
                          ),
                          suffixIcon: _downloadedQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear filter',
                                  icon: const Icon(Icons.close_rounded,
                                      size: 16),
                                  onPressed: () {
                                    _downloadedSearchCtrl.clear();
                                    setState(() => _downloadedQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: theme.surfaceContainer.opaque(0.35),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 0),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                BorderSide(color: theme.outline.opaque(0.14)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                BorderSide(color: theme.outline.opaque(0.14)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: theme.surfaceContainer.opaque(0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.outline.opaque(0.14)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _downloadedSort,
                        isDense: true,
                        dropdownColor: theme.surfaceContainerHigh,
                        icon: Icon(
                          Icons.sort_rounded,
                          size: 16,
                          color: theme.onSurface.opaque(0.75),
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.onSurface.opaque(0.9),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'recent', child: Text('Recent')),
                          DropdownMenuItem(
                              value: 'title', child: Text('A to Z')),
                          DropdownMenuItem(
                              value: 'size', child: Text('Largest')),
                          DropdownMenuItem(
                              value: 'episodes', child: Text('Most eps')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _downloadedSort = v);
                          }
                        },
                      ),
                    ),
                  ),
                  if (resolvingCovers) ...[
                    const SizedBox(width: 10),
                    const Tooltip(
                      message: 'Fetching series covers',
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: _mediaTypeFilter == 2
                ? _buildDownloadedNovelsView(theme)
                : showLocalFolders && _isScanningLocal && totalItems == 0
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            AnymeXText(
                              'Scanning downloads folder...',
                              size: 13,
                              color: theme.onSurface.opaque(0.65),
                            ),
                          ],
                        ),
                      )
                    : showLocalFolders &&
                            _localScanError != null &&
                            totalItems == 0
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.folder_off_outlined,
                                      size: 48, color: theme.error),
                                  const SizedBox(height: 12),
                                  AnymeXText(
                                    _localScanError!,
                                    textAlign: TextAlign.center,
                                    size: 13,
                                    color: theme.onSurface.opaque(0.75),
                                  ),
                                  const SizedBox(height: 14),
                                  ElevatedButton.icon(
                                    onPressed: _scanLocalDownloads,
                                    icon: const Icon(Icons.refresh_rounded,
                                        size: 16),
                                    label: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : totalItems == 0 && hasAnyRaw && queryLower.isNotEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.search_off_rounded,
                                        size: 44,
                                        color: theme.onSurface.opaque(0.35)),
                                    const SizedBox(height: 10),
                                    AnymeXText(
                                      'No series match "$_downloadedQuery".',
                                      size: 13.5,
                                      color: theme.onSurface.opaque(0.7),
                                    ),
                                    const SizedBox(height: 10),
                                    TextButton(
                                      onPressed: () {
                                        _downloadedSearchCtrl.clear();
                                        setState(() => _downloadedQuery = '');
                                      },
                                      child: const Text('Clear filter'),
                                    ),
                                  ],
                                ),
                              )
                            : totalItems == 0
                                ? _buildEmptyState(
                                    theme: theme,
                                    icon: _mediaTypeFilter == 0
                                        ? HugeIcons.strokeRoundedFolderLibrary
                                        : HugeIcons.strokeRoundedBookOpen01,
                                    message: _mediaTypeFilter == 0
                                        ? context.l10n.noDownloadedAnime
                                        : context.l10n.noDownloadedManga,
                                    subtitle: _mediaTypeFilter == 0
                                        ? 'Download episodes from an anime page with AnymeX Downloader, or pick a different folder above.'
                                        : context.l10n.downloadedChaptersAppearHere,
                                  )
                                : Builder(builder: (ctx) {
                                    final screenWidth =
                                        MediaQuery.of(ctx).size.width;
                                    final crossCount =
                                        getResponsiveCrossAxisVal(screenWidth,
                                            itemWidth:
                                                screenWidth > 600 ? 200 : 150);
                                    return GridView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 8, 16, 80),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: crossCount,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10,
                                        childAspectRatio: 2 / 3,
                                      ),
                                      itemCount: totalItems,
                                      itemBuilder: (context, index) {
                                        if (index < localFolders.length) {
                                          final folder = localFolders[index];
                                          return _buildLocalFolderCard(
                                            context: context,
                                            folder: folder,
                                            onTap: () async {
                                              await navigate(
                                                () => LocalDownloadFolderView(
                                                  folder: folder,
                                                ),
                                              );
                                              if (mounted) {
                                                unawaited(
                                                    _scanLocalDownloads());
                                              }
                                            },
                                          );
                                        }
                                        final item =
                                            media[index - localFolders.length];
                                        return _buildMediaCard(
                                          context: context,
                                          meta: item,
                                          onTap: () => navigate(() =>
                                              DownloadedMediaView(
                                                  summary: item)),
                                        );
                                      },
                                    );
                                  }),
          ),
        ],
      );
    });
  }

  Future<void> _showLocalFolderMenu({
    required BuildContext context,
    required Offset globalPosition,
    required LocalDownloadFolder folder,
    required LocalFolderMetadata? meta,
  }) async {
    final svc = LocalFolderMetadataService.to;
    final navMedia =
        meta != null ? svc.buildMediaForNavigation(folder, meta) : null;

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: [
        const PopupMenuItem(
          value: 'fix',
          child: Row(
            children: [
              Icon(Icons.image_search_rounded, size: 18),
              SizedBox(width: 10),
              Text('Fix match / cover'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'local_image',
          child: Row(
            children: [
              Icon(Icons.photo_outlined, size: 18),
              SizedBox(width: 10),
              Text('Pick local image'),
            ],
          ),
        ),
        if (navMedia != null)
          const PopupMenuItem(
            value: 'series_page',
            child: Row(
              children: [
                Icon(Icons.open_in_new_rounded, size: 18),
                SizedBox(width: 10),
                Text('Open series page'),
              ],
            ),
          ),
        const PopupMenuItem(
          value: 'explorer',
          child: Row(
            children: [
              Icon(Icons.folder_open_rounded, size: 18),
              SizedBox(width: 10),
              Text('Open in Explorer'),
            ],
          ),
        ),
        if (meta != null)
          const PopupMenuItem(
            value: 'reset',
            child: Row(
              children: [
                Icon(Icons.refresh_rounded, size: 18),
                SizedBox(width: 10),
                Text('Reset match'),
              ],
            ),
          ),
      ],
    );

    if (!mounted || !context.mounted || selected == null) return;
    switch (selected) {
      case 'fix':
        await FixMatchDialog.show(context, folder: folder, existing: meta);
        break;
      case 'local_image':
        final picked = await FilePicker.platform.pickFiles(
          dialogTitle: 'Choose Series Cover Image',
          type: FileType.image,
        );
        final path = picked?.files.single.path;
        if (path != null && path.trim().isNotEmpty) {
          await svc.applyLocalImage(folder.folderPath, path);
        }
        break;
      case 'series_page':
        if (navMedia != null) {
          await navigate(() => AnimeDetailsPage(
                media: navMedia,
                tag: 'local_dl_${navMedia.id}',
              ));
        }
        break;
      case 'explorer':
        ExternalToolsService.openFolderInExplorer(folder.folderPath);
        break;
      case 'reset':
        await svc.clearMatch(folder);
        break;
    }
  }

  Widget _buildLocalFolderCard({
    required BuildContext context,
    required LocalDownloadFolder folder,
    required VoidCallback onTap,
  }) {
    final theme = context.colors;
    final svc = LocalFolderMetadataService.to;
    final meta = svc.getMetadataSync(folder.folderPath);
    final cover = meta?.effectiveImage;
    final displayTitle = svc.getDisplayTitle(folder);
    final formatLabel = svc.summarizeFormat(folder);
    final watchedInfo = svc.getWatchedInfo(folder, meta);
    final sizeText = YtDlpDownloaderService.formatBytes(folder.totalBytes);
    final epCount = folder.episodes.length;
    final progressTotal = (watchedInfo?.total != null &&
            watchedInfo!.total! > 0)
        ? watchedInfo.total!
        : epCount;
    final progressValue = watchedInfo != null && progressTotal > 0
        ? (watchedInfo.watched / progressTotal).clamp(0.0, 1.0)
        : 0.0;

    return GestureDetector(
      onSecondaryTapUp: (details) => _showLocalFolderMenu(
        context: context,
        globalPosition: details.globalPosition,
        folder: folder,
        meta: meta,
      ),
      child: AnymexOnTap(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: theme.surfaceContainer.opaque(0.3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.outline.opaque(0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(15)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover != null)
                        AnymeXImage(
                          imageUrl: cover,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          radius: 0,
                        )
                      else
                        Container(
                          width: double.infinity,
                          color: theme.surfaceContainerHighest.opaque(0.35),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.folder_rounded,
                                size: 46,
                                color: theme.primary.opaque(0.85),
                              ),
                              const SizedBox(height: 6),
                              AnymeXText(
                                sizeText,
                                size: 11.5,
                                color: theme.onSurface.opaque(0.65),
                              ),
                            ],
                          ),
                        ),
                      if (cover != null)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.72),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              sizeText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Material(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTapDown: (details) => _showLocalFolderMenu(
                              context: context,
                              globalPosition: details.globalPosition,
                              folder: folder,
                              meta: meta,
                            ),
                            child: const Tooltip(
                              message: 'Match and folder options',
                              child: Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (watchedInfo != null && watchedInfo.watched > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            height: 3.5,
                            color: Colors.black.withOpacity(0.5),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: progressValue,
                              child: Container(color: theme.primary),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      displayTitle,
                      variant: TextVariant.semiBold,
                      size: 13,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    AnymeXText(
                      formatLabel,
                      size: 10.5,
                      color: theme.onSurface.opaque(0.62),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: theme.surfaceContainerHighest.opaque(0.45),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: AnymeXText(
                            '$epCount ${epCount == 1 ? 'ep' : 'eps'}',
                            size: 11,
                            variant: TextVariant.semiBold,
                            color: theme.onSurface.opaque(0.88),
                          ),
                        ),
                        if (watchedInfo != null &&
                            watchedInfo.watched > 0) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: AnymeXText(
                              watchedInfo.total != null
                                  ? '${watchedInfo.watched}/${watchedInfo.total}'
                                  : '${watchedInfo.watched} seen',
                              size: 11,
                              color: theme.onSurface.opaque(0.65),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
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
    );
  }

  Widget _buildQueueTab(BuildContext context) {
    final theme = context.colors;
    final builtIn = Get.find<DownloadController>();
    final downloader =
        Platform.isWindows ? YtDlpDownloaderService.to : null;

    return Obx(() {
      final downloaderTasks = downloader?.tasks ?? const <YtDlpTask>[];
      final animeTasks = builtIn.activeTasks;
      final mangaTasks = builtIn.activeMangaTasks;
      final totalCount =
          downloaderTasks.length + animeTasks.length + mangaTasks.length;

      final hasFinishedDownloader = downloaderTasks.any(
        (t) => t.status.value != YtDlpTaskStatus.downloading,
      );

      double totalBuiltInSpeed = 0.0;
      for (final t in animeTasks) {
        if (t.status == DownloadStatus.downloading) {
          totalBuiltInSpeed += builtIn.getTaskSpeed(t.taskId);
        }
      }
      for (final t in mangaTasks) {
        if (t.status == MangaDownloadStatus.downloading) {
          totalBuiltInSpeed += builtIn.getTaskSpeed(t.taskId);
        }
      }

      if (totalCount == 0) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  HugeIcons.strokeRoundedDownload04,
                  size: 56,
                  color: theme.onSurface.opaque(0.2),
                ),
                const SizedBox(height: 14),
                AnymeXText(
                  'No active downloads',
                  variant: TextVariant.semiBold,
                  size: 16,
                  color: theme.onSurface.opaque(0.75),
                ),
                const SizedBox(height: 6),
                AnymeXText(
                  'Downloads started with AnymeX Downloader or the built-in downloader appear here with live progress.',
                  textAlign: TextAlign.center,
                  size: 12.5,
                  color: theme.onSurface.opaque(0.5),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _currentTab = 2),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Download'),
                ),
              ],
            ),
          ),
        );
      }

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
        children: [
          if (downloaderTasks.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: AnymeXText(
                    'AnymeX Downloader (${downloaderTasks.length})',
                    variant: TextVariant.bold,
                    size: 14,
                  ),
                ),
                if (hasFinishedDownloader)
                  TextButton(
                    onPressed: downloader!.clearFinished,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Clear Done'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final task in downloaderTasks)
              _buildAnymeXDownloaderTaskRow(theme, downloader!, task),
          ],
          if (animeTasks.isNotEmpty || mangaTasks.isNotEmpty) ...[
            if (downloaderTasks.isNotEmpty) const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AnymeXText(
                    'Built-in Downloads (${animeTasks.length + mangaTasks.length})',
                    variant: TextVariant.bold,
                    size: 14,
                  ),
                ),
                if (totalBuiltInSpeed > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AnymeXText(
                      DownloadController.formatSpeed(totalBuiltInSpeed),
                      size: 11.5,
                      color: theme.primary,
                      variant: TextVariant.semiBold,
                    ),
                  ),
                TextButton(
                  onPressed: () => navigate(() => const ActiveDownloads()),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Manage'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final t in animeTasks)
              _buildBuiltInTaskRow(
                theme: theme,
                controller: builtIn,
                taskId: t.taskId,
                title: '${t.mediaTitle} (EP ${t.episode.number})',
                subtitle: t.extensionName,
                progress: t.progress,
                status: t.status,
              ),
            for (final t in mangaTasks)
              _buildBuiltInTaskRow(
                theme: theme,
                controller: builtIn,
                taskId: t.taskId,
                title: '${t.mediaTitle} (CH ${t.chapter.number})',
                subtitle: t.extensionName,
                progress: t.progress,
                status: switch (t.status) {
                  MangaDownloadStatus.queued => DownloadStatus.queued,
                  MangaDownloadStatus.fetchingPages =>
                    DownloadStatus.fetchingServer,
                  MangaDownloadStatus.downloading => DownloadStatus.downloading,
                  MangaDownloadStatus.completed => DownloadStatus.completed,
                  MangaDownloadStatus.failed => DownloadStatus.failed,
                  MangaDownloadStatus.cancelled => DownloadStatus.cancelled,
                  MangaDownloadStatus.paused => DownloadStatus.paused,
                },
              ),
          ],
        ],
      );
    });
  }

  Widget _buildAnymeXDownloaderTaskRow(
    ColorScheme theme,
    YtDlpDownloaderService service,
    YtDlpTask task,
  ) {
    return Obx(() {
      final st = task.status.value;
      final pct = task.progress.value;
      final spd = task.speed.value;
      final eta = task.eta.value;

      final Color statusColor = switch (st) {
        YtDlpTaskStatus.downloading => theme.primary,
        YtDlpTaskStatus.completed => Colors.green.shade400,
        YtDlpTaskStatus.failed => theme.error,
        YtDlpTaskStatus.cancelled => theme.onSurface.opaque(0.55),
      };

      final String detailText = switch (st) {
        YtDlpTaskStatus.downloading => task.statusNote.value.isNotEmpty
            ? task.statusNote.value
            : [
                '${pct.toStringAsFixed(1)}%',
                if (task.fragInfo.value.isNotEmpty) task.fragInfo.value,
                if (spd.isNotEmpty) spd,
                if (eta.isNotEmpty) 'ETA $eta',
                '-N ${task.currentConnections}',
              ].join(' · '),
        YtDlpTaskStatus.completed => 'Completed',
        YtDlpTaskStatus.failed => task.errorMessage.value.isNotEmpty
            ? task.errorMessage.value
            : 'Download failed',
        YtDlpTaskStatus.cancelled => 'Cancelled',
      };

      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.surfaceContainer.opaque(0.35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.outline.opaque(0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AnymeXText(
                    '${task.title} (EP ${task.episodeNumber})',
                    size: 13.5,
                    variant: TextVariant.semiBold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                if (st == YtDlpTaskStatus.downloading)
                  IconButton(
                    tooltip: 'Cancel download',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => service.cancelTask(task.id),
                    icon: Icon(Icons.close_rounded,
                        size: 18, color: theme.onSurface.opaque(0.75)),
                  )
                else if (st == YtDlpTaskStatus.failed ||
                    st == YtDlpTaskStatus.cancelled)
                  TextButton.icon(
                    onPressed: () => service.retryTask(task),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: theme.primary,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text('Retry'),
                  )
                else if (st == YtDlpTaskStatus.completed)
                  TextButton.icon(
                    onPressed: () => ExternalToolsService.openFolderInExplorer(
                      File(task.outputPath).existsSync()
                          ? task.outputPath
                          : p.dirname(task.outputPath),
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: theme.primary,
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 15),
                    label: const Text('Open'),
                  ),
              ],
            ),
            if (st == YtDlpTaskStatus.downloading) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct > 0 ? pct / 100.0 : null,
                  minHeight: 4,
                  backgroundColor: theme.surfaceContainerHighest.opaque(0.45),
                  color: theme.primary,
                ),
              ),
              const SizedBox(height: 6),
            ] else
              const SizedBox(height: 2),
            AnymeXText(
              detailText,
              size: 11.5,
              color: statusColor,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    });
  }

  Widget _buildBuiltInTaskRow({
    required ColorScheme theme,
    required DownloadController controller,
    required String taskId,
    required String title,
    required String subtitle,
    required double progress,
    required DownloadStatus status,
  }) {
    final isDownloading = status == DownloadStatus.downloading;
    final isPaused = status == DownloadStatus.paused;
    final speed = isDownloading ? controller.getTaskSpeed(taskId) : 0.0;
    final statusLabel = switch (status) {
      DownloadStatus.queued => 'Queued',
      DownloadStatus.fetchingServer => 'Fetching server...',
      DownloadStatus.awaitingServerSelection => 'Select server',
      DownloadStatus.downloading =>
        '${(progress * 100).toStringAsFixed(0)}%${speed > 0 ? ' · ${DownloadController.formatSpeed(speed)}' : ''}',
      DownloadStatus.paused => 'Paused (${(progress * 100).toStringAsFixed(0)}%)',
      DownloadStatus.completed => 'Completed',
      DownloadStatus.failed => 'Failed',
      DownloadStatus.cancelled => 'Cancelled',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.surfaceContainer.opaque(0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.outline.opaque(0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      title,
                      size: 13.5,
                      variant: TextVariant.semiBold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AnymeXText(
                      '$subtitle · $statusLabel',
                      size: 11.5,
                      color: theme.onSurface.opaque(0.65),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isDownloading)
                IconButton(
                  tooltip: 'Pause',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => controller.pauseDownload(taskId),
                  icon: Icon(Icons.pause_rounded, size: 18, color: theme.primary),
                )
              else if (isPaused)
                IconButton(
                  tooltip: 'Resume',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => controller.resumeDownload(taskId),
                  icon: Icon(Icons.play_arrow_rounded,
                      size: 18, color: theme.primary),
                ),
            ],
          ),
          if (isDownloading || isPaused) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress > 0 ? progress.clamp(0.0, 1.0) : null,
                minHeight: 4,
                backgroundColor: theme.surfaceContainerHighest.opaque(0.45),
                color: isPaused ? theme.onSurface.opaque(0.4) : theme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMediaCard({
    required BuildContext context,
    required DownloadedMediaSummary meta,
    required VoidCallback onTap,
  }) {
    final theme = context.colors;
    final isManga = meta.mediaType == 'Manga';
    return AnymexOnTap(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: theme.surfaceContainer.opaque(0.3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.outline.opaque(0.15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: meta.poster != null && meta.poster!.isNotEmpty
                        ? AnymeXImage(
                            imageUrl: meta.poster!,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            radius: 0,
                          )
                        : Container(
                            color: theme.primaryContainer.opaque(0.2),
                            child: Center(
                              child: Icon(
                                  isManga
                                      ? HugeIcons.strokeRoundedBook02
                                      : HugeIcons.strokeRoundedPlay,
                                  size: 40,
                                  color: theme.primary.opaque(0.4)),
                            ),
                          ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _buildTrackBadge(meta.folderName),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(meta.title,
                      variant: TextVariant.semiBold, size: 13, maxLines: 2),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.extension_rounded,
                          size: 11, color: theme.primary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: AnymeXText(meta.extensionName,
                            size: 11, color: theme.primary, maxLines: 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.primary.opaque(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: isManga
                        ? FutureBuilder<DownloadedMangaMeta?>(
                            future: Get.find<DownloadController>().getMangaMeta(
                                meta.extensionName, meta.folderName),
                            builder: (context, snapshot) {
                              final count = snapshot.data?.chapters.length ?? 0;
                              return AnymeXText(context.l10n.ch(count.toString()),
                                  size: 11,
                                  color: theme.primary,
                                  variant: TextVariant.semiBold);
                            },
                          )
                        : FutureBuilder<DownloadedMediaMeta?>(
                            future: Get.find<DownloadController>().getMediaMeta(
                                meta.extensionName, meta.folderName),
                            builder: (context, snapshot) {
                              final count = snapshot.data?.episodes.length ?? 0;
                              return AnymeXText(context.l10n.eps(count.toString()),
                                  size: 11,
                                  color: theme.primary,
                                  variant: TextVariant.semiBold);
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackBadge(String folderName) {
    final trackCtrl = Get.find<TrackBindingController>();
    return Obx(() {
      trackCtrl.bindingsVersion.value;
      final bound = trackCtrl.bindingCount(folderName);
      if (bound == 0) return const SizedBox.shrink();

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.55),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withOpacity(0.15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.track_changes_rounded,
                size: 10, color: Colors.white),
            const SizedBox(width: 3),
            AnymeXText(
              '$bound',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildNewDownloadTab(BuildContext context) {
    final controller = Get.find<DownloadSearchController>();
    return Obx(() {
      if (controller.step.value == 1) {
        return _buildEpisodeStep(context, controller);
      }

      final theme = context.colors;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildDynamicTabBar(
              colors: theme,
              height: 46,
              tabs: [
                (label: context.l10n.anime, icon: Icons.movie_creation_outlined, type: 0),
                (label: context.l10n.manga, icon: Icons.menu_book_outlined, type: 1),
              ],
              currentTab: controller.mediaType.value,
              onChanged: (v) {
                controller.mediaType.value = v;
                controller.searchResults.clear();
              },
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AnymeXSearchBar(
              controller: controller.searchController,
              hintText: context.l10n.searchAcrossExtensions,
              onSubmitted: controller.search,
              onClear: () => controller.searchResults.clear(),
              trailing: [
                if (controller.isSearching.value)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: AnymeXProgressIndicator(),
                    ),
                  ),
                IconButton(
                  onPressed: () => _showExtensionSelector(context, controller),
                  visualDensity: VisualDensity.compact,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedFilter,
                        size: 19,
                        color: controller.disabledSourceIds.isNotEmpty
                            ? theme.primary
                            : theme.onSurface.opaque(0.7, iReallyMeanIt: true),
                      ),
                      if (controller.disabledSourceIds.isNotEmpty)
                        Positioned(
                          top: -2,
                          right: -3,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: theme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _buildSearchResults(context, controller),
          ),
        ],
      );
    });
  }

  Widget _buildEmptyState({
    required ColorScheme theme,
    required IconData icon,
    required String message,
    required String subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: theme.onSurface.opaque(0.1)),
          const SizedBox(height: 16),
          AnymeXText(
            message,
            size: 16,
            variant: TextVariant.semiBold,
            color: theme.onSurface.opaque(0.5),
          ),
          const SizedBox(height: 4),
          AnymeXText(
            subtitle,
            size: 13,
            color: theme.onSurface.opaque(0.3),
          ),
        ],
      ),
    );
  }

  static final Future<List<dynamic>> _pendingSearchFuture =
      Completer<List<dynamic>>().future;

  Widget _buildSearchResults(
      BuildContext context, DownloadSearchController controller) {
    final theme = context.colors;
    final sources = controller.searchingSources;

    if (sources.isEmpty) {
      if (controller.isSearching.value) {
        return const Center(child: AnymeXProgressIndicator());
      }
      return _buildEmptyState(
        theme: theme,
        icon: Icons.search_off_rounded,
        message: context.l10n.searchForAnime,
        subtitle: context.l10n.resultsWillAppearGroupedByExtension,
      );
    }

    final itemType =
        controller.mediaType.value == 1 ? ItemType.manga : ItemType.anime;

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      physics: const BouncingScrollPhysics(),
      itemCount: sources.length,
      itemBuilder: (context, index) {
        final source = sources[index];
        final medias = controller.searchResults[source] ?? const [];
        final isLoading = controller.loadingSources.contains(source);

        if (medias.isEmpty && !isLoading) {
          return const SizedBox.shrink();
        }

        return SourceSearchCarousel(
          key: ValueKey(source.id ?? source.name ?? index),
          source: source,
          type: itemType,
          future: isLoading ? _pendingSearchFuture : Future.value(medias),
          isInitiallyResolved: !isLoading,
          initialData: isLoading ? null : medias,
          onItemTap: (item) => controller.fetchDetail(item, source),
        );
      },
    );
  }

  Widget _buildEpisodeStep(
      BuildContext context, DownloadSearchController controller) {
    final theme = context.colors;
    final media = controller.selectedMedia.value;
    final isManga = controller.mediaType.value == 1;

    if (isManga) {
      return _buildChapterStep(context, controller, theme, media);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              AnymexOnTap(
                onTap: () => controller.resetDetail(),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.surfaceContainerHighest.opaque(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 16, color: theme.onSurface),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnymeXText(media?.title ?? 'Details',
                    variant: TextVariant.semiBold, size: 15, maxLines: 1),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Obx(() {
            if (controller.isFetchingDetail.value) {
              return const Center(child: AnymeXProgressIndicator());
            }
            if (controller.episodes.isEmpty) {
              return _buildEmptyState(
                theme: theme,
                icon: HugeIcons.strokeRoundedPlay,
                message: context.l10n.noEpisodesFound,
                subtitle: context.l10n.couldNotFetchEpisodesForThis,
              );
            }

            final sortSections = buildEpisodeSortSections(controller.episodes);
            final filteredList = controller.filteredEpisodes;
            final chunkedEpisodes = chunkEpisodes(
              filteredList,
              calculateChunkSize(filteredList),
            );

            final safeChunkIndex = chunkedEpisodes.isEmpty
                ? 0
                : controller.selectedChunkIndex.value
                    .clamp(0, chunkedEpisodes.length - 1);

            final currentBatch = chunkedEpisodes.isNotEmpty
                ? chunkedEpisodes[safeChunkIndex]
                : <Episode>[];

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 92),
              children: [
                if (sortSections.isNotEmpty)
                  ...sortSections.map((section) {
                    final values = controller.episodes
                        .where((episode) {
                          final sortMap = episode.sortMap;
                          return controller.selectedSortValues.entries
                              .every((entry) {
                            if (entry.key == section.key) return true;
                            return sortMap[entry.key]?.trim() == entry.value;
                          });
                        })
                        .map((episode) => episode.sortMap[section.key]?.trim())
                        .whereType<String>()
                        .where((value) => value.isNotEmpty)
                        .toSet()
                        .toList()
                      ..sort(compareEpisodeSortValues);

                    if (values.length <= 1) {
                      return const SizedBox.shrink();
                    }
                    return EpisodeSortKeySelector(
                      title: section.title,
                      labelPrefix: section.labelPrefix != "Type"
                          ? section.labelPrefix
                          : "",
                      sortKeys: values,
                      selectedSortKey:
                          RxnString(controller.selectedSortValues[section.key]),
                      onSortKeySelected: (sortValue) {
                        if (controller.selectedSortValues[section.key] ==
                            sortValue) {
                          return;
                        }
                        controller.selectedSortValues[section.key] = sortValue;
                        controller.initSortGrouping(controller.episodes);
                        controller.selectedChunkIndex.value = 0;
                      },
                    );
                  }),
                if (chunkedEpisodes.isNotEmpty && chunkedEpisodes.length > 2)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(context.l10n.range,
                            variant: TextVariant.bold, size: 14),
                        EpisodeChunkSelector(
                          chunks: chunkedEpisodes,
                          selectedChunkIndex: controller.selectedChunkIndex,
                          onChunkSelected: (index) {
                            controller.selectedChunkIndex.value = index;
                          },
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedPlay,
                          size: 14, color: theme.primary),
                      const SizedBox(width: 6),
                      AnymeXText(
                        context.l10n.episodesCount(filteredList.length),
                        size: 12,
                        color: theme.primary,
                      ),
                      const Spacer(),
                      AnymexOnTap(
                        onTap: () {
                          final allKeys = currentBatch
                              .map((e) => e.link ?? e.number)
                              .toSet();
                          if (allKeys.isNotEmpty &&
                              allKeys.every(
                                  controller.selectedEpisodes.contains)) {
                            controller.selectedEpisodes.removeAll(allKeys);
                          } else {
                            controller.selectedEpisodes.addAll(allKeys);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                              color: theme.primaryContainer.opaque(0.3),
                              borderRadius: BorderRadius.circular(10)),
                          child: AnymeXText(
                            currentBatch.isNotEmpty &&
                                    currentBatch.every((e) => controller
                                        .selectedEpisodes
                                        .contains(e.link ?? e.number))
                                ? 'Deselect All'
                                : 'Select All',
                            size: 12,
                            color: theme.primary,
                            variant: TextVariant.semiBold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AnymeXTileBuilder<Episode>(
                  items: currentBatch,
                  isSelection: true,
                  isRadio: false,
                  lazy: true,
                  isSelected: (ep) =>
                      controller.selectedEpisodes.contains(ep.link ?? ep.number),
                  getLeading: (ep) {
                    if (ep.thumbnail != null && ep.thumbnail!.isNotEmpty) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AnymeXImage(
                          imageUrl: ep.thumbnail!,
                          width: 60,
                          height: 38,
                          fit: BoxFit.cover,
                          radius: 8,
                        ),
                      );
                    }
                    return Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: theme.primaryContainer.opaque(0.35),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: AnymeXText(
                          ep.number,
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: theme.primary,
                        ),
                      ),
                    );
                  },
                  getTitle: (ep) => ep.title?.isNotEmpty == true
                      ? ep.title!
                      : 'Episode ${ep.number}',
                  getSubtitle: (ep) {
                    final validEntries = ep.sortMap.entries.where((e) =>
                        e.key.trim().isNotEmpty && e.value.trim().isNotEmpty);
                    if (validEntries.isEmpty) return '';
                    return validEntries
                        .map((e) => '${e.key}: ${e.value}')
                        .join(' · ');
                  },
                  onItemPressed: (ep) {
                    final key = ep.link ?? ep.number;
                    if (controller.selectedEpisodes.contains(key)) {
                      controller.selectedEpisodes.remove(key);
                    } else {
                      controller.selectedEpisodes.add(key);
                    }
                  },
                ),
              ],
            );
          }),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Obx(() => controller.selectedEpisodes.isEmpty ||
                        controller.isFetchingDetail.value
                    ? const SizedBox.shrink()
                    : SafeArea(
                        top: false,
                        child: Material(
                          color: theme.primary,
                          borderRadius: BorderRadius.circular(16),
                          elevation: 6,
                          shadowColor: Colors.black.withValues(alpha: 0.35),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () async {
                              final episodes = controller.selectedEpisodesList;
                              final source = controller.selectedSource.value!;
                              final media = controller.selectedMedia.value;
                              final offlineMedia = OfflineMedia(
                                name: media?.title,
                                poster: media?.cover,
                                cover: media?.cover,
                              );

                              final started = await DownloadServerSelector.show(
                                context,
                                episodes: episodes,
                                source: source,
                                media: offlineMedia,
                                isFromMetadataPage: false,
                              );

                              if (started) {
                                controller.selectedEpisodes.clear();
                                controller.resetDetail();
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(HugeIcons.strokeRoundedDownload04,
                                      size: 20, color: theme.onPrimary),
                                  const SizedBox(width: 8),
                                  AnymeXText(
                                    context.l10n.downloadEpisodesCount(
                                      controller.selectedEpisodes.length,
                                    ),
                                    size: 15,
                                    variant: TextVariant.semiBold,
                                    color: theme.onPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChapterStep(BuildContext context,
      DownloadSearchController controller, ColorScheme theme, XMedia? media) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              AnymexOnTap(
                onTap: () => controller.resetDetail(),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.surfaceContainerHighest.opaque(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 16, color: theme.onSurface),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnymeXText(media?.title ?? 'Details',
                    variant: TextVariant.semiBold, size: 15, maxLines: 1),
              ),
            ],
          ),
        ),
        Expanded(
          child: Obx(() {
            if (controller.isFetchingDetail.value) {
              return const Center(child: AnymeXProgressIndicator());
            }
            if (controller.chapters.isEmpty) {
              return _buildEmptyState(
                theme: theme,
                icon: HugeIcons.strokeRoundedBookOpen01,
                message: context.l10n.noChaptersFound2,
                subtitle: context.l10n.couldNotFetchChaptersForThis,
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedBookOpen01,
                          size: 14, color: theme.primary),
                      const SizedBox(width: 6),
                      AnymeXText(
                        context.l10n.chaptersAvailableCount(
                            controller.filteredChapters.length),
                        size: 12,
                        color: theme.primary,
                      ),
                      const Spacer(),
                      AnymexOnTap(
                        onTap: () {
                          if (controller.selectedChapters.length ==
                              controller.filteredChapters.length) {
                            controller.deselectAllChapters();
                          } else {
                            controller.selectAllChapters();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                              color: theme.primaryContainer.opaque(0.3),
                              borderRadius: BorderRadius.circular(10)),
                          child: AnymeXText(
                            controller.selectedChapters.length ==
                                    controller.filteredChapters.length
                                ? 'Deselect All'
                                : 'Select All',
                            size: 12,
                            color: theme.primary,
                            variant: TextVariant.semiBold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (controller.scanlators.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ScanlatorsRanges(
                      scanlators: controller.scanlators,
                      selectedScanIndex: controller.selectedScanlatorIndex,
                      onScanIndexChanged: () {},
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildQuickSelectBtn(context.l10n.next10,
                          () => controller.selectNextChapters(10)),
                      const SizedBox(width: 8),
                      _buildQuickSelectBtn(context.l10n.next20,
                          () => controller.selectNextChapters(20)),
                      const SizedBox(width: 8),
                      _buildQuickSelectBtn(context.l10n.next100,
                          () => controller.selectNextChapters(100)),
                      const SizedBox(width: 8),
                      _buildQuickSelectBtn(context.l10n.customRange,
                          () => _showRangeDialog(controller)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...controller.filteredChapters.map((chapter) {
                  final isSelected = controller.isChapterSelected(chapter);
                  final numDisplay = chapter.number != null
                      ? 'Chapter ${chapter.formattedNumber}'
                      : chapter.title ?? 'Chapter';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: AnymexOnTap(
                      onTap: () => controller.toggleChapter(chapter),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? theme.primaryContainer.opaque(0.3)
                              : theme.surfaceContainer.opaque(0.25),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? theme.primary.opaque(0.5)
                                : theme.outline.opaque(0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? theme.primary.opaque(0.15)
                                    : theme.primaryContainer.opaque(0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Center(
                                child: Icon(
                                  HugeIcons.strokeRoundedBook02,
                                  size: 18,
                                  color: isSelected
                                      ? theme.primary
                                      : theme.primary.opaque(0.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnymeXText(
                                    numDisplay,
                                    size: 13,
                                    maxLines: 1,
                                    variant: isSelected
                                        ? TextVariant.semiBold
                                        : TextVariant.regular,
                                  ),
                                  if (chapter.title != null &&
                                      chapter.title!.isNotEmpty &&
                                      chapter.title != numDisplay)
                                    AnymeXText(
                                      chapter.title!,
                                      size: 11,
                                      color: theme.onSurface.opaque(0.5),
                                      maxLines: 1,
                                    ),
                                  if (chapter.releaseDate != null &&
                                      chapter.releaseDate!.isNotEmpty)
                                    AnymeXText(
                                      chapter.releaseDate!,
                                      size: 10,
                                      color: theme.primary.opaque(0.6),
                                    ),
                                ],
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSelected
                                      ? theme.primary
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isSelected
                                        ? theme.primary
                                        : theme.outline.opaque(0.4),
                                    width: 2,
                                  )),
                              child: isSelected
                                  ? Icon(Icons.check_rounded,
                                      size: 14, color: theme.onPrimary)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            );
          }),
        ),
        Obx(() => controller.selectedChapters.isEmpty ||
                controller.isFetchingDetail.value
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: AnymexOnTap(
                    onTap: () {
                      final chapters = controller.selectedChaptersList;
                      final source = controller.selectedSource.value!;
                      MangaChapterDownloadConfirm.show(
                        context,
                        chapters: chapters,
                        source: source,
                        media: OfflineMedia(
                          name: media?.title,
                          poster: media?.cover,
                          cover: media?.cover,
                        ),
                        isFromMetadataPage: false,
                      );
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: theme.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedDownload04,
                              size: 20, color: theme.onPrimary),
                          const SizedBox(width: 8),
                          AnymeXText(
                            context.l10n.downloadChaptersCount(
                                controller.selectedChapters.length),
                            size: 15,
                            variant: TextVariant.semiBold,
                            color: theme.onPrimary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )),
      ],
    );
  }

  void _showExtensionSelector(
      BuildContext context, DownloadSearchController controller) {
    final theme = context.colors;
    final sourceController = Get.find<SourceController>();
    final rawSources = controller.mediaType.value == 0
        ? sourceController.installedExtensions
        : sourceController.installedMangaExtensions;
    final allSources = rawSources.toList()
      ..sort((a, b) {
        final nameComp = (a.name ?? '')
            .toLowerCase()
            .compareTo((b.name ?? '').toLowerCase());
        if (nameComp != 0) return nameComp;
        return completeLanguageName(a.lang ?? '')
            .toLowerCase()
            .compareTo(completeLanguageName(b.lang ?? '').toLowerCase());
      });
    final managerNames = <String>[
      'All',
      ...{for (final s in allSources) sourceTypeName(s)}.toList()..sort(),
    ];
    final selectedManager = 'All'.obs;

    List<Source> filteredSourcesFor(String manager) {
      if (manager == 'All') return allSources;
      return allSources
          .where((s) => sourceTypeName(s) == manager)
          .toList();
    }

    AnymeXSheet.custom(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(
                    context.l10n.searchExtensions,
                    variant: TextVariant.bold,
                    size: 20,
                  ),
                  Obx(() {
                    final visible = filteredSourcesFor(selectedManager.value);
                    return AnymeXText(
                      context.l10n.available(visible.length),
                      size: 13,
                      color: theme.onSurface.opaque(0.6),
                    );
                  }),
                ],
              ),
              TextButton(
                onPressed: () {
                  final visible = filteredSourcesFor(selectedManager.value);
                  final visibleIds = visible.map((s) => s.id ?? '').toSet();
                  final allEnabled = visibleIds
                      .every((id) => !controller.disabledSourceIds.contains(id));
                  if (allEnabled) {
                    controller.disabledSourceIds.addAll(visibleIds);
                  } else {
                    controller.disabledSourceIds.removeAll(visibleIds);
                  }
                },
                child: Obx(() {
                  final visible = filteredSourcesFor(selectedManager.value);
                  final allEnabled = visible.every(
                    (s) => !controller.disabledSourceIds.contains(s.id ?? ''),
                  );
                  return AnymeXText(
                    allEnabled
                        ? context.l10n.disableAll
                        : context.l10n.enableAll,
                    color: theme.primary,
                    variant: TextVariant.semiBold,
                  );
                }),
              ),
            ],
          ),
          if (managerNames.length > 2) ...[
            const SizedBox(height: 12),
            Obx(() {
              final current = selectedManager.value;
              return AnymeXPills(
                items: managerNames.map((name) {
                  return PillItem(
                    label: name,
                    count: filteredSourcesFor(name).length,
                    isSelected: current == name,
                    onTap: () => selectedManager.value = name,
                  );
                }).toList(),
              );
            }),
          ],
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.55,
            ),
            child: Obx(() {
              final disabledSnapshot = controller.disabledSourceIds.toSet();
              final visibleSources = filteredSourcesFor(selectedManager.value);
              return AnymeXTileBuilder<Source>(
                items: visibleSources,
                isSelection: true,
                isRadio: false,
                lazy: true,
                isSelected: (source) =>
                    !disabledSnapshot.contains(source.id ?? ''),
                getLeading: (source) {
                  final iconUrl = source.iconUrl?.trim() ?? '';
                  if (iconUrl.isNotEmpty) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AnymeXImage(
                        imageUrl: iconUrl,
                        width: 34,
                        height: 34,
                        radius: 10,
                      ),
                    );
                  }
                  return Icon(
                    Icons.extension_rounded,
                    size: 24,
                    color: disabledSnapshot.contains(source.id ?? '')
                        ? theme.onSurface.opaque(0.4)
                        : theme.primary,
                  );
                },
                getTitle: (source) => source.name ?? 'Unknown',
                getSubtitle: (source) {
                  final parts = <String>[
                    sourceTypeName(source),
                    if ((source.lang ?? '').isNotEmpty)
                      completeLanguageName(source.lang!),
                  ];
                  return parts.join(' · ');
                },
                onItemPressed: (source) =>
                    controller.toggleSource(source.id ?? ''),
              );
            }),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: theme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: AnymeXText(
                context.l10n.done2,
                variant: TextVariant.bold,
              ),
            ),
          ),
        ],
      ),
      context,
      showDragHandle: true,
    );
  }

  Widget _buildQuickSelectBtn(String label, VoidCallback onTap) {
    final theme = context.colors;
    return AnymexOnTap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnymeXText(
          label,
          size: 12,
          color: theme.onSurface,
          variant: TextVariant.semiBold,
        ),
      ),
    );
  }

  void _showRangeDialog(DownloadSearchController controller) {
    double start = 1;
    double end = 10;

    AnymeXDialog(
      title: context.l10n.selectRange,
      contentWidget: Obx(() => Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildSelectionTypeBtn(
                      label: context.l10n.chapterNumber,
                      isSelected: !controller.selectByIndex.value,
                      onTap: () => controller.selectByIndex.value = false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSelectionTypeBtn(
                      label: context.l10n.byIndex,
                      isSelected: controller.selectByIndex.value,
                      onTap: () => controller.selectByIndex.value = true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildRoundedInput(
                label: controller.selectByIndex.value
                    ? context.l10n.startIndex
                    : 'Start Chapter',
                onChanged: (val) {
                  start = double.tryParse(val) ?? start;
                },
              ),
              const SizedBox(height: 12),
              _buildRoundedInput(
                label: controller.selectByIndex.value
                    ? context.l10n.endIndex
                    : 'End Chapter',
                onChanged: (val) {
                  end = double.tryParse(val) ?? end;
                },
              ),
            ],
          )),
      onConfirm: () {
        if (controller.selectByIndex.value) {
          controller.selectChapterByIndexRange(start.toInt(), end.toInt());
        } else {
          controller.selectChapterRange(start, end);
        }
      },
    ).show(context);
  }

  Widget _buildSelectionTypeBtn({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = context.colors;
    return AnymexOnTap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? theme.primary : theme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: AnymeXText(
            label,
            size: 12,
            color: isSelected ? theme.onPrimary : theme.onSurface,
            variant: isSelected ? TextVariant.semiBold : TextVariant.regular,
          ),
        ),
      ),
    );
  }

  Widget _buildRoundedInput({
    required String label,
    required ValueChanged<String> onChanged,
  }) {
    final theme = context.colors;

    return TextField(
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: theme.onSurface.opaque(0.5),
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        filled: true,
        fillColor: theme.surfaceVariant.opaque(0.4),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: theme.outline.opaque(0.3),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: theme.primary,
            width: 1.5,
          ),
        ),
      ),
      style: TextStyle(
        color: theme.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      onChanged: onChanged,
    );
  }
}
