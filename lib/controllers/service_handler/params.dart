import 'package:anymex_extension_runtime_bridge/Models/Source.dart';

class SearchParams {
  String query;
  bool isManga;
  Map<String, dynamic>? filters;
  dynamic args;
  int page;

  SearchParams({
    required this.query,
    this.isManga = false,
    this.filters,
    this.args,
    this.page = 1,
  });
}

class FetchDetailsParams {
  dynamic id;
  ItemType? type;

  FetchDetailsParams({
    required this.id,
    this.type = ItemType.anime,
  });
}

class UpdateListEntryParams {
  String listId;
  List<String>? syncIds;

  /// Normalized 0-100 score. Each service converts it to its own format
  /// (MAL/Simkl expect 1-10, AniList uses the user's score format).
  double? score;
  String? status;
  int? progress;
  bool isAnime;
  DateTime? startedAt;
  DateTime? completedAt;
  bool? isPrivate;
  int? season;
  List<String>? listTags;
  List<String>? customLists;
  int? repeat;
  String? notes;

  /// Whether a successful update should also be mirrored to other connected
  /// services. Set to false when this update is itself a cross-service sync.
  bool crossSync;

  UpdateListEntryParams({
    required this.listId,
    this.syncIds,
    this.score,
    this.status,
    this.progress,
    this.isAnime = true,
    this.startedAt,
    this.completedAt,
    this.isPrivate,
    this.season,
    this.listTags,
    this.customLists,
    this.repeat,
    this.notes,
    this.crossSync = true,
  });
}
