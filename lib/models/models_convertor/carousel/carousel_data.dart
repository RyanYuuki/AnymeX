import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:get/get.dart';

class CarouselData {
  String? id;
  String? title;
  String? romajiTitle;
  String? englishTitle;
  String? nativeTitle;
  String? poster;
  String? extraData;
  String? userScore;
  String? rating;
  String? source;
  String? args;
  String? episodeCount;
  String? progress;
  ServicesType servicesType;
  bool releasing;

  int? anilistUserId;
  int? malUserId;
  String? author;
  String? reason;

  CarouselData({
    this.id,
    this.title,
    this.romajiTitle,
    this.englishTitle,
    this.nativeTitle,
    this.poster,
    this.extraData,
    this.userScore,
    this.rating,
    this.source,
    this.args,
    this.episodeCount,
    this.progress,
    required this.servicesType,
    required this.releasing,
    this.anilistUserId,
    this.malUserId,
    this.author,
    this.reason,
  });

  String get displayTitle {
    if (Get.isRegistered<Settings>()) {
      final settings = Get.find<Settings>();
      final overrideLang = settings.titleLanguageOverride.value.toUpperCase();
      if (overrideLang == 'ROMAJI' &&
          romajiTitle != null &&
          romajiTitle!.trim().isNotEmpty &&
          romajiTitle != '?' &&
          romajiTitle != '??') {
        return romajiTitle!;
      } else if (overrideLang == 'NATIVE' &&
          nativeTitle != null &&
          nativeTitle!.trim().isNotEmpty &&
          nativeTitle != '?' &&
          nativeTitle != '??') {
        return nativeTitle!;
      } else if (overrideLang == 'ENGLISH' &&
          englishTitle != null &&
          englishTitle!.trim().isNotEmpty &&
          englishTitle != '?' &&
          englishTitle != '??') {
        return englishTitle!;
      }
      if (settings.useAlternateTitle.value &&
          romajiTitle != null &&
          romajiTitle!.trim().isNotEmpty &&
          romajiTitle != '?' &&
          romajiTitle != '??') {
        return romajiTitle!;
      }
    }
    return title ?? englishTitle ?? romajiTitle ?? '?';
  }

  CarouselData withDisplayTitle() {
    final resolved = displayTitle;
    if (resolved == title) return this;
    return CarouselData(
      id: id,
      title: resolved,
      romajiTitle: romajiTitle,
      englishTitle: englishTitle,
      nativeTitle: nativeTitle,
      poster: poster,
      extraData: extraData,
      userScore: userScore,
      rating: rating,
      source: source,
      args: args,
      episodeCount: episodeCount,
      progress: progress,
      servicesType: servicesType,
      releasing: releasing,
      anilistUserId: anilistUserId,
      malUserId: malUserId,
      author: author,
      reason: reason,
    );
  }
}
