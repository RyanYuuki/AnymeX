import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/novel/details/widgets/chapters_section.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

/// Novel sources often return chapters with no numeric episode number
/// (only a name like "Chapter 123: ..."). Those chapters must not all
/// collapse to number 0, and AniList novels parsed from the small
/// (list/search) payload must stay novels with their chapter count.
void main() {
  group('XEpisode.toChapter number parsing', () {
    Chapter chapterFor(String episodeNumber, String? name) {
      return XEpisode(
        episodeNumber: episodeNumber,
        name: name,
        url: 'https://example.com/chapter',
      ).toChapter();
    }

    test('explicit episode number wins, truncated to integer', () {
      expect(chapterFor('12.5', 'Chapter 99').number, 12);
    });

    test('missing number is parsed from the chapter name', () {
      expect(chapterFor('', 'Chapter 123: The Beginning').number, 123);
      expect(chapterFor('', 'Chapter 7').number, 7);
      expect(chapterFor('', 'Ch. 42 - Some Title').number, 42);
      expect(chapterFor('', '#9 - Some Title').number, 9);
      expect(chapterFor('', '15 Some Title').number, 15);
    });

    test('zero number is parsed from the chapter name', () {
      expect(chapterFor('0', 'Chapter 42 - Some Title').number, 42);
    });

    test('unparseable name falls back to 0', () {
      expect(chapterFor('', 'Some Title Without Number').number, 0);
      expect(chapterFor('', null).number, 0);
    });

    test('parseChapterNumberFromName handles suffix titles', () {
      expect(parseChapterNumberFromName('Vol. 3 Chapter 12: End'), 12);
    });
  });

  group('Media.fromSmallJson novel handling', () {
    Map<String, dynamic> smallJson({
      required String type,
      String? format,
      int? chapters,
      int? episodes,
    }) {
      return {
        'id': 42,
        'type': type,
        if (format != null) 'format': format,
        if (chapters != null) 'chapters': chapters,
        if (episodes != null) 'episodes': episodes,
        'title': {
          'romaji': 'Romaji Title',
          'english': 'English Title',
          'native': 'Native Title',
        },
        'coverImage': {'large': 'https://example.com/cover.jpg'},
        'averageScore': 80,
      };
    }

    test('novel stays a novel and keeps its chapter count', () {
      final media = Media.fromSmallJson(
        smallJson(type: 'MANGA', format: 'NOVEL', chapters: 321),
        true,
      );
      expect(media.mediaType, ItemType.novel);
      expect(media.totalChapters, '321');
      expect(media.format, 'Novel');
    });

    test('manga keeps its chapter count', () {
      final media = Media.fromSmallJson(
        smallJson(type: 'MANGA', format: 'MANGA', chapters: 88),
        true,
      );
      expect(media.mediaType, ItemType.manga);
      expect(media.totalChapters, '88');
    });

    test('anime keeps its episode count', () {
      final media = Media.fromSmallJson(
        smallJson(type: 'ANIME', format: 'TV', episodes: 24),
        false,
      );
      expect(media.mediaType, ItemType.anime);
      expect(media.totalEpisodes, '24');
    });
  });
}
