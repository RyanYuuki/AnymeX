import 'dart:io';

import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/themes/setup/player_control_theme.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/player_control_buttons.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/progress_slider.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/speed_popup.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:anymex/utils/theme_extensions.dart';

class SingleDockPlayerControlTheme extends PlayerControlTheme {
  SingleDockPlayerControlTheme();

  static final RxBool showBottomDockBackground = true.obs;

  @override
  String get id => 'default';

  @override
  String get name => 'Default';

  @override
  Widget buildTopControls(BuildContext context, PlayerController controller) {
    return Obx(() {
      final showControls = controller.showControls.value;
      final isLocked = controller.isLocked.value;
      final colors = context.colors;
      final isDesktop = !Platform.isAndroid && !Platform.isIOS;
      final decodedConfig = readPlayerControlConfig();
      final topIds = resolvePlayerTopButtonIds(decodedConfig)
          .where((id) => shouldDisplayPlayerControl(id, controller))
          .toList();

      return IgnorePointer(
        ignoring: !showControls,
        child: AnimatedSlide(
          offset: showControls ? Offset.zero : const Offset(0, -1),
          duration: controller.overlayAnimationDuration(350),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: showControls ? 1.0 : 0.0,
            duration: controller.overlayAnimationDuration(260),
            curve: Curves.easeOut,
            child: SafeArea(
              bottom: false,
              left: false,
              right: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 20,
                  isDesktop ? 14 : 8,
                  isDesktop ? 24 : 20,
                  0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 24, 8),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.opaque(0.9, iReallyMeanIt: true),
                          borderRadius: BorderRadius.circular(36),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            M3EShapeContainer(
                              kind: getAppAccentShapeKind(),
                              width: 48,
                              height: 48,
                              color: colors.surfaceContainerHighest,
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  onTap: () async {
                                    final canLeave =
                                        await WatchiumService.confirmAndLeave(
                                            context);
                                    if (canLeave && context.mounted) {
                                      Navigator.of(context).maybePop();
                                    }
                                  },
                                  child: Center(
                                    child: Icon(
                                      Icons.chevron_left_rounded,
                                      size: 24,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Flexible(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnymeXText(
                                    controller.currentEpisode.value.title ??
                                        controller.anilistData.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Linotte',
                                      fontSize: isDesktop ? 18 : 15,
                                      fontWeight: FontWeight.w700,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  AnymeXText(
                                    '${controller.anilistData.title} · Ep ${controller.currentEpisode.value.number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Linotte',
                                      fontSize: isDesktop ? 13 : 11.5,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (isLocked)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.opaque(0.9, iReallyMeanIt: true),
                          borderRadius: BorderRadius.circular(36),
                        ),
                        child: _buildIconCircle(
                          icon: Icons.lock_open_rounded,
                          size: 48,
                          background: colors.primary,
                          color: colors.onPrimary,
                          onTap: () => controller.isLocked.value = false,
                        ),
                      )
                    else if (topIds.isNotEmpty || isDesktop)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.opaque(0.9, iReallyMeanIt: true),
                          borderRadius: BorderRadius.circular(36),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < topIds.length; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              if (topIds[i] == 'autoplay_next')
                                Obx(() => Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: autoPlayButton(
                                        enabled: controller
                                            .settings.autoPlayNextEpisode,
                                        tooltip:
                                            context.l10n.autoPlayNextEpisode,
                                        onTap: () => triggerPlayerControlAction(
                                            context, controller, topIds[i]),
                                      ),
                                    ))
                              else
                                _buildIconCircle(
                                  icon: _iconForControl(topIds[i], controller),
                                  size: 48,
                                  background: Colors.transparent,
                                  color: colors.onSurface,
                                  onTap: () => triggerPlayerControlAction(
                                      context, controller, topIds[i]),
                                ),
                            ],
                            if (isDesktop) ...[
                              if (topIds.isNotEmpty) const SizedBox(width: 4),
                              ValueListenableBuilder<bool>(
                                valueListenable: AnymeXTitleBar.isFullScreen,
                                builder: (context, isFullScreen, _) =>
                                    _buildIconCircle(
                                  icon: isFullScreen
                                      ? Icons.fullscreen_exit_rounded
                                      : Icons.fullscreen_rounded,
                                  size: 48,
                                  background: Colors.transparent,
                                  color: colors.onSurface,
                                  onTap: controller.toggleFullScreen,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget buildCenterControls(BuildContext context, PlayerController controller) {
    return Obx(() {
      final showControls = controller.showControls.value;
      final isLocked = controller.isLocked.value;
      if (isLocked) return const SizedBox.shrink();

      final isPlaying = controller.isPlaying.value;
      final isBuffering = controller.isBuffering.value;
      final isDesktop = !Platform.isAndroid && !Platform.isIOS;
      final colors = Theme.of(context).colorScheme;
      final gap = isDesktop ? 32.0 : 20.0;

      return IgnorePointer(
        ignoring: !showControls,
        child: AnimatedOpacity(
          opacity: showControls ? 1.0 : 0.0,
          duration: controller.overlayAnimationDuration(260),
          curve: Curves.easeOut,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildCenterIcon(
                icon: Icons.skip_previous_rounded,
                size: 28,
                onTap: () => controller.navigator(false),
              ),
              SizedBox(width: gap),
              M3EShapeContainer(
                kind: getAppAccentShapeKind(),
                width: isDesktop ? 76 : 64,
                height: isDesktop ? 76 : 64,
                color: colors.primary,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => controller.togglePlayPause(),
                    child: Center(
                      child: isBuffering
                          ? SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: colors.onPrimary,
                              ),
                            )
                          : Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: colors.onPrimary,
                              size: isDesktop ? 36 : 32,
                            ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: gap),
              _buildCenterIcon(
                icon: Icons.skip_next_rounded,
                size: 28,
                onTap: () => controller.navigator(true),
              ),
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget buildBottomControls(BuildContext context, PlayerController controller) {
    return Obx(() {
      if (controller.isLocked.value) return const SizedBox.shrink();

      final showControls = controller.showControls.value;
      final skipInterval = controller.currentSkipInterval.value;
      final isVisible = showControls || skipInterval != null;
      final colors = context.colors;
      final isDesktop = !Platform.isAndroid && !Platform.isIOS;
      final decodedConfig = readPlayerControlConfig();
      final buttonConfigs =
          Map<String, dynamic>.from(decodedConfig['buttonConfigs'] ?? {});
      bool isBtnVisible(String id) =>
          (buttonConfigs[id]?['visible'] as bool?) ?? true;

      final leftIds =
          List<String>.from(decodedConfig['leftButtonIds'] ?? [])
              .where((id) =>
                  isBtnVisible(id) &&
                  shouldDisplayPlayerControl(id, controller))
              .toList();
      final rightIds =
          List<String>.from(decodedConfig['rightButtonIds'] ?? [])
              .where((id) =>
                  isBtnVisible(id) &&
                  shouldDisplayPlayerControl(id, controller))
              .toList();
      final popupIds = resolvePlayerPopupButtonIds(decodedConfig)
          .where((id) =>
              isBtnVisible(id) && shouldDisplayPlayerControl(id, controller))
          .toList();

      final inWatchTogetherRoom = Get.isRegistered<WatchiumService>() &&
          Get.find<WatchiumService>().inRoom.value;
      final watchTogetherPresent = leftIds.contains('watch_together') ||
          rightIds.contains('watch_together') ||
          popupIds.contains('watch_together');
      if (inWatchTogetherRoom &&
          !watchTogetherPresent &&
          shouldDisplayPlayerControl('watch_together', controller)) {
        rightIds.add('watch_together');
      }

      return IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedSlide(
          offset: isVisible ? Offset.zero : const Offset(0, 1),
          duration: controller.overlayAnimationDuration(350),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: isVisible ? 1.0 : 0.0,
            duration: controller.overlayAnimationDuration(260),
            curve: Curves.easeOut,
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 20,
                  0,
                  isDesktop ? 24 : 20,
                  isDesktop ? 20 : 12,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                    if (showControls ||
                        skipInterval != null ||
                        controller.isAutoSkipCountdownActive)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Material(
                          color: colors.tertiary,
                          borderRadius: BorderRadius.circular(24),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: controller.performSkipAction,
                            child: Container(
                              height: 48,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 22),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnymeXText(
                                    controller.skipButtonLabel,
                                    style: TextStyle(
                                      fontFamily: 'Linotte',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: colors.onTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (showControls)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        decoration: showBottomDockBackground.value
                            ? BoxDecoration(
                                color: colors.surfaceContainer
                                    .opaque(0.9, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(32),
                              )
                            : null,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Row(
                                children: [
                                  Obx(() => AnymeXText(
                                        controller.formattedCurrentPosition,
                                        style: TextStyle(
                                          fontFamily: 'Linotte',
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: colors.onSurface,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      )),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: ProgressSlider(
                                      style: SliderStyle.defaultM3,
                                      activeTrackColor: colors.primary,
                                      inactiveTrackColor:
                                          colors.surfaceContainerHighest,
                                      secondaryActiveTrackColor:
                                          colors.primary.opaque(0.35, iReallyMeanIt: true),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Obx(() => AnymeXText(
                                        controller.formattedEpisodeDuration,
                                        style: TextStyle(
                                          fontFamily: 'Linotte',
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: colors.onSurfaceVariant,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      )),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildScrollableControlsRow(
                                    context,
                                    controller,
                                    leftIds: leftIds,
                                    rightIds: rightIds,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                _buildDockBackgroundToggle(context),
                                if (popupIds.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  _buildMoreButton(
                                    context,
                                    controller,
                                    popupIds,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildScrollableControlsRow(
    BuildContext context,
    PlayerController controller, {
    required List<String> leftIds,
    required List<String> rightIds,
  }) {
    final fadeState = ValueNotifier<({bool left, bool right})>(
      (left: false, right: false),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final scrollView = NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            final nextLeft = metrics.pixels > 2;
            final nextRight = metrics.maxScrollExtent - metrics.pixels > 2;
            if (nextLeft != fadeState.value.left ||
                nextRight != fadeState.value.right) {
              fadeState.value = (left: nextLeft, right: nextRight);
            }
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              final metrics = notification.metrics;
              final nextLeft = metrics.pixels > 2;
              final nextRight = metrics.maxScrollExtent - metrics.pixels > 2;
              if (nextLeft != fadeState.value.left ||
                  nextRight != fadeState.value.right) {
                fadeState.value = (left: nextLeft, right: nextRight);
              }
              return false;
            },
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < leftIds.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          _buildFilledPillButton(
                            context,
                            controller,
                            leftIds[i],
                            showLabel: false,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(width: 12),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < rightIds.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          _buildFilledPillButton(
                            context,
                            controller,
                            rightIds[i],
                            showLabel: i < 4,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        return RepaintBoundary(
          child: ValueListenableBuilder<({bool left, bool right})>(
            valueListenable: fadeState,
            child: scrollView,
            builder: (context, fade, child) => ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                colors: [
                  fade.left ? Colors.transparent : Colors.white,
                  Colors.white,
                  Colors.white,
                  fade.right ? Colors.transparent : Colors.white,
                ],
                stops: const [0.0, 0.06, 0.94, 1.0],
              ).createShader(bounds),
              child: child,
            ),
          ),
        );
      },
    );
  }

  void _cyclePlaybackSpeed(PlayerController controller) {
    final presets = loadPlaybackSpeedPresets();
    if (presets.isEmpty) return;
    final current = controller.playbackSpeed.value;
    final idx = presets.indexWhere((s) => (s - current).abs() < 0.01);
    final next = idx >= 0
        ? presets[(idx + 1) % presets.length]
        : presets.firstWhere(
            (s) => s > current,
            orElse: () => presets.first,
          );
    controller.setRate(next);
  }

  Widget _wrapSpringPress(Widget Function(ValueNotifier<bool> pressed) builder) {
    final pressed = ValueNotifier<bool>(false);
    return ValueListenableBuilder<bool>(
      valueListenable: pressed,
      builder: (context, isPressed, _) => AnimatedScale(
        scale: isPressed ? 0.90 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        child: builder(pressed),
      ),
    );
  }

  Widget _buildDockBackgroundToggle(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Obx(() {
      final enabled = showBottomDockBackground.value;
      return _wrapSpringPress(
        (pressed) => Material(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onHighlightChanged: (active) => pressed.value = active,
            onTap: () => showBottomDockBackground.value =
                !showBottomDockBackground.value,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                enabled ? Icons.layers_rounded : Icons.layers_clear_rounded,
                size: 22,
                color: colors.onSurface,
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildMoreButton(
    BuildContext context,
    PlayerController controller,
    List<String> popupIds,
  ) {
    final colors = context.colors;
    return _wrapSpringPress(
      (pressed) => Listener(
        onPointerDown: (_) => pressed.value = true,
        onPointerUp: (_) => pressed.value = false,
        onPointerCancel: (_) => pressed.value = false,
        child: AnymeXPopupMenuButton<String>(
          items: [
            for (final id in popupIds)
              AnymeXMenuItem<String>(
                value: id,
                title: _labelForControl(context, id, controller),
                leadingIcon: _iconForControl(id, controller),
              ),
          ],
          onSelected: (id) {
            if (id != null) {
              triggerPlayerControlAction(context, controller, id);
            }
          },
          child: AnymeXShape(
            size: 48,
            color: colors.primary,
            child: Center(
              child: Icon(
                Icons.more_horiz_rounded,
                color: colors.onPrimary,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilledPillButton(
    BuildContext context,
    PlayerController controller,
    String id, {
    required bool showLabel,
  }) {
    final colors = context.colors;
    final isSpeed = id == 'speed';

    return _wrapSpringPress(
      (pressed) => Material(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHighlightChanged: (active) => pressed.value = active,
          onTap: () {
            if (isSpeed) {
              _cyclePlaybackSpeed(controller);
            } else {
              triggerPlayerControlAction(context, controller, id);
            }
          },
          onLongPress: isSpeed
              ? () => controller.isSpeedPaneOpened.value =
                  !controller.isSpeedPaneOpened.value
              : null,
          child: id == 'autoplay_next'
              ? Obx(() {
                  final toggle = autoPlayButton(
                    enabled: controller.settings.autoPlayNextEpisode,
                    onTap: () =>
                        triggerPlayerControlAction(context, controller, id),
                    width: showLabel ? 36 : 42,
                    height: showLabel ? 20 : 24,
                  );
                  if (!showLabel) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: toggle,
                    );
                  }
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      toggle,
                      const SizedBox(width: 8),
                      AnymeXText(
                        _labelForControl(context, id, controller),
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  );
                })
              : (id == 'speed' ||
                      id == 'source' ||
                      id == 'orientation' ||
                      (id == 'watch_together' &&
                          Get.isRegistered<WatchiumService>()))
                  ? Obx(() {
                      final icon = _iconForControl(id, controller);
                      final compactText =
                          _compactTextForControl(id, controller);
                      final label = _labelForControl(context, id, controller);
                      return _buildPillContent(
                        colors: colors,
                        icon: icon,
                        compactText: compactText,
                        label: label,
                        showLabel: showLabel,
                      );
                    })
                  : _buildPillContent(
                      colors: colors,
                      icon: _iconForControl(id, controller),
                      compactText: _compactTextForControl(id, controller),
                      label: _labelForControl(context, id, controller),
                      showLabel: showLabel,
                    ),
        ),
      ),
    );
  }

  Widget _buildPillContent({
    required ColorScheme colors,
    required IconData icon,
    required String? compactText,
    required String label,
    required bool showLabel,
  }) {
    return Container(
      height: 48,
      padding: EdgeInsets.symmetric(
        horizontal: showLabel || compactText != null ? 16 : 14,
      ),
      alignment: Alignment.center,
      child: compactText != null
          ? AnymeXText(
              compactText,
              style: TextStyle(
                fontFamily: 'Linotte',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: colors.onSurface),
                if (showLabel) ...[
                  const SizedBox(width: 8),
                  AnymeXText(
                    label,
                    style: TextStyle(
                      fontFamily: 'Linotte',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  String _qualityTag(PlayerController controller) {
    final rawQuality = controller.selectedVideo.value?.quality ?? '';
    final match = RegExp(
      r'(\d{3,4}p|4k|2k)',
      caseSensitive: false,
    ).firstMatch(rawQuality);
    if (match != null) {
      final token = match.group(1)!;
      if (token.toLowerCase() == '4k' || token.toLowerCase() == '2k') {
        return token.toUpperCase();
      }
      return token.toLowerCase();
    }
    final height = controller.videoHeight.value;
    if (height != null && height > 0) {
      return '${height}p';
    }
    final trimmed = rawQuality.trim();
    if (trimmed.isNotEmpty && trimmed.length <= 8) {
      return trimmed;
    }
    return 'Auto';
  }

  String? _compactTextForControl(String id, PlayerController controller) {
    if (id == 'speed') {
      final speed = controller.playbackSpeed.value;
      final formatted = speed == speed.roundToDouble()
          ? speed.toInt().toString()
          : speed.toString();
      return '$formatted×';
    }
    if (id == 'source') {
      return _qualityTag(controller);
    }
    return null;
  }

  String _labelForControl(
    BuildContext context,
    String id,
    PlayerController controller,
  ) {
    return switch (id) {
      'playlist' => context.l10n.playlist,
      'screenshot' => context.l10n.screenshot,
      'comments' => context.l10n.comments,
      'chapters' => context.l10n.chapters,
      'shaders' => context.l10n.shadersLabel,
      'source' => '${context.l10n.playerQuality} (${_qualityTag(controller)})',
      'tracks' => context.l10n.playerSubtitles,
      'audio' => context.l10n.audio,
      'sync_subs' => context.l10n.syncSubtitles,
      'speed' => context.l10n.playerSpeed,
      'orientation' => controller.isOrientationLocked.value
          ? context.l10n.unlockOrientation
          : context.l10n.lockOrientation,
      'aspect_ratio' => context.l10n.aspectRatio,
      'external_player' => context.l10n.externalPlayer,
      'watch_together' => context.l10n.watchTogether,
      'cast' => context.l10n.castToDevice,
      'lock' => context.l10n.lockControls,
      'pip' => context.l10n.pictureInPicture,
      'airplay' => 'AirPlay',
      'settings' => context.l10n.labelSettings,
      'autoplay_next' => context.l10n.autoPlayNextEpisode,
      _ => id,
    };
  }

  IconData _iconForControl(String id, PlayerController controller) {
    return switch (id) {
      'playlist' => Icons.playlist_play_rounded,
      'screenshot' => Icons.photo_camera_rounded,
      'comments' => Icons.forum_rounded,
      'chapters' => Icons.bookmarks_rounded,
      'shaders' => Icons.tune_rounded,
      'source' => Icons.high_quality_rounded,
      'tracks' => Icons.subtitles_rounded,
      'audio' => Icons.volume_up_rounded,
      'sync_subs' => Icons.sync_rounded,
      'speed' => Icons.speed_rounded,
      'orientation' => controller.isOrientationLocked.value
          ? Icons.screen_lock_rotation_rounded
          : Icons.screen_rotation_rounded,
      'aspect_ratio' => Icons.fit_screen_rounded,
      'external_player' => Icons.launch_rounded,
      'watch_together' =>
        Get.isRegistered<WatchiumService>() &&
                Get.find<WatchiumService>().inRoom.value
            ? Icons.people_rounded
            : Icons.people_outline_rounded,
      'cast' => Icons.cast_rounded,
      'lock' => Icons.lock_rounded,
      'pip' => Icons.picture_in_picture_rounded,
      'airplay' => Icons.airplay_rounded,
      'settings' => Icons.settings_rounded,
      'autoplay_next' => controller.settings.autoPlayNextEpisode
          ? Icons.play_circle_filled_rounded
          : Icons.play_circle_outline_rounded,
      _ => Icons.more_horiz_rounded,
    };
  }

  Widget _buildIconCircle({
    required IconData icon,
    required double size,
    required Color background,
    required Color color,
    required VoidCallback onTap,
  }) {
    return _wrapSpringPress(
      (pressed) => Material(
        color: background,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHighlightChanged: (active) => pressed.value = active,
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: color, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _buildCenterIcon({
    required IconData icon,
    required double size,
    required VoidCallback onTap,
  }) {
    return _wrapSpringPress(
      (pressed) => Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHighlightChanged: (active) => pressed.value = active,
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, color: Colors.white, size: size),
          ),
        ),
      ),
    );
  }
}
