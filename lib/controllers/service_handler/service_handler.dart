import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/services/kitsu/kitsu_service.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_service.dart';
import 'package:anymex/controllers/services/mangaupdates/mangaupdates_service.dart';
import 'package:anymex/controllers/services/offline/offline_media_service.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
import 'package:anymex/controllers/services/trakt/trakt_service.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Service/base_service.dart';
import 'package:anymex/models/Service/online_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

enum ServicesType {
  anilist,
  mal,
  simkl,
  trakt,
  mangabaka,
  mangaupdates,
  kitsu,
  extensions,
  offline;

  bool get isMal => this == ServicesType.mal;
  bool get isAL => this == ServicesType.anilist;
  bool get isSimkl => this == ServicesType.simkl;
  bool get isTrakt => this == ServicesType.trakt;
  bool get isMangaBaka => this == ServicesType.mangabaka;
  bool get isMangaUpdates => this == ServicesType.mangaupdates;
  bool get isKitsu => this == ServicesType.kitsu;

  static const commentumServices = <ServicesType>[
    anilist,
    mal,
    simkl,
    trakt,
    mangabaka,
    mangaupdates,
    kitsu,
  ];
  bool get isOffline => this == ServicesType.offline;
  bool get supportsAnime =>
      this != ServicesType.mangabaka && this != ServicesType.mangaupdates;
  bool get supportsManga =>
      this != ServicesType.simkl && this != ServicesType.trakt;
  bool get supportsNovel =>
      this == ServicesType.extensions ||
      this == ServicesType.offline ||
      this == ServicesType.mangabaka ||
      this == ServicesType.mangaupdates ||
      this == ServicesType.anilist ||
      this == ServicesType.kitsu;

  String get displayName {
    switch (this) {
      case ServicesType.anilist:
        return 'AniList';
      case ServicesType.mal:
        return 'MyAnimeList';
      case ServicesType.simkl:
        return 'Simkl';
      case ServicesType.trakt:
        return 'Trakt';
      case ServicesType.mangabaka:
        return 'MangaBaka';
      case ServicesType.mangaupdates:
        return 'MangaUpdates';
      case ServicesType.kitsu:
        return 'Kitsu';
      case ServicesType.extensions:
        return 'Extensions';
      case ServicesType.offline:
        return 'Media';
    }
  }

  String? get iconAsset {
    switch (this) {
      case ServicesType.anilist:
        return 'assets/images/anilist-icon.png';
      case ServicesType.mal:
        return 'assets/images/mal-icon.png';
      case ServicesType.simkl:
        return 'assets/images/simkl-icon.png';
      case ServicesType.trakt:
        return 'assets/images/trakt-icon.png';
      case ServicesType.mangabaka:
        return 'assets/images/mangabaka-icon.png';
      case ServicesType.mangaupdates:
        return 'assets/images/mangaupdates-icon.png';
      case ServicesType.kitsu:
        return 'assets/images/kitsu-icon.png';
      case ServicesType.extensions:
      case ServicesType.offline:
        return null;
    }
  }

  bool get tintIcon => this != ServicesType.mangabaka;

  BaseService get service {
    switch (this) {
      case ServicesType.anilist:
        return Get.find<AnilistData>();
      case ServicesType.mal:
        return Get.find<MalService>();
      case ServicesType.simkl:
        return Get.find<SimklService>();
      case ServicesType.trakt:
        return Get.find<TraktService>();
      case ServicesType.mangabaka:
        return Get.find<MangaBakaService>();
      case ServicesType.mangaupdates:
        return Get.find<MangaUpdatesService>();
      case ServicesType.kitsu:
        return Get.find<KitsuService>();
      case ServicesType.extensions:
        return Get.find<SourceController>();
      case ServicesType.offline:
        return Get.find<OfflineMediaService>();
    }
  }

  OnlineService get onlineService {
    switch (this) {
      case ServicesType.anilist:
        return Get.find<AnilistData>();
      case ServicesType.mal:
        return Get.find<MalService>();
      case ServicesType.simkl:
        return Get.find<SimklService>();
      case ServicesType.trakt:
        return Get.find<TraktService>();
      case ServicesType.mangabaka:
        return Get.find<MangaBakaService>();
      case ServicesType.mangaupdates:
        return Get.find<MangaUpdatesService>();
      case ServicesType.kitsu:
        return Get.find<KitsuService>();
      default:
        return Get.find<AnilistData>();
    }
  }
}

final serviceHandler = Get.find<ServiceHandler>();

class ServiceHandler extends GetxController {
  final serviceType = ServicesType.anilist.obs;
  final anilistService = Get.find<AnilistData>();
  final malService = Get.find<MalService>();
  final simklService = Get.find<SimklService>();
  final traktService = Get.find<TraktService>();
  final mangabakaService = Get.find<MangaBakaService>();
  final mangaupdatesService = Get.find<MangaUpdatesService>();
  final kitsuService = Get.find<KitsuService>();
  final extensionService = Get.find<SourceController>();
  final offlineService = Get.find<OfflineMediaService>();

  BaseService get service {
    switch (serviceType.value) {
      case ServicesType.anilist:
        return anilistService;
      case ServicesType.mal:
        return malService;
      case ServicesType.simkl:
        return simklService;
      case ServicesType.trakt:
        return traktService;
      case ServicesType.mangabaka:
        return mangabakaService;
      case ServicesType.mangaupdates:
        return mangaupdatesService;
      case ServicesType.kitsu:
        return kitsuService;
      case ServicesType.extensions:
        return extensionService;
      case ServicesType.offline:
        return offlineService;
    }
  }

  OnlineService get onlineService {
    switch (serviceType.value) {
      case ServicesType.anilist:
        return anilistService;
      case ServicesType.mal:
        return malService;
      case ServicesType.simkl:
        return simklService;
      case ServicesType.trakt:
        return traktService;
      case ServicesType.mangabaka:
        return mangabakaService;
      case ServicesType.mangaupdates:
        return mangaupdatesService;
      case ServicesType.kitsu:
        return kitsuService;
      default:
        return anilistService;
    }
  }

  OnlineService? get activeOrLoggedInOnlineService {
    if (serviceType.value == ServicesType.offline) {
      return null;
    }
    if (serviceType.value == ServicesType.extensions) {
      if (anilistService.isLoggedIn.value) return anilistService;
      if (malService.isLoggedIn.value) return malService;
      if (simklService.isLoggedIn.value) return simklService;
      return null;
    }
    return onlineService;
  }

  Rx<Profile> get profileData {
    if (serviceType.value == ServicesType.extensions ||
        serviceType.value == ServicesType.offline) {
      final activeService = activeOrLoggedInOnlineService;
      if (activeService != null) {
        return activeService.profileData;
      }
      return Profile(name: 'Guest').obs;
    }
    return onlineService.profileData;
  }

  RxList<TrackedMedia> get animeList => onlineService.animeList;
  RxList<TrackedMedia> get mangaList => onlineService.mangaList;

  Rx<TrackedMedia> get currentMedia => onlineService.currentMedia;

  RxBool get isLoggedIn {
    if (serviceType.value == ServicesType.offline) {
      return false.obs;
    }
    if (serviceType.value == ServicesType.extensions) {
      return (activeOrLoggedInOnlineService != null).obs;
    }
    return onlineService.isLoggedIn;
  }

  // Online Services Method
  Future<void> login(BuildContext context) => onlineService.login(context);
  Future<void> logout() => onlineService.logout();
  Future<void> autoLogin() => Future.wait([
        malService.autoLogin(),
        anilistService.autoLogin(),
        simklService.autoLogin(),
      ]);
  @override
  Future<void> refresh() {
    if (serviceType.value == ServicesType.offline) {
      return offlineService.refresh();
    }
    if (serviceType.value == ServicesType.extensions) {
      return extensionService.fetchHomePage();
    }
    return onlineService.refresh();
  }

  Future<void> updateListEntry(
    UpdateListEntryParams params,
  ) async {
    if (serviceType.value == ServicesType.offline) return;
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    await onlineService.updateListEntry(params);
  }

  RxList<Widget> animeWidgets(BuildContext context) =>
      service.animeWidgets(context);
  RxList<Widget> mangaWidgets(BuildContext context) =>
      service.mangaWidgets(context);
  RxList<Widget> homeWidgets(BuildContext context) =>
      service.homeWidgets(context);

  RxList<Widget> novelWidgets(BuildContext context) =>
      service.novelWidgets(context);

  Source? getSourceForMedia(Media media) {
    if (media.serviceType == ServicesType.extensions) {
      return extensionService.installedNovelExtensions.firstWhere(
        (source) => source.name == media.sourceName,
        orElse: () => extensionService.installedNovelExtensions.first,
      );
    }
    return null;
  }

  @override
  void onInit() {
    super.onInit();
    final idx = ServiceKeys.serviceType
        .get<int>(0)
        .clamp(0, ServicesType.values.length - 1);
    serviceType.value = ServicesType.values[idx];
  }

  @override
  void onReady() {
    super.onReady();
    fetchHomePage();
    if (serviceType.value != ServicesType.offline) {
      autoLogin();
    }
  }

  Future<void> fetchHomePage() => service.fetchHomePage();

  Future<Media> fetchDetails(FetchDetailsParams params) async {
    try {
      if (serviceType.value == ServicesType.extensions ||
          serviceType.value == ServicesType.offline) {
        return await service.fetchDetails(params);
      }
      Media? data = cacheController.getCacheById(params.id, serviceType.value);
      return await (data ?? service.fetchDetails(params));
    } catch (e) {
      Logger.i("Cache Error => $e");
      return service.fetchDetails(params);
    }
  }

  Future<List<Media>?> search(SearchParams params) async =>
      service.search(params);

  void clearState() => service.clearState();

  void changeService(ServicesType type) {
    final wasOffline = serviceType.value == ServicesType.offline;
    ServiceKeys.serviceType.set(type.index);
    serviceType.value = type;
    if (wasOffline && type != ServicesType.offline) {
      autoLogin();
    }
    if (!service.isDataLoaded || type == ServicesType.offline) {
      fetchHomePage();
    }
  }
}

bool isAutoSwitchToCompleteEnabled() =>
    General.autoSwitchToComplete.get<bool>(true);

int? _parsePositiveTotalCount(String? raw) {
  final cleaned = raw?.trim();
  if (cleaned == null ||
      cleaned.isEmpty ||
      cleaned == '?' ||
      cleaned == '??') {
    return null;
  }
  final parsed = int.tryParse(cleaned);
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}

bool hasReachedFinalMediaProgress({
  required int progress,
  String? totalCountRaw,
  String? fallbackTotalCountRaw,
  String? mediaStatus,
  bool hasNextItem = false,
  bool canMarkComplete = true,
  bool ignoreTotalCountComparison = false,
}) {
  if (!canMarkComplete || progress <= 0) return false;

  if (!ignoreTotalCountComparison) {
    final parsedTotal = _parsePositiveTotalCount(totalCountRaw) ??
        _parsePositiveTotalCount(fallbackTotalCountRaw);
    if (parsedTotal != null) {
      return progress >= parsedTotal;
    }
  }

  final upperStatus = (mediaStatus ?? '').trim().toUpperCase();
  final mediaFinished =
      upperStatus == 'COMPLETED' || upperStatus == 'FINISHED';
  return mediaFinished && !hasNextItem;
}

/// Server-side progress already recorded for [mediaId], used to decide
/// whether a new progress value is actually an advance worth pushing.
///
/// The matching entry in [list] wins. [currentMedia] is only trusted when
/// it belongs to [mediaId]: it may hold a different title, or be a
/// `setCurrentMedia` fallback seeded from *local* progress — both make
/// the guard think the tracker is already caught up and silently skip
/// the push that marks the last chapter/episode read, leaving the
/// tracker exactly 1 behind local progress. Returns 0 when no server
/// progress for this media is known, so the push goes through.
int resolveTrackedServerProgress({
  required String mediaId,
  required List<TrackedMedia> list,
  TrackedMedia? currentMedia,
}) {
  int? progressOf(TrackedMedia entry) =>
      int.tryParse(entry.episodeCount ?? '') ?? entry.userProgress;
  // Exact media-id matches win over mediaListId matches: list-entry
  // ids live in a different id space, so a single first-match pass can
  // return another title's progress when the numbers collide.
  for (final entry in list) {
    if (entry.id == mediaId) return progressOf(entry) ?? 0;
  }
  for (final entry in list) {
    if (entry.mediaListId == mediaId) return progressOf(entry) ?? 0;
  }
  final current = currentMedia;
  if (current != null) {
    if (current.id == mediaId) return progressOf(current) ?? 0;
    if (current.mediaListId == mediaId) return progressOf(current) ?? 0;
  }
  return 0;
}

String resolveTrackedListStatus({
  required String? currentListStatus,
  required int progress,
  String? totalCountRaw,
  String? fallbackTotalCountRaw,
  String? mediaStatus,
  bool hasNextItem = false,
  bool canMarkComplete = true,
  bool ignoreTotalCountComparison = false,
}) {
  final isRepeating =
      (currentListStatus ?? '').trim().toUpperCase() == 'REPEATING';
  final autoComplete = isAutoSwitchToCompleteEnabled() &&
      hasReachedFinalMediaProgress(
        progress: progress,
        totalCountRaw: totalCountRaw,
        fallbackTotalCountRaw: fallbackTotalCountRaw,
        mediaStatus: mediaStatus,
        hasNextItem: hasNextItem,
        canMarkComplete: canMarkComplete,
        ignoreTotalCountComparison: ignoreTotalCountComparison,
      );
  if (autoComplete) return 'COMPLETED';
  return isRepeating ? 'REPEATING' : 'CURRENT';
}
