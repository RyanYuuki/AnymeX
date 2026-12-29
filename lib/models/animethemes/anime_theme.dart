class AnimeThemeVideo {
  final String? basename;
  final String link;
  final String tags;
  final int? resolution;
  final bool nc;
  final bool subbed;
  final bool uncen;
  final String? audioLink;
  final int? audioSize;

  const AnimeThemeVideo({
    this.basename,
    required this.link,
    this.tags = '',
    this.resolution,
    this.nc = false,
    this.subbed = false,
    this.uncen = false,
    this.audioLink,
    this.audioSize,
  });

  factory AnimeThemeVideo.fromGraphQl(Map<String, dynamic> json) {
    final audio = json['audio'] as Map<String, dynamic>?;
    return AnimeThemeVideo(
      basename: json['basename']?.toString(),
      link: json['link']?.toString() ?? '',
      tags: json['tags']?.toString() ?? '',
      resolution: json['resolution'] is int ? json['resolution'] as int : null,
      nc: json['nc'] == true,
      subbed: json['subbed'] == true,
      uncen: json['uncen'] == true,
      audioLink: audio?['link']?.toString(),
      audioSize: audio?['size'] is int ? audio!['size'] as int : null,
    );
  }
}

class AnimeThemeEntry {
  final int? version;
  final String? episodes;
  final String? notes;
  final bool nsfw;
  final bool spoiler;
  final List<AnimeThemeVideo> videos;

  const AnimeThemeEntry({
    this.version,
    this.episodes,
    this.notes,
    this.nsfw = false,
    this.spoiler = false,
    this.videos = const [],
  });

  factory AnimeThemeEntry.fromGraphQl(Map<String, dynamic> json) {
    final videosMap = json['videos'];
    final nodes = videosMap is Map ? videosMap['nodes'] as List? : null;
    final parsedVideos = (nodes ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AnimeThemeVideo.fromGraphQl)
        .where((v) => v.link.isNotEmpty)
        .toList()
      ..sort((a, b) {
        if (a.nc != b.nc) return a.nc ? -1 : 1;
        return (b.resolution ?? 0).compareTo(a.resolution ?? 0);
      });

    return AnimeThemeEntry(
      version: json['version'] is int ? json['version'] as int : null,
      episodes: json['episodes']?.toString(),
      notes: json['notes']?.toString(),
      nsfw: json['nsfw'] == true,
      spoiler: json['spoiler'] == true,
      videos: parsedVideos,
    );
  }
}

class AnimeTheme {
  final String title;
  final String artist;
  final String type;
  final int? sequence;
  final String? slug;
  final String? groupName;
  final String? videoUrl;
  final String? audioUrl;
  final List<String> tags;
  final List<AnimeThemeEntry> entries;

  AnimeTheme({
    required this.title,
    required this.artist,
    required this.type,
    this.sequence,
    this.slug,
    this.groupName,
    this.videoUrl,
    this.audioUrl,
    this.tags = const [],
    this.entries = const [],
  });

  AnimeThemeEntry? get primaryEntry =>
      entries.isNotEmpty ? entries.first : null;

  AnimeThemeVideo? get primaryVideo {
    for (final entry in entries) {
      if (entry.videos.isNotEmpty) return entry.videos.first;
    }
    return null;
  }

  String? get episodes => primaryEntry?.episodes;
  String? get notes => primaryEntry?.notes;
  bool get isCreditless => primaryVideo?.nc ?? false;
  int? get resolution => primaryVideo?.resolution;

  factory AnimeTheme.fromGraphQl(Map<String, dynamic> json) {
    final typeStr = json['type']?.toString() ?? 'Unknown';
    final seq = json['sequence'] is int ? json['sequence'] as int : null;
    final slugStr = json['slug']?.toString();
    final groupMap = json['group'] as Map<String, dynamic>?;
    final groupName = groupMap?['name']?.toString();

    final songMap = json['song'] as Map<String, dynamic>?;
    final songTitleMap = songMap?['title'] as Map<String, dynamic>?;
    final romajiSong = songTitleMap?['romaji']?.toString();
    final nativeSong = songTitleMap?['native']?.toString();

    String title = (romajiSong != null && romajiSong.trim().isNotEmpty)
        ? romajiSong.trim()
        : (nativeSong != null && nativeSong.trim().isNotEmpty)
            ? nativeSong.trim()
            : seq != null
                ? '$typeStr $seq'
                : typeStr;

    final performances = songMap?['performances'] as List? ?? const [];
    final artistParts = <String>[];
    for (final perf in performances) {
      if (perf is! Map<String, dynamic>) continue;
      final artistMap = perf['artist'] as Map<String, dynamic>?;
      final nameMap = artistMap?['name'] as Map<String, dynamic>?;
      final mainName = nameMap?['main']?.toString().trim() ?? '';
      final asRole = perf['as']?.toString().trim() ?? '';
      if (mainName.isNotEmpty) {
        artistParts.add(asRole.isNotEmpty ? '$mainName ($asRole)' : mainName);
      }
    }

    final rawEntries = json['animethemeentries'] as List? ?? const [];
    final parsedEntries = rawEntries
        .whereType<Map<String, dynamic>>()
        .map(AnimeThemeEntry.fromGraphQl)
        .toList();

    AnimeThemeVideo? bestVideo;
    for (final entry in parsedEntries) {
      if (entry.videos.isNotEmpty) {
        bestVideo = entry.videos.first;
        break;
      }
    }

    final parsedTags = <String>[];
    if (bestVideo != null && bestVideo.tags.trim().isNotEmpty) {
      parsedTags.add(bestVideo.tags.trim());
    }

    return AnimeTheme(
      title: title,
      artist: artistParts.join(', '),
      type: typeStr,
      sequence: seq,
      slug: slugStr,
      groupName: groupName,
      videoUrl: bestVideo?.link,
      audioUrl: bestVideo?.audioLink,
      tags: parsedTags,
      entries: parsedEntries,
    );
  }

  factory AnimeTheme.fromJson(Map<String, dynamic> json) =>
      AnimeTheme.fromGraphQl(json);

  @override
  String toString() {
    return 'AnimeTheme(title: $title, artist: $artist, type: $type, sequence: $sequence)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AnimeTheme &&
        other.title == title &&
        other.artist == artist &&
        other.type == type &&
        other.sequence == sequence &&
        other.videoUrl == videoUrl &&
        other.audioUrl == audioUrl;
  }

  @override
  int get hashCode {
    return Object.hash(title, artist, type, sequence, videoUrl, audioUrl);
  }
}
