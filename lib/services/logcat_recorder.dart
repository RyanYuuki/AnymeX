import 'dart:convert';
import 'dart:io';
import 'package:anymex/utils/app_directories.dart';

class LogcatRecorder {
  static const int _maxFileSizeBytes = 2 * 1024 * 1024;
  static const String _fileName = 'logcat_logs.txt';
  static const String _backupFileName = 'logcat_logs.old.txt';

  static File? _file;
  static String? _lastLine;
  static String? _lastTimestamp;

  static Future<File> _ensureFile() async {
    final cached = _file;
    if (cached != null) return cached;

    final directory = await getAppDocumentsDirectory();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final file = File('${directory.path}/$_fileName');

    if (await file.exists() && await file.length() > _maxFileSizeBytes) {
      final backup = File('${directory.path}/$_backupFileName');
      if (await backup.exists()) await backup.delete();
      await file.rename(backup.path);
      _lastLine = null;
      _lastTimestamp = null;
    }

    if (await file.exists() && await file.length() > 0) {
      final length = await file.length();
      const tailBytes = 4096;
      final startOffset = length > tailBytes ? length - tailBytes : 0;
      final bytes = await file.openRead(startOffset).fold<List<int>>(
            <int>[],
            (acc, chunk) => acc..addAll(chunk),
          );
      final tail = utf8.decode(bytes, allowMalformed: true);
      final lines = tail.split('\n').where((line) => line.isNotEmpty).toList();
      if (lines.isNotEmpty) {
        _lastLine = lines.last;
        _lastTimestamp = _timestampOf(lines.last);
      }
    }

    _file = file;
    return file;
  }

  static Future<void> appendSnapshot(List<String> snapshot) async {
    final lines = snapshot.where((line) => line.trim().isNotEmpty).toList();
    if (lines.isEmpty) return;

    final file = await _ensureFile();
    final start = _findNewLinesStart(lines);
    if (start >= lines.length) return;

    final newLines = lines.sublist(start);
    await file.writeAsString('${newLines.join('\n')}\n', mode: FileMode.append);
    _lastLine = newLines.last;
    _lastTimestamp = _timestampOf(newLines.last);
  }

  static int _findNewLinesStart(List<String> lines) {
    final lastLine = _lastLine;
    if (lastLine == null) return 0;

    final index = lines.lastIndexOf(lastLine);
    if (index >= 0) return index + 1;

    final lastTimestamp = _lastTimestamp;
    if (lastTimestamp == null) return 0;
    for (var i = 0; i < lines.length; i++) {
      final lineTimestamp = _timestampOf(lines[i]);
      if (lineTimestamp != null && lineTimestamp.compareTo(lastTimestamp) > 0) {
        return i;
      }
    }
    return lines.length;
  }

  static String? _timestampOf(String line) =>
      line.length >= 18 ? line.substring(0, 18) : null;

  static Future<String> filePath() async => (await _ensureFile()).path;

  static Future<void> clear() async {
    final file = _file ?? await _ensureFile();
    if (await file.exists()) await file.delete();
    _file = null;
    _lastLine = null;
    _lastTimestamp = null;
  }
}
