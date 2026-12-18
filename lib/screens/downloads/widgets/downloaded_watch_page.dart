import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/models/Media/media.dart' as anymex;
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ambient_background.dart';
import 'package:anymex/screens/anime/watch/controls/themes/setup/themed_controls.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/double_tap_seek.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/episodes_pane.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/overlay.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/subtitle_text.dart';
import 'package:anymex/screens/anime/widgets/media_indicator.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/shader_osd.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/source_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/audio_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/buffering_overlay.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/speed_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/sync_subs_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/tracks_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/player_settings_pane.dart';
import 'package:anymex/services/cast/widgets/cast_device_dialog.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class DownloadedWatchPage extends StatefulWidget {
  final DownloadedEpisodeMeta episode;
  final List<DownloadedEpisodeMeta> allEpisodes;
  final DownloadedMediaMeta meta;
  final DownloadedMediaSummary summary;

  const DownloadedWatchPage({
    super.key,
    required this.episode,
    required this.allEpisodes,
    required this.meta,
    required this.summary,
  });

  @override
  State<DownloadedWatchPage> createState() => _DownloadedWatchPageState();
}

class _DownloadedWatchPageState extends State<DownloadedWatchPage> {
  late PlayerController _controller;
  late DownloadedEpisodeMeta _currentEpMeta;
  final downloadController = Get.find<DownloadController>();

  @override
  void initState() {
    super.initState();
    _currentEpMeta = widget.episode;
    _initPlayer(_currentEpMeta);

    _controller.currentEpisode.listen((episode) {
      if (_currentEpMeta.number != episode.number) {
        _saveProgress();
      }
      final matchingMeta = widget.allEpisodes.firstWhereOrNull(
        (e) => e.episode.number == episode.number,
      );
      if (matchingMeta != null) {
        setState(() {
          _currentEpMeta = matchingMeta;
        });
      }
    });
  }

  List<Episode> get _episodeList => widget.allEpisodes.map((e) {
        final ep = e.episode;
        ep.link = e.filePath;
        if (e.subtitles != null) {
          ep.videoTracks = [
            hive.Video(
              url: e.filePath,
              quality: 'Offline',
              originalUrl: e.filePath,
              subtitles: e.subtitles,
            )
          ];
        } else {
          ep.videoTracks = [
            hive.Video(
              url: e.filePath,
              quality: 'Offline',
              originalUrl: e.filePath,
            )
          ];
        }
        return ep;
      }).toList();

  void _initPlayer(DownloadedEpisodeMeta epMeta) {
    if (Get.isRegistered<PlayerController>()) {
      Get.delete<PlayerController>(force: true);
    }

    final savedTs = epMeta.episode.timeStampInMilliseconds ?? 0;

    _controller = Get.put(PlayerController.offline(
      folderName: widget.summary.title,
      itemName: widget.summary.folderName,
      videoPath: epMeta.filePath,
      episode: epMeta.episode..timeStampInMilliseconds = savedTs,
      episodeList: _episodeList,
      anilistData: anymex.Media(serviceType: ServicesType.simkl)
        ..title = widget.summary.title,
      subtitles: epMeta.subtitles,
    ));
  }

  Future<void> _saveProgress() async {
    final pos = _controller.currentPosition.value.inMilliseconds;
    final dur = _controller.episodeDuration.value.inMilliseconds;
    if (dur <= 0) return;

    await downloadController.updateEpisodeProgress(
      widget.summary.extensionName,
      widget.summary.folderName,
      _currentEpMeta.number,
      _currentEpMeta.sortMap,
      pos,
      dur,
    );
  }

  @override
  void deactivate() {
    _saveProgress();
    super.deactivate();
  }

  @override
  void dispose() {
    Get.delete<PlayerController>(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
        data: Theme.of(context).copyWith(
          focusColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: AmbientBackground(controller: _controller),
              ),
              Obx(() => _controller.videoWidget),
              PlayerOverlay(controller: _controller),
              BufferingOverlay(controller: _controller),
              if (!PlayerKeys.useLibass.get<bool>(false))
                SubtitleText(controller: _controller),
              DoubleTapSeekWidget(controller: _controller),
              ExcludeFocus(
                excluding: !_controller.showControls.value,
                child: const Align(
                  alignment: Alignment.center,
                  child: ThemedCenterControls(),
                ),
              ),
              ExcludeFocus(
                excluding: !_controller.showControls.value,
                child: const Align(
                  alignment: Alignment.topCenter,
                  child: ThemedTopControls(),
                ),
              ),
              ExcludeFocus(
                excluding: !_controller.showControls.value,
                child: const Align(
                  alignment: Alignment.bottomCenter,
                  child: ThemedBottomControls(),
                ),
              ),
              MediaIndicatorBuilder(
                isVolumeIndicator: false,
                controller: _controller,
              ),
              MediaIndicatorBuilder(
                isVolumeIndicator: true,
                controller: _controller,
              ),
              ShaderOsd(controller: _controller),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: SourcePopup(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: TracksPopup(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: AudioPopup(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: SyncSubsPopup(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: EpisodesPane(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: SpeedPopup(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: PlayerSettingsPane(controller: _controller),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                left: 0,
                child: CastDevicePane(controller: _controller),
              ),
            ],
          ),
        ));
  }
}
