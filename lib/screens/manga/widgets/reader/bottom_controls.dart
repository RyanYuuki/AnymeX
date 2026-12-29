import 'dart:ui';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ReaderBottomControls extends StatelessWidget {
  final ReaderController controller;
  final bool isIos;

  const ReaderBottomControls({
    super.key,
    required this.controller,
    this.isIos = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final bottomInset =
        MediaQuery.paddingOf(context).bottom + (isDesktop ? 12 : 16);

    return Obx(() {
      final show = controller.showControls.value &&
          !controller.showAutoScrollControls.value;
      final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
      final leftInset =
          isDesktop && controller.showChapters.value ? paneWidth + 24.0 : 12.0;
      final rightInset = isDesktop &&
              (controller.showSettings.value || controller.showComments.value)
          ? paneWidth + 24.0
          : 12.0;

      return AnimatedPositioned(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        bottom: show ? bottomInset : -220,
        left: leftInset,
        right: rightInset,
        child: IgnorePointer(
          ignoring: !show,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: show ? 1.0 : 0.0,
            child: Builder(
              builder: (barContext) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final box = barContext.findRenderObject() as RenderBox?;
                  final h = box?.hasSize == true ? box!.size.height : 0.0;
                  if (h > 0 &&
                      (h - controller.bottomControlsHeight.value).abs() > 1.0) {
                    controller.bottomControlsHeight.value = h;
                  }
                });
                return Obx(() => isDesktop
                    ? _buildDesktopBar(context)
                    : _buildMobileCard(context));
              },
            ),
          ),
        ),
      );
    });
  }

  Widget _buildDesktopBar(BuildContext context) {
    final radius = isIos ? 32.0 : 40.0;
    final buttonRadius = isIos ? 24.0 : 16.0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: _buildSurface(
          context,
          radius: radius,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              _buildChapterButton(
                context,
                width: 56,
                height: 48,
                radius: 24,
                isNext: false,
              ),
              const SizedBox(width: 8),
              Expanded(child: _buildSliderSection(context)),
              const SizedBox(width: 8),
              _buildAutoScrollButton(
                context,
                height: 48,
                radius: buttonRadius,
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              const SizedBox(width: 8),
              _buildChapterButton(
                context,
                width: 64,
                height: 48,
                radius: 24,
                isNext: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileCard(BuildContext context) {
    final radius = isIos ? 30.0 : 36.0;
    final autoScrollRadius = isIos ? 28.0 : 18.0;

    return _buildSurface(
      context,
      radius: radius,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSliderSection(context),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildChapterButton(
                context,
                width: 72,
                height: 56,
                radius: 28,
                isNext: false,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildAutoScrollButton(
                  context,
                  height: 56,
                  radius: autoScrollRadius,
                ),
              ),
              const SizedBox(width: 8),
              _buildChapterButton(
                context,
                width: 72,
                height: 56,
                radius: 28,
                isNext: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSurface(
    BuildContext context, {
    required double radius,
    required EdgeInsetsGeometry padding,
    required Widget child,
  }) {
    final decoration = BoxDecoration(
      color: isIos
          ? context.colors.surfaceContainer.opaque(0.55)
          : context.colors.surfaceContainer,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isIos
            ? context.colors.onSurface.opaque(0.16)
            : context.colors.outlineVariant.opaque(0.5),
      ),
    );

    if (!isIos) {
      return Container(
        padding: padding,
        decoration: decoration,
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: decoration,
          child: child,
        ),
      ),
    );
  }

  Widget _buildSliderSection(BuildContext context) {
    if (controller.loadingState.value != LoadingState.loaded ||
        controller.pageList.isEmpty) {
      return SizedBox(
        height: 40,
        child: Center(
          child: AnymeXText(
            context.l10n.labelLoading,
            size: 13,
            color: context.colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final maxVal = controller.pageList.length.toDouble();
    final curVal =
        controller.currentPageIndex.value.toDouble().clamp(1.0, maxVal);

    return AnymeXSliderM3(
      value: curVal,
      label: controller.currentPageIndex.value.toString(),
      min: 1,
      max: maxVal,
      divisions: controller.pageList.length > 1
          ? controller.pageList.length - 1
          : 1,
      onChanged: (value) {
        controller.currentPageIndex.value = value.toInt();
        controller.navigateToPage(value.toInt() - 1);
      },
    );
  }

  Widget _buildChapterButton(
    BuildContext context, {
    required double width,
    required double height,
    required double radius,
    required bool isNext,
  }) {
    final enabled =
        isNext ? controller.canGoNext.value : controller.canGoPrev.value;
    final bgColor = isNext
        ? context.colors.primary
        : (isIos
            ? context.colors.surface.opaque(0.45)
            : context.colors.surfaceContainerHigh);
    final fgColor =
        isNext ? context.colors.onPrimary : context.colors.onSurface;
    final icon = isIos
        ? (isNext
            ? CupertinoIcons.chevron_right
            : CupertinoIcons.chevron_left)
        : (isNext
            ? Icons.skip_next_rounded
            : Icons.skip_previous_rounded);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? () => controller.chapterNavigator(isNext) : null,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: enabled ? bgColor : bgColor.opaque(0.35),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Icon(
            icon,
            color: enabled ? fgColor : fgColor.opaque(0.4),
            size: isIos ? 18 : 22,
          ),
        ),
      ),
    );
  }

  Widget _buildAutoScrollButton(
    BuildContext context, {
    required double height,
    required double radius,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) {
    final bg = isIos
        ? context.colors.primaryContainer.opaque(0.78)
        : context.colors.primaryContainer;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: controller.startAutoScrollMode,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isIos
                    ? CupertinoIcons.play_fill
                    : Icons.play_arrow_rounded,
                size: isIos ? 16 : 20,
                color: context.colors.onPrimaryContainer,
              ),
              const SizedBox(width: 8),
              AnymeXText(
                context.l10n.autoScroll,
                size: 14,
                variant: TextVariant.bold,
                color: context.colors.onPrimaryContainer,
                maxLines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
