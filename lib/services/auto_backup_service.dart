import 'dart:async';
import 'dart:io';

import 'package:anymex/controllers/services/backup_restore/backup_restore_service.dart';
import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

const String kAutoBackupEnabledKey = 'auto_backup_enabled';
const String kAutoBackupIntervalHoursKey = 'auto_backup_interval_hours';
const String kAutoBackupLastRunKey = 'auto_backup_last_run';
const String kAutoBackupMaxKeepKey = 'auto_backup_max_keep';

class AutoBackupService with WidgetsBindingObserver {
  AutoBackupService._();
  static final AutoBackupService instance = AutoBackupService._();

  Timer? _timer;
  bool _running = false;
  bool _observerAttached = false;

  static bool get enabled =>
      KvHelper.get<bool>(kAutoBackupEnabledKey, defaultVal: false);

  static void setEnabled(bool value) {
    KvHelper.set(kAutoBackupEnabledKey, value);
    if (value) {
      instance.start();
    } else {
      instance.stop();
    }
  }

  static int get intervalHours =>
      KvHelper.get<int>(kAutoBackupIntervalHoursKey, defaultVal: 24);

  static void setIntervalHours(int hours) {
    KvHelper.set(kAutoBackupIntervalHoursKey, hours);
    if (enabled) instance.start();
  }

  static int get maxKeep =>
      KvHelper.get<int>(kAutoBackupMaxKeepKey, defaultVal: 5);

  static void setMaxKeep(int count) =>
      KvHelper.set(kAutoBackupMaxKeepKey, count);

  static int get lastRunMs =>
      KvHelper.get<int>(kAutoBackupLastRunKey, defaultVal: 0);

  static DateTime? get lastRunTime => lastRunMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(lastRunMs)
      : null;

  void init() {
    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }
    if (!enabled) return;
    start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && enabled) {
      unawaited(runIfDue());
    }
  }

  void start() {
    _timer?.cancel();
    // Check immediately on startup/enable, then every 30 minutes while app is open.
    unawaited(runIfDue());
    _timer = Timer.periodic(const Duration(minutes: 30), (_) {
      unawaited(runIfDue());
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<bool> runIfDue() async {
    if (!enabled || _running) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final intervalMs = intervalHours * 60 * 60 * 1000;
    if (lastRunMs > 0 && (now - lastRunMs) < intervalMs) {
      return false;
    }
    return runNow();
  }

  Future<bool> runNow() async {
    if (_running) return false;
    _running = true;
    try {
      final controller = Get.isRegistered<BackupRestoreService>()
          ? Get.find<BackupRestoreService>()
          : BackupRestoreService();

      final autoDir = await _getAutoBackupDir();
      final exportedPath = await controller.exportBackupToExternal(
        requestPath: false,
        options: BackupOptions(),
        targetDir: autoDir,
      );
      if (exportedPath == null || exportedPath.isEmpty) return false;

      await _pruneOldBackups(autoDir, maxKeep);
      KvHelper.set(
          kAutoBackupLastRunKey, DateTime.now().millisecondsSinceEpoch);
      Logger.i('Auto backup completed: $exportedPath');
      return true;
    } catch (e) {
      Logger.e('Auto backup failed: $e');
      return false;
    } finally {
      _running = false;
    }
  }

  Future<Directory> _getAutoBackupDir() async {
    if (Platform.isAndroid) {
      final publicDir = Directory(
          p.join('/storage/emulated/0/Download', 'AnymeX', 'auto_backups'));
      try {
        if (!await publicDir.exists()) {
          await publicDir.create(recursive: true);
        }
        // Verify write access (Android 11+ scoped storage may deny /Download).
        final probe = File(p.join(publicDir.path, '.probe'));
        await probe.writeAsString('');
        await probe.delete();
        return publicDir;
      } catch (_) {}
    }

    final baseDir = await getAppDocumentsDirectory();
    final autoDir = Directory(p.join(baseDir.path, 'AnymeX', 'auto_backups'));
    if (!await autoDir.exists()) {
      await autoDir.create(recursive: true);
    }
    return autoDir;
  }

  Future<void> _pruneOldBackups(Directory dir, int keep) async {
    if (keep <= 0) return;
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.anymex'))
        .cast<File>()
        .toList();
    if (files.length <= keep) return;
    final entries = await Future.wait(
      files.map((file) async => (
            file: file,
            modified: (await file.stat()).modified,
          )),
    );
    entries.sort((a, b) => b.modified.compareTo(a.modified));
    for (final old in entries.skip(keep)) {
      try {
        await old.file.delete();
      } catch (_) {}
    }
  }
}
