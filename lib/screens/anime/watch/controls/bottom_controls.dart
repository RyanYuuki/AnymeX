import 'dart:io';

import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controller/server_preference_helper.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/control_button.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/player_control_buttons.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/progress_slider.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_downloads_panel.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/source_selector.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:get/get.dart';

class BottomControls extends StatelessWidget {
  const BottomControls({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<PlayerController>();
    final isDesktop = !Platform.isAndroid && !Platform.isIOS;

    return Obx(() {
      if (controller.isLocked.value) {
        if (!controller.showControls.value) {
          return const SizedBox.shrink();
        }
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.8),
              ],
            ),
          ),
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 32 : 20,
                vertical: isDesktop ? 24 : 8,
              ),
              child: IgnorePointer(
                ignoring: true,
                child: Opacity(
                  opacity: 0.7,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
                    child: const ProgressSlider(),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      final showControls = controller.showControls.value;
      final inSkipSegment = controller.currentSkipInterval.value != null;
      final bottomBarVisible = showControls || inSkipSegment;

      return IgnorePointer(
        ignoring: !bottomBarVisible,
        child: AnimatedSlide(
          offset: bottomBarVisible ? Offset.zero : const Offset(0, 1),
          duration: controller.overlayAnimationDuration(400),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: bottomBarVisible ? 1.0 : 0.0,
            duration: controller.overlayAnimationDuration(300),
            curve: Curves.easeOut,
            child: showControls
                ? _buildFullBar(context, isDesktop)
                : _buildStandaloneSkip(context, isDesktop),
          ),
        ),
      );
    });
  }

  Widget _buildStandaloneSkip(BuildContext context, bool isDesktop) {
    final horizontal = isDesktop ? 32.0 : 20.0;
    final vertical = isDesktop ? 24.0 : 8.0;
    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: horizontal + 20,
            bottom: vertical + 5,
            child: _buildSkipButton(context),
          ),
        ],
      ),
    );
  }

  Widget _buildFullBar(BuildContext context, bool isDesktop) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.8),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 32 : 20,
            vertical: isDesktop ? 24 : 8,
          ),
          child: _buildLayout(context),
        ),
      ),
    );
  }

  Widget _buildSkipButton(BuildContext context) {
    final controller = Get.find<PlayerController>();
    final theme = context.theme;
    final isDark = theme.brightness == Brightness.dark;

    return Obx(() {
      final isCountdownActive = controller.isAutoSkipCountdownActive;
      final interval = controller.currentSkipInterval.value;
      final inSegment = interval != null || isCountdownActive;
      final progress = isCountdownActive
          ? 1.0 -
              (controller.autoSkipCountdownRemaining.value /
                  PlayerController.autoSkipCountdownSeconds)
          : 0.0;

      return Material(
        borderRadius: BorderRadius.circular(16),
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap:
              controller.isLocked.value ? null : controller.performSkipAction,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? theme.colorScheme.surfaceContainer.withValues(alpha: 0.6)
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? theme.colorScheme.outline
                    : theme.colorScheme.outline.opaque(0.5),
                width: 0.5,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isCountdownActive)
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      duration: const Duration(milliseconds: 1000),
                      curve: Curves.linear,
                      tween: Tween<double>(begin: 0.0, end: progress),
                      builder: (context, value, child) {
                        return FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: value,
                          child: Container(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (inSegment)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            isCountdownActive
                                ? Icons.close_rounded
                                : Icons.skip_next_rounded,
                            color: controller.isLocked.value
                                ? theme.colorScheme.onSurface.opaque(0.4)
                                : theme.colorScheme.onSurface,
                            size: 20,
                          ),
                        ),
                      AnymeXText(
                        controller.skipButtonLabel,
                        variant: TextVariant.semiBold,
                        color: controller.isLocked.value
                            ? theme.colorScheme.onSurface.opaque(0.4)
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildLayout(BuildContext context) {
    final controller = Get.find<PlayerController>();
    final theme = context.theme;
    final isDark = theme.brightness == Brightness.dark;

    final Map<String, dynamic> decodedConfig = readPlayerControlConfig();

    final List<String> leftButtonIds =
        List<String>.from(decodedConfig['leftButtonIds'] ?? []);
    final List<String> rightButtonIds =
        List<String>.from(decodedConfig['rightButtonIds'] ?? []);
    final Map<String, dynamic> buttonConfigs =
        Map<String, dynamic>.from(decodedConfig['buttonConfigs'] ?? {});
    bool isVisible(String id) =>
        (buttonConfigs[id]?['visible'] as bool?) ?? true;

    final Map<String, Widget> buttonWidgets =
        buildPlayerControlButtonMap(context, controller);

    List<Widget> buildButtonList(List<String> ids) {
      final regularButtons = <Widget>[];
      final compactButtons = <Widget>[];

      for (var id in ids) {
        if (!isVisible(id)) continue;
        if (!shouldDisplayPlayerControl(id, controller)) {
          continue;
        }

        final widget = buttonWidgets[id];
        if (widget != null) {
          if (id == 'orientation' ||
              id == 'watch_together' ||
              (widget is ControlButton && widget.compact)) {
            compactButtons.add(widget);
          } else {
            regularButtons.add(widget);
          }
        }
      }

      if (compactButtons.isNotEmpty) {
        regularButtons.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? theme.colorScheme.surfaceVariant.opaque(0.2)
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? theme.colorScheme.outline.opaque(0.15)
                    : theme.colorScheme.outline.opaque(0.3),
                width: 0.5,
              ),
            ),
            child:
                Row(mainAxisSize: MainAxisSize.min, children: compactButtons),
          ),
        );
      }
      return regularButtons;
    }

    final leftButtons = buildButtonList(leftButtonIds);
    final rightButtons = buildButtonList(rightButtonIds);

    if (controller.isTorrentStream.value &&
        !leftButtonIds.contains('torrent') &&
        !rightButtonIds.contains('torrent')) {
      final torrentBtn = buttonWidgets['torrent'];
      if (torrentBtn != null) {
        if (leftButtons.isNotEmpty) {
          leftButtons.insert(1.clamp(0, leftButtons.length), torrentBtn);
        } else {
          leftButtons.add(torrentBtn);
        }
      }
    }

    final inWatchTogetherRoom = Get.isRegistered<WatchiumService>() &&
        Get.find<WatchiumService>().inRoom.value;
    final watchTogetherPresent = (leftButtonIds.contains('watch_together') &&
            isVisible('watch_together')) ||
        (rightButtonIds.contains('watch_together') &&
            isVisible('watch_together'));
    if (inWatchTogetherRoom && !watchTogetherPresent) {
      final watchTogetherBtn = buttonWidgets['watch_together'];
      if (watchTogetherBtn != null &&
          shouldDisplayPlayerControl('watch_together', controller)) {
        rightButtons.add(watchTogetherBtn);
      }
    }

    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;

    if (isPortrait) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 20, 5),
            child: Align(
              alignment: Alignment.centerRight,
              child: _buildSkipButton(context),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
            child: const ProgressSlider(),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.toggleTimestampMode,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? theme.colorScheme.surfaceVariant.opaque(0.3)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? theme.colorScheme.outline.opaque(0.2)
                            : theme.colorScheme.outline.opaque(0.4),
                        width: 0.5,
                      ),
                    ),
                    child: Obx(() => AnymeXText(
                          controller.formattedPlaybackTime,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        )),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? theme.colorScheme.surfaceVariant.opaque(0.3)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? theme.colorScheme.outline.opaque(0.2)
                          : theme.colorScheme.outline.opaque(0.4),
                      width: 0.5,
                    ),
                  ),
                  child: Obx(() => AnymeXText(
                        controller.formattedEpisodeDuration,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ...leftButtons,
                  const SizedBox(width: 8),
                  _PlayerProviderButton(controller: controller),
                  const SizedBox(width: 8),
                  _PlayerServerButton(controller: controller),
                  if (leftButtons.isNotEmpty && rightButtons.isNotEmpty)
                    const SizedBox(width: 16),
                  ...rightButtons,
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 20, 5),
          child: Align(
            alignment: Alignment.centerRight,
            child: _buildSkipButton(context),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
          child: const ProgressSlider(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Row(
            children: [
              Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: controller.toggleTimestampMode,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? theme.colorScheme.surfaceVariant.opaque(0.3)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? theme.colorScheme.outline.opaque(0.2)
                              : theme.colorScheme.outline.opaque(0.4),
                          width: 0.5,
                        ),
                      ),
                      child: Obx(() => AnymeXText(
                            controller.formattedPlaybackTime,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          )),
                    ),
                  ),
                  if (leftButtons.isNotEmpty) const SizedBox(width: 16),
                  ...leftButtons,
                  if (Platform.isWindows) ...[
                    const SizedBox(width: 12),
                    _WindowsClipAndDownloadBar(controller: controller),
                  ],
                  const SizedBox(width: 8),
                  _PlayerProviderButton(controller: controller),
                  const SizedBox(width: 8),
                  _PlayerServerButton(controller: controller),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  ...rightButtons,
                  if (rightButtons.isNotEmpty) const SizedBox(width: 20),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? theme.colorScheme.surfaceVariant.opaque(0.3)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? theme.colorScheme.outline.opaque(0.2)
                            : theme.colorScheme.outline.opaque(0.4),
                        width: 0.5,
                      ),
                    ),
                    child: Obx(() => AnymeXText(
                          controller.formattedEpisodeDuration,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        )),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayerProviderButton extends StatelessWidget {
  final PlayerController controller;

  const _PlayerProviderButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Obx(() {
      if (controller.isOffline.value ||
          controller.isPreview ||
          LocalLibraryPaths.isLocalMediaId(controller.anilistData.id)) {
        return const SizedBox.shrink();
      }
      final sc = Get.find<SourceController>();
      final installed = sc.installedExtensions.toList();
      if (installed.isEmpty) {
        return const SizedBox.shrink();
      }
      final active = sc.activeSource.value ?? installed.first;
      final isSwitching = controller.isSwitchingProvider.value;
      final label = (active.name ?? 'Provider').trim();
      final iconUrl = active.iconUrl ?? active.managerIcon;

      return Tooltip(
        message: isSwitching
            ? 'Switching provider...'
            : 'Switch provider ($label)',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: isSwitching
                ? null
                : () {
                    controller.isProviderSheetOpened.value = true;
                    controller.showControls.value = true;
                    SourceSelectorWidget.openSheet(
                      context,
                      activeSource: active,
                      installedSources: installed,
                      isManga: false,
                      onSourceSelected: (source) {
                        controller.switchProvider(source);
                      },
                      onSubSourceSelected: (sub) {
                        controller.switchProvider(sub);
                      },
                    ).whenComplete(() {
                      controller.isProviderSheetOpened.value = false;
                    });
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? theme.colorScheme.surfaceVariant.opaque(0.28)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSwitching
                      ? primary.withValues(alpha: 0.45)
                      : (isDark
                          ? theme.colorScheme.outline.opaque(0.2)
                          : theme.colorScheme.outline.opaque(0.35)),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSwitching)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primary,
                      ),
                    )
                  else if (iconUrl.isNotEmpty)
                    AnymeXImage(
                      imageUrl: iconUrl,
                      width: 15,
                      height: 15,
                      radius: 4,
                    )
                  else
                    Icon(
                      Icons.extension_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurface,
                    ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      isSwitching ? 'Switching' : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSwitching
                            ? primary
                            : theme.colorScheme.onSurface,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 14,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _PlayerServerButton extends StatelessWidget {
  final PlayerController controller;

  const _PlayerServerButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Obx(() {
      if (controller.isOffline.value ||
          controller.isPreview ||
          LocalLibraryPaths.isLocalMediaId(controller.anilistData.id)) {
        return const SizedBox.shrink();
      }
      final tracks = controller.episodeTracks.toList();
      if (tracks.isEmpty) {
        return const SizedBox.shrink();
      }

      final current = controller.selectedVideo.value ?? tracks.first;
      final defaultLabel = controller.defaultServerQuality.value;
      final backupLabel = controller.backupServerQuality.value;
      final toggle = ServerPreferenceHelper.resolveQuickToggleTarget(
        tracks: tracks,
        current: current,
        defaultLabel: defaultLabel,
        backupLabel: backupLabel,
      );
      final currentShort =
          ServerPreferenceHelper.shortLabel(current, allTracks: tracks);
      final targetShort = toggle.target != null
          ? ServerPreferenceHelper.shortLabel(toggle.target!, allTracks: tracks)
          : null;
      final fullName = (current.quality ?? currentShort).trim();
      final tooltip = toggle.target != null
          ? '$fullName — Click: $targetShort • Long-press: All servers'
          : '$fullName — Click or long-press: All servers';
      final fg = toggle.isCurrentlyBackup
          ? primary
          : theme.colorScheme.onSurface;

      return Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              controller.showControls.value = true;
              final target = toggle.target;
              if (target != null) {
                controller.setServerTrack(target);
              } else {
                controller.isSourcePaneOpened.value = true;
              }
            },
            onLongPress: () {
              controller.showControls.value = true;
              controller.isSourcePaneOpened.value = true;
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? theme.colorScheme.surfaceVariant.opaque(0.28)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: toggle.isCurrentlyBackup
                      ? primary.withValues(alpha: 0.45)
                      : (isDark
                          ? theme.colorScheme.outline.opaque(0.2)
                          : theme.colorScheme.outline.opaque(0.35)),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.dns_rounded,
                    size: 14,
                    color: fg,
                  ),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 72),
                    child: Text(
                      currentShort,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (toggle.target != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 13,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _WindowsClipAndDownloadBar extends StatelessWidget {
  final PlayerController controller;

  const _WindowsClipAndDownloadBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final downloader = YtDlpDownloaderService.to;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceVariant.opaque(0.28)
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? theme.colorScheme.outline.opaque(0.2)
              : theme.colorScheme.outline.opaque(0.35),
          width: 0.5,
        ),
      ),
      child: Obx(() {
        final start = controller.clipStartSec.value;
        final end = controller.clipEndSec.value;
        final activeDownloads = downloader.tasks
            .where((t) => t.status.value == YtDlpTaskStatus.downloading)
            .length;
        final hasRange = start != null && end != null && end > start;
        final rangeTooltip = hasRange
            ? '${ExternalToolsService.formatTimestamp(start)} → ${ExternalToolsService.formatTimestamp(end)} (${(end - start).toStringAsFixed(0)}s)'
            : 'Save Clip (FFmpeg)';

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniPillButton(
              label: start != null
                  ? '[ ${ExternalToolsService.formatTimestamp(start)}'
                  : '[ IN',
              tooltip: 'Mark clip start ([)',
              active: start != null,
              primary: primary,
              onTap: controller.markClipIn,
            ),
            const SizedBox(width: 4),
            _MiniPillButton(
              label: end != null
                  ? '${ExternalToolsService.formatTimestamp(end)} ]'
                  : '] OUT',
              tooltip: 'Mark clip end (])',
              active: end != null,
              primary: primary,
              onTap: controller.markClipOut,
            ),
            const SizedBox(width: 4),
            _MiniPillButton(
              icon: Icons.content_cut_rounded,
              label: 'Clip',
              tooltip: rangeTooltip,
              active: hasRange,
              primary: primary,
              onTap: () => controller.openClipDialog(context),
            ),
            const SizedBox(width: 4),
            _MiniPillButton(
              icon: activeDownloads > 0
                  ? Icons.downloading_rounded
                  : Icons.download_rounded,
              label: activeDownloads > 0 ? '$activeDownloads' : null,
              tooltip: activeDownloads > 0
                  ? '$activeDownloads active AnymeX Downloader task(s), click to view'
                  : 'Download with AnymeX Downloader (right/long-press for queue)',
              active: activeDownloads > 0,
              primary: primary,
              onTap: () => activeDownloads > 0
                  ? YtDlpDownloadsPanel.show(context)
                  : controller.downloadCurrentEpisodeWithYtDlp(context: context),
              onLongPress: () => YtDlpDownloadsPanel.show(context),
            ),
          ],
        );
      }),
    );
  }
}

class _MiniPillButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String tooltip;
  final bool active;
  final Color primary;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _MiniPillButton({
    this.label,
    this.icon,
    required this.tooltip,
    required this.active,
    required this.primary,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? primary : context.theme.colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 8 : 6,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: active
                  ? primary.withValues(alpha: 0.2)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) Icon(icon, size: 15, color: fg),
                if (icon != null && label != null) const SizedBox(width: 4),
                if (label != null)
                  Text(
                    label!,
                    style: TextStyle(
                      color: fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
