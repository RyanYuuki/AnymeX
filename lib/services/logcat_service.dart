import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LogcatStatus {
  final bool hasReadLogs;
  final int pid;
  final int uid;
  final int sdk;
  final bool isDebuggable;

  const LogcatStatus({
    required this.hasReadLogs,
    required this.pid,
    required this.uid,
    required this.sdk,
    required this.isDebuggable,
  });

  factory LogcatStatus.fromMap(Map<dynamic, dynamic> map) => LogcatStatus(
        hasReadLogs: map['hasReadLogs'] == true,
        pid: (map['pid'] as num?)?.toInt() ?? 0,
        uid: (map['uid'] as num?)?.toInt() ?? 0,
        sdk: (map['sdk'] as num?)?.toInt() ?? 0,
        isDebuggable: map['isDebuggable'] == true,
      );

  String get scopeLabel => hasReadLogs ? 'System-wide logcat' : 'Own process only';
}

class LogcatEntry {
  final String date;
  final String time;
  final int pid;
  final int tid;
  final String level;
  final String tag;
  final String message;
  final String raw;

  const LogcatEntry({
    required this.date,
    required this.time,
    required this.pid,
    required this.tid,
    required this.level,
    required this.tag,
    required this.message,
    required this.raw,
  });

  static final _linePattern = RegExp(
      r'^(\d{2}-\d{2})\s+(\d{2}:\d{2}:\d{2}\.\d{3})\s+(\d+)\s+(\d+)\s+([VDIWEFAS])\s+([^:]+):\s?(.*)$');

  static LogcatEntry? tryParse(String raw) {
    final match = _linePattern.firstMatch(raw);
    if (match == null) return null;
    return LogcatEntry(
      date: match.group(1)!,
      time: match.group(2)!,
      pid: int.tryParse(match.group(3)!) ?? 0,
      tid: int.tryParse(match.group(4)!) ?? 0,
      level: match.group(5)!,
      tag: match.group(6)!.trim(),
      message: match.group(7) ?? '',
      raw: raw,
    );
  }
}

class LogcatResult {
  final List<LogcatEntry> entries;
  final String raw;
  final LogcatStatus status;
  final String scope;
  final int pid;
  final bool truncated;
  final String? error;
  final String? command;

  const LogcatResult({
    required this.entries,
    required this.raw,
    required this.status,
    required this.scope,
    required this.pid,
    required this.truncated,
    this.error,
    this.command,
  });

  bool get isSystemWide => scope == 'system';
}

class LogcatService {
  static const MethodChannel _channel = MethodChannel('com.ryan.anymex/logcat');

  static bool get isSupported => Platform.isAndroid;

  static Future<LogcatStatus> getStatus() async {
    if (!isSupported) {
      return const LogcatStatus(
        hasReadLogs: false,
        pid: 0,
        uid: 0,
        sdk: 0,
        isDebuggable: false,
      );
    }
    try {
      final result = await _channel.invokeMapMethod<dynamic, dynamic>('getStatus');
      if (result == null) return const LogcatStatus(hasReadLogs: false, pid: 0, uid: 0, sdk: 0, isDebuggable: false);
      return LogcatStatus.fromMap(result);
    } catch (_) {
      return const LogcatStatus(hasReadLogs: false, pid: 0, uid: 0, sdk: 0, isDebuggable: false);
    }
  }

  static Future<LogcatResult> read({
    int lines = 1500,
    String? minLevel,
    String? tag,
    int? pid,
    bool ownProcessOnly = false,
  }) async {
    final status = await getStatus();
    if (!isSupported) {
      return LogcatResult(
        entries: const [],
        raw: '',
        status: status,
        scope: 'unavailable',
        pid: 0,
        truncated: false,
        error: 'Logcat is only available on Android.',
      );
    }

    try {
      final args = <String, dynamic>{
        'lines': lines,
        'ownProcessOnly': ownProcessOnly,
        if (minLevel != null && minLevel.isNotEmpty) 'minLevel': minLevel,
        if (tag != null && tag.trim().isNotEmpty) 'tag': tag.trim(),
        if (pid != null && pid > 0) 'pid': pid,
      };
      final result = await _channel.invokeMapMethod<dynamic, dynamic>('readLogcat', args);
      if (result == null) {
        return LogcatResult(
          entries: const [],
          raw: '',
          status: status,
          scope: 'own_process',
          pid: status.pid,
          truncated: false,
          error: 'No response from native logcat collector.',
        );
      }

      final raw = (result['output'] as String?) ?? '';
      final entries = raw.length > 64 * 1024
          ? await compute(_parseLogcatEntries, raw)
          : _parseLogcatEntries(raw);

      return LogcatResult(
        entries: entries,
        raw: raw,
        status: status,
        scope: (result['scope'] as String?) ?? 'own_process',
        pid: (result['pid'] as num?)?.toInt() ?? status.pid,
        truncated: result['truncated'] == true,
        error: result['success'] == true ? (result['error'] as String?) : ((result['error'] as String?) ?? 'logcat command failed.'),
        command: result['command'] as String?,
      );
    } catch (e) {
      return LogcatResult(
        entries: const [],
        raw: '',
        status: status,
        scope: 'own_process',
        pid: status.pid,
        truncated: false,
        error: 'Failed to read logcat: $e',
      );
    }
  }

  static Future<Map<String, dynamic>> clear({int? pid}) async {
    if (!isSupported) return {'success': false, 'error': 'Android only'};
    try {
      final result = await _channel.invokeMapMethod<dynamic, dynamic>('clearLogcat', {
        if (pid != null && pid > 0) 'pid': pid,
      });
      if (result == null) return {'success': false, 'error': 'No response'};
      return result.map((key, value) => MapEntry(key.toString(), value));
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<bool> openDeveloperOptions() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('openDeveloperOptions') ?? false;
    } catch (_) {
      return false;
    }
  }

  static String redactSensitive(String text) {
    return text
        .replaceAllMapped(RegExp(r'(Bearer\s+)[A-Za-z0-9._~+/=-]+', caseSensitive: false), (m) => '${m.group(1)}[REDACTED]')
        .replaceAllMapped(
            RegExp(r'((?:access_token|refresh_token|token|api_key|authorization|cookie)\s*[=:]\s*)[^\s&]+', caseSensitive: false),
            (m) => '${m.group(1)}[REDACTED]');
  }
}

List<LogcatEntry> _parseLogcatEntries(String raw) {
  final entries = <LogcatEntry>[];
  for (final line in raw.split('\n')) {
    final trimmed = line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
    if (trimmed.trim().isEmpty) continue;
    final parsed = LogcatEntry.tryParse(trimmed);
    if (parsed != null) entries.add(parsed);
  }
  return entries;
}
