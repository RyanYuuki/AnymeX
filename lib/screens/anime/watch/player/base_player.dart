import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';

abstract class BasePlayer {
  Stream<Duration> get positionStream;

  Stream<Duration> get durationStream;

  Stream<Duration> get bufferStream;

  Stream<bool> get playingStream;

  Stream<bool> get bufferingStream;

  Stream<PlayerTracks> get tracksStream;

  Stream<AudioTrack?> get selectedAudioTrackStream => const Stream.empty();

  Stream<double> get rateStream;

  Stream<String> get errorStream;

  Stream<List<String>> get subtitleStream;

  Stream<int?> get heightStream;

  Stream<bool> get completedStream;

  Stream<List<dynamic>> get chaptersStream => const Stream.empty();

  PlayerState get state;

  Future<void> initialize();

  Future<void> open(
    String url, {
    Map<String, String>? headers,
    Duration? startPosition,
  });

  Future<void> seek(Duration position);

  Future<void> play();

  Future<void> pause();

  Future<void> stop();

  Future<void> playOrPause();

  Future<void> setRate(double rate);

  Future<void> setVolume(double volume);

  Future<void> setVideoTrack(VideoTrack track);

  Future<void> setAudioTrack(AudioTrack track);

  Future<void> setSubtitleTrack(SubtitleTrack track);

  Future<void> setSubtitleDelay(Duration delay);

  Future<void> setAudioDelay(Duration delay);

  Future<void> setAudioChannelLayout(String layout);

  Future<void> toggleVideoFit(BoxFit fit);

  Future<Uint8List?> screenshot({
    bool includeSubtitles = true,
    String format = 'image/png',
  });

  Future<void> dispose();

  Widget getVideoWidget({
    BoxFit? fit,
    double? width,
    double? height,
  });

  Future<void> setHardwareDecoding(String mode);
}

class PlayerState {
  final Duration position;
  final Duration duration;
  final Duration buffer;
  final bool isPlaying;
  final bool isBuffering;
  final double volume;
  final double rate;
  final int? videoHeight;

  PlayerState({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffer = Duration.zero,
    this.isPlaying = false,
    this.isBuffering = true,
    this.volume = 1.0,
    this.rate = 1.0,
    this.videoHeight,
  });

  PlayerState copyWith({
    Duration? position,
    Duration? duration,
    Duration? buffer,
    bool? isPlaying,
    bool? isBuffering,
    double? volume,
    double? rate,
    int? videoHeight,
  }) {
    return PlayerState(
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffer: buffer ?? this.buffer,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      volume: volume ?? this.volume,
      rate: rate ?? this.rate,
      videoHeight: videoHeight ?? this.videoHeight,
    );
  }
}

class PlayerTracks {
  final List<AudioTrack> audio;
  final List<SubtitleTrack> subtitle;
  final List<VideoTrack> video;

  PlayerTracks({
    this.audio = const [],
    this.subtitle = const [],
    this.video = const [],
  });
}

class AudioTrack {
  final String id;
  final String? title;
  final String? language;
  final String? url;

  AudioTrack({
    required this.id,
    this.title,
    this.language,
    this.url,
  });

  factory AudioTrack.uri(String uri, {String? title, String? language}) {
    return AudioTrack(
      id: uri,
      title: title,
      language: language,
      url: uri,
    );
  }

  factory AudioTrack.no() {
    return AudioTrack(id: 'no', title: Get.context!.l10n.noAudio);
  }

  factory AudioTrack.auto() {
    return AudioTrack(id: 'auto', title: Get.context!.l10n.auto);
  }
}

class SubtitleTrack {
  final String id;
  final String? title;
  final String? language;
  final String? url;
  final String? data;
  final Map<String, String>? headers;

  SubtitleTrack({
    required this.id,
    this.title,
    this.language,
    this.url,
    this.data,
    this.headers,
  });

  factory SubtitleTrack.data(
    String data, {
    String? title,
    String? language,
  }) {
    return SubtitleTrack(
      id: 'data:${title ?? "custom"}',
      title: title,
      language: language,
      data: data,
    );
  }

  factory SubtitleTrack.uri(
    String uri, {
    String? title,
    String? language,
    Map<String, String>? headers,
  }) {
    return SubtitleTrack(
      id: uri,
      title: title,
      language: language,
      url: uri,
      headers: headers,
    );
  }

  factory SubtitleTrack.no() {
    return SubtitleTrack(id: 'no', title: Get.context!.l10n.noSubtitle);
  }

  factory SubtitleTrack.auto() {
    return SubtitleTrack(id: 'auto', title: Get.context!.l10n.auto);
  }
}

class VideoTrack {
  final String id;
  final String? title;
  final int? width;
  final int? height;
  final int? bitrate;

  VideoTrack({
    required this.id,
    this.title,
    this.width,
    this.height,
    this.bitrate,
  });

  factory VideoTrack.no() {
    return VideoTrack(id: 'no', title: Get.context!.l10n.noVideo);
  }

  factory VideoTrack.auto() {
    return VideoTrack(id: 'auto', title: Get.context!.l10n.auto);
  }
}

enum PlayerType {
  mediaKit,
  betterPlayer,
  nativePlayer,
}

class PlayerConfiguration {
  final int bufferSize;
  final bool useLibass;
  final String hwdec;
  final String videoOutput;
  final String audioOutput;
  final PlayerType playerType;
  final bool enableCache;
  final bool autoPlay;
  final bool useBuffering;
  final Duration? seekAccuracy;

  PlayerConfiguration({
    this.bufferSize = 1024 * 1024 * 32,
    this.useLibass = false,
    this.hwdec = 'no',
    this.videoOutput = 'auto',
    this.audioOutput = 'auto',
    this.playerType = PlayerType.mediaKit,
    this.enableCache = true,
    this.autoPlay = true,
    this.useBuffering = true,
    this.seekAccuracy,
  });
}
