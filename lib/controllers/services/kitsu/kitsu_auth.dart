import 'dart:async';
import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class KitsuAuth {
  static const String tokenEndpoint = 'https://kitsu.io/api/oauth/token';

  static const String _accessTokenKey = 'kitsu_access_token';
  static const String _refreshTokenKey = 'kitsu_refresh_token';
  static const String _expiresAtKey = 'kitsu_expires_at';
  static const String _userIdKey = 'kitsu_user_id';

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

  bool get hasToken => accessToken != null;

  bool get isTokenExpiringSoon {
    final exp = expiresAt;
    if (exp <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return exp - nowSec < 300;
  }

  void saveUserId(String id) {
    KvHelper.set(_userIdKey, id);
  }

  Future<bool> loginWithCredentials(String username, String password) async {
    try {
      final response = await _client.post(
        Uri.parse(tokenEndpoint),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'grant_type': 'password',
          'username': username.trim(),
          'password': password,
        },
      );
      if (response.statusCode != 200) {
        Logger.e(
          'Kitsu login failed (${response.statusCode}): ${response.body}',
        );
        return false;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _persistTokenResponse(data);
      return accessToken != null;
    } catch (e) {
      Logger.e('Kitsu login error: $e');
      return false;
    }
  }

  Future<bool> showLoginSheet(BuildContext context) async {
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    var obscure = true;
    var isLoading = false;
    String? errorText;

    final result = await AnymeXSheet(
      showDragHandle: true,
      heroTitle: 'Sign in to Kitsu',
      heroSubtitle: 'Use your Kitsu email and password',
      customWidget: StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final colors = sheetCtx.colors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: usernameController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  hintText: 'Email',
                  prefixIcon: const Icon(Icons.email_outlined),
                  filled: true,
                  fillColor: colors.surfaceContainer.opaque(0.5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                obscureText: obscure,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setSheetState(() => obscure = !obscure),
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainer.opaque(0.5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                AnymeXText(
                  errorText!,
                  size: 12,
                  color: colors.error,
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final user = usernameController.text.trim();
                          final pass = passwordController.text;
                          if (user.isEmpty || pass.isEmpty) {
                            setSheetState(() {
                              errorText = 'Enter both email and password';
                            });
                            return;
                          }
                          setSheetState(() {
                            isLoading = true;
                            errorText = null;
                          });
                          final ok = await loginWithCredentials(user, pass);
                          if (!sheetCtx.mounted) return;
                          if (ok) {
                            Navigator.of(sheetCtx).pop(true);
                          } else {
                            setSheetState(() {
                              isLoading = false;
                              errorText = 'Invalid credentials or network error';
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: colors.onPrimary,
                          ),
                        )
                      : AnymeXText.bold(
                          'Sign In',
                          size: 15,
                          color: colors.onPrimary,
                        ),
                ),
              ),
            ],
          );
        },
      ),
    ).show<bool>(context);

    Future.delayed(const Duration(milliseconds: 500), () {
      usernameController.dispose();
      passwordController.dispose();
    });
    return result == true;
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
        },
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
        'Kitsu token refresh failed (${response.statusCode}): ${response.body}',
      );
      completer.complete(false);
      return false;
    } catch (e) {
      Logger.e('Kitsu token refresh error: $e');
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

    if (access.isNotEmpty) {
      KvHelper.set(_accessTokenKey, access);
    }
    if (refresh.isNotEmpty) {
      KvHelper.set(_refreshTokenKey, refresh);
    }

    final baseSec = createdAt is int
        ? createdAt
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final expInSec = expiresIn is int ? expiresIn : 0;
    if (expInSec > 0) {
      KvHelper.set(_expiresAtKey, baseSec + expInSec);
    }
  }

  void clearTokens() {
    KvHelper.set(_accessTokenKey, '');
    KvHelper.set(_refreshTokenKey, '');
    KvHelper.set(_expiresAtKey, 0);
    KvHelper.set(_userIdKey, '');
  }
}
