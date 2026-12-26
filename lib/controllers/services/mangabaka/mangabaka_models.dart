import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';

class MangaBakaModels {
  static String extractCoverUrl(dynamic cover) {
    if (cover is String) return cover;
    if (cover is Map) {
      final template = cover['url_template']?.toString();
      if (template != null && template.isNotEmpty) {
        return template
            .replaceAll('{width}', '360')
            .replaceAll('{format}', 'jpg');
      }
      final x350 = cover['x350'];
      if (x350 is Map) {
        final v = x350['x2'] ?? x350['x1'];
        if (v is String && v.isNotEmpty) return v;
      } else if (x350 is String && x350.isNotEmpty) {
        return x350;
      }
      final x250 = cover['x250'];
      if (x250 is Map) {
        final v = x250['x2'] ?? x250['x1'];
        if (v is String && v.isNotEmpty) return v;
      } else if (x250 is String && x250.isNotEmpty) {
        return x250;
      }
      final x150 = cover['x150'];
      if (x150 is Map) {
        final v = x150['x2'] ?? x150['x1'];
        if (v is String && v.isNotEmpty) return v;
      } else if (x150 is String && x150.isNotEmpty) {
        return x150;
      }
      final raw = cover['raw'];
      if (raw is Map && raw['url'] is String) return raw['url'] as String;
      if (raw is String && raw.isNotEmpty) return raw;
    }
    return '';
  }

  static String extractTitle(Map<String, dynamic> json) {
    final title = json['title']?.toString().trim() ?? '';
    if (title.isNotEmpty) return title;
    final romanized = json['romanized_title']?.toString().trim() ?? '';
    if (romanized.isNotEmpty) return romanized;
    final native = json['native_title']?.toString().trim() ?? '';
    if (native.isNotEmpty) return native;
    final titles = json['titles'];
    if (titles is List && titles.isNotEmpty) {
      String? enPrimary;
      String? anyPrimary;
      String? firstTitle;
      for (final item in titles) {
        if (item is! Map) continue;
        final t = item['title']?.toString().trim() ?? '';
        if (t.isEmpty) continue;
        firstTitle ??= t;
        final isPrimary = item['is_primary'] == true;
        final lang = item['language']?.toString().toLowerCase() ?? '';
        if (isPrimary) {
          anyPrimary ??= t;
          if (lang == 'en') {
            enPrimary ??= t;
          }
        }
      }
      return enPrimary ?? anyPrimary ?? firstTitle ?? 'Unknown';
    }
    return 'Unknown';
  }

  static String? parseIntString(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    if (s.isEmpty || s == 'null') return null;
    final parsed = int.tryParse(s) ?? double.tryParse(s)?.round();
    if (parsed == null || parsed <= 0) return null;
    return parsed.toString();
  }

  static String formatRating(dynamic rawRating) {
    if (rawRating == null) return '0.0';
    final value = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating.toString());
    if (value == null || value <= 0) return '0.0';
    final scaled = value > 10.0 ? value / 10.0 : value;
    return scaled.toStringAsFixed(1);
  }

  static String mapSeriesStatus(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'releasing':
        return 'RELEASING';
      case 'completed':
        return 'FINISHED';
      case 'hiatus':
        return 'HIATUS';
      case 'cancelled':
        return 'CANCELLED';
      case 'upcoming':
        return 'NOT_YET_RELEASED';
      default:
        return 'UNKNOWN';
    }
  }

  static String mapLibraryStateToStatus(String? state) {
    switch ((state ?? '').toLowerCase()) {
      case 'reading':
        return 'CURRENT';
      case 'completed':
        return 'COMPLETED';
      case 'paused':
        return 'PAUSED';
      case 'dropped':
        return 'DROPPED';
      case 'rereading':
        return 'REPEATING';
      case 'plan_to_read':
      case 'considering':
      default:
        return 'PLANNING';
    }
  }

  static String mapStatusToLibraryState(String? status) {
    switch ((status ?? '').toUpperCase()) {
      case 'CURRENT':
      case 'READING':
      case 'WATCHING':
        return 'reading';
      case 'COMPLETED':
        return 'completed';
      case 'PAUSED':
        return 'paused';
      case 'DROPPED':
        return 'dropped';
      case 'REPEATING':
      case 'REREADING':
        return 'rereading';
      case 'PLANNING':
      default:
        return 'plan_to_read';
    }
  }

  static String formatFormat(String? type) {
    switch ((type ?? '').toLowerCase()) {
      case 'novel':
        return 'NOVEL';
      case 'manhwa':
        return 'MANHWA';
      case 'manhua':
        return 'MANHUA';
      case 'oel':
        return 'OEL';
      case 'manga':
      default:
        return 'MANGA';
    }
  }

  static ItemType mediaTypeFromRaw(String? rawType) {
    if ((rawType ?? '').toLowerCase() == 'novel') return ItemType.novel;
    return ItemType.manga;
  }

  static Media seriesToMedia(
    Map<String, dynamic> json, {
    List<Media> recommendations = const [],
  }) {
    final id = json['id']?.toString() ?? '';
    final rawType = json['type']?.toString();
    final itemType = mediaTypeFromRaw(rawType);
    final coverUrl = extractCoverUrl(json['cover']);
    final title = extractTitle(json);
    final romaji = json['romanized_title']?.toString();
    final native = json['native_title']?.toString();
    final source = json['source'] as Map<String, dynamic>?;
    final malId = source?['my_anime_list'] is Map
        ? source!['my_anime_list']['id']?.toString() ?? ''
        : '';
    final genres = (json['genres'] as List<dynamic>?)
            ?.map((e) => e.toString().replaceAll('_', ' '))
            .toList() ??
        [];
    final authors = (json['authors'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final totalChapters = parseIntString(json['total_chapters']) ?? '?';
    final year = json['year']?.toString() ?? '';

    return Media(
      id: id,
      idMal: malId,
      title: title,
      romajiTitle: romaji?.isNotEmpty == true ? romaji! : title,
      description: json['description']?.toString() ?? '',
      poster: coverUrl,
      cover: coverUrl,
      totalChapters: totalChapters,
      totalEpisodes: totalChapters,
      rating: formatRating(json['rating']),
      status: mapSeriesStatus(json['status']?.toString()),
      format: formatFormat(rawType),
      type: itemType == ItemType.novel ? 'NOVEL' : 'MANGA',
      genres: genres,
      studios: authors,
      aired: year,
      mediaType: itemType,
      serviceType: ServicesType.mangabaka,
      recommendations: recommendations,
      isAdult: json['content_rating'] == 'pornographic',
    );
  }

  static TrackedMedia libraryEntryToTrackedMedia(
    Map<String, dynamic> json, {
    String? userName,
    String? userAvatar,
  }) {
    final series = (json['series'] as Map<String, dynamic>?) ?? json;
    final entry = (json['entry'] as Map<String, dynamic>?) ?? json;
    final id = (series['id'] ?? entry['series_id'])?.toString() ?? '';
    final rawType = series['type']?.toString();
    final coverUrl = extractCoverUrl(series['cover']);
    final title = extractTitle(series);
    final romaji = series['romanized_title']?.toString();
    final native = series['native_title']?.toString();
    final source = series['source'] as Map<String, dynamic>?;
    final malId = source?['my_anime_list'] is Map
        ? source!['my_anime_list']['id']?.toString()
        : null;
    final progressRaw = entry['progress_chapter'];
    final progress = progressRaw is num
        ? progressRaw.toInt()
        : (double.tryParse(progressRaw?.toString() ?? '')?.toInt() ?? 0);
    final totalChapters = parseIntString(series['total_chapters']) ?? '?';
    final rawUserRating = entry['rating'];
    final userScore = rawUserRating is num
        ? rawUserRating.toDouble()
        : double.tryParse(rawUserRating?.toString() ?? '');
    final updatedAtStr = entry['updated_at']?.toString();
    final updatedAt = updatedAtStr != null
        ? DateTime.tryParse(updatedAtStr)?.millisecondsSinceEpoch
        : null;
    final startDateStr = entry['start_date']?.toString();
    final finishDateStr = entry['finish_date']?.toString();
    final genres = (series['genres'] as List<dynamic>?)
            ?.map((e) => e.toString().replaceAll('_', ' '))
            .toList() ??
        [];
    final tags = (series['tags'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    return TrackedMedia(
      id: id,
      idMal: malId,
      title: title,
      romajiTitle: romaji,
      englishTitle: title,
      nativeTitle: native,
      poster: coverUrl,
      episodeCount: progress.toString(),
      chapterCount: totalChapters,
      totalEpisodes: totalChapters,
      rating: formatRating(series['rating']),
      score: userScore != null && userScore > 0 ? userScore.toString() : null,
      userScore: userScore,
      userProgress: progress,
      watchingStatus: mapLibraryStateToStatus(entry['state']?.toString()),
      format: formatFormat(rawType),
      mediaStatus: mapSeriesStatus(series['status']?.toString()),
      type: rawType?.toLowerCase() == 'novel' ? 'NOVEL' : 'MANGA',
      mediaListId: id,
      servicesType: ServicesType.mangabaka,
      userName: userName,
      userAvatar: userAvatar,
      isPrivate: entry['is_private'] as bool?,
      updatedAt: updatedAt != null ? updatedAt ~/ 1000 : null,
      startedAt: startDateStr != null ? DateTime.tryParse(startDateStr) : null,
      completedAt:
          finishDateStr != null ? DateTime.tryParse(finishDateStr) : null,
      genres: genres,
      tags: tags,
    );
  }

  static Profile profileFromJson(Map<String, dynamic> json) {
    final name = json['nickname']?.toString().trim();
    final userName = json['preferred_username']?.toString().trim();
    return Profile(
      id: json['id']?.toString(),
      name: (name != null && name.isNotEmpty) ? name : (userName ?? 'User'),
      userName: userName,
      avatar: json['picture']?.toString(),
    );
  }
}
