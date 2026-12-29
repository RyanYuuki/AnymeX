import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/oauth_helper.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class TraktAuth {
  static const String clientId = 'IPSuTHAh8knD7I_6NxvMk38BNdju2COVwVXQRJmgNo0';
  static const String redirectUri =
      'https://ryanyuuki.github.io/anymex-login/';
  static const String callbackScheme = 'anymex';
  static const String authorizeEndpoint = 'https://trakt.tv/oauth/authorize';
  static const String tokenEndpoint = 'https://api.trakt.tv/oauth/token';
  static const String revokeEndpoint = 'https://api.trakt.tv/oauth/revoke';

  static const String _accessTokenKey = 'trakt_access_token';
  static const String _refreshTokenKey = 'trakt_refresh_token';
  static const String _expiresAtKey = 'trakt_expires_at';

  http.Client get _client => NetworkManager.instance.compatibleClient;
  Completer<bool>? _refreshCompleter;

  String? get accessToken {
    final token = KvHelper.get<String>(_accessTokenKey, defaultVal: '');
    return token.isEmpty ? null : token;
  }

  String? get refreshToken {
    final token = KvHelper.get<String>(_refreshTokenKey, defaultVal: '');
    return token.isEmpty ? null : token;
  }

  int get expiresAt => KvHelper.get<int>(_expiresAtKey, defaultVal: 0);

  bool get hasToken => accessToken != null;

  bool get isTokenExpiringSoon {
    final exp = expiresAt;
    if (exp <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return exp - nowSec < 300;
  }

  String _generateRandomUrlSafe(int byteLength) {
    final random = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String _generateCodeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  Future<bool> login(BuildContext context) async {
    final selectedMethod = await showLoginMethodSheet(
      context: context,
      title: 'Login to Trakt',
      serviceName: 'Trakt',
      showTokenOption: true,
    );
    if (selectedMethod == null || !context.mounted) return false;
    final forceWebAuth = selectedMethod == 'browser_external';

    final state = _generateRandomUrlSafe(24);
    final codeVerifier = _generateRandomUrlSafe(48);
    final codeChallenge = _generateCodeChallenge(codeVerifier);

    final authUri = Uri.parse(authorizeEndpoint).replace(queryParameters: {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    });

    if (selectedMethod == 'token') {
      final code = await OauthHelper.promptForAuthCode(
        context: context,
        url: authUri.toString(),
        serviceName: 'Trakt',
      );
      if (code == null || code.isEmpty) return false;
      return _exchangeCodeForToken(code, codeVerifier);
    }

    final resultUrl = await OauthHelper.authenticate(
      context: context,
      url: authUri.toString(),
      callbackUrlScheme: callbackScheme,
      forceWebAuth: forceWebAuth,
    );

    if (resultUrl == null || resultUrl.isEmpty) return false;

    final callbackUri = Uri.tryParse(resultUrl);
    if (callbackUri == null) return false;

    final returnedState = callbackUri.queryParameters['state'];
    if (returnedState != state) {
      Logger.e('Trakt OAuth state mismatch');
      return false;
    }

    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      Logger.e('Trakt OAuth missing authorization code');
      return false;
    }

    return _exchangeCodeForToken(code, codeVerifier);
  }

  Future<bool> _exchangeCodeForToken(String code, String codeVerifier) async {
    try {
      final response = await _client.post(
        Uri.parse(tokenEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'code': code,
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'grant_type': 'authorization_code',
          'code_verifier': codeVerifier,
        }),
      );
      if (response.statusCode != 200) {
        Logger.e(
          'Trakt token exchange failed (${response.statusCode}): ${response.body}',
        );
        return false;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _persistTokenResponse(data);
      return accessToken != null;
    } catch (e) {
      Logger.e('Trakt token exchange error: $e');
      return false;
    }
  }

  Future<bool> refreshSession() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final currentRefresh = refreshToken;
    if (currentRefresh == null || currentRefresh.isEmpty) {
      return false;
    }

    final completer = Completer<bool>();
    _refreshCompleter = completer;

    try {
      final response = await _client.post(
        Uri.parse(tokenEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'refresh_token': currentRefresh,
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'grant_type': 'refresh_token',
        }),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _persistTokenResponse(data);
        completer.complete(true);
        return true;
      }
      if (response.statusCode == 400 || response.statusCode == 401) {
        clearTokens();
      }
      Logger.e(
        'Trakt token refresh failed (${response.statusCode}): ${response.body}',
      );
      completer.complete(false);
      return false;
    } catch (e) {
      Logger.e('Trakt token refresh error: $e');
      completer.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  void _persistTokenResponse(Map<String, dynamic> data) {
    final access = data['access_token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString() ?? '';
    final createdAt = data['created_at'];
    final expiresIn = data['expires_in'];

    if (access.isNotEmpty) KvHelper.set(_accessTokenKey, access);
    if (refresh.isNotEmpty) KvHelper.set(_refreshTokenKey, refresh);

    final baseSec = createdAt is int
        ? createdAt
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final expInSec = expiresIn is int ? expiresIn : 0;
    if (expInSec > 0) KvHelper.set(_expiresAtKey, baseSec + expInSec);
  }

  Future<void> revokeAndClear() async {
    final token = accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _client.post(
          Uri.parse(revokeEndpoint),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'token': token,
            'client_id': clientId,
          }),
        );
      } catch (e) {
        Logger.e('Trakt token revoke error: $e');
      }
    }
    clearTokens();
  }

  void clearTokens() {
    KvHelper.set(_accessTokenKey, '');
    KvHelper.set(_refreshTokenKey, '');
    KvHelper.set(_expiresAtKey, 0);
  }
}
