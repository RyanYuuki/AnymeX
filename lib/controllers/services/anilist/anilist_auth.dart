// ignore_for_file: invalid_use_of_protected_member

import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'package:anymex/utils/oauth_helper.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';

import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/sync/offline_sync_queue_service.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/services/anilist/anilist_error_handler.dart';
import 'package:anymex/database/comments/comments_db.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Anilist/anilist_notification.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Anilist/anilist_activity.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Anilist/anilist_user_settings.dart';
import 'package:anymex/models/Anilist/social_user.dart';
import 'package:anymex/controllers/services/anilist/anilist_cache.dart';
import 'package:anymex/controllers/services/anilist/anilist_rate_limiter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/notifications/notification_controller.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/controllers/network/network_manager.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class AnilistAuth extends GetxController {
  http.Client get _client => NetworkManager.instance.compatibleClient;
  RxBool isLoggedIn = false.obs;
  final RxInt unreadAnilistCount = 0.obs;
  Rx<Profile> profileData = Profile().obs;
  final offlineStorage = Get.find<OfflineStorageController>();

  Rx<TrackedMedia> currentMedia = TrackedMedia().obs;

  RxList<TrackedMedia> currentlyWatching = <TrackedMedia>[].obs;
  RxList<TrackedMedia> animeList = <TrackedMedia>[].obs;

  RxList<TrackedMedia> currentlyReading = <TrackedMedia>[].obs;
  RxList<TrackedMedia> mangaList = <TrackedMedia>[].obs;
  final Rx<Map<String, List<TrackedMedia>>> animeCustomLists =
      Rx<Map<String, List<TrackedMedia>>>({});
  final Rx<Map<String, List<TrackedMedia>>> mangaCustomLists =
      Rx<Map<String, List<TrackedMedia>>>({});
  final RxList<String> profileAnimeCustomLists = <String>[].obs;
  final RxList<String> profileMangaCustomLists = <String>[].obs;
  final RxBool isUserListsLoading = false.obs;
  int _userListsLoadDepth = 0;

  void _beginUserListsLoad() {
    _userListsLoadDepth++;
    isUserListsLoading.value = true;
  }

  void _endUserListsLoad() {
    if (_userListsLoadDepth > 0) _userListsLoadDepth--;
    isUserListsLoading.value = _userListsLoadDepth > 0;
  }

  final RxBool hasProfileCustomListsLoaded = false.obs;
  DateTime? get _rateLimitUntil => AnilistRateLimiter.instance.rateLimitUntil;
  set _rateLimitUntil(DateTime? val) {}
  AnilistUserSettings? cachedSettings;
  AnilistSettingsMetadata? cachedMetadata;

  String formatScore(double? rawScore, {bool isPoint100 = false}) {
    if (rawScore == null || rawScore == 0) return '0.0';
    final format = (isLoggedIn.value ? cachedSettings?.scoreFormat : null) ?? 'POINT_10_DECIMAL';
    final score100 = isPoint100
        ? rawScore
        : (rawScore <= 10.0 ? rawScore * 10.0 : rawScore);
    final score10 = isPoint100
        ? rawScore / 10.0
        : (rawScore > 10.0 ? rawScore / 10.0 : rawScore);
    switch (format) {
      case 'POINT_100':
        return score100.round().toString();
      case 'POINT_10_DECIMAL':
        return score10.toStringAsFixed(1);
      case 'POINT_10':
        return score10.round().toString();
      case 'POINT_5':
        return (score10 / 2.0).round().toString();
      case 'POINT_3':
        if (score100 >= 75) return ':)';
        if (score100 >= 35) return ':|';
        return ':(';
      default:
        return score10.toStringAsFixed(1);
    }
  }

  double convertNormalizedToFormat(double normalizedScore) {
    final format = (isLoggedIn.value ? cachedSettings?.scoreFormat : null) ?? 'POINT_10_DECIMAL';
    switch (format) {
      case 'POINT_100':
        return normalizedScore;
      case 'POINT_10_DECIMAL':
      case 'POINT_10':
        return normalizedScore / 10.0;
      case 'POINT_5':
        return normalizedScore / 20.0;
      case 'POINT_3':
        if (normalizedScore >= 75.0) return 3.0;
        if (normalizedScore >= 35.0) return 2.0;
        return 1.0;
      default:
        return normalizedScore / 10.0;
    }
  }

  void _handle403(http.Response response) {
    AnilistErrorHandler.handleResponse(response);
    final apiMessage = AnilistErrorHandler.extractErrorMessage(response.body);
    final message = apiMessage != null && apiMessage.isNotEmpty
        ? apiMessage
        : Get.context!.l10n.forbiddenError403;

    throw Exception(message);
  }

  Future<http.Response> _anilistPost({
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    int maxRetries = 3,
  }) async {
    const url = 'https://graphql.anilist.co';
    int attempt = 0;

    while (true) {
      if (_rateLimitUntil != null &&
          DateTime.now().isBefore(_rateLimitUntil!)) {
        final wait = _rateLimitUntil!.difference(DateTime.now());
        if (wait.inMilliseconds > 0) {
          await Future.delayed(wait);
        }
      }

      final response = await _client.post(
        Uri.parse(url),
        headers: headers,
        body: json.encode(body),
      );

      final resetEpoch =
          int.tryParse(response.headers['x-ratelimit-reset'] ?? '');
      if (resetEpoch != null && resetEpoch > 0) {
        final resetAt = DateTime.fromMillisecondsSinceEpoch(resetEpoch * 1000);
        if (_rateLimitUntil == null || resetAt.isAfter(_rateLimitUntil!)) {
          _rateLimitUntil = resetAt;
        }
      }

      if (response.statusCode != 429 || attempt >= maxRetries) {
        if (response.statusCode != 200) {
          AnilistErrorHandler.handleResponse(response);
        }
        return response;
      }

      final retryAfter = response.headers['retry-after'];
      final waitSeconds = retryAfter != null
          ? (int.tryParse(retryAfter) ?? (2 << attempt))
          : (2 << attempt);

      final retryUntil = DateTime.now().add(Duration(seconds: waitSeconds));
      if (_rateLimitUntil == null || retryUntil.isAfter(_rateLimitUntil!)) {
        _rateLimitUntil = retryUntil;
      }

      Logger.i(
          'AniList 429 rate limit hit, retry ${attempt + 1}/$maxRetries after ${waitSeconds}s');
      AnilistErrorHandler.handleResponse(response);
      await Future.delayed(Duration(seconds: waitSeconds));
      attempt++;
    }
  }

  Future<void> tryAutoLogin() async {
    isLoggedIn.value = false;
    final token = AuthKeys.authToken.get<String?>();
    if (token != null) {
      await fetchUserProfile();
      await fetchUserListsBatched();
      prefetchSettings();

      try {
        final commentumService = Get.find<CommentumService>();
        await commentumService.getUserRole();
      } catch (e) {
        Logger.i('Error checking Commentum role during auto login: $e');
      }

      if (Get.isRegistered<NotificationController>()) {
        Get.find<NotificationController>().loadAnilistNotifications();
      }
    }
  }

  DateTime? getExpiryFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;

      final payload = parts[1];
      String normalizedSource = base64Url.normalize(payload);
      final String decoded = utf8.decode(base64Url.decode(normalizedSource));
      final Map<String, dynamic> map = json.decode(decoded);

      if (map.containsKey('exp')) {
        return DateTime.fromMillisecondsSinceEpoch(map['exp'] * 1000);
      }
    } catch (e) {
      Logger.i('Error decoding token: $e');
    }
    return null;
  }

  Future<void> login(BuildContext context) async {
    final selectedMethod = await showLoginMethodSheet(
      context: context,
      title: context.l10n.loginToAnilist,
      serviceName: 'AniList',
      showTokenOption: true,
    );

    if (selectedMethod == null || !context.mounted) return;

    String clientId = dotenv.env['AL_CLIENT_ID'] ?? '';
    String clientSecret = dotenv.env['AL_CLIENT_SECRET'] ?? '';

    if (selectedMethod.startsWith('browser')) {
      final forceWebAuth = selectedMethod == 'browser_external';
      final url =
          'https://anilist.co/api/v2/oauth/authorize?client_id=$clientId&redirect_uri=anymex://callback&response_type=code';
      try {
        final result = await OauthHelper.authenticate(
          context: context,
          url: url,
          callbackUrlScheme: 'anymex',
          forceWebAuth: forceWebAuth,
        );
        if (result != null) {
          final code = Uri.parse(result).queryParameters['code'];
          if (code != null) {
            Logger.i("token found");
            await _exchangeCodeForToken(code, clientId, clientSecret);
          }
        }
      } catch (e) {
        Logger.i('Error during login: $e');
      }
    } else if (selectedMethod == 'token') {
      _showTokenInputDialog(context);
    }
  }

  void _showTokenInputDialog(BuildContext context) async {
    final TextEditingController tokenController = TextEditingController();
    final theme = context.colors;

    const url =
        'https://anilist.co/api/v2/oauth/authorize?client_id=35224&response_type=token';

    await launchUrlString(url);
    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: theme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: AnymeXText(
          context.l10n.loginWithToken,
          style: TextStyle(
            fontFamily: 'Linotte',
            fontWeight: FontWeight.bold,
            color: theme.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnymeXText(
              context.l10n.pleasePasteTheTokenFrom,
              style: TextStyle(
                fontFamily: 'Linotte',
                color: theme.onSurface.opaque(0.7),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: tokenController,
              decoration: InputDecoration(
                hintText: context.l10n.enterTokenHere,
                hintStyle: TextStyle(
                  fontFamily: 'Linotte',
                  color: theme.onSurface.opaque(0.5),
                ),
                filled: true,
                fillColor: theme.surfaceVariant,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              style: TextStyle(
                fontFamily: 'Linotte',
                color: theme.onSurface,
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: AnymeXText(
              context.l10n.actionCancel,
              style: TextStyle(
                fontFamily: 'Linotte',
                color: theme.onSurface.opaque(0.7),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final token = tokenController.text.trim();
              if (token.isNotEmpty) {
                Navigator.pop(context);
                try {
                  AuthKeys.authToken.set(token);
                  await fetchUserProfile();
                  await fetchUserAnimeList();
                  await fetchUserMangaList();
                  try {
                    final commentumService = Get.find<CommentumService>();
                    await commentumService.getUserRole();
                  } catch (e) {
                    Logger.i('Error checking Commentum role: $e');
                  }
                  if (Get.isRegistered<NotificationController>()) {
                    Get.find<NotificationController>().loadAnilistNotifications();
                  }
                } catch (e) {
                  Logger.i('Error saving token: $e');
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.primaryContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: AnymeXText(
              context.l10n.login,
              style: TextStyle(
                fontFamily: 'Linotte',
                fontWeight: FontWeight.bold,
                color: theme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exchangeCodeForToken(
      String code, String clientId, String clientSecret) async {
    final response = await _client.post(
      Uri.parse('https://anilist.co/api/v2/oauth/token'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: {
        'grant_type': 'authorization_code',
        'client_id': clientId,
        'client_secret': clientSecret,
        'redirect_uri': "anymex://callback",
        'code': code,
      },
    );
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final token = data['access_token'];
      AuthKeys.authToken.set(token);
      await fetchUserProfile();
      await fetchUserAnimeList();
      await fetchUserMangaList();
      try {
        final commentumService = Get.find<CommentumService>();
        await commentumService.getUserRole();
      } catch (e) {
        Logger.i('Error checking Commentum role: $e');
      }
      if (Get.isRegistered<NotificationController>()) {
        Get.find<NotificationController>().loadAnilistNotifications();
      }
    } else {
      throw Exception('Failed to exchange code for token: ${response.body}');
    }
  }

  Future<void> fetchUserProfile({bool force = false}) async {
    final token = AuthKeys.authToken.get<String?>();

    if (token == null) {
      Logger.i('No token found');
      return;
    }

    if (!force) {
      final cached = await AnilistCache.instance.get('user_profile');
      if (cached != null) {
        final userProfile = Profile.fromJson(cached);
        userProfile.tokenExpiry = getExpiryFromToken(token);
        profileData.value = userProfile;
        cachedSettings = AnilistUserSettings.fromJson(cached);
        syncProfileCustomListNames(cachedSettings);
        unreadAnilistCount.value =
            cached['unreadNotificationCount'] as int? ?? 0;
        isLoggedIn.value = true;
        CommentsDatabase().login();
        return;
      }
    }

    const query = '''
  query {
    Viewer {
      id
      unreadNotificationCount
      name
      about(asHtml: true)
      aboutMarkdown: about
      donatorTier
      donatorBadge
      createdAt
      avatar {
        large
      }
      bannerImage
      statistics {
        anime {
          count
          episodesWatched
          meanScore
          minutesWatched
          standardDeviation
          scores(sort: MEAN_SCORE) { score count meanScore minutesWatched }
          formats { format count meanScore minutesWatched }
          statuses { status count meanScore minutesWatched }
          countries { country count meanScore minutesWatched }
          lengths { length count meanScore minutesWatched }
          releaseYears { releaseYear count meanScore minutesWatched }
          startYears { startYear count meanScore minutesWatched }
          genres(sort: COUNT_DESC) { genre count meanScore minutesWatched }
          tags(sort: COUNT_DESC) { tag { name } count meanScore minutesWatched }
          voiceActors(sort: COUNT_DESC) { voiceActor { id name { userPreferred full } image { medium } } count meanScore minutesWatched }
          studios(sort: COUNT_DESC) { studio { id name } count meanScore minutesWatched }
          staff(sort: COUNT_DESC) { staff { id name { userPreferred full } image { medium } } count meanScore minutesWatched }
        }
        manga {
          count
          chaptersRead
          volumesRead
          meanScore
          standardDeviation
          scores(sort: MEAN_SCORE) { score count meanScore chaptersRead }
          formats { format count meanScore chaptersRead }
          statuses { status count meanScore chaptersRead }
          countries { country count meanScore chaptersRead }
          lengths { length count meanScore chaptersRead }
          releaseYears { releaseYear count meanScore chaptersRead }
          startYears { startYear count meanScore chaptersRead }
          genres(sort: COUNT_DESC) { genre count meanScore chaptersRead }
          tags(sort: COUNT_DESC) { tag { name } count meanScore chaptersRead }
          staff(sort: COUNT_DESC) { staff { id name { userPreferred full } image { medium } } count meanScore chaptersRead }
        }
      }
      favourites {
        anime {
          pageInfo { total }
          nodes {
            id
            title { userPreferred english romaji }
            coverImage { large }
            averageScore
            format
          }
        }
        manga {
          pageInfo { total }
          nodes {
            id
            title { userPreferred english romaji }
            coverImage { large }
            averageScore
            format
          }
        }
        characters {
          nodes {
            id
            name { userPreferred full }
            image { large medium }
          }
        }
        staff {
          nodes {
            id
            name { full userPreferred }
            image { large }
          }
        }
        studios {
          nodes {
            id
            name
          }
        }
      }
      stats {
        activityHistory {
          date
          amount
          level
        }
      }
      options {
        titleLanguage
        staffNameLanguage
        activityMergeTime
        displayAdultContent
        airingNotifications
        restrictMessagesToFollowing
        timezone
      }
      mediaListOptions {
        scoreFormat
        rowOrder
        animeList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
          advancedScoring
          advancedScoringEnabled
        }
        mangaList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
        }
      }
    }
  }
  ''';

    try {
      final viewerData = await AnilistCache.instance.deduplicate(
        'user_profile',
        () async {
          final response = await _client.post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({'query': query}),
          );

          if (response.statusCode == 200) {
            final data = json.decode(response.body);
            return data['data']['Viewer'] as Map<String, dynamic>?;
          } else if (response.statusCode == 403) {
            _handle403(response);
          } else {
            Logger.i('Failed to load user profile: ${response.statusCode}');
            throw Exception('Failed to load user profile');
          }
          return null;
        },
      );

      if (viewerData != null) {
        final userProfile = Profile.fromJson(viewerData);
        userProfile.tokenExpiry = getExpiryFromToken(token);
        profileData.value = userProfile;
        cachedSettings = AnilistUserSettings.fromJson(viewerData);
        syncProfileCustomListNames(cachedSettings);
        unreadAnilistCount.value =
            viewerData['unreadNotificationCount'] as int? ?? 0;
        isLoggedIn.value = true;

        Logger.i(
            'User profile fetched: ${userProfile.name} (ID: ${userProfile.id})');

        AnilistCache.instance.put(
          'user_profile',
          viewerData,
          ttl: const Duration(minutes: 15),
          persist: true,
        );

        CommentsDatabase().login();
        if (Get.isRegistered<NotificationController>()) {
          Get.find<NotificationController>().loadAnilistNotifications();
        }
      }
    } catch (e) {
      Logger.i('Error fetching user profile: $e');
    }
  }

  void syncProfileCustomListNames(AnilistUserSettings? userSettings) {
    if (userSettings == null) return;
    profileAnimeCustomLists.assignAll(userSettings.animeCustomLists);
    profileMangaCustomLists.assignAll(userSettings.mangaCustomLists);
    hasProfileCustomListsLoaded.value = true;
  }

  void prefetchSettings() {
    if (cachedSettings != null) {
      syncProfileCustomListNames(cachedSettings);
    }
    fetchUserSettings().catchError((_) => null);
    if (cachedMetadata == null) {
      fetchSettingsMetadata()
          .then((m) => cachedMetadata = m)
          .catchError((_) => null);
    }
  }

  Future<AnilistUserSettings?> fetchUserSettings() async {
    const query = r'''
  query {
    Viewer {
      about
      options {
        titleLanguage
        staffNameLanguage
        activityMergeTime
        displayAdultContent
        airingNotifications
        restrictMessagesToFollowing
        timezone
      }
      mediaListOptions {
        scoreFormat
        rowOrder
        animeList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
          advancedScoring
          advancedScoringEnabled
        }
        mangaList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
        }
      }
    }
  }
  ''';

    try {
      final token = _requireAuthToken();

      final response = await _anilistPost(
        headers: _anilistAuthHeaders(token),
        body: {'query': query},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        _throwIfGraphQlErrors(data, Get.context!.l10n.failedToFetchSettings);

        final viewer = data['data']?['Viewer'] as Map<String, dynamic>?;
        if (viewer == null) return null;
        final parsed = AnilistUserSettings.fromJson(viewer);
        cachedSettings = parsed;
        syncProfileCustomListNames(parsed);
        return parsed;
      }

      if (response.statusCode == 403) {
        _handle403(response);
      }

      throw Exception(
          'Failed to fetch AniList settings (${response.statusCode})');
    } catch (e) {
      Logger.e('Error fetching AniList settings: $e');
      rethrow;
    }
  }

  Future<AnilistSettingsMetadata?> fetchSettingsMetadata() async {
    const query = r'''
  query SettingsMetadata {
    titleLanguage: __type(name: "UserTitleLanguage") {
      enumValues { name }
    }
    staffNameLanguage: __type(name: "UserStaffNameLanguage") {
      enumValues { name }
    }
    scoreFormat: __type(name: "ScoreFormat") {
      enumValues { name }
    }
    mediaFormat: __type(name: "MediaFormat") {
      enumValues { name }
    }
  }
  ''';

    try {
      final cached = await AnilistCache.instance.get('settings_metadata');
      if (cached != null) {
        return AnilistSettingsMetadata.fromJson(cached);
      }

      final payload = await AnilistCache.instance.deduplicate(
        'settings_metadata',
        () async {
          final token = _requireAuthToken();
          final response = await _anilistPost(
            headers: _anilistAuthHeaders(token),
            body: {'query': query},
          );

          if (response.statusCode == 200) {
            final data = json.decode(response.body) as Map<String, dynamic>;
            _throwIfGraphQlErrors(data, Get.context!.l10n.failedToFetchSettingsMetadata);

            final result = data['data'] as Map<String, dynamic>?;
            if (result != null && result.isNotEmpty) {
              AnilistCache.instance.put(
                'settings_metadata',
                result,
                ttl: const Duration(days: 7),
                persist: true,
              );
            }
            return result;
          }

          if (response.statusCode == 403) {
            _handle403(response);
          }

          throw Exception(
              'Failed to fetch AniList settings metadata (${response.statusCode})');
        },
      );

      if (payload == null || payload.isEmpty) return null;
      return AnilistSettingsMetadata.fromJson(payload);
    } catch (e) {
      Logger.e('Error fetching AniList settings metadata: $e');
      return null;
    }
  }

  Future<AnilistUserSettings?> updateUserSettings(
      AnilistUserSettings settings) async {
    const mutation = r'''
  mutation UpdateSettings(
    $about: String,
    $titleLanguage: UserTitleLanguage,
    $staffNameLanguage: UserStaffNameLanguage,
    $activityMergeTime: Int,
    $displayAdultContent: Boolean,
    $airingNotifications: Boolean,
    $scoreFormat: ScoreFormat,
    $rowOrder: String,
    $splitCompletedAnime: Boolean,
    $splitCompletedManga: Boolean,
    $restrictMessagesToFollowing: Boolean,
    $advancedScoringEnabled: Boolean,
    $advancedScoring: [String],
    $animeCustomLists: [String],
    $mangaCustomLists: [String],
    $animeSectionOrder: [String],
    $mangaSectionOrder: [String],
    $animeTheme: String,
    $mangaTheme: String
  ) {
    UpdateUser(
      about: $about,
      titleLanguage: $titleLanguage,
      staffNameLanguage: $staffNameLanguage,
      activityMergeTime: $activityMergeTime,
      displayAdultContent: $displayAdultContent,
      airingNotifications: $airingNotifications,
      restrictMessagesToFollowing: $restrictMessagesToFollowing,
      scoreFormat: $scoreFormat,
      rowOrder: $rowOrder,
      animeListOptions: {
        splitCompletedSectionByFormat: $splitCompletedAnime,
        sectionOrder: $animeSectionOrder,
        theme: $animeTheme,
        customLists: $animeCustomLists,
        advancedScoringEnabled: $advancedScoringEnabled,
        advancedScoring: $advancedScoring
      },
      mangaListOptions: {
        splitCompletedSectionByFormat: $splitCompletedManga,
        sectionOrder: $mangaSectionOrder,
        theme: $mangaTheme,
        customLists: $mangaCustomLists
      }
    ) {
      about
      options {
        titleLanguage
        staffNameLanguage
        activityMergeTime
        displayAdultContent
        airingNotifications
        restrictMessagesToFollowing
        timezone
      }
      mediaListOptions {
        scoreFormat
        rowOrder
        animeList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
          advancedScoring
          advancedScoringEnabled
        }
        mangaList {
          splitCompletedSectionByFormat
          sectionOrder
          theme
          customLists
        }
      }
    }
  }
  ''';

    try {
      final token = _requireAuthToken();

      final variables = settings.toGraphQlVariables();
      Logger.i('updateUserSettings variables: $variables');

      final response = await _anilistPost(
        headers: _anilistAuthHeaders(token),
        body: {
          'query': mutation,
          'variables': variables,
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        _throwIfGraphQlErrors(data, Get.context!.l10n.failedToUpdateSettings);

        final updated = data['data']?['UpdateUser'] as Map<String, dynamic>?;
        if (updated == null) return null;
        final saved = AnilistUserSettings.fromJson(updated);
        cachedSettings = saved;
        syncProfileCustomListNames(saved);
        AnilistCache.instance.invalidate('user_profile');
        return saved;
      }

      if (response.statusCode == 403) {
        _handle403(response);
      }

      throw Exception(
          'Failed to update AniList settings (${response.statusCode} : ${response.body})');
    } catch (e) {
      Logger.e('Error updating AniList settings: $e');
      rethrow;
    }
  }

  String _requireAuthToken() {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null || token.isEmpty) {
      throw Exception(Get.context!.l10n.pleaseLoginToAnilistFirst);
    }
    return token;
  }

  Map<String, String> _anilistAuthHeaders(String token) {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  void _throwIfGraphQlErrors(Map<String, dynamic> data, String fallback) {
    final errors = data['errors'] as List<dynamic>?;
    if (errors == null || errors.isEmpty) return;

    final first = errors.first;
    if (first is Map<String, dynamic>) {
      throw Exception(first['message']?.toString() ?? fallback);
    }

    throw Exception(fallback);
  }

  final Map<String, (Profile, DateTime)> _userProfileCache = {};
  final Map<String, Future<Profile?>> _inFlightProfileRequests = {};

  Future<Profile?> fetchUserDetails(dynamic user, {bool forceRefresh = false}) async {
    final cacheKey = user?.toString().trim().toLowerCase() ?? '';
    if (!forceRefresh && cacheKey.isNotEmpty && _userProfileCache.containsKey(cacheKey)) {
      final (cachedProfile, cachedAt) = _userProfileCache[cacheKey]!;
      if (DateTime.now().difference(cachedAt).inMinutes < 10) {
        return cachedProfile;
      }
    }

    if (!forceRefresh && cacheKey.isNotEmpty && _inFlightProfileRequests.containsKey(cacheKey)) {
      return _inFlightProfileRequests[cacheKey]!;
    }

    final future = _fetchUserDetailsInternal(user);
    if (cacheKey.isNotEmpty) {
      _inFlightProfileRequests[cacheKey] = future;
    }

    try {
      final res = await future;
      return res;
    } finally {
      if (cacheKey.isNotEmpty) {
        _inFlightProfileRequests.remove(cacheKey);
      }
    }
  }

  Future<Profile?> _fetchUserDetailsInternal(dynamic user) async {
    const query = r'''
  query ($id: Int, $name: String) {
    User(id: $id, name: $name) {
      id
      name
      about(asHtml: true)
      aboutMarkdown: about
      donatorTier
      donatorBadge
      isFollowing
      isFollower
      createdAt
      avatar {
        large
      }
      bannerImage
      statistics {
        anime {
          count
          episodesWatched
          meanScore
          minutesWatched
          standardDeviation
          scores(sort: MEAN_SCORE) { score count meanScore minutesWatched }
          formats { format count meanScore minutesWatched }
          statuses { status count meanScore minutesWatched }
          countries { country count meanScore minutesWatched }
          lengths { length count meanScore minutesWatched }
          releaseYears { releaseYear count meanScore minutesWatched }
          startYears { startYear count meanScore minutesWatched }
          genres(sort: COUNT_DESC) { genre count meanScore minutesWatched }
          tags(sort: COUNT_DESC) { tag { name } count meanScore minutesWatched }
          voiceActors(sort: COUNT_DESC) { voiceActor { id name { userPreferred full } image { medium } } count meanScore minutesWatched }
          studios(sort: COUNT_DESC) { studio { id name } count meanScore minutesWatched }
          staff(sort: COUNT_DESC) { staff { id name { userPreferred full } image { medium } } count meanScore minutesWatched }
        }
        manga {
          count
          chaptersRead
          volumesRead
          meanScore
          standardDeviation
          scores(sort: MEAN_SCORE) { score count meanScore chaptersRead }
          formats { format count meanScore chaptersRead }
          statuses { status count meanScore chaptersRead }
          countries { country count meanScore chaptersRead }
          lengths { length count meanScore chaptersRead }
          releaseYears { releaseYear count meanScore chaptersRead }
          startYears { startYear count meanScore chaptersRead }
          genres(sort: COUNT_DESC) { genre count meanScore chaptersRead }
          tags(sort: COUNT_DESC) { tag { name } count meanScore chaptersRead }
          staff(sort: COUNT_DESC) { staff { id name { userPreferred full } image { medium } } count meanScore chaptersRead }
        }
      }
      favourites {
        anime {
          pageInfo { total }
          nodes {
            id
            title { userPreferred english romaji }
            coverImage { large }
            averageScore
            format
            genres
            tags { name }
          }
        }
        manga {
          pageInfo { total }
          nodes {
            id
            title { userPreferred english romaji }
            coverImage { large }
            averageScore
            format
            genres
            tags { name }
          }
        }
        characters {
          nodes {
            id
            name { userPreferred full }
            image { large medium }
          }
        }
        staff {
          nodes {
            id
            name { full userPreferred }
            image { large }
          }
        }
        studios {
          nodes {
            id
            name
          }
        }
      }
      stats {
        activityHistory {
          date
          amount
          level
        }
      }
      mediaListOptions {
        animeList { splitCompletedSectionByFormat sectionOrder }
        mangaList { splitCompletedSectionByFormat sectionOrder }
      }
    }
  }
  ''';

    try {
      final token = AuthKeys.authToken.get<String?>();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final variables = <String, dynamic>{
        if (user is int) 'id': user,
        if (user is String) 'name': user.trim(),
      };

      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': variables,
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final userData = data['data']?['User'];
        if (userData != null) {
          final profile = Profile.fromJson(userData);
          if (profile.id != null) {
            _userProfileCache[profile.id.toString().toLowerCase()] = (profile, DateTime.now());
          }
          if (profile.name != null && profile.name!.isNotEmpty) {
            _userProfileCache[profile.name!.toLowerCase().trim()] = (profile, DateTime.now());
          }
          return profile;
        }
      } else {
        Logger.e('Failed to load user details: ${response.statusCode}');
      }
    } catch (e) {
      Logger.e('Error fetching user details: $e');
    }
    return null;
  }

  Future<Profile?> fetchUserByName(String userName, {bool forceRefresh = false}) =>
      fetchUserDetails(userName, forceRefresh: forceRefresh);

  Future<String?> fetchUserAvatar(String userName) async {
    const query = r'''
  query ($name: String) {
    User(name: $name) {
      avatar { large }
    }
  }
  ''';
    try {
      final token = AuthKeys.authToken.get<String?>();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': {'name': userName.trim()},
        },
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data']?['User']?['avatar']?['large'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<bool?> toggleFollow(int userId) async {
    const mutation = r'''
  mutation ($userId: Int) {
    ToggleFollow(userId: $userId) {
      isFollowing
    }
  }
  ''';

    try {
      final token = AuthKeys.authToken.get<String?>();
      if (token == null || token.isEmpty) return null;

      final response = await _anilistPost(
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: {
          'query': mutation,
          'variables': {'userId': userId},
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data']?['ToggleFollow']?['isFollowing'] as bool?;
      } else {
        Logger.e('Failed to toggle follow: ${response.statusCode}');
      }
    } catch (e) {
      Logger.e('Error toggling follow: $e');
    }
    return null;
  }

  Future<Map<String, List<TrackedMedia>>> fetchUserMediaList(
      dynamic user, String type) async {
    const query = r'''
  query ($userId: Int, $userName: String, $type: MediaType) {
    MediaListCollection(userId: $userId, userName: $userName, type: $type, sort: UPDATED_TIME) {
      lists {
        name
        entries {
          status
          score(format: POINT_100)
          progress
          updatedAt
          startedAt { year month day }
          completedAt { year month day }
          media {
            id
            type
            format
            status
            episodes
            chapters
            averageScore
            genres
            tags { name }
            startDate { year month day }
            endDate { year month day }
            title { userPreferred english romaji native }
            coverImage { large }
            nextAiringEpisode {
              episode
              airingAt
              timeUntilAiring
            }
            mediaListEntry { id }
          }
        }
      }
    }
  }
  ''';

    try {
      final token = AuthKeys.authToken.get<String?>();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final variables = <String, dynamic>{
        'type': type,
        if (user is int) 'userId': user,
        if (user is String) 'userName': user.trim(),
      };

      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': variables,
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final lists =
            data['data']?['MediaListCollection']?['lists'] as List<dynamic>?;
        if (lists == null) return {};

        final result = <String, List<TrackedMedia>>{};
        final allEntries = <TrackedMedia>[];
        final seenIds = <String>{};
        for (final list in lists) {
          final name = list['name'] as String? ?? 'Unknown';
          final entries = list['entries'] as List<dynamic>? ?? [];
          final parsed = <TrackedMedia>[];
          for (final entry in entries) {
            if (entry['media'] == null) continue;
            final item = TrackedMedia.fromJson(entry);
            parsed.add(item);
            if (item.id != null && !seenIds.contains(item.id)) {
              seenIds.add(item.id!);
              allEntries.add(item);
            }
          }
          if (parsed.isNotEmpty) {
            result[name] = parsed;
          }
        }
        if (allEntries.isNotEmpty) {
          result['All'] = allEntries;
        }
        return result;
      } else {
        Logger.e('Failed to fetch user media list: ${response.statusCode}');
      }
    } catch (e) {
      Logger.e('Error fetching user media list: $e');
    }
    return {};
  }

  Future<List<TrackedMedia>> fetchUserMediaListFlat(
          String userName, String type) async =>
      (await fetchUserMediaList(userName, type))['All'] ?? [];

  Future<int?> fetchUserIdByName(String username) async {
    const query = r'''
  query ($name: String) {
    User(name: $name) {
      id
    }
  }
  ''';

    try {
      final token = AuthKeys.authToken.get<String?>();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': {'name': username},
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data']?['User']?['id'] as int?;
      }
    } catch (e) {
      Logger.i('Error resolving AniList user by name ($username): $e');
    }

    return null;
  }

  Future<(List<SocialUser>, bool, int)> fetchFollowingPage(int userId,
      {int page = 1}) async {
    final token = AuthKeys.authToken.get<String?>();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    const query = r'''
  query ($userId: Int!, $page: Int) {
    Page(page: $page, perPage: 50) {
      pageInfo { hasNextPage total }
      following(userId: $userId, sort: USERNAME) {
        id
        name
        avatar { large }
        bannerImage
      }
    }
  }
  ''';

    try {
      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': {'userId': userId, 'page': page},
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final pageData = data['data']?['Page'];
        final list = pageData?['following'] as List<dynamic>? ?? [];
        final hasNextPage = pageData?['pageInfo']?['hasNextPage'] == true;
        final totalCount = pageData?['pageInfo']?['total'] as int? ?? 0;
        return (
          list.map((e) => SocialUser.fromJson(e)).toList(),
          hasNextPage,
          totalCount,
        );
      } else {
        Logger.e(
            'fetchFollowing failed: status=${response.statusCode}, body=${response.body}');
      }
    } catch (e) {
      Logger.e('Error fetching following: $e');
    }
    return (<SocialUser>[], false, 0);
  }

  Future<List<SocialUser>> fetchFollowing(int userId, {int page = 1}) async {
    final (users, _, _) = await fetchFollowingPage(userId, page: page);
    return users;
  }

  Future<(List<SocialUser>, bool, int)> fetchFollowersPage(int userId,
      {int page = 1}) async {
    final token = AuthKeys.authToken.get<String?>();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    const query = r'''
  query ($userId: Int!, $page: Int) {
    Page(page: $page, perPage: 50) {
      pageInfo { hasNextPage total }
      followers(userId: $userId, sort: USERNAME) {
        id
        name
        avatar { large }
        bannerImage
      }
    }
  }
  ''';

    try {
      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': {'userId': userId, 'page': page},
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final pageData = data['data']?['Page'];
        final list = pageData?['followers'] as List<dynamic>? ?? [];
        final hasNextPage = pageData?['pageInfo']?['hasNextPage'] == true;
        final totalCount = pageData?['pageInfo']?['total'] as int? ?? 0;
        return (
          list.map((e) => SocialUser.fromJson(e)).toList(),
          hasNextPage,
          totalCount,
        );
      } else {
        Logger.e(
            'fetchFollowers failed: status=${response.statusCode}, body=${response.body}');
      }
    } catch (e) {
      Logger.e('Error fetching followers: $e');
    }
    return (<SocialUser>[], false, 0);
  }

  Future<List<SocialUser>> fetchFollowers(int userId, {int page = 1}) async {
    final (users, _, _) = await fetchFollowersPage(userId, page: page);
    return users;
  }

  Future<(List<AnilistActivity>, bool)> fetchUserActivities(int userId,
      {int page = 1,
      List<String> typeIn = const [
        'ANIME_LIST',
        'MANGA_LIST',
        'TEXT',
        'MESSAGE'
      ]}) async {
    final token = AuthKeys.authToken.get<String?>();

    const query = r'''
  query ($userId: Int, $page: Int, $typeIn: [ActivityType]) {
    Page(page: $page, perPage: 25) {
      pageInfo { hasNextPage }
      activities(userId: $userId, sort: ID_DESC, type_in: $typeIn) {
        ... on ListActivity {
          id
          type
          status
          progress
          createdAt
          likeCount
          replyCount
          isLiked
          isPinned
          isSubscribed
          likes {
            id
            name
            avatar { large }
            bannerImage
          }
          media {
            id
            title { userPreferred }
            coverImage { large }
            bannerImage
          }
          user {
            id
            name
            avatar { large }
          }
        }
        ... on TextActivity {
          id
          type
          text(asHtml: true)
          createdAt
          likeCount
          replyCount
          isLiked
          isPinned
          isSubscribed
          likes {
            id
            name
            avatar { large }
            bannerImage
          }
          user {
            id
            name
            avatar { large }
          }
        }
        ... on MessageActivity {
          id
          type
          message(asHtml: true)
          createdAt
          likeCount
          replyCount
          isLiked
          isSubscribed
          isPrivate
          likes {
            id
            name
            avatar { large }
            bannerImage
          }
          messenger {
            id
            name
            avatar { large }
          }
        }
      }
    }
  }
  ''';

    try {
      final response = await _anilistPost(
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
        body: {
          'query': query,
          'variables': {
            'userId': userId,
            'page': page,
            'typeIn': typeIn,
          },
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final activitiesJson =
            data['data']?['Page']?['activities'] as List<dynamic>? ?? [];

        final hasNextPage =
            data['data']?['Page']?['pageInfo']?['hasNextPage'] == true;

        final activities = activitiesJson
            .where((e) => e != null && e is Map<String, dynamic>)
            .map((e) => AnilistActivity.fromJson(e as Map<String, dynamic>))
            .toList();
        return (activities, hasNextPage);
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to fetch activities: ${response.statusCode}');
      }
    } catch (e) {
      Logger.i('Error fetching activities: $e');
    }
    return (<AnilistActivity>[], false);
  }

  Future<bool> toggleLike(int id, String type) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation ToggleLike($id: Int, $type: LikeableType) {
    ToggleLikeV2(id: $id, type: $type) {
      ... on ListActivity { likeCount isLiked }
      ... on TextActivity { likeCount isLiked }
      ... on MessageActivity { likeCount isLiked }
      ... on ActivityReply { likeCount isLiked }
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id, 'type': type},
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error toggling like: $e');
      return false;
    }
  }

  Future<bool> deleteActivity(int id) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation DeleteActivity($id: Int) {
    DeleteActivity(id: $id) {
      deleted
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id},
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error deleting activity: $e');
      return false;
    }
  }

  Future<bool> postActivityReply(int activityId, String text) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation SaveActivityReply($activityId: Int, $text: String) {
    SaveActivityReply(activityId: $activityId, text: $text) {
      id
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'activityId': activityId, 'text': text},
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error posting activity reply: $e');
      return false;
    }
  }

  Future<bool> editActivityReply(int id, String text) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation SaveActivityReply($id: Int, $text: String) {
    SaveActivityReply(id: $id, text: $text) {
      id
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id, 'text': text},
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error editing activity reply: $e');
      return false;
    }
  }

  Future<bool> deleteActivityReply(int id) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation DeleteActivityReply($id: Int) {
    DeleteActivityReply(id: $id) {
      deleted
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id},
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error deleting activity reply: $e');
      return false;
    }
  }

  Future<List<ActivityReply>> fetchActivityReplies(int activityId) async {
    final token = AuthKeys.authToken.get<String?>();

    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    const query = r'''
  query ($activityId: Int!, $page: Int) {
    Page(page: $page, perPage: 50) {
      pageInfo { hasNextPage }
      activityReplies(activityId: $activityId) {
        id
        text(asHtml: true)
        likeCount
        isLiked
        createdAt
        user { id name avatar { large } }
        likes {
          id
          name
          avatar { large medium }
          bannerImage
        }
      }
    }
  }
  ''';

    try {
      final response = await _anilistPost(
        headers: headers,
        body: {
          'query': query,
          'variables': {'activityId': activityId, 'page': 1},
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final repliesJson =
            data['data']?['Page']?['activityReplies'] as List<dynamic>? ?? [];
        return repliesJson
            .where((e) => e != null && e is Map<String, dynamic>)
            .map((e) => ActivityReply.fromJson(e as Map<String, dynamic>))
            .toList();
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.e(
            'fetchActivityReplies failed: status=${response.statusCode}, body=${response.body}');
      }
    } catch (e) {
      Logger.e('Error fetching activity replies: $e');
    }
    return [];
  }

  Future<bool> createActivity(String text) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation CreateActivity($text: String) {
    SaveTextActivity(text: $text) {
      id
      text
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'text': text},
        }),
      );
      if (response.statusCode != 200) {
        Logger.e('Error creating activity: ${response.body}');
        throw Exception(response.body);
      }
      return true;
    } catch (e) {
      Logger.e('Error creating activity: $e');
      rethrow;
    }
  }

  Future<bool> createMessageActivity(
      int recipientId, String message, bool isPrivate) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation SaveMessageActivity($recipientId: Int, $message: String, $private: Boolean) {
    SaveMessageActivity(recipientId: $recipientId, message: $message, private: $private) {
      id
      message
      isPrivate
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {
            'recipientId': recipientId,
            'message': message,
            'private': isPrivate
          },
        }),
      );
      if (response.statusCode != 200) {
        Logger.e('Error creating message activity: ${response.body}');
        throw Exception(response.body);
      }
      return true;
    } catch (e) {
      Logger.e('Error creating message activity: $e');
      rethrow;
    }
  }

  Future<bool> editActivity(int id, String text) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation EditActivity($id: Int, $text: String) {
    SaveTextActivity(id: $id, text: $text) {
      id
      text
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id, 'text': text},
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error editing activity: $e');
      return false;
    }
  }

  Future<String?> toggleActivityPin(int id, bool isPinned) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return Get.context!.l10n.notLoggedIn;

    const mutation = r'''
  mutation ToggleActivityPin($id: Int, $pinned: Boolean) {
    ToggleActivityPin(id: $id, pinned: $pinned) {
      ... on TextActivity {
        id
        isPinned
      }
      ... on ListActivity {
        id
        isPinned
      }
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id, 'pinned': isPinned},
        }),
      );

      final data = json.decode(response.body);

      if (response.statusCode == 200 && data['errors'] == null) {
        return null; // Success
      } else {
        if (data['errors'] != null && data['errors'].isNotEmpty) {
          return data['errors'][0]['message'] ?? Get.context!.l10n.failedToPinActivity;
        }
        return Get.context!.l10n.failedToPinActivityStatus(response.statusCode);
      }
    } catch (e) {
      Logger.i('Error toggling activity pin: $e');
      return 'Network error occurred';
    }
  }

  Future<bool> toggleActivitySubscription(int id, bool isSubscribed) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    const mutation = r'''
  mutation ToggleActivitySubscription($id: Int, $subscribe: Boolean) {
    ToggleActivitySubscription(activityId: $id, subscribe: $subscribe) {
      id
      isSubscribed
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id, 'subscribe': isSubscribed},
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      Logger.i('Error toggling activity subscription: $e');
      return false;
    }
  }

  Future<void> fetchFollowersAndFollowing(String userId) async {
    final token = AuthKeys.authToken.get<String?>();

    if (token == null) {
      Logger.i('No token found');
      return;
    }

    const query = '''
  query(\$userId: Int!) {
    followers: Page {
      pageInfo { total }
    }
    following: Page {
      pageInfo { total }
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': query,
          'variables': {'userId': userId.toInt()}
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final followersCount =
            data['data']['followers']['pageInfo']['total'] as int;
        final followingCount =
            data['data']['following']['pageInfo']['total'] as int;

        final updatedProfile = profileData.value
          ..followers = followersCount
          ..following = followingCount;

        profileData.value = updatedProfile;
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to load followers/following: ${response.statusCode}');
        throw Exception('Failed to load followers/following ${response.body}');
      }
    } catch (e) {
      Logger.i('Error fetching followers/following: $e');
    }
  }

  bool _hasCustomListField(Map<String, dynamic>? payload) {
    final lists = payload?['data']?['MediaListCollection']?['lists'];
    if (lists is! List) return false;
    for (final item in lists) {
      if (item is Map && !item.containsKey('isCustomList')) {
        return false;
      }
    }
    return true;
  }

  Map<String, List<TrackedMedia>> _extractCustomLists(List<dynamic> lists) {
    final result = <String, List<TrackedMedia>>{};
    for (final rawList in lists) {
      if (rawList is! Map) continue;
      if (rawList['isCustomList'] != true) continue;
      final name = rawList['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      final entries = (rawList['entries'] as List<dynamic>? ?? const [])
          .map((e) => TrackedMedia.fromJson(e))
          .toList()
          .reversed
          .toList()
          .removeDupes();
      result[name] = entries;
    }
    return result;
  }

  void _setAnimeListData(Map<String, dynamic> data) {
    if (data['data'] != null &&
        data['data']['MediaListCollection'] != null) {
      final lists =
          data['data']['MediaListCollection']['lists'] as List<dynamic>;

      animeCustomLists.value = _extractCustomLists(lists);

      final animeListt =
          lists.expand((list) => list['entries'] as List<dynamic>).toList();

      currentlyWatching.value = animeListt
          .where((animeEntry) => animeEntry['status'] == 'CURRENT')
          .map((animeEntry) => TrackedMedia.fromJson(animeEntry))
          .toList()
          .reversed
          .toList()
          .removeDupes();

      currentlyWatching.value = currentlyWatching.value.removeDupes();

      animeList.value = animeListt
          .map((animeEntry) => TrackedMedia.fromJson(animeEntry))
          .toList()
          .reversed
          .toList()
          .removeDupes();
      Logger.i("Anime List Fetched Successfully!");
    }
  }

  Future<void> fetchUserListsBatched({bool force = false}) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return;

    _beginUserListsLoad();
    try {
      if (profileData.value.id == null) {
        await fetchUserProfile();
      }
    final userId = profileData.value.id;
    if (userId == null) return;

    final animeCacheKey = 'user_anime_list_$userId';
    final mangaCacheKey = 'user_manga_list_$userId';

    if (!force) {
      final cachedAnimeRaw = await AnilistCache.instance.get(animeCacheKey);
      final cachedMangaRaw = await AnilistCache.instance.get(mangaCacheKey);
      final cachedAnime =
          _hasCustomListField(cachedAnimeRaw) ? cachedAnimeRaw : null;
      final cachedManga =
          _hasCustomListField(cachedMangaRaw) ? cachedMangaRaw : null;

      if (cachedAnime != null && cachedManga != null) {
        _setAnimeListData(cachedAnime);
        _setMangaListData(cachedManga);
        return;
      }
      if (cachedAnime != null) {
        _setAnimeListData(cachedAnime);
        await fetchUserMangaList(force: cachedMangaRaw != null);
        return;
      }
      if (cachedManga != null) {
        _setMangaListData(cachedManga);
        await fetchUserAnimeList(force: cachedAnimeRaw != null);
        return;
      }
    }

    const query = '''
  query GetUserLists(\$userId: Int) {
    animeList: MediaListCollection(userId: \$userId, type: ANIME, sort: UPDATED_TIME) {
      lists {
        name
        isCustomList
        entries {
          id
          media {
            id
            idMal
            title {
              userPreferred
              romaji
              english
              native
            }
            mediaListEntry {
              id
            }
            format
            episodes
            nextAiringEpisode {
              episode
              airingAt
              timeUntilAiring
            }
            averageScore
            type
            genres
            startDate {
              year
              month
              day
            }
            endDate {
              year
              month
              day
            }
            coverImage {
              large
            }
          }
          progress
          status
          score(format: POINT_100)
          updatedAt
          startedAt { year month day }
          completedAt { year month day }
        }
      }
    }
    mangaList: MediaListCollection(userId: \$userId, type: MANGA, sort: UPDATED_TIME) {
      lists {
        name
        isCustomList
        entries {
          id
          media {
            id
            idMal
            title {
              userPreferred
              romaji
              english
              native
            }
            mediaListEntry {
              id
            }
            chapters
            format
            status
            type
            averageScore
            genres
            startDate {
              year
            }
            coverImage {
              large
            }
          }
          progress
          status
          score(format: POINT_100)
          updatedAt
          startedAt { year month day }
          completedAt { year month day }
        }
      }
    }
  }
  ''';

    try {
      final data = await AnilistCache.instance.deduplicate(
        'user_lists_$userId',
        () async {
          final response = await _client.post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'query': query,
              'variables': {'userId': userId},
            }),
          );
          if (response.statusCode == 200) {
            return json.decode(response.body) as Map<String, dynamic>?;
          } else if (response.statusCode == 403) {
            _handle403(response);
          } else {
            throw Exception(
                'Failed to load batched user lists (${response.statusCode})');
          }
          return null;
        },
      );

      final root = data?['data'] as Map<String, dynamic>?;
      if (root != null) {
        if (root['animeList'] != null) {
          final animePayload = {
            'data': {'MediaListCollection': root['animeList']}
          };
          _setAnimeListData(animePayload);
          AnilistCache.instance.put(
            animeCacheKey,
            animePayload,
            ttl: const Duration(minutes: 15),
            persist: true,
          );
        }
        if (root['mangaList'] != null) {
          final mangaPayload = {
            'data': {'MediaListCollection': root['mangaList']}
          };
          _setMangaListData(mangaPayload);
          AnilistCache.instance.put(
            mangaCacheKey,
            mangaPayload,
            ttl: const Duration(minutes: 15),
            persist: true,
          );
        }
      }
    } catch (e) {
      Logger.i('Batched user lists failed, falling back: $e');
      await fetchUserAnimeList(force: force);
      await fetchUserMangaList(force: force);
    }
    } finally {
      _endUserListsLoad();
    }
  }

  Future<void> fetchUserAnimeList({bool force = false}) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) {
      return;
    }

    if (profileData.value.id == null) {
      Logger.i('User ID is not available. Fetching user profile first.');
      await fetchUserProfile();
    }

    final userId = profileData.value.id;
    if (userId == null) {
      return;
    }

    final cacheKey = 'user_anime_list_$userId';
    if (!force) {
      final cached = await AnilistCache.instance.get(cacheKey);
      if (cached != null && _hasCustomListField(cached)) {
        _setAnimeListData(cached);
        return;
      }
    }

    const query = '''
  query GetUserAnimeList(\$userId: Int) {
    MediaListCollection(userId: \$userId, type: ANIME, sort: UPDATED_TIME) {
      lists {
        name
        isCustomList
        entries {
          id
          media {
            id
            idMal
            title {
              userPreferred
              romaji
              english
              native
            }
            mediaListEntry {
              id
            }
            format
            episodes
            nextAiringEpisode {
              episode
              airingAt
              timeUntilAiring
            }
            averageScore
            type
            genres
            startDate {
              year
              month
              day
            }
            endDate {
              year
              month
              day
            }
            coverImage {
              large
            }
          }
          progress
          status
          score(format: POINT_100)
          updatedAt
          startedAt { year month day }
          completedAt { year month day }
        }
      }
    }
  }
  ''';

    try {
      if (profileData.value.id == null) {
        Logger.i('User ID is not available. Fetching user profile first.');
        await fetchUserProfile();
      }

      final userId = profileData.value.id;
      if (userId == null) {
        throw Exception('Failed to get user ID');
      }

      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': query,
          'variables': {
            'userId': userId,
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _setAnimeListData(data);
        AnilistCache.instance.put(
          cacheKey,
          data,
          ttl: const Duration(minutes: 15),
          persist: true,
        );
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to load anime list: ${response.statusCode}');
        throw Exception('Failed to load anime list ${response.body}');
      }
    } catch (e) {
      Logger.i('Failed to load anime list: $e');
    }
  }

  Future<void> deleteMediaFromList(String listId, {bool isAnime = true}) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) {
      return;
    }

    const String mutation = r'''
    mutation Mutation($deleteMediaListEntryId: Int) {
      DeleteMediaListEntry(id: $deleteMediaListEntryId) {
        deleted
      }
    }
  ''';

    try {
      int? entryId = int.tryParse(listId);

     
      final targetList = isAnime ? animeList.value : mangaList.value;
      final matched = targetList.firstWhereOrNull((m) => m.id == listId || m.mediaListId == listId);
      if (matched != null && matched.mediaListId != null) {
        final parsed = int.tryParse(matched.mediaListId!);
        if (parsed != null) entryId = parsed;
      }

     
      if (matched == null || matched.mediaListId == null || matched.id == matched.mediaListId) {
        try {
          final res = await _client.post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'query': r'''
                query GetMediaEntryId($mediaId: Int) {
                  Media(id: $mediaId) {
                    mediaListEntry {
                      id
                    }
                  }
                }
              ''',
              'variables': {'mediaId': int.tryParse(listId)},
            }),
          );
          if (res.statusCode == 200) {
            final d = json.decode(res.body);
            final fetchedId = d['data']?['Media']?['mediaListEntry']?['id'] as int?;
            if (fetchedId != null) {
              entryId = fetchedId;
            }
          }
        } catch (e) {
          Logger.i('Could not resolve mediaListEntry id via query: $e');
        }
      }

      if (entryId == null) {
        Logger.i('Failed to resolve entry ID for deletion: $listId');
        return;
      }

      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {
            'deleteMediaListEntryId': entryId,
          },
        }),
      );

      if (response.statusCode == 200) {
        snackBar(
            Get.context!.l10n.mediaDeletedFromList(isAnime ? 'anime' : 'manga'));
        currentMedia.value = TrackedMedia();
        AnilistCache.instance.invalidatePrefix('user_anime_list');
        AnilistCache.instance.invalidatePrefix('user_manga_list');
        AnilistCache.instance.invalidate('user_profile');
        if (isAnime) {
          fetchUserAnimeList(force: true);
        } else {
          fetchUserMangaList(force: true);
        }

        if (serviceHandler.malService.isLoggedIn.value) {
          final malTargetId = matched?.idMal;
          if (malTargetId != null && malTargetId.isNotEmpty) {
            serviceHandler.malService.deleteListEntry(malTargetId, isAnime: isAnime);
          }
        }
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to delete media with list ID $listId (entryId: $entryId)');
      }
    } catch (e) {
      Logger.i('Failed to delete media: $e');
    }
  }

  Future<void> ensureCustomListsExist(
    Iterable<String> names, {
    required bool isAnime,
  }) async {
    final cleanNames = names
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (cleanNames.isEmpty) return;

    cachedSettings ??= await fetchUserSettings();
    final current = cachedSettings;
    if (current == null) return;

    final currentList =
        isAnime ? current.animeCustomLists : current.mangaCustomLists;
    final updatedList = List<String>.from(currentList);
    var changed = false;
    for (final name in cleanNames) {
      if (!updatedList.contains(name)) {
        updatedList.add(name);
        changed = true;
      }
    }
    if (!changed) return;

    final updated = isAnime
        ? current.copyWith(animeCustomLists: updatedList)
        : current.copyWith(mangaCustomLists: updatedList);
    await updateUserSettings(updated);
  }

  Future<void> updateListEntry({
    required String listId,
    String? malId,
    double? score,
    String? status,
    int? progress,
    bool isAnime = true,
    DateTime? startedAt,
    DateTime? completedAt,
    bool? isPrivate,
    List<String>? customLists,
    int? repeat,
    String? notes,
    bool crossSync = true,
    bool enqueueOnFailure = true,
  }) async {
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    final token = AuthKeys.authToken.get<String?>();
    if (token == null || !isLoggedIn.value) {
      return;
    }

    const String mutation = '''
  mutation UpdateMediaList(\$id: Int, \$progress: Int, \$score: Float, \$status: MediaListStatus, \$startedAt: FuzzyDateInput, \$completedAt: FuzzyDateInput, \$private: Boolean, \$customLists: [String], \$repeat: Int, \$notes: String) {
    SaveMediaListEntry(mediaId: \$id, progress: \$progress, score: \$score, status: \$status, startedAt: \$startedAt, completedAt: \$completedAt, private: \$private, customLists: \$customLists, repeat: \$repeat, notes: \$notes) {
      id
      status
      progress
      repeat
      notes
      score(format: POINT_100)
      startedAt { year month day }
      completedAt { year month day }
    }
  }
  ''';

    try {
      if (profileData.value.id == null) {
        Logger.i('User ID is not available. Fetching user profile first.');
        await fetchUserProfile();
      }

      final userId = profileData.value.id;
      if (userId == null) {
        throw Exception('Failed to get user ID');
      }

      final variables = <String, dynamic>{
        'id': listId,
      };

      if (score != null) {
        variables['score'] = convertNormalizedToFormat(score);
      }
      if (status != null) {
        variables['status'] = status;
      }
      if (progress != null) {
        variables['progress'] = progress;
      }
      if (repeat != null) {
        variables['repeat'] = repeat;
      }
      if (notes != null) {
        variables['notes'] = notes;
      }
      if (startedAt != null) {
        variables['startedAt'] = {
          'year': startedAt.year,
          'month': startedAt.month,
          'day': startedAt.day,
        };
      }
      if (completedAt != null) {
        variables['completedAt'] = {
          'year': completedAt.year,
          'month': completedAt.month,
          'day': completedAt.day,
        };
      }
      if (isPrivate != null) {
        variables['private'] = isPrivate;
      }
      if (customLists != null) {
        variables['customLists'] = customLists;
      }

      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': variables,
        }),
      );

      final targetList = isAnime ? animeList.value : mangaList.value;
      final matched = targetList.firstWhereOrNull((m) => m.id == listId || m.mediaListId == listId);
      final effectiveMalId = malId ?? matched?.idMal;

      if (crossSync &&
          effectiveMalId != null &&
          effectiveMalId.isNotEmpty &&
          serviceHandler.malService.isLoggedIn.value) {
        try {
          await serviceHandler.malService.updateListEntry(UpdateListEntryParams(
              listId: effectiveMalId,
              score: score,
              status: status,
              progress: progress,
              isAnime: isAnime,
              startedAt: startedAt,
              completedAt: completedAt));
        } catch (e) {
          Logger.i('MAL cross-sync failed: $e');
        }
      }

      if (crossSync &&
          isAnime &&
          serviceHandler.simklService.isLoggedIn.value) {
        try {
          await serviceHandler.simklService.updateListEntryFromExternalId(
            anilistId: listId,
            malId: effectiveMalId,
            score: score,
            status: status,
            progress: progress,
            isAnime: isAnime,
          );
        } catch (e) {
          Logger.i('Simkl cross-sync failed: $e');
        }
      }

      if (response.statusCode == 200) {
        final newMedia = currentMedia.value;
        if (progress != null) newMedia.episodeCount = progress.toString();
        if (status != null) newMedia.watchingStatus = status;
        if (score != null) newMedia.score = score.toString();
        if (startedAt != null) newMedia.startedAt = startedAt;
        if (completedAt != null) newMedia.completedAt = completedAt;
        currentMedia.value = newMedia;
        AnilistCache.instance.invalidatePrefix('user_anime_list');
        AnilistCache.instance.invalidatePrefix('user_manga_list');
        AnilistCache.instance.invalidate('user_profile');
        if (isAnime) {
          await fetchUserAnimeList(force: true);
        } else {
          await fetchUserMangaList(force: true);
        }
        setCurrentMedia(listId, isManga: !isAnime);
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Update failed with status code: ${response.statusCode}');
        Logger.i('Response body: ${response.body}');
        if (!enqueueOnFailure) {
          throw Exception('AniList update failed (${response.statusCode})');
        }
      }
    } catch (e) {
      Logger.i('Failed to update media: $e');
      if (!enqueueOnFailure) rethrow;
      if (OfflineSyncQueueService.isNetworkError(e)) {
        final targetList = isAnime ? animeList : mangaList;
        final matched = targetList.firstWhereOrNull(
          (m) => m.id == listId || m.mediaListId == listId,
        );
        // Update local watched state immediately so the UI reflects progress offline.
        final newMedia = currentMedia.value;
        if (newMedia.id == listId || newMedia.mediaListId == listId) {
          if (progress != null) newMedia.episodeCount = progress.toString();
          if (status != null) newMedia.watchingStatus = status;
          if (score != null) newMedia.score = score.toString();
          if (startedAt != null) newMedia.startedAt = startedAt;
          if (completedAt != null) newMedia.completedAt = completedAt;
          currentMedia.value = newMedia;
        }
        if (matched != null) {
          if (progress != null) matched.episodeCount = progress.toString();
          if (status != null) matched.watchingStatus = status;
          if (score != null) matched.score = score.toString();
          targetList.refresh();
        }
        await OfflineSyncQueueService.to.enqueue(
          OfflineSyncEntry(
            service: 'anilist',
            mediaId: listId,
            title: matched?.title ?? newMedia.title ?? 'Anime #$listId',
            episode: progress ?? int.tryParse(matched?.episodeCount ?? '') ?? 0,
            status: status ?? matched?.watchingStatus,
            score: score,
            isAnime: isAnime,
            startedAt: startedAt,
            completedAt: completedAt,
            malId: malId ?? matched?.idMal,
            customLists: customLists,
            isPrivate: isPrivate,
            timestamp: DateTime.now(),
          ),
        );
      }
    }
  }

  void _setMangaListData(Map<String, dynamic> data) {
    if (data['data'] != null &&
        data['data']['MediaListCollection'] != null) {
      final lists =
          data['data']['MediaListCollection']['lists'] as List<dynamic>;

      mangaCustomLists.value = _extractCustomLists(lists);

      final animeListt =
          lists.expand((list) => list['entries'] as List<dynamic>).toList();

      currentlyReading.value = animeListt
          .where((animeEntry) =>
              animeEntry['status'] == 'CURRENT' ||
              animeEntry['status'] == 'REPEATING')
          .map((animeEntry) => TrackedMedia.fromJson(animeEntry))
          .toList()
          .reversed
          .toList()
          .removeDupes();

      mangaList.value = animeListt
          .map((animeEntry) => TrackedMedia.fromJson(animeEntry))
          .toList()
          .reversed
          .toList()
          .removeDupes();
    }
  }

  Future<void> fetchUserMangaList({bool force = false}) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) {
      return;
    }

    if (profileData.value.id == null) {
      Logger.i('User ID is not available. Fetching user profile first.');
      await fetchUserProfile();
    }

    final userId = profileData.value.id;
    if (userId == null) {
      return;
    }

    final cacheKey = 'user_manga_list_$userId';
    if (!force) {
      final cached = await AnilistCache.instance.get(cacheKey);
      if (cached != null && _hasCustomListField(cached)) {
        _setMangaListData(cached);
        return;
      }
    }

    const query = '''
    query GetUserMangaList(\$userId: Int) {
      MediaListCollection(userId: \$userId, type: MANGA, sort: UPDATED_TIME) {
        lists {
          name
          isCustomList
          entries {
            id
            media {
              id
              idMal
              title {
                userPreferred
                romaji
                english
                native
              }
              mediaListEntry {
                id
              }
              chapters
              format
              status
              type
              averageScore
              genres
              startDate {
                year
              }
              coverImage {
                large
              }
            }
            progress
            status
            score(format: POINT_100)
            updatedAt
            startedAt { year month day }
            completedAt { year month day }
          }
        }
      }
    }
    ''';

    try {
      if (profileData.value.id == null) {
        Logger.i('User ID is not available. Fetching user profile first.');
        await fetchUserProfile();
      }

      final userId = profileData.value.id;
      if (userId == null) {
        throw Exception('Failed to get user ID');
      }

      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': query,
          'variables': {
            'userId': userId,
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _setMangaListData(data);
        AnilistCache.instance.put(
          cacheKey,
          data,
          ttl: const Duration(minutes: 15),
          persist: true,
        );
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Fetch failed with status code: ${response.statusCode}');
      }
    } catch (e) {
      Logger.i('Failed to load manga list: $e');
    }
  }

  Future<void> updateAnimeStatus({
    required String animeId,
    String? status,
    int? progress,
    double score = 0.0,
  }) async {
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) {
      Logger.i('Auth token is not available.');
      return;
    }

    const mutation = '''
  mutation UpdateAnimeStatus(\$mediaId: Int, \$status: MediaListStatus, \$progress: Int, \$score: Float) {
    SaveMediaListEntry(mediaId: \$mediaId, status: \$status, progress: \$progress, score: \$score) {
      id
      status
      progress
      score(format: POINT_100)
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {
            'mediaId': animeId.toInt(),
            'status': status,
            'progress': progress,
            'score': convertNormalizedToFormat(score),
          },
        }),
      );

      if (response.statusCode == 200) {
        Logger.i('Anime status updated successfully');
        AnilistCache.instance.invalidatePrefix('user_anime_list');
        AnilistCache.instance.invalidate('user_profile');
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to update anime status: ${response.statusCode}');
      }
    } catch (e) {
      Logger.i('Error while updating anime status: $e');
    }
  }

  Future<void> updateMangaStatus({
    required String mangaId,
    String? status,
    int? progress,
    double? score,
  }) async {
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) {
      Logger.i('Auth token is not available.');
      return;
    }

    const mutation = '''
  mutation UpdateMangaStatus(\$mediaId: Int, \$status: MediaListStatus, \$progress: Int, \$score: Float) {
    SaveMediaListEntry(mediaId: \$mediaId, status: \$status, progress: \$progress, score: \$score) {
      id
      status
      progress
      score(format: POINT_100)
    }
  }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {
            'mediaId': mangaId,
            'status': status,
            'progress': progress,
            'score': score != null ? convertNormalizedToFormat(score) : null,
          },
        }),
      );

      if (response.statusCode == 200) {
        Logger.i('Manga status updated successfully');
        AnilistCache.instance.invalidatePrefix('user_manga_list');
        AnilistCache.instance.invalidate('user_profile');
      } else if (response.statusCode == 403) {
        _handle403(response);
      } else {
        Logger.i('Failed to update manga status: ${response.statusCode}');
      }
    } catch (e) {
      Logger.i('Error while updating manga status: $e');
    }
  }

  Future<bool> toggleFavorite({required int id, required String type}) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null) return false;

    String idField;
    if (type == "CHARACTER") {
      idField = "characterId";
    } else if (type == "STUDIO") {
      idField = "studioId";
    } else {
      idField = "staffId";
    }

    final mutation = '''
    mutation (\$id: Int) {
      ToggleFavourite($idField: \$id) {
        characters {
          nodes { id }
        }
        staff {
          nodes { id }
        }
        studios {
          nodes { id }
        }
      }
    }
  ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'query': mutation,
          'variables': {'id': id},
        }),
      );

      if (response.statusCode == 200) {
        return true;
      } else if (response.statusCode == 403) {
        _handle403(response);
      }
      return false;
    } catch (e) {
      Logger.i("Error toggling favorite: $e");
      return false;
    }
  }

  TrackedMedia returnAvailAnime(String id) {
    return animeList.value
        .firstWhere((el) => el.id == id, orElse: () => TrackedMedia());
  }

  Future<({DateTime? startedAt, DateTime? completedAt})?>
      fetchMediaListEntryDates(int mediaId) async {
    if (mediaId <= 0) return null;
    final token = AuthKeys.authToken.get<String?>();
    if (token == null || token.isEmpty) return null;
    const query = r'''
      query ($mediaId: Int) {
        Media(id: $mediaId) {
          mediaListEntry {
            startedAt { year month day }
            completedAt { year month day }
          }
        }
      }
    ''';
    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': query,
          'variables': {'mediaId': mediaId},
        }),
      );
      if (response.statusCode != 200) return null;
      final decoded = json.decode(response.body);
      final entry = decoded['data']?['Media']?['mediaListEntry'];
      if (entry is! Map<String, dynamic>) return null;
      DateTime? parseFuzzy(dynamic raw) {
        if (raw is! Map) return null;
        final year = raw['year'] as int?;
        if (year == null || year <= 0) return null;
        final month = (raw['month'] as int?) ?? 1;
        final day = (raw['day'] as int?) ?? 1;
        return DateTime(year, month.clamp(1, 12), day.clamp(1, 31));
      }

      return (
        startedAt: parseFuzzy(entry['startedAt']),
        completedAt: parseFuzzy(entry['completedAt']),
      );
    } catch (_) {
      return null;
    }
  }

  void setCurrentMedia(String id, {bool isManga = false}) async {
    if (isManga) {
      final savedManga = offlineStorage.getMangaById(id);
      final number = savedManga?.currentChapter?.number?.toInt() ?? 0;
      currentMedia.value = mangaList.value.firstWhere((el) => el.id == id,
          orElse: () => TrackedMedia(
                episodeCount: number.toString(),
                chapterCount: number.toString(),
              ));
    } else {
      final savedAnime = offlineStorage.getAnimeById(id);
      final currentEpisode = savedAnime?.currentEpisode;
      final number = currentEpisode == null ? 0 : currentEpisode.number.toInt();
      currentMedia.value = animeList.value.firstWhere((el) => el.id == id,
          orElse: () => TrackedMedia(
              episodeCount: number.toString(),
              chapterCount: number.toString()));
    }
  }

  TrackedMedia returnAvailManga(String id) {
    return mangaList.value
        .firstWhere((el) => el.id == id, orElse: () => TrackedMedia());
  }

  Future<void> logout() async {
    AuthKeys.authToken.delete();
    profileData.value = Profile();
    unreadAnilistCount.value = 0;
    isLoggedIn.value = false;
    animeCustomLists.value = {};
    mangaCustomLists.value = {};
    profileAnimeCustomLists.clear();
    profileMangaCustomLists.clear();
    hasProfileCustomListsLoaded.value = false;
    if (Get.isRegistered<NotificationController>()) {
      Get.find<NotificationController>().anilistNotifications.clear();
    }
  }

  Future<List<AnilistNotificationItem>> getNotifications({
    int page = 1,
    int perPage = 30,
    bool resetCount = false,
    List<String>? typeIn,
  }) async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null || token.isEmpty) {
      return [];
    }

    const query = r'''
    query ($page: Int, $perPage: Int, $resetCount: Boolean, $typeIn: [NotificationType]) {
      Viewer {
        unreadNotificationCount
      }
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          perPage
          currentPage
          lastPage
          hasNextPage
        }
        notifications(resetNotificationCount: $resetCount, type_in: $typeIn) {
          ... on AiringNotification {
            id
            type
            animeId
            episode
            contexts
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on FollowingNotification {
            id
            type
            userId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityLikeNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplyNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityMentionNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityMessageNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplySubscribedNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ActivityReplyLikeNotification {
            id
            type
            userId
            activityId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentMentionNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentReplyNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentSubscribedNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadCommentLikeNotification {
            id
            type
            userId
            commentId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on ThreadLikeNotification {
            id
            type
            userId
            context
            createdAt
            user {
              id
              name
              avatar {
                large
                medium
              }
            }
          }
          ... on RelatedMediaAdditionNotification {
            id
            type
            mediaId
            context
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaDataChangeNotification {
            id
            type
            mediaId
            context
            reason
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaMergeNotification {
            id
            type
            mediaId
            deletedMediaTitles
            context
            reason
            createdAt
            media {
              id
              type
              title {
                userPreferred
                english
                romaji
              }
              coverImage {
                extraLarge
                large
                medium
              }
            }
          }
          ... on MediaDeletionNotification {
            id
            type
            deletedMediaTitle
            context
            reason
            createdAt
          }
        }
      }
    }
    ''';

    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'query': query,
          'variables': {
            'page': page,
            'perPage': perPage,
            'resetCount': resetCount,
            if (typeIn != null && typeIn.isNotEmpty) 'typeIn': typeIn,
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final viewerCount = data['data']?['Viewer']?['unreadNotificationCount'] as int?;
        if (viewerCount != null && !resetCount) {
          unreadAnilistCount.value = viewerCount;
        } else if (resetCount) {
          unreadAnilistCount.value = 0;
        }
        final list = data['data']?['Page']?['notifications'] as List<dynamic>?;
        if (list == null) return [];
        return list
            .whereType<Map<String, dynamic>>()
            .map((item) => AnilistNotificationItem.fromJson(item))
            .toList();
      }
    } catch (e) {
      Logger.i('Error fetching AniList notifications: $e');
    }
    return [];
  }

  Future<int> getUnreadNotificationCount() async {
    final token = AuthKeys.authToken.get<String?>();
    if (token == null || token.isEmpty) return 0;
    const query = r'''
    query {
      Viewer {
        unreadNotificationCount
      }
    }
    ''';
    try {
      final response = await _client.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'query': query}),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final count =
            data['data']?['Viewer']?['unreadNotificationCount'] as int? ?? 0;
        unreadAnilistCount.value = count;
        return count;
      }
    } catch (e) {
      Logger.i('Error getting unread notification count: $e');
    }
    return unreadAnilistCount.value;
  }
}

