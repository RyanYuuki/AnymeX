import 'package:anymex/controllers/source/cloudflare_challenge.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/cloudflare_webview.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:rhttp/rhttp.dart';

class LogInterceptor extends Interceptor {
  @override
  Future<InterceptorResult<HttpRequest>> beforeRequest(
    HttpRequest request,
  ) async {
    request.additionalData['startTime'] = DateTime.now();
    debugPrint('→ ${request.method.value} ${request.url}');
    return Interceptor.next(request);
  }

  @override
  Future<InterceptorResult<HttpResponse>> afterResponse(
    HttpResponse response,
  ) async {
    final start = response.request.additionalData['startTime'];
    final ms = start is DateTime
        ? DateTime.now().difference(start).inMilliseconds
        : null;
    final remaining = response.headerMap['x-ratelimit-remaining'];
    final parts = <String>[
      '← ${response.statusCode}',
      response.request.url.toString(),
    ];

    if (ms != null) {
      parts.add('(${ms}ms)');
    }

    if (remaining != null) {
      parts.add('Remaining: $remaining');
    }

    debugPrint(parts.join(' '));

    final cloudflare = isCloudflareChallengeResponse(
        response.statusCode, response.headerMap['server']);

    if (cloudflare) {
      // Let any in-flight extension fallback attempt notice that this
      // attempt hit a Cloudflare challenge (and pause for the bypass
      // prompt below) instead of silently moving to the next extension.
      CloudflareChallengeStore.instance
          .record(response.request.url.toString());
      snackBar(
        Get.context!.l10n.detectedCloudflareProtectionTapTo,
        title: 'Cloudflare',
        icon: Icons.warning_amber_rounded,
        iconColor: const Color(0xFFFFB74D),
        onTap: () {
          navigate(() => CloudflareBypassWebView(url: response.request.url.toString()));
        },
      );
    }

    return Interceptor.next();
  }

  @override
  Future<InterceptorResult<RhttpException>> onError(
    RhttpException exception,
  ) async {
    final req = exception.request;
    final start = req.additionalData['startTime'];
    final ms = start is DateTime
        ? DateTime.now().difference(start).inMilliseconds
        : null;

    debugPrint(
      '× ${req.method.value} ${req.url}'
      '${ms != null ? ' (${ms}ms)' : ''}\n'
      '  $exception',
    );

    return Interceptor.next();
  }
}
