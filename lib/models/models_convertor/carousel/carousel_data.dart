import 'package:anymex/controllers/service_handler/service_handler.dart';

class CarouselData {
  String? id;
  String? title;
  String? romajiTitle;
  String? englishTitle;
  String? poster;
  String? extraData;
  String? userScore;
  String? rating;
  String? source;
  String? args;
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
    this.poster,
    this.extraData,
    this.userScore,
    this.rating,
    this.source,
    this.args,
    required this.servicesType,
    required this.releasing,
    this.anilistUserId,
    this.malUserId,
    this.author,
    this.reason,
  });
}
