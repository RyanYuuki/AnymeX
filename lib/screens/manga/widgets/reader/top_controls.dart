import 'dart:io';
import 'dart:ui';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/tabbed_reader_settings.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ReaderTopControls extends StatelessWidget {
  final ReaderController controller;
  final bool isIos;

  const ReaderTopControls({
    super.key,
    required this.controller,
    this.isIos = false,
  });

  String _formatNumber(double? number) {
    if (number == null) return '-';
    if (number % 1 == 0) return number.toInt().toString();
    var str = number.toStringAsFixed(4);
    while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
      str = str.substring(0, str.length - 1);
    }
    return str;
  }

  void _onChaptersTap(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    if (isDesktop || !controller.preferChaptersSheet.value) {
      controller.toggleChapters();
      return;
    }
    AnymeXSheet.custom(
      ReaderChaptersPanel(
        isVisible: true,
        asSheet: true,
        onClose: () => Navigator.of(context).pop(),
        chapters: controller.chapterList,
        currentChapter: controller.currentChapter.value,
        onChapterTap: (index, _) {
          Navigator.of(context).pop();
          controller.navigateToChapter(index);
        },
        onSwitchMode: () {
          controller.preferChaptersSheet.value = false;
          Navigator.of(context).pop();
          controller.showChapters.value = true;
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final desktopTitleBarOffset =
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
            ? 52.0
            : MediaQuery.paddingOf(context).top + 12;
    final topInset =
        isDesktop ? desktopTitleBarOffset : MediaQuery.paddingOf(context).top + 12;
    final topBarHeight = isDesktop ? 48.0 : 64.0;

    return Obx(() {
      final show = controller.showControls.value;
      final showPagePill = show ||
          (controller.showPageIndicator.value &&
              !controller.showAutoScrollControls.value);
      final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
      final leftInset =
          isDesktop && controller.showChapters.value ? paneWidth + 24.0 : 12.0;
      final rightInset = isDesktop &&
              (controller.showSettings.value || controller.showComments.value)
          ? paneWidth + 24.0
          : 12.0;
      final pagePillTop = show ? topInset + topBarHeight + 8.0 : topInset;

      return Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            top: show ? topInset : -(topInset + 84),
            left: leftInset,
            right: rightInset,
            child: IgnorePointer(
              ignoring: !show,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: show ? 1.0 : 0.0,
                child: isDesktop
                    ? _buildDesktopBar(context)
                    : _buildMobileBar(context),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            top: showPagePill ? pagePillTop : -48,
            left: leftInset,
            right: rightInset,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: showPagePill ? 1.0 : 0.0,
                child: Center(
                  child: _buildPagePill(context),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildDesktopBar(BuildContext context) {
    final isChaptersOpen = controller.showChapters.value;
    final isSettingsOpen = controller.showSettings.value;
    final chapterNum = _formatNumber(controller.currentChapter.value?.number);
    final chapterTitle =
        controller.currentChapter.value?.title ?? controller.media.title;
    final label =
        '${context.l10n.chapterOfTotal(chapterNum, '${controller.chapterList.length}')} · $chapterTitle';

    final pillRadius = isIos ? 24.0 : (isChaptersOpen ? 16.0 : 24.0);
    final settingsRadius = isIos ? 24.0 : (isSettingsOpen ? 16.0 : 24.0);

    return Row(
      children: [
        if (isIos)
          _buildIconButton(
            context,
            width: 48,
            height: 48,
            radius: 24,
            isActive: false,
            icon: CupertinoIcons.back,
            onTap: () => Get.back(),
          )
        else
          AnymeXShape(
            size: 48,
            color: context.colors.surfaceContainerHigh
                .opaque(0.92, iReallyMeanIt: true),
            onTap: () => Get.back(),
            child: Center(
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: context.colors.onSurface,
              ),
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: _buildGlassSurface(
              context,
              radius: pillRadius,
              isActive: isChaptersOpen,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _onChaptersTap(context),
                  borderRadius: BorderRadius.circular(pillRadius),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: AnymeXText(
                            label,
                            size: 14,
                            variant: TextVariant.bold,
                            color: isChaptersOpen
                                ? context.colors.onPrimaryContainer
                                : context.colors.onSurface,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10),
                        AnimatedRotation(
                          turns: isChaptersOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            isIos
                                ? CupertinoIcons.chevron_down
                                : Icons.keyboard_arrow_down_rounded,
                            size: isIos ? 16 : 20,
                            color: isChaptersOpen
                                ? context.colors.onPrimaryContainer
                                : context.colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (isIos)
          _buildIconButton(
            context,
            width: 48,
            height: 48,
            radius: settingsRadius,
            isActive: isSettingsOpen,
            icon: CupertinoIcons.slider_horizontal_3,
            onTap: () =>
                TabbedReaderSettings(controller: controller).openSettings(context),
          )
        else
          AnymeXShape(
            size: 48,
            color: isSettingsOpen
                ? context.colors.primaryContainer
                : context.colors.surfaceContainerHigh
                    .opaque(0.92, iReallyMeanIt: true),
            onTap: () =>
                TabbedReaderSettings(controller: controller).openSettings(context),
            child: Center(
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color: isSettingsOpen
                    ? context.colors.onPrimaryContainer
                    : context.colors.onSurface,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMobileBar(BuildContext context) {
    final isChaptersOpen = controller.showChapters.value;
    final isSettingsOpen = controller.showSettings.value;
    final chapterNum = _formatNumber(controller.currentChapter.value?.number);
    final chapterTitle =
        controller.currentChapter.value?.title ?? controller.media.title;

    final backRadius = isIos ? 32.0 : 26.0;
    final pillRadius = isIos ? 32.0 : (isChaptersOpen ? 18.0 : 32.0);
    final settingsRadius = isIos ? 32.0 : (isSettingsOpen ? 18.0 : 26.0);

    return Row(
      children: [
        if (isIos)
          _buildIconButton(
            context,
            width: 52,
            height: 64,
            radius: backRadius,
            isActive: false,
            icon: CupertinoIcons.back,
            onTap: () => Get.back(),
          )
        else
          AnymeXShape(
            size: 56,
            color: context.colors.surfaceContainerHigh
                .opaque(0.92, iReallyMeanIt: true),
            onTap: () => Get.back(),
            child: Center(
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: context.colors.onSurface,
              ),
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildGlassSurface(
            context,
            radius: pillRadius,
            isActive: isChaptersOpen,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _onChaptersTap(context),
                borderRadius: BorderRadius.circular(pillRadius),
                child: Container(
                  height: 64,
                  padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(
                              context.l10n.chapterOfTotal(
                                chapterNum,
                                '${controller.chapterList.length}',
                              ),
                              size: 16,
                              variant: TextVariant.bold,
                              color: isChaptersOpen
                                  ? context.colors.onPrimaryContainer
                                  : context.colors.onSurface,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            AnymeXText(
                              chapterTitle,
                              size: 12,
                              color: isChaptersOpen
                                  ? context.colors.onPrimaryContainer.opaque(0.8)
                                  : context.colors.onSurfaceVariant,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: isChaptersOpen ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          isIos
                              ? CupertinoIcons.chevron_down
                              : Icons.keyboard_arrow_down_rounded,
                          size: isIos ? 16 : 20,
                          color: isChaptersOpen
                              ? context.colors.onPrimaryContainer
                              : context.colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (isIos)
          _buildIconButton(
            context,
            width: 52,
            height: 64,
            radius: settingsRadius,
            isActive: isSettingsOpen,
            icon: CupertinoIcons.slider_horizontal_3,
            onTap: () =>
                TabbedReaderSettings(controller: controller).openSettings(context),
          )
        else
          AnymeXShape(
            size: 56,
            color: isSettingsOpen
                ? context.colors.primaryContainer
                : context.colors.surfaceContainerHigh
                    .opaque(0.92, iReallyMeanIt: true),
            onTap: () =>
                TabbedReaderSettings(controller: controller).openSettings(context),
            child: Center(
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color: isSettingsOpen
                    ? context.colors.onPrimaryContainer
                    : context.colors.onSurface,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPagePill(BuildContext context) {
    final text = controller.loadingState.value == LoadingState.loading
        ? context.l10n.labelLoading
        : controller.loadingState.value == LoadingState.error
            ? context.l10n.errorLoadingPages
            : (controller.currentSpreadIndex.value >= 0 &&
                    controller.currentSpreadIndex.value <
                        controller.spreads.length &&
                    controller
                        .spreads[controller.currentSpreadIndex.value]
                        .isTransition)
                ? context.l10n.chapterTransition
                : context.l10n.pageOfTotal(
                    '${controller.currentPageIndex.value}',
                    '${controller.pageList.length}',
                  );

    return _buildGlassSurface(
      context,
      radius: isIos ? 20 : 16,
      isActive: false,
      useDarkerSurface: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: AnymeXText(
          text,
          size: 12,
          variant: TextVariant.semiBold,
          color: context.colors.onSurface,
        ),
      ),
    );
  }

  Widget _buildIconButton(
    BuildContext context, {
    required double width,
    required double height,
    required double radius,
    required bool isActive,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final iconColor = isActive
        ? context.colors.onPrimaryContainer
        : context.colors.onSurface;

    return _buildGlassSurface(
      context,
      radius: radius,
      isActive: isActive,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: width,
            height: height,
            child: Icon(icon, color: iconColor, size: isIos ? 18 : 20),
          ),
        ),
      ),
    );
  }

  Widget _buildGlassSurface(
    BuildContext context, {
    required double radius,
    required bool isActive,
    required Widget child,
    bool useDarkerSurface = false,
  }) {
    final baseColor = isActive
        ? context.colors.primaryContainer
        : (useDarkerSurface
            ? context.colors.surfaceContainer
            : context.colors.surfaceContainerHigh);

    final decoration = BoxDecoration(
      color: isIos ? baseColor.opaque(0.55) : baseColor,
      borderRadius: BorderRadius.circular(radius),
      border: isIos
          ? Border.all(color: context.colors.onSurface.opaque(0.16))
          : null,
    );

    if (!isIos) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: decoration,
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: decoration,
          child: child,
        ),
      ),
    );
  }
}
