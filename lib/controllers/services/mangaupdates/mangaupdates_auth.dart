import 'dart:convert';

import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class MangaUpdatesAuth {
  static const String loginEndpoint =
      'https://api.mangaupdates.com/v1/account/login';
  static const String logoutEndpoint =
      'https://api.mangaupdates.com/v1/account/logout';
  static const String userAgent =
      'AnymeX/1.0 (+https://github.com/RyanYuuki/AnymeX)';

  static const String _sessionTokenKey = 'mangaupdates_session_token';
  static const String _userIdKey = 'mangaupdates_user_id';

  http.Client get _client => NetworkManager.instance.compatibleClient;

  String? get sessionToken {
    final token = KvHelper.get<String>(_sessionTokenKey, defaultVal: '');
    return token.isEmpty ? null : token;
  }

  String? get userId {
    final id = KvHelper.get<String>(_userIdKey, defaultVal: '');
    return id.isEmpty ? null : id;
  }

  bool get hasToken => sessionToken != null;

  void saveUserId(String id) {
    KvHelper.set(_userIdKey, id);
  }

  Future<bool> loginWithCredentials(String username, String password) async {
    try {
      final response = await _client.put(
        Uri.parse(loginEndpoint),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'User-Agent': userAgent,
        },
        body: jsonEncode({
          'username': username.trim(),
          'password': password,
        }),
      );
      if (response.statusCode != 200) {
        Logger.e(
          'MangaUpdates login failed (${response.statusCode}): ${response.body}',
        );
        return false;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final context = data['context'] as Map<String, dynamic>?;
      final token = context?['session_token']?.toString() ?? '';
      final uid = context?['uid']?.toString() ?? '';
      if (token.isEmpty) return false;
      KvHelper.set(_sessionTokenKey, token);
      if (uid.isNotEmpty) KvHelper.set(_userIdKey, uid);
      return true;
    } catch (e) {
      Logger.e('MangaUpdates login error: $e');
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
      heroTitle: 'Sign in to MangaUpdates',
      heroSubtitle: 'Use your MangaUpdates username and password',
      customWidget: StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final colors = sheetCtx.colors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: usernameController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  hintText: 'Username',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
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
                              errorText = 'Enter both username and password';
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

  Future<void> logoutAndClear() async {
    final token = sessionToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _client.post(
          Uri.parse(logoutEndpoint),
          headers: {
            'Authorization': 'Bearer $token',
            'User-Agent': userAgent,
          },
        );
      } catch (e) {
        Logger.e('MangaUpdates logout error: $e');
      }
    }
    clearTokens();
  }

  void clearTokens() {
    KvHelper.set(_sessionTokenKey, '');
    KvHelper.set(_userIdKey, '');
  }
}
