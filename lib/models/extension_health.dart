/// Persisted health state for one extension.
///
/// A record is created when an extension fails a test (or is marked broken
/// manually) and is dropped again when it passes a re-test, plays/loads content
/// successfully, gets updated to a new version or expires.
class ExtensionHealthRecord {
  final String extensionKey;
  final String name;
  final String version;
  final DateTime failedAt;
  final bool manual;
  final String? reason;

  const ExtensionHealthRecord({
    required this.extensionKey,
    required this.name,
    required this.version,
    required this.failedAt,
    this.manual = false,
    this.reason,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'version': version,
        'failedAt': failedAt.toIso8601String(),
        'manual': manual,
        if (reason != null) 'reason': reason,
      };

  static ExtensionHealthRecord? fromJson(String key, dynamic raw) {
    if (raw is! Map) return null;
    final failedAt = DateTime.tryParse(raw['failedAt']?.toString() ?? '');
    if (failedAt == null) return null;
    return ExtensionHealthRecord(
      extensionKey: key,
      name: raw['name']?.toString() ?? '',
      version: raw['version']?.toString() ?? '',
      failedAt: failedAt,
      manual: raw['manual'] == true,
      reason: raw['reason']?.toString(),
    );
  }

  ExtensionHealthRecord copyWith({
    String? version,
    DateTime? failedAt,
    bool? manual,
    String? reason,
  }) {
    return ExtensionHealthRecord(
      extensionKey: extensionKey,
      name: name,
      version: version ?? this.version,
      failedAt: failedAt ?? this.failedAt,
      manual: manual ?? this.manual,
      reason: reason ?? this.reason,
    );
  }

  /// A warning older than [expiryDays] is no longer shown. Zero or a negative
  /// value means "never expire".
  bool isExpired({required DateTime now, required int expiryDays}) {
    if (expiryDays <= 0) return false;
    return now.difference(failedAt).inDays >= expiryDays;
  }

  /// An extension update makes old failures obsolete.
  bool isStaleForVersion(String? currentVersion) {
    final current = currentVersion?.trim() ?? '';
    if (current.isEmpty || version.isEmpty) return false;
    return current != version;
  }
}
