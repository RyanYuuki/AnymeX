import 'dart:async';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Batch / Full-Season `yt-dlp` download dialog with an episode range slider,
/// quick preset chips (Full Season, First 3/5, etc.), folder picker, MKV/MP4
/// selector, separate/soft subtitle toggle, and editable `-N` connection count.
class YtDlpBatchDownloadDialog extends StatefulWidget {
  final String animeTitle;
  final List<Episode> episodes;
  final Source source;
  final String? posterUrl;
  final String? mediaId;
  final String? idMal;
  final String? serviceType;

  const YtDlpBatchDownloadDialog({
    super.key,
    required this.animeTitle,
    required this.episodes,
    required this.source,
    this.posterUrl,
    this.mediaId,
    this.idMal,
    this.serviceType,
  });

  static Future<void> show(
    BuildContext context, {
    required String animeTitle,
    required List<Episode> episodes,
    required Source source,
    String? posterUrl,
    String? mediaId,
    String? idMal,
    String? serviceType,
  }) async {
    if (episodes.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => YtDlpBatchDownloadDialog(
        animeTitle: animeTitle,
        episodes: episodes,
        source: source,
        posterUrl: posterUrl,
        mediaId: mediaId,
        idMal: idMal,
        serviceType: serviceType,
      ),
    );
  }

  @override
  State<YtDlpBatchDownloadDialog> createState() =>
      _YtDlpBatchDownloadDialogState();
}

class _YtDlpBatchDownloadDialogState extends State<YtDlpBatchDownloadDialog> {
  late RangeValues _range;
  late final TextEditingController _connectionsCtrl;
  late final TextEditingController _startEpCtrl;
  late final TextEditingController _endEpCtrl;
  late final FocusNode _startEpFocus;
  late final FocusNode _endEpFocus;
  String _baseDir = '';
  bool _createAnimeFolder = true;
  String _containerFormat = 'mkv';
  String _subMode = 'separate';
  String _audioPref = 'auto';
  String _quality = '1080';
  int _parallelEpisodes = 1;

  // Live server picker state (matches the first episode of the selected range).
  final List<hive.Video> _servers = [];
  hive.Video? _selectedServer;
  bool _useAutoRules = false;
  bool _userPickedServer = false;
  bool _isLoadingServers = false;
  String? _serversError;
  String? _cancelToken;
  StreamSubscription? _serverSub;
  Episode? _scannedEpisode;
  String? _fetchedForEpisodeKey;

  int get _total => widget.episodes.length;

  @override
  void initState() {
    super.initState();
    _range = RangeValues(1, _total.toDouble());
    _containerFormat =
        DownloadKeys.ytDlpContainerFormat.get<String>('mkv') == 'mp4'
            ? 'mp4'
            : 'mkv';
    _subMode = YtDlpDownloaderService.normalizeSubMode(
      DownloadKeys.ytDlpSubMode.get<String>('separate'),
    );
    _audioPref = YtDlpDownloaderService.normalizeAudioPref(
      DownloadKeys.ytDlpAudioPref.get<String>('auto'),
    );
    _createAnimeFolder = DownloadKeys.ytDlpCreateAnimeFolder.get<bool>(true);
    final savedN = DownloadKeys.ytDlpConnections.get<int>(4).clamp(1, 64);
    _connectionsCtrl = TextEditingController(text: savedN.toString());
    _startEpCtrl = TextEditingController(text: '1');
    _endEpCtrl = TextEditingController(text: _total.toString());
    _startEpFocus = FocusNode()..addListener(_onStartEpFocusChange);
    _endEpFocus = FocusNode()..addListener(_onEndEpFocusChange);

    ExternalToolsService.resolveYtDlpDownloadsDir().then((dir) {
      if (mounted) {
        setState(() => _baseDir = dir.path);
      }
    });

    unawaited(_fetchServersForEpisode(widget.episodes.first));
  }

  @override
  void dispose() {
    _serverSub?.cancel();
    if (_cancelToken != null) {
      widget.source.cancelRequest(_cancelToken!);
    }
    _connectionsCtrl.dispose();
    _startEpFocus.removeListener(_onStartEpFocusChange);
    _endEpFocus.removeListener(_onEndEpFocusChange);
    _startEpFocus.dispose();
    _endEpFocus.dispose();
    _startEpCtrl.dispose();
    _endEpCtrl.dispose();
    super.dispose();
  }

  void _onStartEpFocusChange() {
    if (_startEpFocus.hasFocus) {
      _startEpCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _startEpCtrl.text.length,
      );
    } else {
      _commitStartEpInput();
    }
  }

  void _onEndEpFocusChange() {
    if (_endEpFocus.hasFocus) {
      _endEpCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _endEpCtrl.text.length,
      );
    } else {
      _commitEndEpInput();
    }
  }

  void _setRange(RangeValues next, {bool syncText = true}) {
    final start = next.start.round().clamp(1, _total);
    final end = next.end.round().clamp(start, _total);
    final clamped = RangeValues(start.toDouble(), end.toDouble());
    setState(() => _range = clamped);
    if (syncText) {
      final startStr = start.toString();
      final endStr = end.toString();
      if (_startEpCtrl.text != startStr) {
        _startEpCtrl.text = startStr;
      }
      if (_endEpCtrl.text != endStr) {
        _endEpCtrl.text = endStr;
      }
    }
  }

  void _onStartEpChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return;
    final end = _range.end.round();
    if (parsed >= 1 && parsed <= end) {
      setState(() => _range = RangeValues(parsed.toDouble(), end.toDouble()));
    }
  }

  void _onEndEpChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return;
    final start = _range.start.round();
    if (parsed >= start && parsed <= _total) {
      setState(() => _range = RangeValues(start.toDouble(), parsed.toDouble()));
    }
  }

  void _commitStartEpInput() {
    if (!mounted) return;
    final parsed = int.tryParse(_startEpCtrl.text.trim());
    final start = (parsed ?? _range.start.round()).clamp(1, _total);
    var end = _range.end.round().clamp(1, _total);
    if (start > end) {
      end = start;
    }
    _setRange(RangeValues(start.toDouble(), end.toDouble()));
  }

  void _commitEndEpInput() {
    if (!mounted) return;
    final parsed = int.tryParse(_endEpCtrl.text.trim());
    final end = (parsed ?? _range.end.round()).clamp(1, _total);
    var start = _range.start.round().clamp(1, _total);
    if (end < start) {
      start = end;
    }
    _setRange(RangeValues(start.toDouble(), end.toDouble()));
  }

  void _commitRangeInputs() {
    if (_total <= 1) return;
    if (_endEpFocus.hasFocus) {
      _commitEndEpInput();
      _commitStartEpInput();
    } else {
      _commitStartEpInput();
      _commitEndEpInput();
    }
  }

  Widget _buildInlineEpField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String semanticLabel,
    required TextInputAction textInputAction,
    required Color primary,
    required double width,
    required ValueChanged<String> onChanged,
    required VoidCallback onSubmitted,
  }) {
    return Semantics(
      label: semanticLabel,
      textField: true,
      child: Tooltip(
        message: '$semanticLabel (1–$_total)',
        child: SizedBox(
          width: width,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: TextInputType.number,
            textInputAction: textInputAction,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(_total.toString().length),
            ],
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 5,
              ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.08),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(
                  color: primary,
                  width: 1.4,
                ),
              ),
            ),
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ),
    );
  }

  String _episodeKey(Episode ep) => '${ep.number}|${ep.link}';

  Future<void> _fetchServersForEpisode(Episode ep) async {
    _serverSub?.cancel();
    if (_cancelToken != null) {
      widget.source.cancelRequest(_cancelToken!);
      _cancelToken = null;
    }

    if (!mounted) return;
    setState(() {
      _servers.clear();
      _selectedServer = null;
      _userPickedServer = false;
      _useAutoRules = false;
      _isLoadingServers = true;
      _serversError = null;
      _scannedEpisode = ep;
      _fetchedForEpisodeKey = _episodeKey(ep);
    });

    final token =
        'ytdlp_batch_${DateTime.now().millisecondsSinceEpoch}_${ep.number}';
    _cancelToken = token;

    final deEpisode = XEpisode(
      episodeNumber: ep.number,
      url: ep.link,
      sortMap: ep.sortMap.isEmpty ? null : ep.sortMap,
    );

    void addServer(hive.Video nextVideo) {
      if (!mounted || _cancelToken != token) return;
      final exists = _servers.any((existing) =>
          existing.quality == nextVideo.quality &&
          existing.originalUrl == nextVideo.originalUrl);
      if (exists) return;
      setState(() {
        _servers.add(nextVideo);
        if (!_userPickedServer) {
          _selectedServer = YtDlpDownloaderService.pickBestVideoTrack(
            _servers,
            preferredQuality: _quality,
            audioPref: _audioPref,
            subMode: _subMode,
          );
        }
      });
    }

    try {
      final stream = widget.source.methods.getVideoListStream(
        deEpisode,
        parameters: SourceParams(cancelToken: token),
      );
      if (stream != null) {
        _serverSub = stream.listen(
          (raw) => addServer(hive.Video.fromVideo(raw)),
          onError: (e) {
            if (!mounted || _cancelToken != token) return;
            setState(() {
              _serversError = e.toString();
              _isLoadingServers = false;
            });
          },
          onDone: () {
            if (!mounted || _cancelToken != token) return;
            setState(() {
              _isLoadingServers = false;
              if (_servers.isEmpty && _serversError == null) {
                _useAutoRules = true;
              }
            });
          },
        );
      } else {
        final rawList = await widget.source.methods.getVideoList(
          deEpisode,
          parameters: SourceParams(cancelToken: token),
        );
        if (!mounted || _cancelToken != token) return;
        for (final raw in rawList) {
          final nextVideo = hive.Video.fromVideo(raw);
          final exists = _servers.any((existing) =>
              existing.quality == nextVideo.quality &&
              existing.originalUrl == nextVideo.originalUrl);
          if (!exists) _servers.add(nextVideo);
        }
        setState(() {
          if (_servers.isNotEmpty) {
            _selectedServer = YtDlpDownloaderService.pickBestVideoTrack(
              _servers,
              preferredQuality: _quality,
              audioPref: _audioPref,
              subMode: _subMode,
            );
          } else {
            _useAutoRules = true;
          }
          _isLoadingServers = false;
        });
      }
    } catch (e) {
      if (!mounted || _cancelToken != token) return;
      setState(() {
        _serversError = e.toString();
        _isLoadingServers = false;
        if (_servers.isEmpty) _useAutoRules = true;
      });
    }
  }

  void _selectServer(hive.Video video) {
    setState(() {
      _useAutoRules = false;
      _userPickedServer = true;
      _selectedServer = video;
      if (YtDlpDownloaderService.isHardSubStream(video)) {
        _subMode = 'hard';
      }
    });
  }

  void _selectAutoMode() {
    setState(() {
      _useAutoRules = true;
      _userPickedServer = true;
    });
  }

  void _showTracksDialog(hive.Video video) {
    final primary = context.theme.colorScheme.primary;
    final subtitles = video.subtitles ?? const [];
    final audios = video.audios ?? const [];

    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xF214151B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 420),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.video_library_rounded, color: primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        video.quality ?? 'Server Tracks',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded,
                          color: Colors.white70, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Subtitles (${subtitles.length})',
                          style: TextStyle(
                            color: primary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (subtitles.isEmpty)
                          Text(
                            'No subtitle tracks listed.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 11.5,
                            ),
                          )
                        else
                          for (final s in subtitles)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.subtitles_rounded,
                                      size: 14, color: primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      s.label ?? s.file ?? 'Unknown',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        const SizedBox(height: 12),
                        Text(
                          'Audio Tracks (${audios.length})',
                          style: TextStyle(
                            color: primary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (audios.isEmpty)
                          Text(
                            'No separate audio tracks listed.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 11.5,
                            ),
                          )
                        else
                          for (final a in audios)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.audiotrack_rounded,
                                      size: 14, color: Colors.purpleAccent),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      a.label ?? a.file ?? 'Unknown',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _parseConnections() {
    final parsed = int.tryParse(_connectionsCtrl.text.trim()) ?? 4;
    return parsed.clamp(1, 64);
  }

  Future<void> _pickFolder() async {
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose Download Folder',
      initialDirectory: _baseDir.isNotEmpty ? _baseDir : null,
    );
    if (picked != null && picked.trim().isNotEmpty && mounted) {
      setState(() => _baseDir = picked.trim());
      DownloadKeys.ytDlpDownloadsPath.set(picked.trim());
    }
  }

  List<Episode> _selectedEpisodes() {
    final startIdx = (_range.start.round() - 1).clamp(0, _total - 1);
    final endIdx = (_range.end.round() - 1).clamp(startIdx, _total - 1);
    return widget.episodes.sublist(startIdx, endIdx + 1);
  }

  void _start() {
    _commitRangeInputs();
    final selected = _selectedEpisodes();
    final connections = _parseConnections();

    DownloadKeys.ytDlpCreateAnimeFolder.set(_createAnimeFolder);
    DownloadKeys.ytDlpContainerFormat.set(_containerFormat);
    DownloadKeys.ytDlpSubMode.set(_subMode);
    DownloadKeys.ytDlpAudioPref.set(_audioPref);
    DownloadKeys.ytDlpEmbedSubs.set(_subMode != 'none');
    DownloadKeys.ytDlpConnections.set(connections);
    if (_baseDir.isNotEmpty) {
      DownloadKeys.ytDlpDownloadsPath.set(_baseDir);
    }

    final pickedServer = (!_useAutoRules) ? _selectedServer : null;
    final pickedIsHls = pickedServer != null
        ? YtDlpDownloaderService.isHlsStream(pickedServer)
        : null;

    Navigator.of(context).pop();

    unawaited(YtDlpDownloaderService.to.downloadEpisodeBatch(
      animeTitle: widget.animeTitle,
      episodes: selected,
      source: widget.source,
      preferredQuality: _quality,
      audioPref: _audioPref,
      preferredServerLabel: pickedServer?.quality,
      preferredIsHls: pickedIsHls,
      cachedFirstEpisodeVideo: pickedServer,
      cachedFirstEpisodeKey:
          pickedServer != null ? _fetchedForEpisodeKey : null,
      containerFormat: _containerFormat,
      subMode: _subMode,
      connections: connections,
      parallelEpisodes: _parallelEpisodes,
      customOutputDir: _baseDir.isNotEmpty ? _baseDir : null,
      createAnimeSubfolder: _createAnimeFolder,
      posterUrl: widget.posterUrl,
      mediaId: widget.mediaId,
      idMal: widget.idMal,
      serviceType: widget.serviceType,
    ));
  }

  String _subModeHint() {
    final picked = (!_useAutoRules) ? _selectedServer : null;
    if (picked != null &&
        YtDlpDownloaderService.isHardSubStream(picked) &&
        _subMode == 'hard') {
      return 'Selected stream is already hardsubbed — downloads losslessly with no re-encoding.';
    }
    switch (_subMode) {
      case 'embed':
        return 'Muxes toggleable soft subtitle track (lossless, no re-encoding).';
      case 'hard':
        return 'Uses native hardsub stream when available; burns subtitles with FFmpeg otherwise.';
      case 'none':
        return 'No external subtitles saved or muxed.';
      default:
        return 'Saves .ass/.srt/.vtt beside the video file.';
    }
  }

  Widget _buildServerPicker(Color primary) {
    final epLabel = _scannedEpisode?.number ?? widget.episodes.first.number;
    final srcName = (widget.source.name ?? 'Source').toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose Quality / Server (EP $epLabel)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$srcName · AUTO-MATCHED FOR BATCH',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _QuickChip(
              label: 'Auto Rules',
              selected: _useAutoRules,
              primary: primary,
              onTap: _selectAutoMode,
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: 'Rescan servers from EP ${_selectedEpisodes().first.number}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _fetchServersForEpisode(_selectedEpisodes().first),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (_servers.isEmpty && _isLoadingServers)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Scanning servers for EP $epLabel...',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          )
        else if (_servers.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Text(
              _serversError != null
                  ? 'Could not load servers (using Auto Rules below).'
                  : 'No servers returned (using Auto Rules below).',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 11.5,
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 210),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _servers.length + (_isLoadingServers ? 1 : 0),
              itemBuilder: (_, index) {
                if (index == _servers.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Scanning for more servers...',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final video = _servers[index];
                final quality = video.quality ?? 'Unknown';
                final isSelected = !_useAutoRules &&
                    _selectedServer != null &&
                    _selectedServer!.quality == video.quality &&
                    _selectedServer!.originalUrl == video.originalUrl;
                final isHls = YtDlpDownloaderService.isHlsStream(video);
                final subCount = video.subtitles?.length ?? 0;
                final audioCount = video.audios?.length ?? 0;
                final hasTracks = subCount > 0 || audioCount > 0;

                return InkWell(
                  onTap: () => _selectServer(video),
                  borderRadius: BorderRadius.circular(11),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    margin: const EdgeInsets.only(bottom: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: isSelected
                            ? primary.withValues(alpha: 0.72)
                            : Colors.white.withValues(alpha: 0.1),
                        width: isSelected ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected ? primary : Colors.transparent,
                            border: Border.all(
                              color: isSelected
                                  ? primary
                                  : Colors.white.withValues(alpha: 0.35),
                              width: 1.6,
                            ),
                          ),
                          child: isSelected
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: context.theme.colorScheme.onPrimary,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            quality,
                            style: TextStyle(
                              color: isSelected ? primary : Colors.white,
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (subCount > 0) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => _showTracksDialog(video),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.subtitles,
                                      size: 10, color: primary),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$subCount',
                                    style: TextStyle(
                                      color: primary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (audioCount > 0) ...[
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => _showTracksDialog(video),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.purple.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: Colors.purple.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.audiotrack,
                                      size: 10, color: Colors.purpleAccent),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$audioCount',
                                    style: const TextStyle(
                                      color: Colors.purpleAccent,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (hasTracks) ...[
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => _showTracksDialog(video),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: (isHls ? Colors.orange : Colors.green)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: (isHls ? Colors.orange : Colors.green)
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            isHls ? 'HLS' : 'DIRECT',
                            style: TextStyle(
                              color: isHls
                                  ? Colors.orangeAccent
                                  : Colors.greenAccent,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final primary = theme.colorScheme.primary;
    final startEp = _range.start.round();
    final endEp = _range.end.round();
    final count = (endEp - startEp + 1).clamp(1, _total);

    return Dialog(
      backgroundColor: const Color(0xF214151B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: primary, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Season Download (AnymeX Downloader)',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$count ep${count == 1 ? '' : 's'}',
                        style: TextStyle(
                          color: primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_total <= 1)
                  Text(
                    'Episode Range: EP $startEp → EP $endEp (of $_total)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Episode Range: EP',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _buildInlineEpField(
                        controller: _startEpCtrl,
                        focusNode: _startEpFocus,
                        semanticLabel: 'Start episode',
                        textInputAction: TextInputAction.next,
                        primary: primary,
                        width: (_total.toString().length * 9.0 + 20.0)
                            .clamp(40.0, 68.0),
                        onChanged: _onStartEpChanged,
                        onSubmitted: () {
                          _commitStartEpInput();
                          _endEpFocus.requestFocus();
                        },
                      ),
                      Text(
                        '→ EP',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _buildInlineEpField(
                        controller: _endEpCtrl,
                        focusNode: _endEpFocus,
                        semanticLabel: 'End episode',
                        textInputAction: TextInputAction.done,
                        primary: primary,
                        width: (_total.toString().length * 9.0 + 20.0)
                            .clamp(40.0, 68.0),
                        onChanged: _onEndEpChanged,
                        onSubmitted: () {
                          _commitEndEpInput();
                          _endEpFocus.unfocus();
                        },
                      ),
                      Text(
                        '(of $_total)',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                if (_total > 1)
                  RangeSlider(
                    values: _range,
                    min: 1,
                    max: _total.toDouble(),
                    divisions: _total - 1,
                    activeColor: primary,
                    labels: RangeLabels('EP $startEp', 'EP $endEp'),
                    onChanged: (v) => _setRange(v),
                  ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _QuickChip(
                      label: 'Full Season',
                      selected: startEp == 1 && endEp == _total,
                      primary: primary,
                      onTap: () => _setRange(RangeValues(1, _total.toDouble())),
                    ),
                    if (_total >= 3)
                      _QuickChip(
                        label: 'First 3',
                        selected: startEp == 1 && endEp == 3,
                        primary: primary,
                        onTap: () => _setRange(const RangeValues(1, 3)),
                      ),
                    if (_total >= 5)
                      _QuickChip(
                        label: 'First 5',
                        selected: startEp == 1 && endEp == 5,
                        primary: primary,
                        onTap: () => _setRange(const RangeValues(1, 5)),
                      ),
                    if (_total >= 6)
                      _QuickChip(
                        label: 'Last 5',
                        selected: startEp == _total - 4 && endEp == _total,
                        primary: primary,
                        onTap: () => _setRange(
                          RangeValues(
                            (_total - 4).toDouble(),
                            _total.toDouble(),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Download Folder',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          _baseDir.isEmpty ? 'Loading...' : _baseDir,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _pickFolder,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        side: BorderSide(color: primary.withValues(alpha: 0.55)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Browse', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setState(() => _createAnimeFolder = !_createAnimeFolder),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Create anime subfolder (${ExternalToolsService.sanitizeFileName(widget.animeTitle)})',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Switch(
                        value: _createAnimeFolder,
                        activeColor: primary,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => setState(() => _createAnimeFolder = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildServerPicker(primary),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_useAutoRules) ...[
                      Expanded(
                        flex: 3,
                        child: _MiniSegmented(
                          label: 'Audio',
                          options: const ['auto', 'sub', 'dub'],
                          labels: const ['Auto', 'Sub', 'Dub'],
                          selected: _audioPref,
                          primary: primary,
                          onChanged: (v) => setState(() => _audioPref = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: _MiniSegmented(
                        label: 'Container',
                        options: const ['mkv', 'mp4'],
                        labels: const ['MKV', 'MP4'],
                        selected: _containerFormat,
                        primary: primary,
                        onChanged: (v) => setState(() => _containerFormat = v),
                      ),
                    ),
                    if (!_useAutoRules) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: _MiniSegmented(
                          label: 'Parallel Eps',
                          options: const ['1', '2', '3'],
                          labels: const ['1', '2', '3'],
                          selected: _parallelEpisodes.toString(),
                          primary: primary,
                          onChanged: (v) =>
                              setState(() => _parallelEpisodes = int.parse(v)),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                _MiniSegmented(
                  label: 'Subtitles',
                  options: const ['separate', 'embed', 'hard', 'none'],
                  labels: const ['Sep', 'Soft', 'Hard', 'Off'],
                  selected: _subMode,
                  primary: primary,
                  onChanged: (v) => setState(() => _subMode = v),
                ),
                const SizedBox(height: 4),
                Text(
                  _subModeHint(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 10.5,
                  ),
                ),
                if (_useAutoRules) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniSegmented(
                          label: 'Preferred Quality',
                          options: const ['1080', '720', 'best'],
                          labels: const ['1080p', '720p', 'Best'],
                          selected: _quality,
                          primary: primary,
                          onChanged: (v) => setState(() => _quality = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MiniSegmented(
                          label: 'Parallel Eps',
                          options: const ['1', '2', '3'],
                          labels: const ['1', '2', '3'],
                          selected: _parallelEpisodes.toString(),
                          primary: primary,
                          onChanged: (v) =>
                              setState(() => _parallelEpisodes = int.parse(v)),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Connections per Episode (-N, type 1–64)',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    SizedBox(
                      width: 72,
                      child: TextField(
                        controller: _connectionsCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 9,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final n in const [4, 8, 16, 32]) ...[
                      if (n != 4) const SizedBox(width: 5),
                      Expanded(
                        child: _QuickChip(
                          label: '$n',
                          selected: _parseConnections() == n,
                          primary: primary,
                          onTap: () => setState(
                            () => _connectionsCtrl.text = n.toString(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _start,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text('Download $count ep${count == 1 ? '' : 's'}'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color primary;
  final VoidCallback onTap;

  const _QuickChip({
    required this.label,
    required this.selected,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? primary.withValues(alpha: 0.75)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? primary : Colors.white.withValues(alpha: 0.8),
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _MiniSegmented extends StatelessWidget {
  final String label;
  final List<String> options;
  final List<String> labels;
  final String selected;
  final Color primary;
  final ValueChanged<String> onChanged;

  const _MiniSegmented({
    required this.label,
    required this.options,
    required this.labels,
    required this.selected,
    required this.primary,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            for (int i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: _QuickChip(
                  label: labels[i],
                  selected: selected == options[i],
                  primary: primary,
                  onTap: () => onChanged(options[i]),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
