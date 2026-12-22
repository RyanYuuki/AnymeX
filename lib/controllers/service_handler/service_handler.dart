import 'package:anymex/controllers/cacher/cache_controller.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/services/mal/mal_service.dart';
import 'package:anymex/controllers/services/mangabaka/mangabaka_service.dart';
import 'package:anymex/controllers/services/offline/offline_media_service.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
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
  mangabaka,
  extensions,
  offline;

  bool get isMal => this == ServicesType.mal;
  bool get isAL => this == ServicesType.anilist;
  bool get isSimkl => this == ServicesType.simkl;
  bool get isMangaBaka => this == ServicesType.mangabaka;
  bool get isOffline => this == ServicesType.offline;
  bool get supportsAnime => this != ServicesType.mangabaka;
  bool get supportsManga => this != ServicesType.simkl;
  bool get supportsNovel =>
      this == ServicesType.extensions ||
      this == ServicesType.offline ||
      this == ServicesType.mangabaka ||
      this == ServicesType.anilist;

  BaseService get service {
    switch (this) {
      case ServicesType.anilist:
        return Get.find<AnilistData>();
      case ServicesType.mal:
        return Get.find<MalService>();
      case ServicesType.simkl:
        return Get.find<SimklService>();
      case ServicesType.mangabaka:
        return Get.find<MangaBakaService>();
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
      case ServicesType.mangabaka:
        return Get.find<MangaBakaService>();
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
  final mangabakaService = Get.find<MangaBakaService>();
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
      case ServicesType.mangabaka:
        return mangabakaService;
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
      case ServicesType.mangabaka:
        return mangabakaService;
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
