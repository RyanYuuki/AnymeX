import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:anymex/utils/background_service_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Behavioral tests for the download service lifecycle fix (#636):
/// the foreground service must stop itself (and its notification with it)
/// once downloads drain, must not stop while work is pending, and must
/// abort a shutdown when new work lands mid-stop.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_foreground_task/methods');
  final calls = <String>[];
  final uiMessages = <String>[];
  var sendPortCount = 0;

  late BackgroundDownloadTaskHandler handler;
  late ReceivePort uiPort;
  late SendPort bgPort;
  late Directory workDir;
  final servers = <HttpServer>[];

  setUp(() async {
    calls.clear();
    uiMessages.clear();
    sendPortCount = 0;

    BackgroundDownloadTaskHandler.idleStopGrace =
        const Duration(milliseconds: 200);
    BackgroundDownloadTaskHandler.stopConfirmGrace =
        const Duration(milliseconds: 1500);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });

    workDir = await Directory.systemTemp.createTemp('dl_service_test');
    handler = BackgroundDownloadTaskHandler();
    uiPort = ReceivePort();
    uiPort.listen((message) {
      if (message is SendPort) {
        sendPortCount++;
      } else if (message is String) {
        uiMessages.add(message);
      }
    });
    await handler.onStart(DateTime.now(), uiPort.sendPort);
    bgPort = IsolateNameServer.lookupPortByName('anymex_bg_port')!;
  });

  tearDown(() async {
    await handler.onDestroy(DateTime.now(), null);
    uiPort.close();
    for (final s in servers) {
      await s.close(force: true);
    }
    servers.clear();
    await workDir.delete(recursive: true).catchError((_) {});
  });

  Future<HttpServer> startServer({required bool respond}) async {
    final server =
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servers.add(server);
    server.listen((request) async {
      if (!respond) return; // accept and hang
      request.response.statusCode = 200;
      request.response.add([1, 2, 3, 4]);
      await request.response.close();
    });
    return server;
  }

  Map<String, dynamic> mangaTask(String taskId, List<String> pageUrls) => {
        'type': 'ADD_MANGA',
        'taskId': taskId,
        'pages': [
          for (var i = 0; i < pageUrls.length; i++)
            {'url': pageUrls[i]}
        ],
        'chapterDirPath': workDir.path,
        'mediaTitle': 'Test Media',
        'chapterName': 'Chapter 1',
      };

  Future<void> pumpUntil(Future<bool> Function() condition,
      {Duration timeout = const Duration(seconds: 8)}) async {
    final deadline = DateTime.now().add(timeout);
    while (!await condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('condition not met within $timeout');
      }
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  List<Map<String, dynamic>> decoded() =>
      uiMessages.map((m) => jsonDecode(m) as Map<String, dynamic>).toList();

  test('service stops itself after downloads drain', () async {
    final server = await startServer(respond: true);

    bgPort.send(jsonEncode(mangaTask('t1', [
      'http://127.0.0.1:${server.port}/p1.jpg',
      'http://127.0.0.1:${server.port}/p2.jpg',
    ])));

    // Task reaches a terminal state through the real queue/execute path.
    await pumpUntil(() async => decoded().any((m) =>
        m['type'] == 'MANGA_TASK_UPDATE' &&
        (m['status'] == 'completed' || m['status'] == 'failed')));
    expect(decoded().any((m) => m['status'] == 'completed'), isTrue,
        reason: 'download of served pages should complete');

    // The service announces the shutdown, then stops: notification goes away.
    await pumpUntil(() async => calls.contains('stopService'));
    final types = decoded().map((m) => m['type']).toList();
    expect(types, contains('SERVICE_STOPPING'),
        reason: 'shutdown is announced before the service stops');
    expect(
        calls.where((c) => c == 'stopService').length, 1,
        reason: 'exactly one stop');
  });

  test('new work during the stop window aborts the shutdown', () async {
    final okServer = await startServer(respond: true);
    final hangServer = await startServer(respond: false);

    bgPort.send(jsonEncode(mangaTask('t1', [
      'http://127.0.0.1:${okServer.port}/p1.jpg',
    ])));
    await pumpUntil(() async => decoded().any((m) => m['type'] == 'SERVICE_STOPPING'));

    // A new download lands while the handler is in its stop-confirm phase.
    bgPort.send(jsonEncode(mangaTask('t2', [
      'http://127.0.0.1:${hangServer.port}/slow.jpg',
    ])));

    // Wait well past the confirm window: the shutdown must have been aborted.
    await Future.delayed(BackgroundDownloadTaskHandler.stopConfirmGrace +
        const Duration(milliseconds: 800));
    expect(calls.contains('stopService'), isFalse,
        reason: 'pending work must abort the shutdown');
    expect(sendPortCount, greaterThanOrEqualTo(2),
        reason: 'handler hands its port back to the UI after an aborted stop');
  });

  test('service with no work at all still stops (self-healing)', () async {
    // Simulates the service being (re)started without any queued downloads.
    await handler.onRepeatEvent(DateTime.now(), null);
    await pumpUntil(() async => calls.contains('stopService'));
  });

  test('pausing/cancelling mid-download clears the service; resume is not swallowed',
      () async {
    final hangServer = await startServer(respond: false);
    final okServer = await startServer(respond: true);

    // Start a download that stays in flight, then cancel it (#621: pause/fail
    // must make the notification go away, not stick forever).
    bgPort.send(jsonEncode(mangaTask('t1', [
      'http://127.0.0.1:${hangServer.port}/slow.jpg',
    ])));
    await pumpUntil(() async => decoded().any((m) => m['type'] == 'MANGA_TASK_UPDATE' && m['status'] == 'downloading'));

    bgPort.send(jsonEncode({'type': 'CANCEL_TASK', 'taskId': 't1'}));
    await pumpUntil(() async => decoded().any((m) => m['type'] == 'TASK_CANCELLED'));

    // The cancelled download drains the queue, so the service must stop.
    await pumpUntil(() async => calls.contains('stopService'));

    // Re-enqueueing the same taskId after the cancel must actually run
    // (stale cancellation flags must not swallow a resumed download).
    bgPort.send(jsonEncode(mangaTask('t1', [
      'http://127.0.0.1:${okServer.port}/p1.jpg',
    ])));
    await pumpUntil(() async => decoded().any((m) =>
        m['type'] == 'MANGA_TASK_UPDATE' &&
        m['taskId'] == 't1' &&
        m['status'] == 'completed'));
  });
}
