import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/utils/logger.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class OfflineSyncEntry {
  final String service; // 'anilist' or 'mal'
  final String mediaId;
  final String title;
  final int episode;
  final String? status;
  final double? score;
  final bool isAnime;
  final DateTime timestamp;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? malId;
  final List<String>? listTags;
  final List<String>? customLists;
  final bool? isPrivate;
  final String? conflictNote;

  const OfflineSyncEntry({
    required this.service,
    required this.mediaId,
    required this.title,
    required this.episode,
    required this.timestamp,
    this.status,
    this.score,
    this.isAnime = true,
    this.startedAt,
    this.completedAt,
    this.malId,
    this.listTags,
    this.customLists,
    this.isPrivate,
    this.conflictNote,
  });

  Map<String, dynamic> toJson() => {
        'service': service,
        'mediaId': mediaId,
        'title': title,
        'episode': episode,
        'status': status,
        'timestamp': timestamp.toIso8601String(),
        if (score != null) 'score': score,
        'isAnime': isAnime,
        if (startedAt != null) 'startedAt': startedAt!.toIso8601String(),
        if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
        if (malId != null) 'malId': malId,
        if (listTags != null) 'listTags': listTags,
        if (customLists != null) 'customLists': customLists,
        if (isPrivate != null) 'isPrivate': isPrivate,
        if (conflictNote != null) 'conflictNote': conflictNote,
      };

  factory OfflineSyncEntry.fromJson(Map<String, dynamic> json) {
    return OfflineSyncEntry(
      service: (json['service'] ?? 'anilist').toString(),
      mediaId: (json['mediaId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      episode: (json['episode'] is num)
          ? (json['episode'] as num).toInt()
          : int.tryParse(json['episode']?.toString() ?? '0') ?? 0,
      status: json['status']?.toString(),
      score: (json['score'] is num) ? (json['score'] as num).toDouble() : null,
      isAnime: json['isAnime'] is bool ? json['isAnime'] as bool : true,
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? ''),
      completedAt: DateTime.tryParse(json['completedAt']?.toString() ?? ''),
      malId: json['malId']?.toString(),
      listTags: (json['listTags'] as List?)?.map((e) => e.toString()).toList(),
      customLists:
          (json['customLists'] as List?)?.map((e) => e.toString()).toList(),
      isPrivate: json['isPrivate'] is bool ? json['isPrivate'] as bool : null,
      conflictNote: json['conflictNote']?.toString(),
    );
  }

  OfflineSyncEntry withConflict(String note) => OfflineSyncEntry(
        service: service,
        mediaId: mediaId,
        title: title,
        episode: episode,
        timestamp: timestamp,
        status: status,
        score: score,
        isAnime: isAnime,
        startedAt: startedAt,
        completedAt: completedAt,
        malId: malId,
        listTags: listTags,
        customLists: customLists,
        isPrivate: isPrivate,
        conflictNote: note,
      );
}

/// Offline-first queue for MyAnimeList & AniList progress updates.
///
/// Persists failed (offline / timeout) updates to `offline_sync_queue.json`
/// inside the app support directory, retries in chronological order when
/// connectivity returns, and logs conflicts instead of silently overwriting
/// newer remote progress.
class OfflineSyncQueueService extends GetxController {
  static OfflineSyncQueueService get to =>
      Get.isRegistered<OfflineSyncQueueService>()
          ? Get.find<OfflineSyncQueueService>()
          : Get.put(OfflineSyncQueueService(), permanent: true);

  final RxList<OfflineSyncEntry> entries = <OfflineSyncEntry>[].obs;
  final RxBool isSyncing = false.obs;
  final RxString lastSyncSummary = ''.obs;

  Timer? _retryTimer;
  File? _queueFile;

  int get pendingCount => entries.length;
  int get conflictCount =>
      entries.where((e) => e.conflictNote != null).length;

  @override
  void onInit() {
    super.onInit();
    unawaited(_initQueue());
  }

  @override
  void onClose() {
    _retryTimer?.cancel();
    super.onClose();
  }

  Future<File> _resolveQueueFile() async {
    if (_queueFile != null) return _queueFile!;
    final supportDir = await getApplicationSupportDirectory();
    if (!await supportDir.exists()) {
      await supportDir.create(recursive: true);
    }
    _queueFile = File(p.join(supportDir.path, 'offline_sync_queue.json'));
    return _queueFile!;
  }

  Future<void> _initQueue() async {
    await _loadFromDisk();
    _retryTimer?.cancel();
    _retryTimer = Timer.periodic(
      const Duration(seconds: 90),
      (_) {
        if (entries.isNotEmpty && !isSyncing.value) {
          unawaited(syncNow(silent: true));
        }
      },
    );
    if (entries.isNotEmpty) {
      unawaited(syncNow(silent: true));
    }
  }

  Future<void> _loadFromDisk() async {
    try {
      final file = await _resolveQueueFile();
      if (!await file.exists()) {
        entries.clear();
        return;
      }
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        entries.clear();
        return;
      }
      final decoded = json.decode(raw);
      if (decoded is List) {
        final loaded = decoded
            .whereType<Map>()
            .map((m) => OfflineSyncEntry.fromJson(Map<String, dynamic>.from(m)))
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        entries.assignAll(loaded);
      }
    } catch (e) {
      Logger.e('OfflineSyncQueue: failed to load queue: $e');
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final file = await _resolveQueueFile();
      final payload = json.encode(entries.map((e) => e.toJson()).toList());
      await file.writeAsString(payload, flush: true);
    } catch (e) {
      Logger.e('OfflineSyncQueue: failed to persist queue: $e');
    }
  }

  /// Returns true if an error looks like a connectivity/timeout failure.
  static bool isNetworkError(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException ||
        error is HandshakeException) {
      return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('network is unreachable') ||
        text.contains('timed out') ||
        text.contains('timeout') ||
        text.contains('no internet');
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('anilist.co')
          .timeout(const Duration(seconds: 4));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      try {
        final fallback = await InternetAddress.lookup('api.myanimelist.net')
            .timeout(const Duration(seconds: 4));
        return fallback.isNotEmpty && fallback.first.rawAddress.isNotEmpty;
      } catch (_) {
        return false;
      }
    }
  }

  Future<void> enqueue(OfflineSyncEntry entry) async {
    entries.add(entry);
    entries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    await _saveToDisk();
    Logger.i(
      'OfflineSyncQueue: queued ${entry.service} ${entry.title} (ID ${entry.mediaId}) EP ${entry.episode}',
    );
  }

  int? _lookupRemoteProgress(String service, String mediaId, bool isAnime) {
    if (!Get.isRegistered<ServiceHandler>()) return null;
    final handler = Get.find<ServiceHandler>();
    final list = service == 'mal'
        ? (isAnime
            ? handler.malService.animeList
            : handler.malService.mangaList)
        : (isAnime
            ? handler.anilistService.animeList
            : handler.anilistService.mangaList);
    final match = list.firstWhereOrNull(
      (m) => m.id == mediaId || m.idMal == mediaId || m.mediaListId == mediaId,
    );
    if (match == null) return null;
    return int.tryParse(match.episodeCount ?? '');
  }

  /// Attempts to flush queued updates in chronological order.
  /// Returns the number of entries successfully synced.
  Future<int> syncNow({bool silent = false}) async {
    if (isSyncing.value || entries.isEmpty) return 0;
    isSyncing.value = true;
    int syncedCount = 0;
    int conflictCountFound = 0;

    try {
      final online = await _hasInternetConnection();
      if (!online) {
        if (!silent) {
          lastSyncSummary.value = 'Still offline — queued updates retained.';
        }
        return 0;
      }

      if (!Get.isRegistered<ServiceHandler>()) return 0;
      final handler = Get.find<ServiceHandler>();

      final chronological = List<OfflineSyncEntry>.from(entries)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final remaining = <OfflineSyncEntry>[];

      for (final item in chronological) {
        // Conflict check: avoid silently overwriting newer/higher remote progress.
        final remoteEp = _lookupRemoteProgress(
          item.service,
          item.mediaId,
          item.isAnime,
        );
        if (remoteEp != null && item.episode > 0 && remoteEp > item.episode) {
          final note =
              'Conflict: remote EP $remoteEp is newer than queued EP ${item.episode} (${item.timestamp.toIso8601String()})';
          Logger.e('OfflineSyncQueue: $note for ${item.title} [${item.service}]');
          remaining.add(item.withConflict(note));
          conflictCountFound++;
          continue;
        }

        try {
          if (item.service == 'mal') {
            if (!handler.malService.isLoggedIn.value) {
              remaining.add(item);
              continue;
            }
            await handler.malService.updateListEntry(
              UpdateListEntryParams(
                listId: item.mediaId,
                score: item.score,
                status: item.status,
                progress: item.episode,
                isAnime: item.isAnime,
                startedAt: item.startedAt,
                completedAt: item.completedAt,
                listTags: item.listTags,
                crossSync: false,
              ),
              enqueueOnFailure: false,
            );
          } else {
            if (!handler.anilistService.isLoggedIn.value) {
              remaining.add(item);
              continue;
            }
            await handler.anilistService.anilistAuth.updateListEntry(
              listId: item.mediaId,
              malId: item.malId,
              score: item.score,
              status: item.status,
              progress: item.episode,
              isAnime: item.isAnime,
              startedAt: item.startedAt,
              completedAt: item.completedAt,
              isPrivate: item.isPrivate,
              customLists: item.customLists,
              crossSync: false,
              enqueueOnFailure: false,
            );
          }
          syncedCount++;
          Logger.i(
            'OfflineSyncQueue: synced ${item.service} ${item.title} EP ${item.episode}',
          );
        } catch (e) {
          Logger.e(
            'OfflineSyncQueue: failed syncing ${item.service} ${item.title}: $e',
          );
          remaining.add(item);
        }
      }

      entries.assignAll(remaining);
      await _saveToDisk();

      if (syncedCount > 0 || conflictCountFound > 0) {
        lastSyncSummary.value =
            'Synced $syncedCount${conflictCountFound > 0 ? ', $conflictCountFound conflict(s) skipped' : ''}.';
      } else if (!silent && remaining.isNotEmpty) {
        lastSyncSummary.value = '${remaining.length} pending sync.';
      }
      return syncedCount;
    } finally {
      isSyncing.value = false;
    }
  }

  Future<void> clearConflicts() async {
    entries.removeWhere((e) => e.conflictNote != null);
    await _saveToDisk();
  }
}
