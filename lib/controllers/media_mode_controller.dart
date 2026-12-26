import 'dart:async';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/offline_media.dart';

class MediaModeController extends GetxController {
  final rxMode = ItemType.anime.obs;
  ItemType get mode => rxMode.value;
  set mode(ItemType val) => rxMode.value = val;

  final animeHistory = <OfflineMedia>[].obs;
  final mangaHistory = <OfflineMedia>[].obs;
  final novelHistory = <OfflineMedia>[].obs;

  StreamSubscription? _animeSub;
  StreamSubscription? _mangaSub;
  StreamSubscription? _novelSub;

  @override
  void onInit() {
    super.onInit();
    final storage = Get.find<OfflineStorageController>();

    animeHistory.value = storage
        .getAnimeLibrarySync()
        .where((e) => e.hasRequiredHistoryMedia(ItemType.anime))
        .toList()
      ..sort((a, b) => (b.currentEpisode?.lastWatchedTime ?? 0)
          .compareTo(a.currentEpisode?.lastWatchedTime ?? 0));

    mangaHistory.value = storage
        .getMangaLibrarySync()
        .where((e) => e.hasRequiredHistoryMedia(ItemType.manga))
        .toList()
      ..sort((a, b) => (b.currentChapter?.lastReadTime ?? 0)
          .compareTo(a.currentChapter?.lastReadTime ?? 0));

    novelHistory.value = storage
        .getNovelLibrarySync()
        .where((e) => e.hasRequiredHistoryMedia(ItemType.novel))
        .toList()
      ..sort((a, b) => (b.currentChapter?.lastReadTime ?? 0)
          .compareTo(a.currentChapter?.lastReadTime ?? 0));

    _animeSub = storage.watchAnimeLibrary().listen((items) {
      animeHistory.value = items
          .where((e) => e.hasRequiredHistoryMedia(ItemType.anime))
          .toList()
        ..sort((a, b) => (b.currentEpisode?.lastWatchedTime ?? 0)
            .compareTo(a.currentEpisode?.lastWatchedTime ?? 0));
    });

    _mangaSub = storage.watchMangaLibrary().listen((items) {
      mangaHistory.value = items
          .where((e) => e.hasRequiredHistoryMedia(ItemType.manga))
          .toList()
        ..sort((a, b) => (b.currentChapter?.lastReadTime ?? 0)
            .compareTo(a.currentChapter?.lastReadTime ?? 0));
    });

    _novelSub = storage.watchNovelLibrary().listen((items) {
      novelHistory.value = items
          .where((e) => e.hasRequiredHistoryMedia(ItemType.novel))
          .toList()
        ..sort((a, b) => (b.currentChapter?.lastReadTime ?? 0)
            .compareTo(a.currentChapter?.lastReadTime ?? 0));
    });
  }

  @override
  void onClose() {
    _animeSub?.cancel();
    _mangaSub?.cancel();
    _novelSub?.cancel();
    super.onClose();
  }

  bool hasEpisodeReachedWatchedThreshold(
    Episode? episode, {
    int? thresholdPercent,
  }) {
    if (episode == null) return false;
    final totalMs = episode.durationInMilliseconds ?? 0;
    final currentMs = episode.timeStampInMilliseconds ?? 0;
    if (totalMs <= 0 || currentMs <= 0) return false;
    final threshold = thresholdPercent ??
        (Get.isRegistered<Settings>()
            ? Get.find<Settings>().markAsCompleted
            : 90);
    if (threshold <= 0) return false;
    return (currentMs / totalMs) * 100.0 >= threshold;
  }

  bool hasChapterReachedReadThreshold(Chapter chapter) {
    final total = chapter.totalPages ?? 0;
    final page = chapter.pageNumber ?? 0;
    if (total <= 0 || page <= 0) return false;
    final threshold = Get.isRegistered<Settings>()
        ? Get.find<Settings>().markAsCompleted
        : 90;
    if (threshold <= 0) return false;
    return (page / total) * 100.0 >= threshold;
  }

  List<({OfflineMedia media, ItemType type})> continueItemsFor(
      ItemType? scope) {
    final hideWatched = Get.isRegistered<Settings>()
        ? Get.find<Settings>().hideWatchedContinueWatching.value
        : true;
    final items = <({OfflineMedia media, ItemType type, int timestamp})>[];

    if (scope == null || scope == ItemType.anime) {
      for (final media in animeHistory) {
        final ep = media.currentEpisode;
        if (ep != null &&
            (!hideWatched || !hasEpisodeReachedWatchedThreshold(ep))) {
          items.add((
            media: media,
            type: ItemType.anime,
            timestamp: ep.lastWatchedTime ?? 0,
          ));
        }
      }
    }

    if (scope == null || scope == ItemType.manga) {
      for (final media in mangaHistory) {
        final ch = media.currentChapter;
        if (ch != null &&
            (!hideWatched || !hasChapterReachedReadThreshold(ch))) {
          items.add((
            media: media,
            type: ItemType.manga,
            timestamp: ch.lastReadTime ?? 0,
          ));
        }
      }
    }

    if (scope == null || scope == ItemType.novel) {
      for (final media in novelHistory) {
        final ch = media.currentChapter;
        if (ch != null &&
            (!hideWatched || !hasChapterReachedReadThreshold(ch))) {
          items.add((
            media: media,
            type: ItemType.novel,
            timestamp: ch.lastReadTime ?? 0,
          ));
        }
      }
    }

    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items.map((e) => (media: e.media, type: e.type)).toList();
  }

  List<OfflineMedia> get continueWatchingAnime {
    final hideWatched = Get.isRegistered<Settings>()
        ? Get.find<Settings>().hideWatchedContinueWatching.value
        : true;
    return animeHistory.where((e) {
      final ep = e.currentEpisode;
      if (ep == null) return false;
      if (hideWatched && hasEpisodeReachedWatchedThreshold(ep)) {
        return false;
      }
      return true;
    }).toList();
  }

  List<OfflineMedia> get currentHistory {
    switch (mode) {
      case ItemType.anime:
        return animeHistory;
      case ItemType.manga:
        return mangaHistory;
      case ItemType.novel:
        return novelHistory;
    }
  }
}
