import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/novel/details/widgets/chapters_section.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

/// Some extensions return chapters with no usable numeric episode number
/// (empty/0/placeholder) — the real number is only in the chapter name or
/// the URL slug, or nowhere at all. Every DEpisode → Chapter conversion
/// must resolve numbers from those sources (and number sequentially as a
/// last resort) instead of collapsing every chapter to 0.
DEpisode dep({
  String episodeNumber = '',
  String? name,
  String? url = 'https://example.com/chapter',
}) =>
    DEpisode(episodeNumber: episodeNumber, name: name, url: url);

void main() {
  group('parseChapterNumberFromName', () {
    test('keyword, separator, E-number and trailing forms', () {
      expect(parseChapterNumberFromName('Chapter 123: The Beginning'), 123);
      expect(parseChapterNumberFromName('- 12 - Some Title'), 12);
      expect(parseChapterNumberFromName('E12 Title'), 12);
      expect(parseChapterNumberFromName('Title E12'), 12);
      expect(parseChapterNumberFromName('The Beginning Part 12'), 12);
      expect(parseChapterNumberFromName('Vol. 3 Chapter 12: End'), 12);
    });

    test('a lone volume/season number is not a chapter number', () {
      expect(parseChapterNumberFromName('Vol. 3 - The Beginning'), isNull);
      expect(parseChapterNumberFromName('Season 2 - The Beginning'), isNull);
      expect(parseChapterNumberFromName('Some Title Without Number'), isNull);
      expect(parseChapterNumberFromName(null), isNull);
      expect(parseChapterNumberFromName(''), isNull);
    });
  });

  group('parseChapterNumberFromUrl', () {
    test('reads keyword slugs and bare numeric slugs', () {
      expect(
          parseChapterNumberFromUrl('https://x.com/manga/title/chapter-12'),
          12);
      expect(parseChapterNumberFromUrl('https://x.com/read/ch_12.5?p=1'), 12);
      expect(parseChapterNumberFromUrl('https://x.com/read/12'), 12);
    });

    test('generic slug ids are not chapter numbers', () {
      expect(
          parseChapterNumberFromUrl('https://x.com/manga/some-title-98765'),
          isNull);
      expect(parseChapterNumberFromUrl(null), isNull);
    });
  });

  group('DEpisode.toChapter resolution', () {
    test('falls back to the URL slug when name has no number', () {
      final chapter = dep(name: 'The Beginning', url: 'https://x/chapter-7')
          .toChapter();
      expect(chapter.number, 7);
    });

    test('parses separator-led names when episode number is 0', () {
      expect(dep(episodeNumber: '0', name: '- 42 - Title').toChapter().number,
          42);
    });

    test('decimal chapter numbers are truncated to integers', () {
      expect(dep(episodeNumber: '12.9', name: 'Chapter 99').toChapter().number,
          12);
      expect(
          dep(name: 'Chapter 12.5: Extra').toChapter().number, 12);
      expect(parseChapterNumberFromName('Chapter 12.5'), 12);
    });
  });

  group('DEpisodeToChapter', () {
    test('empty episode numbers resolve from names (no crash, no zeros)',
        () {
      final chapters = DEpisodeToChapter([
        dep(name: 'Chapter 10', url: 'https://x/10'),
        dep(name: 'Chapter 11', url: 'https://x/11'),
        dep(name: 'Chapter 12', url: 'https://x/12'),
      ], 'Test Title');

      expect(chapters.map((c) => c.number), [10, 11, 12]);
    });

    test('no numbers anywhere numbers sequentially instead of all 0', () {
      final chapters = DEpisodeToChapter([
        dep(name: 'Alpha', url: 'https://x/a'),
        dep(name: 'Beta', url: 'https://x/b'),
        dep(name: 'Gamma', url: 'https://x/c'),
      ], 'Test Title');

      expect(chapters.map((c) => c.number), [1, 2, 3]);
    });
  });

  group('fixChapterNumbers', () {
    Chapter ch(String? title, double? number) =>
        Chapter(title: title, number: number, link: 'https://x/$title');

    test('re-parses uniform placeholder numbers from titles', () {
      final chapters = [
        ch('Chapter 5', 1),
        ch('Chapter 6', 1),
        ch('Chapter 7', 1),
      ];
      fixChapterNumbers(chapters);
      expect(chapters.map((c) => c.number), [5, 6, 7]);
    });

    test('fills zero holes by interpolation', () {
      final chapters = [ch('A', 1), ch('B', 0), ch('C', 3)];
      fixChapterNumbers(chapters);
      expect(chapters.map((c) => c.number), [1, 2, 3]);
    });

    test('leaves varied numbers and single chapters alone', () {
      final varied = [ch('A', 5), ch('B', 6), ch('C', 9)];
      fixChapterNumbers(varied);
      expect(varied.map((c) => c.number), [5, 6, 9]);

      final single = [ch('A', 0)];
      fixChapterNumbers(single);
      expect(single.single.number, 0);
    });
  });

  group('Chapter.formattedNumber', () {
    test('always integer, even for stored decimal numbers', () {
      expect(Chapter(number: 12.0).formattedNumber, '12');
      expect(Chapter(number: 12.5).formattedNumber, '12');
      expect(Chapter(number: 12.9).formattedNumber, '12');
      expect(Chapter().formattedNumber, '-');
    });
  });

  group('Media.fromDManga chapter numbers', () {
    test('reversed display order carries resolved numbers', () {
      final media = Media.fromDManga(
        DMedia(
          title: 'Test',
          url: 'https://x/manga',
          description: 'desc',
          episodes: [
            dep(name: 'Chapter 12', url: 'https://x/12'),
            dep(name: 'Chapter 11', url: 'https://x/11'),
          ],
        ),
        ItemType.manga,
      );

      expect(media.altMediaContent?.map((c) => c.number), [11, 12]);
    });

    test('numberless chapters are numbered sequentially in display order',
        () {
      final media = Media.fromDManga(
        DMedia(
          title: 'Test',
          url: 'https://x/manga',
          description: 'desc',
          episodes: [
            dep(name: 'B', url: 'https://x/b'),
            dep(name: 'A', url: 'https://x/a'),
          ],
        ),
        ItemType.novel,
      );

      expect(media.altMediaContent?.map((c) => c.title), ['A', 'B']);
      expect(media.altMediaContent?.map((c) => c.number), [1, 2]);
    });
  });
}
