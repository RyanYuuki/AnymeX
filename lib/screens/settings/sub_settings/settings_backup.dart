import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';
import 'package:anymex/controllers/services/backup_restore/backup_restore_service.dart';
import 'package:anymex/controllers/sync/progress_sync_section.dart';
import 'package:anymex/screens/settings/sub_settings/settings_extension_manager.dart';
import 'package:anymex/screens/settings/sub_settings/widgets/backup_and_restore_widgets.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/services/auto_backup_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class BackupRestorePage extends StatefulWidget {
  final bool embedded;

  const BackupRestorePage({super.key, this.embedded = false});

  @override
  State<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends State<BackupRestorePage> {
  late final controller = Get.put(BackupRestoreService());

  String _conflictMode = 'Merge';
  String? _selectedFilePath;
  String? _selectedFileName;
  String? _backupPassword;
  Map<String, dynamic>? _loadedBackupInfo;
  bool _isLoadingFile = false;

  RestoreOptions _restoreOptions = RestoreOptions();

  @override
  void dispose() {
    Get.delete<BackupRestoreService>();
    super.dispose();
  }

  void _openExportSheet() {
    AnymeXSheet.custom(
      ExportBackupSheet(
        controller: controller,
        onExport: (options, password) async {
          Navigator.of(context).pop();
          await _executeExport(options, password);
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  Future<void> _executeExport(BackupOptions options, String? password) async {
    setState(() {
      controller.isBackingUp.value = true;
    });

    try {
      final path = await controller.exportBackupToExternal(
        password: password,
        options: options,
      );
      if (path != null && mounted) {
        snackBar(context.l10n.backupSavedSuccessfully);
      }
    } catch (e) {
      if (mounted) {
        snackBar(context.l10n.backupFailed((e.toString()).toString()));
      }
    } finally {
      if (mounted) {
        setState(() {
          controller.isBackingUp.value = false;
        });
      }
    }
  }

  Future<void> _pickAndLoadFile() async {
    try {
      final path = await controller.pickBackupFile();
      if (path == null) return;
      await _loadBackupFile(path);
    } catch (e) {
      snackBar(Get.context!.l10n.errorSelectingFile((e.toString()).toString()));
    }
  }

  Future<void> _loadBackupFile(String path) async {
    setState(() {
      _isLoadingFile = true;
    });

    try {
      final isEncrypted = await controller.isBackupEncrypted(path);
      String? password;

      if (isEncrypted) {
        if (!mounted) return;
        password = await _showPasswordDialog(context);
        if (password == null) {
          setState(() {
            _isLoadingFile = false;
          });
          return;
        }
      }

      final info = await controller.getBackupInfo(path, password: password);
      if (info == null) {
        snackBar(Get.context!.l10n.invalidBackupFileOrIncorrectPassword);
        setState(() {
          _isLoadingFile = false;
        });
        return;
      }

      final fileName = path.split(Platform.pathSeparator).last;
      if (mounted) {
        setState(() {
          _selectedFilePath = path;
          _selectedFileName = fileName;
          _backupPassword = password;
          _loadedBackupInfo = info;
          _restoreOptions = RestoreOptions(
            anime: info['hasAnime'] ?? false,
            manga: info['hasManga'] ?? false,
            novel: info['hasNovel'] ?? false,
            customLists: info['hasCustomLists'] ?? false,
            stats: info['hasStats'] ?? false,
            settings: SettingsOptions(
              appearance: info['hasAppearance'] ?? false,
              player: info['hasPlayer'] ?? false,
              reader: info['hasReader'] ?? false,
              extensions: info['hasExtSettings'] ?? false,
              downloads: info['hasDownloadSettings'] ?? false,
              general: info['hasGeneralSettings'] ?? false,
              authTokens: false,
            ),
            extensionsData: info['hasExtensionsData'] ?? false,
            extensionFiles: info['hasExtensionFiles'] ?? false,
            runtimeHost: info['hasRuntimeHost'] ?? false,
          );
          _isLoadingFile = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingFile = false;
        });
        snackBar(context.l10n.failedToLoadBackup((e.toString()).toString()));
      }
    }
  }

  Future<void> _executeRestore() async {
    if (_selectedFilePath == null || _loadedBackupInfo == null) {
      snackBar(context.l10n.pleaseSelectABackupFileFirst);
      return;
    }

    if (!_restoreOptions.hasAnySelected) {
      snackBar(context.l10n.pleaseSelectAtLeastOneItemTo);
      return;
    }

    setState(() {
      controller.isRestoring.value = true;
    });

    try {
      final needsHostPrompt = await controller.restoreBackup(
        _selectedFilePath!,
        password: _backupPassword,
        merge: _conflictMode == 'Merge',
        options: _restoreOptions,
      );
      if (mounted) {
        snackBar(context.l10n.backupRestoredSuccessfully);
        if (needsHostPrompt) {
          _showMissingRuntimeDialog();
        }
      }
    } catch (e) {
      if (mounted) {
        snackBar(context.l10n.restoreFailed((e.toString()).toString()));
      }
    } finally {
      if (mounted) {
        setState(() {
          controller.isRestoring.value = false;
        });
      }
    }
  }

  Future<String?> _showPasswordDialog(BuildContext context) async {
    final passwordController = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => PasswordInputDialog(
        controller: passwordController,
      ),
    );
  }

  void _showConflictHandlingMenu(BuildContext context) {
    AnymeXSheet.custom(
      Builder(
        builder: (ctx) {
          final theme = Theme.of(ctx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXText(
                context.l10n.conflictHandling,
                variant: TextVariant.bold,
                size: 18,
              ),
              const SizedBox(height: 16),
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                title: AnymeXText(context.l10n.merge,
                    variant: TextVariant.bold, size: 15),
                subtitle: AnymeXText(
                    context.l10n.combineBackupDataWithExistingData,
                    size: 12),
                trailing: _conflictMode == 'Merge'
                    ? Icon(Icons.check_circle_rounded,
                        color: theme.colorScheme.primary)
                    : null,
                onTap: () {
                  setState(() => _conflictMode = 'Merge');
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                title: AnymeXText(context.l10n.overwrite,
                    variant: TextVariant.bold, size: 15),
                subtitle: AnymeXText(
                    context.l10n.replaceExistingDataOnThisDevice,
                    size: 12),
                trailing: _conflictMode == 'Overwrite'
                    ? Icon(Icons.check_circle_rounded,
                        color: theme.colorScheme.primary)
                    : null,
                onTap: () {
                  setState(() => _conflictMode = 'Overwrite');
                  Navigator.pop(ctx);
                },
              ),
            ],
          );
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  void _showMissingRuntimeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AnymeXDialog(
        title: context.l10n.runtimeHostRequired,
        confirmText: context.l10n.goToRuntimeManager,
        cancelText: context.l10n.later,
        onConfirm: () {
          Get.to(() => const SettingsExtensionManager());
        },
        contentWidget: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Theme.of(ctx).colorScheme.error,
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AnymeXText(
                    context.l10n.missingRuntimeHost,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Theme.of(ctx).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AnymeXText(
              "Extensions have been restored to your app, but no runtime host is installed or active on this device.\n\nTo run your extensions properly, please install the runtime host in the Runtime Manager.",
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExportSection(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: AnymeXText(
            context.l10n.exportLabel,
            size: 12,
            variant: TextVariant.bold,
            color: theme.colorScheme.onSurfaceVariant.opaque(0.7),
          ),
        ),
        AnymeXContainer(
          color: theme.colorScheme.surfaceContainer
              .opaque(0.45, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(18.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnymeXTile(
                backgroundColor: Colors.transparent,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(18.0)),
                icon: Icons.archive_outlined,
                title: context.l10n.exportDeviceBackup,
                subtitle:
                    context.l10n.createAFullAnymexArchiveOf,
                showChevron: false,
                onTap: controller.isBackingUp.value ? null : _openExportSheet,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed:
                        controller.isBackingUp.value ? null : _openExportSheet,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (controller.isBackingUp.value)
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  theme.colorScheme.onPrimary),
                            ),
                          )
                        else ...[
                          Icon(Icons.file_upload_outlined,
                              color: theme.colorScheme.onPrimary, size: 20),
                          const SizedBox(width: 8),
                          AnymeXText(
                            "Configure & Export",
                            variant: TextVariant.bold,
                            color: theme.colorScheme.onPrimary,
                            size: 15,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImportSection(BuildContext context) {
    final theme = Theme.of(context);
    final info = _loadedBackupInfo;

    final animeCount = info?['animeCount'] as int? ?? 0;
    final mangaCount = info?['mangaCount'] as int? ?? 0;
    final novelCount = info?['novelCount'] as int? ?? 0;
    final totalTitles = animeCount + mangaCount + novelCount;

    final animeLists = info?['animeCustomListsCount'] as int? ?? 0;
    final mangaLists = info?['mangaCustomListsCount'] as int? ?? 0;
    final novelLists = info?['novelCustomListsCount'] as int? ?? 0;
    final totalLists = animeLists + mangaLists + novelLists;

    final extDataCount = info?['extensionsDataCount'] as int? ?? 0;
    final extFilesCount = info?['extensionFilesCount'] as int? ?? 0;

    final hasRuntime = info?['hasRuntimeHost'] as bool? ?? false;
    final runtimePlatform = info?['runtimeHostPlatform'] as String? ?? '';
    final runtimeSize = info?['runtimeHostSize'] as int? ?? 0;
    final runtimeSizeStr = runtimeSize > 0
        ? '${(runtimeSize / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '';

    final hasAppearance = info?['hasAppearance'] as bool? ?? false;
    final hasPlayer = info?['hasPlayer'] as bool? ?? false;
    final hasReader = info?['hasReader'] as bool? ?? false;
    final hasExtSettings = info?['hasExtSettings'] as bool? ?? false;
    final hasDownloadSettings = info?['hasDownloadSettings'] as bool? ?? false;
    final hasGeneralSettings = info?['hasGeneralSettings'] as bool? ?? false;
    final hasAuthTokens = info?['hasAuthTokens'] as bool? ?? false;

    final hasAnySettings = hasAppearance ||
        hasPlayer ||
        hasReader ||
        hasExtSettings ||
        hasDownloadSettings ||
        hasGeneralSettings ||
        hasAuthTokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: AnymeXText(
            context.l10n.importLabel,
            size: 12,
            variant: TextVariant.bold,
            color: theme.colorScheme.onSurfaceVariant.opaque(0.7),
          ),
        ),
        if (info == null)
          AnymeXContainer(
            color: theme.colorScheme.surfaceContainer
                .opaque(0.45, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(18.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXTile(
                  backgroundColor: Colors.transparent,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18.0)),
                  icon: Icons.folder_open_rounded,
                  title: context.l10n.backupArchive,
                  subtitle:
                      "Select an .anymex, .tachibk, .proto.gz, or .zip backup file",
                  showChevron: false,
                  onTap: _isLoadingFile ? null : _pickAndLoadFile,
                ),
                if (_isLoadingFile)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _pickAndLoadFile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.file_open_outlined,
                                color: theme.colorScheme.onPrimary, size: 20),
                            const SizedBox(width: 8),
                            AnymeXText(
                              "Choose a backup file (.anymex)",
                              variant: TextVariant.bold,
                              color: theme.colorScheme.onPrimary,
                              size: 15,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        else
          AnymeXTileBuilder<dynamic>(
            items: const [],
            getTitle: (_) => '',
            onItemPressed: (_) {},
            children: [
              AnymeXTile(
                icon: Icons.folder_open_rounded,
                title: context.l10n.backupArchive,
                subtitle: _selectedFileName ??
                    "Select an .anymex, .tachibk, .proto.gz, or .zip backup file",
                trailing: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.opaque(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: AnymeXText(
                    (info['format'] as String?)?.toUpperCase() ?? "LOADED",
                    size: 10,
                    variant: TextVariant.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                onTap: _pickAndLoadFile,
              ),
              if (_isLoadingFile)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
              AnymeXTile(
                icon: Icons.tune_rounded,
                title: context.l10n.conflictHandling,
                subtitle: _conflictMode == 'Merge'
                    ? context.l10n.mergeWithExistingDeviceData
                    : context.l10n.overwriteExistingDeviceData,
                trailing: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color:
                        theme.colorScheme.surfaceContainerHighest.opaque(0.5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.opaque(0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnymeXText(
                        _conflictMode == 'Merge'
                            ? context.l10n.merge
                            : context.l10n.overwrite,
                        size: 13,
                        variant: TextVariant.semiBold,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          size: 16, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
                onTap: () => _showConflictHandlingMenu(context),
              ),
              AnymeXExpansionTile(
                title: context.l10n.mediaLibrary,
                subtitle: context.l10n.backupLibrarySummary(
                    totalTitles, animeCount, mangaCount, novelCount),
                icon: Icons.video_library_rounded,
                initialExpanded: true,
                useCard: false,
                content: Column(
                  children: [
                    if (info['hasAnime'] ?? false)
                      AnymeXTile.checkbox(
                        icon: Icons.movie_filter_rounded,
                        title: context.l10n.animeLibrary,
                        subtitle: context.l10n.titlesAndHistory(animeCount.toString()),
                        value: _restoreOptions.anime,
                        onChanged: (v) =>
                            setState(() => _restoreOptions.anime = v),
                      ),
                    if (info['hasManga'] ?? false)
                      AnymeXTile.checkbox(
                        icon: Icons.menu_book_rounded,
                        title: context.l10n.mangaLibrary,
                        subtitle: context.l10n.titlesAndChapters(mangaCount.toString()),
                        value: _restoreOptions.manga,
                        onChanged: (v) =>
                            setState(() => _restoreOptions.manga = v),
                      ),
                    if (info['hasNovel'] ?? false)
                      AnymeXTile.checkbox(
                        icon: Icons.auto_stories_rounded,
                        title: context.l10n.novelLibrary,
                        subtitle: context.l10n.titlesAndReadingState(novelCount.toString()),
                        value: _restoreOptions.novel,
                        onChanged: (v) =>
                            setState(() => _restoreOptions.novel = v),
                      ),
                  ],
                ),
              ),
              AnymeXTile.checkbox(
                icon: Icons.insights_rounded,
                title: context.l10n.progressHistory,
                subtitle: (info['hasStats'] ?? false)
                    ? context.l10n.episodeProgressReadingLogsStats
                    : context.l10n.noProgressOrActivityDataInBackup,
                enabled: info['hasStats'] ?? false,
                value: _restoreOptions.stats,
                onChanged: (v) => setState(() => _restoreOptions.stats = v),
              ),
              AnymeXTile.checkbox(
                icon: Icons.playlist_play_rounded,
                title: context.l10n.customLists,
                subtitle: context.l10n.customListsAcrossMedia(totalLists.toString()),
                enabled: totalLists > 0,
                value: _restoreOptions.customLists,
                onChanged: (v) =>
                    setState(() => _restoreOptions.customLists = v),
              ),
              AnymeXExpansionTile(
                title: context.l10n.extensionsSources,
                subtitle: context.l10n.backupExtensionsSummary(
                    extDataCount, extFilesCount),
                icon: Icons.extension_rounded,
                initialExpanded: true,
                useCard: false,
                content: Column(
                  children: [
                    if (info['hasExtensionsData'] ?? false)
                      AnymeXTile.checkbox(
                        icon: Icons.source_rounded,
                        title: context.l10n.configurationsRepos,
                        subtitle: context.l10n.registeredExtensionEntries(extDataCount.toString()),
                        value: _restoreOptions.extensionsData,
                        onChanged: (v) =>
                            setState(() => _restoreOptions.extensionsData = v),
                      ),
                    if (info['hasExtensionFiles'] ?? false)
                      AnymeXTile.checkbox(
                        icon: Icons.folder_zip_rounded,
                        title: context.l10n.installedPackages,
                        subtitle: context.l10n.extensionZipBundles(extFilesCount.toString()),
                        value: _restoreOptions.extensionFiles,
                        onChanged: (v) =>
                            setState(() => _restoreOptions.extensionFiles = v),
                      ),
                  ],
                ),
              ),
              if (hasAnySettings)
                AnymeXExpansionTile(
                  title: context.l10n.appSettingsSessions,
                  subtitle: hasAuthTokens
                      ? '${context.l10n.backupSettingsSummary} • ${context.l10n.authTokensLabel}'
                      : context.l10n.backupSettingsSummary,
                  icon: Icons.settings_rounded,
                  initialExpanded: true,
                  useCard: false,
                  content: Column(
                    children: [
                      if (hasAppearance)
                        AnymeXTile.checkbox(
                          icon: Icons.palette_outlined,
                          title: context.l10n.appearanceTheme,
                          subtitle: context.l10n.uiLayoutColorsAndVisualStyles,
                          value: _restoreOptions.settings.appearance,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.appearance = v),
                        ),
                      if (hasPlayer)
                        AnymeXTile.checkbox(
                          icon: Icons.play_circle_outline_rounded,
                          title: context.l10n.videoPlayer,
                          subtitle:
                              context.l10n.playerControlsSubtitlesAndPlaybackPreferences,
                          value: _restoreOptions.settings.player,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.player = v),
                        ),
                      if (hasReader)
                        AnymeXTile.checkbox(
                          icon: Icons.chrome_reader_mode_outlined,
                          title: context.l10n.readerPreferences,
                          subtitle:
                              context.l10n.mangaNovelViewerSettingsTapZones,
                          value: _restoreOptions.settings.reader,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.reader = v),
                        ),
                      if (hasExtSettings)
                        AnymeXTile.checkbox(
                          icon: Icons.extension_outlined,
                          title: context.l10n.extensionPreferences,
                          subtitle:
                              context.l10n.extensionSettingsAndSourceConfigurations,
                          value: _restoreOptions.settings.extensions,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.extensions = v),
                        ),
                      if (hasDownloadSettings)
                        AnymeXTile.checkbox(
                          icon: Icons.download_done_rounded,
                          title: context.l10n.downloadsStorage,
                          subtitle: context.l10n.downloadQualityStoragePaths,
                          value: _restoreOptions.settings.downloads,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.downloads = v),
                        ),
                      if (hasGeneralSettings)
                        AnymeXTile.checkbox(
                          icon: Icons.tune_rounded,
                          title: context.l10n.generalPreferences,
                          subtitle:
                              context.l10n.generalAppSettingsAndSyncServices,
                          value: _restoreOptions.settings.general,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.general = v),
                        ),
                      if (hasAuthTokens)
                        AnymeXTile.checkbox(
                          icon: Icons.vpn_key_outlined,
                          title: context.l10n.loginSessions,
                          subtitle: context.l10n.accountTokensAnilistMalSimkl,
                          value: _restoreOptions.settings.authTokens,
                          onChanged: (v) => setState(
                              () => _restoreOptions.settings.authTokens = v),
                        ),
                    ],
                  ),
                ),
              if (hasRuntime)
                AnymeXTile.checkbox(
                  icon: Icons.memory_rounded,
                  title: context.l10n.runtimeHost,
                  subtitle:
                      "$runtimePlatform runtime${runtimeSizeStr.isNotEmpty ? ' • $runtimeSizeStr' : ''}",
                  value: _restoreOptions.runtimeHost,
                  onChanged: (v) =>
                      setState(() => _restoreOptions.runtimeHost = v),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed:
                        controller.isRestoring.value ? null : _executeRestore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (controller.isRestoring.value)
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  theme.colorScheme.onPrimary),
                            ),
                          )
                        else ...[
                          Icon(Icons.file_download_outlined,
                              color: theme.colorScheme.onPrimary, size: 20),
                          const SizedBox(width: 8),
                          AnymeXText(
                            context.l10n.importBackup,
                            variant: TextVariant.bold,
                            color: theme.colorScheme.onPrimary,
                            size: 15,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: AnymeXText(
            context.l10n.externalBackupsRestoreMetadataAndConfigurations,
            size: 12,
            color: theme.colorScheme.onSurfaceVariant.opaque(0.6),
          ),
        ),
      ],
    );
  }

  Future<void> _showOptionPicker<T>({
    required String title,
    required List<T> items,
    required T value,
    required String Function(T) itemLabel,
    required ValueChanged<T> onChanged,
  }) async {
    final selected = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final maxH = MediaQuery.of(sheetCtx).size.height * 0.72;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: context.colors.outline.opaque(0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AnymeXText(
                    title,
                    style: TextStyle(
                      color: context.colors.onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (maxH - 90).clamp(120.0, 560.0),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    primary: false,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final item = items[index];
                      final sel = item == value;
                      return Material(
                        color: sel
                            ? context.colors.primary.opaque(0.16)
                            : context.colors.surfaceContainer.opaque(0.72),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(sheetCtx, item),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 13),
                            child: Row(
                              children: [
                                Expanded(
                                  child: AnymeXText(
                                    itemLabel(item),
                                    style: TextStyle(
                                      color: context.colors.onSurface,
                                      fontSize: 15,
                                      fontWeight: sel
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                Icon(
                                  sel
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  size: 19,
                                  color: sel
                                      ? context.colors.primary
                                      : context.colors.onSurface.opaque(0.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (selected != null) onChanged(selected);
  }

  Widget _buildAutoBackupSection(BuildContext context) {
    final l10n = context.l10n;
    final enabled = AutoBackupService.enabled;
    final interval = AutoBackupService.intervalHours;
    final maxKeep = AutoBackupService.maxKeep;
    final lastRun = AutoBackupService.lastRunTime;
    final lastRunText = lastRun == null
        ? l10n.neverLabel
        : '${lastRun.year}-${lastRun.month.toString().padLeft(2, '0')}-${lastRun.day.toString().padLeft(2, '0')} '
            '${lastRun.hour.toString().padLeft(2, '0')}:${lastRun.minute.toString().padLeft(2, '0')}';

    return AnymeXSectionBuilder(
      title: l10n.autoBackup,
      children: [
        AnymeXTile.toggle(
          icon: Icons.schedule_rounded,
          title: l10n.enableAutoBackup,
          subtitle: l10n.enableAutoBackupSubtitle,
          value: enabled,
          onChanged: (v) {
            AutoBackupService.setEnabled(v);
            setState(() {});
          },
        ),
        if (enabled) ...[
          AnymeXTile(
            icon: Icons.timer_outlined,
            title: l10n.backupInterval,
            subtitle: l10n.everyNHours(interval),
            onTap: () => _showOptionPicker<int>(
              title: l10n.backupInterval,
              items: const [12, 24, 48],
              value: interval,
              itemLabel: (h) => l10n.everyNHours(h),
              onChanged: (h) {
                AutoBackupService.setIntervalHours(h);
                setState(() {});
              },
            ),
          ),
          AnymeXTile(
            icon: Icons.folder_copy_outlined,
            title: l10n.keepLastBackups,
            subtitle: l10n.keepLastNBackups(maxKeep),
            onTap: () => _showOptionPicker<int>(
              title: l10n.keepLastBackups,
              items: const [3, 5, 10],
              value: maxKeep,
              itemLabel: (n) => l10n.keepLastN(n),
              onChanged: (n) {
                AutoBackupService.setMaxKeep(n);
                setState(() {});
              },
            ),
          ),
          AnymeXTile(
            icon: Icons.backup_outlined,
            title: l10n.runAutoBackupNow,
            subtitle: l10n.lastBackupStatus(lastRunText),
            onTap: () async {
              final ok = await AutoBackupService.instance.runNow();
              if (!mounted) return;
              setState(() {});
              snackBar(ok ? l10n.autoBackupSaved : l10n.autoBackupFailed);
            },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<Map<String, dynamic>>(
          future: controller.getLibraryStats(),
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data != null) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: LibraryDashboard(stats: snapshot.data!),
              );
            }
            return const SizedBox.shrink();
          },
        ),
        _buildExportSection(context),
        const SizedBox(height: 24),
        _buildAutoBackupSection(context),
        const SizedBox(height: 24),
        _buildImportSection(context),
        const SizedBox(height: 24),
        const ProgressSyncSection(),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.backup,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              16.0, AnymeXHeaderScope.of(ctx), 16.0, 32.0),
          child: content,
        ),
      ),
    );
  }
}
