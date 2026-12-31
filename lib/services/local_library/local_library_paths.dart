import 'dart:io';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class LocalLibraryPaths {
  static const String localPrefix = 'local::';

  static bool isLocalMediaId(String? id) =>
      id != null && id.startsWith(localPrefix);

  static String buildMediaId(ItemType type, String title) =>
      '$localPrefix${type.name}::$title';

  static String typeSubfolderName(ItemType type) => switch (type) {
        ItemType.anime => 'anime',
        ItemType.manga => 'manga',
        ItemType.novel => 'novel',
      };

  static Future<bool> hasStoragePermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt >= 30) {
        return await Permission.manageExternalStorage.isGranted ||
            await Permission.storage.isGranted;
      }
      return await Permission.storage.isGranted;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt >= 30) {
        final manageStatus = await Permission.manageExternalStorage.request();
        if (manageStatus.isGranted) return true;
      }
      final storageStatus = await Permission.storage.request();
      return storageStatus.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Resolves `<Downloads>/AnymeX/local` on Android and `<Documents>/AnymeX/local`
  /// on iOS, Windows, macOS, and Linux.
  static Future<String> resolveDefaultRootPath() async {
    if (Platform.isAndroid) {
      final publicDownloads = Directory('/storage/emulated/0/Download');
      if (await publicDownloads.exists()) {
        return p.join(publicDownloads.path, 'AnymeX', 'local');
      }
      final dlDir = await getDownloadsDirectory();
      if (dlDir != null) {
        return p.join(dlDir.path, 'AnymeX', 'local');
      }
    }
    final docsDir = await getAppDocumentsDirectory();
    return p.join(docsDir.path, 'AnymeX', 'local');
  }

  static Future<String> resolveTypeSubfolder(ItemType type) async {
    final root = await resolveDefaultRootPath();
    return p.join(root, typeSubfolderName(type));
  }

  static LocalLibraryKeys _hideFromGalleryKey(ItemType type) => switch (type) {
        ItemType.anime => LocalLibraryKeys.hideAnimeFromGallery,
        ItemType.manga => LocalLibraryKeys.hideMangaFromGallery,
        ItemType.novel => LocalLibraryKeys.hideNovelFromGallery,
      };

  static bool isDefaultHiddenFromGallery(ItemType type) =>
      _hideFromGalleryKey(type).get<bool>(true);

  static void setDefaultHiddenFromGallery(ItemType type, bool hide) {
    _hideFromGalleryKey(type).set(hide);
  }

  static Future<bool> hasNoMediaFile(String folderPath) async {
    if (!Platform.isAndroid) return false;
    try {
      return await File(p.join(folderPath, '.nomedia')).exists();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setFolderNoMedia(String folderPath, bool hide,
      {bool createDirIfMissing = false}) async {
    if (!Platform.isAndroid) return false;
    try {
      final dir = Directory(folderPath);
      final file = File(p.join(folderPath, '.nomedia'));
      if (hide) {
        if (!await dir.exists()) {
          if (!createDirIfMissing) return false;
          await dir.create(recursive: true);
        }
        if (!await file.exists()) {
          await file.create();
        }
        return true;
      }
      if (await file.exists()) {
        await file.delete();
      }
      return false;
    } catch (_) {
      return await hasNoMediaFile(folderPath);
    }
  }

  static Future<void> ensureDefaultFolders() async {
    try {
      for (final type in ItemType.values) {
        final dir = Directory(await resolveTypeSubfolder(type));
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        if (Platform.isAndroid && isDefaultHiddenFromGallery(type)) {
          await setFolderNoMedia(dir.path, true);
        }
      }
    } catch (_) {
      // Ignore permission errors before user grants storage access.
    }
  }

  static LocalLibraryKeys _keyForType(ItemType type) => switch (type) {
        ItemType.anime => LocalLibraryKeys.customAnimeFolders,
        ItemType.manga => LocalLibraryKeys.customMangaFolders,
        ItemType.novel => LocalLibraryKeys.customNovelFolders,
      };

  static List<String> getCustomFolders(ItemType type) {
    final saved = _keyForType(type).get<List<dynamic>>(<dynamic>[]);
    return saved
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static void setCustomFolders(ItemType type, List<String> folders) {
    final deduped = <String>[];
    for (final folder in folders) {
      final cleaned = p.normalize(folder.trim());
      if (cleaned.isNotEmpty && !deduped.contains(cleaned)) {
        deduped.add(cleaned);
      }
    }
    _keyForType(type).set(deduped);
  }

  static bool isAllFoldersMode() =>
      LocalLibraryKeys.folderScanMode.get<String>('selected') == 'all';

  static void setAllFoldersMode(bool allFolders) {
    LocalLibraryKeys.folderScanMode.set(allFolders ? 'all' : 'selected');
  }

  static Future<List<String>> resolveDeviceMediaRoots(ItemType type) async {
    final candidates = <String>[];
    if (Platform.isAndroid) {
      const base = '/storage/emulated/0';
      final names = switch (type) {
        ItemType.anime => const [
            'Movies',
            'Download',
            'Downloads',
            'Videos',
            'DCIM',
            'AnymeX',
          ],
        ItemType.manga => const [
            'Download',
            'Downloads',
            'Documents',
            'Books',
            'Pictures',
            'AnymeX',
          ],
        ItemType.novel => const [
            'Download',
            'Downloads',
            'Documents',
            'Books',
            'AnymeX',
          ],
      };
      for (final name in names) {
        candidates.add(p.join(base, name));
      }
      try {
        final extDirs = await getExternalStorageDirectories();
        if (extDirs != null) {
          for (final d in extDirs) {
            candidates.add(d.path);
          }
        }
      } catch (_) {}
    } else {
      try {
        final dl = await getDownloadsDirectory();
        if (dl != null) candidates.add(dl.path);
      } catch (_) {}
      try {
        final docs = await getAppDocumentsDirectory();
        candidates.add(docs.path);
      } catch (_) {}
      final home =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        candidates.add(p.join(home, 'Videos'));
        candidates.add(p.join(home, 'Movies'));
        candidates.add(p.join(home, 'Downloads'));
      }
    }

    final resolved = <String>[];
    final seenCanonical = <String>{};
    for (final path in candidates) {
      try {
        final dir = Directory(path);
        if (!await dir.exists()) continue;
        final normalized = p.normalize(path);
        String canonical = normalized;
        try {
          canonical = dir.resolveSymbolicLinksSync();
        } catch (_) {}
        if (seenCanonical.add(canonical)) {
          resolved.add(normalized);
        }
      } catch (_) {}
    }
    return resolved;
  }

  static Future<List<String>> getAllScanFolders(
    ItemType type, {
    bool allFolders = false,
  }) async {
    final defaultFolder = p.normalize(await resolveTypeSubfolder(type));
    final folders = <String>[defaultFolder];
    final seenCanonical = <String>{defaultFolder};

    void addCandidate(String rawPath) {
      final normalized = p.normalize(rawPath);
      String canonical = normalized;
      try {
        final dir = Directory(normalized);
        if (dir.existsSync()) {
          canonical = dir.resolveSymbolicLinksSync();
        }
      } catch (_) {}
      if (seenCanonical.add(canonical) && !folders.contains(normalized)) {
        folders.add(normalized);
      }
    }

    for (final custom in getCustomFolders(type)) {
      addCandidate(custom);
    }
    if (allFolders) {
      for (final root in await resolveDeviceMediaRoots(type)) {
        addCandidate(root);
      }
    }
    return folders;
  }

  /// Natural filename comparison so numbered pages/chapters/episodes sort in
  /// numeric order (`2.jpg` before `10.jpg`).
  static int compareLocalNames(String left, String right) {
    final leftLower = left.toLowerCase();
    final rightLower = right.toLowerCase();
    var li = 0;
    var ri = 0;

    while (li < leftLower.length && ri < rightLower.length) {
      final lc = leftLower.codeUnitAt(li);
      final rc = rightLower.codeUnitAt(ri);
      final lDigit = lc >= 0x30 && lc <= 0x39;
      final rDigit = rc >= 0x30 && rc <= 0x39;

      if (lDigit && rDigit) {
        var lEnd = li;
        while (lEnd < leftLower.length &&
            leftLower.codeUnitAt(lEnd) >= 0x30 &&
            leftLower.codeUnitAt(lEnd) <= 0x39) {
          lEnd++;
        }
        var rEnd = ri;
        while (rEnd < rightLower.length &&
            rightLower.codeUnitAt(rEnd) >= 0x30 &&
            rightLower.codeUnitAt(rEnd) <= 0x39) {
          rEnd++;
        }

        var lSig = li;
        while (lSig < lEnd - 1 && leftLower.codeUnitAt(lSig) == 0x30) {
          lSig++;
        }
        var rSig = ri;
        while (rSig < rEnd - 1 && rightLower.codeUnitAt(rSig) == 0x30) {
          rSig++;
        }

        final lLen = lEnd - lSig;
        final rLen = rEnd - rSig;
        if (lLen != rLen) return lLen.compareTo(rLen);

        final cmp = leftLower
            .substring(lSig, lEnd)
            .compareTo(rightLower.substring(rSig, rEnd));
        if (cmp != 0) return cmp;

        final rawLenCmp = (lEnd - li).compareTo(rEnd - ri);
        if (rawLenCmp != 0) return rawLenCmp;

        li = lEnd;
        ri = rEnd;
        continue;
      }

      if (lc != rc) return lc.compareTo(rc);
      li++;
      ri++;
    }

    if (leftLower.length != rightLower.length) {
      return leftLower.length.compareTo(rightLower.length);
    }
    return left.compareTo(right);
  }
}
