import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/utils/player_core_visual_settings.dart';
import 'package:anymex/utils/shaders.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/reusable_checkmark.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class _DecoderOption {
  final String value;
  final String title;
  final String description;

  const _DecoderOption({
    required this.value,
    required this.title,
    required this.description,
  });
}

class _RendererOption {
  final String value;
  final String title;
  final String description;

  const _RendererOption({
    required this.value,
    required this.title,
    required this.description,
  });
}

class _AudioOption {
  final String value;
  final String title;
  final String description;

  const _AudioOption({
    required this.value,
    required this.title,
    required this.description,
  });
}

class SettingsPlayerEngine extends StatefulWidget {
  final bool isModal;
  final bool isEmbedded;
  const SettingsPlayerEngine({
    super.key,
    this.isModal = false,
    this.isEmbedded = false,
  });

  @override
  State<SettingsPlayerEngine> createState() => _SettingsPlayerEngineState();
}

class _SettingsPlayerEngineState extends State<SettingsPlayerEngine> {
  final settings = Get.find<Settings>();
  late bool _useMpvConf;
  late bool _useMediaKit;

  @override
  void initState() {
    super.initState();
    _useMpvConf = PlayerUiKeys.useMpvConf.get<bool>(false);
    _useMediaKit = PlayerKeys.useMediaKit.get<bool>(true);
  }

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  bool get _isNativePlayer => _isMobile && !_useMediaKit;

  void _showEngineSelectionDialog() {
    final options = {
      'mediakit': 'MediaKit (mpv)',
      'native': Platform.isIOS
          ? 'Native Player (AVPlayer)'
          : 'Native Player (ExoPlayer)',
    };
    final current = _useMediaKit ? 'mediakit' : 'native';
    showSelectionDialog<String>(
      title: 'Player Engine',
      items: options.keys.toList(),
      selectedItem: current.obs,
      getTitle: (v) => options[v] ?? v,
      onItemSelected: (value) async {
        final nextUseMediaKit = value == 'mediakit';
        setState(() {
          _useMediaKit = nextUseMediaKit;
        });
        PlayerKeys.useMediaKit.set<bool>(nextUseMediaKit);
        if (Get.isRegistered<PlayerController>()) {
          final controller = Get.find<PlayerController>();
          if (!controller.isClosed) {
            await controller.switchPlayerEngine(nextUseMediaKit);
          }
        }
      },
      leadingIcon: Icons.play_circle_outline_rounded,
    );
  }

  bool get _supportsDecoderSelection =>
      Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isLinux ||
      Platform.isMacOS ||
      Platform.isWindows;

  List<_DecoderOption> get _decoderOptions {
    if (Platform.isAndroid) {
      return [
        _DecoderOption(
            value: 'hw+', title: context.l10n.hwUpper, description: 'mediacodec-copy'),
        _DecoderOption(value: 'hw', title: context.l10n.hw, description: 'mediacodec'),
        _DecoderOption(value: 'sw', title: context.l10n.sw, description: 'no'),
      ];
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return [
        _DecoderOption(value: 'hw+', title: context.l10n.hwUpper, description: 'videotoolbox'),
        _DecoderOption(value: 'hw', title: context.l10n.hw, description: 'videotoolbox'),
        _DecoderOption(value: 'sw', title: context.l10n.sw, description: 'no'),
      ];
    }
    if (Platform.isWindows) {
      return [
        _DecoderOption(value: 'hw+', title: context.l10n.hwUpper, description: 'd3d11va-copy'),
        _DecoderOption(value: 'hw', title: context.l10n.hw, description: 'd3d11va'),
        _DecoderOption(value: 'sw', title: context.l10n.sw, description: 'no'),
      ];
    }
    if (Platform.isLinux) {
      return [
        _DecoderOption(value: 'hw+', title: context.l10n.hwUpper, description: 'vaapi-copy'),
        _DecoderOption(value: 'hw', title: context.l10n.hw, description: 'vaapi'),
        _DecoderOption(value: 'sw', title: context.l10n.sw, description: 'no'),
      ];
    }
    return [
      _DecoderOption(value: 'hw+', title: context.l10n.hwUpper, description: 'auto-copy'),
      _DecoderOption(value: 'hw', title: context.l10n.hw, description: 'auto'),
      _DecoderOption(value: 'sw', title: context.l10n.sw, description: 'no'),
    ];
  }

  List<_RendererOption> get _rendererOptions {
    final list = [
      _RendererOption(
          value: 'auto',
          title: context.l10n.autoGpu,
          description: context.l10n.autoSelectDefault),
      _RendererOption(
          value: 'gpu', title: 'GPU', description: context.l10n.standardGpuRendering),
      _RendererOption(
          value: 'gpu-next',
          title: context.l10n.gpuNextVulkan,
          description: context.l10n.experimentalHighPerformanceRenderer),
    ];
    if (Platform.isAndroid) {
      list.add(
        _RendererOption(
          value: 'mediacodec_embed',
          title: context.l10n.mediacodecEmbed,
          description: context.l10n.directSurfaceRenderingAndroidOnly,
        ),
      );
    }
    return list;
  }

  List<_AudioOption> get _audioOptions {
    if (Platform.isAndroid) {
      return [
        _AudioOption(
            value: 'auto',
            title: context.l10n.autoAudiotrack,
            description: context.l10n.defaultAndroidAudiotrackApi),
        _AudioOption(
            value: 'audiotrack',
            title: context.l10n.audiotrack,
            description: context.l10n.androidAudiotrackApi),
        _AudioOption(
            value: 'opensles',
            title: context.l10n.openslEs,
            description: context.l10n.openslEsNativeAudioEngine),
      ];
    }
    if (Platform.isWindows) {
      return [
        _AudioOption(
            value: 'auto',
            title: context.l10n.autoWasapi,
            description: context.l10n.defaultWindowsAudioDriver),
        _AudioOption(
            value: 'wasapi',
            title: 'WASAPI',
            description: context.l10n.windowsAudioSessionApi),
        _AudioOption(
            value: 'sdl',
            title: 'SDL',
            description: context.l10n.simpleDirectmediaLayerAudioOutput),
      ];
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return [
        _AudioOption(
            value: 'auto',
            title: context.l10n.autoCoreaudio,
            description: context.l10n.defaultAppleCoreaudioApi),
        _AudioOption(
            value: 'coreaudio',
            title: context.l10n.coreaudio,
            description: context.l10n.appleCoreaudioApi),
      ];
    }
    if (Platform.isLinux) {
      return [
        _AudioOption(
            value: 'auto',
            title: context.l10n.autoPulseaudio,
            description: context.l10n.defaultPulseaudioApi),
        _AudioOption(
            value: 'pulse',
            title: context.l10n.pulseaudio,
            description: context.l10n.pulseaudioSoundServer),
        _AudioOption(
            value: 'alsa',
            title: 'ALSA',
            description: context.l10n.advancedLinuxSoundArchitecture),
        _AudioOption(
            value: 'sdl',
            title: 'SDL',
            description: context.l10n.simpleDirectmediaLayerAudioOutput),
      ];
    }
    return [
      _AudioOption(
          value: 'auto',
          title: context.l10n.auto,
          description: context.l10n.defaultSystemAudioDriver),
    ];
  }

  String _decoderTitle(String value) => _decoderOptions
      .firstWhere((o) => o.value == value, orElse: () => _decoderOptions.first)
      .title;

  String _decoderDescription(String value) => _decoderOptions
      .firstWhere((o) => o.value == value, orElse: () => _decoderOptions.first)
      .description;

  String _rendererTitle(String value) => _rendererOptions
      .firstWhere((o) => o.value == value, orElse: () => _rendererOptions.first)
      .title;

  String _rendererDescription(String value) => _rendererOptions
      .firstWhere((o) => o.value == value, orElse: () => _rendererOptions.first)
      .description;

  String _audioTitle(String value) => _audioOptions
      .firstWhere((o) => o.value == value, orElse: () => _audioOptions.first)
      .title;

  String _audioDescription(String value) => _audioOptions
      .firstWhere((o) => o.value == value, orElse: () => _audioOptions.first)
      .description;

  void _showDecoderModeDialog() {
    showSelectionDialog<String>(
      title: context.l10n.decoder,
      items: _decoderOptions.map((o) => o.value).toList(),
      selectedItem: settings.hardwareDecoder.obs,
      getTitle: _decoderTitle,
      onItemSelected: (value) {
        settings.hardwareDecoder = value;
        setState(() {});
      },
      leadingIcon: Icons.memory_rounded,
    );
  }

  void _showRendererSelectionDialog() {
    showSelectionDialog<String>(
      title: context.l10n.videoRenderer,
      items: _rendererOptions.map((o) => o.value).toList(),
      selectedItem: settings.videoOutput.obs,
      getTitle: _rendererTitle,
      onItemSelected: (value) {
        settings.videoOutput = value;
        setState(() {});
      },
      leadingIcon: Icons.settings_system_daydream_rounded,
    );
  }

  void _showAudioSelectionDialog() {
    showSelectionDialog<String>(
      title: context.l10n.audioEngine,
      items: _audioOptions.map((o) => o.value).toList(),
      selectedItem: settings.audioOutput.obs,
      getTitle: _audioTitle,
      onItemSelected: (value) {
        settings.audioOutput = value;
        setState(() {});
      },
      leadingIcon: Icons.audiotrack_rounded,
    );
  }

  void _showMpvCoreSelectionDialog({
    required String title,
    required List<String> items,
    required String selected,
    required String Function(String) getTitle,
    required String key,
  }) {
    showSelectionDialog<String>(
      title: title,
      items: items,
      selectedItem: selected.obs,
      getTitle: getTitle,
      onItemSelected: (value) {
        PlayerCoreVisualSettings.setMpvCoreSetting(key, value);
        setState(() {});
      },
      leadingIcon: Icons.tune_rounded,
    );
  }

  void _showMpvVisualSelectionDialog({
    required String title,
    required List<String> items,
    required String selected,
    required String Function(String) getTitle,
    required String key,
  }) {
    showSelectionDialog<String>(
      title: title,
      items: items,
      selectedItem: selected.obs,
      getTitle: getTitle,
      onItemSelected: (value) {
        PlayerCoreVisualSettings.setMpvVisualSetting(key, value);
        setState(() {});
      },
      leadingIcon: Icons.tune_rounded,
    );
  }

  Future<void> _showMpvConfEditorSheet(BuildContext context) async {
    await PlayerShaders.createMpvConfigFolder();
    final configPath = await PlayerShaders.getMpvConfigPath();
    final file = File(configPath);
    final initialContent = (await file.exists()) ? await file.readAsString() : '';
    final controller = TextEditingController(text: initialContent);

    if (!context.mounted) return;

    await AnymeXSheet.custom(
      StatefulBuilder(
        builder: (ctx, setSheetState) {
          final colors = ctx.colors;
          return Container(
            height: MediaQuery.sizeOf(ctx).height * 0.85,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.primary.opaque(0.15, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.description_rounded,
                          color: colors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AnymeXText(
                            'mpv.conf',
                            variant: TextVariant.bold,
                            size: 18,
                          ),
                          AnymeXText(
                            context.l10n.customPlayerFlagsParameters,
                            variant: TextVariant.semiBold,
                            color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                            size: 12,
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        if (!await file.parent.exists()) {
                          await file.parent.create(recursive: true);
                        }
                        await file.writeAsString(controller.text);
                        if (ctx.mounted) Navigator.pop(ctx);
                        snackBar(Get.context!.l10n.mpvConfSavedSuccessfully);
                      },
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: AnymeXText(context.l10n.actionSave, variant: TextVariant.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color:
                        colors.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: colors.outline.opaque(0.1, iReallyMeanIt: true)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.folder_open_rounded,
                          size: 16, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SelectableText(
                          configPath,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        tooltip: context.l10n.copyPath,
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: configPath));
                          snackBar(context.l10n.pathCopiedToClipboard);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                AnymeXText(
                  context.l10n.oneOptionPerLineLikeHwdec,
                  variant: TextVariant.regular,
                  color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                  size: 11,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color:
                          colors.surfaceContainerHighest.opaque(0.3, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: colors.outline.opaque(0.2, iReallyMeanIt: true)),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      controller: controller,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.4,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        hintText:
                            '# Example options:\nhwdec=auto\nscale=ewa_lanczossharp\ncscale=ewa_lanczossharp\ndscale=mitchell\ncorrect-downscaling=yes\nsigmoid-upscaling=yes\ndeband=yes',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        controller.text =
                            '# High Quality Video Options\nhwdec=auto\nscale=ewa_lanczossharp\ncscale=ewa_lanczossharp\ndscale=mitchell\ncorrect-downscaling=yes\nsigmoid-upscaling=yes\ndeband=yes\n\n# Network & Caching\ncache=yes\ndemuxer-readahead-secs=60\n';
                        setSheetState(() {});
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: AnymeXText(context.l10n.loadTemplate,
                          variant: TextVariant.semiBold, size: 12),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        controller.clear();
                        setSheetState(() {});
                      },
                      icon: const Icon(Icons.clear_all_rounded, size: 16),
                      label: AnymeXText(context.l10n.actionClear,
                          variant: TextVariant.semiBold, size: 12),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
      context,
      showDragHandle: true,
    );

    controller.dispose();
  }

  Widget _buildExperimentalGateMessage(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.colors.primaryContainer.opaque(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.primary.opaque(0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded,
              size: 18, color: context.colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: AnymeXText(
              text,
              style: TextStyle(
                color: context.colors.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gateForMediaKit(Widget child) {
    if (!_isNativePlayer) return child;
    return IgnorePointer(
      ignoring: true,
      child: Opacity(
        opacity: 0.45,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final experimentalEnabled =
        PlayerUiKeys.playerExperimentalEnabled.get<bool>(false);
    final mpvCore = PlayerCoreVisualSettings.getMpvCoreSettings();
    final mpvVisual = PlayerCoreVisualSettings.getMpvVisualSettings();

    final content = Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isMobile)
            AnymeXSectionBuilder(
              title: 'Playback Engine',
              children: [
                AnymeXTile(
                  icon: Icons.play_circle_outline_rounded,
                  title: 'Player Engine',
                  subtitle: _useMediaKit
                      ? 'MediaKit (mpv) — ASS subtitles, MKV, Anime4K shaders'
                      : (Platform.isIOS
                          ? 'Native Player (AVPlayer) — AirPlay, native PiP, HDR'
                          : 'Native Player (ExoPlayer) — Native PiP, HDR'),
                  onTap: _showEngineSelectionDialog,
                ),
              ],
            ),
          if (_supportsDecoderSelection)
            _gateForMediaKit(
              AnymeXSectionBuilder(
                title: _isNativePlayer
                    ? '${context.l10n.hardwareDrivers} (MediaKit only)'
                    : context.l10n.hardwareDrivers,
                    children: [
                      AnymeXTile(
                        icon: Icons.memory_rounded,
                        title: context.l10n.decoder,
                        subtitle: _decoderDescription(settings.hardwareDecoder),
                        onTap: _showDecoderModeDialog,
                      ),
                      AnymeXTile(
                        icon: Icons.settings_system_daydream_rounded,
                        title: context.l10n.videoRenderer,
                        subtitle: _rendererDescription(settings.videoOutput),
                        onTap: _showRendererSelectionDialog,
                      ),
                      AnymeXTile(
                        icon: Icons.audiotrack_rounded,
                        title: context.l10n.audioEngine,
                        subtitle: _audioDescription(settings.audioOutput),
                        onTap: _showAudioSelectionDialog,
                      ),
                    ],
                  ),
            ),
                AnymeXSectionBuilder(
                  title: context.l10n.systemIntegrations,
                  children: [
                    _gateForMediaKit(
                      AnymeXTile.toggle(
                        icon: Icons.screenshot_rounded,
                        title: context.l10n.saveLastFrame,
                        subtitle: _isNativePlayer
                            ? 'Requires MediaKit (mpv) engine'
                            : context.l10n.saveAScreenshotOfThe,
                        value: settings.enableScreenshot,
                        onChanged: (val) => settings.enableScreenshot = val,
                      ),
                    ),
                    _gateForMediaKit(
                      AnymeXTile.toggle(
                        icon: Icons.bluetooth_audio_rounded,
                        title: context.l10n.mediaSessionBluetoothSupport,
                        subtitle: _isNativePlayer
                            ? 'Handled natively by Native Player'
                            : context.l10n.enableBackgroundMediaControlsFor,
                        value: settings.useMediaSession,
                        onChanged: (val) => settings.useMediaSession = val,
                      ),
                    ),
                  ],
                ),
                _gateForMediaKit(
                  AnymeXSectionBuilder(
                    title: _isNativePlayer
                        ? '${context.l10n.experimentalMpvTuning} (MediaKit only)'
                        : context.l10n.experimentalMpvTuning,
                  children: [
                    AnymeXTile.toggle(
                      icon: Icons.science_outlined,
                      title: context.l10n.enableExperimentalSettings,
                      subtitle:
                          context.l10n.requiredForCoreAndVisualTuning,
                      value: experimentalEnabled,
                      onChanged: (val) {
                        PlayerUiKeys.playerExperimentalEnabled.set<bool>(val);
                        setState(() {});
                      },
                    ),
                    if (!experimentalEnabled)
                      _buildExperimentalGateMessage(
                        context.l10n.coreVisualDisabledExperimental,
                      ),
                    if (experimentalEnabled) ...[
                      AnymeXTile(
                        icon: Icons.sync_rounded,
                        title: context.l10n.videoSync,
                        subtitle: (mpvCore['videoSync'] as String?) ?? 'audio',
                        onTap: () => _showMpvCoreSelectionDialog(
                          title: context.l10n.videoSync,
                          items: const [
                            'audio',
                            'display-resample',
                            'display-vdrop',
                            'display-adrop',
                          ],
                          selected:
                              (mpvCore['videoSync'] as String?) ?? 'audio',
                          getTitle: (item) => item,
                          key: 'videoSync',
                        ),
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.movie_filter_rounded,
                        title: context.l10n.frameInterpolation,
                        subtitle: context.l10n.smootherMotionCanIncreaseGpuUsage,
                        value: (mpvCore['interpolation'] as bool?) ?? false,
                        onChanged: (val) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'interpolation', val);
                          setState(() {});
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.graphic_eq_rounded,
                        title: context.l10n.audioPitchCorrection,
                        subtitle: context.l10n.keepVoicePitchStableAtHigher,
                        value:
                            (mpvCore['audioPitchCorrection'] as bool?) ?? true,
                        onChanged: (val) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'audioPitchCorrection', val);
                          setState(() {});
                        },
                      ),
                      AnymeXTile.slider(
                        icon: Icons.timer_outlined,
                        title: context.l10n.cacheMinutes,
                        subtitle: context.l10n.readAheadDurationInMinutes,
                        value:
                            ((mpvCore['cacheMinutes'] as num?) ?? 2).toDouble(),
                        min: 0,
                        max: 60,
                        divisions: 60,
                        onChanged: (value) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'cacheMinutes', value.round());
                          setState(() {});
                        },
                      ),
                      AnymeXTile.slider(
                        icon: Icons.downloading_rounded,
                        title: context.l10n.demuxerReadahead,
                        subtitle: context.l10n.readaheadSeconds,
                        value:
                            ((mpvCore['demuxerReadaheadSeconds'] as num?) ?? 20)
                                .toDouble(),
                        min: 0,
                        max: 120,
                        divisions: 24,
                        onChanged: (value) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'demuxerReadaheadSeconds', value.round());
                          setState(() {});
                        },
                      ),
                      AnymeXTile.slider(
                        icon: Icons.storage_rounded,
                        title: context.l10n.demuxerMaxBuffer,
                        subtitle: context.l10n.maximumDemuxerBufferMb,
                        value: ((mpvCore['demuxerMaxBytesMb'] as num?) ?? 32)
                            .toDouble(),
                        min: 16,
                        max: 512,
                        divisions: 62,
                        onChanged: (value) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'demuxerMaxBytesMb', value.round());
                          setState(() {});
                        },
                      ),
                      AnymeXTile.slider(
                        icon: Icons.developer_board_rounded,
                        title: context.l10n.decoderThreads,
                        subtitle: context.l10n.n0MeansAutomaticThreadCount,
                        value: ((mpvCore['vdLavcThreads'] as num?) ?? 4)
                            .toDouble(),
                        min: 0,
                        max: 16,
                        divisions: 16,
                        onChanged: (value) {
                          PlayerCoreVisualSettings.setMpvCoreSetting(
                              'vdLavcThreads', value.round());
                          setState(() {});
                        },
                      ),
                      AnymeXTile(
                        icon: Icons.aspect_ratio_rounded,
                        title: context.l10n.scalingAlgorithm,
                        subtitle: (mpvVisual['scale'] as String?) ?? 'spline36',
                        onTap: () => _showMpvVisualSelectionDialog(
                          title: context.l10n.scalingAlgorithm,
                          items: const [
                            'spline36',
                            'ewa_lanczossharp',
                            'bilinear',
                            'bicubic',
                            'oversample',
                          ],
                          selected:
                              (mpvVisual['scale'] as String?) ?? 'spline36',
                          getTitle: (item) => item,
                          key: 'scale',
                        ),
                      ),
                      AnymeXTile(
                        icon: Icons.palette_outlined,
                        title: context.l10n.chromaScaler,
                        subtitle:
                            (mpvVisual['cscale'] as String?) ?? 'spline36',
                        onTap: () => _showMpvVisualSelectionDialog(
                          title: context.l10n.chromaScaler,
                          items: const [
                            'spline36',
                            'ewa_lanczossharp',
                            'bilinear',
                            'mitchell',
                          ],
                          selected:
                              (mpvVisual['cscale'] as String?) ?? 'spline36',
                          getTitle: (item) => item,
                          key: 'cscale',
                        ),
                      ),
                      AnymeXTile(
                        icon: Icons.photo_size_select_small_rounded,
                        title: context.l10n.downscalingAlgorithm,
                        subtitle:
                            (mpvVisual['dscale'] as String?) ?? 'mitchell',
                        onTap: () => _showMpvVisualSelectionDialog(
                          title: context.l10n.downscalingAlgorithm,
                          items: const [
                            'mitchell',
                            'bicubic',
                            'bilinear',
                            'hermite',
                          ],
                          selected:
                              (mpvVisual['dscale'] as String?) ?? 'mitchell',
                          getTitle: (item) => item,
                          key: 'dscale',
                        ),
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.blur_linear_rounded,
                        title: context.l10n.debanding,
                        subtitle: context.l10n.reduceColorBandingArtifacts,
                        value: (mpvVisual['deband'] as bool?) ?? true,
                        onChanged: (val) {
                          PlayerCoreVisualSettings.setMpvVisualSetting(
                              'deband', val);
                          setState(() {});
                        },
                      ),
                      AnymeXTile(
                        icon: Icons.hdr_auto_rounded,
                        title: context.l10n.toneMapping,
                        subtitle:
                            (mpvVisual['toneMapping'] as String?) ?? 'auto',
                        onTap: () => _showMpvVisualSelectionDialog(
                          title: context.l10n.toneMapping,
                          items: const [
                            'auto',
                            'clip',
                            'mobius',
                            'reinhard',
                            'hable',
                            'bt.2390',
                            'spline',
                          ],
                          selected:
                              (mpvVisual['toneMapping'] as String?) ?? 'auto',
                          getTitle: (item) => item,
                          key: 'toneMapping',
                        ),
                      ),
                      AnymeXTile(
                        icon: Icons.grain_rounded,
                        title: context.l10n.ditherDepth,
                        subtitle:
                            (mpvVisual['ditherDepth'] as String?) ?? 'auto',
                        onTap: () => _showMpvVisualSelectionDialog(
                          title: context.l10n.ditherDepth,
                          items: const ['auto', '8', '10', 'no'],
                          selected:
                              (mpvVisual['ditherDepth'] as String?) ?? 'auto',
                          getTitle: (item) => item,
                          key: 'ditherDepth',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _gateForMediaKit(
                AnymeXSectionBuilder(
                  title: _isNativePlayer
                      ? '${context.l10n.mpvConfiguration} (MediaKit only)'
                      : context.l10n.mpvConfiguration,
                  children: [
                    AnymeXTile.toggle(
                      icon: Icons.description_rounded,
                      title: context.l10n.useMpvConf,
                      subtitle:
                          context.l10n.applyOptionsFromYourMpvConf,
                      value: _useMpvConf,
                      onChanged: (val) {
                        _useMpvConf = val;
                        PlayerUiKeys.useMpvConf.set<bool>(val);
                        setState(() {});
                      },
                    ),
                    AnymeXTile(
                      icon: Icons.edit_note_rounded,
                      title: context.l10n.editMpvConf,
                      subtitle:
                          context.l10n.editCustomMpvFlagsPropertiesAnd,
                      onTap: () => _showMpvConfEditorSheet(context),
                    ),
                  ],
                ),
              ),
              ],
            ),
          );

    if (widget.isEmbedded) {
      return content;
    }

    return AnymeXScaffold(
      showHeader: !widget.isModal,
      headerTitle: context.l10n.engineAdvanced,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            widget.isModal ? 16.0 : AnymeXHeaderScope.of(ctx),
            16.0,
            30.0,
          ),
          child: content,
        ),
      ),
    );
  }
}
