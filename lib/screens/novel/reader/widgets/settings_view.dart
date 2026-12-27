import 'dart:io';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dropdown.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

class NovelSettingsPanel extends StatefulWidget {
  final NovelReaderController controller;

  const NovelSettingsPanel({
    super.key,
    required this.controller,
  });

  @override
  State<NovelSettingsPanel> createState() => _NovelSettingsPanelState();
}

class _NovelSettingsPanelState extends State<NovelSettingsPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _selectedIndex = 0;

  NovelReaderController get controller => widget.controller;

  void _onTabChanged() {
    if (!mounted) return;
    final int newIndex;
    if (_tabController.indexIsChanging) {
      newIndex = _tabController.index;
    } else if (_tabController.animation != null) {
      newIndex = _tabController.animation!.value.round();
    } else {
      newIndex = _tabController.index;
    }
    final clamped = newIndex.clamp(0, 3);
    if (clamped != _selectedIndex) {
      setState(() => _selectedIndex = clamped);
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(_onTabChanged);
    _tabController.animation?.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.animation?.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth > 600;
    final hasDesktopTitleBar =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final paneWidth = isDesktop
        ? ReaderChaptersPanel.desktopPaneWidth(context)
        : (screenWidth * 0.85).clamp(280.0, 380.0);
    final paneRadius = isDesktop
        ? BorderRadius.circular(28)
        : const BorderRadius.horizontal(left: Radius.circular(36));
    final topInset = isDesktop ? (hasDesktopTitleBar ? 52.0 : 12.0) : 0.0;

    return Obx(() {
      final isVisible = controller.showSettings.value;
      return Stack(
        children: [
          if (!isDesktop)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !isVisible,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    controller.showSettings.value = false;
                  },
                ),
              ),
            ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            top: topInset,
            bottom: isDesktop ? 12 : 0,
            right: isVisible ? (isDesktop ? 12 : 0) : -(paneWidth + 24),
            width: paneWidth,
            child: ClipRRect(
              borderRadius: paneRadius,
              child: Container(
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerLow,
                  borderRadius: paneRadius,
                  border: Border.all(
                    color: context.colors.outlineVariant.opaque(0.4),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: context.colors.shadow.opaque(0.18),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: !isDesktop,
                  bottom: !isDesktop,
                  child: Column(
                  children: [
                    _buildSettingsHeader(context),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: AnymeXTabBar(
                        selectTabs: [
                          context.l10n.display,
                          context.l10n.theme,
                          context.l10n.navigation,
                          context.l10n.tts,
                        ],
                        icons: const [
                          Icons.format_size_rounded,
                          Icons.palette_rounded,
                          Icons.gesture_rounded,
                          Icons.record_voice_over_rounded,
                        ],
                        selectedIndex: _selectedIndex,
                        onTabSelected: (index) {
                          setState(() => _selectedIndex = index);
                          _tabController.animateTo(index);
                        },
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildDisplayTab(context),
                          _buildThemeTab(context),
                          _buildNavigationTab(context),
                          _buildTtsTab(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildSettingsHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: AnymeXText(
              context.l10n.readingSettings,
              size: 16,
              variant: TextVariant.bold,
              color: context.colors.onSurface,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                controller.toggleSettings();
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: context.colors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: AnymeXText(
        title,
        size: 16,
        variant: TextVariant.semiBold,
        color: context.colors.primary,
      ),
    );
  }

  Widget _buildDisplayTab(BuildContext context) {
    return Obx(() {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnymeXSectionBuilder(
              title: context.l10n.fontSettings,
              children: [
                _buildFontFamilySelector(context),
                AnymeXTile.slider(
                  icon: Icons.format_size_rounded,
                  title: context.l10n.fontSize,
                  value: controller.fontSize.value,
                  min: 12,
                  max: 24,
                  divisions: 12,
                  valueTransformer: (value) => '${value.toInt()}pt',
                  onChanged: controller.setFontSize,
                ),
                AnymeXTile.slider(
                  icon: Icons.format_line_spacing_rounded,
                  title: context.l10n.lineHeight,
                  value: controller.lineHeight.value,
                  min: 1.0,
                  max: 3.0,
                  divisions: 20,
                  valueTransformer: (value) => value.toStringAsFixed(1),
                  onChanged: controller.setLineHeight,
                ),
              ],
            ),
            AnymeXSectionBuilder(
              title: context.l10n.spacing,
              children: [
                AnymeXTile.slider(
                  icon: Icons.space_bar_rounded,
                  title: context.l10n.letterSpacing,
                  value: controller.letterSpacing.value,
                  min: -1.0,
                  max: 2.0,
                  divisions: 30,
                  valueTransformer: (value) => value.toStringAsFixed(1),
                  onChanged: controller.setLetterSpacing,
                ),
                AnymeXTile.slider(
                  icon: Icons.text_fields_rounded,
                  title: context.l10n.wordSpacing,
                  value: controller.wordSpacing.value,
                  min: 0.0,
                  max: 5.0,
                  divisions: 25,
                  valueTransformer: (value) => value.toStringAsFixed(1),
                  onChanged: controller.setWordSpacing,
                ),
                AnymeXTile.slider(
                  icon: Icons.vertical_distribute_rounded,
                  title: context.l10n.paragraphSpacing,
                  value: controller.paragraphSpacing.value,
                  min: 8.0,
                  max: 32.0,
                  divisions: 12,
                  valueTransformer: (value) => '${value.toInt()}px',
                  onChanged: controller.setParagraphSpacing,
                ),
              ],
            ),
            AnymeXSectionBuilder(
              title: context.l10n.padding,
              children: [
                AnymeXTile.slider(
                  icon: Icons.swap_horiz_rounded,
                  title: context.l10n.horizontalPadding,
                  value: controller.paddingHorizontal.value,
                  min: 8.0,
                  max: 32.0,
                  divisions: 12,
                  valueTransformer: (value) => '${value.toInt()}px',
                  onChanged: controller.setHorizontalPadding,
                ),
                AnymeXTile.slider(
                  icon: Icons.swap_vert_rounded,
                  title: context.l10n.verticalPadding,
                  value: controller.paddingVertical.value,
                  min: 4.0,
                  max: 24.0,
                  divisions: 10,
                  valueTransformer: (value) => '${value.toInt()}px',
                  onChanged: controller.setVerticalPadding,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildSectionTitle(context, context.l10n.textAlignment),
            AnymeXTileBuilder<int>(
              items: const [0, 1, 2],
              selectedItem: controller.textAlign.value,
              getTitle: (val) => switch (val) {
                0 => context.l10n.alignLeft,
                1 => context.l10n.alignCenter,
                _ => context.l10n.alignJustify,
              },
              getIcon: (val) => switch (val) {
                0 => Icons.format_align_left_rounded,
                1 => Icons.format_align_center_rounded,
                _ => Icons.format_align_justify_rounded,
              },
              onItemPressed: (val) {
                HapticFeedback.lightImpact();
                controller.setTextAlign(val);
              },
            ),
            const SizedBox(height: 12),
            AnymeXSectionBuilder(
              title: 'Text Cleanup',
              children: [
                AnymeXTile.toggle(
                  icon: Icons.cleaning_services_rounded,
                  title: 'Clean Text Formatting',
                  subtitle: 'Normalize quotes, dashes and extra spaces',
                  value: controller.cleanTextEnabled.value,
                  onChanged: controller.setCleanText,
                ),
                _buildReplacementRulesTile(context),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildThemeTab(BuildContext context) {
    return Obx(() {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(context, context.l10n.themeMode),
            AnymeXTileBuilder<int>(
              items: const [0, 1, 2, 3],
              selectedItem: controller.themeMode.value,
              getTitle: (val) => switch (val) {
                0 => context.l10n.themeLight,
                1 => 'Dark',
                2 => context.l10n.novelThemeSepia,
                _ => context.l10n.themeSystem,
              },
              getIcon: (val) => switch (val) {
                0 => Icons.light_mode_rounded,
                1 => Icons.dark_mode_rounded,
                2 => Icons.brightness_4_rounded,
                _ => Icons.settings_rounded,
              },
              onItemPressed: (val) {
                HapticFeedback.lightImpact();
                controller.setThemeMode(val);
              },
            ),
            const SizedBox(height: 16),
            AnymeXSectionBuilder(
              title: context.l10n.backgroundOpacity,
              children: [
                AnymeXTile.slider(
                  icon: Icons.opacity_rounded,
                  title: context.l10n.opacity,
                  value: controller.backgroundOpacity.value,
                  min: 0.3,
                  max: 1.0,
                  divisions: 7,
                  valueTransformer: (value) => '${(value * 100).toInt()}%',
                  onChanged: controller.setBackgroundOpacity,
                ),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildNavigationTab(BuildContext context) {
    return Obx(() {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnymeXSectionBuilder(
              title: context.l10n.readingMode,
              children: [
                AnymeXTile.toggle(
                  icon: Icons.menu_book_rounded,
                  title: context.l10n.pageReaderMode,
                  subtitle: context.l10n.readOnePageAtATime,
                  value: controller.pageReaderMode.value,
                  onChanged: (_) => controller.togglePageReaderMode(),
                ),
              ],
            ),
            AnymeXSectionBuilder(
              title: context.l10n.autoScroll,
              children: [
                AnymeXTile.toggle(
                  icon: Icons.play_circle_outline_rounded,
                  title: context.l10n.autoScroll,
                  value: controller.autoScrollEnabled.value,
                  onChanged: (_) => controller.toggleAutoScroll(),
                ),
                if (controller.autoScrollEnabled.value)
                  AnymeXTile.slider(
                    icon: Icons.speed_rounded,
                    title: context.l10n.scrollSpeed,
                    value: controller.autoScrollSpeed.value,
                    min: 1.0,
                    max: 10.0,
                    divisions: 18,
                    valueTransformer: (value) =>
                        '${value.toStringAsFixed(1)}s/screen',
                    onChanged: controller.setAutoScrollSpeed,
                  ),
              ],
            ),
            AnymeXSectionBuilder(
              title: context.l10n.controls,
              children: [
                AnymeXTile.toggle(
                  icon: Icons.volume_up_rounded,
                  title: context.l10n.volumeButtonScrolling,
                  subtitle: context.l10n.useVolumeButtonsToScroll,
                  value: controller.volumeButtonScrolling.value,
                  onChanged: (_) => controller.toggleVolumeScrolling(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.forum_rounded,
                  title: context.l10n.comments,
                  value: controller.showCommentsButton.value,
                  onChanged: (_) => controller.toggleCommentsButton(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.touch_app_rounded,
                  title: context.l10n.tapToScroll,
                  subtitle: context.l10n.tapTopBottomToScroll,
                  value: controller.tapToScroll.value,
                  onChanged: (_) => controller.toggleTapToScroll(),
                ),
                if (controller.tapToScroll.value)
                  AnymeXTile.slider(
                    icon: Icons.height_rounded,
                    title: context.l10n.tapScrollAmount,
                    value: controller.tapScrollAmount.value,
                    min: 10.0,
                    max: 200.0,
                    divisions: 19,
                    valueTransformer: (value) => '${value.toInt()}px',
                    onChanged: controller.setTapScrollAmount,
                  ),
                AnymeXTile.toggle(
                  icon: Icons.swipe_rounded,
                  title: context.l10n.swipeBetweenChapters,
                  value: controller.swipeGestures.value,
                  onChanged: (_) => controller.toggleSwipeGestures(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.brightness_high_rounded,
                  title: context.l10n.keepScreenOn,
                  value: controller.keepScreenOn.value,
                  onChanged: (_) => controller.toggleKeepScreenOn(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.linear_scale_rounded,
                  title: context.l10n.showReadingProgress,
                  value: controller.showReadingProgress.value,
                  onChanged: (_) => controller.toggleShowReadingProgress(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.battery_std_rounded,
                  title: context.l10n.showBatteryTime,
                  value: controller.showBatteryAndTime.value,
                  onChanged: (_) => controller.toggleShowBatteryAndTime(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.visibility_off_rounded,
                  title: context.l10n.autoHideControls,
                  value: controller.autoHideEnabled.value,
                  onChanged: (_) => controller.toggleAutoHideControls(),
                ),
                AnymeXTile.toggle(
                  icon: Icons.menu_book_rounded,
                  title: 'Paginated Mode',
                  subtitle: 'Flip pages horizontally instead of scrolling',
                  value: controller.pageReaderMode.value,
                  onChanged: (_) => controller.togglePageReaderMode(),
                ),
              ],
            ),
            AnymeXSectionBuilder(
              children: [
                AnymeXTile(
                  icon: Icons.refresh_rounded,
                  title: context.l10n.resetToDefault2,
                  iconColor: context.colors.error,
                  showChevron: false,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    controller.resetSettings();
                  },
                ),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildTtsTab(BuildContext context) {
    return Obx(() {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnymeXSectionBuilder(
              title: context.l10n.textToSpeech,
              children: [
                AnymeXTile.toggle(
                  icon: Icons.record_voice_over_rounded,
                  title: context.l10n.enableTts,
                  subtitle: context.l10n.readTextAloud,
                  value: controller.ttsEnabled.value,
                  onChanged: (value) => controller.setTtsEnabled(value),
                ),
                if (controller.ttsEnabled.value) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: _buildTtsVoiceSelector(context),
                  ),
                  AnymeXTile.slider(
                    icon: Icons.speed_rounded,
                    title: context.l10n.speechSpeed,
                    value: controller.ttsSpeed.value,
                    min: 0.1,
                    max: 1.0,
                    divisions: 9,
                    valueTransformer: (value) => '${value.toStringAsFixed(1)}x',
                    onChanged: (value) => controller.setTtsSpeed(value),
                  ),
                  AnymeXTile.slider(
                    icon: Icons.graphic_eq_rounded,
                    title: context.l10n.pitch,
                    value: controller.ttsPitch.value,
                    min: 0.5,
                    max: 2.0,
                    divisions: 15,
                    valueTransformer: (value) => '${value.toStringAsFixed(1)}x',
                    onChanged: (value) => controller.setTtsPitch(value),
                  ),
                  AnymeXTile.toggle(
                    icon: Icons.skip_next_rounded,
                    title: context.l10n.autoAdvance,
                    subtitle: context.l10n.automaticallyMoveToNextText,
                    value: controller.ttsAutoAdvance.value,
                    onChanged: (_) => controller.toggleTtsAutoAdvance(),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: controller.ttsPrevious,
                          color: context.colors.onSurface,
                        ),
                        IconButton(
                          icon: Icon(
                            controller.ttsPlaying.value
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          onPressed: controller.toggleTtsPlayback,
                          color: context.colors.primary,
                          iconSize: 48,
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: controller.ttsNext,
                          color: context.colors.onSurface,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildFontFamilySelector(BuildContext context) {
    final currentFont = controller.fontFamily.value;

    return AnymeXExpansionTile(
      title: context.l10n.fontFamily,
      subtitle: currentFont,
      icon: HugeIcons.strokeRoundedTextFont,
      initialExpanded: false,
      useCard: false,
      useContentContainer: false,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: controller.availableFonts.map((font) {
          final isSelected = font == currentFont;
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => controller.setFontFamily(font),
                borderRadius: BorderRadius.circular(isSelected ? 14 : 20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? context.colors.primaryContainer
                        : context.colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(isSelected ? 14 : 20),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          font,
                          style: TextStyle(
                            fontFamily: font == 'System' ? null : font,
                            fontSize: 14,
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w500,
                            color: isSelected
                                ? context.colors.onPrimaryContainer
                                : context.colors.onSurface,
                          ),
                        ),
                      ),
                      if (isSelected)
                        Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: context.colors.onPrimaryContainer,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList()
          ..add(
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: controller.importCustomFont,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: context.colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: context.colors.onSecondaryContainer,
                        ),
                        const SizedBox(width: 6),
                        AnymeXText(
                          'Import Custom Font',
                          size: 13,
                          variant: TextVariant.semiBold,
                          color: context.colors.onSecondaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ),
    );
  }

  Widget _buildReplacementRulesTile(BuildContext context) {
    final rules = controller.replacementRules;
    return AnymeXExpansionTile(
      title: 'Replacement Rules',
      subtitle: '${rules.length} active',
      icon: Icons.find_replace_rounded,
      initialExpanded: false,
      useCard: false,
      useContentContainer: false,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < rules.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: AnymeXText(
                        '${rules[i]['find']} → ${rules[i]['replace']}',
                        size: 13,
                        color: context.colors.onSurface,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () => controller.removeReplacementRule(i),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: context.colors.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _showAddRuleDialog(context),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: context.colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: context.colors.onSecondaryContainer,
                    ),
                    const SizedBox(width: 6),
                    AnymeXText(
                      'Add Rule',
                      size: 13,
                      variant: TextVariant.semiBold,
                      color: context.colors.onSecondaryContainer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddRuleDialog(BuildContext context) {
    final findCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const AnymeXText('Add Replacement Rule',
            size: 16, variant: TextVariant.bold),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: findCtrl,
              decoration: const InputDecoration(labelText: 'Find'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: replaceCtrl,
              decoration: const InputDecoration(labelText: 'Replace with'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: AnymeXText(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              controller.addReplacementRule(findCtrl.text, replaceCtrl.text);
              Navigator.of(ctx).pop();
            },
            child: AnymeXText(context.l10n.save),
          ),
        ],
      ),
    );
  }

  Widget _buildTtsVoiceSelector(BuildContext context) {
    return AnymeXDropdown(
      icon: Icons.record_voice_over_rounded,
      label: context.l10n.voice,
      selectedItem: DropdownItem(
        value: controller.ttsVoice.value,
        text: controller.ttsVoice.value.isEmpty
            ? 'Default'
            : controller.ttsVoice.value,
      ),
      onChanged: (value) {
        controller.setTtsVoice(value.value);
      },
      items: [
        DropdownItem(value: '', text: context.l10n.defaultLabel),
        ...controller.ttsVoices.map((voice) => DropdownItem(
              value: voice,
              text: voice,
            )),
      ],
    );
  }
}
