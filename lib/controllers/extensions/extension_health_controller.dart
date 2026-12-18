import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/extension_health.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';

/// Keeps track of extensions that failed a test or were marked as broken by
/// the user, so warning badges can be shown across the installed/available
/// extension tabs.
class ExtensionHealthController extends GetxController {
  static ExtensionHealthController get instance =>
      Get.find<ExtensionHealthController>();

  final RxMap<String, ExtensionHealthRecord> records =
      <String, ExtensionHealthRecord>{}.obs;

  Settings? get _settings =>
      Get.isRegistered<Settings>() ? Get.find<Settings>() : null;

  bool get enabled => _settings?.showExtensionWarningBadges.value ?? true;

  int get expiryDays => _settings?.extensionWarningExpiryDays.value ?? 21;

  @override
  void onInit() {
    super.onInit();
    _load();
  }

  void _load() {
    try {
      final raw =
          General.extensionHealthRecords.get<Map<String, dynamic>>({});
      final now = DateTime.now();
      final loaded = <String, ExtensionHealthRecord>{};
      for (final entry in raw.entries) {
        final record = ExtensionHealthRecord.fromJson(entry.key, entry.value);
        if (record == null) continue;
        if (record.isExpired(now: now, expiryDays: expiryDays)) continue;
        loaded[entry.key] = record;
      }
      records.assignAll(loaded);
      if (loaded.length != raw.length) _save();
    } catch (e, stackTrace) {
      Logger.e('Failed to load extension health records',
          error: e, stackTrace: stackTrace);
    }
  }

  void _save() {
    try {
      final data = <String, dynamic>{
        for (final entry in records.entries) entry.key: entry.value.toJson(),
      };
      General.extensionHealthRecords.set<Map<String, dynamic>>(data);
    } catch (e, stackTrace) {
      Logger.e('Failed to save extension health records',
          error: e, stackTrace: stackTrace);
    }
  }

  /// Stable identity for an extension. The id is shared between the installed
  /// and available listings, so badges show up in both tabs.
  String keyFor(Source source) {
    final id = source.id?.toString().trim() ?? '';
    if (id.isNotEmpty) return id;
    return '${source.name ?? ''}|${source.lang ?? ''}|${source.managerId ?? ''}'
        .trim()
        .toLowerCase();
  }

  ExtensionHealthRecord? recordFor(Source source) {
    final record = records[keyFor(source)];
    if (record == null) return null;
    if (record.isStaleForVersion(source.version)) return null;
    if (record.isExpired(now: DateTime.now(), expiryDays: expiryDays)) {
      return null;
    }
    return record;
  }

  bool isFlagged(Source source) => enabled && recordFor(source) != null;

  void markFailed(
    Source source, {
    String? reason,
    bool manual = false,
  }) {
    final key = keyFor(source);
    if (key.isEmpty) return;
    final existing = records[key];
    records[key] = ExtensionHealthRecord(
      extensionKey: key,
      name: source.name ?? existing?.name ?? '',
      version: source.version ?? existing?.version ?? '',
      failedAt: DateTime.now(),
      manual: manual || (existing?.manual ?? false),
      reason: reason ?? existing?.reason,
    );
    _save();
  }

  /// Clears an automatic failure. Manual marks stay until the user clears them
  /// unless [clearManual] is set (used after a successful playback).
  void markHealthy(Source source, {bool clearManual = false}) {
    final key = keyFor(source);
    final existing = records[key];
    if (existing == null) return;
    if (existing.manual && !clearManual) return;
    records.remove(key);
    _save();
  }

  void toggleManual(Source source) {
    final key = keyFor(source);
    if (key.isEmpty) return;
    final existing = records[key];
    if (existing == null) {
      markFailed(source, manual: true, reason: 'Marked manually');
      return;
    }
    if (existing.manual) {
      records.remove(key);
    } else {
      records[key] = existing.copyWith(manual: true, failedAt: DateTime.now());
    }
    _save();
  }

  void clear(Source source) {
    final key = keyFor(source);
    if (records.remove(key) != null) _save();
  }

  void clearAll() {
    if (records.isEmpty) return;
    records.clear();
    _save();
  }
}
