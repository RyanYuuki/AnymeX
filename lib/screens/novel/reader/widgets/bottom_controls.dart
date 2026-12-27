import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

class NovelBottomControls extends StatelessWidget {
  final NovelReaderController controller;

  const NovelBottomControls({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;

    return Obx(() {
      final isVisible = controller.showControls.value;
      final showFocusBar = !isVisible &&
          (controller.showReadingProgress.value ||
              controller.showBatteryAndTime.value);
      final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
      final leftInset =
          isDesktop && controller.showChapters.value ? paneWidth + 24.0 : 12.0;
      final rightInset = isDesktop &&
              (controller.showSettings.value || controller.showComments.value)
          ? paneWidth + 24.0
          : 12.0;

      return Stack(
        children: [
          if (showFocusBar)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              left: isDesktop && controller.showChapters.value
                  ? paneWidth + 12.0
                  : 0.0,
              right: isDesktop &&
                      (controller.showSettings.value ||
                          controller.showComments.value)
                  ? paneWidth + 12.0
                  : 0.0,
              bottom: 0,
              child: IgnorePointer(
                child: _buildFocusFooter(context),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: isDesktop ? 130 : 270,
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
                        context.colors.surface.opaque(0),
                        context.colors.surface,
                      ],
                      stops: const [0.0, 0.55],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: leftInset,
            right: rightInset,
            bottom: isVisible ? 16 : -280,
            child: SafeArea(
              top: false,
              child: Builder(
                builder: (barContext) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    final box = barContext.findRenderObject() as RenderBox?;
                    final h = box?.hasSize == true ? box!.size.height : 0.0;
                    if (h > 0 &&
                        (h - controller.bottomControlsHeight.value).abs() >
                            1.0) {
                      controller.bottomControlsHeight.value = h;
                    }
                  });
                  return isDesktop
                      ? Center(child: _buildDesktopPill(context))
                      : _buildMobileCard(context);
                },
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildFocusFooter(BuildContext context) {
    final pct = (controller.progress.value.clamp(0.0, 1.0) * 100).toInt();
    final chNum = '${controller.currentChapter.value.number?.round() ?? '-'}';
    final progressValue = controller.pageReaderMode.value
        ? (controller.totalPages.value > 0
            ? (controller.currentPage.value / controller.totalPages.value)
                .clamp(0.0, 1.0)
            : 0.0)
        : controller.progress.value.clamp(0.0, 1.0);

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        32,
        24,
        18 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            context.colors.surface.opaque(0),
            context.colors.surface,
          ],
          stops: const [0.0, 0.55],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (controller.showReadingProgress.value) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 3,
                child: LinearProgressIndicator(
                  value: progressValue,
                  backgroundColor: context.colors.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    context.colors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (controller.showBatteryAndTime.value)
                StreamBuilder<void>(
                  stream: Stream.periodic(const Duration(seconds: 30)),
                  builder: (context, _) => AnymeXText(
                    DateFormat('HH:mm').format(DateTime.now()),
                    size: 12,
                    variant: TextVariant.semiBold,
                    color: context.colors.onSurfaceVariant,
                  ),
                )
              else
                const SizedBox.shrink(),
              if (controller.showReadingProgress.value)
                AnymeXText(
                  'Ch. $chNum · $pct%',
                  size: 12,
                  variant: TextVariant.semiBold,
                  color: context.colors.onSurfaceVariant,
                ),
              if (controller.showBatteryAndTime.value)
                AnymeXText(
                  '100%',
                  size: 12,
                  variant: TextVariant.semiBold,
                  color: context.colors.onSurfaceVariant,
                )
              else
                const SizedBox.shrink(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobileCard(BuildContext context) {
    final currentNum = '${controller.currentChapter.value.number?.round() ?? '-'}';
    final totalNum = controller.chapters.isNotEmpty
        ? '${controller.chapters.last.number?.round() ?? '-'}'
        : '-';
    final pct = (controller.progress.value.clamp(0.0, 1.0) * 100).toInt();
    final progressLabel = controller.pageReaderMode.value
        ? '${controller.currentPage.value}/${controller.totalPages.value}'
        : '$pct% ${context.l10n.read.toLowerCase()}';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(
          color: context.colors.outlineVariant.opaque(0.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (controller.showBatteryAndTime.value)
                  StreamBuilder<void>(
                    stream: Stream.periodic(const Duration(seconds: 30)),
                    builder: (context, _) => AnymeXText(
                      '${DateFormat('HH:mm').format(DateTime.now())} · 100%',
                      size: 12,
                      variant: TextVariant.semiBold,
                      color: context.colors.onSurfaceVariant,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AnymeXText(
                    context.l10n.chapterOfTotal(currentNum, totalNum),
                    size: 12,
                    variant: TextVariant.semiBold,
                    color: context.colors.onPrimaryContainer,
                  ),
                ),
                if (controller.showReadingProgress.value)
                  AnymeXText(
                    progressLabel,
                    size: 12,
                    variant: TextVariant.semiBold,
                    color: context.colors.primary,
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
          if (controller.showReadingProgress.value) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: _buildProgressSlider(context),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _buildChapterNavButton(
                context,
                width: 64,
                height: 56,
                radius: 28,
                icon: Icons.skip_previous_rounded,
                tooltip: context.l10n.previousChapter,
                enabled: controller.canGoPrevious.value,
                isPrimary: false,
                onTap: controller.goToPreviousChapter,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildFontGroup(
                  context,
                  height: 56,
                  outerRadius: 28,
                  innerRadius: 8,
                  badgeWidth: 60,
                  badgeRadius: 18,
                  badgePrimary: true,
                  expandedSides: true,
                ),
              ),
              const SizedBox(width: 8),
              _buildChapterNavButton(
                context,
                width: 64,
                height: 56,
                radius: 28,
                icon: Icons.skip_next_rounded,
                tooltip: context.l10n.nextChapter,
                enabled: controller.canGoNext.value,
                isPrimary: true,
                onTap: controller.goToNextChapter,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopPill(BuildContext context) {
    final pct = (controller.progress.value.clamp(0.0, 1.0) * 100).toInt();
    final progressLabel = controller.pageReaderMode.value
        ? '${controller.currentPage.value}/${controller.totalPages.value}'
        : '$pct%';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(40),
          border: Border.all(
            color: context.colors.outlineVariant.opaque(0.5),
          ),
        ),
        child: Row(
          children: [
            _buildChapterNavButton(
              context,
              width: 56,
              height: 48,
              radius: 24,
              icon: Icons.skip_previous_rounded,
              tooltip: context.l10n.previousChapter,
              enabled: controller.canGoPrevious.value,
              isPrimary: false,
              onTap: controller.goToPreviousChapter,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _buildProgressSlider(context),
              ),
            ),
            if (controller.showReadingProgress.value) ...[
              SizedBox(
                width: 44,
                child: AnymeXText(
                  progressLabel,
                  size: 13,
                  variant: TextVariant.bold,
                  color: context.colors.primary,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 8),
            ],
            _buildFontGroup(
              context,
              height: 48,
              outerRadius: 24,
              innerRadius: 8,
              badgeWidth: 44,
              badgeRadius: 8,
              badgePrimary: false,
              expandedSides: false,
            ),
            const SizedBox(width: 8),
            _buildChapterNavButton(
              context,
              width: 64,
              height: 48,
              radius: 24,
              icon: Icons.skip_next_rounded,
              tooltip: context.l10n.nextChapter,
              enabled: controller.canGoNext.value,
              isPrimary: true,
              onTap: controller.goToNextChapter,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressSlider(BuildContext context) {
    final normalized = controller.pageReaderMode.value
        ? (controller.totalPages.value > 1
            ? ((controller.currentPage.value - 1) /
                    (controller.totalPages.value - 1))
                .clamp(0.0, 1.0)
            : 1.0)
        : controller.progress.value.clamp(0.0, 1.0);

    return AnymeXSliderM3(
      value: normalized,
      showValueIndicator: false,
      onChanged: (value) {
        if (controller.scrollController.hasClients) {
          final maxScroll = controller.scrollController.position.maxScrollExtent;
          controller.scrollController.jumpTo(value * maxScroll);
        }
      },
      onChangeStart: (_) => HapticFeedback.lightImpact(),
      onChangeEnd: (_) => HapticFeedback.lightImpact(),
    );
  }

  Widget _buildChapterNavButton(
    BuildContext context, {
    required double width,
    required double height,
    required double radius,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required bool isPrimary,
    required VoidCallback onTap,
  }) {
    final bgColor = isPrimary && enabled
        ? context.colors.primary
        : context.colors.surfaceContainerHigh;
    final fgColor = !enabled
        ? context.colors.onSurface.opaque(0.38)
        : (isPrimary ? context.colors.onPrimary : context.colors.onSurface);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onTap();
                }
              : null,
          child: SizedBox(
            width: width,
            height: height,
            child: Icon(icon, color: fgColor, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _buildFontGroup(
    BuildContext context, {
    required double height,
    required double outerRadius,
    required double innerRadius,
    required double badgeWidth,
    required double badgeRadius,
    required bool badgePrimary,
    required bool expandedSides,
  }) {
    Widget buildStepButton({
      required String label,
      required String tooltip,
      required BorderRadius radius,
      required VoidCallback onTap,
    }) {
      final btn = Tooltip(
        message: tooltip,
        child: Material(
          color: context.colors.surfaceContainerHigh,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            child: SizedBox(
              width: expandedSides ? null : 48,
              height: height,
              child: Center(
                child: AnymeXText(
                  label,
                  size: 16,
                  variant: TextVariant.bold,
                  color: context.colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      );
      return expandedSides ? Expanded(child: btn) : btn;
    }

    return Row(
      mainAxisSize: expandedSides ? MainAxisSize.max : MainAxisSize.min,
      children: [
        buildStepButton(
          label: 'A−',
          tooltip: context.l10n.decreaseFontSize,
          radius: BorderRadius.only(
            topLeft: Radius.circular(outerRadius),
            bottomLeft: Radius.circular(outerRadius),
            topRight: Radius.circular(innerRadius),
            bottomRight: Radius.circular(innerRadius),
          ),
          onTap: controller.decreaseFontSize,
        ),
        const SizedBox(width: 3),
        Material(
          color: badgePrimary
              ? context.colors.primary
              : context.colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(badgeRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(badgeRadius),
            onTap: () {
              HapticFeedback.lightImpact();
              controller.toggleSettings();
            },
            child: SizedBox(
              width: badgeWidth,
              height: height,
              child: Center(
                child: AnymeXText(
                  '${controller.fontSize.value.toInt()}',
                  size: badgePrimary ? 18 : 15,
                  variant: TextVariant.bold,
                  color: badgePrimary
                      ? context.colors.onPrimary
                      : context.colors.primary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 3),
        buildStepButton(
          label: 'A+',
          tooltip: context.l10n.increaseFontSize,
          radius: BorderRadius.only(
            topLeft: Radius.circular(innerRadius),
            bottomLeft: Radius.circular(innerRadius),
            topRight: Radius.circular(outerRadius),
            bottomRight: Radius.circular(outerRadius),
          ),
          onTap: controller.increaseFontSize,
        ),
      ],
    );
  }
}
