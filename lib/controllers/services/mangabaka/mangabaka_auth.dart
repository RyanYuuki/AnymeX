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

class MangaBakaAuth {
  static const String clientId = 'BGWEzEcjyTHJlHLpPOxcTnsFpIPvfehi';
  static const String redirectUri = 'anymex://callback';
  static const String callbackScheme = 'anymex';
  static const String authorizeEndpoint =
      'https://mangabaka.org/auth/oauth2/authorize';
  static const String tokenEndpoint =
      'https://mangabaka.org/auth/oauth2/token';
  static const String revokeEndpoint =
      'https://mangabaka.org/auth/oauth2/revoke';
  static const String scopes =
      'openid profile library.read library.write stack.read offline_access';

  static const String _accessTokenKey = 'mangabaka_access_token';
  static const String _refreshTokenKey = 'mangabaka_refresh_token';
  static const String _expiresAtKey = 'mangabaka_expires_at';
  static const String _userIdKey = 'mangabaka_user_id';
  static const String _contentRatingKey = 'mangabaka_content_rating';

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

  String? get userId {
    final id = KvHelper.get<String>(_userIdKey, defaultVal: '');
    return id.isEmpty ? null : id;
  }

  String get contentRatingFilter =>
      KvHelper.get<String>(_contentRatingKey, defaultVal: 'safe');

  set contentRatingFilter(String value) {
    KvHelper.set(_contentRatingKey, value);
  }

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
      title: 'Login to MangaBaka',
      serviceName: 'MangaBaka',
      showTokenOption: true,
    );
    if (selectedMethod == null || !context.mounted) return false;
    final forceWebAuth = selectedMethod == 'browser_external';
    final useWebRedirect = selectedMethod == 'token';
    final activeRedirectUri =
        useWebRedirect ? OauthHelper.webRedirectUri : redirectUri;

    final state = _generateRandomUrlSafe(24);
    final codeVerifier = _generateRandomUrlSafe(48);
    final codeChallenge = _generateCodeChallenge(codeVerifier);

    final authUri = Uri.parse(authorizeEndpoint).replace(queryParameters: {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': activeRedirectUri,
      'scope': scopes,
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    });

    if (useWebRedirect) {
      final code = await OauthHelper.promptForAuthCode(
        context: context,
        url: authUri.toString(),
        serviceName: 'MangaBaka',
      );
      if (code == null || code.isEmpty) return false;
      return _exchangeCodeForToken(
        code,
        codeVerifier,
        activeRedirectUri: activeRedirectUri,
      );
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
      Logger.e('MangaBaka OAuth state mismatch');
      return false;
    }

    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      Logger.e('MangaBaka OAuth missing authorization code');
      return false;
    }

    return _exchangeCodeForToken(
      code,
      codeVerifier,
      activeRedirectUri: activeRedirectUri,
    );
  }

  Future<bool> _exchangeCodeForToken(
    String code,
    String codeVerifier, {
    String activeRedirectUri = redirectUri,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(tokenEndpoint),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': activeRedirectUri,
          'client_id': clientId,
          'code_verifier': codeVerifier,
        },
      );

      if (response.statusCode != 200) {
        Logger.e(
          'MangaBaka token exchange failed (${response.statusCode}): ${response.body}',
        );
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _persistTokenResponse(data);
      return accessToken != null;
    } catch (e) {
      Logger.e('MangaBaka token exchange error: $e');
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
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'grant_type': 'refresh_token',
          'refresh_token': currentRefresh,
          'client_id': clientId,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _persistTokenResponse(data);
        completer.complete(true);
        return true;
      }

      if (response.statusCode == 400 &&
          response.body.contains('invalid_grant')) {
        clearTokens();
      }
      Logger.e(
        'MangaBaka token refresh failed (${response.statusCode}): ${response.body}',
      );
      completer.complete(false);
      return false;
    } catch (e) {
      Logger.e('MangaBaka token refresh error: $e');
      completer.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  void _persistTokenResponse(Map<String, dynamic> data) {
    final access = data['access_token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString() ?? '';
    final expAt = data['expires_at'];
    final expIn = data['expires_in'];

    if (access.isNotEmpty) {
      KvHelper.set(_accessTokenKey, access);
    }
    if (refresh.isNotEmpty) {
      KvHelper.set(_refreshTokenKey, refresh);
    }

    int computedExpiresAt = 0;
    if (expAt is int) {
      computedExpiresAt = expAt;
    } else if (expIn is int) {
      computedExpiresAt =
          (DateTime.now().millisecondsSinceEpoch ~/ 1000) + expIn;
    }
    if (computedExpiresAt > 0) {
      KvHelper.set(_expiresAtKey, computedExpiresAt);
    }
  }

  void saveUserId(String id) {
    KvHelper.set(_userIdKey, id);
  }

  Future<void> revokeAndClear() async {
    final token = refreshToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _client.post(
          Uri.parse(revokeEndpoint),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {
            'token': token,
            'token_type_hint': 'refresh_token',
            'client_id': clientId,
          },
        );
      } catch (e) {
        Logger.e('MangaBaka token revoke error: $e');
      }
    }
    clearTokens();
  }

  void clearTokens() {
    KvHelper.set(_accessTokenKey, '');
    KvHelper.set(_refreshTokenKey, '');
    KvHelper.set(_expiresAtKey, 0);
    KvHelper.set(_userIdKey, '');
  }
}
