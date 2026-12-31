import 'dart:io';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class NovelTopControls extends StatelessWidget {
  final NovelReaderController controller;

  const NovelTopControls({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final hasDesktopTitleBar =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    return Obx(() {
      final statusBarHeight = MediaQuery.paddingOf(context).top;
      final topControlsHeight = isDesktop ? 48.0 : 64.0;
      final topVisible = isDesktop
          ? (hasDesktopTitleBar ? 52.0 : 12.0)
          : statusBarHeight + 8.0;
      final topHidden = -(topVisible + topControlsHeight + 28.0);
      final isVisible = controller.showControls.value;
      final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
      final leftInset =
          isDesktop && controller.showChapters.value ? paneWidth + 24.0 : 12.0;
      final rightInset = isDesktop &&
              (controller.showSettings.value || controller.showComments.value)
          ? paneWidth + 24.0
          : 12.0;

      return Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topVisible + (isDesktop ? 76 : 122),
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: isVisible ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        context.colors.surface,
                        context.colors.surface.opaque(0),
                      ],
                      stops: const [0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            top: isVisible ? topVisible : topHidden,
            left: leftInset,
            right: rightInset,
            child: SizedBox(
              height: topControlsHeight,
              child: isDesktop
                  ? _buildDesktopBar(context)
                  : _buildMobileBar(context),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildMobileBar(BuildContext context) {
    return Row(
      children: [
        AnymeXShape(
          size: 56,
          color: context.colors.surfaceContainerHigh,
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
        _buildMobileChapterPill(context),
        const SizedBox(width: 8),
        AnymeXShape(
          size: 56,
          color: context.colors.primaryContainer,
          onTap: () => controller.toggleSettings(),
          child: Center(
            child: Icon(
              Icons.tune_rounded,
              size: 20,
              color: context.colors.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopBar(BuildContext context) {
    final currentNum = '${controller.currentChapter.value.number?.round() ?? '-'}';
    final totalNum = controller.chapters.isNotEmpty
        ? '${controller.chapters.last.number?.round() ?? '-'}'
        : '-';
    final chapterLabel =
        '${context.l10n.chapterOfTotal(currentNum, totalNum)} · ${controller.currentChapter.value.title ?? controller.media.title}';
    final isChaptersOpen = controller.showChapters.value;

    return Row(
      children: [
        AnymeXShape(
          size: 48,
          color: context.colors.surfaceContainerHigh,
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
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => controller.toggleChapters(),
                borderRadius: BorderRadius.circular(24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: isChaptersOpen
                        ? context.colors.primaryContainer
                        : context.colors.surfaceContainerHigh,
                    borderRadius:
                        BorderRadius.circular(isChaptersOpen ? 16 : 24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: AnymeXText(
                          chapterLabel,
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
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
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
        AnymeXShape(
          size: 48,
          color: controller.showSettings.value
              ? context.colors.primaryContainer
              : context.colors.surfaceContainerHigh,
          onTap: () => controller.toggleSettings(),
          child: Center(
            child: Icon(
              Icons.tune_rounded,
              size: 20,
              color: controller.showSettings.value
                  ? context.colors.onPrimaryContainer
                  : context.colors.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIconButton(
    BuildContext context, {
    required double width,
    required double height,
    required double radius,
    required Color backgroundColor,
    required Color iconColor,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: SizedBox(
          width: width,
          height: height,
          child: Icon(icon, color: iconColor, size: 20),
        ),
      ),
    );
  }

  Widget _buildMobileChapterPill(BuildContext context) {
    return Expanded(
      child: Material(
        color: context.colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(32),
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: () {
            HapticFeedback.lightImpact();
            controller.toggleChapters();
          },
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.only(left: 22, right: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          controller.currentChapter.value.title ??
                              context.l10n.unknownChapter,
                          size: 16,
                          variant: TextVariant.bold,
                          color: context.colors.onSurface,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          isMarquee: true,
                        ),
                        AnymeXText(
                          controller.media.title,
                          size: 12,
                          color: context.colors.onSurfaceVariant,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: context.colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
