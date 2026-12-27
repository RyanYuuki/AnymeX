import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';

class TraktModels {
  static String normalizeImageUrl(dynamic raw) {
    if (raw == null) return '';
    String url = '';
    if (raw is List && raw.isNotEmpty) {
      url = raw.first?.toString().trim() ?? '';
    } else if (raw is Map) {
      url = (raw['medium'] ??
                  raw['full'] ??
                  raw['thumb'] ??
                  raw.values.firstWhere((v) => v != null, orElse: () => ''))
              ?.toString()
              .trim() ??
          '';
    } else if (raw is String) {
      url = raw.trim();
    }
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return 'https://$url';
  }

  static String mapStatus(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'returning series':
      case 'in production':
      case 'continuing':
        return 'RELEASING';
      case 'ended':
      case 'released':
        return 'FINISHED';
      case 'canceled':
      case 'cancelled':
        return 'CANCELLED';
      case 'planned':
      case 'post production':
        return 'NOT_YET_RELEASED';
      default:
        return 'UNKNOWN';
    }
  }

  static String formatRating(dynamic rawRating) {
    if (rawRating == null) return '0.0';
    final parsed = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating.toString());
    if (parsed == null || parsed <= 0) return '0.0';
    return parsed.toStringAsFixed(1);
  }

  static Media itemToMedia(
    Map<String, dynamic> json, {
    bool? forceIsMovie,
  }) {
    final bool isMovie = forceIsMovie ??
        (json.containsKey('movie') || json['type']?.toString() == 'movie');
    final Map<String, dynamic> item = isMovie
        ? ((json['movie'] as Map<String, dynamic>?) ?? json)
        : ((json['show'] as Map<String, dynamic>?) ?? json);

    final ids = (item['ids'] as Map<String, dynamic>?) ?? const {};
    final traktId = ids['trakt']?.toString() ?? ids['slug']?.toString() ?? '';
    final images = (item['images'] as Map<String, dynamic>?) ?? const {};
    final fanart = normalizeImageUrl(images['fanart']);
    final banner = normalizeImageUrl(images['banner']);
    final thumb = normalizeImageUrl(images['thumb']);
    final rawPoster = normalizeImageUrl(images['poster']);
    final poster = rawPoster.isNotEmpty
        ? rawPoster
        : (thumb.isNotEmpty ? thumb : (fanart.isNotEmpty ? fanart : banner));
    final cover = fanart.isNotEmpty
        ? fanart
        : (banner.isNotEmpty ? banner : poster);
    final genres = (item['genres'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final airedEpisodes = item['aired_episodes']?.toString();
    final total = isMovie ? '1' : (airedEpisodes ?? '?');

    return Media(
      id: traktId,
      title: item['title']?.toString().trim() ?? 'Unknown',
      romajiTitle: item['title']?.toString().trim() ?? 'Unknown',
      description: item['overview']?.toString() ?? '',
      poster: poster,
      cover: cover,
      totalEpisodes: total,
      rating: formatRating(item['rating']),
      status: mapStatus(item['status']?.toString()),
      format: isMovie ? 'MOVIE' : 'TV',
      type: isMovie ? 'MOVIE' : 'SERIES',
      aired: item['year']?.toString() ?? '',
      genres: genres,
      mediaType: ItemType.anime,
      serviceType: ServicesType.trakt,
      isAdult: (item['certification']?.toString() ?? '').toUpperCase() == 'NC-17',
    );
  }

  static TrackedMedia trackedFromWatchlistItem(
    Map<String, dynamic> json, {
    required bool isMovie,
    required String watchingStatus,
    String? userName,
    String? userAvatar,
    int progress = 0,
    double? userScore,
  }) {
    final media = itemToMedia(json, forceIsMovie: isMovie);
    final listedAt = json['listed_at']?.toString() ??
        json['last_watched_at']?.toString() ??
        json['watched_at']?.toString() ??
        json['rated_at']?.toString();
    final updatedAt = listedAt != null
        ? DateTime.tryParse(listedAt)?.millisecondsSinceEpoch
        : null;

    return TrackedMedia(
      id: media.id,
      mediaListId: media.id,
      title: media.title,
      romajiTitle: media.romajiTitle,
      englishTitle: media.title,
      poster: media.poster,
      episodeCount: progress.toString(),
      totalEpisodes: media.totalEpisodes,
      rating: media.rating,
      score: userScore?.toStringAsFixed(1),
      userScore: userScore,
      userProgress: progress,
      watchingStatus: watchingStatus,
      format: media.format,
      mediaStatus: media.status,
      type: isMovie ? 'MOVIE' : 'SERIES',
      servicesType: ServicesType.trakt,
      userName: userName,
      userAvatar: userAvatar,
      updatedAt: updatedAt != null ? updatedAt ~/ 1000 : null,
      genres: media.genres,
    );
  }

  static Profile profileFromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map<String, dynamic>?) ?? json;
    final ids = (user['ids'] as Map<String, dynamic>?) ?? const {};
    final images = (user['images'] as Map<String, dynamic>?) ?? const {};
    final avatarMap = (images['avatar'] as Map<String, dynamic>?) ?? const {};
    final name = user['name']?.toString().trim() ?? '';
    final username = user['username']?.toString().trim() ?? '';
    return Profile(
      id: ids['slug']?.toString() ?? username,
      name: name.isNotEmpty ? name : (username.isNotEmpty ? username : 'Trakt User'),
      userName: username.isNotEmpty ? username : name,
      avatar: avatarMap['full']?.toString(),
      about: user['about']?.toString(),
    );
  }
}
