import 'dart:io';

import 'package:anymex/controllers/app_icon/app_icon_service.dart';
import 'package:anymex/models/app_icon_model.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';

class AppIconSettingsTile extends StatefulWidget {
  const AppIconSettingsTile({super.key});

  @override
  State<AppIconSettingsTile> createState() => _AppIconSettingsTileState();
}

class _AppIconSettingsTileState extends State<AppIconSettingsTile> {
  AppIconOption _currentIcon = AppIconOption.all.first;
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final supported = await AppIconService.isLauncherSwitchSupported();
    final current = await AppIconService.getCurrentIcon();
    if (!mounted) return;
    setState(() {
      _supported = supported;
      _currentIcon = current;
    });
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _supported
        ? _currentIcon.displayName
        : '${_currentIcon.displayName} (home screen switching on Android & iOS)';

    return AnymeXTile(
      leading: _LayeredAppIconPreview(
        background: _currentIcon.background,
        mark: _currentIcon.mark,
        size: 38,
        borderRadius: 11,
      ),
      title: 'App icon',
      subtitle: subtitle,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final applied = await AppIconPickerSheet.show(
          context,
          currentIcon: _currentIcon,
          launcherSupported: _supported,
        );
        if (applied != null && mounted) {
          setState(() => _currentIcon = applied);
        }
      },
    );
  }
}

class AppIconPickerSheet extends StatefulWidget {
  final AppIconOption currentIcon;
  final bool launcherSupported;

  const AppIconPickerSheet({
    super.key,
    required this.currentIcon,
    required this.launcherSupported,
  });

  static Future<AppIconOption?> show(
    BuildContext context, {
    required AppIconOption currentIcon,
    required bool launcherSupported,
  }) {
    return AnymeXSheet.custom<AppIconOption>(
      AppIconPickerSheet(
        currentIcon: currentIcon,
        launcherSupported: launcherSupported,
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  State<AppIconPickerSheet> createState() => _AppIconPickerSheetState();
}

class _AppIconPickerSheetState extends State<AppIconPickerSheet> {
  late AppIconOption _pending;
  late PageController _bgController;
  int _selectedTab = 0;
  bool _isApplying = false;

  @override
  void initState() {
    super.initState();
    _pending = widget.currentIcon;
    _bgController = PageController(
      initialPage: _pending.background.index,
      viewportFraction: 0.24,
    );
  }

  @override
  void dispose() {
    _bgController.dispose();
    super.dispose();
  }

  void _selectBackground(int index) {
    const backgrounds = AppIconBackground.values;
    final clamped = index.clamp(0, backgrounds.length - 1);
    final bg = backgrounds[clamped];
    final nextIcon = AppIconOption.find(bg, _pending.mark) ??
        AppIconOption.find(bg, bg.baseMark);
    if (nextIcon == null) return;
    setState(() => _pending = nextIcon);
  }

  void _jumpCarouselTo(AppIconBackground bg) {
    if (_bgController.hasClients) {
      _bgController.animateToPage(
        bg.index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _confirmAndApply() async {
    if (_pending.id == widget.currentIcon.id || _isApplying) return;

    if (!widget.launcherSupported) {
      await AppIconService.setIcon(_pending);
      if (!mounted) return;
      infoSnackBar('Saved ${_pending.displayName} (OS icon switching is available on Android and iOS)');
      Navigator.of(context).pop(_pending);
      return;
    }

    final isAndroid = Platform.isAndroid;
    final message = isAndroid
        ? 'Change app icon to "${_pending.displayName}"? Android will close and restart the app to update the launcher icon.'
        : 'Change app icon to "${_pending.displayName}"? iOS will display a brief confirmation alert.';

    await AnymeXDialog(
      title: 'Change app icon?',
      message: message,
      confirmText: 'Apply',
      cancelText: 'Cancel',
      onConfirm: () => _applyIcon(isAndroid: isAndroid),
    ).show(context);
  }

  Future<void> _applyIcon({required bool isAndroid}) async {
    if (!mounted || _isApplying) return;
    setState(() => _isApplying = true);
    try {
      await AppIconService.setIcon(_pending);
      if (!mounted) return;
      if (!isAndroid) {
        successSnackBar('App icon updated to ${_pending.displayName}');
      }
      Navigator.of(context).pop(_pending);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isApplying = false);
      errorSnackBar('Could not change app icon: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    final hasChange = _pending.id != widget.currentIcon.id;
    final applyEnabled = hasChange && !_isApplying;
    final colors = context.colors;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              const SizedBox(height: 12),
              AnymeXSelectableGrid<int>(
                columns: 2,
                spacing: 6,
                runSpacing: 6,
                itemHeight: 46,
                unselectedRadius: 14,
                selectedRadius: 999,
                selectedValue: _selectedTab,
                onSelected: (index) {
                  setState(() => _selectedTab = index);
                  if (index == 1) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _jumpCarouselTo(_pending.background);
                    });
                  }
                },
                items: const [
                  AnymeXGridItem<int>(
                    value: 0,
                    label: 'Presets',
                    icon: Icons.grid_view_rounded,
                  ),
                  AnymeXGridItem<int>(
                    value: 1,
                    label: 'Custom',
                    icon: Icons.layers_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 84),
                  child: _selectedTab == 0
                      ? _buildPresetsList(context)
                      : _buildCustomBuilder(context),
                ),
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !applyEnabled,
              child: Container(
                padding: const EdgeInsets.fromLTRB(0, 28, 0, 2),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.45, 1.0],
                    colors: [
                      colors.surfaceContainer.opaque(0.0, iReallyMeanIt: true),
                      colors.surfaceContainer.opaque(0.72, iReallyMeanIt: true),
                      colors.surfaceContainer.opaque(0.96, iReallyMeanIt: true),
                    ],
                  ),
                ),
                child: _buildActionBar(context, applyEnabled: applyEnabled),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: _LayeredAppIconPreview(
                background: _pending.background,
                mark: _pending.mark,
                size: 32,
                borderRadius: 10,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const AnymeXText(
                  'App Icon',
                  size: 18,
                  variant: TextVariant.bold,
                ),
                const SizedBox(height: 2),
                AnymeXText(
                  widget.launcherSupported
                      ? '${_pending.displayName} • ${_pending.background.label} / ${_pending.mark.label}'
                      : '${_pending.displayName} • Switching on Android & iOS',
                  size: 12,
                  color: colors.onSurfaceVariant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar(BuildContext context, {required bool applyEnabled}) {
    final colors = context.colors;
    return IgnorePointer(
      ignoring: !applyEnabled,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: applyEnabled ? 1.0 : 0.45,
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: AnymeXContainerButton(
            borderRadius: BorderRadius.circular(26),
            color: colors.primary,
            border: BorderSide.none,
            onTap: _confirmAndApply,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: _isApplying ? 0 : 1,
                  child: AnymeXText(
                    'Apply',
                    size: 14.5,
                    variant: TextVariant.semiBold,
                    color: colors.onPrimary,
                  ),
                ),
                if (_isApplying)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(colors.onPrimary),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPresetsList(BuildContext context) {
    final presets = AppIconOption.presets;

    return AnymeXTileBuilder<AppIconOption>(
      items: presets,
      selectedItem: _pending,
      isRadio: true,
      isSelection: true,
      style: TileStyle.modern,
      getTitle: (icon) => icon.displayName,
      getSubtitle: (icon) => '${icon.background.label} • ${icon.mark.label} mark',
      getLeading: (icon) => _LayeredAppIconPreview(
        background: icon.background,
        mark: icon.mark,
        size: 42,
        borderRadius: 12,
      ),
      onItemPressed: (icon) => setState(() => _pending = icon),
    );
  }

  Widget _buildCustomBuilder(BuildContext context) {
    final colors = context.colors;
    const backgrounds = AppIconBackground.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: AnymeXText.semiBold(
            'Background',
            size: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 82,
          child: PageView.builder(
            controller: _bgController,
            itemCount: backgrounds.length,
            onPageChanged: _selectBackground,
            itemBuilder: (context, index) {
              final bg = backgrounds[index];
              final previewMark = bg.allowedMarks.contains(_pending.mark)
                  ? _pending.mark
                  : bg.baseMark;
              return AnimatedBuilder(
                animation: _bgController,
                builder: (context, child) {
                  double page = _pending.background.index.toDouble();
                  if (_bgController.position.haveDimensions) {
                    page = _bgController.page ?? page;
                  }
                  final dist = (page - index).abs().clamp(0.0, 2.0);
                  final scale = 1.0 - (0.18 * dist);
                  final opacity = 1.0 - (0.28 * dist);
                  return Center(
                    child: Opacity(
                      opacity: opacity.clamp(0.35, 1.0),
                      child: Transform.scale(
                        scale: scale,
                        child: child,
                      ),
                    ),
                  );
                },
                child: AnymexOnTap(
                  margin: 0,
                  onTap: () => _jumpCarouselTo(bg),
                  child: _LayeredAppIconPreview(
                    background: bg,
                    mark: previewMark,
                    size: 60,
                    borderRadius: 17,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        Center(
          child: AnymeXText.semiBold(
            'Logo mark',
            size: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: AppIconMark.values.map((mark) {
            final option = AppIconOption.find(_pending.background, mark);
            final enabled = option != null;
            final isSelected = _pending.mark == mark;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Opacity(
                  opacity: enabled ? 1.0 : 0.35,
                  child: AnymexOnTap(
                    margin: 0,
                    onTap: enabled
                        ? () => setState(() => _pending = option)
                        : null,
                    child: AnymeXContainer(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      color: isSelected
                          ? colors.primaryContainer
                          : colors.surfaceContainer
                              .opaque(0.45, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(isSelected ? 24 : 18),
                      child: Column(
                        children: [
                          _LayeredAppIconPreview(
                            background: _pending.background,
                            mark: mark,
                            size: 46,
                            borderRadius: 13,
                          ),
                          const SizedBox(height: 6),
                          AnymeXText(
                            mark.label,
                            size: 11.5,
                            variant: isSelected
                                ? TextVariant.bold
                                : TextVariant.semiBold,
                            color: isSelected
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _LayeredAppIconPreview extends StatelessWidget {
  final AppIconBackground background;
  final AppIconMark mark;
  final double size;
  final double borderRadius;
  final bool showShadow;

  const _LayeredAppIconPreview({
    required this.background,
    required this.mark,
    required this.size,
    required this.borderRadius,
    this.showShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: background.gradient,
        border: Border.all(
          color: Colors.white.opaque(0.14, iReallyMeanIt: true),
          width: 0.8,
        ),
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: background.endColor.opaque(0.45, iReallyMeanIt: true),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, animation) {
            return ScaleTransition(
              scale: Tween<double>(begin: 0.72, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                ),
              ),
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: Image.asset(
            mark.assetPath,
            key: ValueKey(mark.id),
            width: size,
            height: size,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
