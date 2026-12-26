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
        progress: currentChapter?.number?.toInt() ??
            int.tryParse(currentEpisode?.number ?? ''),
        totalCount: int.tryParse(totalEpisodes ?? ''),
        mediaFormat: format,
        mediaStatus: status,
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
    final parsedCurrent = userProgress ?? int.tryParse(episodeCount ?? '');
    final parsedReleased = int.tryParse(releasedEpisodes ?? '') ??
        (nextAiringEpisode != null ? (nextAiringEpisode!.episode - 1) : null);
    final parsedTotal =
        int.tryParse(totalEpisodes ?? '') ?? int.tryParse(chapterCount ?? '');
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
        progress: parsedCurrent,
        releasedCount: (parsedReleased != null && parsedReleased > 0)
            ? parsedReleased
            : null,
        totalCount: (parsedTotal != null && parsedTotal > 0) ? parsedTotal : null,
        mediaFormat: format,
        mediaStatus: mediaStatus,
        releasing: mediaStatus == "RELEASING");
  }
}

extension MediaMapper on Media {
  CarouselData toCarouselData(
      {DataVariant variant = DataVariant.regular, bool isManga = false}) {
    final parsedTotal =
        int.tryParse(totalEpisodes) ?? int.tryParse(totalChapters ?? '');
    final parsedReleased =
        nextAiringEpisode != null ? (nextAiringEpisode!.episode - 1) : null;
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
        rating: rating.toString(),
        releasedCount: (parsedReleased != null && parsedReleased > 0)
            ? parsedReleased
            : null,
        totalCount: (parsedTotal != null && parsedTotal > 0) ? parsedTotal : null,
        mediaFormat: format,
        mediaStatus: status,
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
