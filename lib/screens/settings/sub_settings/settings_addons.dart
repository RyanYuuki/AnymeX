import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

class SettingsAddons extends StatefulWidget {
  final bool embedded;

  const SettingsAddons({super.key, this.embedded = false});

  static void push(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsAddons()),
      );

  @override
  State<SettingsAddons> createState() => _SettingsAddonsState();
}

class _SettingsAddonsState extends State<SettingsAddons> {
  late final AddonManager _addonManager;
  bool _isCheckingUpdates = false;

  @override
  void initState() {
    super.initState();
    _addonManager = Get.isRegistered<AddonManager>()
        ? Get.find<AddonManager>()
        : Get.put(AddonManager());
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    for (final addon in _addonManager.addons) {
      try {
        final installed = await addon.isInstalled();
        addon.installed.value = installed;
        if (installed) {
          await addon.checkForUpdate();
        }
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _checkUpdates() async {
    setState(() => _isCheckingUpdates = true);
    try {
      await _addonManager.checkForUpdates();
      snackBar(Get.context!.l10n.updateCheckComplete);
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToCheckForUpdates2(e.toString()));
    } finally {
      if (mounted) setState(() => _isCheckingUpdates = false);
    }
  }

  Future<void> _installAddon(Addon addon) async {
    try {
      await addon.install();
      successSnackBar(Get.context!.l10n.installedSuccessfully(addon.name.toString()));
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToInstall(addon.name.toString(), e.toString()));
      print(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _updateAddon(Addon addon) async {
    try {
      await addon.update();
      successSnackBar(Get.context!.l10n.updatedSuccessfully2(addon.name.toString()));
    } catch (e) {
      errorSnackBar(Get.context!.l10n.failedToUpdate(addon.name.toString(), e.toString()));
      print(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _uninstallAddon(Addon addon) async {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AnymeXDialog(
        title: context.l10n.uninstall2(addon.name.toString()),
        message:
            context.l10n.areYouSureYouWant4(addon.name),
        confirmText: context.l10n.uninstall,
        onConfirm: () async {
          try {
            await addon.uninstall();
            snackBar(Get.context!.l10n.uninstalled(addon.name.toString()));
          } catch (e) {
            errorSnackBar(Get.context!.l10n.failedToUninstall(addon.name.toString(), e.toString()));
            print(e);
          }
          if (mounted) setState(() {});
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInfoBanner(theme),
        const SizedBox(height: 20),
        AnymeXSectionBuilder(
          title: context.l10n.availableAddOns,
          children: _addonManager.addons.map((addon) {
            if (addon is TorrServerAddon) {
              return _buildTorrServerTile(context, addon, theme);
            }
            return _buildGenericAddonTile(context, addon, theme);
          }).toList(),
        ),
        const SizedBox(height: 20),
        _buildQuickActions(theme),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.addOns,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx),
            16.0,
            32.0,
          ),
          child: content,
        ),
      ),
    );
  }

  Widget _buildInfoBanner(ColorScheme theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surfaceContainer.opaque(0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.outlineVariant.opaque(0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: theme.primary.opaque(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              HugeIcons.strokeRoundedPlug01,
              color: theme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  context.l10n.addOnExtensions,
                  variant: TextVariant.bold,
                  size: 15,
                  color: theme.onSurface,
                ),
                const SizedBox(height: 4),
                AnymeXText(
                  context.l10n.addOnsPowerBackgroundServicesSuch,
                  variant: TextVariant.regular,
                  size: 13,
                  maxLines: 99,
                  color: theme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTorrServerTile(
    BuildContext context,
    TorrServerAddon addon,
    ColorScheme theme,
  ) {
    return Obx(() {
      final isInstalled = addon.installed.value;
      final isDownloading = addon.downloading.value;
      final progress = addon.progress.value;
      final hasUpdate = addon.hasUpdate.value;
      final isRunning = addon.isRunning;
      final port = addon.controller?.port;

      return AnymeXTile(
        icon: Icons.cloud_download_rounded,
        title: addon.name,
        showChevron: false,
        subtitleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                _buildBadge(
                  label: addon.version,
                  color: theme.primary.opaque(0.12),
                  textColor: theme.primary,
                ),
                const SizedBox(width: 8),
                _buildStatusDot(
                  isActive: isInstalled,
                  activeColor: theme.primary,
                  inactiveColor: theme.onSurfaceVariant.opaque(0.4),
                ),
                const SizedBox(width: 6),
                AnymeXText(
                  isInstalled ? context.l10n.extensionsInstalled : context.l10n.notInstalled,
                  variant: TextVariant.semiBold,
                  size: 12,
                  color: isInstalled ? theme.onSurface : theme.onSurfaceVariant,
                ),
                if (isInstalled) ...[
                  const SizedBox(width: 10),
                  _buildStatusDot(
                    isActive: isRunning,
                    activeColor: Colors.green,
                    inactiveColor: theme.onSurfaceVariant.opaque(0.4),
                  ),
                  const SizedBox(width: 6),
                  AnymeXText(
                    isRunning
                        ? '${context.l10n.addonRunning}${port != null ? ' (:$port)' : ''}'
                        : context.l10n.addonStopped,
                    variant: TextVariant.semiBold,
                    size: 12,
                    color: isRunning ? Colors.green : theme.onSurfaceVariant,
                  ),
                ],
              ],
            ),
          ],
        ),
        customContent: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isDownloading) ...[
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: theme.surfaceContainerHighest.opaque(0.3),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.outlineVariant.opaque(0.2),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    theme.primary),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AnymeXText(
                              context.l10n.downloadingPackage,
                              size: 12.5,
                              variant: TextVariant.semiBold,
                              color: theme.onSurface,
                            ),
                          ],
                        ),
                        AnymeXText(
                          progress > 0
                              ? '${(progress * 100).toStringAsFixed(0)}%'
                              : context.l10n.preparingEllipsis,
                          size: 12.5,
                          variant: TextVariant.bold,
                          color: theme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress > 0 ? progress : null,
                        backgroundColor:
                            theme.surfaceContainerHighest.opaque(0.5),
                        valueColor:
                            AlwaysStoppedAnimation<Color>(theme.primary),
                        minHeight: 6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!isDownloading && !isInstalled) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _installAddon(addon),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.primary,
                    foregroundColor: theme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.download_rounded,
                          color: theme.onPrimary, size: 20),
                      const SizedBox(width: 8),
                      AnymeXText(
                        context.l10n.install(addon.name),
                        variant: TextVariant.bold,
                        color: theme.onPrimary,
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (isInstalled && !isDownloading && hasUpdate) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _updateAddon(addon),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.tertiary,
                    foregroundColor: theme.onTertiary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.system_update_alt_rounded,
                        size: 20,
                        color: theme.onTertiary,
                      ),
                      const SizedBox(width: 8),
                      AnymeXText(
                        context.l10n.updateToLatestVersion,
                        variant: TextVariant.bold,
                        size: 15,
                        color: theme.onTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildGenericAddonTile(
    BuildContext context,
    Addon addon,
    ColorScheme theme,
  ) {
    return Obx(() {
      final isInstalled = addon.installed.value;
      final isDownloading = addon.downloading.value;

      return AnymeXTile(
        icon: addon.icon,
        title: addon.name,
        showChevron: false,
        subtitleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                _buildStatusDot(
                  isActive: isInstalled,
                  activeColor: theme.primary,
                  inactiveColor: theme.onSurfaceVariant.opaque(0.4),
                ),
                const SizedBox(width: 6),
                AnymeXText(
                  isInstalled ? context.l10n.extensionsInstalled : context.l10n.notInstalled,
                  variant: TextVariant.semiBold,
                  size: 12,
                  color: isInstalled ? theme.onSurface : theme.onSurfaceVariant,
                ),
              ],
            ),
          ],
        ),
        customContent: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isDownloading && !isInstalled) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _installAddon(addon),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.primary,
                    foregroundColor: theme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.download_rounded,
                          color: theme.onPrimary, size: 20),
                      const SizedBox(width: 8),
                      AnymeXText(
                        context.l10n.install(addon.name),
                        variant: TextVariant.bold,
                        color: theme.onPrimary,
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (isInstalled && !isDownloading) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _uninstallAddon(addon),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: theme.error.opaque(0.4)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          color: theme.error, size: 20),
                      const SizedBox(width: 8),
                      AnymeXText(
                        context.l10n.uninstallName(addon.name),
                        variant: TextVariant.bold,
                        color: theme.error,
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildBadge({
    required String label,
    required Color color,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: AnymeXText(
        label,
        size: 11,
        variant: TextVariant.bold,
        color: textColor,
      ),
    );
  }

  Widget _buildStatusDot({
    required bool isActive,
    required Color activeColor,
    required Color inactiveColor,
  }) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isActive ? activeColor : inactiveColor,
      ),
    );
  }

  Widget _buildQuickActions(ColorScheme theme) {
    return AnymeXSectionBuilder(
      title: context.l10n.management,
      children: [
        AnymeXTile(
          icon: Icons.refresh_rounded,
          title: context.l10n.checkForAddOnUpdates,
          subtitle: context.l10n.queryRemoteRepositoryForAddOn,
          trailing: _isCheckingUpdates
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.primary,
                  ),
                )
              : null,
          onTap: _isCheckingUpdates ? null : _checkUpdates,
        ),
      ],
    );
  }
}
