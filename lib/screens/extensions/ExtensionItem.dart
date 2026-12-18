// ignore_for_file: invalid_use_of_protected_member

import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/extensions/extension_health_controller.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/models/extension_health.dart';
import 'package:anymex/screens/extensions/ExtensionList.dart';
import 'package:anymex/screens/extensions/ExtensionSettings/ExtensionSettings.dart';
import 'package:anymex/screens/extensions/widgets/plugin_manager.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/Services/CloudStream/CloudStreamSourceMethods.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class ExtensionListTileWidget extends StatefulWidget {
  final Source source;
  final ItemType mediaType;
  final VoidCallback? onUpdate;
  final String? resolvedRepoUrl;
  final bool isFirst;
  final bool isLast;
  final BorderRadius? borderRadius;

  const ExtensionListTileWidget({
    super.key,
    required this.source,
    required this.mediaType,
    this.onUpdate,
    this.resolvedRepoUrl,
    this.isFirst = true,
    this.isLast = true,
    this.borderRadius,
  });

  @override
  State<ExtensionListTileWidget> createState() =>
      _ExtensionListTileWidgetState();
}

class _ExtensionListTileWidgetState extends State<ExtensionListTileWidget> {
  bool _isLoading = false;

  String get _sourceName => widget.source.name?.trim().isNotEmpty == true
      ? widget.source.name!.trim()
      : (widget.source.id ?? 'extension');

  /// Resolves the manager that owns this extension. The manager only exists
  /// once its runtime is available (e.g. Aniyomi/CloudStream need the runtime
  /// host APK), so a missing manager used to make installs fail silently.
  Future<bool> _ensureManagerAvailable() async {
    try {
      getSourceManager(widget.source);
      return true;
    } catch (e, stackTrace) {
      Logger.e(
        'No extension manager available for $_sourceName',
        error: e,
        stackTrace: stackTrace,
      );
      if (!mounted) return false;

      final l10n = context.l10n;
      final runtimeLoaded = await AnymeXRuntimeBridge.isLoaded();
      if (!mounted) return false;

      if (runtimeLoaded) {
        errorSnackBar(l10n.failedToInstall(_sourceName, e.toString()));
        return false;
      }

      final managerName = widget.source.managerId?.trim().isNotEmpty == true
          ? widget.source.managerId!.trim()
          : _sourceName;
      errorSnackBar(l10n.toUseRepositoriesAndExtensions(managerName));
      await PluginManager().ensurePluginLoaded(context);
      return false;
    }
  }

  Future<void> _handleInstall() async {
    if (_isLoading) return;
    if (!await _ensureManagerAvailable()) return;
    _setLoading(true);
    var installed = false;
    try {
      await widget.source.install();
      installed = true;
    } catch (e, stackTrace) {
      Logger.e(
        'Failed to install $_sourceName',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        errorSnackBar(context.l10n.failedToInstall(_sourceName, e.toString()));
      }
    } finally {
      _setLoading(false);
    }

    if (!installed) return;
    await _refreshAfterChange();
  }

  Future<void> _handleUpdate() async {
    if (_isLoading) return;
    if (!await _ensureManagerAvailable()) return;
    _setLoading(true);
    var updated = false;
    try {
      final manager = getSourceManager(widget.source);
      await manager.updateSource(widget.source);
      updated = true;
    } catch (e, stackTrace) {
      Logger.e(
        'Failed to update $_sourceName',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        errorSnackBar(context.l10n.failedToInstall(_sourceName, e.toString()));
      }
    } finally {
      _setLoading(false);
    }

    if (!updated) return;
    await _refreshAfterChange();
  }

  Future<void> _handleUninstall() async {
    if (!await _ensureManagerAvailable()) return;
    _setLoading(true);
    var uninstalled = false;
    try {
      Logger.i("Uninstalling => ${widget.source.id}");
      await widget.source.uninstall();
      uninstalled = true;
    } catch (e, stackTrace) {
      Logger.e(
        'Failed to uninstall $_sourceName',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        errorSnackBar(
            context.l10n.failedToUninstall(_sourceName, e.toString()));
      }
    } finally {
      _setLoading(false);
    }

    if (!uninstalled) return;
    await _refreshAfterChange();
  }

  /// A refresh failure must not be reported as a failed install/uninstall:
  /// the extension change already succeeded, and the list can be refreshed
  /// later without asking the user to install again.
  Future<void> _refreshAfterChange() async {
    try {
      await sourceController.refreshSourceState(widget.source);
      widget.onUpdate?.call();
      if (mounted) {
        successSnackBar(context.l10n.installedSuccessfully(_sourceName));
      }
    } catch (e, stackTrace) {
      Logger.e(
        'Extension changed but refreshing $_sourceName failed',
        error: e,
        stackTrace: stackTrace,
      );
      widget.onUpdate?.call();
    }
  }

  void _setLoading(bool value) {
    if (mounted) setState(() => _isLoading = value);
  }

  Future<void> _handleOpenSettings() async {
    final source = widget.source;
    if (source is CloudStreamSource && source.hasSettings) {
      await CloudStreamSourceMethods(source).openNativeSettings();
    } else {
      navigate(() => SourcePreferenceScreen(source: source));
    }
  }

  bool get _isInstalled {
    final list = switch (widget.mediaType) {
      ItemType.manga => sourceController.installedMangaExtensions,
      ItemType.anime => sourceController.installedExtensions,
      ItemType.novel => sourceController.installedNovelExtensions,
    };
    return list.any((e) => e.id == widget.source.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final updateAvailable = sourceController.extensionHasUpdate(widget.source);

    Widget buildMainIcon() {
      final iconUrl = widget.source.iconUrl ?? '';
      if (iconUrl.isEmpty) {
        return Container(
          height: 50,
          width: 50,
          alignment: Alignment.center,
          child: Icon(Icons.extension_rounded, color: theme.primary, size: 24),
        );
      }

      return AnymeXImage(
        imageUrl: iconUrl,
        fit: BoxFit.cover,
        width: 50,
        height: 50,
        radius: 0,
      );
    }

    Widget buildManagerBadge() {
      final badgeUrl = widget.source.managerIcon;

      return Container(
        height: 19,
        width: 19,
        decoration: BoxDecoration(
          color: theme.surface,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        padding: const EdgeInsets.all(3),
        child: ClipOval(
          child: AnymeXImage(
            imageUrl: badgeUrl,
            height: 13,
            width: 13,
            radius: 0,
          ),
        ),
      );
    }

    final version =
        (widget.source.version ?? 'Unknown').toLowerCase().startsWith('v')
            ? (widget.source.version ?? 'Unknown')
            : 'v${widget.source.version ?? 'Unknown'}';

    return Obx(() {
      final isInstalled = _isInstalled;
      final showRepoBadge = Get.isRegistered<Settings>() &&
          Get.find<Settings>().showExtensionRepoBadge.value;
      final health = Get.isRegistered<ExtensionHealthController>()
          ? Get.find<ExtensionHealthController>()
          : null;
      final warningRecord = health?.recordFor(widget.source);
      final showWarning =
          (health?.enabled ?? false) && warningRecord != null;
      final repoUrl = (widget.source.repo?.trim().isNotEmpty ?? false)
          ? widget.source.repo!.trim()
          : (widget.resolvedRepoUrl ?? '');
      final repoCreator = (showRepoBadge && repoUrl.isNotEmpty)
          ? formatExtensionRepoCreator(repoUrl)
          : '';

      final tileRadius = widget.borderRadius ??
          BorderRadius.vertical(
            top: Radius.circular(widget.isFirst ? 18 : 4),
            bottom: Radius.circular(widget.isLast ? 18 : 4),
          );

      return Container(
        margin: EdgeInsets.fromLTRB(2, 0, 2, widget.isLast ? 4 : 2),
        decoration: BoxDecoration(
          color: theme.surfaceContainerHighest.withOpacity(0.35),
          borderRadius: tileRadius,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              height: 50,
              width: 50,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.10),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        color: theme.surfaceContainerHighest.withOpacity(0.55),
                        child: buildMainIcon(),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -3,
                    right: -3,
                    child: buildManagerBadge(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: AnymeXText(
                          widget.source.name!,
                          style: TextStyle(
                            color: theme.onSurface,
                            fontFamily: 'Linotte',
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (showWarning) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: _buildWarningBadge(
                              warningRecord, health!, theme),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 2,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: theme.secondary,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(8),
                                right: Radius.circular(5),
                              ),
                            ),
                            child: AnymeXText(
                              completeLanguageName(
                                      widget.source.lang?.toLowerCase() ?? '')
                                  .toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'Linotte',
                                fontSize: 10.0,
                                color: theme.secondary.computeLuminance() > 0.5
                                    ? Colors.black
                                    : Colors.white,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: theme.tertiary,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(5),
                                right: Radius.circular(8),
                              ),
                            ),
                            child: AnymeXText(
                              version.toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'Linotte',
                                fontSize: 10.0,
                                color: theme.tertiary.computeLuminance() > 0.5
                                    ? Colors.black
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (repoCreator.isNotEmpty)
                        Tooltip(
                          message: repoUrl,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: repoUrl));
                              snackBar(context.l10n.copiedRepoUrl(repoCreator));
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: theme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: AnymeXText(
                                repoCreator,
                                style: TextStyle(
                                  fontFamily: 'Linotte',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10.0,
                                  color: theme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (widget.source.isNsfw == true)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: theme.error,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: AnymeXText(
                            '18+',
                            style: TextStyle(
                              fontFamily: 'Linotte',
                              fontWeight: FontWeight.w600,
                              fontSize: 10.0,
                              color: theme.error.computeLuminance() > 0.5
                                  ? Colors.black
                                  : Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            (_isLoading ||
                    sourceController.updatingSourceIds
                        .contains(widget.source.id?.toString()))
                ? const SizedBox(
                    height: 40,
                    width: 40,
                    child: Center(
                      child: AnymeXProgressIndicator(strokeWidth: 2.0),
                    ),
                  )
                : _buildTrailing(isInstalled, updateAvailable, theme),
          ],
        ),
      );
    });
  }

  Widget _buildWarningBadge(
    ExtensionHealthRecord record,
    ExtensionHealthController health,
    ColorScheme theme,
  ) {
    final reason = record.reason?.trim() ?? '';
    final label = record.manual
        ? 'Marked as broken'
        : (reason.isNotEmpty ? reason : 'Extension failed');

    return Tooltip(
      message: record.manual
          ? 'Long press to clear this warning'
          : 'Long press to keep this warning',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => health.toggleManual(widget.source),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.error.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_rounded, size: 13, color: theme.error),
              const SizedBox(width: 4),
              Flexible(
                child: AnymeXText(
                  label,
                  style: TextStyle(
                    fontFamily: 'Linotte',
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    color: theme.error,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrailing(
      bool isInstalled, bool updateAvailable, ColorScheme theme) {
    if (!isInstalled) {
      return _actionButton(
        icon: Icons.download_rounded,
        color: theme.primary,
        tooltip: context.l10n.download,
        onTap: _handleInstall,
        borderRadius: BorderRadius.circular(30),
      );
    }

    if (updateAvailable) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _actionButton(
            icon: Icons.refresh_rounded,
            color: theme.tertiary,
            tooltip: context.l10n.update,
            onTap: _handleUpdate,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(20),
              right: Radius.circular(8),
            ),
          ),
          const SizedBox(width: 2),
          _actionButton(
            icon: Iconsax.trash,
            color: theme.error,
            tooltip: context.l10n.delete,
            iconSize: 17,
            onTap: () => _onActionTap(false),
            borderRadius: BorderRadius.circular(5),
          ),
          const SizedBox(width: 2),
          _actionButton(
            icon: Iconsax.setting,
            color: theme.secondary,
            tooltip: context.l10n.settings,
            iconSize: 17,
            onTap: _handleOpenSettings,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(8),
              right: Radius.circular(20),
            ),
          ),
        ],
      );
    }

    final hasSettings =
        (widget.source is CloudStreamSource && Platform.isAndroid) ||
            widget.source is CloudStreamSource == false;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _actionButton(
          icon: Iconsax.trash,
          color: theme.error,
          tooltip: context.l10n.delete,
          iconSize: 17,
          onTap: () => _onActionTap(false),
          borderRadius: BorderRadius.horizontal(
            left: const Radius.circular(16),
            right: Radius.circular(hasSettings ? 5 : 16),
          ),
        ),
        if (hasSettings) ...[
          const SizedBox(width: 2),
          _actionButton(
            icon: Iconsax.setting,
            color: theme.secondary,
            tooltip: context.l10n.settings,
            iconSize: 17,
            onTap: _handleOpenSettings,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(5),
              right: Radius.circular(16),
            ),
          ),
        ],
      ],
    );
  }

  void _onActionTap(bool updateAvailable) {
    if (_isLoading) return;

    if (updateAvailable) {
      _handleUpdate();
    } else {
      AnymeXDialog(
        title: context.l10n.deleteExtension,
        message: context.l10n.areYouSureYouWantToDeleteThis,
        onConfirm: _handleUninstall,
        confirmText: context.l10n.delete,
        cancelText: context.l10n.cancel,
      ).show(context);
    }
  }
}

Widget _actionButton({
  required IconData icon,
  required Color color,
  required String tooltip,
  required VoidCallback onTap,
  double iconSize = 19,
  required BorderRadius borderRadius,
}) {
  return Tooltip(
    message: tooltip,
    child: Material(
      color: color.withValues(alpha: 0.7),
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: SizedBox(
          height: 38,
          width: 38,
          child: Icon(icon, size: iconSize, color: Colors.black),
        ),
      ),
    ),
  );
}
