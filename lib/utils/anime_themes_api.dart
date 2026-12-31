import 'dart:convert';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/animethemes/anime_theme.dart';
import 'package:anymex/utils/logger.dart';
import 'package:http/http.dart' as http;

class AnimeThemesAPI {
  static const String graphqlUrl = 'https://graphql.animethemes.moe';
  static final Map<String, List<AnimeTheme>> _themesCache = {};

  static const String _themeFieldsFragment = '''
    animethemes {
      id
      type
      sequence
      slug
      group {
        name
        slug
      }
      song {
        title {
          romaji
          native
        }
        performances {
          artist {
            name {
              main
              native
            }
            slug
          }
          as
        }
      }
      animethemeentries {
        version
        episodes
        notes
        nsfw
        spoiler
        videos {
          nodes {
            id
            basename
            link
            tags
            resolution
            nc
            subbed
            uncen
            audio {
              id
              basename
              link
              size
            }
          }
        }
      }
    }
  ''';

  static Future<List<AnimeTheme>> searchAnimeThemes(
    String id, {
    ServicesType? serviceType,
    String? idMal,
    String? fallbackTitle,
  }) async {
    final key = '${serviceType?.name ?? 'anilist'}:${id.trim()}';
    if (_themesCache.containsKey(key)) {
      return _themesCache[key]!;
    }

    try {
      final int? primaryId = int.tryParse(id.trim());
      List<AnimeTheme> result = [];

      if (primaryId != null) {
        final primarySite =
            serviceType == ServicesType.mal ? 'MAL' : 'ANILIST';
        result = await _fetchByExternalSite(primarySite, primaryId);
      }

      if (result.isEmpty && idMal != null && idMal.trim().isNotEmpty) {
        final malInt = int.tryParse(idMal.trim());
        if (malInt != null &&
            !(serviceType == ServicesType.mal && malInt == primaryId)) {
          result = await _fetchByExternalSite('MAL', malInt);
        }
      }

      if (result.isEmpty &&
          fallbackTitle != null &&
          fallbackTitle.trim().isNotEmpty &&
          fallbackTitle.trim() != '?' &&
          fallbackTitle.trim() != '??') {
        result = await _searchByTitle(fallbackTitle.trim());
      }

      _themesCache[key] = result;
      return result;
    } catch (e) {
      Logger.e('[AnimeThemesAPI] Error searching anime themes: $e');
      return [];
    }
  }

  static Future<List<AnimeTheme>> _fetchByExternalSite(
    String site,
    int externalId,
  ) async {
    const query = '''
      query (\$site: ResourceSite!, \$ids: [Int!]) {
        findAnimeByExternalSite(site: \$site, id: \$ids) {
          id
          $_themeFieldsFragment
        }
      }
    ''';

    final data = await _postGraphQl(query, {
      'site': site,
      'ids': [externalId],
    });
    final list = data?['findAnimeByExternalSite'] as List?;
    if (list == null || list.isEmpty) return [];
    return _parseThemesFromAnimeNode(list.first);
  }

  static Future<List<AnimeTheme>> _searchByTitle(String title) async {
    const query = '''
      query (\$search: String!) {
        search(search: \$search, first: 1) {
          anime {
            id
            $_themeFieldsFragment
          }
        }
      }
    ''';

    final data = await _postGraphQl(query, {'search': title});
    final search = data?['search'] as Map<String, dynamic>?;
    final animeList = search?['anime'] as List?;
    if (animeList == null || animeList.isEmpty) return [];
    return _parseThemesFromAnimeNode(animeList.first);
  }

  static Future<Map<String, dynamic>?> _postGraphQl(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final response = await http
        .post(
          Uri.parse(graphqlUrl),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: json.encode({
            'query': query,
            'variables': variables,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      Logger.e('[AnimeThemesAPI] HTTP ${response.statusCode}: ${response.body}');
      return null;
    }

    final decoded = json.decode(response.body);
    if (decoded is Map<String, dynamic>) {
      return decoded['data'] as Map<String, dynamic>?;
    }
    return null;
  }

  static List<AnimeTheme> _parseThemesFromAnimeNode(dynamic animeNode) {
    if (animeNode is! Map<String, dynamic>) return [];
    final themesData = animeNode['animethemes'];
    if (themesData is! List) return [];
    return themesData
        .whereType<Map<String, dynamic>>()
        .map(AnimeTheme.fromGraphQl)
        .toList();
  }
}
