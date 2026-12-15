import 'package:anymex/utils/anime_adaptation_util.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MangaAnimeUtil.seriesTitleScore', () {
    test('exact title match scores 100', () {
      expect(
        MangaAnimeUtil.seriesTitleScore(
          {'title': 'ATTACK ON TITAN'},
          ['Attack on Titan'],
        ),
        100,
      );
    });

    test('romaji match scores 100', () {
      expect(
        MangaAnimeUtil.seriesTitleScore(
          {
            'title': 'Frieren',
            'romanized_title': 'Sousou no Frieren',
          },
          ['Frieren: Beyond Journey\'s End', 'Sousou no Frieren'],
        ),
        100,
      );
    });

    test('containment scores 80', () {
      expect(
        MangaAnimeUtil.seriesTitleScore(
          {'title': 'Demon Slayer'},
          ['Demon Slayer: Kimetsu no Yaiba'],
        ),
        80,
      );
    });

    test('unrelated titles score low', () {
      expect(
        MangaAnimeUtil.seriesTitleScore(
          {'title': 'Naruto'},
          ['Attack on Titan'],
        ),
        lessThan(50),
      );
    });

    test('secondary titles are considered', () {
      expect(
        MangaAnimeUtil.seriesTitleScore(
          {
            'title': 'Shingeki no Kyojin',
            'secondary_titles': {
              'unknown': [
                {'title': 'Attack on Titan'},
              ],
            },
          },
          ['Attack on Titan'],
        ),
        100,
      );
    });
  });
}
