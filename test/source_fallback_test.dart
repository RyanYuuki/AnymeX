import 'dart:async';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/source/cloudflare_challenge.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/controllers/source/source_mapper.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex_extension_runtime_bridge/Services/Aniyomi/Models/Source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Source _source(String id) =>
    Source(id: id, name: 'Source $id', itemType: ItemType.anime);

Media _media(String title) =>
    Media(serviceType: ServicesType.extensions, title: title);
/// Fake extension source whose [Source.methods] resolves to itself, so
/// [SourceMapper.mapMediaWithSource] can search it without the extension
/// runtime / GetX service registration.
class _FakeSource extends Source implements SourceMethods {
  _FakeSource({
    required String id,
    this.responder,
    this.errorToThrow,
    this.delay = Duration.zero,
  }) : super(id: id, name: 'Fake $id', itemType: ItemType.anime);

  final List<XMedia> Function(String query)? responder;
  final Object? Function(String query)? errorToThrow;
  final Duration delay;
  int searchCalls = 0;

  @override
  Source get source => this;

  @override
  Future<Pages> search(
    String query,
    int page,
    List<dynamic> filters, {
    SourceParams? parameters,
  }) async {
    searchCalls++;
    if (delay > Duration.zero) await Future.delayed(delay);
    final error = errorToThrow?.call(query);
    if (error != null) throw error;
    return Pages(list: responder?.call(query) ?? const []);
  }

  @override
  Future<XMedia> getDetail(XMedia media, {SourceParams? parameters}) async =>
      media;

  @override
  Future<List<XEpisode>> getSeasonEpisodes(XSeason season,
          {SourceParams? parameters}) async =>
      const [];

  @override
  Future<XMedia?> resolveUrl(String url) async => null;

  @override
  Future<Pages> getPopular(int page, {SourceParams? parameters}) async =>
      Pages(list: const []);

  @override
  Future<Pages> getLatestUpdates(int page, {SourceParams? parameters}) async =>
      Pages(list: const []);

  @override
  Future<List<PageUrl>> getPageList(XEpisode episode,
          {SourceParams? parameters}) async =>
      const [];

  @override
  Future<List<Video>> getVideoList(XEpisode episode,
          {SourceParams? parameters}) async =>
      const [];

  @override
  Stream<Video>? getVideoListStream(XEpisode episode,
          {SourceParams? parameters}) =>
      null;

  @override
  Future<List<dynamic>> getFilterList() async => const [];

  @override
  Future<void> stopHttpServer() async {}

  @override
  Future<String?> getNovelContent(String chapterTitle, String chapterId,
          {SourceParams? parameters}) async =>
      null;

  @override
  Future<void> cancelRequest(String token) async {}

  @override
  Future<List<SourcePreference>> getPreference() async => const [];

  @override
  Future<bool> setPreference(SourcePreference pref, dynamic value) async =>
      true;
}

void main() {
  group('SourceController.buildSourceFallbackOrder', () {
    test('sticky first, then preferred, then installed in order', () {
      final s1 = _source('1');
      final s2 = _source('2');
      final s3 = _source('3');
      final s4 = _source('4');

      final order = SourceController.buildSourceFallbackOrder(
        installed: [s1, s2, s3, s4],
        sticky: s3,
        preferred: s2,
        active: s2,
      );

      expect(order.map((s) => s.id), ['3', '2', '1', '4']);
    });

    test('de-duplicates the same source reached via several slots', () {
      final s1 = _source('1');
      final s2 = _source('2');

      final order = SourceController.buildSourceFallbackOrder(
        installed: [s1, s2],
        sticky: s1,
        preferred: s1,
        active: s1,
      );

      expect(order.map((s) => s.id), ['1', '2']);
    });

    test('expands ASource parents into their language sub-sources', () {
      final sub1 = ASource(id: 'en', name: 'Multi EN', itemType: ItemType.anime);
      final sub2 = ASource(id: 'hi', name: 'Multi HI', itemType: ItemType.anime);
      final parent = ASource(
        id: 'parent',
        name: 'Multi',
        itemType: ItemType.anime,
      )..langs = [sub1, sub2];
      final other = _source('9');

      final order = SourceController.buildSourceFallbackOrder(
        installed: [parent, other],
        preferred: sub2,
      );

      expect(order.map((s) => s.id), ['hi', 'en', '9']);
    });

    test('empty when nothing is installed or available', () {
      expect(
        SourceController.buildSourceFallbackOrder(installed: const []),
        isEmpty,
      );
    });

    group('fallback disabled', () {
      test('only the preferred source is tried', () {
        final s1 = _source('1');
        final s2 = _source('2');

        final order = SourceController.buildSourceFallbackOrder(
          installed: [s1, s2],
          sticky: s1,
          preferred: s2,
          active: s1,
          fallbackEnabled: false,
        );

        expect(order.map((s) => s.id), ['2']);
      });

      test('falls back to sticky, then active, when no preferred source', () {
        final s1 = _source('1');
        final s2 = _source('2');
        final s3 = _source('3');

        expect(
          SourceController.buildSourceFallbackOrder(
            installed: [s1, s2, s3],
            sticky: s2,
            active: s1,
            fallbackEnabled: false,
          ).map((s) => s.id),
          ['2'],
        );
        expect(
          SourceController.buildSourceFallbackOrder(
            installed: [s1, s2, s3],
            active: s3,
            fallbackEnabled: false,
          ).map((s) => s.id),
          ['3'],
        );
      });

      test('empty when no source is available at all', () {
        expect(
          SourceController.buildSourceFallbackOrder(
            installed: [_source('1')],
            fallbackEnabled: false,
          ),
          isEmpty,
        );
      });
    });
  });

  group('SourceMapper.mapMediaAcrossSources', () {
    test('moves past errors and no-matches, stops at first confident', () async {
      final candidates = [_source('1'), _source('2'), _source('3'), _source('4')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          return switch (source.id) {
            '1' => SourceMappingResult(source: source, error: 'boom'),
            '2' => SourceMappingResult(
                source: source,
                fallbackMedia: _media('Some Fallback'),
                score: 0.5,
              ),
            '3' => SourceMappingResult(
                source: source,
                media: _media('Frieren'),
                score: 1.0,
              ),
            _ => SourceMappingResult(
                source: source,
                media: _media('Never Reached'),
                score: 1.0,
              ),
          };
        },
      );

      expect(result.media?.title, 'Frieren');
      expect(result.source?.id, '3');
      expect(tried, ['1', '2', '3'], reason: 'source 4 must not be tried');
    });

    test('returns the best fallback when nothing is confident', () async {
      final candidates = [_source('1'), _source('2'), _source('3')];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async => switch (source.id) {
          '1' => SourceMappingResult(
              source: source,
              fallbackMedia: _media('Weak'),
              score: 0.4,
            ),
          '2' => SourceMappingResult(
              source: source,
              fallbackMedia: _media('Stronger'),
              score: 0.65,
            ),
          _ => const SourceMappingResult(),
        },
      );

      expect(result.media, isNull);
      expect(result.fallbackMedia?.title, 'Stronger');
      expect(result.score, 0.65);
      expect(result.source?.id, '2');
    });

    test('reports an error only when every source errored', () async {
      final candidates = [_source('1'), _source('2')];

      final allError = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async =>
            SourceMappingResult(source: source, error: 'down'),
      );
      expect(allError.error, 'down');
      expect(allError.fallbackMedia, isNull);

      final mixed = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async => source.id == '1'
            ? SourceMappingResult(source: source, error: 'down')
            : const SourceMappingResult(),
      );
      expect(mixed.error, isNull);
    });

    test('stops immediately when interrupted', () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          if (source.id == '2') {
            return SourceMappingResult(source: source, interrupted: true);
          }
          return const SourceMappingResult();
        },
      );

      expect(result.interrupted, isTrue);
      expect(tried, ['1', '2']);
    });
  });

  group('SourceMapper.mapMediaWithSource', () {
    Future<SourceMappingResult> mapWith(_FakeSource source) {
      return SourceMapper.mapMediaWithSource(
        source,
        ['Frieren*ANIME', 'Frieren'],
        RxString(''),
        mediaId: '123',
        type: ItemType.anime,
        registerToken: (k, t, s) {},
      );
    }

    test('exact title is a confident match tagged with its source', () async {
      final source = _FakeSource(
        id: 'good',
        responder: (_) => [
          XMedia(
            title: 'Frieren',
            url: 'https://example.com/frieren',
            description: 'desc',
          ),
        ],
      );

      final result = await mapWith(source);

      expect(result.isConfident, isTrue);
      expect(result.media?.id, 'https://example.com/frieren');
      expect(result.media?.sourceId, 'good');
      expect(result.source?.id, 'good');
    });

    test('search throwing is an error result, not a crash', () async {
      final source = _FakeSource(
        id: 'bad',
        errorToThrow: (_) => StateError('network down'),
      );

      final result = await mapWith(source);

      expect(result.media, isNull);
      expect(result.error, contains('network down'));
    });

    test('slow search times out into an error result', () async {
      final source = _FakeSource(
        id: 'slow',
        delay: const Duration(milliseconds: 300),
        responder: (_) => [
          XMedia(title: 'Frieren', url: 'https://example.com/frieren'),
        ],
      );

      final result = await SourceMapper.mapMediaWithSource(
        source,
        ['Frieren*ANIME', 'Frieren'],
        RxString(''),
        mediaId: '123',
        type: ItemType.anime,
        searchTimeout: const Duration(milliseconds: 30),
        registerToken: (k, t, s) {},
      );

      expect(result.media, isNull);
      expect(result.error, contains('timed out'));
    });

    test('no results and unrelated results are not confident', () async {
      final empty = _FakeSource(id: 'empty', responder: (_) => const []);
      final emptyResult = await mapWith(empty);
      expect(emptyResult.media, isNull);
      expect(emptyResult.fallbackMedia, isNull);
      expect(emptyResult.error, isNull);

      final unrelated = _FakeSource(
        id: 'unrelated',
        responder: (_) => [
          XMedia(
            title: 'Naruto Shippuden',
            url: 'https://example.com/naruto',
            description: 'desc',
          ),
        ],
      );
      final unrelatedResult = await mapWith(unrelated);
      expect(unrelatedResult.isConfident, isFalse);
      expect(unrelatedResult.error, isNull);
    });

    test('cloudflare search failure is flagged blocked, generic is not',
        () async {
      final cf = _FakeSource(
        id: 'cf',
        errorToThrow: (_) =>
            Exception('403 - Just a moment... | Cloudflare'),
      );
      final cfResult = await mapWith(cf);
      expect(cfResult.cloudflareBlocked, isTrue);
      expect(cfResult.error, contains('Just a moment'));

      final generic = _FakeSource(
        id: 'generic',
        errorToThrow: (_) => StateError('network down'),
      );
      expect((await mapWith(generic)).cloudflareBlocked, isFalse);
    });
  });

  group('Cloudflare detection', () {
    test('challenge errors are detected', () {
      expect(
        isCloudflareChallengeError(
            Exception('503 Service Unavailable: Just a moment...')),
        isTrue,
      );
      expect(
        isCloudflareChallengeError('Attention Required! | Cloudflare'),
        isTrue,
      );
      expect(
        isCloudflareChallengeError(
            '<iframe src="https://challenges.cloudflare.com/turnstile">'),
        isTrue,
      );
      expect(
        isCloudflareChallengeError(const CloudflareChallengeException()),
        isTrue,
      );
    });

    test('generic failures are not Cloudflare challenges', () {
      expect(isCloudflareChallengeError(Exception('network down')), isFalse);
      // A bare status code with no Cloudflare markers is not enough.
      expect(isCloudflareChallengeError(Exception('403 Forbidden')), isFalse);
      expect(isCloudflareChallengeError(null), isFalse);
      expect(isCloudflareChallengeError(''), isFalse);
    });

    test('responses need a Cloudflare server header with 403/503', () {
      expect(isCloudflareChallengeResponse(403, 'cloudflare-nginx'), isTrue);
      expect(isCloudflareChallengeResponse(503, 'Cloudflare'), isTrue);
      expect(isCloudflareChallengeResponse(403, 'nginx'), isFalse);
      expect(isCloudflareChallengeResponse(200, 'cloudflare'), isFalse);
      expect(isCloudflareChallengeResponse(403, null), isFalse);
    });

    test('store remembers hits since a timestamp and clears', () {
      final store = CloudflareChallengeStore.instance;
      store.clear();
      final before = DateTime.now();
      expect(store.hasHitSince(before), isFalse);

      store.record('https://example.com/title');
      expect(store.hasHitSince(before), isTrue);
      expect(store.lastUrl, 'https://example.com/title');

      store.clear();
      expect(store.hasHitSince(before), isFalse);
      expect(store.lastUrl, isNull);
    });
  });

  group('SourceMapper.mapMediaAcrossSources Cloudflare', () {
    test('stops at the blocked source without a prompt handler', () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          return switch (source.id) {
            '2' => SourceMappingResult(
                source: source,
                error: 'Just a moment...',
                cloudflareBlocked: true,
              ),
            _ => const SourceMappingResult(),
          };
        },
      );

      expect(result.cloudflareBlocked, isTrue);
      expect(result.source?.id, '2');
      expect(tried, ['1', '2'], reason: 'source 3 must not be tried');
    });

    test('completed bypass retries the same source, then stops there',
        () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];
      var prompts = 0;

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          final attemptForSource = tried.where((id) => id == source.id).length;
          return switch (source.id) {
            '1' => SourceMappingResult(source: source, error: 'boom'),
            '2' => attemptForSource == 1
                ? SourceMappingResult(
                    source: source,
                    error: 'Just a moment...',
                    cloudflareBlocked: true,
                  )
                : SourceMappingResult(
                    source: source,
                    media: _media('Frieren'),
                    score: 1.0,
                  ),
            _ => SourceMappingResult(
                source: source,
                media: _media('Never Reached'),
                score: 1.0,
              ),
          };
        },
        onCloudflareChallenge: (source, blocked) async {
          prompts++;
          expect(source.id, '2');
          expect(blocked.cloudflareBlocked, isTrue);
          return true; // user completed the bypass
        },
      );

      expect(result.media?.title, 'Frieren');
      expect(result.source?.id, '2');
      expect(prompts, 1);
      expect(tried, ['1', '2', '2'],
          reason: 'chain restarts at the blocked source, source 3 untried');
    });

    test('dismissed bypass prompt stops the chain without retrying',
        () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          return switch (source.id) {
            '2' => SourceMappingResult(
                source: source,
                error: 'Just a moment...',
                cloudflareBlocked: true,
              ),
            _ => const SourceMappingResult(),
          };
        },
        onCloudflareChallenge: (source, blocked) async => false,
      );

      expect(result.cloudflareBlocked, isTrue);
      expect(result.source?.id, '2');
      expect(tried, ['1', '2']);
    });

    test('blocked again after bypass stops instead of prompting forever',
        () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];
      var prompts = 0;

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          return switch (source.id) {
            '2' => SourceMappingResult(
                source: source,
                error: 'Just a moment...',
                cloudflareBlocked: true,
              ),
            _ => const SourceMappingResult(),
          };
        },
        onCloudflareChallenge: (source, blocked) async {
          prompts++;
          return true;
        },
      );

      expect(result.cloudflareBlocked, isTrue);
      expect(prompts, 1);
      expect(tried, ['1', '2', '2']);
    });

    test('after bypass, a blocked source without the title resumes chain',
        () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          final attemptForSource = tried.where((id) => id == source.id).length;
          return switch (source.id) {
            '2' => attemptForSource == 1
                ? SourceMappingResult(
                    source: source,
                    error: 'Just a moment...',
                    cloudflareBlocked: true,
                  )
                : SourceMappingResult(source: source), // still no match
            '3' => SourceMappingResult(
                source: source,
                media: _media('Frieren'),
                score: 1.0,
              ),
            _ => const SourceMappingResult(),
          };
        },
        onCloudflareChallenge: (source, blocked) async => true,
      );

      expect(result.media?.title, 'Frieren');
      expect(result.source?.id, '3');
      expect(tried, ['1', '2', '2', '3']);
    });

    test('blocked source known to have the title stops the fallback',
        () async {
      final candidates = [_source('1'), _source('2'), _source('3')];
      final tried = <String>[];

      final result = await SourceMapper.mapMediaAcrossSources(
        candidates: candidates,
        attempt: (source) async {
          tried.add(source.id!);
          final attemptForSource = tried.where((id) => id == source.id).length;
          return switch (source.id) {
            '2' => attemptForSource == 1
                ? SourceMappingResult(
                    source: source,
                    media: _media('Frieren'),
                    error: 'Just a moment...',
                    cloudflareBlocked: true,
                    cloudflareHasTitle: true,
                  )
                : const SourceMappingResult(), // retry not confident
            '3' => SourceMappingResult(
                source: source,
                media: _media('Never Reached'),
                score: 1.0,
              ),
            _ => const SourceMappingResult(),
          };
        },
        onCloudflareChallenge: (source, blocked) async => true,
      );

      expect(result.cloudflareBlocked, isTrue);
      expect(result.cloudflareHasTitle, isTrue);
      expect(result.media?.title, 'Frieren');
      expect(tried, ['1', '2', '2'],
          reason: 'fallback must stop at the title-holding source');
    });
  });
}
