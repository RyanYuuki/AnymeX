import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:get/get.dart';

class TrackedMedia {
  String? id;
  String? idMal;
  String? title;
  String? poster;
  String? episodeCount;
  String? chapterCount;
  String? rating;
  String? totalEpisodes;
  String? releasedEpisodes;
  String? watchingStatus;
  String? format;
  String? mediaStatus;
  String? score;
  String? type;
  String? mediaListId;
  ServicesType servicesType;
  String? userName;
  int? userId;
  DateTime? startedAt;
  DateTime? completedAt;
  bool? isPrivate;
  String? notes;
  String? userAvatar;
  int? userProgress;
  double? userScore;
  List<String> genres;
  List<String> tags;
  List<String> listTags;
  int? startYear;
  int? updatedAt;
  NextAiringEpisode? nextAiringEpisode;
  DateTime? startDate;
  DateTime? endDate;

  String? romajiTitle;
  String? englishTitle;
  String? nativeTitle;

  String get displayTitle {
    if (Get.isRegistered<Settings>()) {
      final settings = Get.find<Settings>();
      final overrideLang = settings.titleLanguageOverride.value.toUpperCase();
      if (overrideLang == 'ROMAJI' &&
          romajiTitle != null &&
          romajiTitle!.trim().isNotEmpty &&
          romajiTitle != '?') {
        return romajiTitle!;
      } else if (overrideLang == 'NATIVE' &&
          nativeTitle != null &&
          nativeTitle!.trim().isNotEmpty &&
          nativeTitle != '?') {
        return nativeTitle!;
      } else if (overrideLang == 'ENGLISH') {
        if (englishTitle != null &&
            englishTitle!.trim().isNotEmpty &&
            englishTitle != '?') {
          return englishTitle!;
        }
        return title ?? '?';
      }
      if (settings.useAlternateTitle.value) {
        if (romajiTitle != null &&
            romajiTitle!.trim().isNotEmpty &&
            romajiTitle != '?') {
          return romajiTitle!;
        }
      }
    }
    return title ?? '?';
  }

  int get effectiveProgress {
    final online = int.tryParse(episodeCount ?? '') ?? (userProgress ?? 0);
    if (!Get.isRegistered<OfflineStorageController>()) return online;
    final offline = Get.find<OfflineStorageController>();
    int local = 0;
    if (type?.toUpperCase() == 'MANGA') {
      final saved = offline.getMangaById(id ?? '');
      final ch = saved?.currentChapter;
      if (ch != null) {
        final chNum = double.tryParse(ch.number.toString())?.toInt() ?? 0;
        final page = ch.pageNumber;
        final total = ch.totalPages;
        final isComplete = page != null &&
            total != null &&
            total > 0 &&
            (page >= total || page >= total - 1 || (page / total) >= 0.95);
        local = isComplete ? chNum : (chNum > 0 ? chNum - 1 : 0);
      }
      if (saved?.readChapters != null && saved!.readChapters!.isNotEmpty) {
        for (final rCh in saved.readChapters!) {
          final rNum = double.tryParse(rCh.number.toString())?.toInt() ?? 0;
          final page = rCh.pageNumber;
          final total = rCh.totalPages;
          final isComplete = page != null &&
              total != null &&
              total > 0 &&
              (page >= total || page >= total - 1 || (page / total) >= 0.95);
          final progressForCh = isComplete ? rNum : (rNum > 0 ? rNum - 1 : 0);
          if (progressForCh > local) {
            local = progressForCh;
          }
        }
      }
    } else {
      final saved = offline.getAnimeById(id ?? '');
      final ep = saved?.currentEpisode;
      final markAsCompleted = Get.isRegistered<Settings>()
          ? Get.find<Settings>().markAsCompleted
          : 85.0;
      if (ep != null) {
        final epNum = double.tryParse(ep.number.toString())?.toInt() ?? 0;
        final ts = ep.timeStampInMilliseconds ?? 0;
        final dur = ep.durationInMilliseconds ?? 0;
        if (dur > 0 && (ts / dur) * 100 >= markAsCompleted) {
          local = epNum;
        } else {
          local = epNum > 0 ? epNum - 1 : 0;
        }
      }
      if (saved?.watchedEpisodes != null && saved!.watchedEpisodes!.isNotEmpty) {
        for (final wEp in saved.watchedEpisodes!) {
          final wNum = double.tryParse(wEp.number.toString())?.toInt() ?? 0;
          final ts = wEp.timeStampInMilliseconds ?? 0;
          final dur = wEp.durationInMilliseconds ?? 0;
          final isCompleted =
              (dur > 0 && (ts / dur) * 100 >= markAsCompleted) ||
                  (ts > 0 && ts >= dur && dur > 0);
          final progressForEp = isCompleted ? wNum : (wNum > 0 ? wNum - 1 : 0);
          if (progressForEp > local) {
            local = progressForEp;
          }
        }
      }
    }
    return online > local ? online : local;
  }

  String get effectiveTotal {
    if (type?.toUpperCase() == 'MANGA') {
      if (chapterCount != null &&
          chapterCount!.trim().isNotEmpty &&
          chapterCount != '?' &&
          chapterCount != '??' &&
          chapterCount != '0') {
        return chapterCount!.trim();
      }
      return '??';
    }
    if (totalEpisodes != null &&
        totalEpisodes!.trim().isNotEmpty &&
        totalEpisodes != '?' &&
        totalEpisodes != '??' &&
        totalEpisodes != '0') {
      return totalEpisodes!.trim();
    }
    if (releasedEpisodes != null &&
        releasedEpisodes!.trim().isNotEmpty &&
        releasedEpisodes != '?' &&
        releasedEpisodes != '??' &&
        releasedEpisodes != '0') {
      return releasedEpisodes!.trim();
    }
    return '??';
  }

  String get formattedProgress {
    final cur = effectiveProgress;
    if (type?.toUpperCase() == 'MANGA') {
      final total = (chapterCount != null &&
              chapterCount!.trim().isNotEmpty &&
              chapterCount != '?' &&
              chapterCount != '??' &&
              chapterCount != '0')
          ? chapterCount!.trim()
          : '??';
      return '$cur | $total';
    }
    final rel = (releasedEpisodes != null &&
            releasedEpisodes!.trim().isNotEmpty &&
            releasedEpisodes != '?' &&
            releasedEpisodes != '??' &&
            releasedEpisodes != '0')
        ? releasedEpisodes!.trim()
        : null;
    final tot = (totalEpisodes != null &&
            totalEpisodes!.trim().isNotEmpty &&
            totalEpisodes != '?' &&
            totalEpisodes != '??' &&
            totalEpisodes != '0')
        ? totalEpisodes!.trim()
        : null;

    if (rel != null && tot != null && rel != tot) {
      return '$cur | $rel | $tot';
    } else if (tot != null) {
      return '$cur | $tot';
    } else if (rel != null) {
      return '$cur | $rel';
    } else {
      return '$cur | ??';
    }
  }

  TrackedMedia({
    this.id,
    this.idMal,
    this.title,
    this.romajiTitle,
    this.englishTitle,
    this.nativeTitle,
    this.poster,
    this.episodeCount,
    this.chapterCount,
    this.rating,
    this.totalEpisodes,
    this.releasedEpisodes,
    this.watchingStatus,
    this.format,
    this.mediaStatus,
    this.score,
    this.type,
    this.mediaListId,
    this.servicesType = ServicesType.anilist,
    this.userName,
    this.userId,
    this.userAvatar,
    this.userProgress,
    this.userScore,
    this.genres = const [],
    this.tags = const [],
    this.listTags = const [],
    this.startYear,
    this.updatedAt,
    this.startedAt,
    this.completedAt,
    this.isPrivate,
    this.notes,
    this.nextAiringEpisode,
    this.startDate,
    this.endDate,
  });

  factory TrackedMedia.fromJson(Map<String, dynamic> json) {
    final titleMap = json['media']?['title'];
    return TrackedMedia(
      id: json['media']['id']?.toString(),
      idMal: json['media']['idMal']?.toString(),
      title: titleMap?['userPreferred'] ??
          titleMap?['english'] ??
          titleMap?['romaji'] ??
          titleMap?['native'],
      romajiTitle: titleMap?['romaji'] ??
          titleMap?['userPreferred'] ??
          titleMap?['english'],
      poster: json['media']['coverImage']['large'],
      episodeCount: json['progress']?.toString(),
      userProgress: (json['progress'] as num?)?.toInt(),
      chapterCount: json['media']['chapters']?.toString(),
      totalEpisodes: json['media']['episodes']?.toString(),
      releasedEpisodes: json['media']['nextAiringEpisode'] != null
          ? (json['media']['nextAiringEpisode']['episode'] - 1).toString()
          : null,
      nextAiringEpisode: json['media']?['nextAiringEpisode'] != null
          ? NextAiringEpisode.fromJson(json['media']['nextAiringEpisode'])
          : null,
      rating:
          (double.tryParse(json['media']['averageScore']?.toString() ?? "0")! /
                  10)
              .toString(),
      watchingStatus: json['status'],
      format: json['media']['format'],
      mediaStatus: json['media']['status'],
      score: json['score']?.toString(),
      type: json['media']['type']?.toString(),
      servicesType: ServicesType.anilist,
      mediaListId: (json['id'] ??
              json['media']?['mediaListEntry']?['id'] ??
              json['media']?['id'])
          ?.toString(),
      genres: (json['media']['genres'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      tags: (json['media']['tags'] as List<dynamic>?)
              ?.map((e) => e is Map ? (e['name']?.toString() ?? '') : e.toString())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const [],
      startYear: json['media']['startDate']?['year'] as int?,
      updatedAt: json['updatedAt'] as int?,
      startedAt: _parseFuzzyDate(json['startedAt']),
      completedAt: _parseFuzzyDate(json['completedAt']),
      startDate: _parseFuzzyDate(json['media']?['startDate']),
      endDate: _parseFuzzyDate(json['media']?['endDate']),
      isPrivate: json['private'] as bool?,
      notes: json['notes'] as String?,
    );
  }

  factory TrackedMedia.fromSocialJson(Map<String, dynamic> json) {
    return TrackedMedia(
      id: json['id']?.toString(),
      userName: json['user']['name'],
      userId: json['user']['id'] as int?,
      userAvatar: json['user']['avatar']['large'],
      userProgress: json['progress'],
      userScore: (json['score'] ?? 0).toDouble(),
      watchingStatus: json['status'],
      servicesType: ServicesType.anilist,
    );
  }

  factory TrackedMedia.fromSimklShow(Map<String, dynamic> json) {
    final show = json['show'] ?? {};
    final ids = show['ids'] ?? {};
    final rawDate = json['last_watched_at'] ?? json['user_updated_at'] ?? json['updated_at'];
    final updatedTime = rawDate != null
        ? (DateTime.tryParse(rawDate.toString())?.millisecondsSinceEpoch ?? 0)
        : 0;
    final year = int.tryParse(show['year']?.toString() ?? '') ?? 0;
    final rawUserScore = json['user_rating'];
    final parsedUserScore = rawUserScore != null
        ? double.tryParse(rawUserScore.toString())
        : null;
    final scoreStr =
        parsedUserScore != null ? (parsedUserScore * 10).toString() : null;
    final avgRating = show['ratings']?['simkl']?['rating']?.toString();

    return TrackedMedia(
      id: '${ids['simkl']}*SERIES',
      title: show['title'],
      poster: show['poster'] != null
          ? "https://wsrv.nl/?url=https://simkl.in/posters/${show['poster']}_m.jpg"
          : '?',
      episodeCount: json['watched_episodes_count']?.toString(),
      totalEpisodes: (json['total_episodes_count'] ??
              json['total_episodes'] ??
              json['episodes_count'] ??
              json['episodes'])
          ?.toString(),
      watchingStatus: Simkl.simklShowToAL(json['status']),
      type: "show",
      servicesType: ServicesType.simkl,
      mediaStatus:
          json['not_aired_episodes_count'] == 0 ? "completed" : "airing",
      rating: avgRating,
      score: scoreStr,
      format: null,
      mediaListId: '${ids['simkl']}*SERIES',
      updatedAt: updatedTime,
      startYear: year,
    );
  }

  factory TrackedMedia.fromSimklMovie(Map<String, dynamic> json) {
    final show = json['movie'] ?? {};
    final ids = show['ids'] ?? {};
    final rawDate = json['last_watched_at'] ?? json['user_updated_at'] ?? json['updated_at'];
    final updatedTime = rawDate != null
        ? (DateTime.tryParse(rawDate.toString())?.millisecondsSinceEpoch ?? 0)
        : 0;
    final year = int.tryParse(show['year']?.toString() ?? '') ?? 0;
    final rawUserScore = json['user_rating'];
    final parsedUserScore = rawUserScore != null
        ? double.tryParse(rawUserScore.toString())
        : null;
    final scoreStr =
        parsedUserScore != null ? (parsedUserScore * 10).toString() : null;
    final avgRating = show['ratings']?['simkl']?['rating']?.toString();

    return TrackedMedia(
      id: '${ids['simkl']}*MOVIE',
      title: show['title'],
      servicesType: ServicesType.simkl,
      poster: show['poster'] != null
          ? "https://wsrv.nl/?url=https://simkl.in/posters/${show['poster']}_m.jpg"
          : '?',
      episodeCount:
          Simkl.simklMovieToAL(json['status']) != 'COMPLETED' ? "0" : '1',
      totalEpisodes: '1',
      watchingStatus: Simkl.simklMovieToAL(json['status']),
      type: "movie",
      mediaStatus:
          json['not_aired_episodes_count'] == 0 ? "COMPLETED" : "AIRING",
      rating: avgRating,
      score: scoreStr,
      format: null,
      mediaListId: '${ids['simkl']}*MOVIE',
      updatedAt: updatedTime,
      startYear: year,
    );
  }

  factory TrackedMedia.fromMAL(Map<String, dynamic> json) {
    final node = json['node'] as Map<String, dynamic>? ?? {};
    final listStatus = json['list_status'] as Map<String, dynamic>? ?? {};
    final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
    final rawTitle = node['title']?.toString();
    final enTitle = altTitles?['en']?.toString();
    final jaTitle = altTitles?['ja']?.toString();
    final isMangaResolved = node['num_chapters'] != null ||
        listStatus['num_chapters_read'] != null;
    return TrackedMedia(
      id: node['id']?.toString(),
      idMal: node['id']?.toString(),
      title: rawTitle,
      romajiTitle: rawTitle,
      englishTitle: (enTitle != null && enTitle.trim().isNotEmpty)
          ? enTitle
          : null,
      nativeTitle: (jaTitle != null && jaTitle.trim().isNotEmpty)
          ? jaTitle
          : null,
      servicesType: ServicesType.mal,
      poster: node['main_picture']?['large'] ??
          node['main_picture']?['medium'] ??
          '',
      chapterCount:
          node['list_status']?['num_chapters_read']?.toString() ?? '?',
      episodeCount: listStatus['num_chapters_read']?.toString() ??
          listStatus['num_episodes_watched']?.toString() ??
          '?',
      totalEpisodes: node['num_episodes']?.toString() ??
          node['num_chapters']?.toString() ??
          '?',
      rating: node['mean']?.toString() ?? '?',
      watchingStatus: returnConvertedStatus(listStatus['status']),
      score: listStatus['score'] != null
          ? (listStatus['score'] * 10).toString()
          : null,
      type: isMangaResolved ? 'MANGA' : 'ANIME',
      mediaListId: node['id']?.toString(),
      startedAt: _parseMalDate(listStatus['start_date']),
      completedAt: _parseMalDate(listStatus['finish_date']),
      listTags: _parseMalListTags(listStatus['tags']),
      notes: listStatus['comments']?.toString(),
    );
  }
}

DateTime? _parseFuzzyDate(Map<String, dynamic>? date) {
  if (date == null) return null;
  final y = date['year'] as int?;
  final mo = date['month'] as int? ?? 1;
  final d = date['day'] as int? ?? 1;
  if (y == null) return null;
  try { return DateTime(y, mo, d); } catch (_) { return null; }
}

DateTime? _parseMalDate(String? dateStr) {
  if (dateStr == null || dateStr.isEmpty) return null;
  try { return DateTime.parse(dateStr); } catch (_) { return null; }
}

List<String> _parseMalListTags(dynamic rawTags) {
  if (rawTags is List) {
    return rawTags
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  if (rawTags is String && rawTags.trim().isNotEmpty) {
    return rawTags
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  return const [];
}

class Simkl {
  static String simklShowToAL(String simklStatus) {
    switch (simklStatus) {
      case 'watching':
        return 'CURRENT';
      case 'completed':
        return 'COMPLETED';
      case 'hold':
        return 'PAUSED';
      case 'dropped':
        return 'DROPPED';
      case 'plantowatch':
        return 'PLANNING';
      default:
        return 'ALL';
    }
  }

  static String simklMovieToAL(String simklStatus) {
    switch (simklStatus) {
      case 'watching':
        return 'CURRENT';
      case 'completed':
        return 'COMPLETED';
      case 'hold':
        return 'PAUSED';
      case 'dropped':
        return 'DROPPED';
      case 'plantowatch':
        return 'PLANNING';
      default:
        return 'ALL';
    }
  }

  static String alToSimklShow(String anilistStatus) {
    switch (anilistStatus) {
      case 'CURRENT':
        return 'watching';
      case 'COMPLETED':
        return 'completed';
      case 'PAUSED':
        return 'hold';
      case 'DROPPED':
        return 'dropped';
      case 'PLANNING':
        return 'plantowatch';
      default:
        return 'all';
    }
  }

  static String alToSimklMovie(String anilistStatus) {
    switch (anilistStatus) {
      case 'CURRENT':
        return 'watching';
      case 'COMPLETED':
        return 'completed';
      case 'PAUSED':
        return 'hold';
      case 'DROPPED':
        return 'dropped';
      case 'PLANNING':
        return 'plantowatch';
      default:
        return 'all';
    }
  }
}

String getAniListStatusEquivalent(String status) {
  switch (status.toLowerCase()) {
    case 'watching':
      return 'CURRENT';
    case 'completed':
      return 'COMPLETED';
    case 'on_hold':
      return 'PAUSED';
    case 'dropped':
      return 'DROPPED';
    case 'plan_to_watch':
      return 'PLANNING';
    default:
      return 'UNKNOWN';
  }
}

String returnConvertedStatus(String status) {
  switch (status.toLowerCase().trim()) {
    case 'watching':
    case 'reading':
      return 'CURRENT';
    case 'completed':
      return 'COMPLETED';
    case 'on_hold':
    case 'on-hold':
    case 'paused':
      return 'PAUSED';
    case 'dropped':
      return 'DROPPED';
    case 'plan_to_watch':
    case 'plan_to_read':
    case 'planning':
      return 'PLANNING';
    case 'repeating':
    case 'rewatching':
    case 'rereading':
      return 'REPEATING';
    default:
      return 'ALL';
  }
}

String getMALStatusEquivalent(String status, {bool isAnime = true}) {
  switch (status.toUpperCase().replaceAll(' ', '_').replaceAll('-', '_')) {
    case 'CURRENT':
    case 'WATCHING':
    case 'READING':
    case 'REPEATING':
    case 'REWATCHING':
    case 'REREADING':
      return isAnime ? 'watching' : 'reading';
    case 'COMPLETED':
      return 'completed';
    case 'PAUSED':
    case 'ON_HOLD':
      return 'on_hold';
    case 'DROPPED':
      return 'dropped';
    case 'PLANNING':
    case 'PLAN_TO_WATCH':
    case 'PLAN_TO_READ':
      return isAnime ? 'plan_to_watch' : 'plan_to_read';
    default:
      return isAnime ? 'plan_to_watch' : 'plan_to_read';
  }
}
