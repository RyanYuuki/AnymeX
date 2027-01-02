import 'dart:async';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:webview_all/webview_all.dart';
import 'package:get/get.dart';
import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class CloudflareBypassWebView extends StatefulWidget {
  final String url;

  const CloudflareBypassWebView({super.key, required this.url});

  @override
  State<CloudflareBypassWebView> createState() =>
      _CloudflareBypassWebViewState();
}

class _CloudflareBypassWebViewState extends State<CloudflareBypassWebView> {
  late final WebViewController _controller;
  bool _isLoading = true;
  double _progress = 0.0;
  bool _synced = false;
  bool _initialLoad = true;
  String? _initialClearance;
  bool _loadFailed = false;
  bool _mainFrameError = false;
  String? _loadErrorDescription;
  Timer? _loadTimer;

  static const _loadTimeout = Duration(seconds: 60);

  Uri get _parsedUri => Uri.parse(widget.url);

  String get _displayHost =>
      _parsedUri.host.isNotEmpty ? _parsedUri.host : widget.url;

  @override
  void initState() {
    super.initState();
    _initCookieBaseline();
    _initController();
  }

  void _initController() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _startLoadTimer();
            if (mounted) {
              setState(() {
                _isLoading = true;
                _loadFailed = false;
                _mainFrameError = false;
                _loadErrorDescription = null;
              });
            }
          },
          onPageFinished: (url) async {
            _cancelLoadTimer();
            if (mounted) {
              setState(() {
                _isLoading = false;
                _progress = 1.0;
                // Windows/Android report a main-frame error just before
                // onPageFinished; keep that failure instead of clearing it.
                // A timeout failure is cleared: the page did finish.
                _loadFailed = _mainFrameError;
                if (!_loadFailed) _loadErrorDescription = null;
              });
            }

            final cleared = await _syncCookiesAndUserAgent();
            _initialLoad = false;
            if (cleared && mounted) {
              setState(() => _synced = true);
              snackBar(context.l10n.cloudflareChallengeSolved);
              await Future.delayed(const Duration(milliseconds: 600));
              if (!context.mounted) return;
              Navigator.of(context).pop(true);
            }
          },
          onWebResourceError: (error) {
            // Sub-resource failures (blocked trackers/images) must not
            // blank a page that otherwise loaded. Platforms that do not
            // report isForMainFrame only count while still loading;
            // onPageFinished clears the error if the page completes.
            final isMainFrame = error.isForMainFrame ?? _isLoading;
            if (isMainFrame) {
              _markLoadFailed(error.description);
            }
          },
          onProgress: (progress) {
            if (mounted) {
              setState(() => _progress = progress / 100);
            }
          },
          onNavigationRequest: (action) => NavigationDecision.navigate,
        ),
      );

    final userAgent = AnymeXRuntimeBridge.userAgentMap[_parsedUri.host] ??
        AnymeXRuntimeBridge.userAgentMap[
            _parsedUri.host.replaceFirst('www.', '')];
    if (userAgent != null && userAgent.isNotEmpty) {
      _controller.setUserAgent(userAgent);
    }

    _loadInitialUrl();
  }

  Future<void> _loadInitialUrl() async {
    _startLoadTimer();
    try {
      await _controller.loadRequest(Uri.parse(widget.url));
    } catch (_) {
      _markLoadFailed();
    }
  }

  Future<void> _retryLoad() async {
    if (mounted) {
      setState(() {
        _loadFailed = false;
        _mainFrameError = false;
        _loadErrorDescription = null;
        _isLoading = true;
        _progress = 0;
      });
    }
    _startLoadTimer();
    try {
      await _controller.reload();
    } catch (_) {
      try {
        await _controller.loadRequest(Uri.parse(widget.url));
      } catch (_) {
        _markLoadFailed();
      }
    }
  }

  void _startLoadTimer() {
    _loadTimer?.cancel();
    _loadTimer = Timer(_loadTimeout, () {
      if (!mounted || !_isLoading) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
        _loadErrorDescription = null;
      });
    });
  }

  void _cancelLoadTimer() {
    _loadTimer?.cancel();
    _loadTimer = null;
  }

  void _markLoadFailed([String? description]) {
    _cancelLoadTimer();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _progress = 0;
      _loadFailed = true;
      _mainFrameError = true;
      _loadErrorDescription =
          (description == null || description.isEmpty) ? null : description;
    });
  }

  @override
  void dispose() {
    _cancelLoadTimer();
    super.dispose();
  }

  Future<void> _initCookieBaseline() async {
    try {
      final uri = _parsedUri;
      if (uri.hasScheme && uri.host.isNotEmpty) {
        final origin = '${uri.scheme}://${uri.host}';
        final cookieManager = WebViewCookieManager();
        final cookies = await cookieManager.getCookies(domain: Uri.parse(origin));
        for (final c in cookies) {
          if (c.name == 'cf_clearance') {
            _initialClearance = c.value.toString();
            break;
          }
        }
      }
    } catch (_) {}
  }

  Future<bool> _isChallengeActive() async {
    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          var title = (document.title || "").toLowerCase();
          if (title.indexOf("just a moment") !== -1 ||
              title.indexOf("attention required") !== -1 ||
              title.indexOf("checking your browser") !== -1) {
            return true;
          }
          if (document.querySelector("#challenge-stage, #cf-challenge-running, #challenge-form, .challenge-form, #challenge-platform, iframe[src*='cloudflare'], iframe[src*='turnstile']")) {
            return true;
          }
          return false;
        })()
      ''');
      return result == true || result == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<bool> _syncCookiesAndUserAgent() async {
    final currentUrl = await _controller.currentUrl() ?? widget.url;

    final uri = Uri.tryParse(currentUrl);
    final origin = (uri != null && uri.hasScheme && uri.host.isNotEmpty)
        ? '${uri.scheme}://${uri.host}'
        : currentUrl;

    final cookieManager = WebViewCookieManager();
    List<WebViewCookie> cookies = [];
    try {
      cookies = await cookieManager.getCookies(domain: Uri.parse(origin));
    } catch (_) {}

    bool hasFreshClearance = false;
    if (cookies.isNotEmpty) {
      final cookieString =
          cookies.map((c) => '${c.name}=${c.value}').join('; ');
      await AnymeXRuntimeBridge.setCookies(origin, cookieString);
      try {
        await Get.find<NetworkManager>()
            .cookieManager
            .readCookiesFromWebView(Uri.parse(origin), _controller);
      } catch (_) {}
      for (final c in cookies) {
        if (c.name == 'cf_clearance') {
          final val = c.value.toString();
          if (_initialClearance == null || val != _initialClearance) {
            hasFreshClearance = true;
          }
          break;
        }
      }
    }

    final uaResult =
        await _controller.runJavaScriptReturningResult('navigator.userAgent');

    final ua = uaResult.toString().replaceAll('"', '');
    if (ua.isNotEmpty && ua != 'null') {
      await AnymeXRuntimeBridge.setUserAgent(origin, ua);
    }
    final isChallenging = await _isChallengeActive();
    return hasFreshClearance && !isChallenging && !_initialLoad;
  }

  void _onSyncPressed() async {
    await _syncCookiesAndUserAgent();
    if (mounted) {
      setState(() => _synced = true);
      snackBar(context.l10n.cookiesUserAgentSynced);
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: colors.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: context.l10n.close,
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.shield_rounded,
                      color: colors.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          context.l10n.bypassCloudflare,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        AnymeXText(
                          _displayHost,
                          style: TextStyle(
                            color: colors.onSurface.withValues(alpha: 0.55),
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: _isLoading
                        ? Padding(
                            key: const ValueKey('loading'),
                            padding: const EdgeInsets.all(8.0),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.primary,
                              ),
                            ),
                          )
                        : TextButton.icon(
                            key: ValueKey(_synced),
                            onPressed: _onSyncPressed,
                            icon: Icon(
                              _synced
                                  ? Icons.check_circle_rounded
                                  : Icons.sync_rounded,
                              size: 18,
                              color:
                                  _synced ? colors.primary : colors.onSurface,
                            ),
                            label: AnymeXText(
                              _synced ? context.l10n.syncedExclaim : context.l10n.syncCookies,
                              style: TextStyle(
                                fontSize: 13,
                                color:
                                    _synced ? colors.primary : colors.onSurface,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (_progress > 0 && _progress < 1)
              LinearProgressIndicator(
                value: _progress,
                backgroundColor: colors.surfaceContainerHighest,
                color: colors.primary,
                minHeight: 2,
              ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: colors.primaryContainer.withValues(alpha: 0.35),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 14,
                      color: colors.onPrimaryContainer.withValues(alpha: 0.8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnymeXText(
                      context.l10n.completeAnyCloudflareChallengeThenTap,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onPrimaryContainer.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WebViewWidget(
                    controller: _controller,
                  ),
                  if (_loadFailed) _buildLoadError(colors),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError(ColorScheme colors) {
    return ColoredBox(
      color: colors.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              AnymeXText(
                context.l10n.somethingWentWrong,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              AnymeXText(
                _displayHost,
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 13,
                ),
                textAlign: TextAlign.center,
              ),
              if (_loadErrorDescription != null) ...[
                const SizedBox(height: 8),
                AnymeXText(
                  _loadErrorDescription!,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _retryLoad,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: AnymeXText(context.l10n.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension CloudflareBypassNavigation on BuildContext {
  Future<void> openCloudflareBypass(String url) async {
    navigate(
      () => CloudflareBypassWebView(url: url),
    );
  }
}
