import 'package:anymex/models/mangaupdates/manga_order.dart';
import 'package:flutter_test/flutter_test.dart';

/// The start/end strings below are real MangaBaka anime coverage text.
/// They cover the messy cases the parser has to survive: slashes inside
/// labels/notes, part labels that differ between the two sides
/// (S3P1 vs S3P2, TYBW P1 vs P2), mid-chapter season splits, and
/// series that only give volumes.
void main() {
  group('MangaOrder.parse', () {
    test('Attack on Titan: part labels align in order', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1) / Vol 9, Chap 35 (S2) / Vol 13, Chap 51 (S3P1) / Vol 23, Chap 91 (S4P1)',
        'Vol 8, Chap 34 (S1 + OVA 1) / Vol 12, Chap 50 (S2) / Vol 22, Chap 90 (S3P2) / Vol 34, Chap 139 (S4P3)',
      );
      expect(seasons.length, 4);
      expect(seasons.map((s) => s.nextChapter), ['35', '51', '91', '140']);
      expect(seasons[0].startChapterLabel, '1');
      expect(seasons[0].endChapterLabel, '34');
      expect(seasons[2].startChapterLabel, '51');
      expect(seasons[2].endChapterLabel, '90');
    });

    test('Bleach: TYBW parts do not all match the first end', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Bleach) / Vol 55, Chap 480 (TYBW P1) / Vol 61, Chap 543 (TYBW P2) / Vol 67, Chap 610 (TYBW P3) / Vol 72, Chap 661 (TYBW P4)',
        'Vol 54, Chap 479 (Bleach) / Vol 61, Chap 542 (TYBW P1) / Vol 67, Chap 609 (TYBW P2) / Vol 72, Chap 660 (TYBW P3) / Vol 74, Chap 686 (TYBW P4)',
      );
      expect(seasons.length, 5);
      expect(
        seasons.map((s) => s.nextChapter),
        ['480', '543', '610', '661', '687'],
      );
      for (final season in seasons) {
        expect(season.startChapterLabel, isNotNull);
        expect(season.endChapterLabel, isNotNull);
        expect(
          double.parse(season.startChapterLabel!),
          lessThan(double.parse(season.endChapterLabel!)),
        );
      }
    });

    test('Demon Slayer: page split continues on the same chapter', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1) / Vol 7, Chap 54 Page 5 (S2) / Vol 12, Chap 98 (S3)',
        'Vol 7, Chap 54 Page 4 (S1) / Vol 11, Chap 97 (S2) / Vol 15, Chap 127 (S3)',
      );
      expect(seasons.length, 3);
      // S1 ends on page 4 of chapter 54, S2 starts on page 5.
      expect(seasons[0].nextChapter, '54');
      expect(seasons[1].nextChapter, '98');
      expect(seasons[2].nextChapter, '128');
    });

    test('Naruto: trailing chapter ranges in notes are ignored', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Naruto) / Vol 28, Chap 245 (Shippuden) Chap 239-244 adapted in EP 119-120',
        'Vol 27, Chap 238 (Naruto) / Vol 72, Chap 699 (Shippuden) Chap 700 adapted in Boruto EP 24',
      );
      expect(seasons.length, 2);
      expect(seasons.map((s) => s.nextChapter), ['239', '700']);
    });

    test('One Piece: single entry hides the note label', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Chap 1 adapted in EP 4)',
        'Vol 113, Chap 1150 (As of EP 1180)',
      );
      expect(seasons.length, 1);
      expect(seasons.single.label, '');
      expect(seasons.single.nextChapter, '1151');
    });

    test('Death Note: slash inside a note does not split the entry', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1',
        'Vol 12, Chap 107 (Abridged after Chap 59/EP25 with a changed ending, Skips Chap 108)',
      );
      expect(seasons.length, 1);
      expect(seasons.single.startChapterLabel, '1');
      expect(seasons.single.endChapterLabel, '107');
      expect(seasons.single.nextChapter, '108');
    });

    test('Fullmetal Alchemist: combined label splits into two adaptations', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (2003/Brotherhood)',
        'Vol 7, Chap 29 (2003 EP 34) Diverges into original ending / Vol 27, Chap 108 (Brotherhood) Vol 1-7 & 15 abridged, Skips Chap 3-4',
      );
      expect(seasons.length, 2);
      expect(seasons[0].label, '2003 EP 34');
      expect(seasons[0].endChapterLabel, '29');
      expect(seasons[0].nextChapter, '30');
      expect(seasons[1].label, 'Brotherhood');
      expect(seasons[1].startChapterLabel, '1');
      expect(seasons[1].endChapterLabel, '108');
      expect(seasons[1].nextChapter, '109');
    });

    test('Hunter x Hunter: combined year label matches the first end', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (1998/1999/2011)',
        'Vol 1, Chap 2 (1998) / Vol 18, Chap 185 Page 11 (1999 Greed Island Final) / Vol 32, Chap 339 (2011) Phantom Rouge Movie includes Vol 0',
      );
      expect(seasons.length, 3);
      expect(seasons[0].label, '1998');
      expect(seasons[0].nextChapter, '3');
      expect(seasons[1].label, '1999 Greed Island Final');
      expect(seasons[1].nextChapter, '186');
      expect(seasons[2].label, '2011');
      expect(seasons[2].nextChapter, '340');
    });

    test('Re:Zero: pure volume coverage is dropped (chapters only)', () {
      final seasons = MangaOrder.parse(
        'Vol 1 (S1) / Vol 9 (S2P1) / Vol 16 (S3P1) / Vol 21 (S4P1)',
        'Vol 9 (S1) / Vol 15 (S2P2) / Vol 20 (S3P2) / Vol 25 (S4P2) Anime abridged',
      );
      expect(seasons, isEmpty);
    });

    test('volume-only seasons fill chapters from chaptered neighbours', () {
      final seasons = MangaOrder.parse(
        'Vol 1 (S1) / Vol 6, Chap 51 (S2) / Vol 11, Chap 101 (S3)',
        'Vol 5 (S1) / Vol 10 (S2) / Vol 15, Chap 150 (S3)',
      );
      expect(seasons.length, 3);
      // S1 has no chapter text at all; its end is derived from S2's start.
      expect(seasons[0].startChapterLabel, isNull);
      expect(seasons[0].endChapterLabel, '50');
      expect(seasons[0].nextChapter, '51');
      // S2's end is derived from S3's start.
      expect(seasons[1].startChapterLabel, '51');
      expect(seasons[1].endChapterLabel, '100');
      expect(seasons[1].nextChapter, '101');
      expect(seasons[2].nextChapter, '151');
    });

    test('Mushoku Tensei: only the chapter-backed season remains', () {
      final seasons = MangaOrder.parse(
        'Vol 1 (S1P1) / Vol 7 (S2P1) / Vol 13 (S3P1)',
        'Vol 6 (S1P2 + OVA) / Vol 12 (S2P2) / Vol 15, Chap 5 (S3P1)',
      );
      // S1/S2 are volume-only with no chaptered neighbour to infer
      // from, so chapters-only drops them. S3 keeps its real end chapter.
      expect(seasons.length, 1);
      expect(seasons.single.startChapterLabel, isNull);
      expect(seasons.single.endChapterLabel, '5');
      expect(seasons.single.nextChapter, '6');
    });

    test('Haikyuu: S3+OVA end aligns with the S3 start', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1) / Vol 8, Chap 72 (S2) / Vol 17, Chap 150 (S3) / Vol 23, Chap 207 (S4P1) / Vol 33, Chap 293 (Dumpster Battle)',
        'Vol 8, Chap 71 (S1) / Vol 17, Chap 149 (S2) / Vol 23, Chap 206 (S3+OVA) / Vol 33, Chap 292 (S4P2) / Vol 37, Chap 325 (Dumpster Battle) Abridged',
      );
      expect(seasons.length, 5);
      expect(
        seasons.map((s) => s.nextChapter),
        ['72', '150', '207', '293', '326'],
      );
    });

    test('Dragon Ball Z: slash inside the label stays one entry', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Dragon Ball) / Vol 17, Chap 195  (DBZ/Kai)',
        'Vol 16, Chap 194 (Dragon Ball) / Vol 42, Chap 519 (DBZ/Kai)',
      );
      expect(seasons.length, 2);
      expect(seasons[1].label, 'DBZ/Kai');
      expect(seasons[1].nextChapter, '520');
    });

    test('one season entry absorbs split part ends', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1) / Vol 6, Chap 51 (S2)',
        'Vol 5, Chap 50 (S1) / Vol 9, Chap 75 (S2P1) / Vol 12, Chap 99 (S2P2)',
      );
      expect(seasons.length, 2);
      expect(seasons[1].label, 'S2');
      expect(seasons[1].startChapterLabel, '51');
      expect(seasons[1].endChapterLabel, '99');
      expect(seasons[1].nextChapter, '100');
    });

    test('split part starts derive ends from the season-level end', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1) / Vol 6, Chap 51 (S2P1) / Vol 9, Chap 76 (S2P2)',
        'Vol 5, Chap 50 (S1) / Vol 12, Chap 99 (S2)',
      );
      expect(seasons.length, 3);
      expect(seasons[1].label, 'S2P1');
      expect(seasons[1].endChapterLabel, '75');
      expect(seasons[1].nextChapter, '76');
      expect(seasons[2].label, 'S2P2');
      expect(seasons[2].startChapterLabel, '76');
      expect(seasons[2].endChapterLabel, '99');
      expect(seasons[2].nextChapter, '100');
    });

    test('part labels match across naming styles', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Season 1 Part 1) / Vol 4, Chap 40 (Season 1 Part 2)',
        'Vol 3, Chap 39 (S1P1) / Vol 6, Chap 80 (S1P2)',
      );
      expect(seasons.length, 2);
      expect(seasons.map((s) => s.nextChapter), ['40', '81']);
    });

    test('cour parts pair by cour number', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (Cour 1) / Vol 5, Chap 50 (Cour 2)',
        'Vol 4, Chap 49 (Cour 1) / Vol 9, Chap 99 (Cour 2)',
      );
      expect(seasons.length, 2);
      expect(seasons.map((s) => s.nextChapter), ['50', '100']);
    });

    test('next season starting on the end chapter continues there', () {
      final seasons = MangaOrder.parse(
        'Vol 3, Chap 22 (S2) / Vol 8, Chap 70 (S3)',
        'Vol 8, Chap 70 (S2) / Vol 14, Chap 124 (S3)',
      );
      expect(seasons.length, 2);
      expect(seasons[0].nextChapter, '70');
      expect(seasons[1].nextChapter, '125');
    });

    test('trailing skip notes are not separate seasons', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 0 (S1) / Vol 11, Chap 91 (S2) / Vol 20, Chap 175 (S3P1)',
        'Vol 11, Chap 90 (S1) / Vol 20, Chap 174 (S2) / Vol 34, Chap 305 (S3P2) S3 abridged. / Skips Chap 256-262',
      );
      expect(seasons.length, 3);
      expect(seasons[2].label, 'S3');
      expect(seasons[2].endChapterLabel, '305');
      expect(seasons[2].nextChapter, '306');
    });

    test('fractional end chapter rounds up to the next chapter', () {
      final seasons = MangaOrder.parse(
        'Vol 1, Chap 1 (S1)',
        'Vol 5, Chap 90.5 (S1)',
      );
      expect(seasons.single.endChapterLabel, '90.5');
      expect(seasons.single.nextChapter, '91');
    });

    test('empty and null coverage produce no seasons', () {
      expect(MangaOrder.parse(null, null), isEmpty);
      expect(MangaOrder.parse('', 'null'), isEmpty);
      expect(MangaOrder.parse('null', 'null'), isEmpty);
    });
  });
}
