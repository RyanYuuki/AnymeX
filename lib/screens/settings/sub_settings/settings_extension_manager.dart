import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/screens/extensions/widgets/plugin_manager.dart';
import 'package:anymex/services/crash_detector.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:anymex_extension_runtime_bridge/AnymeXBridge.dart';
import 'package:anymex_extension_runtime_bridge/ExtensionManager.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class SettingsExtensionManager extends StatefulWidget {
  const SettingsExtensionManager({super.key});

  @override
  State<SettingsExtensionManager> createState() =>
      _SettingsExtensionManagerState();
}

class _SettingsExtensionManagerState extends State<SettingsExtensionManager> {
  final _pluginManager = PluginManager();
  bool _isCheckingUpdate = false;
  bool _isSyncingLocalApk = false;
  bool _needsRestart = false;
  final RxBool _isLoadedFromStorage = false.obs;
  String get _installedVersion => AnymeXRuntimeBridge.installedVersion;

  String get _installedReleaseTitle =>
      AnymeXRuntimeBridge.installedReleaseTitle;

  bool get _isPluginInstalled => AnymeXRuntimeBridge.isPluginInstalled;

  @override
  void initState() {
    super.initState();
    _checkStorageStatus();
  }

  void _checkStorageStatus() async {
    final status = await AnymeXRuntimeBridge.isLoadedFromStorage();
    _isLoadedFromStorage.value = status;
  }

  void _showInstallPopup() async {
    final oldVersion = _installedVersion;
    await _pluginManager.showInstallSheet(context);
    if (mounted) {
      if (_installedVersion != oldVersion) {
        setState(() {
          _needsRestart = true;
        });
      } else {
        setState(() {});
      }
    }
  }

  void _showUpdatePopup() async {
    final release = await _pluginManager.fetchLatestRelease();
    if (!mounted) return;
    if (release == null) {
      errorSnackBar(context.l10n.failedToCheckForUpdates);
      return;
    }
    final currentVersion = _installedVersion;
    if (currentVersion.isEmpty) {
      _showInstallPopup();
      return;
    }
    if (_pluginManager.isNewerVersion(currentVersion, release.tagName)) {
      final oldVersion = _installedVersion;
      await _pluginManager.showUpdateSheet(
        context,
        release: release,
        installedVersion: currentVersion,
      );
      if (mounted) {
        if (_installedVersion != oldVersion) {
          setState(() {
            _needsRestart = true;
          });
        } else {
          setState(() {});
        }
      }
    } else {
      successSnackBar(context.l10n.pluginIsAlreadyUpToDate);
    }
  }

  void _checkForUpdates() async {
    setState(() => _isCheckingUpdate = true);
    try {
      final release = await _pluginManager.fetchLatestRelease();
      if (!mounted) return;
      if (release == null) {
        errorSnackBar(context.l10n.failedToCheckForUpdates);
        return;
      }
      final currentVersion = _installedVersion;
      if (currentVersion.isEmpty) {
        _showInstallPopup();
        return;
      }
      if (_pluginManager.isNewerVersion(currentVersion, release.tagName)) {
        _showUpdatePopup();
      } else {
        successSnackBar(context.l10n.pluginIsAlreadyUpToDate);
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  void _syncLocalApk() async {
    if (_isSyncingLocalApk) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: Platform.isAndroid ? const ['apk'] : const ['jar'],
      allowMultiple: false,
      withData: false,
    );

    final apkPath = result?.files.single.path;
    if (apkPath == null || apkPath.isEmpty) return;
    if (!mounted) return;

    setState(() => _isSyncingLocalApk = true);
    try {
      await CrashDetector.setBridgeBlocked(false);
      await CrashDetector.restoreRuntimeHostApk();
      final oldVersion = _installedVersion;
      final synced = await _pluginManager.syncLocalApk(apkPath);
      if (mounted && synced) {
        _checkStorageStatus();
        if (_installedVersion != oldVersion) {
          setState(() {
            _needsRestart = true;
          });
        } else {
          setState(() {});
        }
      }
    } finally {
      if (mounted) setState(() => _isSyncingLocalApk = false);
    }
  }

  void _forceReDownload() async {
    final bridge = AnymeXRuntimeBridge.controller;
    if (bridge.isDownloading.value) return;
    try {
      await CrashDetector.setBridgeBlocked(false);
      await CrashDetector.restoreRuntimeHostApk();
      final isBeta = await _pluginManager.isBetaChannel();
      final release = await _pluginManager.fetchLatestRelease(isBeta: isBeta);
      await AnymeXRuntimeBridge.setupRuntime(
        customDownloadUrl: release?.asset.downloadUrl.isNotEmpty == true
            ? release!.asset.downloadUrl
            : null,
        force: true,
        isBeta: isBeta,
      );
      if (release != null) {
        _pluginManager.persistInstalledRelease(release);
      }
      _checkStorageStatus();
      if (mounted) {
        setState(() {
          _needsRestart = true;
        });
      }
      if (bridge.isReady.value) {
        await Get.find<ExtensionManager>()
            .onRuntimeBridgeInitialization(force: true);
        if (mounted) {
          successSnackBar(
              context.l10n.pluginReDownloadedSuccessfullyPleaseRestart);
        }
      } else {
        if (mounted) {
          snackBar(
              context.l10n.pluginReDownloadedPleaseRestartThe);
        }
      }
    } catch (error) {
      if (mounted) errorSnackBar(context.l10n.reDownloadFailed(error.toString()));
    }
  }

  void _showRollbackDialog() async {
    setState(() => _isCheckingUpdate = true);
    final releases = await _pluginManager.fetchReleases();
    setState(() => _isCheckingUpdate = false);
    if (releases.isEmpty) {
      errorSnackBar(Get.context!.l10n.noReleasesFound);
      return;
    }
    if (!mounted) return;
    final theme = Theme.of(context);
    AnymeXSheet(
      title: context.l10n.selectVersionToRollback,
      showDragHandle: true,
      contentWidget: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.5,
        ),
        child: ListView.builder(
          physics: const BouncingScrollPhysics(),
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          itemCount: releases.length,
          itemBuilder: (context, index) {
            final release = releases[index];
            final isCurrent = release.tagName == _installedVersion;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: AnymexOnTap(
                onTap: isCurrent
                    ? null
                    : () {
                        Navigator.pop(context);
                        _performRollback(release);
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? theme.colorScheme.primaryContainer
                            .opaque(0.35, iReallyMeanIt: true)
                        : theme.colorScheme.surfaceContainer
                            .opaque(0.3, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isCurrent
                          ? theme.colorScheme.primary
                              .opaque(0.5, iReallyMeanIt: true)
                          : theme.colorScheme.outline
                              .opaque(0.15, iReallyMeanIt: true),
                      width: isCurrent ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isCurrent
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                          border: Border.all(
                            color: isCurrent
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outline
                                    .opaque(0.4, iReallyMeanIt: true),
                            width: 2,
                          ),
                        ),
                        child: isCurrent
                            ? Icon(Icons.check_rounded,
                                size: 14, color: theme.colorScheme.onPrimary)
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(
                              release.title,
                              style: TextStyle(
                                fontFamily: 'Linotte',
                                fontSize: 14,
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            AnymeXText(
                              release.tagName,
                              style: TextStyle(
                                fontFamily: 'Linotte',
                                fontSize: 12,
                                color: theme.colorScheme.onSurface
                                    .withOpacity(0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ).show(context);
  }

  void _performRollback(PluginRelease release) async {
    final bridge = AnymeXRuntimeBridge.controller;
    if (bridge.isDownloading.value) return;
    try {
      await AnymeXRuntimeBridge.setupRuntime(
        customDownloadUrl: release.asset.downloadUrl,
        force: true,
      );
      _pluginManager.persistInstalledRelease(release);
      _checkStorageStatus();
      if (mounted) {
        setState(() {
          _needsRestart = true;
        });
      }
      if (bridge.isReady.value) {
        await Get.find<ExtensionManager>()
            .onRuntimeBridgeInitialization(force: true);
        if (mounted) {
          successSnackBar(
              context.l10n.rollbackSuccessfulRestart(release.tagName));
        }
      } else {
        if (mounted) {
          snackBar(
              context.l10n.rollbackToDownloadedPleaseRestart(release.tagName));
        }
      }
    } catch (error) {
      if (mounted) errorSnackBar(context.l10n.rollbackFailed(error.toString()));
    }
  }

  Future<void> _openReleasesPage() async {
    final uri = Uri.parse(
        'https://github.com/RyanYuuki/AnymeXExtensionRuntimeBridge/releases');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      snackBar(Get.context!.l10n.couldNotOpenReleasesPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bridge = AnymeXRuntimeBridge.controller;
 
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.extensionManager,
      body: Builder(
          builder: (ctx) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPluginStatusCard(context),
                    8.height(),
                    ..._buildExtensionSettings(context),
                    8.height(),
                    Obx(() {
                      final isReady = bridge.isReady.value;
                      final hasInstalled = isReady ||
                          _isLoadedFromStorage.value ||
                          _isPluginInstalled ||
                          _installedVersion.isNotEmpty;
                      return AnymeXSectionBuilder(
                        title: context.l10n.pluginInstallationSync,
                        children: [
                          AnymeXTile(
                            icon: Icons.cloud_download_rounded,
                            title: hasInstalled
                                ? context.l10n.updatePlugin
                                : context.l10n.downloadThePlugin,
                            subtitle: hasInstalled
                                ? context.l10n.checkInstallLatestPluginUpdate
                                : context.l10n.autoDownloadInstallLatestPlugin,
                            onTap: hasInstalled
                                ? (_isCheckingUpdate
                                    ? null
                                    : _checkForUpdates)
                                : _showInstallPopup,
                            trailing: _isCheckingUpdate
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.primary,
                                    ),
                                  )
                                : null,
                          ),
                          AnymeXTile(
                            icon: Icons.install_mobile_rounded,
                            title: Platform.isAndroid
                                ? context.l10n.loadPluginApkFromStorage
                                : context.l10n.loadPluginJarFromStorage,
                            subtitle: Platform.isAndroid
                                ? context.l10n.selectRuntimeApkFromStorage
                                : context.l10n.selectRuntimeJarFromStorage,
                            onTap:
                                _isSyncingLocalApk ? null : _syncLocalApk,
                            trailing: _isSyncingLocalApk
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.primary,
                                    ),
                                  )
                                : null,
                          ),
                          if (Platform.isAndroid &&
                              CrashDetector.isBridgeBlocked.value)
                            AnymeXTile(
                              icon: Icons.shield_outlined,
                              title: context.l10n.enableRetryRuntimeHost,
                              subtitle:
                                  context.l10n.autoLoadStoppedAfterCrash,
                              onTap: () =>
                                  CrashDetector.restoreAndRetryRuntimeHost(),
                            ),
                          if (hasInstalled || bridge.error.value.isNotEmpty)
                            AnymeXTile(
                              icon: Icons.refresh_rounded,
                              title: context.l10n.forceReDownload,
                              subtitle:
                                  context.l10n.reDownloadAndReinstallThePlugin,
                              onTap: _forceReDownload,
                            ),
                          AnymeXTile(
                            icon: Icons.history_rounded,
                            title: context.l10n.rollbackVersion,
                            subtitle:
                                context.l10n.downgradeOrSwitchToASpecific,
                            onTap: _showRollbackDialog,
                          ),
                          AnymeXTile(
                            icon: Icons.open_in_new_rounded,
                            title: context.l10n.runtimeHostReleases,
                            subtitle:
                                context.l10n.visitGithubReleasesPageForChangelogs,
                            onTap: _openReleasesPage,
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              )),
    );
  }

  Widget _buildPluginStatusCard(BuildContext context) {
    final colors = context.colors;
    final bridge = AnymeXRuntimeBridge.controller;
    return Obx(() {
      final isDownloading = bridge.isDownloading.value;
      final progress = bridge.downloadProgress.value;
      final status = bridge.status.value;
      final isReady = bridge.isReady.value;
      final sizeInfo = bridge.sizeInfo.value;
      final hasError = bridge.error.value.isNotEmpty;
      final isBusy = isDownloading ||
          (status != "Idle" &&
              !isReady &&
              (status.contains("Extracting") || status.contains("Finalizing")));
      final hasInstalledFiles =
          _isPluginInstalled || _isLoadedFromStorage.value || _installedVersion.isNotEmpty;
      final isOperational = isReady && !hasError;

      final cardColor = isBusy
          ? colors.tertiaryContainer
          : hasError
              ? colors.errorContainer
              : isOperational
                  ? colors.primaryContainer
                  : colors.errorContainer;

      final iconColor = isBusy
          ? colors.onTertiaryContainer
          : hasError
              ? colors.onErrorContainer
              : isOperational
                  ? colors.onPrimaryContainer
                  : colors.onErrorContainer;

      final statusTitle = isBusy
          ? context.l10n.downloadingPluginEllipsis
          : hasError
              ? context.l10n.failedToLoadBridge
              : isOperational
                  ? (_isLoadedFromStorage.value
                      ? context.l10n.loadedFromStorage
                      : context.l10n.pluginInstalled)
                  : _needsRestart
                      ? context.l10n.restartRequired
                      : hasInstalledFiles
                          ? context.l10n.pluginNotReady
                          : context.l10n.pluginNotInstalled;

      final statusSubtitle = isBusy
          ? status
          : hasError
              ? context.l10n.extensionBridgeError
              : isOperational
                  ? (_isLoadedFromStorage.value
                      ? context.l10n.usingLocalStorageApk
                      : context.l10n.aniyomiCloudstreamReady)
                  : _needsRestart
                      ? context.l10n.restartAppToApplyPluginChanges
                      : hasInstalledFiles
                          ? context.l10n.bridgeNotRunningRestartRollback
                          : context.l10n.installRuntimePluginUnlock;

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.surfaceContainer.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(18),
          border:
              Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: isBusy
                      ? Padding(
                          padding: const EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: iconColor,
                          ),
                        )
                      : Icon(
                          hasError
                              ? Icons.error_outline_rounded
                              : isOperational
                                  ? Icons.check_circle_rounded
                                  : Icons.warning_amber_rounded,
                          size: 22,
                          color: iconColor,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        statusTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      AnymeXText(
                        statusSubtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: hasError ? colors.error : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isBusy) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        minHeight: 7,
                        value: progress > 0 ? progress : null,
                        backgroundColor: colors.surfaceContainerHighest,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(colors.primary),
                      ),
                    ),
                  ),
                  if (sizeInfo.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    AnymeXText(
                      sizeInfo,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (hasError) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AnymeXText(
                  bridge.error.value,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.error,
                  ),
                ),
              ),
            ],
            if ((isOperational || hasInstalledFiles) && !isBusy) ...[
              if (!_isLoadedFromStorage.value && _installedVersion.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 14),
                _buildMetaRow(colors, 'Version', _installedVersion),
                const SizedBox(height: 8),
                _buildMetaRow(
                    colors,
                    context.l10n.releaseLabel,
                    _installedReleaseTitle.isNotEmpty
                        ? _installedReleaseTitle
                        : 'Unknown'),
                const SizedBox(height: 8),
              ],
            ],
            if (!isBusy && _needsRestart) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.restart_alt_rounded,
                        size: 16, color: colors.onTertiaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AnymeXText(
                        context.l10n.pleaseRestartTheAppToApply,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildMetaRow(ColorScheme colors, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        AnymeXText(
          label,
          style: TextStyle(
            fontSize: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(8),
          ),
          child: AnymeXText(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildExtensionSettings(BuildContext context) {
    final em = Get.find<ExtensionManager>();
    final settingsList = <Widget>[];

    for (final manager in em.managers) {
      final managerSettings = manager.settings;
      if (managerSettings == null || managerSettings.isEmpty) continue;

      final children = <Widget>[];
      for (final entry in managerSettings.entries) {
        final setting = entry.value;

        if (setting.type == 'bool') {
          children.add(
            AnymeXTile.toggle(
              icon: Icons.settings_input_component_rounded,
              title: setting.label,
              subtitle: setting.description,
              value: setting.value as bool,
              onChanged: (val) {
                setting.onChanged(val);
                setState(() {});
              },
            ),
          );
        } else if (setting.type == 'string') {
          children.add(
            AnymeXTile(
              icon: Icons.folder_open_rounded,
              title: setting.label,
              subtitle: (setting.value as String).isNotEmpty
                  ? setting.value as String
                  : setting.description,
              onTap: () => _showTextInputDialog(
                context,
                title: setting.label,
                initialValue: setting.value as String,
                onSave: (val) {
                  setting.onChanged(val);
                  setState(() {});
                },
              ),
            ),
          );
        }
      }

      if (children.isNotEmpty) {
        settingsList.add(
          AnymeXSectionBuilder(
            title: context.l10n.settings2(manager.name.toString()),
            children: children,
          ),
        );
      }
    }

    return settingsList;
  }

  void _showTextInputDialog(
    BuildContext context, {
    required String title,
    required String initialValue,
    required ValueChanged<String> onSave,
  }) {
    final controller = TextEditingController(text: initialValue);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: AnymeXText(title),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: context.l10n.enterValue,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: AnymeXText(context.l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                onSave(controller.text);
                Navigator.of(context).pop();
              },
              child: AnymeXText(context.l10n.save),
            ),
          ],
        );
      },
    );
  }
}
