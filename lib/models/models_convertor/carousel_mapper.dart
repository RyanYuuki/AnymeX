import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/character.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Media/relation.dart';
import 'package:anymex/models/Media/staff.dart';
import 'package:anymex/models/Media/voice_actor.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';

import 'package:anymex/controllers/source/source_controller.dart';
import 'package:get/get.dart';

extension XMediaMapper on XMedia {
  CarouselData toCarouselData({
    DataVariant variant = DataVariant.extension,
    bool isManga = false,
    String? sourceId,
  }) {
    final sourceController = Get.find<SourceController>();
    final activeSource = isManga
        ? sourceController.activeMangaSource.value
        : sourceController.activeSource.value;
    return CarouselData(
        id: url,
        title: title,
        romajiTitle: title,
        englishTitle: title,
        poster: cover,
        extraData: '??',
        source: sourceId ?? activeSource?.id,
        releasing: false,
        servicesType: ServicesType.extensions);
  }
}

extension OfflineMediaMapper on OfflineMedia {
  CarouselData toCarouselData({
    DataVariant variant = DataVariant.offline,
    bool isManga = false,
  }) {
    return CarouselData(
        id: mediaId,
        title: displayTitle,
        romajiTitle: jname ?? japanese,
        englishTitle: english ?? name,
        nativeTitle: japanese,
        poster: poster,
        cover: cover,
        source: currentChapter?.sourceName ?? currentEpisode?.source,
        servicesType: ServicesType.values[serviceIndex ?? 0],
        extraData:
            (currentChapter?.number ?? currentEpisode?.number ?? 0).toString(),
        releasing: status == "RELEASING");
  }
}

extension RelationMapper on Relation {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.relation, bool isManga = false}) {
    return CarouselData(
      id: id.toString(),
      title: title,
      romajiTitle: title,
      englishTitle: title,
      poster: poster,
      source: type,
      servicesType: ServicesType.anilist,
      args: type,
      extraData: relationType,
      releasing: status == "RELEASING",
    );
  }
}

extension TrackedMediaMapper on TrackedMedia {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.anilist, bool isManga = false}) {
    return CarouselData(
        id: id.toString(),
        title: displayTitle,
        romajiTitle: romajiTitle,
        englishTitle: englishTitle ?? title,
        nativeTitle: nativeTitle,
        poster: poster,
        servicesType: servicesType,
        extraData: formattedProgress,
        userScore: score,
        rating: rating,
        releasing: mediaStatus == "RELEASING");
  }
}

extension MediaMapper on Media {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.regular, bool isManga = false}) {
    return CarouselData(
        id: id.toString(),
        title: displayTitle,
        romajiTitle: romajiTitle,
        englishTitle: englishTitle ?? title,
        nativeTitle: nativeTitle,
        servicesType: serviceType,
        poster: poster,
        cover: cover,
        extraData: rating.toString(),
        releasing: status == "RELEASING");
  }
}

extension CommunityMediaMapper on CommunityMedia {
  CarouselData toCarouselData({bool isManga = false}) {
    return CarouselData(
        id: media.id.toString(),
        title: displayTitle,
        romajiTitle: media.romajiTitle,
        englishTitle: media.englishTitle ?? media.title,
        nativeTitle: media.nativeTitle,
        servicesType: ServicesType.anilist,
        poster: media.poster,
        cover: media.cover,
        extraData: media.rating.toString(),
        releasing: media.status == "RELEASING",
        anilistUserId: anilistUserId,
        malUserId: malUserId,
        author: author,
        reason: reason);
  }
}

extension StaffMapper on Staff {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.staff, bool isManga = false}) {
    return CarouselData(
      id: id?.toString() ?? '',
      title: name ?? '',
      romajiTitle: nativeName ?? (name ?? ''),
      englishTitle: name ?? '',
      poster: image ??
          'https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg',
      servicesType: ServicesType.anilist,
      extraData: role ?? '',
      releasing: false,
    );
  }
}

extension CharacterMapper on Character {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.staff, bool isManga = false}) {
    return CarouselData(
      id: id?.toString() ?? '',
      title: name ?? '',
      romajiTitle: nativeName ?? (name ?? ''),
      englishTitle: name ?? '',
      poster: image ??
          'https://s4.anilist.co/file/anilistcdn/character/large/default.jpg',
      servicesType: ServicesType.anilist,
      extraData: media?.firstOrNull?.title ?? role ?? '',
      releasing: false,
    );
  }
}

extension VoiceActorMapper on VoiceActor {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.staff, bool isManga = false}) {
    return CarouselData(
      id: id?.toString() ?? '',
      title: name ?? '',
      romajiTitle: name ?? '',
      englishTitle: name ?? '',
      poster: image ??
          'https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg',
      servicesType: ServicesType.anilist,
      extraData: language ?? '',
      releasing: false,
    );
  }
}
