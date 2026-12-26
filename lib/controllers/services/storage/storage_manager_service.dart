import 'dart:io';

import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/downloads/services/download_paths.dart';
import 'package:path_provider/path_provider.dart';
import 'package:anymex/main.dart';
import 'package:flutter/painting.dart';
import 'package:anymex/utils/app_directories.dart';

class StorageBreakdownItem {
  final String id;
  final String label;
  final String? subtitle;
  final int bytes;
  final Directory? directory;
  final bool isImageCache;
  final bool isTorrentCache;
  final bool isDownloads;
  final bool isRootFiles;

  const StorageBreakdownItem({
    required this.id,
    required this.label,
    this.subtitle,
    required this.bytes,
    this.directory,
    this.isImageCache = false,
    this.isTorrentCache = false,
    this.isDownloads = false,
    this.isRootFiles = false,
  });
}

class StorageManagerService {
  static const double defaultThresholdGb = 5.0;
  static const double minThresholdGb = 0.5;
  static const double maxThresholdGb = 20.0;
  static const int _bytesPerGb = 1024 * 1024 * 1024;

  double getThresholdGb() {
    final stored = General.imageCacheThresholdGb.get<num>(defaultThresholdGb);
    return stored.toDouble();
  }

  void setThresholdGb(double value) {
    final clamped = value.clamp(minThresholdGb, maxThresholdGb).toDouble();
    General.imageCacheThresholdGb.set(clamped);
  }

  Future<int> getImageCacheSizeBytes() async {
    final dirs = await _getAllKnownCacheDirectories();
    int total = 0;
    for (final dir in dirs) {
      if (await dir.exists()) {
        total += await _computeDirectorySize(dir);
      }
    }
    return total;
  }

  Future<int> getImageCacheSize() async {
    final dirs = [
      await AnymeXCacheManager.getCacheDirectory(),
      await AnymeXCacheManager.getResizedCacheDirectory(),
      await AnymeXCacheManager.getLegacyCacheDirectory(),
      await AnymeXCacheManager.getLegacyResizedCacheDirectory(),
    ];
    int total = 0;
    for (final dir in dirs) {
      total += await _computeDirectorySize(dir);
    }
    return total;
  }

  Future<int> getTorrentCacheSize() async {
    int size = 0;
    final docsDir = await getAppDocumentsDirectory();
    final torrentDir = Directory('${docsDir.path}/torrent_cache');
    size += await _computeDirectorySize(torrentDir);
    final supportDir = await getApplicationSupportDirectory();
    final torrDir = Directory('${supportDir.path}/AnymeXExtensionBridge/bridge/torrserver');
    if (await torrDir.exists()) {
      try {
        final entities = torrDir.listSync();
        for (final e in entities) {
          if (e is File && !e.path.endsWith('.exe') && !e.path.contains('torrserver')) {
            size += await e.length();
          }
        }
      } catch (_) {}
    }
    return size;
  }

  Future<int> getSnapshotsCacheSize() async {
    final supportDir = await getApplicationSupportDirectory();
    final snapshotsDir = Directory('${supportDir.path}/snapshots');
    return await _computeDirectorySize(snapshotsDir);
  }

  Future<int> getDownloadsSize() async {
    final downloadsDir = await DownloadPaths.getRootDir();
    return await _computeDirectorySize(downloadsDir);
  }

  Future<void> clearDownloadsOnly() async {
    final downloadsDir = await DownloadPaths.getRootDir();
    await _clearDirectoryContents(downloadsDir);
  }

  Future<int> getOtherTempCacheSize() async {
    final items = await getOtherTempBreakdown();
    int total = 0;
    for (final item in items) {
      total += item.bytes;
    }
    return total;
  }

  Future<List<StorageBreakdownItem>> getOtherTempBreakdown() async {
    final tempDir = await getTemporaryDirectory();
    if (!await tempDir.exists()) return const [];

    final downloadsDir = await DownloadPaths.getRootDir();
    final imageDirPaths = {
      (await AnymeXCacheManager.getCacheDirectory()).path,
      (await AnymeXCacheManager.getResizedCacheDirectory()).path,
      (await AnymeXCacheManager.getLegacyCacheDirectory()).path,
      (await AnymeXCacheManager.getLegacyResizedCacheDirectory()).path,
      downloadsDir.path,
    };

    final items = <StorageBreakdownItem>[];
    int rootFilesBytes = 0;

    try {
      final entities = tempDir.listSync(recursive: false, followLinks: false);
      for (final entity in entities) {
        if (imageDirPaths.contains(entity.path)) continue;
        final name = entity.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .lastOrNull ??
            entity.path.split(Platform.pathSeparator).last;

        if (Platform.isWindows && !name.toLowerCase().contains('anymex')) {
          continue;
        }

        if (entity is Directory) {
          final size = await _computeDirectorySize(entity);
          if (size > 0) {
            items.add(
              StorageBreakdownItem(
                id: 'temp_dir_${entity.path}',
                label: _formatFolderLabel(name),
                subtitle: 'Temporary cache folder (${formatBytes(size)})',
                bytes: size,
                directory: entity,
              ),
            );
          }
        } else if (entity is File) {
          try {
            rootFilesBytes += await entity.length();
          } catch (_) {}
        }
      }
    } catch (_) {}

    if (rootFilesBytes > 0) {
      items.add(
        StorageBreakdownItem(
          id: 'temp_root_files',
          label: 'Temp Files',
          subtitle: 'Temporary cache files (${formatBytes(rootFilesBytes)})',
          bytes: rootFilesBytes,
          directory: tempDir,
          isRootFiles: true,
        ),
      );
    }

    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  String _formatFolderLabel(String rawName) {
    final cleaned = rawName.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (cleaned.isEmpty) return rawName;
    return cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  Future<void> clearBreakdownItem(StorageBreakdownItem item) async {
    if (item.isImageCache) {
      await clearImageCacheOnly();
      return;
    }
    if (item.isTorrentCache) {
      await clearTorrentCacheOnly();
      return;
    }
    if (item.isDownloads) {
      await clearDownloadsOnly();
      return;
    }
    if (item.isRootFiles && item.directory != null) {
      final imageDirPaths = {
        (await AnymeXCacheManager.getCacheDirectory()).path,
        (await AnymeXCacheManager.getResizedCacheDirectory()).path,
        (await AnymeXCacheManager.getLegacyCacheDirectory()).path,
        (await AnymeXCacheManager.getLegacyResizedCacheDirectory()).path,
      };
      try {
        final entities =
            item.directory!.listSync(recursive: false, followLinks: false);
        for (final entity in entities) {
          if (entity is File && !imageDirPaths.contains(entity.path)) {
            if (Platform.isWindows) {
              final name = entity.path.split(Platform.pathSeparator).last;
              if (!name.toLowerCase().contains('anymex')) continue;
            }
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      } catch (_) {}
      return;
    }
    if (item.directory != null) {
      await _clearDirectoryContents(item.directory!);
    }
  }

  Future<void> clearImageCacheOnly() async {
    await AnymeXCacheManager.instance.emptyCache();
    final dirs = [
      await AnymeXCacheManager.getCacheDirectory(),
      await AnymeXCacheManager.getResizedCacheDirectory(),
      await AnymeXCacheManager.getLegacyCacheDirectory(),
      await AnymeXCacheManager.getLegacyResizedCacheDirectory(),
    ];
    for (final dir in dirs) {
      await _clearDirectoryContents(dir);
    }
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  Future<void> clearTorrentCacheOnly() async {
    final docsDir = await getAppDocumentsDirectory();
    final torrentDir = Directory('${docsDir.path}/torrent_cache');
    await _clearDirectoryContents(torrentDir);
    final supportDir = await getApplicationSupportDirectory();
    final torrDir = Directory('${supportDir.path}/AnymeXExtensionBridge/bridge/torrserver');
    if (await torrDir.exists()) {
      try {
        final entities = torrDir.listSync();
        for (final e in entities) {
          if (e is File && !e.path.endsWith('.exe') && !e.path.contains('torrserver')) {
            try {
              await e.delete();
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
  }

  Future<void> clearSnapshotsOnly() async {
    final supportDir = await getApplicationSupportDirectory();
    final snapshotsDir = Directory('${supportDir.path}/snapshots');
    await _clearDirectoryContents(snapshotsDir);
  }

  Future<void> clearOtherTempOnly() async {
    final tempDir = await getTemporaryDirectory();
    final imageDirs = [
      (await AnymeXCacheManager.getCacheDirectory()).path,
      (await AnymeXCacheManager.getResizedCacheDirectory()).path,
      (await AnymeXCacheManager.getLegacyCacheDirectory()).path,
      (await AnymeXCacheManager.getLegacyResizedCacheDirectory()).path,
    ];
    if (await tempDir.exists()) {
      try {
        final entities = tempDir.listSync(recursive: false, followLinks: false);
        for (final entity in entities) {
          if (imageDirs.contains(entity.path)) continue;
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      } catch (_) {}
    }
  }

  Future<void> clearImageCache() async {
    await AnymeXCacheManager.instance.emptyCache();

    final downloadsDir = await DownloadPaths.getRootDir();
    final dirs = await _getAllKnownCacheDirectories();
    for (final dir in dirs) {
      await _clearDirectoryContents(dir, excludePath: downloadsDir.path);
    }

    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  Future<bool> enforceImageCacheLimit() async {
    final thresholdBytes = (getThresholdGb() * _bytesPerGb).round();
    final cacheBytes = await getImageCacheSizeBytes();
    if (cacheBytes < thresholdBytes) return false;
    await clearImageCache();
    return true;
  }

  Future<void> factoryResetIsar() async {
    await isar.writeTxn(() async {
      await isar.clear();
    });
  }

  String formatBytes(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    if (bytes <= 0) return '0 B';
    double size = bytes.toDouble();
    int unitIndex = 0;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }
    final value =
        size >= 10 ? size.toStringAsFixed(1) : size.toStringAsFixed(2);
    return '$value ${units[unitIndex]}';
  }

  Future<int> _computeDirectorySize(Directory directory) async {
    int total = 0;
    try {
      if (await directory.exists()) {
        await for (final entity
            in directory.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            try {
              total += await entity.length();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return total;
  }

  Future<List<Directory>> _getAllKnownCacheDirectories() async {
    final docsDir = await getAppDocumentsDirectory();
    final torrentDir = Directory('${docsDir.path}/torrent_cache');
    final dirs = <Directory>[
      await AnymeXCacheManager.getCacheDirectory(),
      await AnymeXCacheManager.getResizedCacheDirectory(),
      await AnymeXCacheManager.getLegacyCacheDirectory(),
      await AnymeXCacheManager.getLegacyResizedCacheDirectory(),
      if (await torrentDir.exists()) torrentDir,
    ];
    if (!Platform.isWindows) {
      dirs.add(await getTemporaryDirectory());
    }
    return dirs;
  }

  Future<void> _clearDirectoryContents(
    Directory directory, {
    String? excludePath,
  }) async {
    if (!await directory.exists()) return;
    if (excludePath != null && directory.path == excludePath) return;
    try {
      final entities = directory.listSync(recursive: false, followLinks: false);
      for (final entity in entities) {
        if (excludePath != null && entity.path == excludePath) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }
}
