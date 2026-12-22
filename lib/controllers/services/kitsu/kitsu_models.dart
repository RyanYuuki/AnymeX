import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';

class KitsuModels {
  static String extractPoster(Map<String, dynamic>? posterImage) {
    if (posterImage == null) return '';
    return posterImage['large']?.toString() ??
        posterImage['medium']?.toString() ??
        posterImage['original']?.toString() ??
        posterImage['small']?.toString() ??
        '';
  }

  static String extractCover(Map<String, dynamic>? coverImage, String fallback) {
    if (coverImage == null) return fallback;
    return coverImage['large']?.toString() ??
        coverImage['original']?.toString() ??
        coverImage['small']?.toString() ??
        fallback;
  }

  static String extractTitle(Map<String, dynamic> attrs) {
    final canonical = attrs['canonicalTitle']?.toString().trim() ?? '';
    if (canonical.isNotEmpty) return canonical;
    final titles = attrs['titles'] as Map<String, dynamic>?;
    if (titles != null) {
      final en = titles['en']?.toString().trim() ?? '';
      if (en.isNotEmpty) return en;
      final enJp = titles['en_jp']?.toString().trim() ?? '';
      if (enJp.isNotEmpty) return enJp;
      final jaJp = titles['ja_jp']?.toString().trim() ?? '';
      if (jaJp.isNotEmpty) return jaJp;
    }
    return 'Unknown';
  }

  static String formatRating(dynamic rawRating) {
    if (rawRating == null) return '0.0';
    final parsed = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating.toString());
    if (parsed == null || parsed <= 0) return '0.0';
    final scaled = parsed > 10.0 ? parsed / 10.0 : parsed;
    return scaled.toStringAsFixed(1);
  }

  static String mapMediaStatus(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'current':
        return 'RELEASING';
      case 'finished':
        return 'FINISHED';
      case 'tba':
      case 'unreleased':
      case 'upcoming':
        return 'NOT_YET_RELEASED';
      default:
        return 'UNKNOWN';
    }
  }

  static String mapLibraryStatusToApp(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'current':
        return 'CURRENT';
      case 'completed':
        return 'COMPLETED';
      case 'on_hold':
        return 'PAUSED';
      case 'dropped':
        return 'DROPPED';
      case 'planned':
      default:
        return 'PLANNING';
    }
  }

  static String mapAppStatusToLibrary(String? status) {
    switch ((status ?? '').toUpperCase()) {
      case 'CURRENT':
      case 'READING':
      case 'WATCHING':
      case 'REPEATING':
      case 'REREADING':
        return 'current';
      case 'COMPLETED':
        return 'completed';
      case 'PAUSED':
      case 'ON_HOLD':
        return 'on_hold';
      case 'DROPPED':
        return 'dropped';
      case 'PLANNING':
      default:
        return 'planned';
    }
  }

  static ItemType mediaTypeFromResource(String resourceType, String? subtype) {
    if (resourceType == 'anime') return ItemType.anime;
    if ((subtype ?? '').toLowerCase() == 'novel') return ItemType.novel;
    return ItemType.manga;
  }

  static Media resourceToMedia(Map<String, dynamic> resource) {
    final id = resource['id']?.toString() ?? '';
    final resourceType = resource['type']?.toString() ?? 'anime';
    final attrs = (resource['attributes'] as Map<String, dynamic>?) ?? const {};
    final subtype = attrs['subtype']?.toString();
    final itemType = mediaTypeFromResource(resourceType, subtype);
    final titles = attrs['titles'] as Map<String, dynamic>?;
    final poster = extractPoster(attrs['posterImage'] as Map<String, dynamic>?);
    final cover = extractCover(
      attrs['coverImage'] as Map<String, dynamic>?,
      poster,
    );
    final title = extractTitle(attrs);
    final romaji = titles?['en_jp']?.toString().trim() ?? title;
    final epCount = attrs['episodeCount']?.toString() ?? '?';
    final chCount = attrs['chapterCount']?.toString() ?? '?';
    final startDate = attrs['startDate']?.toString() ?? '';
    final year = startDate.length >= 4 ? startDate.substring(0, 4) : '';
    final nsfw = attrs['nsfw'] == true;

    return Media(
      id: id,
      title: title,
      romajiTitle: romaji.isNotEmpty ? romaji : title,
      description: attrs['synopsis']?.toString() ??
          attrs['description']?.toString() ??
          '',
      poster: poster,
      cover: cover,
      totalEpisodes: resourceType == 'anime' ? epCount : chCount,
      totalChapters: chCount,
      rating: formatRating(attrs['averageRating']),
      status: mapMediaStatus(attrs['status']?.toString()),
      format: (subtype ?? resourceType).toUpperCase(),
      type: resourceType == 'anime'
          ? 'ANIME'
          : (itemType == ItemType.novel ? 'NOVEL' : 'MANGA'),
      aired: year,
      mediaType: itemType,
      serviceType: ServicesType.kitsu,
      isAdult: nsfw,
    );
  }

  static TrackedMedia libraryEntryToTrackedMedia(
    Map<String, dynamic> entry,
    Map<String, dynamic>? mediaResource, {
    String? userName,
    String? userAvatar,
  }) {
    final entryId = entry['id']?.toString() ?? '';
    final attrs = (entry['attributes'] as Map<String, dynamic>?) ?? const {};
    final progressRaw = attrs['progress'];
    final progress = progressRaw is num
        ? progressRaw.toInt()
        : (int.tryParse(progressRaw?.toString() ?? '') ?? 0);
    final ratingTwenty = attrs['ratingTwenty'];
    final userScore = ratingTwenty is num
        ? ratingTwenty.toDouble() / 2.0
        : null;
    final status = mapLibraryStatusToApp(attrs['status']?.toString());
    final isPrivate = attrs['private'] as bool?;
    final startedAt = attrs['startedAt']?.toString();
    final finishedAt = attrs['finishedAt']?.toString();
    final updatedAtStr = attrs['updatedAt']?.toString();
    final updatedAt = updatedAtStr != null
        ? DateTime.tryParse(updatedAtStr)?.millisecondsSinceEpoch
        : null;

    if (mediaResource == null) {
      return TrackedMedia(
        id: entryId,
        mediaListId: entryId,
        watchingStatus: status,
        userProgress: progress,
        episodeCount: progress.toString(),
        userScore: userScore,
        score: userScore != null ? userScore.toStringAsFixed(1) : null,
        servicesType: ServicesType.kitsu,
        userName: userName,
        userAvatar: userAvatar,
        isPrivate: isPrivate,
        updatedAt: updatedAt != null ? updatedAt ~/ 1000 : null,
      );
    }

    final media = resourceToMedia(mediaResource);
    final isAnime = media.mediaType == ItemType.anime;
    final total = isAnime ? media.totalEpisodes : media.totalChapters;

    return TrackedMedia(
      id: media.id,
      mediaListId: entryId,
      title: media.title,
      romajiTitle: media.romajiTitle,
      englishTitle: media.title,
      poster: media.poster,
      episodeCount: progress.toString(),
      chapterCount: total,
      totalEpisodes: total,
      rating: media.rating,
      score: userScore != null ? userScore.toStringAsFixed(1) : null,
      userScore: userScore,
      userProgress: progress,
      watchingStatus: status,
      format: media.format,
      mediaStatus: media.status,
      type: media.type,
      servicesType: ServicesType.kitsu,
      userName: userName,
      userAvatar: userAvatar,
      isPrivate: isPrivate,
      startedAt: startedAt != null ? DateTime.tryParse(startedAt) : null,
      completedAt: finishedAt != null ? DateTime.tryParse(finishedAt) : null,
      updatedAt: updatedAt != null ? updatedAt ~/ 1000 : null,
    );
  }

  static Profile profileFromUserResource(Map<String, dynamic> resource) {
    final attrs = (resource['attributes'] as Map<String, dynamic>?) ?? const {};
    final avatarMap = attrs['avatar'] as Map<String, dynamic>?;
    final coverMap = attrs['coverImage'] as Map<String, dynamic>?;
    final name = attrs['name']?.toString().trim() ?? '';
    final slug = attrs['slug']?.toString().trim() ?? '';
    return Profile(
      id: resource['id']?.toString(),
      name: name.isNotEmpty ? name : (slug.isNotEmpty ? slug : 'Kitsu User'),
      userName: slug.isNotEmpty ? slug : name,
      avatar: avatarMap?['large']?.toString() ??
          avatarMap?['medium']?.toString() ??
          avatarMap?['original']?.toString(),
      cover: coverMap?['large']?.toString() ??
          coverMap?['original']?.toString(),
      about: attrs['about']?.toString(),
    );
  }
}
