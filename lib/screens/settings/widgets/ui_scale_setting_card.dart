import 'package:anymex/controllers/theme.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_linear_indicator.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex/widgets/common/ui_scale_viewport.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class UiScaleSettingCard extends StatefulWidget {
  final BorderRadius? borderRadius;
  final bool useIosBorder;
  final Color? backgroundColor;

  const UiScaleSettingCard({
    super.key,
    this.borderRadius,
    this.useIosBorder = true,
    this.backgroundColor,
  });

  @override
  State<UiScaleSettingCard> createState() => _UiScaleSettingCardState();
}

class _UiScaleSettingCardState extends State<UiScaleSettingCard> {
  double? _pendingScale;
  double _lastPreviewScale = kUiScaleDefault;

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final colors = context.colors;
        final appliedScale = snapUiScale(themeCtrl.uiScale);
        final selectedScale = snapUiScale(_pendingScale ?? appliedScale);
        final isPreviewing = (selectedScale - appliedScale).abs() > 0.001;

        if (isPreviewing) {
          _lastPreviewScale = selectedScale;
        }

        final relativeScale =
            (_lastPreviewScale / appliedScale).clamp(0.5, 2.0);
        final canReset = (selectedScale - kUiScaleDefault).abs() > 0.001 ||
            (appliedScale - kUiScaleDefault).abs() > 0.001;

        return AnymeXContainer(
          useIosBorder: widget.useIosBorder,
          color: widget.backgroundColor ??
              colors.surfaceContainerHighest.opaque(0.3, iReallyMeanIt: true),
          borderRadius: widget.borderRadius ?? BorderRadius.circular(18),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnymeXShape(
                    size: 36,
                    color: colors.primaryContainer,
                    child: Icon(
                      Icons.aspect_ratio_rounded,
                      size: 18,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText.semiBold(
                          'Interface scale',
                          size: 14.5,
                          color: colors.onSurface,
                        ),
                        AnymeXText(
                          'Resizes cards, spacing, icons, sheets, and text together',
                          size: 11.5,
                          color: colors.onSurfaceVariant,
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnymeXContainer(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    color: colors.primary.opaque(0.14, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    child: AnymeXText.bold(
                      '${uiScalePercent(selectedScale)}%',
                      size: 12.5,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AnymeXSliderM3(
                value: selectedScale,
                min: kUiScaleMin,
                max: kUiScaleMax,
                divisions: ((kUiScaleMax - kUiScaleMin) / kUiScaleStep).round(),
                label: '${uiScalePercent(selectedScale)}%',
                onChanged: (value) {
                  setState(() {
                    _pendingScale = snapUiScale(value);
                  });
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AnymeXText(
                      '${uiScalePercent(kUiScaleMin)}%',
                      size: 11,
                      color: colors.onSurfaceVariant,
                    ),
                    AnymeXText(
                      '${uiScalePercent(kUiScaleDefault)}%',
                      size: 11,
                      color: colors.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
                    ),
                    AnymeXText(
                      '${uiScalePercent(kUiScaleMax)}%',
                      size: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: isPreviewing
                    ? Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AnymeXContainer(
                              padding: const EdgeInsets.all(12),
                              color: colors.surfaceContainer
                                  .opaque(0.45, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AnymeXText.semiBold(
                                    'Live preview (${uiScalePercent(_lastPreviewScale)}%)',
                                    size: 11,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(height: 10),
                                  UiScalePreviewBox(
                                    relativeScale: relativeScale,
                                    fontScale: themeCtrl.fontScale,
                                    ignoreSystemFontScale:
                                        themeCtrl.ignoreSystemFontScale,
                                    child: _UiScaleSampleContent(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: IgnorePointer(
                                    ignoring: !canReset,
                                    child: Opacity(
                                      opacity: canReset ? 1.0 : 0.45,
                                      child: SizedBox(
                                        width: double.infinity,
                                        height: 48,
                                        child: AnymeXContainerButton(
                                          onTap: () {
                                            setState(() {
                                              _pendingScale = kUiScaleDefault;
                                            });
                                          },
                                          color: colors.surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          border: BorderSide.none,
                                          child: AnymeXText.semiBold(
                                            'Reset',
                                            size: 13.5,
                                            color: colors.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 48,
                                    child: AnymeXContainerButton(
                                      onTap: () {
                                        final next = selectedScale;
                                        themeCtrl.setUiScale(next);
                                        setState(() {
                                          _pendingScale = null;
                                        });
                                      },
                                      color: colors.primary,
                                      borderRadius: BorderRadius.circular(24),
                                      border: BorderSide.none,
                                      child: AnymeXText.bold(
                                        'Apply',
                                        size: 13.5,
                                        color: colors.onPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _UiScaleSampleContent extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnymeXContainer(
          padding: const EdgeInsets.all(12),
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          child: Row(
            children: [
              AnymeXContainer(
                width: 44,
                height: 60,
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(10),
                child: Center(
                  child: Icon(
                    Icons.movie_filter_rounded,
                    size: 22,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText.bold(
                      'Sample Anime Title',
                      size: 14,
                      color: colors.onSurface,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 3),
                    AnymeXText(
                      'Episode 12 of 24 • Watching',
                      size: 12,
                      color: colors.onSurfaceVariant,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 6),
                    AnymeXLinearIndicator(
                      value: 0.5,
                      minHeight: 4,
                      color: colors.primary,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnymeXContainer(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                color: colors.primary,
                borderRadius: BorderRadius.circular(999),
                child: AnymeXText.bold(
                  'Play',
                  size: 11.5,
                  color: colors.onPrimary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AnymeXTile.toggle(
          icon: Icons.tune_rounded,
          title: 'Sample setting',
          subtitle: 'Preview of spacing, icons, and text',
          value: true,
          backgroundColor: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          onChanged: (_) {},
        ),
      ],
    );
  }
}
