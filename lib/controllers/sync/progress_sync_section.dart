import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:url_launcher/url_launcher.dart';

class ProgressSyncSection extends StatelessWidget {
  const ProgressSyncSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<GistSyncController>();

    return _GistSyncCard(ctrl: ctrl);
  }
}

class _GistSyncCard extends StatelessWidget {
  final GistSyncController ctrl;
  const _GistSyncCard({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Obx(() {
      final isLogged = ctrl.isLoggedIn.value;
      final isAuthenticating = ctrl.isAuthenticating.value;
      final isSyncing = ctrl.isSyncing.value;
      final isBusy = isAuthenticating || isSyncing;
      final syncEnabled = ctrl.syncEnabled.value;
      final autoDeleteCompletedOnExit = ctrl.autoDeleteCompletedOnExit.value;
      final showExitSyncNotifications = ctrl.showExitSyncNotifications.value;
      final hasCloudGist = ctrl.hasCloudGist.value;
      final lastSyncSuccessful = ctrl.lastSyncSuccessful.value;
      final needsInitialize = hasCloudGist == false;
      final statusColor = _statusColor(
        colors,
        isLogged: isLogged,
        isSyncing: isSyncing,
        hasCloudGist: hasCloudGist,
        lastSyncSuccessful: lastSyncSuccessful,
      );
      final primaryActionLabel = _primaryActionLabel(
        isLogged: isLogged,
        isAuthenticating: isAuthenticating,
        isSyncing: isSyncing,
        needsInitialize: needsInitialize,
      );

      return Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow.opaque(0.4, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isLogged
                ? statusColor.opaque(0.45, iReallyMeanIt: true)
                : colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      _buildIcon(
                        isLogged: isLogged,
                        isSyncing: isSyncing,
                        isAuthenticating: isAuthenticating,
                        statusColor: statusColor,
                        colors: colors,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: AnymeXText(Get.context!.l10n.githubGistSync,
                          variant: TextVariant.semiBold,
                          size: 16,
                        ),
                      ),
                      _StatusPill(
                        label: _statusBadgeLabel(
                          isLogged: isLogged,
                          isAuthenticating: isAuthenticating,
                          isSyncing: isSyncing,
                          hasCloudGist: hasCloudGist,
                          lastSyncSuccessful: lastSyncSuccessful,
                        ),
                        color: statusColor,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!isLogged)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: isAuthenticating
                          ? null
                          : () {
                              unawaited(ctrl.login(context));
                            },
                      icon: isAuthenticating
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.onPrimary,
                              ),
                            )
                          : const Icon(Icons.login_rounded),
                      label: AnymeXText(primaryActionLabel),
                    ),
                  ),
                if (isLogged)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () {
                                      unawaited(ctrl.manualSyncNow());
                                    },
                              icon: isBusy
                                  ? SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.onPrimary,
                                      ),
                                    )
                                  : Icon(
                                      needsInitialize
                                          ? Icons.cloud_upload_rounded
                                          : Icons.sync_rounded,
                                    ),
                              label: AnymeXText(primaryActionLabel),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () {
                                      unawaited(ctrl.refreshCloudGistStatus());
                                      unawaited(ctrl.refreshGithubProfile());
                                      _showManageSheet(context, ctrl);
                                    },
                              icon: const Icon(Icons.tune_rounded),
                              label: AnymeXText(Get.context!.l10n.manage),
                            ),
                          ),
                        ],
                      ),
                      if (hasCloudGist == true) ...[
                        AnymeXSectionBuilder(
                          title: context.l10n.syncPreferences,
                          margin: const EdgeInsets.only(top: 14),
                          children: [
                            AnymeXTile.toggle(
                              icon: Icons.sync_rounded,
                              title: context.l10n.autoSyncProgress,
                              subtitle:
                                  context.l10n.whileWatchingEpisodesOrReadingChapters,
                              value: syncEnabled,
                              onChanged: (v) => ctrl.syncEnabled.value = v,
                            ),
                            AnymeXTile.toggle(
                              icon: Icons.auto_delete_rounded,
                              title: context.l10n.autoDeleteCompletedEntries,
                              subtitle:
                                  context.l10n.removesFinishedMediaFromCloudGist,
                              value: autoDeleteCompletedOnExit,
                              onChanged: (v) {
                                unawaited(ctrl.setAutoDeleteCompletedOnExit(v));
                              },
                            ),
                            AnymeXTile.toggle(
                              icon: Icons.notifications_active_outlined,
                              title: context.l10n.exitSyncNotifications,
                              subtitle:
                                  context.l10n.showSyncResultWhenPlayerOr,
                              value: showExitSyncNotifications,
                              onChanged: (v) {
                                unawaited(ctrl.setExitSyncNotifications(v));
                              },
                            ),
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color:
                                colors.surfaceContainerHigh.opaque(0.45, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AnymeXText(hasCloudGist == null
                                      ? Get.context!.l10n.checkingCloudGistStatus
                                      : Get.context!.l10n.createCloudGistFirst,
                                  size: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  String _statusBadgeLabel({
    required bool isLogged,
    required bool isAuthenticating,
    required bool isSyncing,
    required bool? hasCloudGist,
    required bool? lastSyncSuccessful,
  }) {
    if (!isLogged) return isAuthenticating ? Get.context!.l10n.syncConnecting : Get.context!.l10n.statusDisconnected;
    if (isAuthenticating) return Get.context!.l10n.syncConnecting;
    if (isSyncing) return Get.context!.l10n.syncSyncing;
    if (hasCloudGist == false) return Get.context!.l10n.syncNeedsSetup;
    if (lastSyncSuccessful == false) return Get.context!.l10n.syncAttention;
    return Get.context!.l10n.syncReady;
  }

  String _primaryActionLabel({
    required bool isLogged,
    required bool isAuthenticating,
    required bool isSyncing,
    required bool needsInitialize,
  }) {
    if (!isLogged) {
      return isAuthenticating ? Get.context!.l10n.connectingEllipsis : Get.context!.l10n.connectGithub;
    }
    if (isAuthenticating) return Get.context!.l10n.connectingEllipsis;
    if (isSyncing) {
      return needsInitialize ? Get.context!.l10n.initializingEllipsis : Get.context!.l10n.syncingEllipsis;
    }
    return needsInitialize ? Get.context!.l10n.initializeAction : Get.context!.l10n.syncNow;
  }

  Color _statusColor(
    ColorScheme colors, {
    required bool isLogged,
    required bool isSyncing,
    required bool? hasCloudGist,
    required bool? lastSyncSuccessful,
  }) {
    if (!isLogged) return colors.outline;
    if (isSyncing) return colors.primary;
    if (hasCloudGist == false) return const Color(0xFFF59E0B);
    if (lastSyncSuccessful == false) return const Color(0xFFEF5350);
    return const Color(0xFF238636);
  }

  String _statusText({
    required bool isLogged,
    required bool isSyncing,
    required bool? hasCloudGist,
    required DateTime? lastSync,
    required bool? lastSyncSuccessful,
    required int? lastSyncDurationMs,
    required String? lastSyncError,
  }) {
    if (!isLogged) return Get.context!.l10n.statusNotConnected;
    if (hasCloudGist == null) {
      if (isSyncing) return Get.context!.l10n.statusCheckingCloudGist;
      return Get.context!.l10n.statusConnectedCheckingGist;
    }
    if (hasCloudGist == false) {
      if (isSyncing) return Get.context!.l10n.statusInitializingCloudGist;
      return Get.context!.l10n.statusConnectedGistNotInitialized;
    }
    if (isSyncing) return Get.context!.l10n.statusSyncInProgress;
    if (lastSync == null) return Get.context!.l10n.statusConnected2;
    final base = _formatLastSync(lastSync, durationMs: lastSyncDurationMs);
    if (lastSyncSuccessful == false) {
      if (lastSyncError != null && lastSyncError.isNotEmpty) {
        return Get.context!.l10n.statusLastSyncFailedDetail(base);
      }
      return Get.context!.l10n.statusLastSyncFailed;
    }
    return Get.context!.l10n.statusConnectedDetail(base);
  }

  String _formatLastSync(DateTime lastSync, {int? durationMs}) {
    final diff = DateTime.now().difference(lastSync);
    final durationPart =
        durationMs != null ? ' in ${_formatDuration(durationMs)}' : '';
    if (diff.inSeconds < 60) return Get.context!.l10n.syncedJustNow(durationPart);
    if (diff.inMinutes < 60) {
      return Get.context!.l10n.syncedMinutesAgo(diff.inMinutes, durationPart);
    }
    if (diff.inHours < 24) {
      return Get.context!.l10n.syncedHoursAgo(diff.inHours, durationPart);
    }
    if (diff.inDays < 7) {
      return Get.context!.l10n.syncedDaysAgo(diff.inDays, durationPart);
    }
    return Get.context!.l10n.syncedOnDate(lastSync.month, lastSync.day, durationPart);
  }

  String _formatDuration(int ms) {
    if (ms < 1000) return '${ms}ms';
    final seconds = ms / 1000;
    if (seconds < 60) {
      final decimals = seconds < 10 ? 2 : 1;
      return '${seconds.toStringAsFixed(decimals)}s';
    }
    final minutes = seconds / 60;
    if (minutes < 60) {
      return '${minutes.toStringAsFixed(1)}m';
    }
    final hours = minutes / 60;
    return '${hours.toStringAsFixed(1)}h';
  }

  Widget _buildIcon({
    required bool isLogged,
    required bool isSyncing,
    required bool isAuthenticating,
    required Color statusColor,
    required ColorScheme colors,
  }) {
    if (isSyncing || isAuthenticating) {
      return SizedBox(
        width: 44,
        height: 44,
        child:
            CircularProgressIndicator(strokeWidth: 2.5, color: colors.primary),
      );
    }

    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: statusColor.opaque(isLogged ? 0.15 : 0.1, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.cloud_sync_rounded,
        color: isLogged ? statusColor : colors.onSurfaceVariant,
      ),
    );
  }

  void _showManageSheet(BuildContext context, GistSyncController ctrl) {
    unawaited(ctrl.refreshGithubProfile());
    final ctx = context;
    AnymeXSheet.custom(
        Obx(
          () => Padding(
            padding: const EdgeInsets.fromLTRB(
              10,
              10,
              10,
              0
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ctx.colors.outlineVariant.opaque(0.5, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  AnymeXText(Get.context!.l10n.manageGithubGistSync,
                    variant: TextVariant.bold,
                    size: 18,
                  ),
                  const SizedBox(height: 12),
                  Builder(builder: (context) {
                    final isLogged = ctrl.isLoggedIn.value;
                    final username = ctrl.githubUsername.value ?? 'GitHub User';
                    final displayName = ctrl.githubDisplayName.value;
                    final avatarUrl = ctrl.githubAvatarUrl.value;
                    final hasCloudGist = ctrl.hasCloudGist.value;
                    final isSyncing = ctrl.isSyncing.value;
                    final lastSync = ctrl.lastSyncTime.value;
                    final lastSyncSuccessful = ctrl.lastSyncSuccessful.value;
                    final lastSyncDurationMs = ctrl.lastSyncDurationMs.value;
                    final lastSyncError = ctrl.lastSyncError.value;
                    final statusColor = _statusColor(
                      ctx.colors,
                      isLogged: isLogged,
                      isSyncing: isSyncing,
                      hasCloudGist: hasCloudGist,
                      lastSyncSuccessful: lastSyncSuccessful,
                    );
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            ctx.colors.surfaceContainerHigh.opaque(0.55, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: statusColor.opaque(0.35, iReallyMeanIt: true),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _GithubProfileAvatar(
                                avatarUrl: avatarUrl,
                                fallbackColor: ctx.colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    AnymeXText(displayName ?? username,
                                      variant: TextVariant.semiBold,
                                      size: 14,
                                    ),
                                    if (displayName != null &&
                                        username.isNotEmpty &&
                                        username != 'GitHub User')
                                      AnymeXText('@$username',
                                        size: 11,
                                        color: ctx.colors.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ),
                              _StatusPill(
                                label: _statusBadgeLabel(
                                  isLogged: isLogged,
                                  isAuthenticating: ctrl.isAuthenticating.value,
                                  isSyncing: isSyncing,
                                  hasCloudGist: hasCloudGist,
                                  lastSyncSuccessful: lastSyncSuccessful,
                                ),
                                color: statusColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          AnymeXText(_statusText(
                              isLogged: isLogged,
                              isSyncing: isSyncing,
                              hasCloudGist: hasCloudGist,
                              lastSync: lastSync,
                              lastSyncSuccessful: lastSyncSuccessful,
                              lastSyncDurationMs: lastSyncDurationMs,
                              lastSyncError: lastSyncError,
                            ),
                            size: 12,
                            color: ctx.colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: ctrl.isSyncing.value
                          ? null
                          : () {
                              unawaited(ctrl.manualSyncNow());
                            },
                      icon: ctrl.isSyncing.value
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ctx.colors.onPrimary,
                              ),
                            )
                          : Icon(
                              ctrl.hasCloudGist.value == false
                                  ? Icons.cloud_upload_rounded
                                  : Icons.sync_rounded,
                            ),
                      label: AnymeXText(
                        _primaryActionLabel(
                          isLogged: ctrl.isLoggedIn.value,
                          isAuthenticating: ctrl.isAuthenticating.value,
                          isSyncing: ctrl.isSyncing.value,
                          needsInitialize: ctrl.hasCloudGist.value == false,
                        ),
                      ),
                    ),
                  ),
                  AnymeXSectionBuilder(
                    title: context.l10n.cloudTools,
                    margin: const EdgeInsets.only(top: 16),
                    children: [
                      AnymeXTile(
                        icon: Icons.open_in_new_rounded,
                        title: context.l10n.viewCloudGist,
                        subtitle: context.l10n.openYourAnymexSyncGistOn,
                        enabled: !ctrl.isSyncing.value &&
                            ctrl.hasCloudGist.value != false,
                        onTap: () => _openGistInBrowser(ctx, ctrl),
                      ),
                      AnymeXTile(
                        icon: Icons.download_rounded,
                        title: context.l10n.exportGistJson,
                        subtitle: context.l10n.saveYourCurrentCloudProgressTo,
                        enabled: !ctrl.isSyncing.value &&
                            ctrl.hasCloudGist.value != false,
                        onTap: () => _exportGistJson(ctx, ctrl),
                      ),
                      AnymeXTile(
                        icon: Icons.upload_file_rounded,
                        title: context.l10n.importGistJson,
                        subtitle:
                            context.l10n.mergeUploadedEntriesOrReplaceCloud,
                        enabled: !ctrl.isSyncing.value,
                        onTap: () => _importGistJson(ctx, ctrl),
                      ),
                      AnymeXTile(
                        icon: Icons.delete_forever_rounded,
                        title: context.l10n.deleteCloudGist,
                        subtitle: context.l10n.permanentlyRemoveAnymexSyncData,
                        iconColor: ctx.colors.error,
                        enabled: !ctrl.isSyncing.value &&
                            ctrl.hasCloudGist.value != false,
                        onTap: () {
                          _showDeleteGistDialog(ctx, ctrl);
                        },
                      ),
                    ],
                  ),
                  AnymeXSectionBuilder(
                    title: context.l10n.account,
                    margin: const EdgeInsets.only(top: 16),
                    children: [
                      AnymeXTile(
                        icon: IconlyLight.logout,
                        title: context.l10n.logOut,
                        subtitle: context.l10n.disconnectThisGithubAccountFromAnymex,
                        onTap: () {
                          ctrl.logout();
                          Navigator.pop(ctx);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        context);
  }

  Future<void> _showDeleteGistDialog(
    BuildContext context,
    GistSyncController ctrl,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteGistConfirmDialog(),
    );
    if (confirmed == true) {
      await ctrl.deleteRemoteSyncGist();
    }
  }

  Future<void> _exportGistJson(
    BuildContext context,
    GistSyncController ctrl,
  ) async {
    final raw = await ctrl.fetchRemoteSyncJson();
    if (raw == null) return;

    final formattedJson = const JsonEncoder.withIndent('  ').convert(raw);
    final fileName =
        'anymex_progress_${DateTime.now().millisecondsSinceEpoch}.json';

    try {
      String? outputPath;
      if (Platform.isAndroid || Platform.isIOS) {
        outputPath = await FilePicker.platform.saveFile(
          dialogTitle: context.l10n.exportGithubGistJson,
          fileName: fileName,
          bytes: utf8.encode(formattedJson),
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
      } else {
        outputPath = await FilePicker.platform.saveFile(
          dialogTitle: context.l10n.exportGithubGistJson,
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        if (outputPath != null) {
          await File(outputPath).writeAsString(formattedJson, flush: true);
        }
      }

      if (outputPath == null) return;
      successSnackBar(Get.context!.l10n.exportedGistJson);
    } catch (e) {
      Logger.i('[GistSync] _exportGistJson: $e');
      errorSnackBar(Get.context!.l10n.failedToExportGistJson);
    }
  }

  Future<void> _openGistInBrowser(
    BuildContext context,
    GistSyncController ctrl,
  ) async {
    final url = await ctrl.fetchRemoteSyncGistUrl();
    if (url == null || url.isEmpty) return;

    final uri = Uri.tryParse(url);
    if (uri == null) {
      errorSnackBar(Get.context!.l10n.invalidGistUrl);
      return;
    }

    try {
      if (!await canLaunchUrl(uri)) {
        errorSnackBar(Get.context!.l10n.couldNotOpenGistInBrowser);
        return;
      }
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        errorSnackBar(Get.context!.l10n.couldNotOpenGistInBrowser);
      }
    } catch (e) {
      Logger.i('[GistSync] _openGistInBrowser: $e');
      errorSnackBar(Get.context!.l10n.failedToOpenGistInBrowser);
    }
  }

  Future<void> _importGistJson(
    BuildContext context,
    GistSyncController ctrl,
  ) async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      final bytes = file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) {
        errorSnackBar(Get.context!.l10n.unableToReadSelectedJsonFile);
        return;
      }

      final decoded = json.decode(utf8.decode(bytes));
      if (decoded is! Map) {
        errorSnackBar(Get.context!.l10n.selectedFileMustContainAJson);
        return;
      }

      if (!context.mounted) return;
      final importMode = await _showImportModeDialog(context);
      if (importMode == null) return;

      final imported = decoded.map(
        (key, value) => MapEntry(key.toString(), value),
      );

      final result = await ctrl.importProgressJson(
        imported,
        mergeWithCloud: importMode == _GistImportMode.merge,
      );
      if (result == null) return;

      if (result.merged) {
        successSnackBar(
          Get.context!.l10n.mergedImportedEntries(result.importedEntries, result.cloudEntriesBefore),
        );
      } else {
        successSnackBar(
          Get.context!.l10n.replacedCloudGistWithEntries(result.totalEntries),
        );
      }
    } catch (e) {
      Logger.i('[GistSync] _importGistJson: $e');
      errorSnackBar(Get.context!.l10n.failedToImportGistJson);
    }
  }

  Future<_GistImportMode?> _showImportModeDialog(BuildContext context) {
    final selectedMode = _GistImportMode.merge.obs;
    return showDialog<_GistImportMode>(
      context: context,
      builder: (ctx) => Obx(() => AnymeXDialog(
            title: context.l10n.importGistJson,
            message:
                context.l10n.chooseHowToApplyTheSelected,
            confirmText: Get.context!.l10n.importLabel2,
            onConfirm: () {},
            confirmResultGetter: () => selectedMode.value,
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXTile.radio(
                  selected: selectedMode.value == _GistImportMode.merge,
                  title: context.l10n.mergeWithCloud,
                  subtitle:
                      context.l10n.keepBothUploadedAndCloudEntries,
                  onTap: () => selectedMode.value = _GistImportMode.merge,
                ),
                const SizedBox(height: 8),
                AnymeXTile.radio(
                  selected: selectedMode.value == _GistImportMode.replace,
                  title: context.l10n.replaceCloudGist,
                  subtitle:
                      context.l10n.removeCurrentCloudEntriesAndReplace,
                  onTap: () => selectedMode.value = _GistImportMode.replace,
                ),
              ],
            ),
          )),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.opaque(0.14, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.opaque(0.35, iReallyMeanIt: true)),
      ),
      child: AnymeXText(label,
        size: 10,
        variant: TextVariant.semiBold,
        color: color,
      ),
    );
  }
}

class _GithubProfileAvatar extends StatelessWidget {
  final String? avatarUrl;
  final Color fallbackColor;

  const _GithubProfileAvatar({
    required this.avatarUrl,
    required this.fallbackColor,
  });

  @override
  Widget build(BuildContext context) {
    final hasAvatar = avatarUrl != null && avatarUrl!.isNotEmpty;
    final placeholder = Icon(
      Icons.account_circle_rounded,
      color: fallbackColor,
      size: 24,
    );

    return SizedBox(
      width: 32,
      height: 32,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: hasAvatar
            ? Image.network(
                avatarUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(child: placeholder),
              )
            : Center(child: placeholder),
      ),
    );
  }
}

enum _GistImportMode { replace, merge }

class _DeleteGistConfirmDialog extends StatefulWidget {
  const _DeleteGistConfirmDialog();

  @override
  State<_DeleteGistConfirmDialog> createState() =>
      _DeleteGistConfirmDialogState();
}

class _DeleteGistConfirmDialogState extends State<_DeleteGistConfirmDialog> {
  int _secondsLeft = 10;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _secondsLeft -= 1;
      });
      if (_secondsLeft == 0) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXDialog(
      title: context.l10n.deleteAnymexSyncGist,
      message:
          context.l10n.thisPermanentlyDeletesYourAnymexCloud,
      confirmText: _secondsLeft == 0
          ? Get.context!.l10n.iUnderstandDelete
          : Get.context!.l10n.iUnderstandCountdown(_secondsLeft),
      isConfirmEnabled: _secondsLeft == 0,
      onConfirm: () {},
      confirmResultGetter: () => true,
      cancelResultGetter: () => false,
    );
  }
}
