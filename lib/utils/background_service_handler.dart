import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:anymex/utils/media_downloader.dart';
import 'package:anymex/utils/download_isolate_pool.dart' as dl;
import 'package:anymex/database/isar_models/track.dart' as hive;
import 'package:path/path.dart' as p;

@pragma('vm:entry-point')
void startBackgroundService() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.setTaskHandler(BackgroundDownloadTaskHandler());
}

class BackgroundDownloadTaskHandler extends TaskHandler {
  SendPort? _uiSendPort;
  ReceivePort? _bgReceivePort;

  final List<Map<String, dynamic>> _hlsQueue = [];
  final List<Map<String, dynamic>> _mangaQueue = [];

  bool _isProcessingHls = false;
  bool _isProcessingManga = false;
  bool _isUiReady = false;
  bool _pendingTap = false;

  Map<String, dynamic>? _activeHlsTask;
  Map<String, dynamic>? _activeMangaTask;
  double _hlsProgress = 0.0;
  double _mangaProgress = 0.0;

  final Set<String> _cancelledTasks = {};
  final Map<String, Map<String, dynamic>> _completedResults = {};

  Timer? _idleStopTimer;
  bool _isStopping = false;

  /// How long the service waits with empty queues before shutting down.
  @visibleForTesting
  static Duration idleStopGrace = const Duration(seconds: 30);

  /// Grace phase between announcing the shutdown and stopping the service,
  /// so in-flight enqueues can abort it.
  @visibleForTesting
  static Duration stopConfirmGrace = const Duration(seconds: 3);

  @override
  Future<void> onStart(DateTime timestamp, SendPort? sendPort) async {
    WidgetsFlutterBinding.ensureInitialized();
    _uiSendPort = sendPort;
    _bgReceivePort = ReceivePort();

    IsolateNameServer.removePortNameMapping('anymex_bg_port');
    IsolateNameServer.registerPortWithName(
        _bgReceivePort!.sendPort, 'anymex_bg_port');

    _bgReceivePort?.listen((message) {
      if (message is String) {
        _handleIncomingData(message);
      }
    });

    _uiSendPort?.send(_bgReceivePort?.sendPort);
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp, SendPort? sendPort) async {
    // Self-healing fallback: no matter how we got here, once everything has
    // been idle for the grace period the service shuts itself down.
    _refreshIdleState();
  }

  @override
  void onNotificationPressed() {
    if (_isUiReady) {
      _sendNotificationTapped();
    } else {
      _pendingTap = true;
    }
    FlutterForegroundTask.launchApp();
  }

  void _sendNotificationTapped() {
    _uiSendPort?.send(jsonEncode({'type': 'NOTIFICATION_TAPPED'}));
  }

  @override
  Future<void> onDestroy(DateTime timestamp, SendPort? sendPort) async {
    _idleStopTimer?.cancel();
    _bgReceivePort?.close();
    IsolateNameServer.removePortNameMapping('anymex_bg_port');
  }

  void _handleIncomingData(String data) {
    try {
      final payload = jsonDecode(data) as Map<String, dynamic>;
      final type = payload['type'];
      final taskId = payload['taskId'];

      if (type == 'ADD_HLS') {
        _onNewWork();
        _cancelledTasks.remove(taskId);
        _hlsQueue.add(payload);
        _processHlsQueue();
      } else if (type == 'ADD_MANGA') {
        _onNewWork();
        _cancelledTasks.remove(taskId);
        _mangaQueue.add(payload);
        _processMangaQueue();
      } else if (type == 'CANCEL_TASK') {
        _cancelledTasks.add(taskId);
        _hlsQueue.removeWhere((t) => t['taskId'] == taskId);
        _mangaQueue.removeWhere((t) => t['taskId'] == taskId);
        dl.DownloadIsolatePool.instance.cancelTask(taskId);
        _uiSendPort?.send(jsonEncode({
          'type': 'TASK_CANCELLED',
          'taskId': taskId,
        }));
      } else if (type == 'GET_STATUS') {
        _sendStatusUpdate();
      } else if (type == 'UI_READY') {
        _isUiReady = true;
        if (_pendingTap) {
          _sendNotificationTapped();
          _pendingTap = false;
        }
      } else if (type == 'UPDATE_NOTIFICATION') {
        final title = payload['title'] as String? ?? 'AnymeX Downloads';
        final text = payload['text'] as String? ?? 'Downloading...';
        FlutterForegroundTask.updateService(
          notificationTitle: title,
          notificationText: text,
        );
      }
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  Future<void> _executeHlsTask(Map<String, dynamic> task) async {
    final taskId = task['taskId'] as String;
    final m3u8Url = task['m3u8Url'] as String;
    final fileName = task['fileName'] as String;
    final subDirectory = task['subDirectory'] as String;
    final headersraw = task['headers'] as Map<String, dynamic>?;
    final parallelSegments = task['parallelSegments'] as int? ?? 3;
    final docsPath = task['docsPath'] as String?;
    final episodeNumber = task['episodeNumber'] as String?;
    final subtitlesRaw = task['subtitles'] as List<dynamic>?;
    final subtitles = subtitlesRaw
        ?.map((e) => hive.Track.fromJson(e as Map<String, dynamic>))
        .toList();

    final headers = headersraw?.map((k, v) => MapEntry(k, v.toString()));

    _uiSendPort?.send(jsonEncode({
      'type': 'TASK_UPDATE',
      'taskId': taskId,
      'status': 'downloading',
      'progress': 0.0,
    }));

    final fullDirPath = p.join(docsPath ?? '', subDirectory);

    final mDownloader = MediaDownloader(
      taskId: taskId,
      itemType: ItemType.anime,
      m3u8Url: m3u8Url,
      videoFileName: fileName,
      subDownloadDir: fullDirPath,
      headers: headers,
      concurrentDownloads: parallelSegments,
      episodeNumber: episodeNumber,
      subtitles: subtitles,
    );

    try {
      await mDownloader.download((prog) {
        _hlsProgress = prog.completed / prog.total;
        FlutterForegroundTask.updateService(
          notificationTitle: 'Downloading Anime',
          notificationText:
              '$fileName: ${(_hlsProgress * 100).toStringAsFixed(0)}%',
        );

        _uiSendPort?.send(jsonEncode({
          'type': 'TASK_UPDATE',
          'taskId': taskId,
          'status': 'downloading',
          'progress': _hlsProgress,
          if (prog.bytes != null) 'bytes': prog.bytes,
        }));
      });

      if (_cancelledTasks.contains(taskId)) return;

      final msg = {
        'type': 'TASK_UPDATE',
        'taskId': taskId,
        'status': 'completed',
        'progress': 1.0,
        'filePath': p.join(fullDirPath, fileName),
      };
      _completedResults[taskId] = msg;
      _uiSendPort?.send(jsonEncode(msg));
    } catch (e) {
      if (_cancelledTasks.contains(taskId)) return;
      _uiSendPort?.send(jsonEncode({
        'type': 'TASK_UPDATE',
        'taskId': taskId,
        'status': 'failed',
        'errorMessage': e.toString(),
      }));
    }
  }

  Future<void> _processMangaQueue() async {
    if (_isProcessingManga || _mangaQueue.isEmpty) return;
    _isProcessingManga = true;

    try {
      while (_mangaQueue.isNotEmpty) {
        final task = _mangaQueue.removeAt(0);
        final taskId = task['taskId'] as String;

        if (_cancelledTasks.contains(taskId)) {
          _cancelledTasks.remove(taskId);
          continue;
        }

        _activeMangaTask = task;
        await _executeMangaTask(task);
        _activeMangaTask = null;
      }
    } finally {
      _isProcessingManga = false;
      _refreshIdleState();
    }
  }

  Future<void> _processHlsQueue() async {
    if (_isProcessingHls || _hlsQueue.isEmpty) return;
    _isProcessingHls = true;

    try {
      while (_hlsQueue.isNotEmpty) {
        final task = _hlsQueue.removeAt(0);
        final taskId = task['taskId'] as String;

        if (_cancelledTasks.contains(taskId)) {
          _cancelledTasks.remove(taskId);
          continue;
        }

        _activeHlsTask = task;
        await _executeHlsTask(task);
        _activeHlsTask = null;
      }
    } finally {
      _isProcessingHls = false;
      _refreshIdleState();
    }
  }

  Future<void> _executeMangaTask(Map<String, dynamic> task) async {
    final taskId = task['taskId'] as String;
    final pagesRaw = task['pages'] as List<dynamic>;
    final chapterDirPath = task['chapterDirPath'] as String;
    final mediaTitle = task['mediaTitle'] as String;
    final chapterName = task['chapterName'] as String;

    _uiSendPort?.send(jsonEncode({
      'type': 'MANGA_TASK_UPDATE',
      'taskId': taskId,
      'status': 'downloading',
      'progress': 0.0,
    }));

    final pageUrls = pagesRaw.map((pageMap) {
      final idx = pagesRaw.indexWhere((p) => p == pageMap);
      final pMap = pageMap as Map<String, dynamic>;
      final url = pMap['url'] as String;
      final headersRaw = pMap['headers'] as Map<String, dynamic>?;
      final headers = headersRaw?.map((k, v) => MapEntry(k, v.toString()));

      final lower = url.toLowerCase().split('?').first;
      String ext = '.jpg';
      for (final e in ['.jpg', '.jpeg', '.png', '.webp', '.gif']) {
        if (lower.endsWith(e)) {
          ext = e;
          break;
        }
      }

      final fileName = 'page_${(idx + 1).toString().padLeft(3, '0')}$ext';
      return dl.PageUrl(
        url: url,
        headers: headers,
        fileName: p.join(chapterDirPath, fileName),
      );
    }).toList();

    final mDownloader = MediaDownloader(
      taskId: taskId,
      itemType: ItemType.manga,
      pageUrls: pageUrls,
      concurrentDownloads: 3,
    );

    try {
      await mDownloader.download((prog) {
        _mangaProgress = prog.completed / prog.total;
        FlutterForegroundTask.updateService(
          notificationTitle: 'Downloading Manga',
          notificationText:
              '$mediaTitle - $chapterName: ${(_mangaProgress * 100).toStringAsFixed(0)}%',
        );

        _uiSendPort?.send(jsonEncode({
          'type': 'MANGA_TASK_UPDATE',
          'taskId': taskId,
          'status': 'downloading',
          'progress': _mangaProgress,
          if (prog.bytes != null) 'bytes': prog.bytes,
        }));
      });

      if (_cancelledTasks.contains(taskId)) return;

      final msg = {
        'type': 'MANGA_TASK_UPDATE',
        'taskId': taskId,
        'status': 'completed',
        'progress': 1.0,
        'pageCount': pagesRaw.length,
      };
      _completedResults[taskId] = msg;
      _uiSendPort?.send(jsonEncode(msg));
    } catch (e) {
      if (_cancelledTasks.contains(taskId)) return;
      _uiSendPort?.send(jsonEncode({
        'type': 'MANGA_TASK_UPDATE',
        'taskId': taskId,
        'status': 'failed',
        'errorMessage': e.toString(),
      }));
    }
  }

  bool get _isIdle =>
      !_isProcessingHls &&
      !_isProcessingManga &&
      _hlsQueue.isEmpty &&
      _mangaQueue.isEmpty &&
      _activeHlsTask == null &&
      _activeMangaTask == null;

  void _onNewWork() {
    _idleStopTimer?.cancel();
    _idleStopTimer = null;
  }

  /// Called whenever the queues may have drained, and once per tick from
  /// [onRepeatEvent] as a fallback. When nothing is left to do, the service
  /// stops itself after a grace period so the persistent notification goes
  /// away and the app stops keeping the process alive in the background.
  /// Stopping from this side also covers the case where the UI isolate is
  /// already gone (user swiped the app away mid-batch).
  void _refreshIdleState() {
    if (_isStopping) return;
    if (!_isIdle) {
      _onNewWork();
      return;
    }
    if (_idleStopTimer?.isActive ?? false) return;
    FlutterForegroundTask.updateService(
      notificationTitle: 'AnymeX Downloads',
      notificationText: 'All downloads complete',
    );
    _idleStopTimer = Timer(idleStopGrace, _beginStopSequence);
  }

  Future<void> _beginStopSequence() async {
    if (!_isIdle) return;
    _isStopping = true;
    _uiSendPort?.send(jsonEncode({'type': 'SERVICE_STOPPING'}));
    FlutterForegroundTask.updateService(
      notificationTitle: 'AnymeX Downloads',
      notificationText: 'Stopping...',
    );
    // Give in-flight enqueues a chance to abort the shutdown.
    await Future.delayed(stopConfirmGrace);
    if (!_isIdle) {
      // New work arrived while we were stopping; keep the service alive and
      // hand the UI our port again since it dropped it on SERVICE_STOPPING.
      _isStopping = false;
      _uiSendPort?.send(_bgReceivePort?.sendPort);
      return;
    }
    await FlutterForegroundTask.stopService();
  }

  void _sendStatusUpdate() {
    for (final msg in _completedResults.values) {
      _uiSendPort?.send(jsonEncode(msg));
    }

    if (_activeHlsTask != null) {
      _uiSendPort?.send(jsonEncode({
        'type': 'TASK_UPDATE',
        'taskId': _activeHlsTask!['taskId'],
        'status': 'downloading',
        'progress': _hlsProgress,
      }));
    }
    for (var task in _hlsQueue) {
      _uiSendPort?.send(jsonEncode({
        'type': 'TASK_UPDATE',
        'taskId': task['taskId'],
        'status': 'downloading',
        'progress': 0.0,
      }));
    }

    if (_activeMangaTask != null) {
      _uiSendPort?.send(jsonEncode({
        'type': 'MANGA_TASK_UPDATE',
        'taskId': _activeMangaTask!['taskId'],
        'status': 'downloading',
        'progress': _mangaProgress,
      }));
    }
    for (var task in _mangaQueue) {
      _uiSendPort?.send(jsonEncode({
        'type': 'MANGA_TASK_UPDATE',
        'taskId': task['taskId'],
        'status': 'downloading',
        'progress': 0.0,
      }));
    }
  }
}
