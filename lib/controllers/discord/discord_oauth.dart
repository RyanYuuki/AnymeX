import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/oauth_helper.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:anymex/utils/logger.dart';

class DiscordOAuth {
  static const String applicationId = '1435544312296505394';
  static const String scopes = 'openid sdk.social_layer_presence';
  static const String authorizeEndpoint = 'https://discord.com/oauth2/authorize';
  static const String tokenEndpoint = 'https://discord.com/api/v10/oauth2/token';
  static const String revokeEndpoint =
      'https://discord.com/api/v10/oauth2/token/revoke';
  static const String apiBaseUrl = 'https://discord.com/api/v10';
  static const int desktopPort = 43821;
  static const String mobileRedirectUri = 'anymex://callback';
  static const String desktopRedirectUri =
      'http://localhost:$desktopPort/discord';

  static const String _accessKey = 'discord_oauth_access';
  static const String _refreshKey = 'discord_oauth_refresh';
  static const String _expiryKey = 'discord_oauth_expiry';
  static const String _sessionKey = 'discord_headless_session';
  static const int _skewMs = 60000;

  static bool get _isDesktopLoopback => Platform.isWindows || Platform.isLinux;

  static String get redirectUri =>
      _isDesktopLoopback ? desktopRedirectUri : mobileRedirectUri;

  static String get _accessToken =>
      KvHelper.get<String>(_accessKey, defaultVal: '');

  static String get _refreshToken =>
      KvHelper.get<String>(_refreshKey, defaultVal: '');

  static int get _expiresAt => KvHelper.get<int>(_expiryKey, defaultVal: 0);

  static String? get sessionToken {
    final s = KvHelper.get<String>(_sessionKey, defaultVal: '');
    return s.isEmpty ? null : s;
  }

  static void saveSessionToken(String? token) {
    KvHelper.set(_sessionKey, token ?? '');
  }

  static bool get isLinked => _refreshToken.isNotEmpty;

  static Completer<String?>? _refreshCompleter;

  static String _randomToken(int byteLength) {
    final random = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _codeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  static void dropAccessToken() {
    KvHelper.set(_accessKey, '');
    KvHelper.set(_expiryKey, 0);
  }

  static void clearAll() {
    dropAccessToken();
    KvHelper.set(_refreshKey, '');
    saveSessionToken(null);
  }

  static Future<bool> connect(BuildContext context) async {
    final verifier = _randomToken(64);
    final state = _randomToken(32);
    final redirect = redirectUri;
    final authUrl = Uri.parse(authorizeEndpoint).replace(queryParameters: {
      'client_id': applicationId,
      'scope': scopes,
      'response_type': 'code',
      'redirect_uri': redirect,
      'code_challenge': _codeChallenge(verifier),
      'code_challenge_method': 'S256',
      'state': state,
      'prompt': 'consent',
    });

    final String? resultUrl;
    if (_isDesktopLoopback) {
      resultUrl = await _authenticateViaLoopback(authUrl);
    } else {
      resultUrl = await OauthHelper.authenticate(
        context: context,
        url: authUrl.toString(),
        callbackUrlScheme: 'anymex',
        forceWebAuth: true,
      );
    }

    if (resultUrl == null || resultUrl.isEmpty) return false;
    final uri = Uri.tryParse(resultUrl);
    if (uri == null) return false;
    if (uri.queryParameters['state'] != state) return false;
    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) return false;

    return _exchange({
      'client_id': applicationId,
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirect,
      'code_verifier': verifier,
    });
  }

  static Future<String?> _authenticateViaLoopback(Uri authUrl) async {
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, desktopPort);
      final done = Completer<String?>();
      final sub = server.listen((request) {
        if (request.uri.path != '/discord') {
          request.response.statusCode = HttpStatus.notFound;
          unawaited(request.response.close());
          return;
        }
        request.response
          ..headers.contentType = ContentType.html
          ..write(
            '<!doctype html><meta charset="utf-8"><title>AnymeX</title>'
            '<body style="font-family:sans-serif;text-align:center;margin-top:20vh">'
            '<p>Signed in to Discord. You can close this tab and return to AnymeX.</p>',
          );
        unawaited(request.response.close());
        if (!done.isCompleted) {
          done.complete(request.uri.toString());
        }
      });

      final launched = await launchUrl(
        authUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await sub.cancel();
        return null;
      }

      try {
        return await done.future.timeout(const Duration(minutes: 5));
      } finally {
        await sub.cancel();
      }
    } catch (_) {
      return null;
    } finally {
      await server?.close(force: true);
    }
  }

  static Future<String?> getAccessToken() async {
    final refresh = _refreshToken;
    if (refresh.isEmpty) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final access = _accessToken;
    if (access.isNotEmpty && now + _skewMs < _expiresAt) {
      return access;
    }
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    final completer = Completer<String?>();
    _refreshCompleter = completer;
    try {
      final ok = await _exchange({
        'client_id': applicationId,
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
      });
      final next = ok ? _accessToken : null;
      completer.complete(next == null || next.isEmpty ? null : next);
      return next;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }

  static Future<bool> _exchange(Map<String, String> form) async {
    try {
      final res = await http.post(
        Uri.parse(tokenEndpoint),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: form,
      );
      if (res.statusCode != 200) {
        if (res.statusCode == 400 && res.body.contains('invalid_grant')) {
          clearAll();
        }
        return false;
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final access = data['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      final refresh = data['refresh_token']?.toString() ?? _refreshToken;
      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 604800;
      KvHelper.set(_accessKey, access);
      if (refresh.isNotEmpty) {
        KvHelper.set(_refreshKey, refresh);
      }
      KvHelper.set(
        _expiryKey,
        DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> revoke() async {
    final refresh = _refreshToken;
    clearAll();
    if (refresh.isEmpty) return;
    try {
      await http.post(
        Uri.parse(revokeEndpoint),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'client_id': applicationId,
          'token': refresh,
          'token_type_hint': 'refresh_token',
        },
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> fetchUserProfile() async {
    final token = await getAccessToken();
    if (token == null) return null;
    final me = await http.get(
      Uri.parse('$apiBaseUrl/users/@me'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (me.statusCode == 200) {
      return jsonDecode(me.body) as Map<String, dynamic>;
    }
    final oauth = await http.get(
      Uri.parse('$apiBaseUrl/oauth2/@me'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (oauth.statusCode == 200) {
      final decoded = jsonDecode(oauth.body) as Map<String, dynamic>;
      final user = decoded['user'];
      if (user is Map<String, dynamic>) return user;
    }
    return null;
  }

  static Future<bool> updateHeadlessPresence(
    Map<String, dynamic> activity, {
    bool retry = true,
  }) async {
    if (!isLinked) return false;
    final token = await getAccessToken();
    if (token == null) return false;
    final session = sessionToken;
    final payload = <String, dynamic>{
      'activities': [activity],
      if (session != null) 'token': session,
    };
    try {
      final res = await http.post(
        Uri.parse('$apiBaseUrl/users/@me/headless-sessions'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      );
      if (res.statusCode == 401 && retry) {
        saveSessionToken(null);
        dropAccessToken();
        return await updateHeadlessPresence(activity, retry: false);
      }
      if (res.statusCode == 202 && retry) {
        Map<String, dynamic>? data;
        try {
          data = jsonDecode(res.body) as Map<String, dynamic>?;
        } catch (_) {}
        final wait = (data != null && data['retry_after'] is num)
            ? (data['retry_after'] as num).toInt()
            : 4000;
        await Future<void>.delayed(
          Duration(milliseconds: wait.clamp(0, 15000)),
        );
        return await updateHeadlessPresence(activity, retry: false);
      }
      if (res.statusCode != 200) {
        Logger.i('Headless presence failed (${res.statusCode}): ${res.body}');
        return false;
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      saveSessionToken(data['token']?.toString());
      return sessionToken != null;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearHeadlessPresence() async {
    final session = sessionToken;
    if (session == null || !isLinked) return;
    final token = await getAccessToken();
    if (token == null) return;
    try {
      final res = await http.post(
        Uri.parse('$apiBaseUrl/users/@me/headless-sessions/delete'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'token': session}),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        saveSessionToken(null);
      }
    } catch (_) {}
  }
}
