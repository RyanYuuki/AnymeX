import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/anime/watch/chapters/models/playback_chapter.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/player_core_visual_settings.dart';
import 'package:anymex/utils/subtitle_loader.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:anymex/database/data_keys/keys.dart';
import 'base_player.dart' as base;

class MediaKitPlayer extends base.BasePlayer {
  late Player _player;
  late VideoController _videoController;
  final base.PlayerConfiguration config;

  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _bufferController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();
  final _tracksController = StreamController<base.PlayerTracks>.broadcast();
  final _selectedAudioTrackController =
      StreamController<base.AudioTrack?>.broadcast();
  final _rateController = StreamController<double>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _subtitleController = StreamController<List<String>>.broadcast();
  final _heightController = StreamController<int?>.broadcast();
  final _completedController = StreamController<bool>.broadcast();
  final _chaptersController = StreamController<List<PlaybackChapter>>.broadcast();
  bool _chaptersWatched = false;

  base.PlayerState _state = base.PlayerState();
  final List<StreamSubscription> _subscriptions = [];
  bool _isDisposed = false;

  MediaKitPlayer({base.PlayerConfiguration? configuration})
      : config = configuration ??
            base.PlayerConfiguration(playerType: base.PlayerType.mediaKit);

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
  Stream<base.AudioTrack?> get selectedAudioTrackStream =>
      _selectedAudioTrackController.stream;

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
  Stream<List<PlaybackChapter>> get chaptersStream => _chaptersController.stream;

  @override
  base.PlayerState get state => _state;

  @override
  Future<void> initialize() async {
    final resolvedVo = switch (config.videoOutput) {
      'gpu-next' => Platform.isAndroid ? 'gpu-next' : null,
      'mediacodec_embed' => 'mediacodec_embed',
      'gpu' => Platform.isAndroid ? 'gpu' : null,
      'auto' => Platform.isAndroid ? 'gpu' : null,
      _ => null,
    };

    final bufferSize = config.bufferSize;

    _player = Player(
      configuration: PlayerConfiguration(
        bufferSize: bufferSize,
        libass: config.useLibass,
        libassAndroidFont: Platform.isAndroid && config.useLibass
            ? 'assets/fonts/Linotte-Regular.otf'
            : null,
        libassAndroidFontName:
            Platform.isAndroid && config.useLibass ? 'Linotte-Regular' : null,
        vo: resolvedVo,
      ),
    );

    _videoController = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        hwdec: config.hwdec,
        enableHardwareAcceleration: config.hwdec != 'no',
        androidAttachSurfaceAfterVideoParameters: true,
      ),
    );

    _setupListeners();

    try {
      final mpv = _player.platform as dynamic;
      await mpv.setProperty("af", "scaletempo2=max-speed=8");
      final currentAo = config.audioOutput;
      if (currentAo != 'auto') {
        await mpv.setProperty("ao", currentAo);
      }
      if (Platform.isAndroid) {
        await mpv.setProperty("volume-max", "100");
        if (currentAo == 'auto') {
          await mpv.setProperty("ao", "audiotrack");
        }
      }
      await mpv.setProperty("hwdec", config.hwdec);
      await mpv.setProperty("autosync", "30");
      await mpv.setProperty("framedrop", "no");
      await mpv.setProperty("cache-on-disk", "no");
      await mpv.setProperty("network-timeout", "30");
      await mpv.setProperty("demuxer-readahead-secs", "20");
      await mpv.setProperty("demuxer-max-bytes", "$bufferSize");
      await mpv.setProperty(
        "demuxer-max-back-bytes",
        "${(bufferSize ~/ 3).clamp(8 * 1024 * 1024, 16 * 1024 * 1024)}",
      );
      if (!Platform.isAndroid && !Platform.isIOS) {
        await mpv.setProperty("vd-lavc-threads", "4");
      }
      await mpv.setProperty("cache", "yes");
      if (Platform.isWindows) {
        await mpv.setProperty(
          "demuxer-lavf-o",
          "extension_picky=0,allowed_extensions=ALL,allowed_segment_extensions=ALL",
        );
      }
      final savedAudioLayout =
          PlayerKeys.audioChannelLayout.get<String>('auto');
      if (savedAudioLayout != 'auto') {
        await mpv.setProperty("audio-channels", savedAudioLayout);
      }
    } catch (e) {
      print('Error setting MPV optimization properties: $e');
    }

    await PlayerCoreVisualSettings.applyMpvCoreSettings(_player);
    await PlayerCoreVisualSettings.applyMpvVisualSettings(_player);
    await PlayerCoreVisualSettings.applyMpvConf(_player);
  }

  void _setupListeners() {
    _subscriptions.add(_player.stream.position.listen((position) {
      _state = _state.copyWith(position: position);
      _positionController.add(position);
    }));

    _subscriptions.add(_player.stream.duration.listen((duration) {
      _state = _state.copyWith(duration: duration);
      _durationController.add(duration);
    }));

    _subscriptions.add(_player.stream.buffer.listen((buffer) {
      _state = _state.copyWith(buffer: buffer);
      _bufferController.add(buffer);
    }));

    _subscriptions.add(_player.stream.playing.listen((playing) {
      _state = _state.copyWith(isPlaying: playing);
      _playingController.add(playing);
    }));

    _subscriptions.add(_player.stream.buffering.listen((buffering) {
      _state = _state.copyWith(isBuffering: buffering);
      _bufferingController.add(buffering);
    }));

    _subscriptions.add(_player.stream.tracks.listen((tracks) {
      final playerTracks = base.PlayerTracks(
        audio: tracks.audio
            .map((t) => base.AudioTrack(
                  id: t.id,
                  title: t.title,
                  language: t.language,
                ))
            .toList(),
        subtitle: tracks.subtitle
            .where((e) => e.id != 'no' && e.id != 'auto')
            .map((t) {
          return base.SubtitleTrack(
            id: t.id,
            title: t.title,
            language: t.language,
          );
        }).toList(),
        video: tracks.video
            .map((t) => base.VideoTrack(
                  id: t.id,
                  title: t.id,
                  width: t.w,
                  height: t.h,
                  bitrate: t.bitrate?.toInt(),
                ))
            .toList(),
      );
      _tracksController.add(playerTracks);
    }));

    _subscriptions.add(_player.stream.track.listen((track) {
      if (_isDisposed || _selectedAudioTrackController.isClosed) return;
      final audio = track.audio;
      if (audio.id == 'no' || audio.id == 'auto') {
        _selectedAudioTrackController.add(null);
      } else {
        _selectedAudioTrackController.add(
          base.AudioTrack(
            id: audio.id,
            title: audio.title,
            language: audio.language,
          ),
        );
      }
    }));

    _subscriptions.add(_player.stream.rate.listen((rate) {
      _state = _state.copyWith(rate: rate);
      _rateController.add(rate);
    }));

    _subscriptions.add(_player.stream.error.listen((error) {
      Logger.e('Player error: $error');
      _errorController.add(error);
    }));

    _subscriptions.add(_player.stream.log.listen((error) {
      Logger.e('Player error: $error');
    }));

    _subscriptions.add(_player.stream.subtitle.listen((subtitles) {
      _subtitleController.add(subtitles);
    }));

    _subscriptions.add(_player.stream.height.listen((height) {
      _state = _state.copyWith(videoHeight: height);
      _heightController.add(height);
    }));

    _subscriptions.add(_player.stream.completed.listen((completed) {
      _completedController.add(completed);
    }));

    _watchContainerChapters();
  }

  void _watchContainerChapters() {
    if (_chaptersWatched) return;
    _chaptersWatched = true;
    try {
      final mpv = _player.platform as dynamic;
      mpv.observeProperty('chapter-list/count', (value) async {
        final count = int.tryParse('$value') ?? 0;
        final list = <PlaybackChapter>[];
        for (var i = 0; i < count; i++) {
          try {
            final title = await mpv.getProperty('chapter-list/$i/title');
            final time = await mpv.getProperty('chapter-list/$i/time');
            list.add(PlaybackChapter(
              title: title?.toString() ?? 'Chapter ${i + 1}',
              startSeconds: double.tryParse('$time') ?? 0.0,
            ));
          } catch (_) {}
        }
        if (!_isDisposed && !_chaptersController.isClosed) {
          _chaptersController.add(list);
        }
      });
    } catch (_) {}
  }

  @override
  Future<void> open(
    String url, {
    Map<String, String>? headers,
    Duration? startPosition,
  }) async {
    final resolvedUrl = _resolveMediaUrl(url);
    print('Opening video: $resolvedUrl with headers: $headers');
    await _player.open(
      Media(resolvedUrl, httpHeaders: headers, start: startPosition),
    );
  }

  String _resolveMediaUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('file://')) {
      try {
        return Uri.parse(trimmed).toFilePath();
      } catch (_) {
        return trimmed;
      }
    }
    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.hasScheme &&
        !(Platform.isWindows && RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed))) {
      return trimmed;
    }
    return trimmed;
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  @override
  Future<void> play() async {
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
  }

  @override
  Future<void> playOrPause() async {
    await _player.playOrPause();
  }

  @override
  Future<void> setRate(double rate) async {
    await _player.setRate(rate);
  }

  @override
  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume * 100);
    _state = _state.copyWith(volume: volume);
  }

  @override
  Future<void> setVideoTrack(base.VideoTrack track) async {
    print(
        'trying video track: ${track.id} - ${track.title} (${track.width}x${track.height})');
    final mediaKitTrack = _player.state.tracks.video.firstWhere(
      (t) => t.id == track.id,
      orElse: () => _player.state.tracks.video.first,
    );
    print(
        'Setting video track: ${mediaKitTrack.id} - ${mediaKitTrack.title} (${mediaKitTrack.w}x${mediaKitTrack.h})');

    await _player.setVideoTrack(mediaKitTrack);
  }

  @override
  Future<void> setAudioTrack(base.AudioTrack track) async {
    if (track.id == 'no') {
      await _player.setAudioTrack(AudioTrack.no());
      return;
    }

    if (track.id == 'auto') {
      await _player.setAudioTrack(AudioTrack.auto());
      return;
    }

    if (track.url != null) {
      await _player
          .setAudioTrack(AudioTrack.uri(track.url!, title: track.title));
      return;
    }

    final mediaKitTrack = _player.state.tracks.audio.firstWhere(
      (t) => t.id.trim() == track.id.trim(),
      orElse: () => _player.state.tracks.audio.first,
    );
    await _player.setAudioTrack(mediaKitTrack);
  }

  @override
  Future<void> setSubtitleTrack(base.SubtitleTrack track) async {
    if (track.id == 'no') {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }

    if (track.id == 'auto') {
      await _player.setSubtitleTrack(SubtitleTrack.auto());
      return;
    }

    if (track.data != null && track.data!.isNotEmpty) {
      await _player.setSubtitleTrack(
        SubtitleTrack.data(
          normalizeSubtitleContent(track.data!),
          title: track.title,
          language: track.language,
        ),
      );
      return;
    }

    if (track.url != null) {
      final rawPath = track.url!.startsWith('file://')
          ? track.url!.replaceFirst('file://', '')
          : track.url!;
      final localFile = File(rawPath);
      if (localFile.existsSync()) {
        try {
          final bytes = await localFile.readAsBytes();
          final content = normalizeSubtitleContent(decodeSubtitleBytes(bytes));
          await _player.setSubtitleTrack(
            SubtitleTrack.data(
              content,
              title: track.title,
              language: track.language,
            ),
          );
          return;
        } catch (_) {}
      }

      if (track.url!.startsWith('http://') ||
          track.url!.startsWith('https://')) {
        final fetched = await fetchSubtitleContent(
          track.url!,
          headers: track.headers,
        );
        if (fetched != null) {
          await _player.setSubtitleTrack(
            SubtitleTrack.data(
              fetched,
              title: track.title,
              language: track.language,
            ),
          );
          return;
        }
      }

      await _player.setSubtitleTrack(
        SubtitleTrack.uri(
          track.url!,
          title: track.title,
          language: track.language,
        ),
      );
      return;
    }

    final mediaKitTrack = _player.state.tracks.subtitle.firstWhere(
      (t) => t.id == track.id,
      orElse: () => _player.state.tracks.subtitle.first,
    );
    await _player.setSubtitleTrack(mediaKitTrack);
  }

  @override
  Future<void> setSubtitleDelay(Duration delay) async {
    final seconds = delay.inMicroseconds / 1000000.0;
    (_player.platform as dynamic).setProperty('sub-delay', seconds.toString());
  }

  @override
  Future<void> setAudioDelay(Duration delay) async {
    final seconds = delay.inMicroseconds / 1000000.0;
    try {
      (_player.platform as dynamic)
          .setProperty('audio-delay', seconds.toString());
    } catch (e) {
      debugPrint('Error setting audio-delay: $e');
    }
  }

  @override
  Future<void> setAudioChannelLayout(String layout) async {
    try {
      final mpv = _player.platform as dynamic;
      await mpv.setProperty('audio-channels', layout);
    } catch (e) {
      debugPrint('Error setting audio-channels: $e');
    }
  }

  @override
  Future<Uint8List?> screenshot({
    bool includeSubtitles = true,
    String format = 'image/png',
  }) async {
    try {
      return await _player.screenshot(
        includeLibassSubtitles: includeSubtitles,
        format: format,
      );
    } catch (e) {
      debugPrint('Screenshot failed: $e');
      return null;
    }
  }

  @override
  Future<void> setHardwareDecoding(String mode) async {
    debugPrint('Hardware decoding change requires player reinitialization');
  }

  @override
  Widget getVideoWidget({
    BoxFit? fit,
    double? width,
    double? height,
  }) {
    if (_isDisposed) return const SizedBox.shrink();

    return Obx(() {
      final ambient = Get.isRegistered<Settings>() &&
          Get.find<Settings>().ambientMode.value;

      final primaryVideo = Video(
        filterQuality: FilterQuality.low,
        controls: null,
        controller: _videoController,
        fit: fit ?? BoxFit.contain,
        fill: ambient ? Colors.transparent : Colors.black,
        resumeUponEnteringForegroundMode: true,
        subtitleViewConfiguration:
            SubtitleViewConfiguration(visible: config.useLibass),
      );

      if (!ambient) return primaryVideo;

      return ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: ClipRect(
                child: ValueListenableBuilder<int?>(
                  valueListenable: _videoController.id,
                  builder: (context, textureId, _) {
                    if (textureId == null) return const SizedBox.shrink();
                    return ValueListenableBuilder<Rect?>(
                      valueListenable: _videoController.rect,
                      builder: (context, rect, _) {
                        if (rect == null ||
                            rect.width <= 0 ||
                            rect.height <= 0) {
                          return const SizedBox.shrink();
                        }
                        return RepaintBoundary(
                          child: Opacity(
                            opacity: 0.45,
                            child: ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: 24,
                                sigmaY: 24,
                                tileMode: TileMode.decal,
                              ),
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: rect.width,
                                  height: rect.height,
                                  child: Texture(
                                    textureId: textureId,
                                    filterQuality: FilterQuality.low,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            primaryVideo,
          ],
        ),
      );
    });
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;

    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();

    try {
      await _player.stop();
    } catch (_) {}

    _isDisposed = true;

    await Future.delayed(const Duration(milliseconds: 300));

    try {
      await _player.dispose();
    } catch (e) {
      Logger.e('Error during _player.dispose(): $e');
    }

    await Future.wait([
      _positionController.close(),
      _durationController.close(),
      _bufferController.close(),
      _playingController.close(),
      _bufferingController.close(),
      _tracksController.close(),
      _selectedAudioTrackController.close(),
      _rateController.close(),
      _errorController.close(),
      _subtitleController.close(),
      _heightController.close(),
      _completedController.close(),
      _chaptersController.close(),
    ]);
  }

  Player get nativePlayer => _player;

  VideoController get nativeVideoController => _videoController;

  @override
  Future<void> toggleVideoFit(BoxFit fit) {
    return Future.value();
  }
}
