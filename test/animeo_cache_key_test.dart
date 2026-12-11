import 'package:anymex/ai/animeo.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression tests for #669: `getAiRecommendations()` built its cache key
/// without the [AnimeSproutOptions] flags, so changing recommendation
/// filters returned stale page-1 results fetched under the old options.
void main() {
  String keyFor({
    bool isManga = false,
    int page = 1,
    String userName = 'cosmic',
    bool isAL = true,
    bool isAdult = false,
    AnimeSproutOptions options = const AnimeSproutOptions(),
  }) =>
      recommendationCacheKey(
        isManga: isManga,
        page: page,
        userName: userName,
        isAL: isAL,
        isAdult: isAdult,
        options: options,
      );

  group('recommendationCacheKey', () {
    test('anime page 1 embeds the default sprout flags', () {
      expect(keyFor(), contains('exs=1,movies=1,specials=1,music=0'));
    });

    test('toggling any single flag changes the anime page-1 key', () {
      final variants = <AnimeSproutOptions>[
        const AnimeSproutOptions(extraSeasons: false),
        const AnimeSproutOptions(movies: false),
        const AnimeSproutOptions(specials: false),
        const AnimeSproutOptions(music: true),
      ];
      final base = keyFor();
      for (final options in variants) {
        expect(keyFor(options: options), isNot(base),
            reason: 'expected a distinct cache key for $options');
      }
    });

    test('manga keys ignore sprout options (never fetched for manga)', () {
      const options = AnimeSproutOptions(movies: false, music: true);
      expect(keyFor(isManga: true, options: options), keyFor(isManga: true));
    });

    test('anime page 2+ keys ignore sprout options (page-1-only fetch)', () {
      const options = AnimeSproutOptions(extraSeasons: false, music: true);
      expect(keyFor(page: 2, options: options), keyFor(page: 2));
    });

    test('base dimensions still discriminate', () {
      final base = keyFor();
      expect(keyFor(userName: 'other'), isNot(base));
      expect(keyFor(isAL: false), isNot(base));
      expect(keyFor(isAdult: true), isNot(base));
      expect(keyFor(isManga: true, page: 2), isNot(base));
    });
  });

  group('AnimeSproutOptions.cacheKeySegment', () {
    test('defaults', () {
      expect(const AnimeSproutOptions().cacheKeySegment,
          'exs=1,movies=1,specials=1,music=0');
    });

    test('all flags flipped', () {
      expect(
        const AnimeSproutOptions(
          extraSeasons: false,
          movies: false,
          specials: false,
          music: true,
        ).cacheKeySegment,
        'exs=0,movies=0,specials=0,music=1',
      );
    });
  });
}
