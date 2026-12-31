import 'dart:convert';

import 'package:anymex/controllers/services/anilist/anilist_rate_limiter.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:rhttp/rhttp.dart';

class AnilistDebugLogger {
  static Future<http.StreamedResponse> trace(
    http.BaseRequest request,
    Future<http.StreamedResponse> Function() execute,
  ) async {
    if (!kDebugMode) return execute();

    final caller = _extractCaller();
    final info = _extractGraphqlInfo(request);
    final varsSuffix = info.variables.isNotEmpty ? ' | ${info.variables}' : '';

    Logger.d('→ [$caller] ${info.operation}$varsSuffix', 'ANILIST');

    final sw = Stopwatch()..start();
    try {
      final response = await execute();
      sw.stop();
      final remaining = response.headers['x-ratelimit-remaining'];
      final remText = remaining != null ? ', rem: $remaining' : '';
      Logger.d(
        '← ${response.statusCode} (${sw.elapsedMilliseconds}ms$remText) [$caller] ${info.operation}',
        'ANILIST',
      );
      return response;
    } catch (e) {
      sw.stop();
      Logger.d(
        '× (${sw.elapsedMilliseconds}ms) [$caller] ${info.operation} -> $e',
        'ANILIST',
      );
      rethrow;
    }
  }

  static String _extractCaller() {
    final lines = StackTrace.current.toString().split('\n');
    for (final line in lines) {
      if (!line.contains('package:anymex/')) continue;
      if (line.contains('anilist_interceptor.dart') ||
          line.contains('network_manager.dart') ||
          line.contains('AnilistApi.postQuery')) {
        continue;
      }
      final match = RegExp(r'#\d+\s+([^\s(]+)').firstMatch(line);
      if (match != null) {
        return match.group(1) ?? 'unknown';
      }
    }
    return 'unknown';
  }

  static ({String operation, String variables}) _extractGraphqlInfo(
    http.BaseRequest request,
  ) {
    if (request is! http.Request || request.body.isEmpty) {
      return (operation: request.url.path, variables: '');
    }

    try {
      final decoded = jsonDecode(request.body);
      if (decoded is! Map<String, dynamic>) {
        return (operation: request.url.path, variables: '');
      }

      final query = (decoded['query']?.toString() ?? '').trim();
      final opType =
          query.startsWith('mutation') ? 'mutation' : 'query';

      String opName = '';
      final namedMatch =
          RegExp(r'^(?:query|mutation)\s+([A-Za-z0-9_]+)').firstMatch(query);
      if (namedMatch != null) {
        opName = namedMatch.group(1) ?? '';
      } else {
        final bodyStart = query.indexOf('{');
        if (bodyStart != -1) {
          final inner = query.substring(bodyStart + 1);
          final fields = RegExp(r'(?:^|[\s,{])(?:[A-Za-z0-9_]+\s*:\s*)?([A-Za-z0-9_]+)\s*[\(\{]')
              .allMatches(inner)
              .map((m) => m.group(1))
              .whereType<String>()
              .take(3)
              .toList();
          if (fields.isNotEmpty) {
            opName = fields.join(', ');
          }
        }
      }

      final operation = opName.isNotEmpty ? '$opType($opName)' : opType;

      String varsText = '';
      final vars = decoded['variables'];
      if (vars is Map && vars.isNotEmpty) {
        final raw = jsonEncode(vars);
        varsText = raw.length > 140 ? '${raw.substring(0, 140)}...' : raw;
      }

      return (operation: operation, variables: varsText);
    } catch (_) {
      return (operation: request.url.path, variables: '');
    }
  }
}

class AnilistInterceptor extends Interceptor {
  @override
  Future<InterceptorResult<HttpRequest>> beforeRequest(
    HttpRequest request,
  ) async {
    final uri = Uri.tryParse(request.url);
    if (uri != null && uri.host.contains('anilist.co')) {
      await AnilistRateLimiter.instance.acquire();
      final headers = (request.headers ?? HttpHeaders.empty)
          .copyWithoutRaw('Origin')
          .copyWithoutRaw('origin')
          .copyWithoutRaw('Referer')
          .copyWithoutRaw('referer')
          .copyWithRaw(name: 'Origin', value: 'https://anilist.co')
          .copyWithRaw(name: 'Referer', value: 'https://anilist.co/');
      return Interceptor.next(request.copyWith(headers: headers));
    }
    return Interceptor.next(request);
  }

  @override
  Future<InterceptorResult<HttpResponse>> afterResponse(
    HttpResponse response,
  ) async {
    final uri = Uri.tryParse(response.request.url);
    if (uri != null && uri.host.contains('anilist.co')) {
      AnilistRateLimiter.instance.onResponse(
        statusCode: response.statusCode,
        headers: response.headerMap,
      );
    }
    return Interceptor.next();
  }

  @override
  Future<InterceptorResult<RhttpException>> onError(
    RhttpException exception,
  ) async {
    final url = exception.request.url;
    if (url.contains('anilist.co') && exception is RhttpStatusCodeException) {
      AnilistRateLimiter.instance.onResponse(
        statusCode: exception.statusCode,
        headers: exception.headerMap,
      );
    }
    return Interceptor.next();
  }
}
