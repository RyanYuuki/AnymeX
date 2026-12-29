import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ListCapabilities {
  static const List<String> allStatuses = [
    'PLANNING',
    'CURRENT',
    'COMPLETED',
    'REPEATING',
    'PAUSED',
    'DROPPED',
  ];

  final bool progress;
  final bool score;
  final bool dates;
  final bool isPrivate;
  final bool tags;
  final bool customLists;
  final bool season;
  final bool repeat;
  final bool notes;
  final List<String> statuses;

  const ListCapabilities({
    this.progress = true,
    this.score = true,
    this.dates = false,
    this.isPrivate = false,
    this.tags = false,
    this.customLists = false,
    this.season = false,
    this.repeat = false,
    this.notes = false,
    this.statuses = allStatuses,
  });
}

abstract class OnlineService {
  ListCapabilities get listCapabilities => const ListCapabilities();
  RxList<TrackedMedia> get animeList;
  RxList<TrackedMedia> get mangaList;
  Rx<TrackedMedia> get currentMedia;
  RxBool get isLoggedIn;
  Rx<Profile> get profileData;

  Future<void> autoLogin();
  Future<void> login(BuildContext context);
  Future<void> logout();
  Future<void> refresh();
  void setCurrentMedia(String id, {bool isManga = false});
  Future<void> updateListEntry(UpdateListEntryParams params);
  Future<void> deleteListEntry(String listId, {bool isAnime = true});
}
