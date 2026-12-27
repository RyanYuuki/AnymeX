import 'dart:async';

import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/services/player/mini_player_service.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as hive;
import 'package:anymex/models/Media/media.dart' as anymex;
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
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
  final PlayerController? existingController;

  const DownloadedWatchPage({
    super.key,
    required this.episode,
    required this.allEpisodes,
    required this.meta,
    required this.summary,
    this.existingController,
  });

  @override
  State<DownloadedWatchPage> createState() => _DownloadedWatchPageState();
}

class _DownloadedWatchPageState extends State<DownloadedWatchPage> {
  late PlayerController _controller;
  late DownloadedEpisodeMeta _currentEpMeta;
  final downloadController = Get.find<DownloadController>();
  StreamSubscription? _episodeSub;

  @override
  void initState() {
    super.initState();
    _currentEpMeta = widget.episode;
    _initPlayer(_currentEpMeta);

    _episodeSub = _controller.currentEpisode.listen((episode) {
      if (_currentEpMeta.number != episode.number) {
        _saveProgress();
      }
      final matchingMeta = widget.allEpisodes.firstWhereOrNull(
        (e) => e.episode.number == episode.number,
      );
      if (matchingMeta != null && mounted) {
        setState(() {
          _currentEpMeta = matchingMeta;
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppNavHistory.instance.markAsPlayerRoute(ModalRoute.of(context));
  }

  List<Episode> get _episodeList => widget.allEpisodes.map((e) {
        final ep = e.episode;
        ep.link = e.filePath;
        ep.videoTracks = [
          hive.Video(
            url: e.filePath,
            quality: 'Offline',
            originalUrl: e.filePath,
            subtitles: e.subtitles,
            audios: e.audios,
          )
        ];
        return ep;
      }).toList();

  void _initPlayer(DownloadedEpisodeMeta epMeta) {
    final miniPlayer = MiniPlayerService.instance;
    if (widget.existingController != null &&
        !widget.existingController!.isClosed) {
      _controller = widget.existingController!;
      if (Get.isRegistered<PlayerController>()) {
        if (!identical(Get.find<PlayerController>(), _controller)) {
          Get.delete<PlayerController>(force: true);
          Get.put(_controller);
        }
      } else {
        Get.put(_controller);
      }
    } else {
      miniPlayer.prepareForNewPlayback();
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

    miniPlayer.attach(
      controller: _controller,
      onCloseCleanup: _saveProgress,
      restoreBuilder: (c) {
        final match = widget.allEpisodes.firstWhereOrNull(
              (e) => e.episode.number == c.currentEpisode.value.number,
            ) ??
            widget.episode;
        return DownloadedWatchPage(
          episode: match,
          allEpisodes: widget.allEpisodes,
          meta: widget.meta,
          summary: widget.summary,
          existingController: c,
        );
      },
    );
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
    _episodeSub?.cancel();
    final miniPlayer = MiniPlayerService.instance;
    if (miniPlayer.isOwning(_controller)) {
      super.dispose();
      return;
    }
    miniPlayer.detachIfMatches(_controller);
    Get.delete<PlayerController>(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        MiniPlayerService.instance.minimize(target: _controller);
        Navigator.of(context).pop();
      },
      child: Theme(
        data: Theme.of(context).copyWith(
          focusColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: Scaffold(
          body: Stack(
            children: [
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
        ),
      ),
    );
  }
}
