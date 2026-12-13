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

  String get _hqPoster => widget.trailer.resolvedThumbnail;

  String get _maxResPoster =>
      'https://img.youtube.com/vi/${widget.trailer.id}/maxresdefault.jpg';

  Future<void> _activatePlayer() async {
    if (_mode == _TrailerViewMode.loading ||
        _mode == _TrailerViewMode.nativePlayer ||
        _mode == _TrailerViewMode.webEmbed) {
      return;
    }

    setState(() => _mode = _TrailerViewMode.loading);

    try {
      final streams =
          await YoutubeTrailerService.resolveStreams(widget.trailer.id);
      if (!mounted) return;

      if (streams.isEmpty) {
        await _launchWebFallback();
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
              !player.state.playing) {
            _launchWebFallback();
          }
        }),
      );

      await _loadStream(streams[_selectedStreamIndex]);
      if (!mounted) return;
      setState(() => _mode = _TrailerViewMode.nativePlayer);
    } catch (e) {
      Logger.e('[TrailerEmbedPlayer] Native playback failed: $e');
      await _launchWebFallback();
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

  Future<void> _launchWebFallback() async {
    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black);

      if (Platform.isWindows || Platform.isLinux) {
        await controller.loadRequest(
          Uri.parse(
            'https://www.youtube.com/embed/${widget.trailer.id}?autoplay=1&playsinline=1&rel=0',
          ),
          headers: const {'Referer': 'https://www.youtube.com/'},
        );
      } else {
        await controller.loadHtmlString(
          '<!DOCTYPE html><html><head>'
          '<meta name="viewport" content="width=device-width,initial-scale=1">'
          '<style>html,body{margin:0;height:100%;background:#000}'
          'iframe{border:0;width:100%;height:100%}</style></head><body>'
          '<iframe src="https://www.youtube.com/embed/${widget.trailer.id}'
          '?autoplay=1&playsinline=1&rel=0" '
          'allow="autoplay; encrypted-media; picture-in-picture; fullscreen" '
          'referrerpolicy="strict-origin-when-cross-origin" '
          'allowfullscreen></iframe></body></html>',
          baseUrl: 'https://www.youtube.com',
        );
      }

      if (!mounted) return;
      setState(() {
        _webController = controller;
        _mode = _TrailerViewMode.webEmbed;
      });
    } catch (e) {
      Logger.e('[TrailerEmbedPlayer] Web fallback failed: $e');
      if (!mounted) return;
      setState(() => _mode = _TrailerViewMode.error);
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

  Future<void> _openYoutubeExternally() async {
    final uri = Uri.tryParse(widget.trailer.youtubeWatchUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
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
            if (_mode == _TrailerViewMode.nativePlayer && _streams.length > 1)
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
