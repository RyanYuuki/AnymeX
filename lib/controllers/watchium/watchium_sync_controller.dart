import 'dart:async';

import 'package:anymex/controllers/watchium/watchium_models.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/database/isar_models/video.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/l10n_extension.dart';

const _syncDriftThresholdSec = 5.0;
const _hardSeekThresholdSec = 2.5;
const _softCatchupMinSec = 0.5;
const _heartbeatInterval = Duration(milliseconds: 1500);
const _suppressOutgoingMs = 1200;

class WatchiumSyncController extends GetxController {
  final PlayerController playerController;

  WatchiumSyncController({required this.playerController});

  late final WatchiumService _watchium;
  Timer? _heartbeatTimer;
  int _suppressOutgoingUntilMs = 0;
  bool _speedSlowedForSync = false;
  double _targetRate = 1.0;

  Worker? _playbackWorker;
  Worker? _episodeWorker;
  Worker? _seekWorker;
  Worker? _rateWorker;
  Worker? _serverWorker;
  Worker? _roomStateWorker;
  Worker? _isHostWorker;
  Worker? _followModeWorker;

  String _lastSyncedEpisodeNumber = '';
  double _lastSentPositionSec = 0.0;
  bool _listenersSetupForHost = false;

  final RxBool isOutOfSync = false.obs;

  bool get _isSuppressed =>
      DateTime.now().millisecondsSinceEpoch < _suppressOutgoingUntilMs;

  void _suppressOutgoing() {
    _suppressOutgoingUntilMs =
        DateTime.now().millisecondsSinceEpoch + _suppressOutgoingMs;
  }

  @override
  void onInit() {
    super.onInit();
    _watchium = Get.find<WatchiumService>();
    _targetRate = playerController.playbackSpeed.value;
    _setupListeners();
  }

  void _setupListeners() {
    _isHostWorker = ever(_watchium.isHost, (isHost) {
      if (isHost && !_listenersSetupForHost) {
        Logger.i(
            'WatchiumSync: Role changed to HOST, setting up host listeners',
            'WATCHIUM_SYNC');
        _teardownRoleListeners();
        _setupHostListeners();
        _listenersSetupForHost = true;
      } else if (!isHost && _listenersSetupForHost) {
        Logger.i(
            'WatchiumSync: Role changed to MEMBER, switching to joiner listeners',
            'WATCHIUM_SYNC');
        _teardownRoleListeners();
        _setupJoinerListeners();
        _listenersSetupForHost = false;
      }
    });

    if (_watchium.isHost.value) {
      _setupHostListeners();
      _listenersSetupForHost = true;
    } else {
      _setupJoinerListeners();
      _listenersSetupForHost = false;
    }
  }

  void _setupControlSenders() {
    _playbackWorker = ever(playerController.isPlaying, (playing) {
      if (_isSuppressed || !_watchium.canControlPlayback) return;
      if (playing) {
        _watchium.sendPlay();
      } else {
        _watchium.sendPause();
      }
    });

    _seekWorker = ever(playerController.currentPosition, (pos) {
      final newSec = pos.inMilliseconds / 1000.0;
      if (_isSuppressed || !_watchium.canControlPlayback) {
        _lastSentPositionSec = newSec;
        return;
      }
      final diff = (newSec - _lastSentPositionSec).abs();
      if (diff > 2.0 && _lastSentPositionSec > 0) {
        Logger.d(
            'WatchiumSync: Seek detected (${_lastSentPositionSec.toStringAsFixed(2)}s -> ${newSec.toStringAsFixed(2)}s)',
            'WATCHIUM_SYNC');
        _watchium.sendSeek(newSec);
      }
      _lastSentPositionSec = newSec;
    });

    _rateWorker = ever(playerController.playbackSpeed, (rate) {
      if (_isSuppressed || _speedSlowedForSync || !_watchium.canControlPlayback) {
        return;
      }
      _targetRate = rate;
      _watchium.sendRate(rate);
    });
  }

  void _setupHostListeners() {
    Logger.i('WatchiumSync: Setting up HOST listeners', 'WATCHIUM_SYNC');

    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      final posSec = playerController.currentPosition.value.inMilliseconds / 1000.0;
      final playing = playerController.isPlaying.value;
      _watchium.sendHeartbeat(posSec, playing);
    });

    _setupControlSenders();

    _episodeWorker = ever(playerController.currentEpisode, (episode) {
      if (_isSuppressed) return;
      Logger.i('WatchiumSync: Episode changed to ${episode.number}',
          'WATCHIUM_SYNC');
      _sendContentForCurrentEpisode();
    });

    _serverWorker = ever(playerController.selectedVideo, (video) {
      if (_isSuppressed || video == null) return;
      final idx = playerController.episodeTracks.indexWhere((t) =>
          t.url == video.url ||
          (video.originalUrl != null && t.originalUrl == video.originalUrl));
      if (idx >= 0) {
        _watchium.selectServer(idx.toString());
      }
    });
  }

  void _sendContentForCurrentEpisode() {
    final content = _buildContentFromPlayer(playerController);
    _watchium.setContent(content);
  }

  void _setupJoinerListeners() {
    Logger.i('WatchiumSync: Setting up JOINER listeners', 'WATCHIUM_SYNC');

    _setupControlSenders();

    _roomStateWorker = ever(_watchium.roomState, (state) {
      if (state == null) return;

      final playback = state.playback;
      if (playback == null) return;

      final content = state.content;
      if (content != null) {
        final epKey = '${content.animeId}-${content.episodeNumber}';
        if (epKey != _lastSyncedEpisodeNumber) {
          _lastSyncedEpisodeNumber = epKey;
          Logger.i(
              'WatchiumSync: Host changed content to ep ${content.episodeNumber}',
              'WATCHIUM_SYNC');
          _onHostEpisodeChange(content);
        }
      }

      if (_watchium.followHost.value) {
        _applyHostSync(playback);
      } else {
        _checkSyncStatus(playback);
      }
    });

    _followModeWorker = ever(_watchium.followHost, (isFollowing) {
      if (isFollowing) {
        final state = _watchium.roomState.value;
        if (state != null) {
          final content = state.content;
          if (content != null) {
            _lastSyncedEpisodeNumber = '';
            _onHostEpisodeChange(content);
          }
          final playback = state.playback;
          if (playback != null) {
            _applyHostSync(playback);
          }
        }
      } else {
        _resetSyncSpeed();
        isOutOfSync.value = false;
      }
    });
  }

  void _onHostEpisodeChange(WatchiumAnimeContent content) {
    if (content.availableServers.isEmpty) return;

    if (_watchium.followHost.value) {
      _applyHostEpisodeChange(content);
    } else {
      _showHostEpisodeSnackbar(content);
    }
  }

  void _applyHostEpisodeChange(WatchiumAnimeContent content) {
    _suppressOutgoing();
    final videos = content.availableServers.map((s) => s.toVideo()).toList();
    playerController.episodeTracks.value = videos;

    final previousTrack = playerController.selectedVideo.value;
    final matched = _findBestMatchingTrack(videos, previousTrack);

    if (matched != null) {
      Logger.i(
          'WatchiumSync: Auto-switching to ep ${content.episodeNumber}, server: ${matched.quality ?? matched.originalUrl}',
          'WATCHIUM_SYNC');
      playerController.setServerTrack(matched);
    } else {
      Logger.i(
          'WatchiumSync: No servers for ep ${content.episodeNumber}, opening source selector',
          'WATCHIUM_SYNC');
      playerController.isSourcePaneOpened.value = true;
    }
  }

  Video? _findBestMatchingTrack(List<Video> tracks, Video? previous) {
    if (previous == null || tracks.isEmpty) {
      return tracks.isNotEmpty ? tracks.first : null;
    }

    final exactMatch = tracks.where(
        (t) => t.url == previous.url || t.originalUrl == previous.originalUrl);
    if (exactMatch.isNotEmpty) return exactMatch.first;

    if (previous.quality != null) {
      final qualityMatch = tracks.where((t) => t.quality == previous.quality);
      if (qualityMatch.isNotEmpty) return qualityMatch.first;
    }

    return tracks.first;
  }

  void _showHostEpisodeSnackbar(WatchiumAnimeContent content) {
    final title = content.animeTitle.isNotEmpty
        ? content.animeTitle
        : Get.context!.l10n.theAnimeFallback;
    snackBar(Get.context!.l10n
        .hostSwitchedToEpisodeOf(content.episodeNumber.toString(), title));
    isOutOfSync.value = true;
  }

  void _checkSyncStatus(WatchiumPlayback playback) {
    if (_isSuppressed) return;
    final targetSec = _compensatedPositionSec(playback);
    final localSec =
        playerController.currentPosition.value.inMilliseconds / 1000.0;
    final diff = (targetSec - localSec).abs();
    final wasOutOfSync = isOutOfSync.value;
    isOutOfSync.value = diff > _syncDriftThresholdSec;
    if (isOutOfSync.value && !wasOutOfSync) {
      Logger.d('WatchiumSync: Out of sync (diff=${diff.toStringAsFixed(2)}s)',
          'WATCHIUM_SYNC');
    }
  }

  double _compensatedPositionSec(WatchiumPlayback playback) {
    if (!playback.isPlaying) return playback.positionSec;
    final rttCompensation = _watchium.rttMs.value / 2000.0;
    return playback.positionSec + rttCompensation;
  }

  void _applyHostSync(WatchiumPlayback playback) {
    if (_isSuppressed) return;
    final targetSec = _compensatedPositionSec(playback);
    final localSec =
        playerController.currentPosition.value.inMilliseconds / 1000.0;
    final diff = targetSec - localSec;
    final absDiff = diff.abs();

    if (playback.rate > 0 && (playback.rate - _targetRate).abs() > 0.01) {
      _targetRate = playback.rate;
      if (!_speedSlowedForSync) {
        _suppressOutgoing();
        playerController.setRate(_targetRate);
      }
    }

    if (absDiff > _hardSeekThresholdSec) {
      _resetSyncSpeed();
      _suppressOutgoing();
      Logger.d(
          'WatchiumSync: Hard sync (${localSec.toStringAsFixed(2)}s -> ${targetSec.toStringAsFixed(2)}s)',
          'WATCHIUM_SYNC');
      playerController
          .seekTo(Duration(milliseconds: (targetSec * 1000).round()));
    } else if (playback.isPlaying &&
        diff < -_softCatchupMinSec &&
        absDiff <= _hardSeekThresholdSec) {
      if (!_speedSlowedForSync) {
        _speedSlowedForSync = true;
        _suppressOutgoing();
        playerController.setRate(_targetRate * 0.95, updateSession: false);
      }
    } else {
      _resetSyncSpeed();
    }

    if (playback.isPlaying && !playerController.isPlaying.value) {
      _suppressOutgoing();
      playerController.play();
    } else if (!playback.isPlaying && playerController.isPlaying.value) {
      _suppressOutgoing();
      playerController.pause();
    }

    isOutOfSync.value = false;
  }

  void _resetSyncSpeed() {
    if (!_speedSlowedForSync) return;
    _speedSlowedForSync = false;
    _suppressOutgoing();
    playerController.setRate(_targetRate, updateSession: false);
  }

  void syncToHost() {
    final state = _watchium.roomState.value;
    if (state == null) {
      Logger.w('syncToHost: no room state', 'WATCHIUM_SYNC');
      return;
    }
    final playback = state.playback;
    if (playback == null) {
      Logger.w('syncToHost: no playback data', 'WATCHIUM_SYNC');
      return;
    }
    _suppressOutgoing();
    final content = state.content;
    if (content != null) {
      final epKey = '${content.animeId}-${content.episodeNumber}';
      if (epKey != _lastSyncedEpisodeNumber) {
        _lastSyncedEpisodeNumber = epKey;
        _applyHostEpisodeChange(content);
        return;
      }
    }

    _resetSyncSpeed();
    final targetSec = _compensatedPositionSec(playback);
    Logger.i(
        'WatchiumSync: Manual sync to host at ${targetSec.toStringAsFixed(2)}s',
        'WATCHIUM_SYNC');
    playerController
        .seekTo(Duration(milliseconds: (targetSec * 1000).round()));
    if (playback.isPlaying && !playerController.isPlaying.value) {
      playerController.play();
    } else if (!playback.isPlaying && playerController.isPlaying.value) {
      playerController.pause();
    }
    isOutOfSync.value = false;
  }

  void _teardownRoleListeners() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _playbackWorker?.dispose();
    _playbackWorker = null;
    _episodeWorker?.dispose();
    _episodeWorker = null;
    _seekWorker?.dispose();
    _seekWorker = null;
    _rateWorker?.dispose();
    _rateWorker = null;
    _serverWorker?.dispose();
    _serverWorker = null;
    _roomStateWorker?.dispose();
    _roomStateWorker = null;
    _followModeWorker?.dispose();
    _followModeWorker = null;
  }

  WatchiumAnimeContent _buildContentFromPlayer(PlayerController pc) {
    final servers = pc.episodeTracks.asMap().entries.map((entry) {
      final video = entry.value;
      return WatchiumAnimeServer(
        serverId: entry.key.toString(),
        serverName: video.quality ?? 'Server ${entry.key + 1}',
        quality: video.quality,
        type: _detectVideoType(video.url),
        url: video.url,
        originalUrl: video.originalUrl,
        headers: video.headers,
        subtitles: video.subtitles
            ?.where((t) => t.file != null && t.label != null)
            .map((t) => WatchiumTrack(file: t.file!, label: t.label!))
            .toList(),
        audios: video.audios
            ?.where((t) => t.file != null && t.label != null)
            .map((t) => WatchiumTrack(file: t.file!, label: t.label!))
            .toList(),
      );
    }).toList();

    return WatchiumAnimeContent(
      animeId: pc.anilistData.id,
      animeTitle: pc.anilistData.title,
      animeCoverImage: pc.anilistData.cover,
      animePosterImage: pc.anilistData.largePoster,
      episodeNumber: int.tryParse(pc.currentEpisode.value.number) ?? 1,
      totalEpisodes: int.tryParse(pc.anilistData.totalEpisodes),
      anilistId: int.tryParse(pc.anilistData.uniqueId),
      malId: int.tryParse(pc.anilistData.idMal),
      availableServers: servers,
    );
  }

  String _detectVideoType(String? url) {
    if (url == null) return 'other';
    if (url.contains('.m3u8')) return 'hls';
    if (url.contains('.mpd')) return 'dash';
    if (url.endsWith('.mp4') || url.endsWith('.mkv')) return 'mp4';
    return 'hls';
  }

  @override
  void onClose() {
    _resetSyncSpeed();
    isOutOfSync.close();
    _isHostWorker?.dispose();
    _teardownRoleListeners();
    Logger.d('WatchiumSync: onClose', 'WATCHIUM_SYNC');
    super.onClose();
  }
}
