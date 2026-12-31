import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_linear_indicator.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_spring_transition.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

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
  static const Cubic _springCurve = Cubic(0.34, 1.56, 0.64, 1.0);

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
      successSnackBar(
          Get.context!.l10n.installedSuccessfully(addon.name.toString()));
    } catch (e) {
      errorSnackBar(Get.context!.l10n
          .failedToInstall(addon.name.toString(), e.toString()));
    }
    if (mounted) setState(() {});
  }

  Future<void> _updateAddon(Addon addon) async {
    try {
      await addon.update();
      successSnackBar(
          Get.context!.l10n.updatedSuccessfully2(addon.name.toString()));
    } catch (e) {
      errorSnackBar(Get.context!.l10n
          .failedToUpdate(addon.name.toString(), e.toString()));
    }
    if (mounted) setState(() {});
  }

  Future<void> _uninstallAddon(Addon addon) async {
    AnymeXDialog(
      title: context.l10n.uninstall2(addon.name.toString()),
      message: context.l10n.areYouSureYouWant4(addon.name),
      confirmText: context.l10n.uninstall,
      cancelText: context.l10n.cancel,
      onConfirm: () async {
        try {
          await addon.uninstall();
          addon.installed.value = false;
          snackBar(Get.context!.l10n.uninstalled(addon.name.toString()));
        } catch (e) {
          errorSnackBar(Get.context!.l10n
              .failedToUninstall(addon.name.toString(), e.toString()));
        }
        if (mounted) setState(() {});
      },
    ).show(context);
  }

  Widget _animateSection(int index, Widget child) {
    return AnymeXSpringTransition(
      duration: const Duration(milliseconds: 360),
      delay: Duration(milliseconds: 30 * index),
      initialOffset: 16,
      initialScale: 0.96,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final addons = _addonManager.addons;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _animateSection(0, _buildInfoBanner(colors)),
        const SizedBox(height: 12),
        for (var i = 0; i < addons.length; i++) ...[
          _animateSection(
            i + 1,
            addons[i] is TorrServerAddon
                ? _buildTorrServerCard(addons[i] as TorrServerAddon, colors)
                : _buildGenericAddonCard(addons[i], colors),
          ),
          const SizedBox(height: 12),
        ],
        _animateSection(addons.length + 1, _buildUpdateCard(colors)),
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
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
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

  Widget _buildInfoBanner(ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          M3EShapeContainer(
            kind: M3EShapeKind.cookie9Sided,
            width: 44,
            height: 44,
            color: colors.primary.opaque(0.18, iReallyMeanIt: true),
            child: Center(
              child: Icon(
                HugeIcons.strokeRoundedPlug01,
                color: colors.primary,
                size: 20,
              ),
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
                  size: 14.5,
                  color: colors.onSurface,
                ),
                const SizedBox(height: 4),
                AnymeXText(
                  context.l10n.addOnsPowerBackgroundServicesSuch,
                  variant: TextVariant.regular,
                  size: 12.5,
                  maxLines: 99,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectivePillPair({
    required String left,
    required String right,
    required ColorScheme colors,
    Color? leftBg,
    Color? leftFg,
    Color? rightBg,
    Color? rightFg,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: leftBg ?? colors.primary.opaque(0.18, iReallyMeanIt: true),
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(12),
              right: Radius.circular(4),
            ),
          ),
          child: AnymeXText(
            left,
            size: 11,
            variant: TextVariant.bold,
            color: leftFg ?? colors.primary,
          ),
        ),
        const SizedBox(width: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: rightBg ??
                colors.surfaceContainerHighest.opaque(0.7, iReallyMeanIt: true),
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(4),
              right: Radius.circular(12),
            ),
          ),
          child: AnymeXText(
            right,
            size: 11,
            variant: TextVariant.semiBold,
            color: rightFg ?? colors.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildDeleteButton(Addon addon, ColorScheme colors) {
    return Tooltip(
      message: context.l10n.uninstallName(addon.name),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _uninstallAddon(addon),
          child: M3EShapeContainer(
            kind: M3EShapeKind.cookie9Sided,
            width: 44,
            height: 44,
            color: colors.tertiary,
            child: Center(
              child: Icon(
                Icons.delete_outline_rounded,
                color: colors.onTertiary,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    bool isPressed = false;
    return StatefulBuilder(
      builder: (context, setBtnState) => GestureDetector(
        onTapDown: onTap == null ? null : (_) => setBtnState(() => isPressed = true),
        onTapUp: onTap == null ? null : (_) => setBtnState(() => isPressed = false),
        onTapCancel: onTap == null ? null : () => setBtnState(() => isPressed = false),
        onTap: onTap,
        child: AnimatedScale(
          scale: isPressed ? 0.96 : 1.0,
          duration: Duration(milliseconds: isPressed ? 90 : 340),
          curve: isPressed ? Curves.easeOutCubic : _springCurve,
          child: Container(
            width: double.infinity,
            height: 46,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading)
                  SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  )
                else
                  Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 8),
                Flexible(
                  child: AnymeXText(
                    label,
                    variant: TextVariant.bold,
                    size: 13.5,
                    color: foreground,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTorrServerCard(TorrServerAddon addon, ColorScheme colors) {
    return Obx(() {
      final isInstalled = addon.installed.value;
      final isDownloading = addon.downloading.value;
      final progress = addon.progress.value;
      final hasUpdate = addon.hasUpdate.value;
      final isRunning = addon.isRunning;
      final port = addon.controller?.port;

      final statusLabel = !isInstalled
          ? context.l10n.notInstalled
          : isRunning
              ? '${context.l10n.addonRunning}${port != null ? ' :$port' : ''}'
              : context.l10n.addonStopped;

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color:
              colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.16, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.cloud_download_rounded,
                    size: 22,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        addon.name,
                        variant: TextVariant.bold,
                        size: 15.5,
                        color: colors.onSurface,
                      ),
                      const SizedBox(height: 5),
                      _buildConnectivePillPair(
                        left: addon.version,
                        right: statusLabel,
                        colors: colors,
                        rightBg: isInstalled && isRunning
                            ? Colors.green.withValues(alpha: 0.2)
                            : null,
                        rightFg: isInstalled && isRunning
                            ? Colors.greenAccent.shade200
                            : null,
                      ),
                    ],
                  ),
                ),
                if (isInstalled && !isDownloading) ...[
                  const SizedBox(width: 8),
                  _buildDeleteButton(addon, colors),
                ],
              ],
            ),
            if (isDownloading) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AnymeXText(
                    context.l10n.downloadingPackage,
                    size: 12.5,
                    variant: TextVariant.semiBold,
                    color: colors.onSurface,
                  ),
                  AnymeXText(
                    progress > 0
                        ? '${(progress * 100).toStringAsFixed(0)}%'
                        : context.l10n.preparingEllipsis,
                    size: 12.5,
                    variant: TextVariant.bold,
                    color: colors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AnymeXLinearIndicator(
                value: progress > 0 ? progress : null,
                minHeight: 4,
                color: colors.primary,
                backgroundColor: colors.surfaceContainerHighest
                    .opaque(0.6, iReallyMeanIt: true),
                waveAmplitude: 2.5,
                wavelength: 28,
              ),
            ],
            if (!isDownloading && !isInstalled) ...[
              const SizedBox(height: 14),
              _buildActionButton(
                label: context.l10n.install(addon.name),
                icon: Icons.download_rounded,
                background: colors.primary,
                foreground: colors.onPrimary,
                onTap: () => _installAddon(addon),
              ),
            ],
            if (isInstalled && !isDownloading && hasUpdate) ...[
              const SizedBox(height: 14),
              _buildActionButton(
                label: context.l10n.updateToLatestVersion,
                icon: Icons.system_update_alt_rounded,
                background: colors.primary,
                foreground: colors.onPrimary,
                onTap: () => _updateAddon(addon),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildGenericAddonCard(Addon addon, ColorScheme colors) {
    return Obx(() {
      final isInstalled = addon.installed.value;
      final isDownloading = addon.downloading.value;

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color:
              colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.16, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(addon.icon, size: 22, color: colors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        addon.name,
                        variant: TextVariant.bold,
                        size: 15.5,
                        color: colors.onSurface,
                      ),
                      const SizedBox(height: 5),
                      _buildConnectivePillPair(
                        left: context.l10n.addOns,
                        right: isInstalled
                            ? context.l10n.extensionsInstalled
                            : context.l10n.notInstalled,
                        colors: colors,
                      ),
                    ],
                  ),
                ),
                if (isInstalled && !isDownloading) ...[
                  const SizedBox(width: 8),
                  _buildDeleteButton(addon, colors),
                ],
              ],
            ),
            if (!isDownloading && !isInstalled) ...[
              const SizedBox(height: 14),
              _buildActionButton(
                label: context.l10n.install(addon.name),
                icon: Icons.download_rounded,
                background: colors.primary,
                foreground: colors.onPrimary,
                onTap: () => _installAddon(addon),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildUpdateCard(ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXText(
            context.l10n.checkForAddOnUpdates,
            variant: TextVariant.bold,
            size: 14.5,
            color: colors.onSurface,
          ),
          const SizedBox(height: 3),
          AnymeXText(
            context.l10n.queryRemoteRepositoryForAddOn,
            variant: TextVariant.regular,
            size: 12,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          _buildActionButton(
            label: context.l10n.checkForAddOnUpdates,
            icon: Icons.refresh_rounded,
            background: colors.primary.opaque(0.16, iReallyMeanIt: true),
            foreground: colors.primary,
            isLoading: _isCheckingUpdates,
            onTap: _isCheckingUpdates ? null : _checkUpdates,
          ),
        ],
      ),
    );
  }
}
