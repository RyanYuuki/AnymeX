import 'dart:async';
import 'dart:io';

import 'package:anymex/utils/logger.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class YoutubeTrailerStream {
  final int resolutionHeight;
  final String videoUrl;
  final String? audioUrl;

  const YoutubeTrailerStream({
    required this.resolutionHeight,
    required this.videoUrl,
    this.audioUrl,
  });

  String get qualityLabel => '${resolutionHeight}p';
}

class YoutubeTrailerService {
  static const String iosUserAgent =
      'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';

  static final Map<String, List<YoutubeTrailerStream>> _streamCache = {};

  static Future<List<YoutubeTrailerStream>> resolveStreams(
      String videoId) async {
    final cached = _streamCache[videoId];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    final explode = YoutubeExplode(httpClient: _HeaderBypassHttpClient());
    try {
      final streamsClient = explode.videos.streamsClient;
      List<YoutubeTrailerStream> resolved = [];

      try {
        final iosManifest = await streamsClient.getManifest(
          videoId,
          ytClients: [YoutubeApiClient.ios],
        );
        resolved = _extractBestFromManifest(iosManifest);
      } catch (e) {
        Logger.e('[YoutubeTrailerService] iOS manifest failed: $e');
      }

      if (resolved.isEmpty) {
        try {
          final androidManifest = await streamsClient.getManifest(
            videoId,
            ytClients: [YoutubeApiClient.androidSdkless],
          );
          resolved = _extractBestFromManifest(androidManifest);
        } catch (e) {
          Logger.e('[YoutubeTrailerService] Android manifest failed: $e');
        }
      }

      if (resolved.isNotEmpty) {
        _streamCache[videoId] = resolved;
      }
      return resolved;
    } finally {
      explode.close();
    }
  }

  static List<YoutubeTrailerStream> _extractBestFromManifest(
      StreamManifest manifest) {
    final hls = _parseHlsStreams(manifest);
    if (hls.isNotEmpty) return hls;

    final adaptive = _parseAdaptiveStreams(manifest);
    if (adaptive.isNotEmpty) return adaptive;

    return _parseMuxedStreams(manifest);
  }

  static List<YoutubeTrailerStream> _parseAdaptiveStreams(
      StreamManifest manifest) {
    if (manifest.videoOnly.isEmpty) return const [];

    final audioCandidates = manifest.audioOnly.toList()
      ..sort((a, b) {
        final aIsMp4 = a.audioCodec.startsWith('mp4a') ? 1 : 0;
        final bIsMp4 = b.audioCodec.startsWith('mp4a') ? 1 : 0;
        if (aIsMp4 != bIsMp4) return bIsMp4.compareTo(aIsMp4);
        return b.bitrate.compareTo(a.bitrate);
      });
    final bestAudio = audioCandidates.firstOrNull;

    final selectedByHeight = <int, VideoStreamInfo>{};
    for (final stream in manifest.videoOnly) {
      final height = stream.videoResolution.height;
      final existing = selectedByHeight[height];
      if (existing == null ||
          (!existing.videoCodec.startsWith('avc1') &&
              stream.videoCodec.startsWith('avc1'))) {
        selectedByHeight[height] = stream;
      }
    }

    final sortedHeights = selectedByHeight.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    return sortedHeights
        .map(
          (h) => YoutubeTrailerStream(
            resolutionHeight: h,
            videoUrl: selectedByHeight[h]!.url.toString(),
            audioUrl: bestAudio?.url.toString(),
          ),
        )
        .toList();
  }

  static List<YoutubeTrailerStream> _parseHlsStreams(StreamManifest manifest) {
    final bestAudio = (manifest.hls.whereType<AudioStreamInfo>().toList()
          ..sort((a, b) => b.bitrate.compareTo(a.bitrate)))
        .firstOrNull;

    final selectedByHeight = <int, VideoStreamInfo>{};
    for (final stream in manifest.hls.whereType<VideoStreamInfo>()) {
      final height = stream.videoResolution.height;
      final existing = selectedByHeight[height];
      if (existing == null ||
          (!existing.videoCodec.startsWith('avc1') &&
              stream.videoCodec.startsWith('avc1'))) {
        selectedByHeight[height] = stream;
      }
    }

    final sortedHeights = selectedByHeight.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    return sortedHeights
        .map(
          (h) => YoutubeTrailerStream(
            resolutionHeight: h,
            videoUrl: selectedByHeight[h]!.url.toString(),
            audioUrl: bestAudio?.url.toString(),
          ),
        )
        .toList();
  }

  static List<YoutubeTrailerStream> _parseMuxedStreams(
      StreamManifest manifest) {
    final selectedByHeight = <int, MuxedStreamInfo>{};
    for (final stream in manifest.muxed) {
      final height = stream.videoResolution.height;
      final existing = selectedByHeight[height];
      if (existing == null || stream.bitrate.compareTo(existing.bitrate) > 0) {
        selectedByHeight[height] = stream;
      }
    }

    final sortedHeights = selectedByHeight.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    return sortedHeights
        .map(
          (h) => YoutubeTrailerStream(
            resolutionHeight: h,
            videoUrl: selectedByHeight[h]!.url.toString(),
          ),
        )
        .toList();
  }
}

class _HeaderBypassHttpClient extends YoutubeHttpClient {
  @override
  head(Uri url, {Map<String, String>? headers}) => super.head(
        url.host.endsWith('googlevideo.com')
            ? Uri.https('www.google.com', '/generate_204')
            : url,
        headers: headers,
      );
}

class LocalHeaderRelay {
  HttpServer? _server;
  final HttpClient _httpClient = HttpClient();
  final Map<String, ({String targetUrl, Map<String, String> headers})>
      _endpoints = {};
  int _nextId = 0;

  Future<String> registerUrl(
    String targetUrl,
    Map<String, String> headers,
  ) async {
    _server ??= await _bootServer();
    final route = '/stream_${_nextId++}';
    _endpoints[route] = (targetUrl: targetUrl, headers: headers);
    return 'http://127.0.0.1:${_server!.port}$route';
  }

  Future<HttpServer> _bootServer() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(_handleRequest);
    return server;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final mapping = _endpoints[request.uri.path];
    if (mapping == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    try {
      final upstream = await _httpClient.openUrl(
        request.method,
        Uri.parse(mapping.targetUrl),
      );
      mapping.headers.forEach(upstream.headers.set);

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader != null) {
        upstream.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final upstreamResponse = await upstream.close();
      request.response.statusCode = upstreamResponse.statusCode;

      if (upstreamResponse.headers.contentType != null) {
        request.response.headers.contentType =
            upstreamResponse.headers.contentType;
      }
      if (upstreamResponse.contentLength >= 0) {
        request.response.contentLength = upstreamResponse.contentLength;
      }

      for (final headerName in const [
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
      ]) {
        final val = upstreamResponse.headers.value(headerName);
        if (val != null) {
          request.response.headers.set(headerName, val);
        }
      }

      await upstreamResponse.pipe(request.response);
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _endpoints.clear();
    _httpClient.close(force: true);
    await _server?.close(force: true);
    _server = null;
  }
}
