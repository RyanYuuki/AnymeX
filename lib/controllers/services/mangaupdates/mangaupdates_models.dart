import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';

class MangaUpdatesModels {
  static const int listReading = 0;
  static const int listWish = 1;
  static const int listComplete = 2;
  static const int listUnfinished = 3;
  static const int listOnHold = 4;

  static int statusToListId(String? status) {
    switch ((status ?? '').toUpperCase()) {
      case 'CURRENT':
      case 'READING':
      case 'WATCHING':
      case 'REPEATING':
      case 'REREADING':
        return listReading;
      case 'COMPLETED':
        return listComplete;
      case 'DROPPED':
        return listUnfinished;
      case 'PAUSED':
      case 'ON_HOLD':
        return listOnHold;
      case 'PLANNING':
      default:
        return listWish;
    }
  }

  static String listIdToStatus(int listId) {
    switch (listId) {
      case listReading:
        return 'CURRENT';
      case listComplete:
        return 'COMPLETED';
      case listUnfinished:
        return 'DROPPED';
      case listOnHold:
        return 'PAUSED';
      case listWish:
      default:
        return 'PLANNING';
    }
  }

  static String extractImage(Map<String, dynamic>? image) {
    if (image == null) return '';
    final url = image['url'] as Map<String, dynamic>?;
    if (url == null) return '';
    return url['original']?.toString() ?? url['thumb']?.toString() ?? '';
  }

  static String formatRating(dynamic rawRating) {
    if (rawRating == null) return '0.0';
    final parsed = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating.toString());
    if (parsed == null || parsed <= 0) return '0.0';
    return parsed.toStringAsFixed(1);
  }

  static String mapSeriesStatus(String? rawStatus) {
    final lower = (rawStatus ?? '').toLowerCase();
    if (lower.contains('complete')) return 'FINISHED';
    if (lower.contains('hiatus')) return 'HIATUS';
    if (lower.contains('cancel') || lower.contains('discontinu')) {
      return 'CANCELLED';
    }
    if (lower.contains('ongoing')) return 'RELEASING';
    return 'UNKNOWN';
  }

  static ItemType mediaTypeFromRaw(String? rawType) {
    if ((rawType ?? '').toLowerCase() == 'novel') return ItemType.novel;
    return ItemType.manga;
  }

  static Media seriesToMedia(Map<String, dynamic> json) {
    final record = (json['record'] as Map<String, dynamic>?) ?? json;
    final id = record['series_id']?.toString() ?? '';
    final title = record['title']?.toString().trim() ?? 'Unknown';
    final rawType = record['type']?.toString();
    final itemType = mediaTypeFromRaw(rawType);
    final imageUrl = extractImage(record['image'] as Map<String, dynamic>?);
    final genres = (record['genres'] as List<dynamic>?)
            ?.map((e) => e is Map ? (e['genre']?.toString() ?? '') : e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [];
    final authors = (record['authors'] as List<dynamic>?)
            ?.map((e) => e is Map ? (e['name']?.toString() ?? '') : e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [];
    final latestChapter = record['latest_chapter']?.toString() ?? '?';
    final year = record['year']?.toString() ?? '';

    return Media(
      id: id,
      title: title,
      romajiTitle: title,
      description: record['description']?.toString() ?? '',
      poster: imageUrl,
      cover: imageUrl,
      totalChapters: latestChapter,
      totalEpisodes: latestChapter,
      rating: formatRating(record['bayesian_rating']),
      status: mapSeriesStatus(record['status']?.toString()),
      format: (rawType ?? 'MANGA').toUpperCase(),
      type: itemType == ItemType.novel ? 'NOVEL' : 'MANGA',
      genres: genres,
      studios: authors,
      aired: year,
      mediaType: itemType,
      serviceType: ServicesType.mangaupdates,
    );
  }

  static TrackedMedia listItemToTrackedMedia(
    Map<String, dynamic> json,
    int listId, {
    String? userName,
    String? userAvatar,
  }) {
    final record = (json['record'] as Map<String, dynamic>?) ?? json;
    final series = (record['series'] as Map<String, dynamic>?) ?? record;
    final id = (series['id'] ?? series['series_id'])?.toString() ?? '';
    final title = series['title']?.toString().trim() ?? 'Unknown';
    final rawType = series['type']?.toString();
    final statusMap = record['status'] as Map<String, dynamic>?;
    final chapterRaw = statusMap?['chapter'];
    final progress = chapterRaw is num
        ? chapterRaw.toInt()
        : (int.tryParse(chapterRaw?.toString() ?? '') ?? 0);
    final metadata = json['metadata'] as Map<String, dynamic>?;
    final metaSeries = metadata?['series'] as Map<String, dynamic>?;
    final imageUrl = extractImage(
      (metaSeries?['image'] ?? series['image']) as Map<String, dynamic>?,
    );
    final userRating = metadata?['user_rating'];
    final userScore = userRating is num ? userRating.toDouble() : null;
    final updatedAtMap = record['time_added'] as Map<String, dynamic>?;
    final timestamp = updatedAtMap?['timestamp'];

    return TrackedMedia(
      id: id,
      mediaListId: id,
      title: title,
      romajiTitle: title,
      englishTitle: title,
      poster: imageUrl,
      episodeCount: progress.toString(),
      chapterCount: metaSeries?['latest_chapter']?.toString() ?? '?',
      totalEpisodes: metaSeries?['latest_chapter']?.toString() ?? '?',
      rating: formatRating(metaSeries?['bayesian_rating']),
      score: userScore != null ? userScore.toStringAsFixed(1) : null,
      userScore: userScore,
      userProgress: progress,
      watchingStatus: listIdToStatus(listId),
      format: (rawType ?? 'MANGA').toUpperCase(),
      type: rawType?.toLowerCase() == 'novel' ? 'NOVEL' : 'MANGA',
      servicesType: ServicesType.mangaupdates,
      userName: userName,
      userAvatar: userAvatar,
      updatedAt: timestamp is int ? timestamp : null,
    );
  }

  static Profile profileFromJson(Map<String, dynamic> json) {
    final avatarMap = json['avatar'] as Map<String, dynamic>?;
    final avatarUrl = avatarMap?['url']?.toString();
    final username = json['username']?.toString() ?? 'User';
    return Profile(
      id: json['user_id']?.toString(),
      name: username,
      userName: username,
      avatar: avatarUrl,
    );
  }
}
