/// Cloudflare challenge detection shared by the HTTP log interceptor and
/// the extension auto-fallback chain (details page / novel details /
/// [SourceMapper](source_mapper.dart)).
///
/// A fallback attempt is treated as Cloudflare-blocked when either:
///  * the extension's search/detail call throws (surfaced as an error
///    string) containing a known Cloudflare interstitial marker, or
///  * the Dart-side HTTP stack saw a Cloudflare 403/503 response while
///    that attempt was running ([CloudflareChallengeStore], recorded by
///    `LogInterceptor`, which also shows the "tap to solve" prompt).
///
/// Bare HTTP status codes (e.g. a plain "403 Forbidden" with no Cloudflare
/// markers) deliberately do NOT count: plenty of extensions legitimately
/// return 403 for other reasons, and pausing the chain to open a webview
/// for those would be wrong.
library;

/// Thrown by search helpers that swallow normal errors (returning null)
/// to signal "this attempt was Cloudflare-blocked, not merely empty".
class CloudflareChallengeException implements Exception {
  final String? url;
  final Object? cause;

  const CloudflareChallengeException({this.url, this.cause});

  @override
  String toString() =>
      'Cloudflare challenge${url != null ? ' on $url' : ''}'
      '${cause != null ? ': $cause' : ''}';
}

const List<String> _cloudflareMarkers = [
  'cloudflare',
  'cloudflare-nginx',
  'cf-challenge',
  'challenge-platform',
  'cdn-cgi/challenge',
  'just a moment',
  'attention required',
  'checking your browser',
  'verify you are human',
  'turnstile',
];

/// True when [error] (an exception or its string form) looks like a
/// Cloudflare interstitial/challenge rather than a generic failure.
bool isCloudflareChallengeError(Object? error) {
  if (error == null) return false;
  if (error is CloudflareChallengeException) return true;
  final text = error.toString().toLowerCase();
  if (text.isEmpty) return false;
  return _cloudflareMarkers.any(text.contains);
}

/// True for an HTTP response that is a Cloudflare block page: status
/// 403/503 served by Cloudflare (`server: cloudflare[-nginx]`). This is
/// the rule `LogInterceptor` has always used for its bypass prompt.
bool isCloudflareChallengeResponse(int? statusCode, String? server) {
  if (statusCode != 403 && statusCode != 503) return false;
  return (server ?? '').toLowerCase().contains('cloudflare');
}

/// Remembers the most recent Cloudflare response seen by the Dart HTTP
/// stack so fallback loops can notice that the "bypass Cloudflare"
/// prompt was triggered during their current attempt — even when the
/// extension surfaces that attempt's failure as a generic error.
class CloudflareChallengeStore {
  CloudflareChallengeStore._();

  static final CloudflareChallengeStore instance = CloudflareChallengeStore._();

  String? _url;
  DateTime? _at;

  void record(String url) {
    _url = url;
    _at = DateTime.now();
  }

  /// Whether a Cloudflare response was recorded at or after [since].
  bool hasHitSince(DateTime since) {
    final at = _at;
    return at != null && !at.isBefore(since);
  }

  String? get lastUrl => _url;

  void clear() {
    _url = null;
    _at = null;
  }
}

/// Combined check used by fallback loops: [error] itself is a Cloudflare
/// challenge, or one was recorded by the HTTP stack since [attemptStart].
bool isCloudflareBlockedAttempt(Object? error, {DateTime? attemptStart}) {
  if (isCloudflareChallengeError(error)) return true;
  if (attemptStart == null) return false;
  return CloudflareChallengeStore.instance.hasHitSince(attemptStart);
}
