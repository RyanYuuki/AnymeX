import 'dart:convert';

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
import 'package:anymex/controllers/track/track_binding.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class TrackBindingController extends GetxController {
  final Map<String, List<TrackBinding>> _cache = {};

  final RxInt bindingsVersion = 0.obs;

  List<TrackBinding> getBindingsFor(String mediaId) {
    if (_cache.containsKey(mediaId)) {
      return List.unmodifiable(_cache[mediaId]!);
    }
    final raw = DynamicKeys.trackBindings.get<String>(mediaId, '[]');
    final list = <TrackBinding>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final entry in decoded) {
        if (entry is Map) {
          list.add(TrackBinding.fromJson(
              Map<String, dynamic>.from(entry)));
        }
      }
    } catch (e) {
      Logger.e('TrackBinding decode failed for $mediaId: $e');
    }
    _cache[mediaId] = list;
    return List.unmodifiable(list);
  }

  bool hasAnyBinding(String mediaId) => getBindingsFor(mediaId).isNotEmpty;

  int bindingCount(String mediaId) => getBindingsFor(mediaId).length;

  static bool hasBindingSafe(String mediaId) =>
      Get.isRegistered<TrackBindingController>() &&
      Get.find<TrackBindingController>().hasAnyBinding(mediaId);

  static String bindingKeyForMedia(Media media) {
    if (media.serviceType == ServicesType.extensions ||
        LocalLibraryPaths.isLocalMediaId(media.id)) {
      return media.id;
    }
    return '${media.serviceType.name}::${media.id}';
  }

  static Tracker? trackerForService(ServicesType serviceType) =>
      switch (serviceType) {
        ServicesType.anilist => Tracker.anilist,
        ServicesType.mal => Tracker.mal,
        ServicesType.simkl => Tracker.simkl,
        ServicesType.trakt => null,
        ServicesType.mangabaka => null,
        ServicesType.mangaupdates => null,
        ServicesType.kitsu => null,
        ServicesType.extensions => null,
        ServicesType.offline => null,
      };

  static bool hasBindingForMedia(Media media) =>
      hasBindingSafe(bindingKeyForMedia(media));

  /// Returns known tracker remote IDs directly from [media]'s origin metadata.
  Map<Tracker, String> knownRemoteIdsForMedia(Media media) {
    if (media.serviceType == ServicesType.extensions ||
        LocalLibraryPaths.isLocalMediaId(media.id)) {
      return const {};
    }
    final map = <Tracker, String>{};
    final id = media.id.trim();
    final idMal = media.idMal.trim();
    switch (media.serviceType) {
      case ServicesType.anilist:
        if (id.isNotEmpty && id != '0') map[Tracker.anilist] = id;
        if (idMal.isNotEmpty && idMal != '0') map[Tracker.mal] = idMal;
        break;
      case ServicesType.mal:
        if (id.isNotEmpty && id != '0') map[Tracker.mal] = id;
        break;
      case ServicesType.simkl:
        if (id.isNotEmpty && id != '0') map[Tracker.simkl] = id;
        if (idMal.isNotEmpty && idMal != '0') map[Tracker.mal] = idMal;
        break;
      case ServicesType.mangabaka:
        if (idMal.isNotEmpty && idMal != '0') map[Tracker.mal] = idMal;
        break;
      case ServicesType.trakt:
      case ServicesType.mangaupdates:
      case ServicesType.kitsu:
        break;
      case ServicesType.extensions:
      case ServicesType.offline:
        break;
    }
    return map;
  }

  /// Auto-binds any tracker whose list already contains [originMedia] based on
  /// its origin service ID or `idMal`, without requiring a manual search.
  void seedOriginBindings(Media originMedia) {
    if (originMedia.serviceType == ServicesType.extensions ||
        LocalLibraryPaths.isLocalMediaId(originMedia.id)) {
      return;
    }
    final key = bindingKeyForMedia(originMedia);
    final isAnime = originMedia.mediaType == ItemType.anime;
    final current = List<TrackBinding>.from(getBindingsFor(key));
    final known = knownRemoteIdsForMedia(originMedia);
    var changed = false;

    for (final entry in known.entries) {
      final tracker = entry.key;
      final remoteId = entry.value;
      if (!isLoggedIn(tracker)) continue;
      if (current.any((b) => b.trackerId == tracker.index)) continue;

      final service = _online(tracker);
      final list = isAnime ? service.animeList : service.mangaList;
      TrackedMedia? existing;
      for (final item in list) {
        if (item.id == remoteId ||
            item.mediaListId == remoteId ||
            (originMedia.idMal.isNotEmpty &&
                originMedia.idMal != '0' &&
                item.idMal == originMedia.idMal)) {
          existing = item;
          break;
        }
      }
      if (existing == null) continue;

      current.add(TrackBinding(
        trackerId: tracker.index,
        remoteId: remoteId,
        title: existing.title ?? originMedia.title,
        poster: existing.poster ?? originMedia.poster,
        totalEpisodes: existing.totalEpisodes ?? originMedia.totalEpisodes,
        isAnime: isAnime,
        progress: int.tryParse(existing.episodeCount ?? '') ?? 0,
        status: (existing.watchingStatus?.isNotEmpty ?? false)
            ? existing.watchingStatus!
            : 'CURRENT',
        score: double.tryParse(existing.score ?? ''),
        private: existing.isPrivate ?? false,
      ));
      changed = true;
    }

    if (changed) {
      _cache[key] = current;
      _persist(key, current);
      bindingsVersion.value++;
    }
  }

  /// Resolves whether playback/reading should push progress to online trackers.
  /// Extension and local media use explicit [TrackBindingController] bindings,
  /// independent of the active top-level service tab.
  static Future<bool?> resolveShouldTrack({
    required Media media,
    BuildContext? context,
    bool bypassSaved = false,
    bool requireOnlineAuth = true,
    Future<bool?> Function(BuildContext context, String dbId)? askDialog,
  }) async {
    if (media.serviceType == ServicesType.extensions ||
        LocalLibraryPaths.isLocalMediaId(media.id)) {
      return hasBindingSafe(bindingKeyForMedia(media));
    }

    if (requireOnlineAuth) {
      final auth = Get.find<ServiceHandler>();
      if (!auth.isLoggedIn.value ||
          auth.serviceType.value == ServicesType.extensions) {
        return false;
      }
    }

    final dbId = '${media.id}_${media.serviceType.name}_${media.type}';
    final savedTracking = DynamicKeys.trackingPermission.get<bool?>(dbId);
    if (savedTracking != null && !bypassSaved) {
      return savedTracking;
    }

    if (General.shouldAskForTrack.get(true) == false) {
      return true;
    }

    if (context != null && askDialog != null) {
      return await askDialog(context, dbId);
    }

    return true;
  }

  Future<void> bind(String mediaId, TrackBinding binding) async {
    final list = getBindingsFor(mediaId)
        .where((b) => b.trackerId != binding.trackerId)
        .toList();
    list.add(binding);
    _cache[mediaId] = list;
    _persist(mediaId, list);
    bindingsVersion.value++;
  }

  Future<void> unbind(String mediaId, int trackerId) async {
    final list =
        getBindingsFor(mediaId).where((b) => b.trackerId != trackerId).toList();
    _cache[mediaId] = list;
    _persist(mediaId, list);
    bindingsVersion.value++;
  }

  void _persist(String mediaId, List<TrackBinding> list) {
    DynamicKeys.trackBindings.set<String>(
      mediaId,
      jsonEncode(list.map((b) => b.toJson()).toList()),
    );
  }

  OnlineService _online(Tracker t) {
    switch (t) {
      case Tracker.anilist:
        return Get.find<AnilistData>();
      case Tracker.mal:
        return Get.find<MalService>();
      case Tracker.simkl:
        return Get.find<SimklService>();
    }
  }

  bool isLoggedIn(Tracker t) => _online(t).isLoggedIn.value;

  List<Tracker> loggedInTrackers() =>
      Tracker.values.where(isLoggedIn).toList();

  Future<List<Media>> searchOn(Tracker t, SearchParams params) {
    if (params.args is! bool) {
      params = SearchParams(
        query: params.query,
        isManga: params.isManga,
        filters: params.filters,
        args: false,
        page: params.page,
      );
    }
    switch (t) {
      case Tracker.anilist:
        return Get.find<AnilistData>().search(params);
      case Tracker.mal:
        return Get.find<MalService>().search(params);
      case Tracker.simkl:
        return Get.find<SimklService>().search(params);
    }
  }

  Future<List<Media>> searchOnSimkl(
    String query, {
    SimklSearchCategory category = SimklSearchCategory.anime,
    int page = 1,
  }) {
    return Get.find<SimklService>().searchByCategory(query, category, page: page);
  }

  Future<void> pushProgress(
    String mediaId,
    int progress, {
    required bool isAnime,
    String? status,
    int? season,
    bool canMarkComplete = false,
    bool hasNextItem = false,
    String? mediaStatus,
    Tracker? excludeTracker,
  }) async {
    final bindings = getBindingsFor(mediaId);
    if (bindings.isEmpty) return;

    final autoCompleteEnabled = isAutoSwitchToCompleteEnabled();

    await Future.wait(bindings.map((b) async {
      final tracker = b.tracker;
      if (excludeTracker != null && tracker == excludeTracker) return;
      final service = _online(tracker);
      if (!service.isLoggedIn.value) return;
      try {
        final reachedEnd = autoCompleteEnabled &&
            (status == 'COMPLETED' ||
                hasReachedFinalMediaProgress(
                  progress: progress,
                  totalCountRaw: b.totalEpisodes,
                  mediaStatus: mediaStatus,
                  hasNextItem: hasNextItem,
                  canMarkComplete: canMarkComplete,
                ));
        final targetStatus = reachedEnd
            ? 'COMPLETED'
            : (b.status == 'REPEATING'
                ? 'REPEATING'
                : (status == 'COMPLETED' ? b.status : (status ?? b.status)));
        await service.updateListEntry(UpdateListEntryParams(
          listId: b.remoteId,
          progress: progress,
          status: targetStatus,
          isAnime: isAnime,
          season: season,
        ));
        b.progress = progress;
        b.status = targetStatus;
      } catch (e) {
        Logger.e('Track sync failed for ${tracker.label} ($mediaId): $e');
      }
    }));

    _persist(mediaId, bindings);
  }

  Future<void> pushExtraBindings(
    Media media,
    int progress, {
    required bool isAnime,
    String? status,
    int? season,
    bool canMarkComplete = false,
    bool hasNextItem = false,
    String? mediaStatus,
  }) async {
    if (progress <= 0) return;
    final key = bindingKeyForMedia(media);
    if (!hasAnyBinding(key)) return;
    await pushProgress(
      key,
      progress,
      isAnime: isAnime,
      status: status,
      season: season,
      canMarkComplete: canMarkComplete,
      hasNextItem: hasNextItem,
      mediaStatus: mediaStatus,
      excludeTracker: trackerForService(media.serviceType),
    );
  }

  TrackBinding bindingFromSearchResult(
    Tracker tracker,
    Media result, {
    required bool isAnime,
  }) {
    final service = _online(tracker);
    final list = isAnime ? service.animeList : service.mangaList;

    TrackedMedia? existing;
    try {
      existing = list.firstWhere(
        (t) =>
            t.id == result.id ||
            t.mediaListId == result.id ||
            (result.idMal.isNotEmpty &&
                result.idMal != '0' &&
                t.idMal == result.idMal),
      );
    } catch (_) {
      existing = null;
    }

    return TrackBinding(
      trackerId: tracker.index,
      remoteId: result.id,
      title: result.title,
      poster: result.poster,
      totalEpisodes: result.totalEpisodes,
      isAnime: isAnime,
      progress: int.tryParse(existing?.episodeCount ?? '') ?? 0,
      status: (existing?.watchingStatus?.isNotEmpty ?? false)
          ? existing!.watchingStatus!
          : 'CURRENT',
      score: double.tryParse(existing?.score ?? ''),
      private: existing?.isPrivate ?? false,
    );
  }

  Future<void> updateBindingFields(
    String mediaId,
    TrackBinding binding, {
    int? progress,
    String? status,
    double? score,
    bool? isPrivate,
    DateTime? completedAt,
  }) async {
    final newProgress = progress ?? binding.progress;
    final newStatus = status ?? binding.status;
    final newScore = score ?? binding.score;
    final newPrivate = isPrivate ?? binding.private;

    final service = _online(binding.tracker);
    if (service.isLoggedIn.value) {
      try {
        await service.updateListEntry(UpdateListEntryParams(
          listId: binding.remoteId,
          progress: newProgress,
          status: newStatus,
          score: newScore,
          isAnime: binding.isAnime,
          isPrivate: newPrivate,
          completedAt: completedAt,
        ));
      } catch (e) {
        Logger.e(
            'Track remote update failed for ${binding.tracker.label} ($mediaId): $e — keeping local update only');
      }
    }

    binding.progress = newProgress;
    binding.status = newStatus;
    binding.score = newScore;
    binding.private = newPrivate;

    final list = getBindingsFor(mediaId)
        .where((b) => b.trackerId != binding.trackerId)
        .toList();
    list.add(binding);
    _cache[mediaId] = list;
    _persist(mediaId, list);
    bindingsVersion.value++;
  }
}
