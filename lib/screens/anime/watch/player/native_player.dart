import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:anymex/constants/contants.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/anime/watch/player/base_player.dart' as base;
import 'package:better_native_video_player/better_native_video_player.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:anymex/utils/theme_extensions.dart';
class NativePlayer extends base.BasePlayer {
  static int _nextControllerId = 1;

  final base.PlayerConfiguration configuration;
  final NativeVideoPlayerMediaInfo? mediaInfo;

  late final NativeVideoPlayerController _controller;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _bufferController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();
  final _tracksController = StreamController<base.PlayerTracks>.broadcast();
  final _rateController = StreamController<double>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _subtitleController = StreamController<List<String>>.broadcast();
  final _heightController = StreamController<int?>.broadcast();
  final _completedController = StreamController<bool>.broadcast();
  final _chaptersController = StreamController<List<dynamic>>.broadcast();

  final ValueNotifier<BoxFit> _fitNotifier = ValueNotifier<BoxFit>(BoxFit.contain);
  final ValueNotifier<double> _aspectRatioNotifier = ValueNotifier<double>(16 / 9);

  base.PlayerState _currentState = base.PlayerState();
  bool _isDisposed = false;
  bool _isInitialized = false;
  List<NativeVideoPlayerQuality> _nativeQualities = const [];
  List<NativeVideoPlayerAudioTrack> _nativeAudioTracks = const [];
  List<NativeVideoPlayerSubtitleTrack> _nativeSubtitleTracks = const [];

  NativePlayer({
    base.PlayerConfiguration? configuration,
    this.mediaInfo,
  }) : configuration = configuration ??
            base.PlayerConfiguration(playerType: base.PlayerType.nativePlayer);

  NativeVideoPlayerController get nativeController => _controller;

  Stream<bool> get isPipEnabledStream => _controller.isPipEnabledStream;
  Stream<bool> get isAirplayAvailableStream => _controller.isAirplayAvailableStream;
  Stream<bool> get isAirplayConnectedStream => _controller.isAirplayConnectedStream;
  Stream<String?> get airPlayDeviceNameStream => _controller.airPlayDeviceNameStream;

  bool get isPipEnabled => _controller.isPipEnabled;
  bool get isAirplayAvailable => _controller.isAirplayAvailable;
  bool get isAirplayConnected => _controller.isAirplayConnected;

  Future<bool> enterPictureInPicture() => _controller.enterPictureInPicture();
  Future<bool> exitPictureInPicture() => _controller.exitPictureInPicture();
  Future<bool> isPictureInPictureAvailable() =>
      _controller.isPictureInPictureAvailable();
  Future<void> showAirPlayPicker() => _controller.showAirPlayPicker();
  Future<void> disconnectAirPlay() => _controller.disconnectAirPlay();

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Stream<Duration> get bufferStream => _bufferController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<bool> get bufferingStream => _bufferingController.stream;

  @override
  Stream<base.PlayerTracks> get tracksStream => _tracksController.stream;

  @override
  Stream<double> get rateStream => _rateController.stream;

  @override
  Stream<String> get errorStream => _errorController.stream;

  @override
  Stream<List<String>> get subtitleStream => _subtitleController.stream;

  @override
  Stream<int?> get heightStream => _heightController.stream;

  @override
  Stream<bool> get completedStream => _completedController.stream;

  @override
  Stream<List<dynamic>> get chaptersStream => _chaptersController.stream;

  @override
  base.PlayerState get state => _currentState;

  @override
  Future<void> initialize() async {
    if (_isInitialized) return;

    NativeVideoPlayerConfig.global = NativeVideoPlayerConfig(
      timeUpdateInterval: const Duration(milliseconds: 250),
      iosAllowsVideoFrameAnalysis: false,
      androidEnableDiskCache: configuration.enableCache,
      lightweightInlineViews: true,
      androidTextureMode: true,
      iosTextureMode: false,
    );

    _controller = NativeVideoPlayerController(
      id: _nextControllerId++,
      autoPlay: configuration.autoPlay,
      mediaInfo: mediaInfo,
      allowsPictureInPicture: true,
      canStartPictureInPictureAutomatically: true,
      lockToLandscape: false,
      enableHDR: true,
      showNativeControls: false,
      preventFullscreenSwipeDismiss: true,
    );

    _bindListeners();
    _isInitialized = true;
  }

  void _bindListeners() {
    _subscriptions.add(
      _controller.positionStream.listen((pos) {
        if (_isDisposed) return;
        _currentState = _currentState.copyWith(position: pos);
        _positionController.add(pos);
      }),
    );

    _subscriptions.add(
      _controller.durationStream.listen((dur) {
        if (_isDisposed) return;
        _currentState = _currentState.copyWith(duration: dur);
        _durationController.add(dur);
      }),
    );

    _subscriptions.add(
      _controller.bufferedPositionStream.listen((buf) {
        if (_isDisposed) return;
        _currentState = _currentState.copyWith(buffer: buf);
        _bufferController.add(buf);
      }),
    );

    _subscriptions.add(
      _controller.speedStream.listen((spd) {
        if (_isDisposed) return;
        _currentState = _currentState.copyWith(rate: spd);
        _rateController.add(spd);
      }),
    );

    _subscriptions.add(
      _controller.videoSizeStream.listen((size) {
        if (_isDisposed) return;
        if (size.width > 0 && size.height > 0) {
          _aspectRatioNotifier.value = size.width / size.height;
          final h = size.height.round();
          _currentState = _currentState.copyWith(videoHeight: h);
          _heightController.add(h);
        }
      }),
    );

    _subscriptions.add(
      _controller.qualitiesStream.listen((qualities) {
        if (_isDisposed) return;
        _nativeQualities = qualities;
        _emitTracks();
      }),
    );

    _subscriptions.add(
      _controller.qualityChangedStream.listen((q) {
        if (_isDisposed) return;
        if (q.height != null) {
          _currentState = _currentState.copyWith(videoHeight: q.height);
          _heightController.add(q.height);
        }
      }),
    );

    _subscriptions.add(
      _controller.chaptersStream.listen((chapters) {
        if (_isDisposed) return;
        _chaptersController.add(chapters);
      }),
    );

    _subscriptions.add(
      _controller.playerStateStream.listen((activity) {
        if (_isDisposed) return;
        final isPlaying = activity == PlayerActivityState.playing;
        final isBuffering = activity == PlayerActivityState.buffering ||
            activity == PlayerActivityState.loading;

        _currentState = _currentState.copyWith(
          isPlaying: isPlaying,
          isBuffering: isBuffering,
        );
        _playingController.add(isPlaying);
        _bufferingController.add(isBuffering);

        if (activity == PlayerActivityState.completed) {
          _completedController.add(true);
        } else if (activity == PlayerActivityState.error) {
          _errorController.add('Playback error');
        } else if (activity == PlayerActivityState.loaded ||
            activity == PlayerActivityState.playing) {
          _refreshTracks();
        }
      }),
    );
  }

  Future<void> _refreshTracks() async {
    if (_isDisposed) return;
    try {
      _nativeQualities = _controller.qualities;
      _nativeAudioTracks = await _controller.getAvailableAudioTracks();
      _nativeSubtitleTracks = await _controller.getAvailableSubtitleTracks();
      _emitTracks();
    } catch (_) {}
  }

  void _emitTracks() {
    if (_isDisposed) return;

    final videoTracks = <base.VideoTrack>[
      base.VideoTrack.auto(),
      for (final q in _nativeQualities)
        if (!q.isAuto)
          base.VideoTrack(
            id: q.url.isNotEmpty ? q.url : q.label,
            title: q.label,
            width: q.width,
            height: q.height,
            bitrate: q.bitrate,
          ),
    ];

    final audioTracks = <base.AudioTrack>[
      base.AudioTrack.auto(),
      for (final a in _nativeAudioTracks)
        base.AudioTrack(
          id: a.index.toString(),
          title: a.displayName,
          language: a.language,
        ),
    ];

    final subtitleTracks = <base.SubtitleTrack>[
      base.SubtitleTrack.no(),
      for (final s in _nativeSubtitleTracks)
        base.SubtitleTrack(
          id: '${s.source.name}:${s.index}',
          title: s.displayName,
          language: s.language,
        ),
    ];

    _tracksController.add(
      base.PlayerTracks(
        video: videoTracks,
        audio: audioTracks,
        subtitle: subtitleTracks,
      ),
    );
  }

  @override
  Future<void> open(
    String url, {
    Map<String, String>? headers,
    Duration? startPosition,
  }) async {
    if (_isDisposed) return;
    if (!_isInitialized) {
      await initialize();
    }
    if (_isDisposed) return;
    _nativeQualities = const [];
    _nativeAudioTracks = const [];
    _nativeSubtitleTracks = const [];
    _emitTracks();
    if (!_controller.isInitialized) {
      await _controller.initialize();
    }
    if (_isDisposed) return;
    final resolvedUrl = _resolveNativeUrl(url);
    await _controller.load(
      url: resolvedUrl,
      headers: headers,
      startAt: startPosition,
      force: true,
    );
    await _refreshTracks();
  }

  String _resolveNativeUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.hasScheme &&
        !(Platform.isWindows && RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed))) {
      return trimmed;
    }
    return Uri.file(trimmed).toString();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_isDisposed || !_isInitialized) return;
    await _controller.seekTo(position);
  }

  @override
  Future<void> play() async {
    if (_isDisposed || !_isInitialized) return;
    await _controller.play();
  }

  @override
  Future<void> pause() async {
    if (_isDisposed || !_isInitialized) return;
    await _controller.pause();
  }

  @override
  Future<void> stop() async {
    if (_isDisposed || !_isInitialized) return;
    await _controller.pause();
  }

  @override
  Future<void> playOrPause() async {
    if (_isDisposed || !_isInitialized) return;
    if (_currentState.isPlaying) {
      await _controller.pause();
    } else {
      await _controller.play();
    }
  }

  @override
  Future<void> setRate(double rate) async {
    if (_isDisposed || !_isInitialized) return;
    await _controller.setSpeed(rate);
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_isDisposed || !_isInitialized) return;
    final normalized = volume.clamp(0.0, 1.0);
    _currentState = _currentState.copyWith(volume: normalized);
    await _controller.setVolume(normalized);
  }

  @override
  Future<void> setVideoTrack(base.VideoTrack track) async {
    if (_isDisposed || !_isInitialized) return;
    if (track.id == 'auto' || track.id == 'no') {
      await _controller.setQuality(NativeVideoPlayerQuality.auto());
      return;
    }
    final match = _nativeQualities.firstWhereOrNull(
      (q) => q.url == track.id || q.label == track.id || q.label == track.title,
    );
    if (match != null) {
      await _controller.setQuality(match);
    }
  }

  @override
  Future<void> setAudioTrack(base.AudioTrack track) async {
    if (_isDisposed || !_isInitialized) return;
    if (track.id == 'no') return;
    if (track.id == 'auto') {
      final original = _nativeAudioTracks.firstWhereOrNull((a) => a.isOriginal) ??
          _nativeAudioTracks.firstOrNull;
      if (original != null) {
        await _controller.setAudioTrack(original);
      }
      return;
    }
    final idx = int.tryParse(track.id);
    final match = _nativeAudioTracks.firstWhereOrNull(
      (a) => (idx != null && a.index == idx) || a.displayName == track.title,
    );
    if (match != null) {
      await _controller.setAudioTrack(match);
    }
  }

  @override
  Future<void> setSubtitleTrack(base.SubtitleTrack track) async {
    if (_isDisposed || !_isInitialized) return;
    if (track.id == 'no') {
      await _controller.setSubtitleTrack(NativeVideoPlayerSubtitleTrack.off());
      return;
    }

    if (track.url != null && track.url!.isNotEmpty) {
      await _controller.setSidecarSubtitles([
        NativeVideoPlayerSidecarSubtitle.url(
          track.url!,
          language: track.language ?? 'und',
          label: track.title ?? 'External',
        ),
      ]);
      if (_isDisposed) return;
      final available = await _controller.getAvailableSubtitleTracks();
      if (_isDisposed) return;
      final sidecar = available.firstWhereOrNull(
        (t) => t.source == SubtitleTrackSource.sidecar,
      );
      if (sidecar != null) {
        await _controller.setSubtitleTrack(sidecar);
      }
      return;
    }

    if (track.data != null && track.data!.isNotEmpty) {
      await _controller.setSidecarSubtitles([
        NativeVideoPlayerSidecarSubtitle.content(
          track.data!,
          language: track.language ?? 'und',
          label: track.title ?? 'Custom',
        ),
      ]);
      if (_isDisposed) return;
      final available = await _controller.getAvailableSubtitleTracks();
      if (_isDisposed) return;
      final sidecar = available.firstWhereOrNull(
        (t) => t.source == SubtitleTrackSource.sidecar,
      );
      if (sidecar != null) {
        await _controller.setSubtitleTrack(sidecar);
      }
      return;
    }

    final parts = track.id.split(':');
    final sourceName = parts.length > 1 ? parts.first : null;
    final idx = int.tryParse(parts.length > 1 ? parts.last : track.id);
    final match = _nativeSubtitleTracks.firstWhereOrNull(
      (s) =>
          (sourceName == null || s.source.name == sourceName) &&
          ((idx != null && s.index == idx) || s.displayName == track.title),
    );
    if (match != null) {
      await _controller.setSubtitleTrack(match);
    }
  }

  @override
  Future<void> setSubtitleDelay(Duration delay) async {}

  @override
  Future<void> setAudioDelay(Duration delay) async {}

  @override
  Future<void> setAudioChannelLayout(String layout) async {}

  @override
  Future<void> toggleVideoFit(BoxFit fit) async {
    _fitNotifier.value = fit;
  }

  @override
  Future<Uint8List?> screenshot({
    bool includeSubtitles = true,
    String format = 'image/png',
  }) async =>
      null;

  @override
  Future<void> setHardwareDecoding(String mode) async {}

  NativeVideoPlayerSubtitleStyle _buildSubtitleStyle() {
    if (!Get.isRegistered<Settings>()) {
      return const NativeVideoPlayerSubtitleStyle();
    }
    final settings = Get.find<Settings>();
    final textColor = fontColorOptions[settings.subtitleColor] ?? Colors.white;
    final bgColor =
        (colorOptions[settings.subtitleBackgroundColor] ?? Colors.black)
            .opaque(0.7, iReallyMeanIt: true);
    final outlineColor =
        fontColorOptions[settings.subtitleOutlineColor] ?? Colors.black;

    return NativeVideoPlayerSubtitleStyle(
      fontSize: settings.subtitleSize.toDouble().clamp(12.0, 40.0),
      fontFamily: settings.subtitleFont.isNotEmpty && settings.subtitleFont != 'Default'
          ? settings.subtitleFont
          : null,
      textColor: textColor,
      backgroundColor: bgColor,
      outlineColor: outlineColor,
      outlineWidth: settings.subtitleOutlineWidth.toDouble().clamp(0.0, 5.0),
      padding: const EdgeInsets.only(
        bottom: 24,
        left: 16,
        right: 16,
      ),
    );
  }

  @override
  Widget getVideoWidget({
    BoxFit? fit,
    double? width,
    double? height,
  }) {
    final playerWidget = IgnorePointer(
      child: NativeVideoPlayer(
        controller: _controller,
        subtitleStyle: _buildSubtitleStyle(),
      ),
    );

    return ValueListenableBuilder<BoxFit>(
      valueListenable: _fitNotifier,
      builder: (context, activeFit, _) {
        final effectiveFit = fit ?? activeFit;
        return ValueListenableBuilder<double>(
          valueListenable: _aspectRatioNotifier,
          builder: (context, ratio, _) {
            final safeRatio = ratio > 0 ? ratio : 16 / 9;
            if (Platform.isIOS) {
              if (effectiveFit == BoxFit.fill || effectiveFit == BoxFit.cover) {
                return SizedBox(
                  width: width ?? double.infinity,
                  height: height ?? double.infinity,
                  child: playerWidget,
                );
              }
              return SizedBox(
                width: width ?? double.infinity,
                height: height ?? double.infinity,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: safeRatio,
                    child: playerWidget,
                  ),
                ),
              );
            }
            return SizedBox(
              width: width ?? double.infinity,
              height: height ?? double.infinity,
              child: FittedBox(
                fit: effectiveFit,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: 1000 * safeRatio,
                  height: 1000,
                  child: playerWidget,
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    _fitNotifier.dispose();
    _aspectRatioNotifier.dispose();
    await _positionController.close();
    await _durationController.close();
    await _bufferController.close();
    await _playingController.close();
    await _bufferingController.close();
    await _tracksController.close();
    await _rateController.close();
    await _errorController.close();
    await _subtitleController.close();
    await _heightController.close();
    await _completedController.close();
    await _chaptersController.close();
    if (_isInitialized) {
      await _controller.dispose();
    }
  }
}
