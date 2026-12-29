import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:webview_all/webview_all.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';

class OauthHelper {
  static const String webRedirectUri =
      'https://ryanyuuki.github.io/anymex-login/';
  static Completer<String>? _pendingCallbackCompleter;
  static String? _pendingCallbackScheme;

  static String? extractCode(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('code=')) {
      final parsed = Uri.tryParse(trimmed);
      final code = parsed?.queryParameters['code'];
      if (code != null && code.isNotEmpty) return code;
      final match = RegExp(r'[?&]code=([^&#\s]+)').firstMatch(trimmed);
      if (match != null) return Uri.decodeComponent(match.group(1)!);
    }
    return trimmed;
  }

  static Future<String?> promptForAuthCode({
    required BuildContext context,
    required String url,
    required String serviceName,
  }) async {
    await launchUrlString(url, mode: LaunchMode.externalApplication);
    if (!context.mounted) return null;

    final controller = TextEditingController();
    final colors = context.colors;
    String? extractedCode;

    await AnymeXDialog(
      title: context.l10n.loginWithToken,
      confirmText: context.l10n.login,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        extractedCode = extractCode(controller.text);
      },
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXText(
            'Complete $serviceName sign-in in your browser, then paste the code from the redirect page below.',
            color: colors.onSurface.opaque(0.75),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: context.l10n.enterTokenHere,
              hintStyle: TextStyle(
                color: colors.onSurface.opaque(0.5),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.primary),
              ),
            ),
            style: TextStyle(color: colors.onSurface),
            maxLines: 3,
            minLines: 1,
          ),
        ],
      ),
    ).show(context);

    controller.dispose();
    return extractedCode;
  }

  static bool tryCompleteCallback(Uri uri) {
    final completer = _pendingCallbackCompleter;
    final scheme = _pendingCallbackScheme;
    if (completer == null || completer.isCompleted) return false;
    if (scheme != null && uri.scheme.toLowerCase() != scheme.toLowerCase()) {
      return false;
    }
    completer.complete(uri.toString());
    _pendingCallbackCompleter = null;
    _pendingCallbackScheme = null;
    return true;
  }

  static Future<String?> authenticate({
    required BuildContext context,
    required String url,
    required String callbackUrlScheme,
    bool forceWebAuth = false,
  }) async {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final supportsWebView =
        !forceWebAuth && (isDesktop || Platform.isAndroid || Platform.isIOS);

    if (supportsWebView) {
      try {
        final result = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (context) => OauthWebViewPage(
              url: url,
              callbackUrlScheme: callbackUrlScheme,
            ),
            fullscreenDialog: true,
          ),
        );
        return result;
      } catch (e) {
        debugPrint('WebView login error: $e');
      }
    }

    final callbackCompleter = Completer<String>();
    _pendingCallbackCompleter = callbackCompleter;
    _pendingCallbackScheme = callbackUrlScheme;

    try {
      if (isDesktop) {
        final launched = await launchUrlString(
          url,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) return null;
        final result = await callbackCompleter.future.timeout(
          const Duration(minutes: 5),
          onTimeout: () => '',
        );
        return result.isNotEmpty ? result : null;
      }

      final webAuthFuture = FlutterWebAuth2.authenticate(
        url: url,
        callbackUrlScheme: callbackUrlScheme,
      ).catchError((Object e) {
        debugPrint('FlutterWebAuth2 error: $e');
        return '';
      });

      final result = await Future.any<String>([
        webAuthFuture.then((value) {
          if (value.isNotEmpty) return value;
          return callbackCompleter.future.timeout(
            const Duration(minutes: 5),
            onTimeout: () => '',
          );
        }),
        callbackCompleter.future,
      ]);

      if (result.isNotEmpty) {
        return result;
      }
    } catch (e) {
      debugPrint('OAuth external browser error: $e');
    } finally {
      if (identical(_pendingCallbackCompleter, callbackCompleter)) {
        _pendingCallbackCompleter = null;
        _pendingCallbackScheme = null;
      }
    }

    return null;
  }
}

class OauthWebViewPage extends StatefulWidget {
  final String url;
  final String callbackUrlScheme;

  const OauthWebViewPage({
    super.key,
    required this.url,
    required this.callbackUrlScheme,
  });

  @override
  State<OauthWebViewPage> createState() => _OauthWebViewPageState();
}

class _OauthWebViewPageState extends State<OauthWebViewPage> {
  late final WebViewController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _checkUrl(url);
          },
          onUrlChange: (change) {
            if (change.url != null) {
              _checkUrl(change.url!);
            }
          },
          onNavigationRequest: (request) {
            if (_checkUrl(request.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  bool _checkUrl(String url) {
    if (url.startsWith('${widget.callbackUrlScheme}://') ||
        url.contains('code=')) {
      if (!_finished) {
        _finished = true;
        Navigator.pop(context, url);
        return true;
      }
    }
    return false;
  }

  Widget _buildFrostedPill(
    BuildContext context, {
    required BorderRadius borderRadius,
    required Widget child,
    EdgeInsetsGeometry? padding,
    double? width,
    double? height,
  }) {
    final colors = context.colors;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest
                .opaque(0.55, iReallyMeanIt: true),
            borderRadius: borderRadius,
            border: AnymeXBorder.boxBorder(context),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(top: topPad + 64),
              child: WebViewWidget(
                controller: _controller,
              ),
            ),
          ),
          Positioned(
            top: topPad + 12,
            left: 16,
            right: 16,
            child: Row(
              children: [
                _buildFrostedPill(
                  context,
                  width: 40,
                  height: 40,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.pop(context),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 16,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _buildFrostedPill(
                  context,
                  height: 40,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    child: AnymeXText(
                      Get.context!.l10n.signIn,
                      variant: TextVariant.semiBold,
                      size: 14,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
