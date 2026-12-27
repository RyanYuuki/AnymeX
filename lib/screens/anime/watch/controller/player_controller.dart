import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex_extension_runtime_bridge/Services/Aniyomi/Models/Source.dart';

import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/stats/stats_tracker.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/source/source_mapper.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/controllers/sync/cloud/cloud_sync_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/track.dart' as track_model;
import 'package:anymex/database/isar_models/video.dart' as model;
import 'package:anymex/models/Media/media.dart' as anymex;
import 'package:anymex/models/player/player_adaptor.dart';
import 'package:anymex/screens/anime/watch/controller/next_episode_preloader.dart';
import 'package:anymex/screens/anime/watch/controller/player_utils.dart';
import 'package:anymex/screens/anime/watch/controller/server_preference_helper.dart';
import 'package:anymex/screens/anime/watch/controller/subtitle_policy.dart';
import 'package:anymex/utils/external_player.dart';
import 'package:anymex/utils/pip_controller.dart';
import 'package:anymex/screens/anime/watch/preview/seek_preview_engine.dart';
import 'package:anymex/screens/anime/watch/chapters/models/playback_chapter.dart';
import 'package:anymex/screens/anime/watch/chapters/services/intro_db_service.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/bottom_sheet.dart';
import 'package:anymex/screens/anime/widgets/rate_and_complete_dialog.dart';
import 'package:anymex/screens/anime/watch/player/base_player.dart';
import 'package:anymex/screens/anime/watch/player/media_kit_player.dart';
import 'package:anymex/screens/anime/watch/player/native_player.dart';
import 'package:better_native_video_player/better_native_video_player.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_media_session/flutter_media_session.dart';
import 'package:file_picker/file_picker.dart';

import 'package:anymex/utils/aniskip.dart' as aniskip;
import 'package:anymex/utils/media_syncer.dart';
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/color_profiler.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/sub_parser.dart';
import 'package:anymex/utils/subtitle_loader.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/player_core_visual_settings.dart';
import 'package:anymex/utils/shaders.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/subtitle_pre_translator.dart';
import 'package:anymex/utils/subtitle_translator.dart';
import 'package:anymex/controllers/services/torrent/torrent_service.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/clip_popup.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/ytdlp_download_dialog.dart';
import 'package:anymex/services/media_tools/clip_recorder_service.dart';
import 'package:anymex/services/media_tools/external_tools_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/services/player/mini_player_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_toast.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    as d;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:rxdart/rxdart.dart' show ThrottleExtensions, WhereTypeExtension;
import 'package:screen_brightness/screen_brightness.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:volume_controller/volume_controller.dart';

import '../../../../database/isar_models/track.dart' as model;

extension PlayerControllerExtensions on PlayerController {
  bool get _isTorrentPlaylistMode =>
      currentTorrentFile.value != null &&
      episodeList.length <= 1 &&
      TorrentService.instance.activeTorrentFiles.length > 1;

  TorrentFileStat? get nextTorrentFile {
    if (!_isTorrentPlaylistMode) return null;
    final files = TorrentService.instance.activeTorrentFiles;
    final idx = files.indexWhere((f) => f.id == currentTorrentFile.value?.id);
    if (idx == -1 || idx >= files.length - 1) return null;
    return files[idx + 1];
  }

  TorrentFileStat? get previousTorrentFile {
    if (!_isTorrentPlaylistMode) return null;
    final files = TorrentService.instance.activeTorrentFiles;
    final idx = files.indexWhere((f) => f.id == currentTorrentFile.value?.id);
    if (idx <= 0) return null;
    return files[idx - 1];
  }

  bool get hasNextEpisode {
    if (nextTorrentFile != null) return true;
    final index =
        episodeList.indexWhere((e) => e.isSameEpisode(currentEpisode.value));
    return index != -1 && index < episodeList.length - 1;
  }

  bool get hasPreviousEpisode {
    if (previousTorrentFile != null) return true;
    final index =
        episodeList.indexWhere((e) => e.isSameEpisode(currentEpisode.value));
    return index > 0;
  }

  Episode? get nextEpisode {
    final index =
        episodeList.indexWhere((e) => e.isSameEpisode(currentEpisode.value));
    if (index == -1 || index >= episodeList.length - 1) return null;
    return episodeList[index + 1];
  }

  Episode? get previousEpisode {
    final index =
        episodeList.indexWhere((e) => e.isSameEpisode(currentEpisode.value));
    if (index <= 0) return null;
    return episodeList[index - 1];
  }

  int get currentEpisodeIndex =>
      episodeList.indexWhere((e) => e.isSameEpisode(currentEpisode.value));
}

class ActiveServerStream {
  final RxList<model.Video> tracks;
  final RxBool isLoading;
  StreamSubscription<dynamic>? subscription;
  final Source? source;
  final String? cancelToken;
  bool _cancelled = false;

  ActiveServerStream({
    required this.tracks,
    required this.isLoading,
    this.subscription,
    this.source,
    this.cancelToken,
  });

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    unawaited(subscription?.cancel());
    subscription = null;
    if (cancelToken != null) {
      source?.cancelRequest(cancelToken!);
    }
    isLoading.value = false;
  }
}

class PlayerController extends GetxController with WidgetsBindingObserver {
  static final _htmlRx = RegExp(r'<[^>]*>');
  static final _assRx = RegExp(r'\{[^}]*\}');
  static final _newlineRx = RegExp(r'\\[nN]');

  Rx<Episode> currentEpisode = Rx<Episode>(Episode(number: '1'));
  final _mediaSession = FlutterMediaSession();
  bool _isMediaSessionActive = false;
  DateTime? _lastMediaSessionPositionUpdate;
  int _secondsWatchedAccumulator = 0;
  final List<Episode> episodeList;
  final anymex.Media anilistData;
  RxList<model.Video> episodeTracks = RxList();
  final RxInt episodeListVersion = 0.obs;
  final RxBool isSwitchingProvider = false.obs;
  final RxBool isProviderSheetOpened = false.obs;
  final RxBool isServerStreamLoading = false.obs;
  ActiveServerStream? _activeServerStream;
  Worker? _serverStreamTracksWorker;
  Worker? _serverStreamLoadingWorker;
  final isOffline = false.obs;
  final String? folderName;
  final String? itemName;
  final String? offlineVideoPath;
  final bool shouldTrack;
  final bool isPreview;

  PlayerController(model.Video video, Episode episode, this.episodeList,
      this.anilistData, List<model.Video> episodes,
      {bool offline = false,
      this.folderName,
      this.itemName,
      this.offlineVideoPath,
      this.shouldTrack = false,
      this.isPreview = false,
      ActiveServerStream? activeServerStream}) {
    selectedVideo.value = video;
    currentEpisode.value = episode;
    episodeTracks.value = episodes;
    isOffline.value = offline;
    if (!isPreview) {
      rememberServerQuality.value = ServerPreferenceHelper.rememberEnabled;
      defaultServerQuality.value = ServerPreferenceHelper.defaultQuality;
      backupServerQuality.value = ServerPreferenceHelper.backupQuality;
      final savedStamp = episode.timeStampInMilliseconds ??
          savedEpisode?.timeStampInMilliseconds ??
          0;
      final savedDur = episode.durationInMilliseconds ??
          savedEpisode?.durationInMilliseconds ??
          0;
      if (savedDur > 0) {
        episodeDuration.value = Duration(milliseconds: savedDur);
      }
      if (savedStamp > 0) {
        currentPosition.value = Duration(
          milliseconds:
              savedDur > 0 ? savedStamp.clamp(0, savedDur) : savedStamp,
        );
      }
    }
    if (activeServerStream != null) {
      _attachServerStream(activeServerStream);
    }
  }

  void _attachServerStream(ActiveServerStream stream) {
    _detachServerStream(cancel: true);
    _activeServerStream = stream;
    isServerStreamLoading.value = stream.isLoading.value;
    if (stream.tracks.isNotEmpty) {
      episodeTracks.assignAll(stream.tracks);
    }
    _serverStreamTracksWorker = ever<List<model.Video>>(
      stream.tracks,
      (list) => episodeTracks.assignAll(list),
    );
    _serverStreamLoadingWorker = ever<bool>(
      stream.isLoading,
      (loading) => isServerStreamLoading.value = loading,
    );
  }

  void _detachServerStream({required bool cancel}) {
    _serverStreamTracksWorker?.dispose();
    _serverStreamTracksWorker = null;
    _serverStreamLoadingWorker?.dispose();
    _serverStreamLoadingWorker = null;
    if (cancel) {
      _activeServerStream?.cancel();
    }
    _activeServerStream = null;
    isServerStreamLoading.value = false;
  }

  factory PlayerController.preview() {
    final ep = Episode(number: '87', title: Get.context!.l10n.theDawnOfHumanity);
    final previewVideo = model.Video(
      url: '',
      quality: '1080p',
      originalUrl: '',
      headerKeys: [],
      headerValues: [],
    );
    return PlayerController(
      previewVideo,
      ep,
      [Episode(number: '86'), ep, Episode(number: '88')],
      anymex.Media(
        id: '0',
        title: Get.context!.l10n.attackOnTitan,
        poster: '',
        serviceType: ServicesType.anilist,
      ),
      [previewVideo],
      isPreview: true,
    );
  }

  factory PlayerController.offline({
    required String folderName,
    required String itemName,
    required String videoPath,
    required Episode episode,
    required List<Episode> episodeList,
    required anymex.Media anilistData,
    List<model.Track>? subtitles,
  }) {
    final offlineVideo = model.Video(
      url: videoPath,
      quality: 'Offline',
      originalUrl: videoPath,
      headerKeys: [],
      headerValues: [],
      subtitles: subtitles,
    );

    return PlayerController(
      offlineVideo,
      episode,
      episodeList,
      anilistData,
      [offlineVideo],
      offline: true,
      folderName: folderName,
      itemName: itemName,
      offlineVideoPath: videoPath,
    );
  }

  BasePlayer get basePlayer => _basePlayer;

  late BasePlayer _basePlayer;
  bool _hasBasePlayer = false;
  final RxBool _isPlayerInitialized = false.obs;
  final RxBool isPipMode = false.obs;
  final RxBool isAirplayAvailable = false.obs;
  final RxBool isAirplayConnected = false.obs;
  final RxnString airPlayDeviceName = RxnString();

  bool get isNativePlayer =>
      !isPreview && _hasBasePlayer && _basePlayer is NativePlayer;

  Widget get videoWidget {
    if (!_isPlayerInitialized.value ||
        (_isReloadingPlayer.value && !isNativePlayer)) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
    return _basePlayer.getVideoWidget(fit: videoFit.value);
  }

  Episode? get savedEpisode => offlineStorage.getWatchedEpisode(
      anilistData.id, currentEpisode.value.number.toString(),
      episode: currentEpisode.value);

  final offlineStorage = Get.find<OfflineStorageController>();

  PlayerSettings get playerSettings => settings.playerSettings.value;

  final Rx<Duration> currentPosition = Rx<Duration>(Duration.zero);
  String get formattedCurrentPosition =>
      PlayerUtils.formatDuration(currentPosition.value);

  final RxBool showRemainingTime = false.obs;

  String get formattedRemainingTime {
    final remaining = episodeDuration.value - currentPosition.value;
    final clamped = remaining.isNegative ? Duration.zero : remaining;
    return '-${PlayerUtils.formatDuration(clamped)}';
  }

  String get formattedPlaybackTime =>
      showRemainingTime.value ? formattedRemainingTime : formattedCurrentPosition;

  void toggleTimestampMode() =>
      showRemainingTime.value = !showRemainingTime.value;

  final Rx<Duration> episodeDuration = Rx<Duration>(Duration.zero);
  String get formattedEpisodeDuration =>
      PlayerUtils.formatDuration(episodeDuration.value);

  final Rx<Duration> bufferred = Rx<Duration>(Duration.zero);
  final RxDouble playbackSpeed = 1.0.obs;
  double _sessionSpeed = 1.0;
  final RxBool isBuffering = false.obs;
  final RxBool isLoadingVideo = false.obs;
  final RxMap<String, ({int stateIndex, int? latencyMs, int? statusCode})>
      serverTestResults =
      <String, ({int stateIndex, int? latencyMs, int? statusCode})>{}.obs;
  final RxBool isTestingServers = false.obs;
  final RxBool rememberServerQuality = true.obs;
  final RxnString defaultServerQuality = RxnString();
  final RxnString backupServerQuality = RxnString();
  final Set<String> _failedServerKeys = <String>{};
  bool _isTorrentBuffering = false;
  final RxBool isPlaying = false.obs;
  final RxBool showControls = true.obs;
  final RxBool isSeeking = false.obs;

  final RxInt skipDuration = 85.obs;
  final RxInt seekDuration = 10.obs;
  final RxList<String> subtitleText = RxList([]);
  final RxString translatedSubtitle = ''.obs;
  final RxBool isPreTranslating = false.obs;
  final RxString preTranslateProgress = ''.obs;
  Timer? _seekDebounce;
  Timer? _autoHideTimer;
  static const Duration _autoHideDuration = Duration(seconds: 7);
  final RxBool isMouseHovering = false.obs;
  final Rx<List<AudioTrack>> embeddedAudioTracks = Rx([]);
  final Rx<List<SubtitleTrack>> embeddedSubs = Rx([]);
  final Rx<List<VideoTrack>> embeddedQuality = Rx([]);
  final Rx<AudioTrack?> selectedAudioTrack = Rx(null);
  final RxString selectedAudioChannelLayout = 'auto'.obs;
  final Rx<SubtitleTrack?> selectedSubsTrack = Rx(null);
  final Rx<VideoTrack?> selectedQualityTrack = Rx(null);
  final Rx<model.Track> selectedExternalSub = Rx(model.Track());
  final Rxn<model.Track> selectedExternalAudio = Rxn();
  final Rxn<model.Video> selectedVideo = Rxn();
  final Rx<List<model.Track>> externalSubs = Rx([]);
  final RxBool showAllStreamSubtitles = false.obs;
  final Rx<bool> isSourcePaneOpened = false.obs;
  final Rx<bool> isTracksPaneOpened = false.obs;
  final Rx<bool> isAudioPaneOpened = false.obs;
  final Rx<bool> isSyncSubsPaneOpened = false.obs;
  final Rx<bool> isSettingsPaneOpened = false.obs;
  final Rx<bool> isCastPaneOpened = false.obs;
  final RxList<model.Track> localSubtitles = <model.Track>[].obs;
  final RxList<SubtitleCue> parsedSubtitleCues = <SubtitleCue>[].obs;
  final Rx<bool> isEpisodePaneOpened = false.obs;
  final Rx<bool> isChaptersPaneOpened = false.obs;
  final Rx<bool> isSpeedPaneOpened = false.obs;
  final Rx<bool> isWatchTogetherPaneOpened = false.obs;
  final RxBool isTorrentStream = false.obs;
  final RxnDouble clipStartSec = RxnDouble();
  final RxnDouble clipEndSec = RxnDouble();
  final Rx<TorrentInfo?> currentTorrentInfo = Rx<TorrentInfo?>(null);
  final Rx<TorrentFileStat?> currentTorrentFile = Rx<TorrentFileStat?>(null);
  final RxBool canGoForward = false.obs;
  final RxBool canGoBackward = false.obs;
  final RxDouble volume = 0.0.obs;
  final RxDouble brightness = 0.0.obs;
  final brightnessIndicator = false.obs;
  final RxBool volumeIndicator = false.obs;
  final currentVisualProfile = 'natural'.obs;
  final RxString activeShaderName = 'Default'.obs;
  final RxBool showShaderOsd = false.obs;
  Timer? _shaderOsdTimer;
  final Rx<Duration> subtitleDelay = Duration.zero.obs;
  final Rx<Duration> audioDelay = Duration.zero.obs;
  int _externalSubRequestId = 0;
  String? _pendingExternalSubFetchUrl;
  String? _lastFetchedSubtitleUrl;
  String? _lastFetchedSubtitleContent;
  String? _lastSubtitleErrorToastUrl;
  RxMap<String, int> customSettings = <String, int>{}.obs;
  bool _hasTrackedInitialOnline = false;
  bool _hasTrackedCompletedOnline = false;
  bool _hasTrackedInitialLocal = false;
  bool _wasAlreadyCompletedAndRated = false;
  Future<dynamic>? _routeCompleted;
  Timer? _rpcSeekDebounceTimer;

  void attachRouteCompletion(Future<dynamic>? routeCompleted) {
    _routeCompleted = routeCompleted;
  }
  bool _hasAutoSelectedPreferredSub = false;
  bool _hasUserOverriddenSubtitleForEpisode = false;
  String? _lastEvaluatedAudioSignature;
  int _subtitlePolicyGeneration = 0;
  String? _lastAppliedSubtitleOffSignature;
  String? _pendingAudioTrackId;
  int _pendingAudioSwitchTimestampMs = 0;
  aniskip.EpisodeSkipTimes? skipTimes;
  final RxList<PlaybackChapter> chapters = <PlaybackChapter>[].obs;
  final RxList<PlaybackSkipSegment> skipSegments = <PlaybackSkipSegment>[].obs;
  SeekPreviewEngine? seekPreviewEngine;
  final Rxn<Duration> scrubbingPosition = Rxn<Duration>();
  final isOPSkippedOnce = false.obs;
  final isEDSkippedOnce = false.obs;
  final isRecapSkippedOnce = false.obs;
  final Rx<aniskip.SkipIntervals?> currentSkipInterval =
      Rx<aniskip.SkipIntervals?>(null);

  static const int autoSkipCountdownSeconds = 5;
  final RxInt autoSkipCountdownRemaining = 0.obs;
  Timer? _autoSkipCountdownTimer;
  bool _autoSkipCancelledForCurrentSegment = false;

  Worker? _subSyncWorker;
  Worker? _panePauseWorker;
  bool _pausedByPane = false;

  bool get isAnyPaneOpened =>
      isSourcePaneOpened.value ||
      isTracksPaneOpened.value ||
      isAudioPaneOpened.value ||
      isSyncSubsPaneOpened.value ||
      isEpisodePaneOpened.value ||
      isChaptersPaneOpened.value ||
      isWatchTogetherPaneOpened.value ||
      isSpeedPaneOpened.value ||
      isSettingsPaneOpened.value ||
      isCastPaneOpened.value ||
      isProviderSheetOpened.value;

  bool get isAutoSkipCountdownActive => autoSkipCountdownRemaining.value > 0;

  bool get _isAutoSkipEnabledForCurrentSegment {
    final interval = currentSkipInterval.value;
    if (interval == null || skipTimes == null) return false;
    if (identical(skipTimes!.op, interval)) {
      if (!playerSettings.autoSkipOP) return false;
      if (playerSettings.autoSkipOnce && isOPSkippedOnce.value) return false;
      return true;
    }
    if (identical(skipTimes!.ed, interval)) {
      if (!playerSettings.autoSkipED) return false;
      if (playerSettings.autoSkipOnce && isEDSkippedOnce.value) return false;
      return true;
    }
    if (identical(skipTimes!.recap, interval)) {
      if (!playerSettings.autoSkipRecap) return false;
      if (playerSettings.autoSkipOnce && isRecapSkippedOnce.value) return false;
      return true;
    }
    return false;
  }

  void _cancelAutoSkipTimer() {
    _autoSkipCountdownTimer?.cancel();
    _autoSkipCountdownTimer = null;
    autoSkipCountdownRemaining.value = 0;
  }

  void cancelAutoSkipCountdown() {
    _cancelAutoSkipTimer();
    _autoSkipCancelledForCurrentSegment = true;
  }

  void applySavedProfile() {
    if (_basePlayer is MediaKitPlayer) {
      final nativePlayer = (_basePlayer as MediaKitPlayer).nativePlayer;
      ColorProfileManager()
          .applyColorProfile(currentVisualProfile.value, nativePlayer);
      applySavedShader(nativePlayer);
    }
  }

  Future<void> applySavedShader(dynamic nativePlayer) async {
    final shadersEnabled = PlayerUiKeys.shadersEnabled.get<bool>(false);
    final denoiseMode = PlayerShaders.getSelectedDenoiseMode();
    final extraUpscaler = PlayerShaders.getSelectedExtraUpscaler();
    final krig = PlayerShaders.getSelectedKrigBilateral();
    final ssim = PlayerShaders.getSelectedSSimDownscaler();
    final hasExtra = PlayerShaders.hasAnyExtraShaderActive(
      denoiseMode: denoiseMode,
      extraUpscaler: extraUpscaler,
      krigBilateral: krig,
      ssimDownscaler: ssim,
    );
    if (!shadersEnabled && !hasExtra) return;

    final shadersDownloaded = await PlayerShaders.areShadersDownloaded();
    if (!shadersDownloaded) return;

    final savedShader =
        shadersEnabled ? PlayerUiKeys.selectedShader.get<String>('') : '';
    final effectiveShader =
        (savedShader.isEmpty || savedShader == 'Default') ? 'Default' : savedShader;
    if (effectiveShader == 'Default' && !hasExtra) return;
    try {
      await PlayerShaders.setShaders(
        nativePlayer,
        effectiveShader,
        denoiseMode: denoiseMode,
        extraUpscaler: extraUpscaler,
        krigBilateral: krig,
        ssimDownscaler: ssim,
      );
      activeShaderName.value =
          extraUpscaler != 'off' ? PlayerShaders.getExtraUpscalerTitle(extraUpscaler) : effectiveShader;
      Logger.i(
        'Auto-applied shader: $effectiveShader (extra: $extraUpscaler, denoise: $denoiseMode, krig: $krig, ssim: $ssim)',
      );
    } catch (e) {
      Logger.e('Failed to auto-apply shader: $e');
    }
  }

  Future<void> reapplyShaderPipeline() async {
    if (_basePlayer is! MediaKitPlayer) return;
    final shadersEnabled = PlayerUiKeys.shadersEnabled.get<bool>(false);
    final savedShader =
        shadersEnabled ? PlayerUiKeys.selectedShader.get<String>('') : '';
    final effectiveShader =
        (savedShader.isEmpty || savedShader == 'Default') ? 'Default' : savedShader;
    final extraUpscaler = PlayerShaders.getSelectedExtraUpscaler();
    final nativePlayer = (_basePlayer as MediaKitPlayer).nativePlayer;
    try {
      await PlayerShaders.setShaders(
        nativePlayer,
        effectiveShader,
        denoiseMode: PlayerShaders.getSelectedDenoiseMode(),
        extraUpscaler: extraUpscaler,
        krigBilateral: PlayerShaders.getSelectedKrigBilateral(),
        ssimDownscaler: PlayerShaders.getSelectedSSimDownscaler(),
      );
      activeShaderName.value =
          extraUpscaler != 'off' ? PlayerShaders.getExtraUpscalerTitle(extraUpscaler) : effectiveShader;
    } catch (e) {
      Logger.e('Failed to reapply shader pipeline: $e');
    }
  }

  Future<void> applyDenoiseMode(String mode) async {
    PlayerUiKeys.shaderDenoiseMode.set(mode);
    await reapplyShaderPipeline();
  }

  Future<void> applyShader(String shaderName) async {
    if (_basePlayer is! MediaKitPlayer) return;
    final cleanShaderName = shaderName == "Default" ? "" : shaderName;
    settingsController.selectedShader = cleanShaderName;
    PlayerUiKeys.selectedShader.set(cleanShaderName);

    final nativePlayer = (_basePlayer as MediaKitPlayer).nativePlayer;
    try {
      await PlayerShaders.setShaders(nativePlayer, shaderName);
    } catch (e) {
      Logger.e('Failed to apply shader: $e');
    }

    activeShaderName.value = shaderName;
    showShaderOsd.value = true;
    _shaderOsdTimer?.cancel();
    _shaderOsdTimer = Timer(const Duration(seconds: 2), () {
      showShaderOsd.value = false;
    });
  }

  void setAudioChannelLayout(String layout) {
    selectedAudioChannelLayout.value = layout;
    PlayerKeys.audioChannelLayout.set(layout);
    _basePlayer.setAudioChannelLayout(layout);
  }

  void applyShaderByIndex(int index) {
    final shaders = PlayerShaders.getShaders();
    if (index >= 0 && index < shaders.length) {
      applyShader(shaders[index]);
    }
  }

  void clearShaders() {
    applyShader("Default");
  }

  final settings = Get.find<Settings>();
  Timer? _volumeTimer;
  Timer? _brightnessTimer;
  Timer? _controlsTimer;
  bool _wasControlsVisible = false;
  bool isLeftLandscaped = true;
  static const MethodChannel _orientationChannel =
      MethodChannel('com.ryan.anymex/utils');
  final Rx<DeviceOrientation> currentOrientation =
      DeviceOrientation.landscapeLeft.obs;
  final Rx<DeviceOrientation> physicalOrientation =
      DeviceOrientation.portraitUp.obs;
  final RxBool isOrientationLocked = false.obs;
  StreamSubscription? _accelerometerSub;

  final Rx<BoxFit> videoFit = Rx<BoxFit>(BoxFit.contain);
  final RxBool isLocked = false.obs;
  final Rx<int?> videoHeight = Rx<int?>(null);
  final _subscriptions = <StreamSubscription>[];
  final _playerSubscriptions = <StreamSubscription>[];
  final RxInt playerReloadVersion = 0.obs;
  bool _persistentListenersInitialized = false;
  final RxBool _isReloadingPlayer = false.obs;
  bool _activeUseLibass = false;
  bool _isControllerClosed = false;
  PreloadedEpisode? _preloadedNextEpisode;
  String? _preloadingEpisodeKey;
  Future<void>? _preloadFuture;

  @override
  void onInit() {
    super.onInit();
    if (isPreview) {
      _initDatabaseVars();
      currentPosition.value = const Duration(minutes: 8, seconds: 24);
      episodeDuration.value = const Duration(minutes: 23, seconds: 40);
      bufferred.value = const Duration(minutes: 12, seconds: 10);
      showControls.value = true;
      canGoForward.value = true;
      canGoBackward.value = true;
      isPlaying.value = false;
      return;
    }
    PlayerController.initializePlayerControlsIfNeeded(settings);
    WidgetsBinding.instance.addObserver(this);
    _initDatabaseVars();
    _initOrientations();
    if (Platform.isWindows &&
        AnymeXTitleBar.isSupported &&
        !AnymeXTitleBar.isFullScreen.value) {
      unawaited(AnymeXTitleBar.setFullScreen(true));
    }
    selectedAudioChannelLayout.value =
        PlayerKeys.audioChannelLayout.get<String>('auto');
    _activeUseLibass = PlayerKeys.useLibass.get<bool>(false);
    final isLocalEpisode = currentEpisode.value.source == 'local';
    _initializePlayer();
    if (!isOffline.value && !isLocalEpisode) {
      _initializeAniSkip();
    }
    _initializePersistentListeners();
    _initMediaSession();
    if (!isOffline.value) {
      _extractSubtitles();
    }
    _initializeSwipeStuffs();
    _initializeControlsAutoHide();
    updateNavigatorState();
    if (isOffline.value) {
      _loadLocalSubtitles();
    }
    ever(selectedVideo, (_) => _autoSelectAudioTrack());
    _autoSelectAudioTrack();
    _applyDebugDummyChapters();
    if (PlayerKeys.useLibass.get(false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        snackBar(
            Get.context!.l10n.ifSubtitleNotShowingDisableLibass,
            duration: 3000);
      });
    }
    if (Platform.isAndroid) {
      try {
        FlutterDisplayMode.setPreferredMode(DisplayMode.auto);
      } catch (e) {
        Logger.e("Error setting auto display mode in player: $e");
      }
    }
    PipController.setAutoEnter(enabled: true);
    PipController.onPlay = () => play();
    PipController.onPause = () => pause();
    PipController.onForward = () => megaSeek(30);
    PipController.onBackward = () => megaSeek(-30);
    PipController.onPipModeChanged = (active) => isPipMode.value = active;
    PipController.initialize();
  }

  static void initializePlayerControlsIfNeeded(Settings settings) {
    final String jsonString =
        PlayerUiKeys.bottomControlsSettings.get<String>('{}');
    Map<String, dynamic> decodedConfig = {};
    try {
      decodedConfig = Map<String, dynamic>.from(json.decode(jsonString) as Map);
    } catch (_) {
      decodedConfig = {};
    }

    if (decodedConfig.isEmpty || !decodedConfig.containsKey('popupButtonIds')) {
      final Map<String, dynamic> defaultConfig = {
        'topButtonIds': ['lock', 'pip', 'settings'],
        'leftButtonIds': ['chapters', 'playlist', 'torrent'],
        'rightButtonIds': [
          'shaders',
          'source',
          'tracks',
          'audio',
          'speed',
          'aspect_ratio',
        ],
        'popupButtonIds': [
          'sync_subs',
          'orientation',
          'external_player',
          'watch_together',
          'cast',
        ],
        'hiddenButtonIds': [],
        'buttonConfigs': {
          'lock': {'visible': true},
          'pip': {'visible': true},
          'settings': {'visible': true},
          'chapters': {'visible': true},
          'playlist': {'visible': true},
          'torrent': {'visible': true},
          'shaders': {'visible': true},
          'source': {'visible': true},
          'tracks': {'visible': true},
          'audio': {'visible': true},
          'speed': {'visible': true},
          'aspect_ratio': {'visible': true},
          'sync_subs': {'visible': true},
          'orientation': {'visible': true},
          'external_player': {'visible': true},
          'watch_together': {'visible': true},
          'cast': {'visible': true},
        },
      };
      PlayerUiKeys.bottomControlsSettings.set(json.encode(defaultConfig));
    } else {
      bool updated = false;
      final topIds =
          (decodedConfig['topButtonIds'] as List<dynamic>?)?.cast<String>() ??
              [];
      final rightIds =
          (decodedConfig['rightButtonIds'] as List<dynamic>?)?.cast<String>() ??
              [];
      final popupIds =
          (decodedConfig['popupButtonIds'] as List<dynamic>?)?.cast<String>() ??
              [];
      final hiddenIds = (decodedConfig['hiddenButtonIds'] as List<dynamic>?)
              ?.cast<String>() ??
          [];
      final leftIds =
          (decodedConfig['leftButtonIds'] as List<dynamic>?)?.cast<String>() ??
              [];

      bool containsAnywhere(String id) =>
          topIds.contains(id) ||
          leftIds.contains(id) ||
          rightIds.contains(id) ||
          popupIds.contains(id) ||
          hiddenIds.contains(id);

      if (!containsAnywhere('cast')) {
        popupIds.add('cast');
        decodedConfig['popupButtonIds'] = popupIds;
        updated = true;
      }

      if (!containsAnywhere('audio')) {
        final tracksIdx = rightIds.indexOf('tracks');
        if (tracksIdx != -1) {
          rightIds.insert(tracksIdx + 1, 'audio');
        } else {
          rightIds.add('audio');
        }
        decodedConfig['rightButtonIds'] = rightIds;
        updated = true;
      }

      final buttonConfigs =
          (decodedConfig['buttonConfigs'] as Map<String, dynamic>?) ?? {};
      if (!buttonConfigs.containsKey('cast')) {
        buttonConfigs['cast'] = {'visible': true};
        decodedConfig['buttonConfigs'] = buttonConfigs;
        updated = true;
      }

      if (!buttonConfigs.containsKey('audio')) {
        buttonConfigs['audio'] = {'visible': true};
        decodedConfig['buttonConfigs'] = buttonConfigs;
        updated = true;
      }

      if (!containsAnywhere('torrent')) {
        leftIds.add('torrent');
        decodedConfig['leftButtonIds'] = leftIds;
        updated = true;
      }

      if (!buttonConfigs.containsKey('torrent')) {
        buttonConfigs['torrent'] = {'visible': true};
        decodedConfig['buttonConfigs'] = buttonConfigs;
        updated = true;
      }

      if (!containsAnywhere('watch_together')) {
        popupIds.add('watch_together');
        decodedConfig['popupButtonIds'] = popupIds;
        updated = true;
      }

      if (!buttonConfigs.containsKey('watch_together')) {
        buttonConfigs['watch_together'] = {'visible': true};
        decodedConfig['buttonConfigs'] = buttonConfigs;
        updated = true;
      }

      if (updated) {
        PlayerUiKeys.bottomControlsSettings.set(json.encode(decodedConfig));
      }
    }
  }

  Future<void> _updateRpc() async {
    if (!Get.isRegistered<DiscordRPCController>()) return;
    if (isOffline.value) {
      await DiscordRPCController.instance.updateBrowsingPresence(
        activity: 'Watching Offline Video',
        details: itemName ?? 'Offline Media',
      );
      return;
    }
    await DiscordRPCController.instance.updateAnimePresence(
      anime: anilistData,
      episode: currentEpisode.value,
      totalEpisodes: episodeList.length.toString(),
    );
  }

  Future<void> _initMediaSession() async {
    if (!playerSettings.useMediaSession || isNativePlayer) return;
    try {
      await _mediaSession.activate();
      _isMediaSessionActive = true;
      _mediaSession.setActionHandler(
        onPlay: () {
          play();
        },
        onPause: () {
          pause();
        },
        onSkipToNext: () {
          if (nextTorrentFile != null) {
            switchTorrentFile(nextTorrentFile!);
          } else if (hasNextEpisode) {
            changeEpisode(nextEpisode!);
          }
        },
        onSkipToPrevious: () {
          if (previousTorrentFile != null) {
            switchTorrentFile(previousTorrentFile!);
          } else if (hasPreviousEpisode) {
            changeEpisode(previousEpisode!);
          }
        },
        onSeekTo: (pos) {
          seekTo(pos);
        },
      );
      await _updateMediaSessionMetadata();
    } catch (e) {
      Logger.e('Failed to initialize media session: $e');
    }
  }

  Future<void> _deactivateMediaSession() async {
    if (!_isMediaSessionActive) return;
    _isMediaSessionActive = false;
    try {
      await _mediaSession.deactivate();
    } catch (e) {
      Logger.e('Failed to deactivate media session: $e');
    }
  }

  Future<void> _updateMediaSessionMetadata() async {
    if (!_isMediaSessionActive) return;
    try {
      final epTitle = currentEpisode.value.title ?? '';
      final epNum = currentEpisode.value.number;
      final showName = itemName ?? anilistData.title;
      final title = epTitle.isNotEmpty
          ? Get.context!.l10n.epColonTitle(epNum, epTitle)
          : 'Episode $epNum';
      final artworkUrl = isOffline.value
          ? 'https://raw.githubusercontent.com/RyanYuuki/AnymeX/refs/heads/main/assets/images/logo.png'
          : (anilistData.cover ?? anilistData.poster);

      await FlutterMediaSessionPlatform.instance.updateMetadata(
        MediaMetadata(
          title: title,
          artist: showName,
          album: showName,
          artworkUri: artworkUrl,
          duration: episodeDuration.value,
        ),
      );
    } catch (e) {
      Logger.e('Failed to update media session metadata: $e');
    }
  }

  Future<void> _updateMediaSessionState(bool playing,
      {Duration? position}) async {
    if (!_isMediaSessionActive) return;
    try {
      await FlutterMediaSessionPlatform.instance.updatePlaybackState(
        PlaybackState(
          status: playing ? PlaybackStatus.playing : PlaybackStatus.paused,
          position: position ?? currentPosition.value,
        ),
      );
    } catch (e) {
      Logger.e('Failed to update media session state: $e');
    }
  }

  @override
  void onClose() {
    _isControllerClosed = true;
    _clearPreloadedNextEpisode();
    if (isPreview) {
      super.onClose();
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    _detachServerStream(cancel: true);
    PipController.setAutoEnter(enabled: false);
    _accelerometerSub?.cancel();
    if (Platform.isAndroid) {
      try {
        settingsController.applyDisplayRefreshMode();
      } catch (e) {
        Logger.e("Error restoring display mode from player: $e");
      }
    }
    delete();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (!isNativePlayer) {
        isPipMode.value = false;
      }
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (!isNativePlayer) {
        isPipMode.value = true;
      }
      if (!kDebugMode) {
        _trackLocally();
      }
    }

    if (state == AppLifecycleState.detached) {
      _deactivateMediaSession();
    }
  }

  void _initDatabaseVars() {
    videoFit.value = BoxFit.values.firstWhere(
        (e) => e.name == settings.resizeMode,
        orElse: () => BoxFit.contain);
    seekDuration.value = settings.seekDuration;
    skipDuration.value = settings.skipDuration;
    playbackSpeed.value = settings.speed;
    _sessionSpeed = settings.speed;
    final savedProfile =
        PlayerUiKeys.currentVisualProfile.get<String>('natural').toLowerCase();
    currentVisualProfile.value =
        ColorProfileManager.profiles.containsKey(savedProfile)
            ? savedProfile
            : 'natural';
    customSettings.value = _loadVisualSettings();
  }

  Map<String, int> _loadVisualSettings() {
    try {
      final raw =
          PlayerUiKeys.currentVisualSettings.get<Map<String, dynamic>>({});

      final out = <String, int>{};
      for (final entry in raw.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is int) {
          out[key] = value;
          continue;
        }
        if (value is num) {
          out[key] = value.round();
          continue;
        }
        if (value is String) {
          final parsed = int.tryParse(value);
          if (parsed != null) out[key] = parsed;
        }
      }
      return out;
    } catch (e, stack) {
      Logger.e('Failed to load visual settings: $e');
      Logger.e('STACK: $stack');
      return <String, int>{};
    }
  }

  Future<void> _initOrientations() async {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _initPhysicalOrientationListener();
    applyDefaultOrientation();
  }

  void applyDefaultOrientation() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final defaultMode = playerSettings.defaultOrientation;
    if (defaultMode == 'portrait' ||
        (defaultMode.isEmpty && playerSettings.defaultPortraitMode)) {
      isOrientationLocked.value = true;
      _applyOrientation(DeviceOrientation.portraitUp);
    } else if (defaultMode == 'landscape_left') {
      isOrientationLocked.value = true;
      _applyOrientation(DeviceOrientation.landscapeLeft);
    } else if (defaultMode == 'landscape_right') {
      isOrientationLocked.value = true;
      _applyOrientation(DeviceOrientation.landscapeRight);
    } else if (defaultMode == 'auto_full') {
      isOrientationLocked.value = false;
      _applyAutoOrientations(allowPortrait: true);
    } else {
      isOrientationLocked.value = false;
      _applyAutoOrientations(allowPortrait: false);
    }
  }

  Future<void> _setAndroidOrientationMode(String mode) async {
    try {
      await _orientationChannel.invokeMethod('setOrientationMode', {
        'mode': mode,
      });
    } catch (_) {}
  }

  Future<DeviceOrientation?> _getAndroidDisplayOrientation() async {
    try {
      final result = await _orientationChannel
          .invokeMethod<String>('getDisplayOrientation');
      return switch (result) {
        'landscape_left' => DeviceOrientation.landscapeLeft,
        'landscape_right' => DeviceOrientation.landscapeRight,
        'reverse_portrait' => DeviceOrientation.portraitDown,
        'portrait' => DeviceOrientation.portraitUp,
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  void _initPhysicalOrientationListener() {
    if (!Platform.isIOS) return;
    try {
      _accelerometerSub = accelerometerEvents
          .throttleTime(const Duration(milliseconds: 300))
          .listen((event) {
        final x = event.x;
        final y = event.y;
        final defaultMode = playerSettings.defaultOrientation;
        DeviceOrientation? targetOrientation;

        if (defaultMode == 'auto_full') {
          if (x.abs() > 5.5 && x.abs() - y.abs() > 2.5) {
            targetOrientation = x > 0
                ? DeviceOrientation.landscapeLeft
                : DeviceOrientation.landscapeRight;
          } else if (y > 5.5 && y.abs() - x.abs() > 2.5) {
            targetOrientation = DeviceOrientation.portraitUp;
          }
        } else {
          if (x > 5.5) {
            targetOrientation = DeviceOrientation.landscapeLeft;
          } else if (x < -5.5) {
            targetOrientation = DeviceOrientation.landscapeRight;
          }
        }

        if (targetOrientation != null) {
          physicalOrientation.value = targetOrientation;
          if (!isOrientationLocked.value &&
              currentOrientation.value != targetOrientation) {
            currentOrientation.value = targetOrientation;
            isLeftLandscaped =
                targetOrientation != DeviceOrientation.landscapeRight;
            SystemChrome.setPreferredOrientations([targetOrientation]);
          }
        }
      });
    } catch (_) {}
  }

  void _applyAutoOrientations({required bool allowPortrait}) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (Platform.isAndroid) {
      _setAndroidOrientationMode(
        allowPortrait ? 'full_sensor' : 'sensor_landscape',
      );
    } else {
      SystemChrome.setPreferredOrientations([
        if (allowPortrait) DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    Future.delayed(const Duration(milliseconds: 300), () {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    });
  }

  void _applyOrientation(DeviceOrientation orientation) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (Platform.isAndroid) {
      final mode = switch (orientation) {
        DeviceOrientation.portraitUp => 'portrait',
        DeviceOrientation.portraitDown => 'reverse_portrait',
        DeviceOrientation.landscapeLeft => 'landscape_left',
        DeviceOrientation.landscapeRight => 'landscape_right',
      };
      _setAndroidOrientationMode(mode);
    } else {
      SystemChrome.setPreferredOrientations([orientation]);
    }
    currentOrientation.value = orientation;
    isLeftLandscaped = orientation != DeviceOrientation.landscapeRight;
    Future.delayed(const Duration(milliseconds: 300), () {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    });
  }

  Duration overlayAnimationDuration(int milliseconds) {
    return playerSettings.playerMenuAnimation
        ? Duration(milliseconds: milliseconds)
        : Duration.zero;
  }

  Future<void> toggleOrientation() async {
    isOrientationLocked.value = !isOrientationLocked.value;
    if (!isOrientationLocked.value) {
      _applyAutoOrientations(
        allowPortrait: playerSettings.defaultOrientation == 'auto_full',
      );
      snackBar(Get.context!.l10n.orientationUnlocked);
    } else {
      final lockTarget = Platform.isAndroid
          ? (await _getAndroidDisplayOrientation() ?? currentOrientation.value)
          : currentOrientation.value;
      _applyOrientation(lockTarget);
      snackBar(Get.context!.l10n.orientationLocked);
    }
  }

  void _performSegmentSkip(aniskip.SkipIntervals interval) {
    final duration = Duration(seconds: interval.end);
    currentPosition.value = duration;
    _basePlayer.seek(duration);
    if (identical(skipTimes?.op, interval)) {
      isOPSkippedOnce.value = true;
      snackBar(Get.context!.l10n.skippedOpening, duration: 2000);
    } else if (identical(skipTimes?.ed, interval)) {
      isEDSkippedOnce.value = true;
      snackBar(Get.context!.l10n.skippedEnding, duration: 2000);
    } else if (identical(skipTimes?.recap, interval)) {
      isRecapSkippedOnce.value = true;
      snackBar(Get.context!.l10n.skippedRecap, duration: 2000);
    }
  }

  void _handleAutoSkip() {
    final interval = currentSkipInterval.value;
    if (interval == null ||
        !_isAutoSkipEnabledForCurrentSegment ||
        _autoSkipCancelledForCurrentSegment) {
      _cancelAutoSkipTimer();
      return;
    }
    if (_autoSkipCountdownTimer != null) return;
    autoSkipCountdownRemaining.value = autoSkipCountdownSeconds;
    _autoSkipCountdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (currentSkipInterval.value != interval) {
        _cancelAutoSkipTimer();
        return;
      }
      final next = autoSkipCountdownRemaining.value - 1;
      autoSkipCountdownRemaining.value = next;
      if (next <= 0) {
        t.cancel();
        _autoSkipCountdownTimer = null;
        autoSkipCountdownRemaining.value = 0;
        _performSegmentSkip(interval);
      }
    });
  }

  void _applyDebugDummyChapters() {
    if (!kDebugMode || chapters.isNotEmpty) return;
    chapters.assignAll(const [
      PlaybackChapter(title: 'Prologue', startSeconds: 0),
      PlaybackChapter(title: 'Opening', startSeconds: 45),
      PlaybackChapter(title: 'Part A', startSeconds: 135),
      PlaybackChapter(title: 'Part B', startSeconds: 660),
      PlaybackChapter(title: 'Ending', startSeconds: 1290),
      PlaybackChapter(title: 'Next Episode Preview', startSeconds: 1380),
    ]);
  }

  void _updateSkipUiState() {
    if (!playerSettings.enableAniSkip || skipTimes == null) {
      if (currentSkipInterval.value != null) {
        currentSkipInterval.value = null;
      }
      _cancelAutoSkipTimer();
      return;
    }

    final currentSec = currentPosition.value.inSeconds;
    aniskip.SkipIntervals? foundInterval;

    if (skipTimes!.op != null &&
        currentSec >= skipTimes!.op!.start &&
        currentSec < skipTimes!.op!.end) {
      foundInterval = skipTimes!.op;
    } else if (skipTimes!.ed != null &&
        currentSec >= skipTimes!.ed!.start &&
        currentSec < skipTimes!.ed!.end) {
      foundInterval = skipTimes!.ed;
    } else if (skipTimes!.recap != null &&
        currentSec >= skipTimes!.recap!.start &&
        currentSec < skipTimes!.recap!.end) {
      foundInterval = skipTimes!.recap;
    }

    if (currentSkipInterval.value != foundInterval) {
      _cancelAutoSkipTimer();
      _autoSkipCancelledForCurrentSegment = false;
      currentSkipInterval.value = foundInterval;
    }
  }

  String get skipButtonLabel {
    if (isAutoSkipCountdownActive) return Get.context!.l10n.cancelSkip;
    final interval = currentSkipInterval.value;
    if (interval == null || skipTimes == null) {
      return '+${playerSettings.skipDuration}';
    }
    if (identical(skipTimes!.op, interval)) return Get.context!.l10n.skipIntro;
    if (identical(skipTimes!.ed, interval)) return Get.context!.l10n.skipOutro;
    if (identical(skipTimes!.recap, interval)) return Get.context!.l10n.skipRecap;
    return '+${playerSettings.skipDuration}';
  }

  void performSkipAction() {
    if (isAutoSkipCountdownActive) {
      cancelAutoSkipCountdown();
      return;
    }
    final interval = currentSkipInterval.value;
    if (interval != null) {
      seekTo(Duration(seconds: interval.end));
    } else {
      megaSeek(playerSettings.skipDuration);
    }
  }

  void _initializeSwipeStuffs() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        VolumeController.instance.showSystemUI = false;
        volume.value = await VolumeController.instance.getVolume();
      } else {
        volume.value = _basePlayer.state.volume;
      }
    } catch (_) {}

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        brightness.value = await ScreenBrightness.instance.application;
        _subscriptions
            .add(ScreenBrightness.instance.onCurrentBrightnessChanged.listen(
          (value) {
            brightness.value = value;
          },
        ));
      }
    } catch (_) {}
  }

  bool _shouldUseMediaKit() {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return true;
    }

    return PlayerKeys.useMediaKit.get<bool>(true);
  }

  Future<void> _initializePlayer({
    Duration? startPositionOverride,
    bool? resumePlaybackOverride,
    SubtitleTrack? subtitleToRestore,
  }) async {
    final useMediaKit = _shouldUseMediaKit();
    final mpvCore = PlayerCoreVisualSettings.getMpvCoreSettings();
    final betterCore = PlayerCoreVisualSettings.getBetterPlayerCoreSettings();
    final decoderHwdec = _resolveDecoderHwdec();
    final bufferSizeMb = (useMediaKit
            ? (mpvCore['demuxerMaxBytesMb'] as num? ?? 32)
            : (betterCore['bufferSizeMb'] as num? ?? 32))
        .toInt();

    final config = PlayerConfiguration(
      bufferSize: bufferSizeMb * 1024 * 1024,
      useLibass: PlayerKeys.useLibass.get<bool>(false),
      hwdec: decoderHwdec,
      videoOutput: settings.videoOutput,
      audioOutput: settings.audioOutput,
      playerType: useMediaKit ? PlayerType.mediaKit : PlayerType.nativePlayer,
      autoPlay: (betterCore['autoPlay'] as bool?) ?? true,
      useBuffering: (betterCore['useBuffering'] as bool?) ?? true,
    );
    _activeUseLibass = config.useLibass;

    if (useMediaKit) {
      _basePlayer = MediaKitPlayer(
        configuration: config,
      );
    } else {
      final epTitle = currentEpisode.value.title ?? 'Episode ${currentEpisode.value.number}';
      _basePlayer = NativePlayer(
        configuration: config,
        mediaInfo: NativeVideoPlayerMediaInfo(
          title: epTitle,
          album: anilistData.title,
          subtitle: 'Episode ${currentEpisode.value.number}',
          artworkUrl: anilistData.poster,
        ),
      );
    }

    _hasBasePlayer = true;
    await _basePlayer.initialize();
    _isPlayerInitialized.value = true;
    _bindPlayerStreams();
    _initSeekPreviewEngine();
    playerReloadVersion.value++;
    refresh();

    if (PlayerKeys.useExternalPlayer.get<bool>(false)) {
      await launchExternalPlayer();
      return;
    }

    if (isOffline.value && offlineVideoPath != null) {
      final stamp =
          DynamicKeys.offlineVideoProgress.get<int?>(offlineVideoPath, null);
      await _basePlayer.open(
        offlineVideoPath!,
        startPosition:
            startPositionOverride ?? Duration(milliseconds: stamp ?? 0),
      );
      await _basePlayer.setRate(_sessionSpeed);
      snackBar(Get.context!.l10n.ifYouSeeBlackScreenUse);
    } else {
      await _openWithCloudFallback(
          startPositionOverride: startPositionOverride);
    }
    _autoSelectAudioTrack();

    if (subtitleToRestore != null) {
      await _applySubtitleTrack(
        subtitleToRestore,
        allowReload: false,
      );
    }

    if (resumePlaybackOverride == false) {
      await _basePlayer.pause();
    } else if (resumePlaybackOverride == true) {
      await _basePlayer.play();
    }

    _performInitialTracking();
    applySavedProfile();
  }

  String _resolveDecoderHwdec() {
    switch (settings.hardwareDecoder) {
      case 'sw':
        return 'no';
      case 'hw+':
        if (Platform.isAndroid) return 'mediacodec-copy';
        if (Platform.isWindows) return 'd3d11va-copy';
        if (Platform.isLinux) return 'vaapi-copy';
        if (Platform.isIOS || Platform.isMacOS) return 'videotoolbox';
        return 'auto-copy';
      case 'hw':
      default:
        if (Platform.isAndroid) return 'mediacodec';
        if (Platform.isIOS || Platform.isMacOS) return 'videotoolbox';
        if (Platform.isWindows) return 'd3d11va';
        if (Platform.isLinux) return 'vaapi';
        return 'auto';
    }
  }

  Future<void> _openWithCloudFallback({Duration? startPositionOverride}) async {
    final epStamp = currentEpisode.value.timeStampInMilliseconds ?? 0;
    final savedStamp = savedEpisode?.timeStampInMilliseconds ?? 0;
    final localStamp = epStamp > savedStamp ? epStamp : savedStamp;
    var url = selectedVideo.value?.url ?? '';
    final headers = selectedVideo.value?.headers;
    final episodeNum = currentEpisode.value.number;

    Duration startPosition =
        startPositionOverride ?? Duration(milliseconds: localStamp);

    isLoadingVideo.value = true;
    try {
      try {
        final shouldCheckCloud = startPositionOverride == null;
        final ctrl = shouldCheckCloud && Get.isRegistered<GistSyncController>()
            ? Get.find<GistSyncController>()
            : null;
        if (ctrl != null && ctrl.isConnected.value && ctrl.syncEnabled.value) {
          final cloudMs = await ctrl
              .fetchNewerEpisodeTimestamp(
                mediaId: anilistData.id,
                malId: anilistData.idMal,
                episodeNumber: episodeNum,
                localTimestampMs: localStamp,
              )
              .timeout(const Duration(seconds: 4), onTimeout: () => null);

          if (cloudMs != null && cloudMs > localStamp) {
            startPosition = Duration(milliseconds: cloudMs);
          }
        }
      } catch (_) {}

      if (isTorrentUrl(url)) {
        _isTorrentBuffering = true;
        isBuffering.value = true;
        try {
          Logger.i(
              'Torrent URL detected from extension, resolving stream via TorrServer...');
          final episodeNumStr = episodeNum.toString();
          final streamUrl = await TorrentService.instance.startStream(
            url: url,
            title: anilistData.title,
            episode: episodeNumStr,
          );
          url = streamUrl;
          isTorrentStream.value = true;
          currentTorrentInfo.value = TorrentService.instance.activeTorrent;
          currentTorrentFile.value = TorrentService.instance.activeFile;
          Logger.i('Torrent stream resolved: $url');
        } catch (e) {
          _isTorrentBuffering = false;
          isBuffering.value = false;
          isTorrentStream.value = false;
          currentTorrentInfo.value = null;
          currentTorrentFile.value = null;
          Logger.e('Failed to resolve torrent stream: $e');
          snackBar(Get.context!.l10n.failedToStartTorrentStream(e.toString()));
          return;
        }
      } else {
        _syncExistingTorrentSession();
      }

      await _basePlayer.open(url, headers: headers, startPosition: startPosition);
      await _basePlayer.setRate(_sessionSpeed);
    } finally {
      if (episodeDuration.value > Duration.zero || url.isEmpty) {
        isLoadingVideo.value = false;
      }
    }
  }

  void _initializeAniSkip() async {
    isOPSkippedOnce.value = false;
    isEDSkippedOnce.value = false;
    isRecapSkippedOnce.value = false;
    currentSkipInterval.value = null;
    _cancelAutoSkipTimer();
    _autoSkipCancelledForCurrentSegment = false;
    if (!playerSettings.enableAniSkip) {
      skipTimes = null;
      skipSegments.clear();
      return;
    }
    String malId = anilistData.idMal;
    final serviceType = anilistData.serviceType;

    if (serviceType.isMal) {
      malId = anilistData.id;
    } else if (malId.isEmpty || malId == '0') {
      final aniId = anilistData.id;
      if (aniId.isNotEmpty &&
          aniId != '0' &&
          serviceType.isAL &&
          int.tryParse(aniId) != null) {
        try {
          final mappedId =
              await MediaSyncer.getMappedAnimeId(aniId, MappingType.anilist);
          if (mappedId != null && mappedId.isNotEmpty) {
            malId = mappedId;
            anilistData.idMal = mappedId;
          }
        } catch (_) {}
      }
    }

    final episodeLengthSec =
        (currentEpisode.value.durationInMilliseconds ?? 0) ~/ 1000;

    final skipQuery = aniskip.SkipSearchQuery(
      idMAL: malId,
      episodeNumber: currentEpisode.value.number,
      episodeLength: episodeLengthSec,
    );
    aniskip.AniSkipApi().getSkipTimes(skipQuery).then((skipTimeResult) async {
      skipTimes = skipTimeResult;
      final parsedSegments = <PlaybackSkipSegment>[];
      if (skipTimeResult != null) {
        if (skipTimeResult.op != null) {
          parsedSegments.add(PlaybackSkipSegment(
            title: Get.context!.l10n.opening,
            kind: PlaybackSegmentKind.opening,
            startSeconds: skipTimeResult.op!.start.toDouble(),
            endSeconds: skipTimeResult.op!.end.toDouble(),
            source: 'AniSkip',
          ));
        }
        if (skipTimeResult.ed != null) {
          parsedSegments.add(PlaybackSkipSegment(
            title: Get.context!.l10n.ending,
            kind: PlaybackSegmentKind.ending,
            startSeconds: skipTimeResult.ed!.start.toDouble(),
            endSeconds: skipTimeResult.ed!.end.toDouble(),
            source: 'AniSkip',
          ));
        }
        if (skipTimeResult.recap != null) {
          parsedSegments.add(PlaybackSkipSegment(
            title: Get.context!.l10n.recap,
            kind: PlaybackSegmentKind.recap,
            startSeconds: skipTimeResult.recap!.start.toDouble(),
            endSeconds: skipTimeResult.recap!.end.toDouble(),
            source: 'AniSkip',
          ));
        }
      }

      if (parsedSegments.isEmpty) {
        final epNum = int.tryParse(currentEpisode.value.number) ?? 1;
        final introStamps = await IntroDbService.fetchSegments(
          episode: epNum,
          durationMs: currentEpisode.value.durationInMilliseconds,
        );
        parsedSegments.addAll(introStamps);
      }

      skipSegments.assignAll(parsedSegments);
    }).onError((error, stackTrace) {
      debugPrint('An error occurred: $error');
      debugPrint('Stack trace: $stackTrace');
    });
  }

  void _performInitialTracking() {
    Future.microtask(() async {
      if (!_hasTrackedInitialLocal) {
        await _trackLocally();
        _hasTrackedInitialLocal = true;
      }

      if (!_hasTrackedInitialOnline && !isOffline.value) {
        _captureInitialTrackingSnapshot();
        await _trackOnline(false);
        _hasTrackedInitialOnline = true;
      }
    });
  }

  double get _currentProgressPercentage {
    if (episodeDuration.value.inMilliseconds == 0) return 0.0;
    return (currentPosition.value.inMilliseconds /
            episodeDuration.value.inMilliseconds) *
        100;
  }

  bool get _shouldMarkAsCompleted {
    return _currentProgressPercentage >= settings.markAsCompleted;
  }

  void _initializePersistentListeners() {
    if (_persistentListenersInitialized) return;
    _persistentListenersInitialized = true;

    bool? lastAutoTranslate;
    String? lastTranslateTo;
    bool? lastUseMediaSession;

    _subscriptions.add(settingsController.playerSettings.listen((settings) {
      final bool useMediaSession = settings.useMediaSession;
      if (lastUseMediaSession != null &&
          lastUseMediaSession != useMediaSession) {
        if (useMediaSession) {
          _initMediaSession();
        } else {
          _deactivateMediaSession();
        }
      }
      lastUseMediaSession = useMediaSession;

      final bool autoTranslate = settings.autoTranslate;
      final String? translateTo = (settings as dynamic).translateTo;

      final bool autoWasEnabled = lastAutoTranslate == true;
      final bool autoNowEnabled = autoTranslate == true;

      final bool autoTurnedOn = (!autoWasEnabled && autoNowEnabled);
      final bool autoTurnedOff = (autoWasEnabled && !autoNowEnabled);
      final bool translateToChangedWhileEnabled = autoNowEnabled &&
          lastTranslateTo != null &&
          lastTranslateTo != translateTo;

      if (autoTurnedOn || translateToChangedWhileEnabled) {
        triggerPreTranslation();
      } else if (autoTurnedOff) {
        translatedSubtitle.value = '';
      }

      lastAutoTranslate = autoTranslate;
      lastTranslateTo = translateTo;
    }));

    _subSyncWorker = ever(selectedExternalSub, (track) {
      if (track.file != null && track.file!.isNotEmpty) {
        final url = _resolveSubtitleUrl(track.file!);
        if (_pendingExternalSubFetchUrl == url) {
          _pendingExternalSubFetchUrl = null;
          return;
        }
        loadSubtitleCuesFromUrl(url);
      } else {
        parsedSubtitleCues.clear();
      }
    });

    _panePauseWorker = everAll([
      isSourcePaneOpened,
      isTracksPaneOpened,
      isAudioPaneOpened,
      isSyncSubsPaneOpened,
      isSettingsPaneOpened,
      isCastPaneOpened,
      isEpisodePaneOpened,
      isChaptersPaneOpened,
      isSpeedPaneOpened,
      isWatchTogetherPaneOpened,
    ], (_) => _handlePaneVisibilityChanged());
  }

  void _handlePaneVisibilityChanged() {
    if (!playerSettings.pauseOnPaneOpen) return;
    if (isAnyPaneOpened) {
      if (isPlaying.value) {
        _pausedByPane = true;
        _basePlayer.pause();
      }
    } else if (_pausedByPane) {
      Future.microtask(() {
        if (isClosed) return;
        if (!isAnyPaneOpened && _pausedByPane) {
          _pausedByPane = false;
          _basePlayer.play();
        }
      });
    }
  }

  void _bindPlayerStreams() {
    for (final subscription in _playerSubscriptions) {
      subscription.cancel();
    }
    _playerSubscriptions.clear();

    if (_basePlayer is NativePlayer) {
      final native = _basePlayer as NativePlayer;
      isAirplayAvailable.value = native.isAirplayAvailable;
      isAirplayConnected.value = native.isAirplayConnected;
      _playerSubscriptions.add(native.isPipEnabledStream.listen((active) {
        if (_isReloadingPlayer.value) return;
        isPipMode.value = active;
      }));
      _playerSubscriptions.add(native.isAirplayAvailableStream.listen((avail) {
        isAirplayAvailable.value = avail;
      }));
      _playerSubscriptions.add(native.isAirplayConnectedStream.listen((conn) {
        isAirplayConnected.value = conn;
      }));
      _playerSubscriptions.add(native.airPlayDeviceNameStream.listen((name) {
        airPlayDeviceName.value = name;
      }));
    }

    _playerSubscriptions.add(_basePlayer.positionStream
        .throttleTime(const Duration(seconds: 1))
        .listen((pos) {
      if (_isReloadingPlayer.value) return;
      if (isSeeking.value) return;
      currentPosition.value = pos;
      currentEpisode.value.timeStampInMilliseconds = pos.inMilliseconds;
      currentEpisode.value.durationInMilliseconds =
          episodeDuration.value.inMilliseconds;

      if (isPlaying.value) {
        _secondsWatchedAccumulator++;
        if (_secondsWatchedAccumulator >= 60) {
          _secondsWatchedAccumulator = 0;
          Get.find<StatsTracker>().logWatch(
            anilistData.id,
            anilistData.title,
            1,
            poster: anilistData.poster,
            cover: anilistData.cover,
          );
        }
      }

      if (_isTorrentBuffering && pos.inMilliseconds > 500) {
        _isTorrentBuffering = false;
        isBuffering.value = _basePlayer.state.isBuffering;
      }

      if (_shouldMarkAsCompleted &&
          !_hasTrackedCompletedOnline &&
          !isOffline.value) {
        _hasTrackedCompletedOnline = true;
        _trackOnline(true);
      }

      if (isPlaying.value && skipTimes != null && !isOffline.value) {
        _updateSkipUiState();
        _handleAutoSkip();
      }
      _maybePreloadNextEpisode(pos);
      final now = DateTime.now();
      if (_lastMediaSessionPositionUpdate == null ||
          now.difference(_lastMediaSessionPositionUpdate!) >=
              const Duration(seconds: 3)) {
        _lastMediaSessionPositionUpdate = now;
        _updateMediaSessionState(isPlaying.value, position: pos);
      }
    }));

    _playerSubscriptions.add(_basePlayer.durationStream.listen((dur) {
      if (_isReloadingPlayer.value) return;
      episodeDuration.value = dur;
      if (dur > Duration.zero) {
        isLoadingVideo.value = false;
      }
      currentEpisode.value.durationInMilliseconds = dur.inMilliseconds;
      _updateRpc();
      _updateMediaSessionMetadata();
      _updateMediaSessionState(isPlaying.value);
    }));

    _playerSubscriptions.add(_basePlayer.bufferStream
        .throttleTime(const Duration(seconds: 1))
        .listen((buf) {
      if (_isReloadingPlayer.value) return;
      bufferred.value = buf;
    }));

    _playerSubscriptions.add(_basePlayer.playingStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      isPlaying.value = e;
      PipController.updatePlaybackState(e);
      _updateMediaSessionState(e);
      if (e) {
        _resetAutoHideTimer();
        if (playbackSpeed.value != _sessionSpeed) {
          _basePlayer.setRate(_sessionSpeed);
        }
      }
      if (isOffline.value) return;
      if (!Get.isRegistered<DiscordRPCController>()) return;
      if (!e) {
        DiscordRPCController.instance.updateAnimePresencePaused(
            anime: anilistData,
            episode: currentEpisode.value,
            totalEpisodes: episodeList.length.toString());
      } else {
        _updateRpc();
      }
    }));

    _playerSubscriptions.add(_basePlayer.bufferingStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      if (_isTorrentBuffering) {
        isBuffering.value = true;
      } else {
        isBuffering.value = e;
      }
    }));

    _playerSubscriptions.add(_basePlayer.tracksStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      embeddedAudioTracks.value = [];
      for (var i in e.audio) {
        embeddedAudioTracks.value.add(i);
      }
      final subs = e.subtitle
          .where((track) => !_isExternalSubtitleTrack(track))
          .toList();

      if (isOffline.value) {
        final existingIds = embeddedSubs.value.map((t) => t.id).toSet();
        final newTracks = <SubtitleTrack>[];
        for (final track in subs) {
          if (!existingIds.contains(track.id)) {
            newTracks.add(track);
          }
        }
        if (newTracks.isNotEmpty) {
          embeddedSubs.value = [...embeddedSubs.value, ...newTracks];
        }
      } else {
        embeddedSubs.value = subs;
      }
      embeddedQuality.value = e.video;
      _tryAutoSelectPreferredSubtitle();
      if (selectedExternalAudio.value == null &&
          selectedVideo.value?.audios?.isNotEmpty == true) {
        _autoSelectAudioTrack();
      }
    }));

    _playerSubscriptions.add(_basePlayer.selectedAudioTrackStream.listen((track) {
      if (_isReloadingPlayer.value) return;
      if (selectedExternalAudio.value != null) return;
      if (_pendingAudioTrackId != null) {
        final elapsedMs =
            DateTime.now().millisecondsSinceEpoch - _pendingAudioSwitchTimestampMs;
        if (track?.id == _pendingAudioTrackId) {
          _pendingAudioTrackId = null;
        } else if (elapsedMs < 2000) {
          return;
        } else {
          _pendingAudioTrackId = null;
        }
      }
      final current = selectedAudioTrack.value;
      if (current?.id != track?.id ||
          current?.language != track?.language ||
          current?.title != track?.title) {
        selectedAudioTrack.value = track;
        _handleAudioMetadataChanged();
      }
    }));

    _playerSubscriptions.add(_basePlayer.chaptersStream.listen((chaps) {
      if (_isReloadingPlayer.value) return;
      final list = chaps.cast<PlaybackChapter>();
      if (list.isEmpty) {
        _applyDebugDummyChapters();
      } else {
        chapters.assignAll(list);
      }
    }));

    _playerSubscriptions.add(_basePlayer.rateStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      playbackSpeed.value = e;
    }));

    _playerSubscriptions.add(_basePlayer.errorStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      Logger.i('$e => ${selectedVideo.value?.headers}');
      final errorStr = e.toString();
      if ((errorStr.contains('Failed to open') || isNativePlayer) &&
          !errorStr.contains('.glsl') &&
          !errorStr.contains('Cannot open file')) {
        if (isOffline.value) {
          snackBar('Failed to play local file: $errorStr');
        } else {
          _handlePlaybackOpenError();
        }
      }
    }));

    int subtitleTranslateRequestId = 0;
    Timer? subtitleTranslateDebounce;

    _playerSubscriptions.add(_basePlayer.subtitleStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      if (kDebugMode && e.isEmpty && subtitleText.isNotEmpty) {
        return;
      }
      subtitleText.value = e;
      if (!playerSettings.autoTranslate) {
        if (translatedSubtitle.value.isNotEmpty) {
          translatedSubtitle.value = '';
        }
        return;
      }

      subtitleTranslateDebounce?.cancel();

      final sanitizedLines = e
          .map((line) => line
              .replaceAll(_htmlRx, '')
              .replaceAll(_assRx, '')
              .replaceAll(_newlineRx, '\n')
              .trim())
          .where((line) => line.isNotEmpty)
          .toList();
      final int currentRequestId = ++subtitleTranslateRequestId;

      final cleanedText = sanitizedLines.join('\n');

      if (cleanedText.isEmpty) {
        if (translatedSubtitle.value.isNotEmpty) {
          translatedSubtitle.value = '';
        }
        return;
      }

      final cached = SubtitlePreTranslator.lookup(cleanedText);
      if (cached != null) {
        translatedSubtitle.value = cached
            .replaceAll(_htmlRx, '')
            .replaceAll(_assRx, '')
            .replaceAll(_newlineRx, '\n')
            .trim();
        return;
      }

      subtitleTranslateDebounce =
          Timer(const Duration(milliseconds: 800), () async {
        try {
          final translated = await SubtitleTranslator.translate(
            cleanedText,
            playerSettings.translateTo,
          );

          final sanitizedTranslated = translated
              .replaceAll(_htmlRx, '')
              .replaceAll(_assRx, '')
              .replaceAll(_newlineRx, '\n')
              .trim();

          if (currentRequestId == subtitleTranslateRequestId &&
              sanitizedTranslated.isNotEmpty) {
            translatedSubtitle.value = sanitizedTranslated;
            SubtitlePreTranslator.manualAdd(cleanedText, sanitizedTranslated);
          }
        } catch (_) {}
      });
    }));

    _playerSubscriptions.add(_basePlayer.heightStream.listen((height) {
      if (_isReloadingPlayer.value) return;
      videoHeight.value = height;
    }));

    _playerSubscriptions.add(_basePlayer.completedStream.listen((e) {
      if (_isReloadingPlayer.value) return;
      if (e && !isOffline.value) {
        if (hasNextEpisode) {
          navigator(true);
        } else {
          MiniPlayerService.instance.suppressNextMinimize = true;
          Get.back();
        }
      }
    }));
  }

  void _loadLocalSubtitles() async {
    externalSubs.value = [];
    embeddedSubs.value = [];
    final videoPath = selectedVideo.value?.url ?? offlineVideoPath;
    if (videoPath == null) return;

    List<model.Track> foundTracks = [];

    if (selectedVideo.value?.subtitles != null &&
        selectedVideo.value!.subtitles!.isNotEmpty) {
      for (final s in selectedVideo.value!.subtitles!) {
        if (s.file == null || s.file!.isEmpty) continue;
        final cleanPath = s.file!.startsWith('file://')
            ? s.file!.replaceFirst('file://', '')
            : s.file!;
        if (File(cleanPath).existsSync()) {
          foundTracks.add(model.Track(
            file: Uri.file(cleanPath).toString(),
            label: s.label,
          ));
        } else {
          final parent = File(cleanPath).parent;
          if (parent.existsSync()) {
            final baseName = p.basenameWithoutExtension(cleanPath);
            final matchFile = parent
                .listSync()
                .whereType<File>()
                .toList()
                .firstWhereOrNull(
                    (f) => p.basenameWithoutExtension(f.path) == baseName);
            if (matchFile != null) {
              foundTracks.add(model.Track(
                file: Uri.file(matchFile.path).toString(),
                label: s.label,
              ));
            }
          }
        }
      }
    }

    if (foundTracks.isEmpty) {
      try {
        final videoFile = File(videoPath);
        final parentDir = videoFile.parent;
        final dirs = await parentDir.list().whereType<Directory>().toList();
        final expectedSubsDirName =
            'Episode_${currentEpisode.value.number}_subs';
        final subsDir = dirs
            .firstWhereOrNull((d) => p.basename(d.path) == expectedSubsDirName);

        if (subsDir != null && await subsDir.exists()) {
          final files = await subsDir.list().toList();
          final subFiles = files.whereType<File>().where((f) {
            final ext = p.extension(f.path).toLowerCase();
            return ext == '.vtt' ||
                ext == '.srt' ||
                ext == '.ass' ||
                ext == '.ssa';
          }).toList();

          foundTracks = subFiles.map((f) {
            final label = p.basenameWithoutExtension(f.path);
            return model.Track(
              file: Uri.file(f.path).toString(),
              label: label,
            );
          }).toList();
        }
      } catch (e) {
        debugPrint('Error loading local subtitles: $e');
      }
    }

    if (foundTracks.isNotEmpty) {
      externalSubs.value = foundTracks;
      final subtitleTracks = foundTracks
          .map((s) => SubtitleTrack.uri(s.file ?? '',
              title: s.label, language: s.label))
          .toList();

      embeddedSubs.value = subtitleTracks;

      if (selectedSubsTrack.value == null) {
        final preferredLang = playerSettings.preferredSubtitleLanguage;
        final match = preferredLang != 'none'
            ? subtitleTracks.firstWhereOrNull((t) => _matchesPreferredLanguage(
                '${t.language ?? ''} ${t.title ?? ''}', preferredLang))
            : null;
        final chosenTrack = match ?? subtitleTracks.firstOrNull;
        if (chosenTrack != null) {
          setSubtitleTrack(chosenTrack);
        }
      }
    }
  }

  void _initializeControlsAutoHide() {
    ever(showControls, (visible) {
      if (visible) {
        _resetAutoHideTimer();
      } else {
        _cancelAutoHideTimer();
      }
    });

    ever(isMouseHovering, (hovering) {
      if (hovering) {
        _showControlsOnHover();
      } else {
        _resetAutoHideTimer();
      }
    });

    _resetAutoHideTimer();
  }

  void _resetAutoHideTimer() {
    if (!isPlaying.value) return;
    _cancelAutoHideTimer();

    if (showControls.value && !isMouseHovering.value) {
      _autoHideTimer = Timer(_autoHideDuration, () {
        if (!isMouseHovering.value &&
            !isSeeking.value &&
            scrubbingPosition.value == null &&
            !isAnyPaneOpened) {
          showControls.value = false;
        } else if (isSeeking.value || scrubbingPosition.value != null) {
          _resetAutoHideTimer();
        }
      });
    }
  }

  void _cancelAutoHideTimer() {
    _autoHideTimer?.cancel();
    _autoHideTimer = null;
  }

  void _showControlsOnHover() {
    if (!showControls.value) {
      showControls.value = true;
    }
    _cancelAutoHideTimer();
  }

  void onMouseEnter() {
    isMouseHovering.value = true;
  }

  void onMouseExit() {
    isMouseHovering.value = false;
  }

  void onUserInteraction() {
    if (!showControls.value) {
      showControls.value = true;
    }
    _resetAutoHideTimer();
  }

  void onVideoTap() {
    brightnessIndicator.value = false;
    volumeIndicator.value = false;
    toggleControls();
    if (showControls.value) {
      _resetAutoHideTimer();
    }
  }

  void toggleControls({bool? val}) {
    showControls.value = val ?? !showControls.value;
    if (showControls.value) {
      _resetAutoHideTimer();
    } else {
      _cancelAutoHideTimer();
      if (isSeeking.value || scrubbingPosition.value != null) {
        onScrubbingEnd();
      }
    }
  }

  void setSubtitleDelay(Duration delay) {
    subtitleDelay.value = delay;
    _basePlayer.setSubtitleDelay(delay);
  }

  void setAudioDelay(Duration delay) {
    audioDelay.value = delay;
    _basePlayer.setAudioDelay(delay);
  }

  Future<void> fetchEpisode(Episode episode, {Duration? savedPosition}) async {
    if (isOffline.value) {
      final videoPath = episode.link;
      if (videoPath == null || videoPath.isEmpty) return;
      _basePlayer.pause();
      final oldPath = selectedVideo.value?.url ?? offlineVideoPath;
      if (oldPath != null) {
        DynamicKeys.offlineVideoProgress
            .set(oldPath, currentPosition.value.inMilliseconds);
      }
      resetListeners();
      isEpisodePaneOpened.value = false;
      isChaptersPaneOpened.value = false;
      isSourcePaneOpened.value = false;
      isTracksPaneOpened.value = false;
      isAudioPaneOpened.value = false;
      isSyncSubsPaneOpened.value = false;
      isSpeedPaneOpened.value = false;
      isWatchTogetherPaneOpened.value = false;
      isSettingsPaneOpened.value = false;
      isCastPaneOpened.value = false;
      currentEpisode.value = episode;
      _hasTrackedCompletedOnline = false;
      final stamp = DynamicKeys.offlineVideoProgress.get<int?>(videoPath, null);
      await _basePlayer.open(
        videoPath,
        startPosition: Duration(milliseconds: stamp ?? 0),
      );
      await _basePlayer.setRate(_sessionSpeed);
      final offlineVideo =
          episode.videoTracks?.firstWhereOrNull((v) => v.url == videoPath) ??
              model.Video(
                url: videoPath,
                quality: 'Offline',
                originalUrl: videoPath,
                headerKeys: [],
                headerValues: [],
                subtitles: episode.videoTracks?.firstOrNull?.subtitles,
              );
      episodeTracks.value = [offlineVideo];
      selectedVideo.value = offlineVideo;

      _loadLocalSubtitles();
      applySavedProfile();
      return;
    }

    if (episode.source == 'local' &&
        episode.link != null &&
        episode.link!.isNotEmpty) {
      await _trackLocally(syncToCloud: false);
      _basePlayer.pause();
      resetListeners();
      isEpisodePaneOpened.value = false;
      isChaptersPaneOpened.value = false;
      isSourcePaneOpened.value = false;
      isTracksPaneOpened.value = false;
      isAudioPaneOpened.value = false;
      isSyncSubsPaneOpened.value = false;
      isSpeedPaneOpened.value = false;
      isWatchTogetherPaneOpened.value = false;
      isSettingsPaneOpened.value = false;
      isCastPaneOpened.value = false;
      currentEpisode.value = episode;
      final localTrack =
          (episode.videoTracks != null && episode.videoTracks!.isNotEmpty)
              ? episode.videoTracks!.first
              : model.Video(
                  url: episode.link!,
                  quality: 'Local File',
                  originalUrl: episode.link!,
                );
      episodeTracks.value = [localTrack];
      selectedVideo.value = localTrack;
      final localStamp = savedEpisode?.timeStampInMilliseconds ?? 0;
      final localUrl = localTrack.url ?? episode.link ?? '';
      if (localUrl.isNotEmpty) {
        await _basePlayer.open(
          localUrl,
          startPosition: Duration(milliseconds: localStamp),
        );
      }
      await _basePlayer.setRate(_sessionSpeed);
      _extractSubtitles();
      applySavedProfile();
      return;
    }

    var showedLoader = false;
    try {
      final requestedKey = NextEpisodePreloadHelper.buildKey(episode);
      if (_preloadingEpisodeKey == requestedKey && _preloadFuture != null) {
        PlayerBottomSheets.showLoader();
        showedLoader = true;
        await _preloadFuture;
      }

      List<model.Video> resolvedTracks;
      model.Video matched;

      if (NextEpisodePreloadHelper.canUseFor(_preloadedNextEpisode, episode)) {
        final preloaded = _preloadedNextEpisode!;
        _clearPreloadedNextEpisode();
        resolvedTracks = preloaded.tracks;
        matched = preloaded.matchedVideo;
        Logger.i('Using preloaded next episode: EP ${episode.number}');
      } else {
        _clearPreloadedNextEpisode();
        if (!showedLoader) {
          PlayerBottomSheets.showLoader();
          showedLoader = true;
        }

        final data = await sourceController.activeSource.value!.methods
            .getVideoList(d.XEpisode(
          episodeNumber: episode.number.toString(),
          url: episode.link,
          sortMap: episode.sortMap.isEmpty ? null : episode.sortMap,
        ));

        if (data.isEmpty) {
          if (showedLoader) {
            PlayerBottomSheets.hideLoader();
            showedLoader = false;
          }
          snackBar(Get.context!.l10n.noServersFoundForThisEpisode);
          isEpisodePaneOpened.value = true;
          return;
        }

        resolvedTracks = data.map((e) => model.Video.fromVideo(e)).toList();
        matched = _findBestMatchingTrack(resolvedTracks, selectedVideo.value);
      }

      resetListeners();
      await _basePlayer.stop();
      setExternalSub(null, userInitiated: false);
      serverTestResults.clear();
      _failedServerKeys.clear();
      isTestingServers.value = false;
      currentEpisode.value = episode;
      _hasTrackedCompletedOnline = false;
      _hasTrackedInitialLocal = false;
      _hasTrackedInitialOnline = false;
      _resetSubtitleStateForNewMedia();

      episodeTracks.value = resolvedTracks;

      selectedVideo.value = matched;
      _extractSubtitles();

      _initializeAniSkip();

      final savedEpisodeData = savedEpisode;
      Duration startPosition = Duration.zero;

      if (savedEpisodeData != null) {
        final savedTimestamp = savedEpisodeData.timeStampInMilliseconds ?? 0;
        final episodeTotalDuration =
            savedEpisodeData.durationInMilliseconds ?? 0;

        final bool wasCompleted = episodeTotalDuration > 0 &&
            (savedTimestamp / episodeTotalDuration) * 100 >=
                settingsController.markAsCompleted;

        if (!wasCompleted && savedTimestamp > 0) {
          startPosition = Duration(milliseconds: savedTimestamp);
        }
      }

      await _switchMedia(matched.url ?? "", matched.headers,
          startPosition: startPosition);
    } catch (e) {
      snackBar(Get.context!.l10n.failedToLoadEpisodeCheckYour);
    } finally {
      if (showedLoader) {
        PlayerBottomSheets.hideLoader();
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      updateNavigatorState();
    }
  }

  Future<void> switchProvider(d.Source newSource) async {
    if (_isControllerClosed ||
        isPreview ||
        isOffline.value ||
        isSwitchingProvider.value) {
      return;
    }
    if (LocalLibraryPaths.isLocalMediaId(anilistData.id)) {
      snackBar('Cannot switch provider for local media');
      return;
    }
    final currentSource = sourceController.activeSource.value;
    if (currentSource != null && currentSource.id == newSource.id) {
      return;
    }

    final sourceName = (newSource.name ?? 'provider').trim();
    final targetEpisode = currentEpisode.value;
    final targetNumberText = targetEpisode.number.trim();
    final targetNumber = double.tryParse(targetNumberText) ??
        double.tryParse(
          parseEpisodeInfo(targetEpisode.number, targetEpisode.title).number,
        );

    isSwitchingProvider.value = true;
    snackBar(
      'Switching to $sourceName...',
      duration: 4000,
      icon: Icons.swap_horiz_rounded,
    );
    try {
      String sanitize(String value) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed == '?' || trimmed == '??') return '';
        return trimmed;
      }

      final englishTitle = sanitize(anilistData.title);
      final romajiTitle = sanitize(anilistData.romajiTitle);
      final first = englishTitle.isNotEmpty
          ? englishTitle
          : (romajiTitle.isNotEmpty ? romajiTitle : 'Unknown Title');
      final second = romajiTitle.isNotEmpty ? romajiTitle : first;

      final mappingKey =
          '${newSource.id}-${anilistData.id}-${anilistData.serviceType.index}';
      final savedTitle =
          DynamicKeys.mappedMediaTitle.get<String?>(mappingKey, null);
      final status = ''.obs;
      String? searchError;

      final mapped = await SourceMapper.mapMedia(
        ['$first*ANIME', second],
        status,
        mediaId: anilistData.id.toString(),
        type: anilistData.mediaType,
        savedTitle: savedTitle,
        synonyms: anilistData.synonyms,
        overrideSource: newSource,
        onSearchError: (err) => searchError = err,
      );

      if (_isControllerClosed) return;
      if (searchError != null || mapped == null || mapped.id.isEmpty) {
        snackBar(
          searchError != null
              ? 'Failed to search $sourceName'
              : 'No match found on $sourceName',
        );
        return;
      }

      final detail = await newSource.methods.getDetail(
        d.XMedia.withUrl(mapped.id),
      );
      if (_isControllerClosed) return;

      final rawEps = (detail.episodes ?? []).reversed.toList();
      final converted = rawEps.map((ep) => XEpisodeToEpisode(ep)).toList();
      for (final episode in converted) {
        if (episode.title?.toLowerCase().contains('[filler]') ?? false) {
          episode.filler = true;
        }
        final info = parseEpisodeInfo(episode.number, episode.title);
        if (info.number.isNotEmpty && info.number != episode.number) {
          episode.number = info.number;
        }
        if (info.season != null &&
            episode.sortMap['season'] == null &&
            episode.sortMap['Season'] == null) {
          final map = Map<String, String>.from(episode.sortMap);
          map['season'] = info.season!;
          episode.headers = map;
        }
      }

      if (converted.isEmpty) {
        snackBar('No episodes found on $sourceName');
        return;
      }

      Episode? matchedEpisode;
      if (targetNumber != null) {
        matchedEpisode = converted.firstWhereOrNull((ep) {
          final numVal = double.tryParse(ep.number.trim()) ??
              double.tryParse(
                parseEpisodeInfo(ep.number, ep.title).number,
              );
          return numVal != null && (numVal - targetNumber).abs() < 0.001;
        });
      }
      matchedEpisode ??= converted.firstWhereOrNull(
        (ep) => ep.number.trim() == targetNumberText,
      );

      if (matchedEpisode == null) {
        snackBar(
          'Episode ${targetEpisode.number} not found on $sourceName',
        );
        return;
      }

      final data = await newSource.methods.getVideoList(
        d.XEpisode(
          episodeNumber: matchedEpisode.number.toString(),
          url: matchedEpisode.link,
          sortMap:
              matchedEpisode.sortMap.isEmpty ? null : matchedEpisode.sortMap,
        ),
      );
      if (_isControllerClosed) return;

      if (data.isEmpty) {
        snackBar(
          'No servers found for Ep ${matchedEpisode.number} on $sourceName',
        );
        return;
      }

      final resolvedTracks = data.map((e) => model.Video.fromVideo(e)).toList();
      final matchedVideo =
          _findBestMatchingTrack(resolvedTracks, selectedVideo.value);
      final resumePosition = currentPosition.value;

      sourceController.setActiveSource(
        newSource,
        mediaId: anilistData.id.toString(),
      );
      if (mapped.title.isNotEmpty) {
        DynamicKeys.mappedMediaTitle.set(mappingKey, mapped.title);
      }

      episodeList
        ..clear()
        ..addAll(converted);
      episodeListVersion.value++;

      _clearPreloadedNextEpisode();
      _detachServerStream(cancel: true);
      resetListeners();
      await _basePlayer.stop();
      setExternalSub(null, userInitiated: false);
      serverTestResults.clear();
      _failedServerKeys.clear();
      isTestingServers.value = false;
      currentEpisode.value = matchedEpisode;
      _hasTrackedCompletedOnline = false;
      _hasTrackedInitialLocal = false;
      _hasTrackedInitialOnline = false;
      _resetSubtitleStateForNewMedia();

      episodeTracks.value = resolvedTracks;
      selectedVideo.value = matchedVideo;
      _extractSubtitles();
      _initializeAniSkip();

      await _switchMedia(
        matchedVideo.url ?? '',
        matchedVideo.headers,
        startPosition: resumePosition,
      );
      showControls.value = true;
      isSourcePaneOpened.value = true;
      snackBar('Switched to $sourceName');
    } catch (e) {
      Logger.e('Failed to switch provider to $sourceName: $e');
      if (!_isControllerClosed) {
        snackBar('Failed to switch to $sourceName');
      }
    } finally {
      isSwitchingProvider.value = false;
      updateNavigatorState();
    }
  }

  Episode? _resolveNextEpisodeTarget() {
    if (playerSettings.autoSkipFiller) {
      final currentIndex = currentEpisodeIndex;
      for (int i = currentIndex + 1; i < episodeList.length; i++) {
        if (episodeList[i].filler != true) return episodeList[i];
      }
    }
    return nextEpisode;
  }

  void _clearPreloadedNextEpisode() {
    _preloadedNextEpisode = null;
    _preloadingEpisodeKey = null;
    _preloadFuture = null;
  }

  void _maybePreloadNextEpisode(Duration position) {
    if (_isControllerClosed || _isReloadingPlayer.value) return;
    if (sourceController.activeSource.value == null) return;
    final target = _resolveNextEpisodeTarget();
    if (!NextEpisodePreloadHelper.shouldTriggerPreload(
      position: position,
      duration: episodeDuration.value,
      isPlaying: isPlaying.value,
      isOffline: isOffline.value,
      target: target,
      preloadingKey: _preloadingEpisodeKey,
      preloaded: _preloadedNextEpisode,
    )) {
      return;
    }

    final targetEpisode = target!;
    final targetKey = NextEpisodePreloadHelper.buildKey(targetEpisode);
    final source = sourceController.activeSource.value!;
    final previousTrack = selectedVideo.value;
    _preloadingEpisodeKey = targetKey;
    Logger.i('Preloading next episode in background: EP ${targetEpisode.number}');

    final future = () async {
      try {
        final data = await source.methods.getVideoList(d.XEpisode(
          episodeNumber: targetEpisode.number.toString(),
          url: targetEpisode.link,
          sortMap: targetEpisode.sortMap.isEmpty ? null : targetEpisode.sortMap,
        ));
        if (_isControllerClosed || _preloadingEpisodeKey != targetKey) return;
        if (data.isEmpty) {
          Logger.d('Preload returned no servers for EP ${targetEpisode.number}');
          return;
        }
        final tracks = data.map((e) => model.Video.fromVideo(e)).toList();
        final matched = _findBestMatchingTrack(tracks, previousTrack);
        _preloadedNextEpisode = PreloadedEpisode(
          key: targetKey,
          episode: targetEpisode,
          tracks: tracks,
          matchedVideo: matched,
          fetchedAt: DateTime.now(),
        );
        Logger.i('Next episode preloaded cleanly: EP ${targetEpisode.number}');
        final matchedUrl = matched.url ?? '';
        if (matchedUrl.isNotEmpty) {
          unawaited(
            NextEpisodePreloadHelper.warmUpStream(matchedUrl, matched.headers),
          );
        }
      } catch (e) {
        Logger.d('Background preload failed for EP ${targetEpisode.number}: $e');
      } finally {
        if (_preloadingEpisodeKey == targetKey) {
          _preloadingEpisodeKey = null;
          _preloadFuture = null;
        }
      }
    }();
    _preloadFuture = future;
  }

  model.Video _findBestMatchingTrack(
    List<model.Video> tracks,
    model.Video? previousTrack,
  ) {
    if (tracks.isEmpty) {
      throw Exception('No tracks available');
    }

    if (previousTrack == null) {
      if (ServerPreferenceHelper.rememberEnabled) {
        final preferred = ServerPreferenceHelper.findMatchingTrack(
          tracks,
          ServerPreferenceHelper.defaultQuality,
          requirePlayableUrl: true,
        );
        if (preferred != null) return preferred;
        final backup = ServerPreferenceHelper.findMatchingTrack(
          tracks,
          ServerPreferenceHelper.backupQuality,
          requirePlayableUrl: true,
        );
        if (backup != null) return backup;
      }
      final savedAnime = offlineStorage.getAnimeById(anilistData.id);
      final prevTrack = savedAnime?.currentEpisode?.currentTrack ??
          savedAnime?.watchedEpisodes?.lastOrNull?.currentTrack;
      if (prevTrack != null && prevTrack.isDub) {
        final dubTrack = tracks.firstWhereOrNull((t) => t.isDub);
        if (dubTrack != null) return dubTrack;
      }
      return tracks.first;
    }

    final prevIsDub = previousTrack.isDub;
    final scoredTracks = <Map<String, dynamic>>[];

    for (final track in tracks) {
      int score = 0;
      final quality = (track.quality ?? '').toLowerCase();
      final prevQuality = (previousTrack.quality ?? '').toLowerCase();
      final trackIsDub = track.isDub;

      if (prevIsDub == trackIsDub) {
        score += 100;
      } else {
        score -= 100;
      }

      final prevQualityRegex = RegExp(r'\d{3,4}p');
      final prevQualityMatch = prevQualityRegex.firstMatch(prevQuality);
      if (prevQualityMatch != null &&
          quality.contains(prevQualityMatch.group(0)!)) {
        score += 20;
      }

      final prevServer = prevQuality.split(' ').first.trim();
      if (prevServer.isNotEmpty && quality.startsWith(prevServer)) {
        score += 10;
      }

      if (prevQuality.isNotEmpty && quality == prevQuality) {
        score += 50;
      }

      scoredTracks.add({'track': track, 'score': score});
    }

    scoredTracks
        .sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));

    return scoredTracks.first['track'];
  }

  String _stripServerSuffix(String label) {
    final suffixIndex = label.lastIndexOf(' [');
    if (suffixIndex == -1 || !label.endsWith(']')) return label.trim();
    return label.substring(0, suffixIndex).trim();
  }

  List<model.Track> _processSubtitles(
    List<model.Video> tracks, {
    required bool includeServerSuffix,
  }) {
    final allSubtitles = <model.Track>[];

    for (var track in tracks) {
      if (track.subtitles?.isEmpty ?? true) continue;

      final processedSubs = track.subtitles!.map((sub) {
        final serverName = track.quality ?? 'Unknown';
        final baseLabel = (sub.label ?? 'Unknown').trim();
        final label = includeServerSuffix
            ? '$baseLabel [$serverName]'
            : _stripServerSuffix(baseLabel);
        return model.Track(
          file: sub.file,
          label: label,
        );
      }).toList();

      allSubtitles.addAll(processedSubs);
    }

    allSubtitles.sort(_subtitleComparator);

    final seen = <String>{};
    return allSubtitles.where((sub) {
      if (seen.contains(sub.file)) return false;
      seen.add(sub.file ?? '');
      return true;
    }).toList();
  }

  List<model.Track> getCurrentStreamSubtitleOptions() {
    final currentUrl = selectedVideo.value?.url;
    final tracks = currentUrl == null
        ? <model.Video>[]
        : episodeTracks.where((v) => v.url == currentUrl).toList();
    return _processSubtitles(
      tracks.isNotEmpty
          ? tracks
          : [if (selectedVideo.value != null) selectedVideo.value!],
      includeServerSuffix: false,
    );
  }

  List<model.Track> getAllStreamSubtitleOptions() {
    return _processSubtitles(
      episodeTracks,
      includeServerSuffix: true,
    );
  }

  int _subtitleComparator(model.Track a, model.Track b) {
    return compareSubtitleLabels(a.label, b.label);
  }

  bool _matchesPreferredLanguage(String? label, String preferredLangCode) {
    if (label == null || label.isEmpty || preferredLangCode == 'none') {
      return false;
    }
    final normLabel = label.toLowerCase();
    final normCode = preferredLangCode.toLowerCase();
    final fullName =
        SubtitleTranslator.languages[preferredLangCode]?.toLowerCase();
    final extName = extensionLanguageNameByCode[normCode]?.toLowerCase();
    return normLabel.contains(normCode) ||
        (fullName != null && normLabel.contains(fullName)) ||
        (extName != null && normLabel.contains(extName));
  }

  bool shouldShowSubtitlesForCurrentMedia() {
    final activeAudio = selectedAudioTrack.value;
    final hasRealEmbeddedAudio = activeAudio != null &&
        activeAudio.id != 'no' &&
        activeAudio.id != 'auto';
    final videoAudioLabels = (selectedVideo.value?.audios ?? [])
        .map((a) => a.label ?? '')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return SubtitlePolicy.shouldEnableSubtitles(
      rememberedShowSubtitle: settings.showSubtitle,
      autoSubtitleByAudio: settings.autoSubtitleByAudio,
      externalAudioLabel: selectedExternalAudio.value?.label,
      audioTrackLanguage: hasRealEmbeddedAudio ? activeAudio.language : null,
      audioTrackTitle: hasRealEmbeddedAudio ? activeAudio.title : null,
      videoQuality: selectedVideo.value?.quality,
      videoAudioLabels: videoAudioLabels,
    );
  }

  String _currentAudioSignature() {
    final activeAudio = selectedAudioTrack.value;
    final hasRealEmbeddedAudio = activeAudio != null &&
        activeAudio.id != 'no' &&
        activeAudio.id != 'auto';
    final videoAudioLabels = (selectedVideo.value?.audios ?? [])
        .map((a) => a.label ?? '')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return SubtitlePolicy.audioSignature(
      externalAudioLabel: selectedExternalAudio.value?.label,
      audioTrackId: hasRealEmbeddedAudio ? activeAudio.id : null,
      audioTrackLanguage: hasRealEmbeddedAudio ? activeAudio.language : null,
      audioTrackTitle: hasRealEmbeddedAudio ? activeAudio.title : null,
      videoQuality: selectedVideo.value?.quality,
      videoAudioLabels: videoAudioLabels,
    );
  }

  void _resetSubtitleStateForNewMedia() {
    _hasAutoSelectedPreferredSub = false;
    _hasUserOverriddenSubtitleForEpisode = false;
    _lastEvaluatedAudioSignature = null;
    _subtitlePolicyGeneration++;
    _lastAppliedSubtitleOffSignature = null;
    _pendingAudioTrackId = null;
    _pendingAudioSwitchTimestampMs = 0;
    selectedSubsTrack.value = null;
    selectedExternalSub.value = model.Track();
    subtitleText.value = [];
    translatedSubtitle.value = '';
  }

  void _handleAudioMetadataChanged() {
    if (!settings.autoSubtitleByAudio) return;
    final signature = _currentAudioSignature();
    if (signature == _lastEvaluatedAudioSignature) return;
    _lastEvaluatedAudioSignature = signature;
    if (_hasUserOverriddenSubtitleForEpisode) return;
    _hasAutoSelectedPreferredSub = false;
    reapplySubtitlePolicy(resetUserOverride: false);
  }

  void setAutoSubtitleByAudio(bool enabled) {
    settings.autoSubtitleByAudio = enabled;
    reapplySubtitlePolicy(resetUserOverride: true);
  }

  void reapplySubtitlePolicy({bool resetUserOverride = false}) {
    _subtitlePolicyGeneration++;
    if (resetUserOverride) {
      _hasUserOverriddenSubtitleForEpisode = false;
      _hasAutoSelectedPreferredSub = false;
    }
    _lastEvaluatedAudioSignature = _currentAudioSignature();

    if (!shouldShowSubtitlesForCurrentMedia()) {
      _hasAutoSelectedPreferredSub = true;
      _lastAppliedSubtitleOffSignature = _lastEvaluatedAudioSignature;
      setExternalSub(null, userInitiated: false);
      return;
    }

    _lastAppliedSubtitleOffSignature = null;

    final currentStreamSubs = getCurrentStreamSubtitleOptions();
    if (currentStreamSubs.isNotEmpty) {
      final chosen = _pickPreferredExternalSub(currentStreamSubs);
      if (chosen != null) {
        _hasAutoSelectedPreferredSub = true;
        setExternalSub(chosen, userInitiated: false);
        return;
      }
    }

    final chosenEmbedded = _pickPreferredEmbeddedSub();
    if (chosenEmbedded != null) {
      _hasAutoSelectedPreferredSub = true;
      setSubtitleTrack(chosenEmbedded, userInitiated: false);
    }
  }

  model.Track? _pickPreferredExternalSub(List<model.Track> subs) {
    if (subs.isEmpty) return null;
    final preferredLang = playerSettings.preferredSubtitleLanguage;
    final match = preferredLang != 'none'
        ? subs.firstWhereOrNull(
            (e) => _matchesPreferredLanguage(e.label, preferredLang))
        : subs.firstWhereOrNull((e) => isEnglishSubtitleLabel(e.label));
    return match ?? subs.first;
  }

  SubtitleTrack? _pickPreferredEmbeddedSub() {
    final realSubs = embeddedSubs.value
        .where((t) => t.id != 'no' && t.id != 'auto')
        .toList();
    if (realSubs.isEmpty) return null;

    final preferredLang = playerSettings.preferredSubtitleLanguage;
    if (preferredLang != 'none') {
      final match = realSubs.firstWhereOrNull((track) =>
          _matchesPreferredLanguage(
              '${track.language ?? ''} ${track.title ?? ''}', preferredLang));
      if (match != null) return match;
    }

    final engMatch = realSubs.firstWhereOrNull((track) =>
        '${track.language ?? ''} ${track.title ?? ''}'
            .toLowerCase()
            .contains('eng'));
    return engMatch ?? realSubs.first;
  }

  void _tryAutoSelectPreferredSubtitle() {
    if (_hasUserOverriddenSubtitleForEpisode) return;

    final shouldEnable = shouldShowSubtitlesForCurrentMedia();
    final signature = _currentAudioSignature();
    _lastEvaluatedAudioSignature = signature;

    if (!shouldEnable) {
      if (!_hasAutoSelectedPreferredSub ||
          selectedSubsTrack.value != null ||
          _lastAppliedSubtitleOffSignature != signature) {
        _hasAutoSelectedPreferredSub = true;
        _lastAppliedSubtitleOffSignature = signature;
        final offGen = ++_subtitlePolicyGeneration;
        selectedSubsTrack.value = null;
        selectedExternalSub.value = model.Track();
        subtitleText.value = [];
        translatedSubtitle.value = '';
        _applySubtitleTrack(SubtitleTrack.no(), allowReload: false);
        Future.delayed(const Duration(milliseconds: 200), () {
          if (offGen == _subtitlePolicyGeneration &&
              !_hasUserOverriddenSubtitleForEpisode &&
              !shouldShowSubtitlesForCurrentMedia()) {
            _applySubtitleTrack(SubtitleTrack.no(), allowReload: false);
          }
        });
      }
      return;
    }

    if (_hasAutoSelectedPreferredSub) return;

    if (selectedSubsTrack.value != null) {
      _hasAutoSelectedPreferredSub = true;
      final restoreGen = _subtitlePolicyGeneration;
      Future.delayed(const Duration(milliseconds: 500), () {
        if (restoreGen == _subtitlePolicyGeneration &&
            selectedSubsTrack.value != null) {
          _applySubtitleTrack(selectedSubsTrack.value!, allowReload: false);
        }
      });
      return;
    }

    final preferredLang = playerSettings.preferredSubtitleLanguage;
    final match = _pickPreferredEmbeddedSub();
    if (match == null) return;
    if (preferredLang == 'none' && !settings.autoSubtitleByAudio) return;

    _hasAutoSelectedPreferredSub = true;
    final selectGen = _subtitlePolicyGeneration;
    Future.delayed(const Duration(milliseconds: 500), () {
      if (selectGen == _subtitlePolicyGeneration &&
          !_hasUserOverriddenSubtitleForEpisode &&
          selectedSubsTrack.value == null &&
          shouldShowSubtitlesForCurrentMedia()) {
        setSubtitleTrack(match, userInitiated: false);
      }
    });
  }

  void _extractSubtitles() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      externalSubs.value = getAllStreamSubtitleOptions();

      final shouldEnable = shouldShowSubtitlesForCurrentMedia();
      _lastEvaluatedAudioSignature = _currentAudioSignature();

      if (!_hasUserOverriddenSubtitleForEpisode && !shouldEnable) {
        _hasAutoSelectedPreferredSub = true;
        setExternalSub(null, userInitiated: false);
        return;
      }

      final currentStreamSubs = getCurrentStreamSubtitleOptions();
      if (currentStreamSubs.isEmpty) {
        if (selectedExternalSub.value.file != null) {
          selectedExternalSub.value = model.Track();
        }
        if (!_hasUserOverriddenSubtitleForEpisode && !shouldEnable) {
          setExternalSub(null, userInitiated: false);
        }
        return;
      }

      if (selectedExternalSub.value.file != null &&
          currentStreamSubs
              .any((e) => e.file == selectedExternalSub.value.file)) {
        final match = currentStreamSubs.firstWhere(
          (e) => e.file == selectedExternalSub.value.file,
          orElse: () => currentStreamSubs.first,
        );
        selectedExternalSub.value = match;
        return;
      }

      if (_hasUserOverriddenSubtitleForEpisode) {
        return;
      }

      _hasAutoSelectedPreferredSub = true;
      final match = _pickPreferredExternalSub(currentStreamSubs);
      if (match != null) {
        setExternalSub(match, userInitiated: false);
      }
    });
  }

  Future<void> _switchMedia(String url, Map<String, String>? headers,
      {Duration? startPosition}) async {
    if (PlayerKeys.useExternalPlayer.get<bool>(false)) {
      await launchExternalPlayer();
      return;
    }

    isLoadingVideo.value = true;
    episodeDuration.value = Duration.zero;
    try {
      if (_basePlayer is MediaKitPlayer) {
        await _basePlayer.open("");
      }

      if (isTorrentUrl(url)) {
        _isTorrentBuffering = true;
        isBuffering.value = true;
        try {
          Logger.i(
              'Torrent URL detected (switch), resolving stream via TorrServer...');
          final episodeNum = currentEpisode.value.number;
          final streamUrl = await TorrentService.instance.startStream(
            url: url,
            title: anilistData.title,
            episode: episodeNum.toString(),
          );
          url = streamUrl;
          isTorrentStream.value = true;
          currentTorrentInfo.value = TorrentService.instance.activeTorrent;
          currentTorrentFile.value = TorrentService.instance.activeFile;
          Logger.i('Torrent stream resolved: $url');
        } catch (e) {
          _isTorrentBuffering = false;
          isBuffering.value = false;
          isTorrentStream.value = false;
          currentTorrentInfo.value = null;
          currentTorrentFile.value = null;
          Logger.e('Failed to resolve torrent stream: $e');
          snackBar(Get.context!.l10n.failedToStartTorrentStream(e.toString()));
          return;
        }
      } else {
        _syncExistingTorrentSession();
      }

      await _basePlayer.open(url, headers: headers, startPosition: startPosition);
      await _basePlayer.setRate(_sessionSpeed);
      _autoSelectAudioTrack();
    } finally {
      if (episodeDuration.value > Duration.zero || url.isEmpty) {
        isLoadingVideo.value = false;
      }
    }
  }

  void _syncExistingTorrentSession() {
    final video = selectedVideo.value;
    final activeTorrent = TorrentService.instance.activeTorrent;
    final activeFile = TorrentService.instance.activeFile;
    final isResolvedTorrent = video != null &&
        activeTorrent != null &&
        activeFile != null &&
        (video.quality == 'Torrent' || isTorrentUrl(video.originalUrl ?? ''));
    if (isResolvedTorrent) {
      isTorrentStream.value = true;
      currentTorrentInfo.value = activeTorrent;
      currentTorrentFile.value = activeFile;
    } else {
      isTorrentStream.value = false;
      currentTorrentInfo.value = null;
      currentTorrentFile.value = null;
    }
  }

  Future<void> switchTorrentFile(TorrentFileStat file) async {
    if (currentTorrentFile.value?.id == file.id) return;
    try {
      _isTorrentBuffering = true;
      isBuffering.value = true;
      final newUrl = TorrentService.instance.switchStreamFile(file.id);
      currentTorrentFile.value = file;
      currentEpisode.value.title = p.basenameWithoutExtension(file.path);
      currentEpisode.refresh();
      if (_basePlayer is MediaKitPlayer) {
        await _basePlayer.open("");
      }
      await _basePlayer.open(newUrl, startPosition: Duration.zero);
      await _basePlayer.setRate(_sessionSpeed);
      _autoSelectAudioTrack();
      AnymeXToast.show(
        message: Get.context!.l10n.playing((p.basename(file.path)).toString()),
      );
    } catch (e) {
      _isTorrentBuffering = false;
      isBuffering.value = false;
      Logger.e('Failed to switch torrent file: $e');
      snackBar(Get.context!.l10n.failedToSwitchTorrentFile(e.toString()));
    }
  }

  Future<void> delete() async {
    for (final subscription in _playerSubscriptions) {
      subscription.cancel();
    }
    _playerSubscriptions.clear();

    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();

    await _deactivateMediaSession();
    await _basePlayer.pause();
    _subSyncWorker?.dispose();
    _panePauseWorker?.dispose();
    _seekDebounce?.cancel();
    _rpcSeekDebounceTimer?.cancel();
    _brightnessTimer?.cancel();
    _volumeTimer?.cancel();
    _controlsTimer?.cancel();
    _autoHideTimer?.cancel();
    _autoSkipCountdownTimer?.cancel();

    try {
      _trackLocally(syncToCloud: false);
      if (!isOffline.value) {
        final hasCrossedLimit = _shouldMarkAsCompleted;
        _trackOnline(hasCrossedLimit);
        _syncCloudProgressOnExit();
        if (hasCrossedLimit) {
          _maybePromptCompletionRating();
        }
      }
    } catch (e) {
      Logger.e('Error saving during dispose: $e');
    }

    _revertOrientations();
    if (!isOffline.value && Get.isRegistered<DiscordRPCController>()) {
      DiscordRPCController.instance.updateMediaPresence(media: anilistData);
    }

    final active = sourceController.activeSource.value;
    if (active != null && active is ASource) {
      try {
        await active.methods.stopHttpServer();
      } catch (e) {
        Logger.e('Error stopping http server: $e');
      }
    }

    try {
      await seekPreviewEngine?.dispose();
      seekPreviewEngine = null;
    } catch (_) {}

    await _basePlayer.dispose();

    try {
      unawaited(TorrentService.instance.stopStream());
    } catch (_) {}
    isTorrentStream.value = false;
    currentTorrentInfo.value = null;
    currentTorrentFile.value = null;

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
      }
    } catch (_) {}
  }

  void _revertOrientations() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!Platform.isAndroid &&
        !Platform.isIOS &&
        AnymeXTitleBar.isFullScreen.value) {
      AnymeXTitleBar.setFullScreen(false);
    }
    if (Platform.isAndroid) {
      _setAndroidOrientationMode('unspecified');
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight
      ]);
    }
  }

  void _initSeekPreviewEngine() {
    if (!settings.enableSeekPreview.value) return;
    if (_basePlayer is! MediaKitPlayer) return;

    seekPreviewEngine = SeekPreviewEngine(
      mainPlayerProvider: () => _basePlayer as MediaKitPlayer,
      streamUrlProvider: () => isOffline.value ? offlineVideoPath : selectedVideo.value?.url,
      headersProvider: () => selectedVideo.value?.headers ?? const {},
    );
  }

  void onScrubbingUpdate(Duration pos) {
    isSeeking.value = true;
    _cancelAutoHideTimer();
    scrubbingPosition.value = pos;
    if (settings.enableSeekPreview.value && seekPreviewEngine != null) {
      seekPreviewEngine!.seek(pos);
    }
  }

  void onScrubbingEnd() {
    isSeeking.value = false;
    final target = scrubbingPosition.value;
    scrubbingPosition.value = null;
    seekPreviewEngine?.stop();
    if (target != null) {
      seekTo(target);
    }
    _resetAutoHideTimer();
  }

  String? getChapterTitleAt(Duration pos) {
    if (chapters.isEmpty) return null;
    final posSec = pos.inMilliseconds / 1000.0;
    for (int i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final nextStart = i + 1 < chapters.length ? chapters[i + 1].startSeconds : double.infinity;
      if (posSec >= ch.startSeconds && posSec < nextStart) {
        return ch.title;
      }
    }
    return null;
  }

  void seekTo(Duration pos) {
    currentPosition.value = pos;

    _seekDebounce?.cancel();
    _seekDebounce = Timer(const Duration(milliseconds: 100), () {
      _seekTo(pos);
    });

    _rpcSeekDebounceTimer?.cancel();
    _rpcSeekDebounceTimer = Timer(const Duration(seconds: 10), () {
      if (isClosed || isOffline.value) return;
      if (!Get.isRegistered<DiscordRPCController>()) return;
      currentEpisode.value.timeStampInMilliseconds =
          currentPosition.value.inMilliseconds;
      if (isPlaying.value) {
        _updateRpc();
      } else {
        DiscordRPCController.instance.updateAnimePresencePaused(
          anime: anilistData,
          episode: currentEpisode.value,
          totalEpisodes: episodeList.length.toString(),
        );
      }
    });
  }

  void _seekTo(Duration pos) async => await _basePlayer.seek(pos);

  void play() {
    _pausedByPane = false;
    _basePlayer.play();
    onUserInteraction();
  }

  void pause() {
    _pausedByPane = false;
    _basePlayer.pause();
    onUserInteraction();
  }

  Future<T?> showSheetWithPause<T>(Future<T?> Function() openSheet) async {
    if (!playerSettings.pauseOnPaneOpen) {
      return await openSheet();
    }
    final wasPlaying = isPlaying.value;
    if (wasPlaying) _basePlayer.pause();
    try {
      return await openSheet();
    } finally {
      if (wasPlaying) _basePlayer.play();
    }
  }

  void setRate(double rate, {bool updateSession = true}) {
    if (updateSession) {
      _sessionSpeed = rate;
    }
    playbackSpeed.value = rate;
    _basePlayer.setRate(rate);
  }

  void megaSeek(int seconds) {
    seekTo(currentPosition.value + Duration(seconds: seconds));
  }

  void setVideoTrack(VideoTrack track) {
    _basePlayer.setVideoTrack(track);
    selectedQualityTrack.value = track;
  }

  void setAudioTrack(AudioTrack track, {bool userInitiated = false}) {
    if (userInitiated) {
      if (track.id != 'no' && track.id != 'auto') {
        _pendingAudioTrackId = track.id;
        _pendingAudioSwitchTimestampMs = DateTime.now().millisecondsSinceEpoch;
      } else {
        _pendingAudioTrackId = null;
        _pendingAudioSwitchTimestampMs = 0;
      }
      selectedAudioTrack.value = track;
      if (settings.autoSubtitleByAudio) {
        reapplySubtitlePolicy(resetUserOverride: true);
      }
      final gen = _subtitlePolicyGeneration;
      _basePlayer.setAudioTrack(track).then((_) {
        if (gen == _subtitlePolicyGeneration &&
            !_hasUserOverriddenSubtitleForEpisode &&
            settings.autoSubtitleByAudio &&
            !shouldShowSubtitlesForCurrentMedia()) {
          _applySubtitleTrack(SubtitleTrack.no(), allowReload: false);
        }
      }).catchError((_) {});
      return;
    }
    _basePlayer.setAudioTrack(track);
  }

  void setSubtitleTrack(SubtitleTrack track, {bool userInitiated = true}) {
    _subtitlePolicyGeneration++;
    if (userInitiated) {
      _hasUserOverriddenSubtitleForEpisode = true;
      _hasAutoSelectedPreferredSub = true;
      settings.showSubtitle = track.id != 'no';
    }

    selectedSubsTrack.value = track.id == 'no' ? null : track;

    if (track.id == 'no') {
      _lastAppliedSubtitleOffSignature = _currentAudioSignature();
      selectedExternalSub.value = model.Track();
    } else if (track.id != 'auto' && _isExternalSubtitleTrack(track)) {
      final match = externalSubs.value.firstWhere(
        (sub) {
          final isUrlMatch = sub.file == track.url;
          final trackTitle = track.title?.trim().toLowerCase() ?? '';
          final label = sub.label?.trim().toLowerCase() ?? '';
          final isLabelMatch =
              label.contains(trackTitle) || trackTitle.contains(label);
          return isUrlMatch || isLabelMatch;
        },
        orElse: () => externalSubs.value.first,
      );
      selectedExternalSub.value = match;
    } else {
      selectedExternalSub.value = model.Track();
    }

    _applySubtitleTrack(track);
  }

  void togglePlayPause() {
    _basePlayer.playOrPause();
    onUserInteraction();
  }

  void toggleMute() {
    final currentVolume = _basePlayer.state.volume;
    _basePlayer.setVolume(currentVolume == 0 ? 1 : 0);
    onUserInteraction();
  }

  void toggleFullScreen() {
    AnymeXTitleBar.toggleFullScreen();
    onUserInteraction();
  }

  void onVerticalDragStart(BuildContext context, DragStartDetails details) {
    if (isLocked.value) return;
    if (settings.enableSwipeControls) {
      _controlsTimer?.cancel();
      _cancelAutoHideTimer();

      _wasControlsVisible = showControls.value;

      if (showControls.value) {
        toggleControls(val: false);
      }
    }
  }

  void onVerticalDragUpdate(BuildContext context, DragUpdateDetails e) {
    if (isLocked.value) return;
    if (!settings.enableSwipeControls) return;

    final size = MediaQuery.sizeOf(context);
    final position = e.localPosition;
    if (position.dy < size.height * 0.2 || position.dy > size.height * 0.8) {
      return;
    }

    const sensitivity = 200.0;
    final brightnessWidth = PlayerUiKeys.brightnessGestureWidth
        .get<double>(0.35)
        .clamp(0.10, 0.45);
    final volumeWidth =
        PlayerUiKeys.volumeGestureWidth.get<double>(0.35).clamp(0.10, 0.45);

    final delta = e.delta.dy;
    if (position.dx <= size.width * brightnessWidth) {
      final bright = brightness.value - delta / sensitivity;
      setBrightness(bright.clamp(0.0, 1.0), isDragging: true);
    } else if (position.dx >= size.width * (1.0 - volumeWidth)) {
      final newVol = (volume.value - delta / sensitivity).clamp(0.0, 2.0);
      if (volume.value != newVol) {
        setVolume(newVol, isDragging: true);
      }
    }
  }

  void onVerticalDragEnd(BuildContext context, DragEndDetails details) {
    if (isLocked.value) return;
    if (settings.enableSwipeControls) {
      _controlsTimer?.cancel();
      _hideVolumeIndicatorAfterDelay();
      _hideBrightnessIndicatorAfterDelay();
      final restoreControls = _wasControlsVisible;
      _wasControlsVisible = false;
      if (restoreControls) {
        toggleControls(val: true);
      }
      _resetAutoHideTimer();
    }
  }

  double? _lastSystemVolumeSent;
  double? _lastPlayerVolumeSent;

  Future<void> setVolume(double value, {bool isDragging = false}) async {
    volume.value = value;
    volumeIndicator.value = true;
    _volumeTimer?.cancel();

    brightnessIndicator.value = false;
    _brightnessTimer?.cancel();

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final targetSysVol = (value <= 1.0 ? value : 1.0).clamp(0.0, 1.0);
        final targetPlayerVol = value <= 1.0 ? 1.0 : value;

        if (_lastSystemVolumeSent == null ||
            (targetSysVol - _lastSystemVolumeSent!).abs() >= 0.01 ||
            targetSysVol == 0.0 ||
            targetSysVol == 1.0) {
          if (_lastSystemVolumeSent != targetSysVol) {
            _lastSystemVolumeSent = targetSysVol;
            unawaited(VolumeController.instance.setVolume(targetSysVol));
          }
        }

        if (_lastPlayerVolumeSent == null ||
            (targetPlayerVol - _lastPlayerVolumeSent!).abs() >= 0.01 ||
            targetPlayerVol == 1.0) {
          if (_lastPlayerVolumeSent != targetPlayerVol) {
            _lastPlayerVolumeSent = targetPlayerVol;
            unawaited(_basePlayer.setVolume(targetPlayerVol));
          }
        }
      } else {
        if (_lastPlayerVolumeSent != value) {
          _lastPlayerVolumeSent = value;
          unawaited(_basePlayer.setVolume(value));
        }
      }
    } catch (_) {}

    if (!isDragging) {
      _hideVolumeIndicatorAfterDelay();
    }
  }

  Future<void> setBrightness(double value, {bool isDragging = false}) async {
    brightness.value = value;
    brightnessIndicator.value = true;
    _brightnessTimer?.cancel();

    volumeIndicator.value = false;
    _volumeTimer?.cancel();

    if (Platform.isAndroid || Platform.isIOS) {
      unawaited(
        ScreenBrightness.instance
            .setApplicationScreenBrightness(value)
            .catchError((e) {
          Logger.e("Error setting brightness: $e");
        }),
      );
    }

    if (!isDragging) {
      _hideBrightnessIndicatorAfterDelay();
    }
    refresh();
  }

  void _hideVolumeIndicatorAfterDelay() {
    _volumeTimer?.cancel();
    _volumeTimer = Timer(const Duration(milliseconds: 1500), () {
      volumeIndicator.value = false;
    });
  }

  void _hideBrightnessIndicatorAfterDelay() {
    _brightnessTimer?.cancel();
    _brightnessTimer = Timer(const Duration(milliseconds: 1500), () {
      brightnessIndicator.value = false;
    });
  }

  Future<void> pickLocalSubtitle() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['srt', 'vtt', 'ass', 'ssa'],
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        final fileName = p.basename(filePath);
        final track = model.Track(
          file: filePath,
          label: fileName,
        );
        if (!localSubtitles.any((t) => t.file == filePath)) {
          localSubtitles.add(track);
        }
        setExternalSub(track);
        AnymeXToast.show(message: Get.context!.l10n.subtitleLoaded(fileName.toString()));
      }
    } catch (e) {
      AnymeXToast.show(message: Get.context!.l10n.errorLoadingSubtitle(e.toString()));
    }
  }

  void setExternalSub(model.Track? track, {bool userInitiated = true}) {
    _subtitlePolicyGeneration++;
    final reqId = ++_externalSubRequestId;
    if (userInitiated) {
      _hasUserOverriddenSubtitleForEpisode = true;
      _hasAutoSelectedPreferredSub = true;
      settings.showSubtitle = track != null;
    }
    if (track == null) {
      _pendingExternalSubFetchUrl = null;
      _lastFetchedSubtitleUrl = null;
      _lastFetchedSubtitleContent = null;
      _lastSubtitleErrorToastUrl = null;
      _lastAppliedSubtitleOffSignature = _currentAudioSignature();
      selectedExternalSub.value = model.Track();

      selectedSubsTrack.value = null;
      _applySubtitleTrack(SubtitleTrack.no(), allowReload: false);

      subtitleText.value = [];
      translatedSubtitle.value = '';
      parsedSubtitleCues.clear();

      SubtitlePreTranslator.clearCache();
      return;
    }

    if (track.file?.isEmpty ?? true) {
      snackBar(Get.context!.l10n.corruptedSubtitle);
      return;
    }

    final subtitleUrl = _resolveSubtitleUrl(track.file!);
    final cleanPath = subtitleUrl.startsWith('file://')
        ? subtitleUrl.replaceFirst('file://', '')
        : subtitleUrl;
    final localFile = File(cleanPath);
    if (localFile.existsSync()) {
      _pendingExternalSubFetchUrl = null;
      selectedExternalSub.value = track;
      SubtitleTrack subtitleTrack;
      try {
        final bytes = localFile.readAsBytesSync();
        final content = normalizeSubtitleContent(decodeSubtitleBytes(bytes));
        subtitleTrack = SubtitleTrack.data(
          content,
          title: track.label,
        );
      } catch (_) {
        subtitleTrack = SubtitleTrack.uri(
          subtitleUrl,
          title: track.label,
        );
      }
      selectedSubsTrack.value = subtitleTrack;
      _applySubtitleTrack(subtitleTrack);
      if (playerSettings.autoTranslate && track.file != null) {
        startPreTranslation(subtitleUrl);
      }
      return;
    }

    final isRemote = subtitleUrl.startsWith('http://') ||
        subtitleUrl.startsWith('https://');
    if (isRemote) {
      _pendingExternalSubFetchUrl = subtitleUrl;
      selectedExternalSub.value = track;
      unawaited(_loadAndApplyRemoteExternalSub(
        reqId: reqId,
        track: track,
        subtitleUrl: subtitleUrl,
      ));
      if (playerSettings.autoTranslate && track.file != null) {
        startPreTranslation(subtitleUrl);
      }
      return;
    }

    _pendingExternalSubFetchUrl = null;
    selectedExternalSub.value = track;
    final subtitleTrack = SubtitleTrack.uri(
      subtitleUrl,
      title: track.label,
      headers: selectedVideo.value?.headers,
    );
    selectedSubsTrack.value = subtitleTrack;
    _applySubtitleTrack(subtitleTrack);

    if (playerSettings.autoTranslate && track.file != null) {
      startPreTranslation(subtitleUrl);
    }
  }

  Future<void> _loadAndApplyRemoteExternalSub({
    required int reqId,
    required model.Track track,
    required String subtitleUrl,
  }) async {
    final headers = selectedVideo.value?.headers;
    final cached = _lastFetchedSubtitleUrl == subtitleUrl &&
            _lastFetchedSubtitleContent != null
        ? SubtitleFetchResult(content: _lastFetchedSubtitleContent)
        : null;
    final result = cached ??
        await fetchSubtitleContentWithResult(subtitleUrl, headers: headers);

    if (reqId != _externalSubRequestId || _isControllerClosed) return;

    final content = result.content;
    if (content != null && content.isNotEmpty) {
      _lastSubtitleErrorToastUrl = null;
      _lastFetchedSubtitleUrl = subtitleUrl;
      _lastFetchedSubtitleContent = content;

      try {
        final cues = await SubParser.parseSubtitles(content);
        if (reqId == _externalSubRequestId && !_isControllerClosed) {
          parsedSubtitleCues.assignAll(cues);
        }
      } catch (e) {
        Logger.e('Failed to parse fetched subtitle cues: $e');
      }

      if (reqId != _externalSubRequestId || _isControllerClosed) return;

      final subtitleTrack = SubtitleTrack.data(
        content,
        title: track.label,
      );
      selectedSubsTrack.value = subtitleTrack;
      await _applySubtitleTrack(subtitleTrack);
      return;
    }

    parsedSubtitleCues.clear();
    final reason = result.errorMessage ?? 'Unavailable';
    Logger.e('Subtitle load failed ($reason): $subtitleUrl');
    if (_lastSubtitleErrorToastUrl != subtitleUrl) {
      _lastSubtitleErrorToastUrl = subtitleUrl;
      final label = (track.label ?? 'Subtitle').trim();
      snackBar(
        'Subtitle unavailable ($reason): $label — try another server or Online tab',
        duration: 4500,
      );
    }

    if (result.isNotFound) {
      selectedSubsTrack.value = null;
      subtitleText.value = [];
      translatedSubtitle.value = '';
      await _applySubtitleTrack(SubtitleTrack.no(), allowReload: false);
      return;
    }

    final fallbackTrack = SubtitleTrack.uri(
      subtitleUrl,
      title: track.label,
      headers: headers,
    );
    selectedSubsTrack.value = fallbackTrack;
    await _applySubtitleTrack(fallbackTrack);
  }

  void _autoSelectAudioTrack() {
    final audios = selectedVideo.value?.audios ?? [];
    if (audios.isNotEmpty) {
      final firstAudio = audios.first;
      if (firstAudio.file != null && firstAudio.file!.isNotEmpty) {
        setExternalAudio(firstAudio);
      }
    } else {
      selectedExternalAudio.value = null;
    }
  }

  void setExternalAudio(model.Track? track, {bool userInitiated = false}) {
    if (track == null || (track.file?.isEmpty ?? true)) {
      selectedExternalAudio.value = null;
      setAudioTrack(AudioTrack.auto(), userInitiated: false);
    } else {
      selectedExternalAudio.value = track;
      setAudioTrack(
        AudioTrack.uri(track.file!, title: track.label),
        userInitiated: false,
      );
    }
    if (userInitiated && settings.autoSubtitleByAudio) {
      reapplySubtitlePolicy(resetUserOverride: true);
    } else {
      _handleAudioMetadataChanged();
    }
  }

  String _resolveSubtitleUrl(String subtitlePath) {
    final raw = subtitlePath.trim();
    if (raw.startsWith('/') ||
        raw.startsWith('file:') ||
        raw.startsWith('content:') ||
        (Platform.isWindows && raw.contains(':\\'))) {
      return raw;
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.hasScheme) {
      return raw;
    }

    final baseUrl = selectedVideo.value?.url?.trim();
    if (baseUrl == null || baseUrl.isEmpty) {
      return raw;
    }

    final baseUri = Uri.tryParse(baseUrl);
    if (baseUri == null) {
      return raw;
    }

    try {
      return baseUri.resolve(raw).toString();
    } catch (_) {
      return raw;
    }
  }

  int _preTranslateRequestId = 0;

  void triggerPreTranslation() {
    final subtitleUrl = selectedExternalSub.value.file;
    if (subtitleUrl != null &&
        subtitleUrl.isNotEmpty &&
        playerSettings.autoTranslate) {
      startPreTranslation(_resolveSubtitleUrl(subtitleUrl));
    }
  }

  void startPreTranslation(String subtitleUrl) async {
    final targetLang = playerSettings.translateTo;
    if (subtitleUrl.trim().isEmpty ||
        targetLang.isEmpty ||
        targetLang == 'none') {
      return;
    }

    final requestId = ++_preTranslateRequestId;
    isPreTranslating.value = true;
    final startContext = Get.context;
    if (startContext != null) {
      preTranslateProgress.value = startContext.l10n.startingTranslationEllipsis;
      snackBar(startContext.l10n.preTranslatingSubtitles);
    }

    try {
      final success = await SubtitlePreTranslator.preTranslateFromUrl(
        subtitleUrl,
        targetLang,
      );

      if (requestId != _preTranslateRequestId) return;

      final doneContext = Get.context;
      if (doneContext != null && doneContext.mounted) {
        if (success) {
          snackBar(doneContext.l10n
              .subtitlesTranslatedEntries(SubtitlePreTranslator.totalEntries));
        } else {
          snackBar(doneContext.l10n.preTranslationFailedUsingRealTime);
        }
      }
    } catch (e) {
      if (requestId != _preTranslateRequestId) return;
      Logger.e('[PlayerController] Pre-translation error: $e');
      final errContext = Get.context;
      if (errContext != null && errContext.mounted) {
        snackBar(errContext.l10n.preTranslationErrorUsingRealTime);
      }
    }

    if (requestId == _preTranslateRequestId) {
      isPreTranslating.value = false;
      preTranslateProgress.value = '';
    }
  }

  void setRememberServerQuality(bool enabled) {
    rememberServerQuality.value = enabled;
    ServerPreferenceHelper.rememberEnabled = enabled;
  }

  void setDefaultServerQuality(String? label) {
    final trimmed = label?.trim() ?? '';
    final value = trimmed.isEmpty ? null : trimmed;
    defaultServerQuality.value = value;
    ServerPreferenceHelper.defaultQuality = value;
  }

  void setBackupServerQuality(String? label) {
    final trimmed = label?.trim() ?? '';
    final value = trimmed.isEmpty ? null : trimmed;
    backupServerQuality.value = value;
    ServerPreferenceHelper.backupQuality = value;
  }

  Future<void> _handlePlaybackOpenError() async {
    final currentVideo = selectedVideo.value;
    if (currentVideo != null) {
      final currentKey = ServerPreferenceHelper.videoKey(currentVideo);
      if (_failedServerKeys.contains(currentKey)) return;
      _failedServerKeys.add(currentKey);
    }

    final backup = ServerPreferenceHelper.findBackupFallback(
      tracks: episodeTracks,
      failedKeys: _failedServerKeys,
      backupLabel: backupServerQuality.value,
    );

    if (backup != null) {
      snackBar(
        'Server failed. Switched to backup: ${backup.quality ?? 'Auto'}',
      );
      selectedVideo.value = backup;
      selectedExternalAudio.value = null;
      _resetSubtitleStateForNewMedia();
      _extractSubtitles();
      await _switchMedia(
        backup.url.toString(),
        backup.headers,
        startPosition: _basePlayer.state.position,
      );
      return;
    }

    final ctx = Get.context;
    if (ctx != null) {
      snackBar(ctx.l10n.failedToOpenStreamPleaseTry);
    }
    if (episodeTracks.length > 1) {
      isSourcePaneOpened.value = true;
    }
  }

  void setServerTrack(model.Video track) async {
    if (track.url?.isEmpty ?? true) {
      snackBar(Get.context!.l10n.corruptedQuality);
      return;
    }

    _failedServerKeys.remove(ServerPreferenceHelper.videoKey(track));
    selectedVideo.value = track;
    selectedExternalAudio.value = null;
    _resetSubtitleStateForNewMedia();
    _extractSubtitles();
    await _switchMedia(track.url.toString(), track.headers,
        startPosition: _basePlayer.state.position);
  }

  Future<void> loadSubtitleCuesFromUrl(String url) async {
    try {
      parsedSubtitleCues.clear();
      final uri = Uri.tryParse(url);
      if (uri == null) return;

      String? content;
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        if (_lastFetchedSubtitleUrl == url &&
            _lastFetchedSubtitleContent != null) {
          content = _lastFetchedSubtitleContent;
        } else {
          content = await fetchSubtitleContent(
            url,
            headers: selectedVideo.value?.headers,
          );
          if (content != null) {
            _lastFetchedSubtitleUrl = url;
            _lastFetchedSubtitleContent = content;
          }
        }
        if (content == null) return;
      } else {
        print('[SUBS] Attempting to load local subtitle from path: $url');
        final file =
            File(url.replaceFirst('file://', '').replaceAll('%20', ' '));
        print('[SUBS] file exists? ${await file.exists()}');
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          content = normalizeSubtitleContent(decodeSubtitleBytes(bytes));
        } else {
          return;
        }
      }

      final cues = await SubParser.parseSubtitles(content);
      parsedSubtitleCues.assignAll(cues);
    } catch (e) {
      Logger.e('Failed to load subtitle cues: $e');
    }
  }

  Future<void> onLibassPreferenceChanged(bool enabled) async {
    if (_activeUseLibass == enabled) return;
    await reloadActivePlayer();
  }

  Future<void> switchPlayerEngine(bool useMediaKit) async {
    PlayerKeys.useMediaKit.set<bool>(useMediaKit);
    await reloadActivePlayer();
  }

  Future<void> reloadActivePlayer({SubtitleTrack? subtitleOverride}) async {
    if (_isReloadingPlayer.value) return;
    _isReloadingPlayer.value = true;
    _isPlayerInitialized.value = false;
    playerReloadVersion.value++;
    refresh();

    await Future.delayed(const Duration(milliseconds: 50));

    final preservedPosition = currentPosition.value;
    final preservedSubtitle = subtitleOverride ?? selectedSubsTrack.value;
    final preservedSubDelay = subtitleDelay.value;
    final resumePlayback = isPlaying.value;

    try {
      for (final subscription in _playerSubscriptions) {
        await subscription.cancel();
      }
      _playerSubscriptions.clear();
      await _basePlayer.dispose();
      await _initializePlayer(
        startPositionOverride: preservedPosition,
        resumePlaybackOverride: resumePlayback,
        subtitleToRestore: preservedSubtitle,
      );
      if (preservedSubDelay != Duration.zero) {
        await _basePlayer.setSubtitleDelay(preservedSubDelay);
      }
      await _waitForPlayerToBeReady(_basePlayer, preservedPosition);
    } catch (e) {
      Logger.e('Error reloading active player: $e');
    } finally {
      _isReloadingPlayer.value = false;
      currentPosition.value = _basePlayer.state.position;
      episodeDuration.value = _basePlayer.state.duration;
      bufferred.value = _basePlayer.state.buffer;
      isPlaying.value = _basePlayer.state.isPlaying || resumePlayback;
      isBuffering.value = _basePlayer.state.isBuffering;

      playerReloadVersion.value++;
      refresh();
    }
  }

  Future<void> _waitForPlayerToBeReady(
      BasePlayer player, Duration targetPosition) async {
    final completer = Completer<void>();
    StreamSubscription? durationSub;
    StreamSubscription? positionSub;
    Timer? timeoutTimer;

    void cleanup() {
      durationSub?.cancel();
      positionSub?.cancel();
      timeoutTimer?.cancel();
    }

    bool durationReady = false;
    bool positionReady = false;

    void checkReady() {
      if (durationReady && positionReady) {
        if (!completer.isCompleted) {
          cleanup();
          completer.complete();
        }
      }
    }

    timeoutTimer = Timer(const Duration(seconds: 8), () {
      if (!completer.isCompleted) {
        cleanup();
        completer.complete();
      }
    });

    durationSub = player.durationStream.listen((dur) {
      if (dur > Duration.zero) {
        durationReady = true;
        checkReady();
      }
    });

    if (targetPosition == Duration.zero) {
      positionReady = true;
    } else {
      positionSub = player.positionStream.listen((pos) {
        if (pos.inMilliseconds >= targetPosition.inMilliseconds - 2000) {
          positionReady = true;
          checkReady();
        }
      });
    }

    if (player.state.duration > Duration.zero) {
      durationReady = true;
    }
    if (targetPosition == Duration.zero ||
        player.state.position.inMilliseconds >=
            targetPosition.inMilliseconds - 2000) {
      positionReady = true;
    }
    checkReady();

    await completer.future;
  }

  Future<void> _applySubtitleTrack(
    SubtitleTrack track, {
    bool allowReload = true,
  }) async {
    if (allowReload && _shouldReloadForSubtitle(track)) {
      await reloadActivePlayer(subtitleOverride: track);
      return;
    }

    await _basePlayer.setSubtitleTrack(track);
  }

  bool _shouldReloadForSubtitle(SubtitleTrack track) {
    if (isNativePlayer || track.id == 'no') return false;
    return _isAssSubtitleTrack(track);
  }

  bool _isAssSubtitleTrack(SubtitleTrack track) {
    final candidates = [
      track.url ?? '',
      track.title ?? '',
      selectedExternalSub.value.file ?? '',
      selectedExternalSub.value.label ?? '',
    ];

    for (final candidate in candidates) {
      final normalized = candidate.toLowerCase();
      if (normalized.contains('.ass') || normalized.endsWith(' ass')) {
        return true;
      }
    }

    return false;
  }

  bool _isExternalSubtitleTrack(SubtitleTrack track) {
    final trackUrl = track.url?.isNotEmpty == true ? track.url! : track.id;
    if (trackUrl.isEmpty) return false;

    final isUrlMatch = externalSubs.value.any((sub) => sub.file == trackUrl);
    if (isUrlMatch) return true;

    final trackTitle = track.title?.trim().toLowerCase() ?? '';
    final isLabelMatch = externalSubs.value.any((sub) {
      final label = sub.label?.trim().toLowerCase() ?? '';
      return label.contains(trackTitle) || trackTitle.contains(label);
    });

    return isLabelMatch;
  }

  void navigator(bool forward) {
    if (forward) {
      if (nextTorrentFile != null) {
        switchTorrentFile(nextTorrentFile!);
        onUserInteraction();
        return;
      }
      if (playerSettings.autoSkipFiller) {
        final targetEpisode = _getNextNonFillerEpisode();
        if (targetEpisode != null) {
          changeEpisode(targetEpisode);
        } else if (hasNextEpisode) {
          changeEpisode(nextEpisode!);
        }
      } else if (hasNextEpisode) {
        changeEpisode(nextEpisode!);
      }
    } else if (previousTorrentFile != null) {
      switchTorrentFile(previousTorrentFile!);
    } else if (hasPreviousEpisode) {
      changeEpisode(previousEpisode!);
    }
    onUserInteraction();
  }

  Episode? _getNextNonFillerEpisode() {
    final currentIndex = currentEpisodeIndex;
    int skippedCount = 0;

    for (int i = currentIndex + 1; i < episodeList.length; i++) {
      final episode = episodeList[i];
      if (episode.filler != true) {
        if (skippedCount > 0) {
          snackBar(
              Get.context!.l10n.skippedFillerEpisodesCount(skippedCount));
        }
        return episode;
      }
      skippedCount++;
    }

    return nextEpisode;
  }

  void updateNavigatorState() {
    canGoForward.value = hasNextEpisode;
    canGoBackward.value = hasPreviousEpisode;
  }

  void changeEpisode(Episode episode) {
    _trackLocally();
    if (!isOffline.value) {
      _trackOnline(_shouldMarkAsCompleted);
    }
    _basePlayer.pause();
    unawaited(_basePlayer.stop());
    _pausedByPane = false;
    closePanes();
    resetListeners();
    fetchEpisode(episode);
    _updateMediaSessionMetadata();
    onUserInteraction();
  }

  void resetListeners() {
    currentPosition.value = Duration.zero;
    episodeDuration.value = Duration.zero;
    bufferred.value = Duration.zero;
    subtitleDelay.value = Duration.zero;
    _externalSubRequestId++;
    _pendingExternalSubFetchUrl = null;
    _lastFetchedSubtitleUrl = null;
    _lastFetchedSubtitleContent = null;
    _lastSubtitleErrorToastUrl = null;
    parsedSubtitleCues.clear();
    if (_isPlayerInitialized.value) {
      unawaited(_basePlayer.setSubtitleDelay(Duration.zero));
    }
  }

  void closePanes() {
    isEpisodePaneOpened.value = false;
    isChaptersPaneOpened.value = false;
    isSourcePaneOpened.value = false;
    isTracksPaneOpened.value = false;
    isAudioPaneOpened.value = false;
    isSyncSubsPaneOpened.value = false;
    isSpeedPaneOpened.value = false;
    isWatchTogetherPaneOpened.value = false;
    isSettingsPaneOpened.value = false;
    isCastPaneOpened.value = false;
  }

  void openColorProfileBottomSheet(BuildContext context) {
    if (_basePlayer is MediaKitPlayer) {
      showSheetWithPause(() async {
        await ColorProfileBottomSheet.showColorProfileSheet(
            context, this, (_basePlayer as MediaKitPlayer).nativePlayer);
      });
    } else {
      snackBar(context.l10n.colorProfilesOnlyAvailableWithMediakit);
    }
  }

  void markClipIn() {
    final posSec = currentPosition.value.inMilliseconds / 1000.0;
    clipStartSec.value = posSec;
    if (clipEndSec.value != null && clipEndSec.value! <= posSec) {
      clipEndSec.value = null;
    }
    ExternalToolsService.showActionToast(
      title: 'Clip IN Set',
      message: ExternalToolsService.formatTimestamp(posSec),
      icon: Icons.first_page_rounded,
      duration: const Duration(seconds: 2),
    );
  }

  void markClipOut() {
    final posSec = currentPosition.value.inMilliseconds / 1000.0;
    final start = clipStartSec.value;
    if (start != null && posSec <= start) {
      ExternalToolsService.showActionToast(
        title: 'Clip OUT Invalid',
        message: 'OUT must be after IN (${ExternalToolsService.formatTimestamp(start)}).',
        icon: Icons.warning_amber_rounded,
        iconColor: Colors.amberAccent,
        duration: const Duration(seconds: 3),
      );
      return;
    }
    clipEndSec.value = posSec;
    final msg = start != null
        ? '${ExternalToolsService.formatTimestamp(start)} → '
            '${ExternalToolsService.formatTimestamp(posSec)} '
            '(${(posSec - start).toStringAsFixed(0)}s)'
        : ExternalToolsService.formatTimestamp(posSec);
    ExternalToolsService.showActionToast(
      title: 'Clip OUT Set',
      message: msg,
      icon: Icons.last_page_rounded,
      duration: const Duration(seconds: 3),
    );
  }

  void clearClipRange() {
    clipStartSec.value = null;
    clipEndSec.value = null;
  }

  ClipSubtitleSource resolveActiveClipSubtitle() {
    final extFile = selectedExternalSub.value.file?.trim() ?? '';
    if (extFile.isNotEmpty) {
      return ClipSubtitleSource(
        externalPathOrUrl: extFile,
        label: selectedExternalSub.value.label ?? 'External Subtitle',
      );
    }
    final emb = selectedSubsTrack.value;
    if (emb != null && emb.id != 'no' && emb.id != 'auto') {
      final parsedIdx = int.tryParse(emb.id);
      return ClipSubtitleSource(
        embeddedIndex: parsedIdx != null && parsedIdx > 0 ? parsedIdx - 1 : 0,
        label: emb.title ?? emb.language ?? 'Subtitle ${emb.id}',
      );
    }
    return const ClipSubtitleSource(label: 'None');
  }

  Future<void> openClipDialog(BuildContext context) async {
    await ClipPopup.show(context, this);
  }

  Future<void> downloadCurrentEpisodeWithYtDlp({
    BuildContext? context,
    bool? embedEnglishSubs,
  }) async {
    final url = isOffline.value
        ? (offlineVideoPath ?? selectedVideo.value?.url ?? '')
        : (selectedVideo.value?.url ?? '');
    if (url.trim().isEmpty) {
      ExternalToolsService.showActionToast(
        title: 'Download Failed',
        message: 'No active stream URL found.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      return;
    }
    final title = anilistData.title.isNotEmpty
        ? anilistData.title
        : (itemName ?? folderName ?? 'Anime');
    final allSubs = <track_model.Track>[
      ...?selectedVideo.value?.subtitles,
      ...externalSubs.value,
    ];
    final seen = <String>{};
    final uniqueSubs = <track_model.Track>[];
    for (final s in allSubs) {
      final f = (s.file ?? '').trim();
      if (f.isNotEmpty && seen.add(f)) {
        uniqueSubs.add(s);
      }
    }
    final activeSub = (selectedExternalSub.value.file ?? '').trim().isNotEmpty
        ? selectedExternalSub.value
        : null;

    final isHardStream = selectedVideo.value != null &&
        YtDlpDownloaderService.isHardSubStream(selectedVideo.value!);

    final poster = anilistData.largePoster != '?' &&
            anilistData.largePoster.isNotEmpty
        ? anilistData.largePoster
        : anilistData.poster;

    if (context != null && context.mounted) {
      await YtDlpDownloadDialog.show(
        context,
        animeTitle: title,
        episodeNumber: currentEpisode.value.number,
        streamUrl: url,
        headers: selectedVideo.value?.headers,
        subtitles: uniqueSubs,
        initialSubtitle: activeSub,
        isHardSubStream: isHardStream,
        posterUrl: poster,
        mediaId: anilistData.id,
        idMal: anilistData.idMal,
        serviceType: anilistData.serviceType.name,
      );
      return;
    }

    await YtDlpDownloaderService.to.downloadEpisode(
      animeTitle: title,
      episodeNumber: currentEpisode.value.number,
      streamUrl: url,
      headers: selectedVideo.value?.headers,
      embedEnglishSubs: embedEnglishSubs,
      alreadyHardSubbed: isHardStream,
      externalSubtitles: uniqueSubs,
      preferredSubtitle: activeSub,
      posterUrl: poster,
      mediaId: anilistData.id,
      idMal: anilistData.idMal,
      serviceType: anilistData.serviceType.name,
    );
  }

  void toggleVideoFit() {
    videoFit.value =
        BoxFit.values[(videoFit.value.index + 1) % BoxFit.values.length];
    _basePlayer.toggleVideoFit(videoFit.value);
    _showVideoFitToast(videoFit.value);
  }

  void applyConfiguredResizeMode({bool showToast = false}) {
    final configuredFit = BoxFit.values.firstWhere(
      (e) => e.name == settings.resizeMode,
      orElse: () => BoxFit.contain,
    );
    if (videoFit.value == configuredFit) return;

    videoFit.value = configuredFit;
    _basePlayer.toggleVideoFit(videoFit.value);
    if (showToast) {
      _showVideoFitToast(videoFit.value);
    }
  }

  void resetVideoFit() {
    if (videoFit.value != BoxFit.contain) {
      videoFit.value = BoxFit.contain;
      _basePlayer.toggleVideoFit(videoFit.value);
    }
    _showVideoFitToast(videoFit.value);
  }

  Future<void> enterPip() async {
    if (_basePlayer is NativePlayer && Platform.isIOS) {
      final native = _basePlayer as NativePlayer;
      isPipMode.value = true;
      final entered = await native.enterPictureInPicture();
      if (!entered) {
        isPipMode.value = false;
      }
      return;
    }
    isPipMode.value = true;
    await Future.delayed(const Duration(milliseconds: 100));
    await PipController.enter();
  }

  Future<void> showAirPlayPicker() async {
    if (_basePlayer is NativePlayer) {
      await (_basePlayer as NativePlayer).showAirPlayPicker();
    }
  }

  Future<void> launchExternalPlayer() async {
    final url = selectedVideo.value?.url;
    if (url == null || url.isEmpty) {
      AnymeXToast.show(
        message: Get.context!.l10n.noStreamUrlAvailable,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    pause();

    final headers = selectedVideo.value?.headers;
    AnymeXToast.show(
      message: Get.context!.l10n.openingInExternalPlayer,
      duration: const Duration(seconds: 2),
    );

    final success = await ExternalPlayer.launch(url, headers: headers);
    if (!success) {
      AnymeXToast.show(
        message: Get.context!.l10n.failedToLaunchExternalPlayer,
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _showVideoFitToast(BoxFit fit) {
    AnymeXToast.show(
        message: fit.name.capitalizeFirst ?? '',
        duration: const Duration(milliseconds: 700));
  }

  Future<void> _trackLocally({bool syncToCloud = true}) async {
    if (isOffline.value) {
      DynamicKeys.offlineVideoProgress
          .set(offlineVideoPath, currentPosition.value.inMilliseconds);
      return;
    }

    try {
      final episode = currentEpisode.value;
      final currentTimestamp = currentPosition.value.inMilliseconds > 0
          ? currentPosition.value.inMilliseconds
          : (episode.timeStampInMilliseconds ?? 0);
      final totalDuration = episodeDuration.value.inMilliseconds > 0
          ? episodeDuration.value.inMilliseconds
          : (episode.durationInMilliseconds ?? 0);

      if (totalDuration < 1000) return;

      Uint8List? screenshot;
      String? thumbnailPath;

      if (settings.enableScreenshot) {
        screenshot = await _basePlayer.screenshot(
          includeSubtitles: true,
          format: 'image/png',
        );

        if (screenshot != null) {
          try {
            final appSupportDir = await getApplicationSupportDirectory();
            final snapshotsDir = Directory('${appSupportDir.path}/snapshots');
            if (!await snapshotsDir.exists()) {
              await snapshotsDir.create(recursive: true);
            }
            final cleanTitle = anilistData.title
                .replaceAll(RegExp(r'[^\w\s\-]'), '')
                .replaceAll(RegExp(r'\s+'), '_');
            final cleanEpNumber = episode.number
                .replaceAll(RegExp(r'[^\w\s\-]'), '')
                .replaceAll(RegExp(r'\s+'), '_');
            final file =
                File('${snapshotsDir.path}/${cleanTitle}_$cleanEpNumber.png');
            await file.writeAsBytes(screenshot);
            thumbnailPath = file.path;
          } catch (_) {
            thumbnailPath = base64Encode(screenshot);
          }
        }
      }

      final episodeToSave = Episode(
        number: episode.number,
        title: episode.title,
        link: episode.link,
        timeStampInMilliseconds: currentTimestamp.clamp(0, totalDuration),
        thumbnail: thumbnailPath ?? episode.thumbnail,
        currentTrack: selectedVideo.value,
        videoTracks: episodeTracks,
        durationInMilliseconds: totalDuration,
        lastWatchedTime: DateTime.now().millisecondsSinceEpoch,
        source: episode.source,
        desc: episode.desc,
        sortKeys: episode.sortKeys,
        sortVals: episode.sortVals,
      );

      await offlineStorage.addOrUpdateAnime(
        anilistData,
        episodeList,
        episodeToSave,
      );

      offlineStorage.addOrUpdateWatchedEpisode(
        anilistData.id,
        episodeToSave,
        syncToCloud: syncToCloud,
      );
      Logger.i(
        'Saved episode ${episodeToSave.number} | '
        'timestamp=${episodeToSave.timeStampInMilliseconds} | '
        'thumbnailLength=${episodeToSave.thumbnail?.length}',
      );
    } catch (e, st) {
      Logger.e('Failed to track locally $e', stackTrace: st);
    }
  }

  Future<void> _trackOnline(bool hasCrossedLimit) async {
    if (!shouldTrack) return;
    if (isOffline.value) {
      Logger.i('Offline mode: skipping online tracking');
      return;
    }

    final isExtension = anilistData.serviceType == ServicesType.extensions;
    if (isExtension) {
      try {
        if (!Get.isRegistered<TrackBindingController>()) return;
        final trackCtrl = Get.find<TrackBindingController>();
        final mediaId = anilistData.id;
        if (!trackCtrl.hasAnyBinding(mediaId)) return;

        final currEpisodeNum = currentEpisode.value.number.toInt();
        final newProgress =
            hasCrossedLimit ? currEpisodeNum : currEpisodeNum - 1;
        if (newProgress <= 0) return;

        final detectedSeason = extractSeason(currentEpisode.value);
        final isCompleted = isAutoSwitchToCompleteEnabled() &&
            hasReachedFinalMediaProgress(
              progress: newProgress,
              totalCountRaw: anilistData.totalEpisodes,
              mediaStatus: anilistData.status,
              hasNextItem: hasNextEpisode,
              canMarkComplete: hasCrossedLimit,
            );
        await trackCtrl.pushProgress(mediaId, newProgress,
            isAnime: true,
            status: isCompleted ? 'COMPLETED' : null,
            season: detectedSeason,
            canMarkComplete: hasCrossedLimit,
            hasNextItem: hasNextEpisode,
            mediaStatus: anilistData.status);
        Logger.i(
            'Extension tracking completed for episode $currEpisodeNum (season $detectedSeason), progress: $newProgress');
      } catch (e) {
        Logger.i('Failed to track extension media: $e');
      }
      return;
    }

    if (!hasCrossedLimit &&
        currentEpisode.value.number.toString() ==
            anilistData
                .serviceType.onlineService.currentMedia.value.episodeCount) {
      return;
    }

    try {
      final service = anilistData.serviceType.onlineService;
      final currEpisodeNum = currentEpisode.value.number.toInt();

      final int newProgress =
          hasCrossedLimit ? currEpisodeNum : currEpisodeNum - 1;

      final int previousProgress =
          int.tryParse(service.currentMedia.value.episodeCount ?? '0') ?? 0;

      if (newProgress < previousProgress ||
          (!hasCrossedLimit && newProgress <= previousProgress)) {
        return;
      }

      final detectedSeason = extractSeason(currentEpisode.value);
      final currentListStatus =
          (service.currentMedia.value.watchingStatus ?? anilistData.status)
              .toUpperCase();
      final isSimklMultiSeason =
          anilistData.serviceType == ServicesType.simkl &&
              detectedSeason != null &&
              detectedSeason > 1;
      final newStatus = resolveTrackedListStatus(
        currentListStatus: currentListStatus,
        progress: newProgress,
        totalCountRaw: anilistData.totalEpisodes,
        fallbackTotalCountRaw: service.currentMedia.value.totalEpisodes,
        mediaStatus: anilistData.status,
        hasNextItem: hasNextEpisode,
        canMarkComplete: hasCrossedLimit,
        ignoreTotalCountComparison: isSimklMultiSeason,
      );
      await service.updateListEntry(UpdateListEntryParams(
          listId: anilistData.id,
          progress: newProgress,
          isAnime: true,
          season: detectedSeason,
          status: newStatus,
          syncIds: [anilistData.idMal]));

      service.setCurrentMedia(anilistData.id.toString());
      if (Get.isRegistered<TrackBindingController>()) {
        await Get.find<TrackBindingController>().pushExtraBindings(
          anilistData,
          newProgress,
          isAnime: true,
          status: newStatus == 'COMPLETED' ? 'COMPLETED' : null,
          season: detectedSeason,
          canMarkComplete: hasCrossedLimit,
          hasNextItem: hasNextEpisode,
          mediaStatus: anilistData.status,
        );
      }
      Logger.i(
          'Online tracking completed for episode ${currentEpisode.value.number}, progress updated to: $newProgress');
    } catch (e) {
      Logger.i('Failed to track online: $e');
    }
  }

  void _captureInitialTrackingSnapshot() {
    _wasAlreadyCompletedAndRated =
        RateAndCompleteDialog.isAlreadyCompletedAndRated(
      anilistData,
      isAnime: true,
    );
  }

  void _maybePromptCompletionRating() {
    if (isPreview) return;
    RateAndCompleteDialog.maybeScheduleAfterExit(
      media: anilistData,
      progress: currentEpisode.value.number.toInt(),
      isAnime: true,
      hasNextItem: hasNextEpisode,
      alreadyCompletedAndRated: _wasAlreadyCompletedAndRated,
      season: extractSeason(currentEpisode.value),
      routeCompleted: _routeCompleted,
    );
  }

  void _syncCloudProgressOnExit() async {
    final syncCtrl = Get.isRegistered<GistSyncController>()
        ? Get.find<GistSyncController>()
        : null;
    if (syncCtrl == null) {
      return;
    }

    final shouldRemove = syncCtrl.autoDeleteCompletedOnExit.value &&
        _shouldMarkAsCompleted &&
        !hasNextEpisode;

    syncCtrl.syncEpisodeProgressOnExit(
      mediaId: anilistData.id,
      malId: anilistData.idMal,
      episode: currentEpisode.value,
      isCompleted: shouldRemove,
    );

    final cloudSync = Get.isRegistered<CloudSyncController>()
        ? Get.find<CloudSyncController>()
        : null;
    if (cloudSync != null &&
        cloudSync.isConnected.value &&
        cloudSync.autoSyncOnExit.value) {
      cloudSync.scheduleAutoSync();
    }
  }
}

class SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  SubtitleCue({required this.start, required this.end, required this.text});
}
