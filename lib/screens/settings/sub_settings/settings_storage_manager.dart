import 'package:anymex/controllers/services/storage/storage_manager_service.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/settings/sub_settings/settings_backup.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsStorageManager extends StatefulWidget {
  const SettingsStorageManager({super.key});

  @override
  State<SettingsStorageManager> createState() => _SettingsStorageManagerState();
}

class _SettingsStorageManagerState extends State<SettingsStorageManager> {
  final _service = StorageManagerService();

  bool _isLoading = true;
  bool _isRunningAction = false;
  int _imageSize = 0;
  int _torrentSize = 0;
  int _downloadsSize = 0;
  List<StorageBreakdownItem> _otherTempItems = const [];
  late double _thresholdGb;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _thresholdGb = _service.getThresholdGb();
    _refresh();
  }

  int get _cacheOnlyBytes {
    int total = _imageSize + _torrentSize;
    for (final item in _otherTempItems) {
      total += item.bytes;
    }
    return total;
  }

  int get _totalCacheBytes => _cacheOnlyBytes + _downloadsSize;

  List<StorageBreakdownItem> _allBreakdownItems(BuildContext context) {
    return [
      StorageBreakdownItem(
        id: 'images',
        label: context.l10n.cachedImages,
        subtitle: context.l10n
            .appPostersIconsAvatarsSize(_service.formatBytes(_imageSize)),
        bytes: _imageSize,
        isImageCache: true,
      ),
      StorageBreakdownItem(
        id: 'torrents',
        label: context.l10n.torrentStreamCache,
        subtitle: context.l10n
            .temporaryVideoChunksSize(_service.formatBytes(_torrentSize)),
        bytes: _torrentSize,
        isTorrentCache: true,
      ),
      StorageBreakdownItem(
        id: 'downloads',
        label: context.l10n.downloads,
        subtitle: 'Downloaded episodes & chapters (${_service.formatBytes(_downloadsSize)})',
        bytes: _downloadsSize,
        isDownloads: true,
      ),
      ..._otherTempItems,
    ];
  }

  Future<void> _refresh() async {
    setState(() => _isLoading = true);
    int image = 0;
    int torrent = 0;
    int downloads = 0;
    List<StorageBreakdownItem> other = const [];
    try {
      image = await _service.getImageCacheSize();
      torrent = await _service.getTorrentCacheSize();
      downloads = await _service.getDownloadsSize();
      other = await _service.getOtherTempBreakdown();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _imageSize = image;
      _torrentSize = torrent;
      _downloadsSize = downloads;
      _otherTempItems = other;
      _isLoading = false;
    });
  }

  IconData _iconForItem(StorageBreakdownItem item) {
    if (item.isImageCache) return Icons.image_outlined;
    if (item.isTorrentCache) return Icons.stream_rounded;
    if (item.isDownloads) return Icons.download_for_offline_outlined;
    if (item.isRootFiles) return Icons.insert_drive_file_outlined;
    return Icons.folder_open_rounded;
  }

  Color _colorForIndex(ColorScheme colors, int index) {
    final palette = [
      colors.primary,
      colors.tertiary,
      colors.secondary,
      colors.primaryContainer,
      colors.tertiaryContainer,
      colors.secondaryContainer,
      colors.onSurfaceVariant,
    ];
    return palette[index % palette.length];
  }

  Future<void> _showClearCacheDialog({List<String>? preselectedIds}) async {
    await _refresh();
    if (!mounted) return;

    final items = _allBreakdownItems(context);
    final selectedIds = (preselectedIds ??
            [
              'images',
              'torrents',
              for (final item in _otherTempItems) item.id,
            ])
        .toSet();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AnymeXDialog(
              title: context.l10n.clearAppCache,
              confirmText: context.l10n.clearSelected,
              onConfirm: () async {
                final toClear =
                    items.where((e) => selectedIds.contains(e.id)).toList();
                await _executeClearItems(toClear);
              },
              contentWidget: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: SingleChildScrollView(
                  child: AnymeXTileBuilder<StorageBreakdownItem>(
                    items: items,
                    isRadio: false,
                    selectedItems: items
                        .where((e) => selectedIds.contains(e.id))
                        .toList(),
                    getTitle: (item) => item.label,
                    getSubtitle: (item) =>
                        item.subtitle ?? _service.formatBytes(item.bytes),
                    getIcon: _iconForItem,
                    onItemPressed: (item) {
                      setDialogState(() {
                        if (selectedIds.contains(item.id)) {
                          selectedIds.remove(item.id);
                        } else {
                          selectedIds.add(item.id);
                        }
                      });
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _executeClearItems(List<StorageBreakdownItem> items) async {
    if (_isRunningAction || items.isEmpty) return;
    setState(() => _isRunningAction = true);
    try {
      for (final item in items) {
        await _service.clearBreakdownItem(item);
      }
      await Future.delayed(const Duration(milliseconds: 150));
      await _refresh();
      snackBar(Get.context!.l10n.selectedCacheCleared);
    } catch (e) {
      snackBar(Get.context!.l10n.failedToClearCache(e.toString()));
    } finally {
      if (mounted) setState(() => _isRunningAction = false);
    }
  }

  Future<void> _factoryResetIsar() async {
    if (_isRunningAction) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AnymeXDialog(
        title: context.l10n.factoryReset,
        confirmText: context.l10n.deleteAll,
        confirmResultGetter: () => true,
        onConfirm: () {},
        message: context.l10n.thisWillPermanentlyDeleteAllData,
      ),
    );

    if (confirmed != true) return;

    setState(() => _isRunningAction = true);
    try {
      await _service.factoryResetIsar();
      snackBar(Get.context!.l10n.appDataHasBeenCompletelyReset);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      snackBar(Get.context!.l10n.factoryResetFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isRunningAction = false);
    }
  }

  List<AnymeXSliderSegment> _buildStorageSegments(
    ColorScheme colors,
    List<StorageBreakdownItem> items,
    int thresholdBytes,
  ) {
    final total = _totalCacheBytes;
    final scaleBytes = total > thresholdBytes ? total : thresholdBytes;
    if (scaleBytes <= 0 || total <= 0) return const [];

    final segments = <AnymeXSliderSegment>[];
    double cursor = 0.0;

    for (var i = 0; i < items.length; i++) {
      final size = items[i].bytes;
      if (size <= 0) continue;
      final fraction = (size / scaleBytes).clamp(0.0, 1.0 - cursor);
      if (fraction <= 0) continue;
      final end = (cursor + fraction).clamp(0.0, 1.0);
      segments.add(
        AnymeXSliderSegment(
          start: cursor,
          end: end,
          color: _colorForIndex(colors, i),
        ),
      );
      cursor = end;
    }
    return segments;
  }

  Widget _buildOverviewCard(
    BuildContext context,
    List<StorageBreakdownItem> items,
    int thresholdBytes,
  ) {
    final colors = context.colors;
    final total = _totalCacheBytes;
    final cacheOnly = _cacheOnlyBytes;
    final segments = _buildStorageSegments(colors, items, thresholdBytes);
    final pct = thresholdBytes > 0
        ? ((cacheOnly / thresholdBytes) * 100)
            .clamp(0.0, 100.0)
            .toStringAsFixed(0)
        : '0';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(24),
      ),
      child: _isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: AnymeXProgressIndicator(strokeWidth: 2)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            context.l10n.temporaryAppCache,
                            size: 12.5,
                            variant: TextVariant.semiBold,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              AnymeXText(
                                _service.formatBytes(total),
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  height: 1.05,
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(width: 6),
                              AnymeXText(
                                '/ ${_thresholdGb.toStringAsFixed(1)} GB',
                                size: 14,
                                variant: TextVariant.semiBold,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Material(
                          color: colors.surfaceContainerHighest
                              .opaque(0.65, iReallyMeanIt: true),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(18),
                            right: Radius.circular(8),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _refresh,
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(
                                Icons.refresh_rounded,
                                color: colors.onSurface,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Material(
                          color: colors.primary,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(8),
                            right: Radius.circular(18),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _isRunningAction
                                ? null
                                : () => _showClearCacheDialog(),
                            child: SizedBox(
                              height: 44,
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                child: Center(
                                  child: _isRunningAction
                                      ? SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: AnymeXProgressIndicator(
                                            strokeWidth: 2,
                                            color: colors.onPrimary,
                                          ),
                                        )
                                      : AnymeXText(
                                          context.l10n.clear,
                                          size: 14,
                                          variant: TextVariant.bold,
                                          color: colors.onPrimary,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                IgnorePointer(
                  child: AnymeXSliderM3(
                    min: 0,
                    max: 1,
                    value: 0,
                    showValueIndicator: false,
                    segments: segments,
                    onChanged: (_) {},
                    theme: AnymeXSliderM3Theme(
                      height: 20,
                      trackHeight: 10,
                      outerRadius: 5,
                      innerRadius: 2,
                      thumbGap: 0,
                      edgeInset: 0,
                      thumbWidth: 0,
                      thumbHeight: 0,
                      thumbCornerRadius: 0,
                      segmentGap: 4,
                      activeColor: Colors.transparent,
                      inactiveColor: colors.surfaceContainerHighest
                          .opaque(0.55, iReallyMeanIt: true),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: _colorForIndex(colors, i),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnymeXText(
                            '${items[i].label} · ${_service.formatBytes(items[i].bytes)}',
                            size: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                AnymeXText(
                  '$pct% · ${context.l10n.thresholdGb(_thresholdGb.toStringAsFixed(1))} (${_service.formatBytes(cacheOnly)} cache)',
                  size: 12,
                  color: colors.onSurfaceVariant.opaque(0.8, iReallyMeanIt: true),
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final thresholdBytes = (_thresholdGb * 1024 * 1024 * 1024).round();
    final items = _allBreakdownItems(context);

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.storageManager,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding:
              EdgeInsets.fromLTRB(16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: AnymeXTabBar(
                  selectTabs: [
                    context.l10n.storageManager,
                    context.l10n.backup,
                  ],
                  icons: const [
                    Icons.storage_rounded,
                    Icons.backup_rounded,
                  ],
                  selectedIndex: _selectedTab,
                  theme: AnymeXTabBarTheme.expandingCapsule,
                  size: AnymeXTabBarSize.s,
                  onTabSelected: (idx) => setState(() => _selectedTab = idx),
                ),
              ),
              if (_selectedTab == 0) ...[
                _buildOverviewCard(context, items, thresholdBytes),
                const SizedBox(height: 16),
                if (!_isLoading)
                  AnymeXSectionBuilder(
                    title: context.l10n.cacheOverview,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        AnymeXTile(
                          icon: _iconForItem(items[i]),
                          iconColor: _colorForIndex(context.colors, i),
                          title: items[i].label,
                          subtitle: items[i].subtitle,
                          trailing: AnymeXText(
                            _service.formatBytes(items[i].bytes),
                            size: 13,
                            variant: TextVariant.semiBold,
                            color: context.colors.onSurfaceVariant,
                          ),
                          onTap: () => _showClearCacheDialog(
                            preselectedIds: [items[i].id],
                          ),
                        ),
                    ],
                  ),
                AnymeXSectionBuilder(
                  title: context.l10n.storageOptions,
                  children: [
                    AnymeXTile.slider(
                      icon: Icons.storage_rounded,
                      title: context.l10n.autoClearThreshold,
                      subtitle: context.l10n.ifTemporaryAppCacheReachesThis,
                      value: _thresholdGb,
                      min: StorageManagerService.minThresholdGb,
                      max: StorageManagerService.maxThresholdGb,
                      divisions: 39,
                      valueTransformer: (v) => '${v.toStringAsFixed(1)} GB',
                      onChanged: (value) {
                        setState(() => _thresholdGb = value);
                        _service.setThresholdGb(value);
                        _service.enforceImageCacheLimit().then((wasCleared) {
                          if (!mounted || !wasCleared) return;
                          snackBar(
                              Get.context!.l10n.appCacheExceededThresholdAndWas);
                          _refresh();
                        });
                      },
                    ),
                    AnymeXTile(
                      icon: Icons.warning_rounded,
                      title: context.l10n.factoryReset2,
                      subtitle:
                          context.l10n.deleteEverythingStoredOfAnymexPermanently,
                      iconColor: context.colors.error,
                      onTap: _factoryResetIsar,
                    ),
                  ],
                ),
              ] else
                const BackupRestorePage(embedded: true),
            ],
          ),
        ),
      ),
    );
  }
}
