class CloudFileMetadata {
  final String name;
  final int sizeBytes;
  final DateTime? modifiedTime;
  final String? etag;

  const CloudFileMetadata({
    required this.name,
    required this.sizeBytes,
    this.modifiedTime,
    this.etag,
  });

  /// Opaque version token for the remote file. Prefers the ETag, otherwise
  /// falls back to modified time + size. `null` when nothing usable is known.
  String? get version {
    final tag = etag;
    if (tag != null && tag.isNotEmpty) return 'etag:$tag';
    final modified = modifiedTime;
    if (modified != null) {
      return 'mod:${modified.millisecondsSinceEpoch}:$sizeBytes';
    }
    return null;
  }

  @override
  String toString() =>
      'CloudFileMetadata(name: $name, size: $sizeBytes, modified: $modifiedTime)';
}

abstract class CloudSyncProvider {
  String get id;
  String get displayName;

  Future<bool> testConnection();
  Future<void> uploadData(Map<String, dynamic> data);
  Future<Map<String, dynamic>?> downloadData();
  Future<CloudFileMetadata?> getMetadata();
  Future<bool> deleteFile();
}
