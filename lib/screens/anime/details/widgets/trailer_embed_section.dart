import 'dart:async';
import 'dart:io';

import 'package:anymex/models/Media/media.dart' show MediaTrailer;
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/utils/youtube_trailer_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';

enum _TrailerViewMode {
  poster,
  loading,
  nativePlayer,
  webEmbed,
  error,
}

class TrailerEmbedPlayer extends StatefulWidget {
  final MediaTrailer trailer;

  const TrailerEmbedPlayer({
    super.key,
    required this.trailer,
  });

  @override
  State<TrailerEmbedPlayer> createState() => _TrailerEmbedPlayerState();
}

class _TrailerEmbedPlayerState extends State<TrailerEmbedPlayer> {
  _TrailerViewMode _mode = _TrailerViewMode.poster;
  List<YoutubeTrailerStream> _streams = [];
  int _selectedStreamIndex = 0;

  Player? _player;
  VideoController? _videoController;
  WebViewController? _webController;
  final LocalHeaderRelay _relay = LocalHeaderRelay();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Timer? _timeoutTimer;
  bool _isPlaying = true;
  bool _isMuted = true;

  bool get _isMobilePlatform => Platform.isAndroid || Platform.isIOS;

  String get _safeVideoId {
    final raw = widget.trailer.id.trim();
    if (!raw.contains('/') && !raw.contains('?') && !raw.contains('=')) {
      return raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    }
    final match = RegExp(
      r'(?:youtube\.com/(?:watch\?v=|embed/|shorts/)|youtu\.be/)([a-zA-Z0-9_-]{6,20})',
    ).firstMatch(raw);
    return (match?.group(1) ?? raw).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
  }

  String get _hqPoster => widget.trailer.resolvedThumbnail;

  String get _maxResPoster =>
      'https://img.youtube.com/vi/$_safeVideoId/maxresdefault.jpg';

  String _buildPlayerHtml(String safeId) {
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, user-scalable=no">
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    html, body { width: 100%; height: 100%; background: #000; overflow: hidden; }
    #player { width: 100%; height: 100%; border: none; display: block; }
  </style>
</head>
<body>
  <div id="player"></div>
  <script src="https://www.youtube.com/iframe_api"></script>
  <script>
    var player = null;
    window.__trailerCmd = function(fn) {
      try {
        if (player && typeof player[fn] === 'function') player[fn]();
      } catch (e) {}
    };
    function postEvent(msg) {
      try {
        if (window.TrailerBridge && typeof window.TrailerBridge.postMessage === 'function') {
          window.TrailerBridge.postMessage(msg);
        }
      } catch (e) {}
    }
    function onYouTubeIframeAPIReady() {
      player = new YT.Player('player', {
        host: 'https://www.youtube-nocookie.com',
        videoId: '$safeId',
        playerVars: {
          autoplay: 1,
          mute: 1,
          controls: 1,
          playsinline: 1,
          rel: 0,
          modestbranding: 1,
          iv_load_policy: 3,
          loop: 1,
          playlist: '$safeId'
        },
        events: {
          onReady: function(e) {
            try {
              e.target.mute();
              e.target.playVideo();
              postEvent('ready');
            } catch (err) {
              postEvent('error');
            }
          },
          onStateChange: function(e) {
            if (e.data === 0) {
              try { e.target.playVideo(); } catch (err) {}
            }
            postEvent('state:' + e.data);
          },
          onError: function() {
            postEvent('error');
          }
        }
      });
    }
    setTimeout(function() {
      if (!player) postEvent('error');
    }, 10000);
  </script>
</body>
</html>
''';
  }

  Future<void> _activatePlayer() async {
    if (_mode == _TrailerViewMode.loading ||
        _mode == _TrailerViewMode.nativePlayer ||
        _mode == _TrailerViewMode.webEmbed) {
      return;
    }

    final safeId = _safeVideoId;
    if (safeId.isEmpty) {
      setState(() => _mode = _TrailerViewMode.error);
      return;
    }

    setState(() {
      _mode = _TrailerViewMode.loading;
      _isPlaying = true;
      _isMuted = true;
    });

    if (_isMobilePlatform) {
      await _launchWebEmbed(safeId, allowNativeFallback: true);
    } else {
      await _activateNativePlayer(safeId, allowWebFallback: true);
    }
  }

  Future<void> _activateNativePlayer(
    String safeId, {
    required bool allowWebFallback,
  }) async {
    try {
      final streams = await YoutubeTrailerService.resolveStreams(safeId);
      if (!mounted) return;

      if (streams.isEmpty) {
        if (allowWebFallback) {
          await _launchWebEmbed(safeId, allowNativeFallback: false);
        } else {
          setState(() => _mode = _TrailerViewMode.error);
        }
        return;
      }

      final player = Player();
      final controller = VideoController(player);
      _player = player;
      _videoController = controller;
      _streams = streams;

      final preferredIndex =
          streams.indexWhere((s) => s.resolutionHeight <= 720);
      _selectedStreamIndex =
          preferredIndex < 0 ? streams.length - 1 : preferredIndex;

      _subscriptions.add(
        player.stream.error.listen((err) {
          Logger.e('[TrailerEmbedPlayer] Stream error: $err');
          if (mounted &&
              _mode == _TrailerViewMode.nativePlayer &&
              !player.state.playing &&
              allowWebFallback) {
            unawaited(_launchWebEmbed(safeId, allowNativeFallback: false));
          }
        }),
      );

      await _loadStream(streams[_selectedStreamIndex]);
      if (!mounted) return;
      _timeoutTimer?.cancel();
      setState(() => _mode = _TrailerViewMode.nativePlayer);
    } catch (e) {
      Logger.e('[TrailerEmbedPlayer] Native playback failed: $e');
      if (!mounted) return;
      if (allowWebFallback) {
        await _launchWebEmbed(safeId, allowNativeFallback: false);
      } else {
        setState(() => _mode = _TrailerViewMode.error);
      }
    }
  }

  Future<void> _loadStream(
    YoutubeTrailerStream stream, {
    Duration? startAt,
    bool autoPlay = true,
  }) async {
    final player = _player;
    if (player == null) return;

    const headers = {'User-Agent': YoutubeTrailerService.iosUserAgent};
    final localVideo = await _relay.registerUrl(stream.videoUrl, headers);
    await player.open(Media(localVideo, start: startAt), play: false);

    if (stream.audioUrl != null) {
      final localAudio = await _relay.registerUrl(stream.audioUrl!, headers);
      await player.setAudioTrack(AudioTrack.uri(localAudio));
    }

    if (autoPlay) {
      await player.play();
    }
  }

  Future<void> _launchWebEmbed(
    String safeId, {
    required bool allowNativeFallback,
  }) async {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted || _mode != _TrailerViewMode.loading) return;
      if (allowNativeFallback) {
        unawaited(_activateNativePlayer(safeId, allowWebFallback: false));
      } else {
        setState(() => _mode = _TrailerViewMode.error);
      }
    });

    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black);

      if (_isMobilePlatform) {
        await controller.addJavaScriptChannel(
          'TrailerBridge',
          onMessageReceived: (message) {
            if (!mounted) return;
            final payload = message.message;
            if (payload == 'ready') {
              _timeoutTimer?.cancel();
              setState(() => _mode = _TrailerViewMode.webEmbed);
            } else if (payload == 'error') {
              _timeoutTimer?.cancel();
              if (allowNativeFallback) {
                unawaited(
                    _activateNativePlayer(safeId, allowWebFallback: false));
              } else {
                setState(() => _mode = _TrailerViewMode.error);
              }
            } else if (payload.startsWith('state:')) {
              final state = int.tryParse(payload.substring(6));
              if (state == 1) {
                setState(() => _isPlaying = true);
              } else if (state == 2) {
                setState(() => _isPlaying = false);
              }
            }
          },
        );

        await controller.loadHtmlString(
          _buildPlayerHtml(safeId),
          baseUrl: 'https://www.youtube-nocookie.com',
        );
      } else {
        await controller.loadRequest(
          Uri.parse(
            'https://www.youtube-nocookie.com/embed/$safeId?autoplay=1&mute=1&playsinline=1&rel=0&modestbranding=1&iv_load_policy=3&loop=1&playlist=$safeId',
          ),
          headers: const {'Referer': 'https://www.youtube-nocookie.com/'},
        );
        _timeoutTimer?.cancel();
      }

      if (!mounted) return;
      setState(() {
        _webController = controller;
        _mode = _TrailerViewMode.webEmbed;
      });
    } catch (e) {
      _timeoutTimer?.cancel();
      Logger.e('[TrailerEmbedPlayer] Failed to load web embed: $e');
      if (!mounted) return;
      if (allowNativeFallback) {
        await _activateNativePlayer(safeId, allowWebFallback: false);
      } else {
        setState(() => _mode = _TrailerViewMode.error);
      }
    }
  }

  Future<void> _switchQuality(int index) async {
    final player = _player;
    if (player == null || index == _selectedStreamIndex) return;
    final resumeAt = player.state.position;
    final wasPlaying = player.state.playing;
    setState(() => _selectedStreamIndex = index);
    await _loadStream(_streams[index], startAt: resumeAt, autoPlay: wasPlaying);
  }

  Future<void> _togglePlayPause() async {
    final controller = _webController;
    if (controller == null || _mode != _TrailerViewMode.webEmbed) return;
    final fn = _isPlaying ? 'pauseVideo' : 'playVideo';
    await controller.runJavaScript(
      "window.__trailerCmd && window.__trailerCmd('$fn');",
    );
    if (mounted) {
      setState(() => _isPlaying = !_isPlaying);
    }
  }

  Future<void> _toggleMute() async {
    final controller = _webController;
    if (controller == null || _mode != _TrailerViewMode.webEmbed) return;
    final nextMuted = !_isMuted;
    final fn = nextMuted ? 'mute' : 'unMute';
    await controller.runJavaScript(
      "window.__trailerCmd && window.__trailerCmd('$fn');",
    );
    if (mounted) {
      setState(() => _isMuted = nextMuted);
    }
  }

  Future<void> _openYoutubeExternally() async {
    final uri = Uri.tryParse(widget.trailer.youtubeWatchUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    unawaited(_player?.dispose());
    unawaited(_relay.dispose());
    super.dispose();
  }

  Widget _buildPosterPreview({bool showLoader = false}) {
    final colors = context.colors;
    return GestureDetector(
      onTap: showLoader ? null : _activatePlayer,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            _maxResPoster,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Image.network(
              _hqPoster,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: Colors.black),
            ),
          ),
          Container(
            color: Colors.black.withValues(alpha: showLoader ? 0.55 : 0.35),
          ),
          Center(
            child: showLoader
                ? CircularProgressIndicator(color: colors.primary)
                : Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: colors.onPrimary,
                      size: 34,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewport() {
    switch (_mode) {
      case _TrailerViewMode.poster:
        return _buildPosterPreview();
      case _TrailerViewMode.loading:
        return _buildPosterPreview(showLoader: true);
      case _TrailerViewMode.nativePlayer:
        return _videoController != null
            ? Video(controller: _videoController!)
            : _buildPosterPreview();
      case _TrailerViewMode.webEmbed:
        return _webController != null
            ? WebViewWidget(controller: _webController!)
            : _buildPosterPreview();
      case _TrailerViewMode.error:
        return Center(
          child: TextButton.icon(
            onPressed: _openYoutubeExternally,
            icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
            label: const AnymeXText(
              'Watch on YouTube',
              color: Colors.white,
              variant: TextVariant.semiBold,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showMobileControls =
        _mode == _TrailerViewMode.webEmbed && _isMobilePlatform;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              child: _buildViewport(),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (_mode == _TrailerViewMode.nativePlayer &&
                _streams.length > 1) ...[
              PopupMenuButton<int>(
                initialValue: _selectedStreamIndex,
                onSelected: _switchQuality,
                itemBuilder: (_) => [
                  for (var i = 0; i < _streams.length; i++)
                    PopupMenuItem(
                      value: i,
                      child: AnymeXText(
                        _streams[i].qualityLabel,
                        size: 12,
                        variant: i == _selectedStreamIndex
                            ? TextVariant.bold
                            : TextVariant.regular,
                      ),
                    ),
                ],
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hd_rounded,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 4),
                      AnymeXText(
                        _streams[_selectedStreamIndex].qualityLabel,
                        size: 12,
                        variant: TextVariant.semiBold,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
            ] else if (showMobileControls) ...[
              IconButton(
                onPressed: _togglePlayPause,
                icon: Icon(
                  _isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 20,
                ),
                tooltip: _isPlaying ? 'Pause' : 'Play',
              ),
              IconButton(
                onPressed: _toggleMute,
                icon: Icon(
                  _isMuted
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  size: 20,
                ),
                tooltip: _isMuted ? 'Unmute' : 'Mute',
              ),
              const Spacer(),
            ],
            TextButton.icon(
              onPressed: _openYoutubeExternally,
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const AnymeXText(
                'Open in YouTube',
                size: 12,
                variant: TextVariant.semiBold,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
