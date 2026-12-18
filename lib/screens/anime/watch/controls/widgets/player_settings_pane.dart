import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/episodes_pane.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/watch_settings_pane.dart';
import 'package:anymex/screens/settings/sub_settings/player/settings_player_controls.dart';
import 'package:anymex/screens/settings/sub_settings/player/settings_player_engine.dart';
import 'package:anymex/screens/settings/sub_settings/player/settings_player_shaders.dart';
import 'package:anymex/screens/settings/sub_settings/player/settings_player_subtitles.dart';
import 'package:anymex/widgets/non_widgets/reusable_checkmark.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class PlayerSettingsPane extends StatefulWidget {
  final PlayerController controller;

  const PlayerSettingsPane({
    super.key,
    required this.controller,
  });

  @override
  State<PlayerSettingsPane> createState() => _PlayerSettingsPaneState();
}

class _PlayerSettingsPaneState extends State<PlayerSettingsPane> {
  final settings = Get.find<Settings>();
  late bool _useExternalPlayer;

  @override
  void initState() {
    super.initState();
    _useExternalPlayer = PlayerKeys.useExternalPlayer.get<bool>(false);
  }

  void _closePane() {
    widget.controller.isSettingsPaneOpened.value = false;
  }

  void _showDefaultOrientationDialog() {
    final orientations = {
      'landscape': context.l10n.orientationAutoLandscape,
      'auto_full': context.l10n.orientationAutoFull,
      'landscape_left': context.l10n.orientationLandscapeLeft,
      'landscape_right': context.l10n.orientationLandscapeRight,
      'portrait': context.l10n.orientationPortrait,
    };
    showSelectionDialog<String>(
      title: context.l10n.defaultOrientation,
      items: orientations.keys.toList(),
      selectedItem: settings.defaultOrientation.obs,
      getTitle: (value) =>
          orientations[value] ?? context.l10n.orientationAutoLandscape,
      onItemSelected: (value) {
        settings.defaultOrientation = value;
        setState(() {});
      },
      leadingIcon: Icons.screen_rotation_rounded,
    );
  }

  void _showPlaybackSpeedDialog() {
    final speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    showSelectionDialog<double>(
      title: context.l10n.playbackSpeed,
      items: speeds,
      selectedItem: settings.speed.obs,
      getTitle: (s) => '${s}x',
      onItemSelected: (s) {
        settings.speed = s;
        if (!widget.controller.isClosed) {
          widget.controller.setRate(s);
        }
        setState(() {});
      },
      leadingIcon: Icons.speed_rounded,
    );
  }

  void _showResizeModeDialog() {
    const modes = ['contain', 'cover', 'fill', 'fitWidth', 'fitHeight'];
    showSelectionDialog<String>(
      title: context.l10n.resizeMode,
      items: modes,
      selectedItem: settings.resizeMode.obs,
      getTitle: (m) => m.capitalizeFirst ?? m,
      onItemSelected: (m) {
        settings.resizeMode = m;
        if (!widget.controller.isClosed) {
          widget.controller.applyConfiguredResizeMode();
        }
        setState(() {});
      },
      leadingIcon: Icons.aspect_ratio_rounded,
    );
  }

  Widget _buildQuickDefaults() {
    return Column(
      children: [
        AnymeXTile(
          icon: Icons.screen_rotation_rounded,
          onTap: _showDefaultOrientationDialog,
          title: context.l10n.defaultOrientation,
          subtitle: {
                'landscape': context.l10n.orientationAutoLandscape,
                'auto_full': context.l10n.orientationAutoFull,
                'landscape_left': context.l10n.orientationLandscapeLeft,
                'landscape_right': context.l10n.orientationLandscapeRight,
                'portrait': context.l10n.orientationPortrait,
              }[settings.defaultOrientation] ??
              context.l10n.orientationAutoLandscape,
        ),
        AnymeXTile(
          icon: Icons.speed_rounded,
          onTap: _showPlaybackSpeedDialog,
          title: context.l10n.playbackSpeed,
          subtitle: context.l10n.x((settings.speed.toStringAsFixed(2)).toString()),
        ),
        AnymeXTile(
          icon: Icons.aspect_ratio_rounded,
          title: context.l10n.resizeMode,
          subtitle: settings.resizeMode.capitalizeFirst ?? settings.resizeMode,
          onTap: _showResizeModeDialog,
        ),
        AnymeXTile.toggle(
          icon: Icons.blur_on_rounded,
          title: context.l10n.ambientMode,
          subtitle: context.l10n.ambientModeDescription,
          value: settings.ambientMode,
          onChanged: (val) {
            setState(() {
              settings.ambientMode = val;
            });
          },
        ),
        if (settings.ambientMode) ...[
          AnymeXTile.slider(
            icon: Icons.blur_circular_rounded,
            title: context.l10n.ambientBlur,
            value: settings.ambientBlur,
            min: 0,
            max: 100,
            divisions: 20,
            valueTransformer: (v) => '${v.round()}%',
            onChanged: (v) {
              setState(() {
                settings.ambientBlur = v;
              });
            },
          ),
          AnymeXTile.slider(
            icon: Icons.brightness_6_rounded,
            title: context.l10n.ambientBrightness,
            value: settings.ambientBrightness,
            min: 10,
            max: 100,
            divisions: 18,
            valueTransformer: (v) => '${v.round()}%',
            onChanged: (v) {
              setState(() {
                settings.ambientBrightness = v;
              });
            },
          ),
        ],
        AnymeXTile.toggle(
          icon: Icons.launch_rounded,
          title: context.l10n.useExternalPlayer,
          subtitle: context.l10n.openVideoStreamsInAnExternal,
          value: _useExternalPlayer,
          onChanged: (val) {
            setState(() {
              _useExternalPlayer = val;
            });
            PlayerKeys.useExternalPlayer.set<bool>(val);
          },
        ),
        Obx(() => AnymeXTile.toggle(
              icon: Icons.blur_on_rounded,
              title: context.l10n.ambientMode,
              subtitle: context.l10n.ambientModeSubtitle,
              value: settings.ambientMode,
              onChanged: (v) => settings.ambientMode = v,
            )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() => EpisodeSidePane(
          isVisible: widget.controller.isSettingsPaneOpened.value,
          onOverlayTap: _closePane,
          child: WatchSettingsPane(
            title: context.l10n.playerSettings,
            onClose: _closePane,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 30.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXExpansionTile(
                    title: context.l10n.quickDefaults,
                    subtitle: context.l10n.orientationSpeedResizeModeExternalPlayer,
                    icon: Icons.tune_rounded,
                    initialExpanded: true,
                    useContentContainer: false,
                    content: _buildQuickDefaults(),
                  ),
                  const SizedBox(height: 12),
                  AnymeXExpansionTile(
                    title: context.l10n.controlsGestures,
                    subtitle:
                        context.l10n.themeIndicatorsGesturesAutoSkip,
                    icon: HugeIcons.strokeRoundedPlaySquare,
                    initialExpanded: false,
                    useContentContainer: false,
                    content: const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SettingsPlayerControls(isEmbedded: true),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnymeXExpansionTile(
                    title: context.l10n.subtitlesTranslation,
                    subtitle: context.l10n.languagesFontsStylingLibassTranslation,
                    icon: Icons.subtitles_rounded,
                    initialExpanded: false,
                    useContentContainer: false,
                    content: const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SettingsPlayerSubtitles(isEmbedded: true),
                    ),
                  ),
                  const SizedBox(height: 12),
                  IgnorePointer(
                    ignoring: widget.controller.isNativePlayer,
                    child: Opacity(
                      opacity: widget.controller.isNativePlayer ? 0.45 : 1.0,
                      child: AnymeXExpansionTile(
                        title: context.l10n.anime4kShaders,
                        subtitle: widget.controller.isNativePlayer
                            ? 'Requires MediaKit (mpv) engine'
                            : context.l10n.upscalingShadersPresetsProfiles,
                        icon: Icons.auto_awesome_rounded,
                        initialExpanded: false,
                        useContentContainer: false,
                        content: const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: SettingsPlayerShaders(isEmbedded: true),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnymeXExpansionTile(
                    title: context.l10n.engineAdvanced,
                    subtitle:
                        context.l10n.hardwareDecoderVideoRendererAudio,
                    icon: Icons.memory_rounded,
                    initialExpanded: false,
                    useContentContainer: false,
                    content: const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SettingsPlayerEngine(isEmbedded: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ));
  }
}
