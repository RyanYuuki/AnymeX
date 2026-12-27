import 'dart:async';
import 'dart:convert';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/sync/gist_sync_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/custom_list.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/main.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:anymex/controllers/stats/stats_tracker.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';

enum MediaLibraryType {
  anime,
  manga,
  novel,
}

class OfflineStorageController extends GetxController {
  bool get _isIncognito =>
      Get.isRegistered<Settings>() && Get.find<Settings>().isIncognito.value;

  GistSyncController? get _syncCtrl => Get.isRegistered<GistSyncController>()
      ? Get.find<GistSyncController>()
      : null;

  final Map<String, Future<void>> _activeWrites = {};
  final RxList<String> hiddenCustomListKeys = <String>[].obs;
  final RxList<CustomList> allCustomLists = <CustomList>[].obs;
  final Rx<Map<String, List<OfflineMedia>>> resolvedCustomListMedia =
      Rx<Map<String, List<OfflineMedia>>>({});
  final RxInt customListsRevision = 0.obs;
  StreamSubscription? _allCustomListsSub;
  StreamSubscription? _offlineMediasChangeSub;
  Timer? _offlineMediaDebounce;
  int _customListCacheGeneration = 0;

  void _loadHiddenCustomLists() {
    final saved = General.hiddenCustomLists.get<List<dynamic>>([]);
    hiddenCustomListKeys.value = saved.map((e) => e.toString()).toList();
  }

  bool isCustomListHidden(String? listName, int mediaTypeIndex) {
    if (listName == null || listName.isEmpty) return false;
    return hiddenCustomListKeys.contains('${mediaTypeIndex}_$listName');
  }

  Future<void> toggleCustomListHidden(
      String? listName, int mediaTypeIndex) async {
    if (listName == null || listName.isEmpty) return;
    final key = '${mediaTypeIndex}_$listName';
    if (hiddenCustomListKeys.contains(key)) {
      hiddenCustomListKeys.remove(key);
    } else {
      hiddenCustomListKeys.add(key);
    }
    General.hiddenCustomLists.set(hiddenCustomListKeys.toList());
    customListsRevision.value++;
    update();
  }

  @override
  void onInit() {
    super.onInit();
    _loadHiddenCustomLists();
    _cleanupDuplicateOfflineMedias();
    _ensureDefaultListsExist();
    _watchCustomListsReactive();
  }

  void _watchCustomListsReactive() {
    try {
      isar.customLists.where().findAll().then((lists) {
        allCustomLists.assignAll(lists);
        _rebuildCustomListMediaCache(lists);
      }).catchError((e) {
        Logger.e('Error loading initial custom lists: $e');
      });

      _allCustomListsSub =
          isar.customLists.where().watch(fireImmediately: false).listen((lists) {
        allCustomLists.assignAll(lists);
        _rebuildCustomListMediaCache(lists);
      });
      _offlineMediasChangeSub =
          isar.offlineMedias.where().watchLazy().listen((_) {
        _offlineMediaDebounce?.cancel();
        _offlineMediaDebounce = Timer(const Duration(milliseconds: 250), () {
          _rebuildCustomListMediaCache(allCustomLists.toList(growable: false));
        });
      });
    } catch (e) {
      Logger.e('Error watching custom lists: $e');
    }
  }

  Future<void> _rebuildCustomListMediaCache(List<CustomList> lists) async {
    final generation = ++_customListCacheGeneration;
    try {
      final idsByType = <int, Set<String>>{};
      for (final list in lists) {
        final name = list.listName?.trim() ?? '';
        final ids = list.mediaIds ?? const <String>[];
        if (name.isEmpty || ids.isEmpty) continue;
        idsByType.putIfAbsent(list.mediaTypeIndex, () => <String>{}).addAll(ids);
      }

      final byTypeAndId = <int, Map<String, OfflineMedia>>{};
      for (final entry in idsByType.entries) {
        final typeIdx = entry.key;
        final idList = entry.value.toList(growable: false);
        if (idList.isEmpty) continue;
        final items = await isar.offlineMedias
            .filter()
            .anyOf(
              idList,
              (q, String id) =>
                  q.mediaIdEqualTo(id).and().mediaTypeIndexEqualTo(typeIdx),
            )
            .findAll();
        if (generation != _customListCacheGeneration) return;
        final map = <String, OfflineMedia>{};
        for (final item in items) {
          final mId = item.mediaId;
          if (mId != null && mId.isNotEmpty) {
            map.putIfAbsent(mId, () => item);
          }
        }
        byTypeAndId[typeIdx] = map;
      }

      if (generation != _customListCacheGeneration) return;
      final nextCache = <String, List<OfflineMedia>>{};
      for (final list in lists) {
        final name = list.listName?.trim() ?? '';
        if (name.isEmpty) continue;
        final ids = list.mediaIds ?? const <String>[];
        final lookup = byTypeAndId[list.mediaTypeIndex];
        final resolved = (ids.isEmpty || lookup == null)
            ? const <OfflineMedia>[]
            : ids
                .map((id) => lookup[id])
                .whereType<OfflineMedia>()
                .toList(growable: false);
        nextCache['${list.mediaTypeIndex}::$name'] = resolved;
      }
      resolvedCustomListMedia.value = nextCache;
      customListsRevision.value++;
    } catch (e) {
      Logger.e('Error rebuilding custom list media cache: $e');
    }
  }

  @override
  void onClose() {
    _offlineMediaDebounce?.cancel();
    _allCustomListsSub?.cancel();
    _offlineMediasChangeSub?.cancel();
    super.onClose();
  }

  List<OfflineMedia> getCachedCustomListMedia(CustomList customList) {
    final name = customList.listName?.trim() ?? '';
    if (name.isEmpty) return const <OfflineMedia>[];
    return resolvedCustomListMedia.value['${customList.mediaTypeIndex}::$name'] ??
        const <OfflineMedia>[];
  }

  Future<void> _ensureDefaultListsExist() async {
    try {
      final List<CustomList> listsToInsert = [];
      for (final type in ItemType.values) {
        final existingLists = await isar.customLists
            .filter()
            .mediaTypeIndexEqualTo(type.index)
            .findAll();
        if (existingLists.isEmpty) {
          listsToInsert.add(CustomList(
            listName: 'Default',
            mediaIds: [],
            mediaTypeIndex: type.index,
          ));
        }
      }
      if (listsToInsert.isNotEmpty) {
        await isar.writeTxn(() async {
          await isar.customLists.putAll(listsToInsert);
        });
      }
    } catch (e) {
      Logger.e('Error ensuring default custom lists exist: $e');
    }
  }

  Future<void> _cleanupDuplicateOfflineMedias() async {
    try {
      final allMedias = await isar.offlineMedias.where().findAll();
      final seenKeys = <String>{};
      final idsToDelete = <int>[];

      for (final media in allMedias) {
        final mId = media.mediaId;
        if (mId == null || mId.isEmpty || mId == '0') continue;
        final key = '${media.mediaTypeIndex}_$mId';
        if (seenKeys.contains(key)) {
          idsToDelete.add(media.id);
        } else {
          seenKeys.add(key);
        }
      }

      if (idsToDelete.isNotEmpty) {
        await isar.writeTxn(() async {
          await isar.offlineMedias.deleteAll(idsToDelete);
        });
        Logger.i(
            'Cleaned up ${idsToDelete.length} duplicate offline media records.');
      }
    } catch (e) {
      Logger.e('Error cleaning up duplicate offline media: $e');
    }
  }

  Future<T> _synchronizedWrite<T>(
      String mediaId, Future<T> Function() action) async {
    if (mediaId.isEmpty) return action();

    while (_activeWrites.containsKey(mediaId)) {
      await _activeWrites[mediaId];
    }

    final completer = Completer<void>();
    _activeWrites[mediaId] = completer.future;

    try {
      return await action();
    } finally {
      _activeWrites.remove(mediaId);
      completer.complete();
    }
  }

  Stream<List<OfflineMedia>> watchAnimeLibrary() {
    return isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.anime.index)
        .watch(fireImmediately: true);
  }

  Stream<List<OfflineMedia>> watchMangaLibrary() {
    return isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.manga.index)
        .watch(fireImmediately: true);
  }

  Stream<List<OfflineMedia>> watchNovelLibrary() {
    return isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.novel.index)
        .watch(fireImmediately: true);
  }

  void _attemptDatabaseRepair(dynamic error) {
    try {
      isar.writeTxnSync(() {
        final ids = isar.offlineMedias.where().idProperty().findAllSync();
        final corruptedIds = <int>[];
        for (final id in ids) {
          try {
            final obj = isar.offlineMedias.getSync(id);
            if (obj != null) {
              obj.currentEpisode;
              obj.episodes;
            }
          } catch (_) {
            corruptedIds.add(id);
          }
        }
        if (corruptedIds.isNotEmpty) {
          for (final id in corruptedIds) {
            isar.offlineMedias.deleteSync(id);
          }
        }
      });
    } catch (_) {
      try {
        isar.writeTxnSync(() {
          isar.offlineMedias.clearSync();
        });
      } catch (_) {}
    }
  }

  List<OfflineMedia> getAnimeLibrarySync() {
    try {
      return isar.offlineMedias
          .filter()
          .mediaTypeIndexEqualTo(ItemType.anime.index)
          .findAllSync();
    } catch (e) {
      if (e.toString().contains('RangeError') ||
          e.toString().contains('deserialize')) {
        _attemptDatabaseRepair(e);
      }
      return [];
    }
  }

  List<OfflineMedia> getMangaLibrarySync() {
    try {
      return isar.offlineMedias
          .filter()
          .mediaTypeIndexEqualTo(ItemType.manga.index)
          .findAllSync();
    } catch (e) {
      if (e.toString().contains('RangeError') ||
          e.toString().contains('deserialize')) {
        _attemptDatabaseRepair(e);
      }
      return [];
    }
  }

  List<OfflineMedia> getNovelLibrarySync() {
    try {
      return isar.offlineMedias
          .filter()
          .mediaTypeIndexEqualTo(ItemType.novel.index)
          .findAllSync();
    } catch (e) {
      if (e.toString().contains('RangeError') ||
          e.toString().contains('deserialize')) {
        _attemptDatabaseRepair(e);
      }
      return [];
    }
  }

  Stream<OfflineMedia?> watchMediaById(String mediaId) {
    return isar.offlineMedias
        .filter()
        .mediaIdEqualTo(mediaId)
        .watch(fireImmediately: true)
        .map((list) => list.isNotEmpty ? list.first : null);
  }

  Stream<List<CustomList>> watchCustomLists(ItemType mediaType) {
    return isar.customLists
        .filter()
        .mediaTypeIndexEqualTo(mediaType.index)
        .watch(fireImmediately: true);
  }

  Stream<CustomListData> watchCustomListData(
      String listName, ItemType mediaType) async* {
    await for (final customList in isar.customLists
        .filter()
        .listNameEqualTo(listName)
        .and()
        .mediaTypeIndexEqualTo(mediaType.index)
        .watch(fireImmediately: true)) {
      if (customList.isEmpty) {
        yield CustomListData(listName: listName, listData: []);
        continue;
      }

      final list = customList.first;
      final mediaIds = list.mediaIds ?? [];

      if (mediaIds.isEmpty) {
        yield CustomListData(listName: listName, listData: []);
        continue;
      }

      final mediaItems = await isar.offlineMedias
          .filter()
          .anyOf(
              mediaIds,
              (q, String id) => q
                  .mediaIdEqualTo(id)
                  .and()
                  .mediaTypeIndexEqualTo(mediaType.index))
          .findAll();

      yield CustomListData(
        listName: listName,
        listData: mediaItems,
      );
    }
  }

  Future<List<OfflineMedia>> getAnimeLibrary(
      {int offset = 0, int limit = 999999}) async {
    return await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.anime.index)
        .offset(offset)
        .limit(limit)
        .findAll();
  }

  Future<List<OfflineMedia>> getMangaLibrary(
      {int offset = 0, int limit = 999999}) async {
    return await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.manga.index)
        .offset(offset)
        .limit(limit)
        .findAll();
  }

  Future<List<OfflineMedia>> getNovelLibrary(
      {int offset = 0, int limit = 999999}) async {
    return await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(ItemType.novel.index)
        .offset(offset)
        .limit(limit)
        .findAll();
  }

  Future<List<OfflineMedia>> getLibraryFromType(
    ItemType mediaType, {
    int offset = 0,
    int limit = 999999,
  }) async {
    return await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(mediaType.index)
        .offset(offset)
        .limit(limit)
        .findAll();
  }

  Future<List<CustomList>> getCustomListsFromType(ItemType type) async {
    return await isar.customLists
        .filter()
        .mediaTypeIndexEqualTo(type.index)
        .findAll();
  }

  Future<List<OfflineMedia>> searchMedia(
    String query,
    ItemType mediaType,
  ) async {
    return await isar.offlineMedias
        .filter()
        .mediaTypeIndexEqualTo(mediaType.index)
        .group((q) => q
            .nameContains(query, caseSensitive: false)
            .or()
            .jnameContains(query, caseSensitive: false)
            .or()
            .englishContains(query, caseSensitive: false))
        .findAll();
  }

  OfflineMedia? getMediaById(String mediaId) {
    return isar.offlineMedias.filter().mediaIdEqualTo(mediaId).findFirstSync();
  }

  OfflineMedia? getAnimeById(String id) => getMediaById(id);
  OfflineMedia? getMangaById(String id) => getMediaById(id);
  OfflineMedia? getNovelById(String id) => getMediaById(id);

  Future<bool> clearMediaHistory(
    String mediaId, {
    required ItemType mediaType,
  }) async {
    if (mediaId.isEmpty) return false;

    final media = getMediaById(mediaId);
    if (media == null || media.mediaTypeIndex != mediaType.index) {
      return false;
    }

    final hadHistory = mediaType == ItemType.anime
        ? (media.currentEpisode != null ||
            (media.watchedEpisodes != null &&
                media.watchedEpisodes!.isNotEmpty))
        : (media.currentChapter != null ||
            (media.readChapters != null && media.readChapters!.isNotEmpty));
    if (!hadHistory) return false;

    await isar.writeTxn(() async {
      if (mediaType == ItemType.anime) {
        media.currentEpisode = null;
        media.watchedEpisodes = [];
      } else {
        media.currentChapter = null;
        media.readChapters = [];
      }
      await isar.offlineMedias.put(media);
    });

    _recordClearedHistory([mediaId], mediaType);
    return true;
  }

  void _recordClearedHistory(Iterable<String> mediaIds, ItemType mediaType) {
    final raw = CloudSyncKeys.clearedHistoryIds.get<String>('');
    final map = <String, int>{};
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final ts = v is num ? v.toInt() : int.tryParse(v.toString());
            if (ts != null) map[k.toString()] = ts;
          });
        }
      } catch (_) {}
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final id in mediaIds) {
      if (id.isNotEmpty) {
        map['${mediaType.index}:$id'] = now;
      }
    }
    if (map.length > 100) {
      final sorted = map.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      map
        ..clear()
        ..addEntries(sorted.take(100));
    }
    CloudSyncKeys.clearedHistoryIds.set(jsonEncode(map));
  }

  Future<int> clearMediaHistoryBulk(
    Iterable<String> mediaIds, {
    required ItemType mediaType,
  }) async {
    final ids = mediaIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return 0;

    final mediaItems = ids
        .map(getMediaById)
        .whereType<OfflineMedia>()
        .where((media) => media.mediaTypeIndex == mediaType.index)
        .toList();
    if (mediaItems.isEmpty) return 0;

    var clearedCount = 0;
    await isar.writeTxn(() async {
      for (final media in mediaItems) {
        final hasHistory = mediaType == ItemType.anime
            ? (media.currentEpisode != null ||
                (media.watchedEpisodes != null &&
                    media.watchedEpisodes!.isNotEmpty))
            : (media.currentChapter != null ||
                (media.readChapters != null &&
                    media.readChapters!.isNotEmpty));
        if (!hasHistory) continue;

        if (mediaType == ItemType.anime) {
          media.currentEpisode = null;
          media.watchedEpisodes = [];
        } else {
          media.currentChapter = null;
          media.readChapters = [];
        }

        await isar.offlineMedias.put(media);
        clearedCount++;
      }
    });

    if (clearedCount > 0) {
      _recordClearedHistory(
        mediaItems.map((m) => m.mediaId ?? '').where((id) => id.isNotEmpty),
        mediaType,
      );
    }
    return clearedCount;
  }

  Future<List<CustomList>> getCustomListsByType(ItemType type) async {
    return await isar.customLists
        .filter()
        .mediaTypeIndexEqualTo(type.index)
        .findAll();
  }

  Future<CustomList?> getCustomListByName(String listName,
      {ItemType? mediaType}) async {
    var query = isar.customLists.filter().listNameEqualTo(listName);
    if (mediaType != null) {
      return await query.mediaTypeIndexEqualTo(mediaType.index).findFirst();
    }
    return await query.findFirst();
  }

  Future<void> addCustomList(String listName,
      {ItemType mediaType = ItemType.anime}) async {
    if (listName.isEmpty) return;

    final existing = await getCustomListByName(listName, mediaType: mediaType);
    if (existing != null) {
      Logger.i('List with name "$listName" already exists');
      return;
    }

    await isar.writeTxn(() async {
      await isar.customLists.put(CustomList(
        listName: listName,
        mediaIds: [],
        mediaTypeIndex: mediaType.index,
      ));
    });

    Logger.i('Created custom list: $listName');
  }

  Future<void> removeCustomList(String listName,
      {required ItemType mediaType}) async {
    if (listName.isEmpty) return;

    final list = await getCustomListByName(listName, mediaType: mediaType);
    if (list == null) return;

    await isar.writeTxn(() async {
      await isar.customLists.delete(list.id);
    });

    final key = '${mediaType.index}_$listName';
    if (hiddenCustomListKeys.remove(key)) {
      General.hiddenCustomLists.set(hiddenCustomListKeys.toList());
      customListsRevision.value++;
      update();
    }

    Logger.i('Removed custom list: $listName');
  }

  Future<void> renameCustomList(String oldName, String newName,
      {required ItemType mediaType}) async {
    if (oldName.isEmpty || newName.isEmpty || oldName == newName) return;

    final existing = await getCustomListByName(newName, mediaType: mediaType);
    if (existing != null) {
      Logger.i('List with name "$newName" already exists');
      return;
    }

    final list = await getCustomListByName(oldName, mediaType: mediaType);
    if (list == null) return;

    await isar.writeTxn(() async {
      list.listName = newName;
      await isar.customLists.put(list);
    });

    final oldKey = '${mediaType.index}_$oldName';
    if (hiddenCustomListKeys.remove(oldKey)) {
      hiddenCustomListKeys.add('${mediaType.index}_$newName');
      General.hiddenCustomLists.set(hiddenCustomListKeys.toList());
      customListsRevision.value++;
      update();
    }

    Logger.i('Renamed list: $oldName -> $newName');
  }

  Future<void> addMediaToList(String listName, String mediaId,
      {ItemType? mediaType}) async {
    if (listName.isEmpty || mediaId.isEmpty) return;

    final list = await getCustomListByName(listName, mediaType: mediaType);
    if (list == null) {
      Logger.i('List not found: $listName');
      return;
    }

    await isar.writeTxn(() async {
      list.mediaIds = List<String>.from(list.mediaIds ?? []);
      if (!list.mediaIds!.contains(mediaId)) {
        list.mediaIds!.add(mediaId);
        await isar.customLists.put(list);
        Logger.i('Added media $mediaId to list $listName');
      }
    });
  }

  Future<void> removeMediaFromList(
    String listName,
    String mediaId, {
    ItemType? mediaType,
  }) async {
    if (listName.isEmpty || mediaId.isEmpty) return;

    final list = await getCustomListByName(listName, mediaType: mediaType);
    if (list == null) return;

    await isar.writeTxn(() async {
      list.mediaIds = List<String>.from(list.mediaIds ?? []);
      list.mediaIds!.remove(mediaId);
      await isar.customLists.put(list);
      Logger.i('Removed media $mediaId from list $listName');
    });
  }

  Future<List<OfflineMedia>> getMediaFromCustomList(String listName,
      {ItemType? mediaType}) async {
    final list = await getCustomListByName(listName, mediaType: mediaType);
    if (list == null || list.mediaIds == null || list.mediaIds!.isEmpty) {
      return [];
    }

    return await isar.offlineMedias
        .filter()
        .anyOf(list.mediaIds!, (q, String id) => q.mediaIdEqualTo(id))
        .findAll();
  }

  Future<void> addMediaToLibrary(OfflineMedia original) async {
    final existing = getMediaById(original.mediaId ?? "");

    if (existing != null) return;

    await isar.writeTxn(() async {
      await isar.offlineMedias.put(original);
    });
  }

  Future<void> addMedia(String listName, Media original) async {
    await _synchronizedWrite(original.id, () async {
      final type = original.mediaType;
      final existing = getMediaById(original.id);

      if (existing == null) {
        await isar.writeTxn(() async {
          if (type == ItemType.manga || type == ItemType.novel) {
            final chapter = Chapter(number: 1);
            await isar.offlineMedias.put(
              _createOfflineMedia(original, null, null, chapter, null),
            );
          } else {
            final episode = Episode(number: '1');
            await isar.offlineMedias.put(
              _createOfflineMedia(original, null, null, null, episode),
            );
          }
        });
      } else {
        await isar.writeTxn(() async {
          bool updated = false;
          if (original.title.isNotEmpty &&
              original.title != '?' &&
              original.title != 'Unknown Title') {
            existing.name = original.title;
            final eng = (original.englishTitle != null &&
                    original.englishTitle!.isNotEmpty &&
                    original.englishTitle != '?')
                ? original.englishTitle!
                : (original.title != original.romajiTitle
                    ? original.title
                    : (existing.english?.isNotEmpty ?? false)
                        ? existing.english!
                        : original.title);
            existing.english = eng;
            updated = true;
          }
          if (original.romajiTitle.isNotEmpty &&
              original.romajiTitle != '?' &&
              original.romajiTitle != 'Unknown Title') {
            existing.jname = original.romajiTitle;
            if (original.nativeTitle != null && original.nativeTitle!.isNotEmpty) {
              existing.japanese = original.nativeTitle;
            } else if (existing.japanese == null || existing.japanese!.isEmpty) {
              existing.japanese = original.romajiTitle;
            }
            updated = true;
          }
          if ((existing.poster == null ||
                  existing.poster!.isEmpty ||
                  existing.poster == '?') &&
              original.poster.isNotEmpty &&
              original.poster != '?') {
            existing.poster = original.poster;
            updated = true;
          }
          if ((existing.season == null || existing.season!.isEmpty) &&
              original.season.isNotEmpty) {
            existing.season = original.season;
            updated = true;
          }
          if (updated) {
            await isar.offlineMedias.put(existing);
          }
        });
      }

      await addMediaToList(listName, original.id, mediaType: type);
    });
  }

  Future<void> removeMedia(String listName, Media original) async {
    await removeMediaFromList(listName, original.id,
        mediaType: original.mediaType);
  }

  Future<void> addOrUpdateAnime(
    Media original,
    List<Episode>? episodes,
    Episode? currentEpisode,
  ) async {
    if (_isIncognito) return;
    if (currentEpisode != null &&
        (currentEpisode.title == null || currentEpisode.title!.isEmpty) &&
        episodes != null) {
      final matched = episodes.firstWhereOrNull((e) =>
          (e.link != null && e.link!.isNotEmpty && e.link == currentEpisode.link) ||
          e.isSameEpisode(currentEpisode));
      if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
        currentEpisode.title = matched.title;
      }
    }

    await _synchronizedWrite(original.id, () async {
      final existingAnime = getAnimeById(original.id);

      await isar.writeTxn(() async {
        if (existingAnime != null) {
          existingAnime.episodes = episodes;
          if (currentEpisode != null) {
            currentEpisode.source = sourceController.activeSource.value?.name;
          }
          existingAnime.currentEpisode = currentEpisode;
          if (existingAnime.idMal == null && original.idMal != '0') {
            existingAnime.idMal = original.idMal;
          }
          if (original.title.isNotEmpty &&
              original.title != '?' &&
              original.title != 'Unknown Title') {
            existingAnime.name = original.title;
            final eng = (original.englishTitle != null &&
                    original.englishTitle!.isNotEmpty &&
                    original.englishTitle != '?')
                ? original.englishTitle!
                : (original.title != original.romajiTitle
                    ? original.title
                    : (existingAnime.english?.isNotEmpty ?? false)
                        ? existingAnime.english!
                        : original.title);
            existingAnime.english = eng;
          }
          if (original.romajiTitle.isNotEmpty &&
              original.romajiTitle != '?' &&
              original.romajiTitle != 'Unknown Title') {
            existingAnime.jname = original.romajiTitle;
            if (original.nativeTitle != null && original.nativeTitle!.isNotEmpty) {
              existingAnime.japanese = original.nativeTitle;
            }
          }
          await isar.offlineMedias.put(existingAnime);
          Logger.i('Updated anime: ${existingAnime.name}');
        } else {
          await isar.offlineMedias.put(
            _createOfflineMedia(original, null, episodes, null, currentEpisode),
          );
          Logger.i('Added new anime: ${original.title}');
        }
      });
    });
    update();
  }

  Future<void> addOrUpdateManga(
    Media original,
    List<Chapter>? chapters,
    Chapter? currentChapter,
  ) async {
    if (_isIncognito) return;
    if (currentChapter != null &&
        (currentChapter.title == null || currentChapter.title!.isEmpty) &&
        chapters != null) {
      final matched = chapters.firstWhereOrNull((c) =>
          (c.link != null && c.link!.isNotEmpty && c.link == currentChapter.link) ||
          (c.number != null && c.number == currentChapter.number));
      if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
        currentChapter.title = matched.title;
      }
    }

    await _synchronizedWrite(original.id, () async {
      final existingManga = getMangaById(original.id);

      await isar.writeTxn(() async {
        if (existingManga != null) {
          existingManga.chapters = chapters;
          if (currentChapter != null) {
            currentChapter.sourceName =
                sourceController.activeMangaSource.value?.name;
          }
          existingManga.currentChapter = currentChapter;
          if (original.title.isNotEmpty &&
              original.title != '?' &&
              original.title != 'Unknown Title') {
            existingManga.name = original.title;
            final eng = (original.englishTitle != null &&
                    original.englishTitle!.isNotEmpty &&
                    original.englishTitle != '?')
                ? original.englishTitle!
                : (original.title != original.romajiTitle
                    ? original.title
                    : (existingManga.english?.isNotEmpty ?? false)
                        ? existingManga.english!
                        : original.title);
            existingManga.english = eng;
          }
          if (original.romajiTitle.isNotEmpty &&
              original.romajiTitle != '?' &&
              original.romajiTitle != 'Unknown Title') {
            existingManga.jname = original.romajiTitle;
            if (original.nativeTitle != null && original.nativeTitle!.isNotEmpty) {
              existingManga.japanese = original.nativeTitle;
            }
          }
          await isar.offlineMedias.put(existingManga);
          Logger.i('Updated manga: ${existingManga.name}');
        } else {
          await isar.offlineMedias.put(
            _createOfflineMedia(original, chapters, null, currentChapter, null),
          );
          Logger.i('Added new manga: ${original.title}');
        }
      });
    });
    update();
  }

  Future<void> addOrUpdateNovel(
    Media original,
    List<Chapter>? chapters,
    Chapter? currentChapter,
    Source? source,
  ) async {
    if (_isIncognito) return;
    if (currentChapter != null &&
        (currentChapter.title == null || currentChapter.title!.isEmpty) &&
        chapters != null) {
      final matched = chapters.firstWhereOrNull((c) =>
          (c.link != null && c.link!.isNotEmpty && c.link == currentChapter.link) ||
          (c.number != null && c.number == currentChapter.number));
      if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
        currentChapter.title = matched.title;
      }
    }

    await _synchronizedWrite(original.id, () async {
      final existingNovel = getNovelById(original.id);

      await isar.writeTxn(() async {
        if (existingNovel != null) {
          existingNovel.chapters = chapters;
          if (currentChapter != null) {
            currentChapter.sourceName = source?.name ?? currentChapter.sourceName;
          }
          existingNovel.currentChapter = currentChapter;
          if (original.title.isNotEmpty &&
              original.title != '?' &&
              original.title != 'Unknown Title') {
            existingNovel.name = original.title;
            final eng = (original.englishTitle != null &&
                    original.englishTitle!.isNotEmpty &&
                    original.englishTitle != '?')
                ? original.englishTitle!
                : (original.title != original.romajiTitle
                    ? original.title
                    : (existingNovel.english?.isNotEmpty ?? false)
                        ? existingNovel.english!
                        : original.title);
            existingNovel.english = eng;
          }
          if (original.romajiTitle.isNotEmpty &&
              original.romajiTitle != '?' &&
              original.romajiTitle != 'Unknown Title') {
            existingNovel.jname = original.romajiTitle;
            if (original.nativeTitle != null && original.nativeTitle!.isNotEmpty) {
              existingNovel.japanese = original.nativeTitle;
            }
          }
          await isar.offlineMedias.put(existingNovel);
          Logger.i('Updated novel: ${existingNovel.name}');
        } else {
          await isar.offlineMedias.put(
            _createOfflineMedia(original, chapters, null, currentChapter, null),
          );
          Logger.i('Added new novel: ${original.title}');
        }
      });
    });
    update();
  }

  Future<void> addOrUpdateWatchedEpisode(
    String animeId,
    Episode episode, {
    bool syncToCloud = true,
  }) async {
    if (_isIncognito) return;
    await _synchronizedWrite(animeId, () async {
      final existingAnime = getAnimeById(animeId);
      if (existingAnime == null) {
        Logger.i(
            'Anime with ID: $animeId not found. Unable to add/update episode.');
        return;
      }

      if ((episode.title == null || episode.title!.isEmpty) &&
          existingAnime.episodes != null) {
        final matched = existingAnime.episodes!.firstWhereOrNull((e) =>
            (e.link != null && e.link!.isNotEmpty && e.link == episode.link) ||
            e.isSameEpisode(episode));
        if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
          episode.title = matched.title;
        }
      }

      bool isNewEpisode = false;
      await isar.writeTxn(() async {
        existingAnime.watchedEpisodes ??= [];
        episode.source = sourceController.activeSource.value?.name;
        episode.lastWatchedTime = DateTime.now().millisecondsSinceEpoch;

        final index = existingAnime.watchedEpisodes!
            .indexWhere((e) => e.isSameEpisode(episode));
        existingAnime.watchedEpisodes =
            List<Episode>.from(existingAnime.watchedEpisodes!);

        if (index != -1) {
          existingAnime.watchedEpisodes![index] = episode;
          Logger.i(
              'Overwritten episode: ${episode.number} for anime ID: $animeId with source => ${episode.source}');
        } else {
          existingAnime.watchedEpisodes!.add(episode);
          Logger.i('Added new episode: ${episode.title} for anime ID: $animeId');
          isNewEpisode = true;
        }

        existingAnime.currentEpisode = episode;

        await isar.offlineMedias.put(existingAnime);
      });
      if (isNewEpisode) {
        Get.find<StatsTracker>().logWatch(
          animeId,
          existingAnime.name ?? 'Unknown',
          0,
          episodeCompleted: true,
          poster: existingAnime.poster,
          cover: existingAnime.cover,
        );
      }
      update();

      if (syncToCloud) {
        _syncCtrl?.pushEpisodeProgress(
          mediaId: animeId,
          episode: episode,
        );
      }
    });
  }

  Future<void> removeWatchedEpisode(
    String animeId,
    Episode episode,
  ) async {
    if (_isIncognito) return;
    await _synchronizedWrite(animeId, () async {
      final existingAnime = getAnimeById(animeId);
      if (existingAnime == null) return;

      await isar.writeTxn(() async {
        final watched = List<Episode>.from(existingAnime.watchedEpisodes ?? []);
        watched.removeWhere((e) => e.isSameEpisode(episode));
        existingAnime.watchedEpisodes = watched;

        if (existingAnime.currentEpisode != null &&
            existingAnime.currentEpisode!.isSameEpisode(episode)) {
          existingAnime.currentEpisode =
              watched.isNotEmpty ? watched.last : null;
        }

        await isar.offlineMedias.put(existingAnime);
      });
      update();
    });
  }

  Episode? getWatchedEpisode(String anilistId, String episodeNumber,
      {Episode? episode}) {
    final anime = getAnimeById(anilistId);
    if (anime == null) return null;

    if (anime.watchedEpisodes != null) {
      if (episode != null) {
        final bySame = anime.watchedEpisodes!
            .firstWhereOrNull((e) => e.isSameEpisode(episode));
        if (bySame != null) return bySame;
      }
      final byNum = anime.watchedEpisodes!
          .firstWhereOrNull((e) => e.number == episodeNumber);
      if (byNum != null) return byNum;
    }

    final current = anime.currentEpisode;
    if (current != null &&
        ((episode != null && current.isSameEpisode(episode)) ||
            current.number == episodeNumber)) {
      return current;
    }

    return null;
  }

  Future<void> addOrUpdateReadChapter(
    String mangaId,
    Chapter chapter, {
    Source? source,
    bool syncToCloud = true,
  }) async {
    if (_isIncognito) return;
    await _synchronizedWrite(mangaId, () async {
      OfflineMedia? existingManga = getMangaById(mangaId);
      existingManga ??= getNovelById(mangaId);

      if (existingManga == null) {
        Logger.i(
            'Manga with ID: $mangaId not found. Unable to add/update chapter.');
        return;
      }

      if ((chapter.title == null || chapter.title!.isEmpty) &&
          existingManga.chapters != null) {
        final matched = existingManga.chapters!.firstWhereOrNull((c) =>
            (c.link != null && c.link!.isNotEmpty && c.link == chapter.link) ||
            (c.number != null && c.number == chapter.number));
        if (matched != null && matched.title != null && matched.title!.isNotEmpty) {
          chapter.title = matched.title;
        }
      }

      bool isNewChapter = false;
      await isar.writeTxn(() async {
        existingManga!.readChapters ??= [];
        chapter.sourceName = source?.name ??
            chapter.sourceName ??
            sourceController.activeMangaSource.value?.name;
        chapter.lastReadTime = DateTime.now().millisecondsSinceEpoch;

        final index = existingManga.readChapters!
            .indexWhere((c) => c.number == chapter.number);
        existingManga.readChapters =
            List<Chapter>.from(existingManga.readChapters!);
        if (index != -1) {
          existingManga.readChapters![index] = chapter;
          Logger.i(
              'Overwritten chapter: ${chapter.title} for manga ID: $mangaId');
        } else {
          existingManga.readChapters!.add(chapter);
          Logger.i('Added new chapter: ${chapter.title} for manga ID: $mangaId');
          isNewChapter = true;
        }

        existingManga.currentChapter = chapter;

        await isar.offlineMedias.put(existingManga);
      });
      if (isNewChapter) {
        Get.find<StatsTracker>().logRead(
          mangaId,
          existingManga.name ?? 'Unknown',
          0,
          chaptersCompleted: 1,
          type: existingManga.mediaTypeIndex == ItemType.novel.index
              ? 'novel'
              : 'manga',
          poster: existingManga.poster,
          cover: existingManga.cover,
        );
      }
      update();

      if (syncToCloud) {
        _syncCtrl?.pushChapterProgress(
          mediaId: mangaId,
          mediaType: existingManga.mediaTypeIndex == 2 ? 'novel' : 'manga',
          chapter: chapter,
        );
      }
    });
  }

  Future<void> removeReadChapter(
    String mangaId,
    Chapter chapter,
  ) async {
    if (_isIncognito) return;
    await _synchronizedWrite(mangaId, () async {
      OfflineMedia? existingManga = getMangaById(mangaId);
      existingManga ??= getNovelById(mangaId);
      if (existingManga == null) return;

      await isar.writeTxn(() async {
        final read = List<Chapter>.from(existingManga!.readChapters ?? []);
        read.removeWhere((c) =>
            (chapter.link != null &&
                chapter.link!.isNotEmpty &&
                c.link == chapter.link) ||
            (chapter.number != null && c.number == chapter.number));
        existingManga.readChapters = read;

        final current = existingManga.currentChapter;
        if (current != null &&
            ((chapter.link != null &&
                    chapter.link!.isNotEmpty &&
                    current.link == chapter.link) ||
                (chapter.number != null && current.number == chapter.number))) {
          existingManga.currentChapter = read.isNotEmpty ? read.last : null;
        }

        await isar.offlineMedias.put(existingManga);
      });
      update();
    });
  }

  Chapter? getReadChapter(String anilistId, double number) {
    final manga = getMangaById(anilistId) ?? getNovelById(anilistId);
    if (manga?.readChapters == null) return null;

    return manga!.readChapters!.firstWhereOrNull((c) => c.number == number);
  }

  Future<void> addOrUpdateNovelChapter(String novelId, Chapter chapter) async {
    if (_isIncognito) return;
    final existingNovel = getNovelById(novelId);
    if (existingNovel == null) {
      Logger.i(
          'Novel with ID: $novelId not found. Unable to add/update chapter.');
      return;
    }

    await isar.writeTxn(() async {
      existingNovel.readChapters ??= [];
      chapter.sourceName = sourceController.activeNovelSource.value?.name;
      chapter.lastReadTime = DateTime.now().millisecondsSinceEpoch;

      final index = existingNovel.readChapters!
          .indexWhere((c) => c.number == chapter.number);
      existingNovel.readChapters =
          List<Chapter>.from(existingNovel.readChapters!);
      if (index != -1) {
        existingNovel.readChapters![index] = chapter;
        Logger.i(
            'Overwritten chapter: ${chapter.title} for novel ID: $novelId');
      } else {
        existingNovel.readChapters!.add(chapter);
        Logger.i('Added new chapter: ${chapter.title} for novel ID: $novelId');
      }

      existingNovel.currentChapter = chapter;

      await isar.offlineMedias.put(existingNovel);
    });
  }

  Future<Chapter?> getReadNovelChapter(String novelId, double number) async {
    final novel = getNovelById(novelId);
    if (novel?.readChapters == null) return null;

    return novel!.readChapters!.firstWhereOrNull((c) => c.number == number);
  }

  Future<List<OfflineMedia>> getNovelsFromCustomList(String listName) async {
    return await getMediaFromCustomList(listName);
  }

  Future<double> getNovelReadingProgress(String novelId) async {
    final novel = getNovelById(novelId);
    if (novel?.chapters == null || novel!.chapters!.isEmpty) {
      return 0.0;
    }

    final totalChapters = novel.chapters!.length;
    final readChapters = novel.readChapters?.length ?? 0;

    return readChapters / totalChapters;
  }

  Future<Chapter?> getLatestReadNovelChapter(String novelId) async {
    final novel = getNovelById(novelId);
    if (novel?.readChapters == null || novel!.readChapters!.isEmpty) {
      return null;
    }

    final sorted = List<Chapter>.from(novel.readChapters!);
    sorted.sort((a, b) => (b.lastReadTime ?? 0).compareTo(a.lastReadTime ?? 0));

    return sorted.first;
  }

  Future<void> markNovelChapterAsRead(
      String novelId, double chapterNumber) async {
    final novel = getNovelById(novelId);
    if (novel == null) return;

    await isar.writeTxn(() async {
      novel.readChapters ??= [];

      final existingIndex =
          novel.readChapters!.indexWhere((c) => c.number == chapterNumber);
      novel.readChapters = List<Chapter>.from(novel.readChapters!);

      if (existingIndex != -1) {
        novel.readChapters![existingIndex].lastReadTime =
            DateTime.now().millisecondsSinceEpoch;
      } else {
        final readChapter = Chapter(
          number: chapterNumber,
          lastReadTime: DateTime.now().millisecondsSinceEpoch,
          sourceName: sourceController.activeNovelSource.value?.name,
        );

        novel.readChapters!.add(readChapter);
      }

      await isar.offlineMedias.put(novel);
      Logger.i(
          'Marked chapter $chapterNumber as read for novel: ${novel.name}');
    });
  }

  Future<Chapter?> getNextUnreadNovelChapter(String novelId) async {
    final novel = getNovelById(novelId);
    if (novel?.chapters == null || novel!.chapters!.isEmpty) {
      return null;
    }

    final readChapterNumbers =
        novel.readChapters?.map((c) => c.number).toSet() ?? <double>{};

    for (final chapter in novel.chapters!) {
      if (!readChapterNumbers.contains(chapter.number)) {
        return chapter;
      }
    }

    return null;
  }

  Future<bool> isNovelChapterRead(String novelId, double chapterNumber) async {
    final novel = getNovelById(novelId);
    if (novel?.readChapters == null) return false;

    return novel!.readChapters!
        .any((chapter) => chapter.number == chapterNumber);
  }

  Future<Map<String, dynamic>> getNovelStats() async {
    final allNovels =
        await isar.offlineMedias.filter().mediaTypeIndexEqualTo(2).findAll();

    int completedNovels = 0;
    int readingNovels = 0;

    for (final novel in allNovels) {
      if (novel.chapters == null || novel.chapters!.isEmpty) continue;

      final totalChapters = novel.chapters!.length;
      final readChapters = novel.readChapters?.length ?? 0;

      if (readChapters >= totalChapters) {
        completedNovels++;
      } else if (readChapters > 0) {
        readingNovels++;
      }
    }

    final totalNovels = allNovels.length;

    return {
      'total': totalNovels,
      'completed': completedNovels,
      'reading': readingNovels,
      'planToRead': totalNovels - completedNovels - readingNovels,
    };
  }

  OfflineMedia _createOfflineMedia(
    Media original,
    List<Chapter>? chapters,
    List<Episode>? episodes,
    Chapter? currentChapter,
    Episode? currentEpisode,
  ) {
    final handler = Get.find<ServiceHandler>();
    final validEnglish = (original.englishTitle != null &&
            original.englishTitle!.isNotEmpty &&
            original.englishTitle != '?')
        ? original.englishTitle!
        : (original.title.isNotEmpty &&
                original.title != '?' &&
                original.title != 'Unknown Title')
            ? original.title
            : (original.romajiTitle.isNotEmpty &&
                    original.romajiTitle != '?' &&
                    original.romajiTitle != 'Unknown Title'
                ? original.romajiTitle
                : '?');

    final validRomaji = (original.romajiTitle.isNotEmpty &&
            original.romajiTitle != '?' &&
            original.romajiTitle != 'Unknown Title')
        ? original.romajiTitle
        : validEnglish;

    final validNative = (original.nativeTitle != null &&
            original.nativeTitle!.isNotEmpty &&
            original.nativeTitle != '?')
        ? original.nativeTitle!
        : validRomaji;

    return OfflineMedia(
      mediaId: original.id,
      idMal: original.idMal,
      jname: validRomaji,
      name: original.title.isNotEmpty && original.title != '?' ? original.title : validEnglish,
      english: validEnglish,
      japanese: validNative,
      description: original.description,
      poster: original.poster,
      cover: original.cover,
      totalEpisodes: original.totalEpisodes,
      type: original.type,
      season: original.season,
      premiered: original.premiered,
      duration: original.duration,
      status: original.status,
      rating: original.rating,
      popularity: original.popularity,
      format: original.format,
      aired: original.aired,
      totalChapters: original.totalChapters,
      genres: original.genres,
      studios: original.studios,
      chapters: chapters,
      episodes: episodes,
      currentEpisode: currentEpisode,
      currentChapter: currentChapter,
      watchedEpisodes: [],
      readChapters: [],
      serviceIndex: LocalLibraryPaths.isLocalMediaId(original.id)
          ? ServicesType.offline.index
          : handler.serviceType.value.index,
      mediaTypeIndex: original.mediaType.index,
    );
  }

  Future<void> clearCache() async {
    await isar.writeTxn(() async {
      await isar.offlineMedias.clear();
      await isar.customLists.clear();
    });

    Logger.i('Cache cleared successfully');
  }

  List<CustomListData> getEditableCustomListData(
      {required ItemType mediaType}) {
    final lists = isar.customLists
        .filter()
        .mediaTypeIndexEqualTo(mediaType.index)
        .findAllSync();

    return lists.map((list) {
      final mediaIds = list.mediaIds ?? [];

      if (mediaIds.isEmpty) {
        return CustomListData(listName: list.listName ?? '', listData: []);
      }

      final mediaItems = isar.offlineMedias
          .filter()
          .anyOf(
            mediaIds,
            (q, String id) => q
                .mediaIdEqualTo(id)
                .and()
                .mediaTypeIndexEqualTo(mediaType.index),
          )
          .findAllSync();

      return CustomListData(
        listName: list.listName ?? '',
        listData: mediaItems,
      );
    }).toList();
  }

  Future<void> applyCustomListChanges(
    List<CustomListData> updatedLists, {
    required ItemType mediaType,
  }) async {
    final existingLists = await getCustomListsByType(mediaType);

    await isar.writeTxn(() async {
      for (var existingList in existingLists) {
        await isar.customLists.delete(existingList.id);
      }

      for (var updatedListData in updatedLists) {
        await isar.customLists.put(CustomList(
          listName: updatedListData.listName,
          mediaIds: updatedListData.listData
              .map((media) => media.mediaId ?? '')
              .where((id) => id.isNotEmpty)
              .toList(),
          mediaTypeIndex: mediaType.index,
        ));
      }
    });

    Logger.i('Applied custom list changes for ${mediaType.name}');
  }
}

class CustomListData {
  String listName;
  List<OfflineMedia> listData;

  CustomListData({required this.listData, required this.listName});
}
