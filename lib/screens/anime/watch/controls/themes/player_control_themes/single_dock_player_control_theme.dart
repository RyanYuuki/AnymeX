import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/themes/setup/player_control_theme.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/player_control_buttons.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/progress_slider.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SingleDockPlayerControlTheme extends PlayerControlTheme {
  SingleDockPlayerControlTheme();

  @override
  String get id => 'default';

  @override
  String get name => 'Default';

  @override
  Widget buildTopControls(BuildContext context, PlayerController controller) {
    return Obx(() {
      final showControls = controller.showControls.value;
      final isLocked = controller.isLocked.value;
      final colors = Theme.of(context).colorScheme;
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
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 14,
                  isDesktop ? 24 : 12,
                  isDesktop ? 24 : 14,
                  0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 24, 8),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(36),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildIconCircle(
                              icon: Icons.chevron_left_rounded,
                              size: 48,
                              background: colors.surfaceContainerHighest,
                              color: colors.onSurface,
                              onTap: () async {
                                final canLeave =
                                    await WatchiumService.confirmAndLeave(
                                        context);
                                if (canLeave && context.mounted) {
                                  Navigator.of(context).maybePop();
                                }
                              },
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
                          color: colors.surfaceContainer.withValues(alpha: 0.9),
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
                    else if (topIds.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(36),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < topIds.length; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              _buildIconCircle(
                                icon: _iconForControl(topIds[i], controller),
                                size: 48,
                                background: Colors.transparent,
                                color: colors.onSurface,
                                onTap: () => triggerPlayerControlAction(
                                    context, controller, topIds[i]),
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
    final settings = Get.find<Settings>();
    return Obx(() {
      final showControls = controller.showControls.value;
      final isLocked = controller.isLocked.value;
      if (isLocked) return const SizedBox.shrink();

      final isPlaying = controller.isPlaying.value;
      final isBuffering = controller.isBuffering.value;
      final skipSeconds = settings.seekDuration;
      final isDesktop = !Platform.isAndroid && !Platform.isIOS;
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
              _buildCenterLabel(
                label: '−$skipSeconds',
                onTap: () => controller.seekTo(
                  controller.currentPosition.value -
                      Duration(seconds: skipSeconds),
                ),
              ),
              SizedBox(width: gap),
              Material(
                color: const Color(0x8C0A1216),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => controller.togglePlayPause(),
                  child: SizedBox(
                    width: isDesktop ? 76 : 64,
                    height: isDesktop ? 76 : 64,
                    child: Center(
                      child: isBuffering
                          ? const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: isDesktop ? 36 : 32,
                            ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: gap),
              _buildCenterLabel(
                label: '+$skipSeconds',
                onTap: () => controller.seekTo(
                  controller.currentPosition.value +
                      Duration(seconds: skipSeconds),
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
      final colors = Theme.of(context).colorScheme;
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
          .where((id) => shouldDisplayPlayerControl(id, controller))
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
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 14,
                  0,
                  isDesktop ? 24 : 14,
                  isDesktop ? 20 : 12,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (skipInterval != null ||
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
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Row(
                                children: [
                                  AnymeXText(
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
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: ProgressSlider(
                                      style: SliderStyle.defaultM3,
                                      activeTrackColor: colors.primary,
                                      inactiveTrackColor:
                                          colors.surfaceContainerHighest,
                                      secondaryActiveTrackColor:
                                          colors.primary.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  AnymeXText(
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
                                  ),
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
                                    isDesktop: isDesktop,
                                  ),
                                ),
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
      );
    });
  }

  Widget _buildScrollableControlsRow(
    BuildContext context,
    PlayerController controller, {
    required List<String> leftIds,
    required List<String> rightIds,
    required bool isDesktop,
  }) {
    bool showLeftFade = false;
    bool showRightFade = false;

    return LayoutBuilder(
      builder: (context, constraints) {
        return StatefulBuilder(
          builder: (context, setFadeState) {
            void updateFades(ScrollMetrics metrics) {
              final nextLeft = metrics.pixels > 2;
              final nextRight = metrics.maxScrollExtent - metrics.pixels > 2;
              if (nextLeft != showLeftFade || nextRight != showRightFade) {
                setFadeState(() {
                  showLeftFade = nextLeft;
                  showRightFade = nextRight;
                });
              }
            }

            final scrollView = NotificationListener<ScrollMetricsNotification>(
              onNotification: (notification) {
                updateFades(notification.metrics);
                return false;
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  updateFades(notification.metrics);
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
                              _buildFlatPillButton(
                                context,
                                controller,
                                leftIds[i],
                                showLabel: isDesktop,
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

            if (!showLeftFade && !showRightFade) {
              return scrollView;
            }

            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                colors: [
                  showLeftFade ? Colors.transparent : Colors.white,
                  Colors.white,
                  Colors.white,
                  showRightFade ? Colors.transparent : Colors.white,
                ],
                stops: const [0.0, 0.06, 0.94, 1.0],
              ).createShader(bounds),
              child: scrollView,
            );
          },
        );
      },
    );
  }

  Widget _buildMoreButton(
    BuildContext context,
    PlayerController controller,
    List<String> popupIds,
  ) {
    final colors = Theme.of(context).colorScheme;
    return AnymeXPopupMenuButton<String>(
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
      child: Container(
        width: 56,
        height: 48,
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.more_horiz_rounded,
          color: colors.onPrimary,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildFlatPillButton(
    BuildContext context,
    PlayerController controller,
    String id, {
    required bool showLabel,
  }) {
    final colors = Theme.of(context).colorScheme;
    final icon = _iconForControl(id, controller);
    final label = _labelForControl(context, id, controller);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => triggerPlayerControlAction(context, controller, id),
        child: Container(
          height: 48,
          padding: EdgeInsets.symmetric(horizontal: showLabel ? 18 : 12),
          alignment: Alignment.center,
          child: Row(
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
    final colors = Theme.of(context).colorScheme;
    final icon = _iconForControl(id, controller);
    final compactText = _compactTextForControl(id, controller);
    final label = _labelForControl(context, id, controller);

    return Material(
      color: colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => triggerPlayerControlAction(context, controller, id),
        child: Container(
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
        ),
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
      _ => id,
    };
  }

  IconData _iconForControl(String id, PlayerController controller) {
    return switch (id) {
      'playlist' => Icons.playlist_play_rounded,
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
    return Material(
      color: background,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: color, size: 22),
        ),
      ),
    );
  }

  Widget _buildCenterIcon({
    required IconData icon,
    required double size,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, color: Colors.white, size: size),
        ),
      ),
    );
  }

  Widget _buildCenterLabel({
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnymeXText(
              label,
              style: const TextStyle(
                fontFamily: 'Linotte',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
