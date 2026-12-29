import 'dart:convert';
import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/utils/logger.dart';

import 'package:anymex/database/isar_models/episode.dart';
import 'package:flutter/material.dart';

class Kitsu {
  static Future<List<Episode>> fetchKitsuEpisodes(
      String id, List<Episode> episodes) async {
    final query = '''
    query {
      lookupMapping(externalId: $id, externalSite: ANILIST_ANIME) {
        __typename
        ... on Anime {
          id
          episodes(first: 2000) {
            nodes {
              number
              titles {
                canonicalLocale
              }
              description
              thumbnail {
                original {
                  url
                }
              }
            }
          }
        }
      }
    }
    ''';

    final result = (await fetchFromKitsu(query));
    if (result == null) {
      Logger.i("Yeah so it didnt really go well, not found on kitsu as well");
      return episodes;
    }
    final kitsuEpisodes = result['data']['episodes']['nodes'];
    final count = kitsuEpisodes.length < episodes.length
        ? kitsuEpisodes.length
        : episodes.length;
    for (int i = 0; i < count; i++) {
      final episode = episodes[i];
      if (episode.title?.trim().isEmpty ?? true) {
        episode.title =
            kitsuEpisodes[i]?['titles']?['canonicalLocale'] ?? episode.title;
      }
      if (episode.thumbnail?.trim().isEmpty ?? true) {
        episode.thumbnail = kitsuEpisodes[i]?['thumbnail']?['original']?['url'] ??
            episode.thumbnail;
      }
      if (episode.desc?.trim().isEmpty ?? true) {
        episode.desc = kitsuEpisodes[i]?['description'] ?? episode.desc;
      }
    }
    return episodes;
  }

  static Future<dynamic> fetchFromKitsu(String query) async {
    final headers = {
      "Content-Type": "application/json",
      "Accept": "application/json",
    };

    try {
      final response = await NetworkManager.instance.compatibleClient.post(
        Uri.parse('https://kitsu.io/api/graphql'),
        headers: headers,
        body: jsonEncode({"query": query}),
      );
      final json = jsonDecode(response.body);
      return json;
    } catch (e) {
      debugPrint("Error fetching Kitsu data: $e");
      return null;
    }
  }
}
