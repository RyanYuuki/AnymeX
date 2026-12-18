import 'dart:io';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/crash_detector.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/widgets/common/custom_tiles.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/ExtensionManager.dart';
import 'package:anymex_extension_runtime_bridge/Extensions/Extensions.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:anymex_extension_runtime_bridge/AnymeXBridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/screens/settings/sub_settings/settings_addons.dart';
import 'package:anymex/screens/settings/sub_settings/settings_extension_manager.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';

class SettingsExtensions extends StatefulWidget {
  final Function()? onSave;
  const SettingsExtensions({super.key, this.onSave});

  @override
  State<SettingsExtensions> createState() => _SettingsExtensionsState();

  static void push(BuildContext context, {Function()? onSave}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SettingsExtensions(onSave: onSave)),
      );
}

class _SettingsExtensionsState extends State<SettingsExtensions> {
  final em = Get.find<ExtensionManager>();
  final controller = Get.find<SourceController>();

  bool get _isPluginInstalled =>
      AnymeXRuntimeBridge.isPluginInstalled ||
      AnymeXRuntimeBridge.controller.isReady.value;

  ItemType _tab = ItemType.anime;
  int _sectionTab = 0;
  bool _didApplyHighlightTab = false;
  final Map<String, bool> _deleting = {};

  static List<({String label, IconData icon, ItemType type})> get _typeTabs => [
    (label: Get.context!.l10n.anime, icon: Icons.movie_creation_outlined, type: ItemType.anime),
    (label: Get.context!.l10n.manga, icon: Icons.menu_book_outlined, type: ItemType.manga),
    (label: Get.context!.l10n.novel, icon: Icons.auto_stories_outlined, type: ItemType.novel),
  ];

  List<Map<String, dynamic>> get _displayManagers {
    final List<Map<String, dynamic>> list = [];
    final activeManagers = em.managers;

    for (final m in activeManagers) {
      list.add({
        'name': m.name,
        'manager': m,
        'isMock': false,
      });
    }

    final hasAniyomi =
        activeManagers.any((m) => m.name.toLowerCase().contains('aniyomi'));
    final hasCloudStream =
        activeManagers.any((m) => m.name.toLowerCase().contains('cloudstream'));

    if (!hasAniyomi) {
      list.add({
        'name': 'Aniyomi',
        'manager': null,
        'isMock': true,
      });
    }
    if (!hasCloudStream) {
      list.add({
        'name': 'CloudStream',
        'manager': null,
        'isMock': true,
      });
    }

    list.sort((a, b) {
      final managerA = a['manager'] as Extension?;
      final managerB = b['manager'] as Extension?;

      final aRequires = managerA?.requiresPlugin ??
          _isMockPluginRequired(a['name'] as String);
      final bRequires = managerB?.requiresPlugin ??
          _isMockPluginRequired(b['name'] as String);

      if (aRequires != bRequires) {
        return aRequires ? 1 : -1;
      }

      final aName = (a['name'] as String).toLowerCase();
      final bName = (b['name'] as String).toLowerCase();
      if (aName.contains('mangayomi')) return -1;
      if (bName.contains('mangayomi')) return 1;

      return aName.compareTo(bName);
    });

    return list;
  }

  bool _isMockPluginRequired(String name) {
    final lower = name.toLowerCase();
    return lower.contains('aniyomi') || lower.contains('cloudstream');
  }

  bool _managerSupports(Map<String, dynamic> entry, ItemType type) {
    final manager = entry['manager'] as Extension?;
    if (manager != null) {
      return type == ItemType.anime
          ? manager.supportsAnime
          : type == ItemType.manga
              ? manager.supportsManga
              : manager.supportsNovel;
    }
    final name = (entry['name'] as String).toLowerCase();
    if (name.contains('cloudstream')) {
      return type == ItemType.anime;
    }
    if (name.contains('aniyomi')) {
      return type == ItemType.anime || type == ItemType.manga;
    }
    return false;
  }

  IconData _managerIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('cloudstream')) return Icons.cloud_outlined;
    if (lower.contains('aniyomi')) return Icons.play_circle_outline_rounded;
    if (lower.contains('mangayomi')) return Icons.extension_outlined;
    return Icons.widgets_outlined;
  }

  String? _getManagerIconUrl(Map<String, dynamic> entry) {
    final manager = entry['manager'] as Extension?;
    if (manager != null && manager.icon.isNotEmpty) {
      return manager.icon;
    }
    final name = (entry['name'] as String).toLowerCase();
    if (name.contains('aniyomi')) {
      return 'https://aniyomi.org/img/logo-128px.png';
    }
    if (name.contains('cloudstream')) {
      return 'https://static.everythingmoe.com/icons/cloudstream.png';
    }
    if (name.contains('mangayomi')) {
      return 'https://raw.githubusercontent.com/kodjodevf/mangayomi/main/assets/app_icons/icon-red.png';
    }
    return null;
  }

  Widget _buildManagerIcon(String name, String? iconUrl) {
    final colors = context.colors;
    final fallbackIcon = _managerIcon(name);

    final iconContent = (iconUrl != null && iconUrl.isNotEmpty)
        ? ClipRRect(
            borderRadius: BorderRadius.circular(6.multiplyRoundness()),
            child: AnymeXImage(
              imageUrl: iconUrl,
              width: 22,
              height: 22,
              fit: BoxFit.cover,
              radius: 6.multiplyRoundness(),
            ),
          )
        : Icon(fallbackIcon, size: 16, color: colors.primary);

    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withOpacity(0.4),
        borderRadius: BorderRadius.circular(10.multiplyRoundness()),
        border: Border.all(
          color: colors.outlineVariant.withOpacity(0.25),
          width: 0.8,
        ),
      ),
      child: iconContent,
    );
  }

  Future<({int added, int duplicates})> _addRepos(
      ItemType type, List<String> urls, Extension activeManager) async {
    final existingUrls = activeManager
        .getReposRx(type)
        .value
        .map((r) => r.url.trim())
        .toSet();
    final trimmed =
        urls.map((u) => u.trim()).where((u) => u.isNotEmpty).toList();
    final duplicates = trimmed
        .where((u) => existingUrls.any((e) => Extension.isMatchingRepoUrl(e, u)))
        .length;
    final toAdd = trimmed
        .where(
            (u) => !existingUrls.any((e) => Extension.isMatchingRepoUrl(e, u)))
        .toList();

    if (toAdd.isEmpty) {
      return (added: 0, duplicates: duplicates);
    }

    final before = activeManager.getReposRx(type).value.length;
    await em.addRepos(toAdd, type, activeManager.id);
    activeManager.getReposRx(type).refresh();
    widget.onSave?.call();
    if (mounted) setState(() {});
    final after = activeManager.getReposRx(type).value.length;
    return (
      added: (after - before).clamp(0, toAdd.length),
      duplicates: duplicates,
    );
  }

  void _confirmRemoveRepo(Repo repo, ItemType type) {
    AnymeXDialog(
      title: 'Remove Repository',
      message: 'Are you sure you want to remove "${_path(repo.url)}"?',
      confirmText: context.l10n.remove,
      cancelText: context.l10n.cancel,
      onConfirm: () => _removeRepo(repo, type),
    ).show(context);
  }

  Future<void> _removeRepo(Repo repo, ItemType type) async {
    final key = '${repo.url}_${type.name}';
    setState(() => _deleting[key] = true);
    try {
      await em.removeRepo(repo, type);
      widget.onSave?.call();
    } catch (_) {
      snackBar(Get.context!.l10n.failedToRemoveRepo);
    } finally {
      if (mounted) setState(() => _deleting.remove(key));
    }
  }

  void _openAddDialog(Extension targetManager) {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withOpacity(0.5),
      builder: (_) => _AddRepoDialog(
        type: _tab,
        manager: targetManager,
        colors: context.colors,
        onAdd: (urls) async {
          try {
            final result = await _addRepos(_tab, urls, targetManager);
            if (!mounted) return;
            if (result.added > 0) {
              snackBar(context.l10n.reposAddedCount(result.added));
            } else if (result.duplicates > 0) {
              snackBar(result.duplicates == 1
                  ? 'Repository already added.'
                  : 'Repositories already added.');
            } else {
              snackBar('Could not save repository. Check the URL and try again.');
            }
          } catch (e) {
            if (mounted) {
              snackBar('Failed to add repository: $e');
            }
          }
        },
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didApplyHighlightTab) return;
    _didApplyHighlightTab = true;

    final highlight = SettingsHighlightProvider.of(context)?.highlightTitle;
    final nextTab = switch (highlight) {
      'Anime' => ItemType.anime,
      'Manga' => ItemType.manga,
      'Novel' => ItemType.novel,
      _ => null,
    };

    if (nextTab != null && _tab != nextTab) {
      setState(() => _tab = nextTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final hPad = isDesktop ? 24.0 : 16.0;

    return AnymeXScaffold(
      showHeader: false,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnymeXHeader(
              title: context.l10n.extensions,
              action: IconButton(
                onPressed: () =>
                    navigate(() => const SettingsExtensionManager()),
                icon: const Icon(Icons.settings_rounded),
                tooltip: context.l10n.extensionManager,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: AnymeXTabBar(
                selectTabs: [
                  context.l10n.extensions,
                  context.l10n.addOns,
                ],
                icons: const [
                  Icons.extension_rounded,
                  Icons.widgets_rounded,
                ],
                selectedIndex: _sectionTab,
                theme: AnymeXTabBarTheme.expandingCapsule,
                size: AnymeXTabBarSize.s,
                onTabSelected: (idx) => setState(() => _sectionTab = idx),
              ),
            ),
            const SizedBox(height: 14),
            if (_sectionTab == 0) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: _buildTypeBar(),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Obx(() {
                  final settings = Get.find<Settings>();
                  return AnymeXSectionBuilder(
                    children: [
                      AnymeXTile.toggle(
                        icon: Icons.alternate_email_rounded,
                        title: context.l10n.showRepoCreatorBadge,
                        subtitle: context.l10n.showRepoCreatorBadgeDesc,
                        value: settings.showExtensionRepoBadge.value,
                        onChanged: settings.saveShowExtensionRepoBadge,
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.warning_amber_rounded,
                        title: 'Extension warning badges',
                        subtitle:
                            'Show a warning on extensions that failed a test or were marked broken',
                        value: settings.showExtensionWarningBadges.value,
                        onChanged: settings.saveShowExtensionWarningBadges,
                      ),
                      if (settings.showExtensionWarningBadges.value)
                        AnymeXTile(
                          icon: Icons.timer_outlined,
                          title: 'Warning badge expiry',
                          subtitle: settings.extensionWarningExpiryDays.value == 0
                              ? 'Never expires'
                              : 'Hidden after ${settings.extensionWarningExpiryDays.value} days',
                          onTap: () => _showWarningExpiryPicker(settings),
                        ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: 14),
              _buildBody(hPad),
            ] else
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 32),
                child: const SettingsAddons(embedded: true),
              ),
          ],
        ),
      ),
    );
  }

  void _showWarningExpiryPicker(Settings settings) {
    const options = <int>[0, 7, 14, 21, 30, 60, 90];
    int temp = settings.extensionWarningExpiryDays.value;
    if (!options.contains(temp)) temp = 21;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AnymeXDialog(
          title: 'Warning badge expiry',
          onConfirm: () => settings.saveExtensionWarningExpiryDays(temp),
          contentWidget: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.45,
            ),
            child: AnymeXTileBuilder<int>(
              items: options,
              selectedItem: temp,
              getTitle: (days) => days == 0 ? 'Never expire' : '$days days',
              lazy: true,
              onItemPressed: (days) => setDialogState(() => temp = days),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTypeBar() {
    final colors = context.colors;
    final tabs = _typeTabs;
    final currentIndex = tabs.indexWhere((t) => t.type == _tab);

    return AnymeXTabBar(
      selectTabs: tabs.map((t) => t.label).toList(),
      icons: tabs.map((t) => t.icon).toList(),
      selectedIndex: currentIndex,
      activeColor: colors.primary,
      activeTextColor: colors.onPrimary,
      inactiveTextColor: colors.onSurfaceVariant,
      minTabWidth: 100.0,
      onTabSelected: (index) => setState(() => _tab = tabs[index].type),
    );
  }

  Widget _buildBody(double hPad) {
    final allManagers = _displayManagers;
    final supportedManagers =
        allManagers.where((m) => _managerSupports(m, _tab)).toList();

    if (supportedManagers.isEmpty) {
      return _buildEmptyTypeState();
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 40),
      child: Column(
        children: supportedManagers
            .map((entry) => _buildManagerInsetGroup(entry))
            .toList(),
      ),
    );
  }

  Widget _buildEmptyTypeState() {
    final colors = context.colors;
    final tabInfo = _typeTabs.firstWhere((t) => t.type == _tab);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withOpacity(0.4),
                borderRadius: BorderRadius.circular(20.multiplyRoundness()),
                border:
                    Border.all(color: colors.outlineVariant.withOpacity(0.3)),
              ),
              child:
                  Icon(tabInfo.icon, size: 30, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            AnymeXText(
              context.l10n.noManagersAvailable(tabInfo.label),
              variant: TextVariant.bold,
              size: 15,
              color: colors.onSurface,
            ),
            const SizedBox(height: 6),
            AnymeXText(
              context.l10n.noExtensionManagersCurrentlySupport(tabInfo.label.toLowerCase()),
              variant: TextVariant.regular,
              size: 12.5,
              textAlign: TextAlign.center,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManagerInsetGroup(Map<String, dynamic> entry) {
    final colors = context.colors;
    final name = entry['name'] as String;
    final bool isMock = entry['isMock'] as bool;
    final Extension? manager = entry['manager'] as Extension?;
    final iconUrl = _getManagerIconUrl(entry);

    if (isMock) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(
                children: [
                  _buildManagerIcon(name, iconUrl),
                  const SizedBox(width: 8),
                  AnymeXText(
                    name,
                    variant: TextVariant.bold,
                    size: 13.5,
                    color: colors.onSurface,
                  ),
                  const Spacer(),
                  if (!_isPluginInstalled)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withOpacity(0.2),
                        borderRadius:
                            BorderRadius.circular(8.multiplyRoundness()),
                        border:
                            Border.all(color: colors.error.withOpacity(0.25)),
                      ),
                      child: AnymeXText(
                        context.l10n.pluginRequired,
                        variant: TextVariant.bold,
                        size: 10,
                        color: colors.error,
                      ),
                    ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(18.multiplyRoundness()),
                border: Border.all(
                  color: colors.outlineVariant.withOpacity(0.35),
                  width: 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildMockManagerContent(entry, name),
            ),
          ],
        ),
      );
    }

    if (manager == null) {
      return const SizedBox.shrink();
    }

    return Obx(() {
      final repos = manager.getReposRx(_tab).value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(
                children: [
                  _buildManagerIcon(name, iconUrl),
                  const SizedBox(width: 8),
                  AnymeXText(
                    name,
                    variant: TextVariant.bold,
                    size: 13.5,
                    color: colors.onSurface,
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withOpacity(0.4),
                      borderRadius:
                          BorderRadius.circular(8.multiplyRoundness()),
                      border: Border.all(
                          color: colors.outlineVariant.withOpacity(0.25)),
                    ),
                    child: AnymeXText(
                      '${repos.length} installed',
                      variant: TextVariant.semiBold,
                      size: 10,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(18.multiplyRoundness()),
                border: Border.all(
                  color: colors.outlineVariant.withOpacity(0.35),
                  width: 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildRealManagerContent(manager, repos),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildMockManagerContent(Map<String, dynamic> entry, String name) {
    final colors = context.colors;

    if (!_isPluginInstalled) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 18, color: colors.error),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.runtimePluginRequired,
                  variant: TextVariant.bold,
                  size: 13,
                  color: colors.onSurface,
                ),
              ],
            ),
            const SizedBox(height: 6),
            AnymeXText(
              context.l10n.toUseRepositoriesAndExtensions(name),
              variant: TextVariant.regular,
              size: 12,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => navigate(() => const SettingsExtensionManager()),
              icon: const Icon(Icons.download_rounded, size: 16),
              label: AnymeXText(context.l10n.openPluginDownloader,
                variant: TextVariant.bold,
                size: 12,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.multiplyRoundness()),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Obx(() {
      if (Platform.isAndroid && CrashDetector.isBridgeBlocked.value) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: colors.error),
                  const SizedBox(width: 8),
                  AnymeXText(
                    context.l10n.runtimeHostDisabledCrashDetected,
                    variant: TextVariant.bold,
                    size: 13,
                    color: colors.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AnymeXText(
                context.l10n.runtimeHostCrashDesc,
                variant: TextVariant.regular,
                size: 12,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => CrashDetector.restoreAndRetryRuntimeHost(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: AnymeXText(context.l10n.enableAndRetry,
                    variant: TextVariant.bold, size: 12),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.multiplyRoundness()),
                  ),
                ),
              ),
            ],
          ),
        );
      }

      if (AnymeXRuntimeBridge.controller.error.value.isNotEmpty) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline_rounded,
                      size: 18, color: colors.error),
                  const SizedBox(width: 8),
                  AnymeXText(
                    context.l10n.runtimeError,
                    variant: TextVariant.bold,
                    size: 13,
                    color: colors.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AnymeXText(
                AnymeXRuntimeBridge.controller.error.value,
                variant: TextVariant.regular,
                size: 12,
                color: colors.error,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => AnymeXRuntimeBridge.checkAndInitialize(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: AnymeXText(context.l10n.actionRetry,
                    variant: TextVariant.bold, size: 12),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.multiplyRoundness()),
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: colors.primary),
            ),
            const SizedBox(width: 10),
            AnymeXText(
              context.l10n.startingExtensionRuntime,
              variant: TextVariant.regular,
              size: 12.5,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      );
    });
  }

  Widget _buildRealManagerContent(Extension manager, List<Repo> repos) {
    final colors = context.colors;

    return Column(
      children: [
        if (repos.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.layers_clear_outlined,
                  size: 20,
                  color: colors.onSurfaceVariant.withOpacity(0.5),
                ),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.noRepositoriesAddedYet,
                  variant: TextVariant.regular,
                  size: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          )
        else
          ...repos.asMap().entries.map((entry) {
            final idx = entry.key;
            final repo = entry.value;
            final k = '${repo.url}_${_tab.name}';
            final isDeleting = _deleting[k] == true;

            return Column(
              children: [
                if (idx > 0)
                  Divider(
                    height: 1,
                    indent: 52,
                    endIndent: 12,
                    color: colors.outlineVariant.withOpacity(0.2),
                  ),
                _buildRepoCell(repo, isDeleting),
              ],
            );
          }),
        Divider(
          height: 1,
          color: colors.outlineVariant.withOpacity(0.25),
        ),
        ClipRRect(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(18.multiplyRoundness()),
          ),
          child: InkWell(
            onTap: () => _openAddDialog(manager),
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(18.multiplyRoundness()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_rounded,
                    size: 17,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 6),
                  AnymeXText(
                    context.l10n.addRepositoryTo(manager.name),
                    variant: TextVariant.bold,
                    size: 12.5,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRepoCell(Repo repo, bool isDeleting) {
    final colors = context.colors;
    final host = _host(repo.url);
    final iconUrl =
        Extension.resolveRepoIconUrl(repo.url, explicitIconUrl: repo.iconUrl);

    return AnimatedOpacity(
      opacity: isDeleting ? 0.4 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withOpacity(0.4),
                borderRadius: BorderRadius.circular(8.multiplyRoundness()),
              ),
              clipBehavior: Clip.antiAlias,
              child: iconUrl != null
                  ? AnymeXImage(
                      imageUrl: iconUrl,
                      width: 32,
                      height: 32,
                      radius: 8.multiplyRoundness(),
                    )
                  : Icon(
                      Icons.storage_rounded,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(
                    _path(repo.url),
                    variant: TextVariant.semiBold,
                    size: 12,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      color: colors.onSurface,
                    ),
                  ),
                  if (host != null) ...[
                    const SizedBox(height: 2),
                    AnymeXText(
                      host,
                      variant: TextVariant.regular,
                      size: 10.5,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
            _iconBtn(Icons.copy_rounded, colors.onSurfaceVariant, 'Copy URL',
                () {
              Clipboard.setData(ClipboardData(text: repo.url));
              snackBar(context.l10n.urlCopiedToClipboard);
            }),
            const SizedBox(width: 2),
            if (isDeleting)
              Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.error,
                  ),
                ),
              )
            else
              _iconBtn(Icons.delete_outline_rounded, colors.error, 'Remove',
                  () => _confirmRemoveRepo(repo, _tab)),
          ],
        ),
      ),
    );
  }

  Widget _iconBtn(
          IconData icon, Color color, String tooltip, VoidCallback onTap) =>
      Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8.multiplyRoundness()),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      );

  String _path(String url) {
    try {
      final p = Uri.parse(url).path;
      return p.isEmpty ? url : p;
    } catch (_) {
      return url;
    }
  }

  String? _host(String url) {
    try {
      final h = Uri.parse(url).host;
      return h.isEmpty ? null : h;
    } catch (_) {
      return null;
    }
  }
}

class _AddRepoDialog extends StatefulWidget {
  final ItemType type;
  final Extension manager;
  final ColorScheme colors;
  final Future<void> Function(List<String>) onAdd;

  const _AddRepoDialog({
    required this.type,
    required this.manager,
    required this.colors,
    required this.onAdd,
  });

  @override
  State<_AddRepoDialog> createState() => _AddRepoDialogState();
}

class _AddRepoDialogState extends State<_AddRepoDialog> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final urls = _ctrl.text
        .trim()
        .split(RegExp(r'[\n,]'))
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toList();
    if (urls.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.onAdd(urls);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
        snackBar(context.l10n.failedToAddRepo(_error.toString()));
      }
    } finally {
      if (mounted && _error == null) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final icon = switch (widget.type) {
      ItemType.anime => Icons.movie_creation_outlined,
      ItemType.manga => Icons.menu_book_outlined,
      _ => Icons.auto_stories_outlined,
    };
    final label = widget.type.name.capitalizeFirst!;

    return AnymeXDialog(
      title: context.l10n.addRepository,
      confirmText: _loading ? context.l10n.addingEllipsis : context.l10n.addRepository,
      onConfirm: _loading ? () {} : _submit,
      isConfirmEnabled: !_loading,
      forceAction: _loading,
      showCancelButton: !_loading,
      autoDismiss: false,
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: c.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      '${widget.manager.name} • $label',
                      variant: TextVariant.bold,
                      size: 13,
                      color: c.onSurface,
                    ),
                    const SizedBox(height: 2),
                    AnymeXText(
                      context.l10n.enterOneOrMoreRepository,
                      variant: TextVariant.regular,
                      size: 11,
                      color: c.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AnymeXText(
            context.l10n.repositoryUrlUpper,
            variant: TextVariant.bold,
            size: 10,
            style: TextStyle(
              letterSpacing: 1.1,
              color: c.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            enabled: !_loading,
            autofocus: true,
            maxLines: 2,
            minLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              fontFamily: 'monospace',
              color: c.onSurface,
              height: 1.5,
            ),
            decoration: InputDecoration(
              hintText: 'https://raw.githubusercontent.com/...',
              hintStyle: TextStyle(
                fontSize: 12,
                color: c.onSurfaceVariant.withOpacity(0.6),
                height: 1.5,
              ),
              contentPadding: const EdgeInsets.all(14),
              filled: true,
              fillColor: c.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    BorderSide(color: c.outlineVariant.withOpacity(0.6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.primary, width: 1.5),
              ),
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.primary,
                  ),
                ),
                const SizedBox(width: 12),
                AnymeXText(
                  context.l10n.addingRepositoryFetchingExtensions,
                  variant: TextVariant.regular,
                  size: 12,
                  color: c.onSurfaceVariant,
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            AnymeXText(
              _error!,
              variant: TextVariant.regular,
              size: 12,
              color: c.error,
            ),
          ],
        ],
      ),
    );
  }
}
