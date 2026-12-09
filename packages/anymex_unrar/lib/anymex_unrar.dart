import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _ExtractCoverNative = Int32 Function(
  Pointer<Utf8> archivePath,
  Pointer<Utf8> targetCoverPath,
);
typedef _ExtractCoverDart = int Function(
  Pointer<Utf8> archivePath,
  Pointer<Utf8> targetCoverPath,
);

typedef _ExtractImagesNative = Int32 Function(
  Pointer<Utf8> archivePath,
  Pointer<Utf8> destDir,
);
typedef _ExtractImagesDart = int Function(
  Pointer<Utf8> archivePath,
  Pointer<Utf8> destDir,
);

class AnymeXUnrar {
  static const String _libName = 'anymex_unrar';

  static DynamicLibrary? _cachedLib;
  static _ExtractCoverDart? _extractCoverFn;
  static _ExtractImagesDart? _extractImagesFn;

  static DynamicLibrary _openLibrary() {
    if (_cachedLib != null) return _cachedLib!;

    final DynamicLibrary lib;
    if (Platform.isIOS || Platform.isMacOS) {
      DynamicLibrary? loaded;
      try {
        loaded = DynamicLibrary.open('$_libName.framework/$_libName');
      } catch (_) {
        loaded = null;
      }
      lib = loaded ?? DynamicLibrary.process();
    } else if (Platform.isAndroid || Platform.isLinux) {
      lib = DynamicLibrary.open('lib$_libName.so');
    } else if (Platform.isWindows) {
      lib = DynamicLibrary.open('$_libName.dll');
    } else {
      throw UnsupportedError(
          'Unsupported platform for unrar: ${Platform.operatingSystem}');
    }

    _cachedLib = lib;
    return lib;
  }

  static _ExtractCoverDart get _extractCover => _extractCoverFn ??=
      _openLibrary()
          .lookup<NativeFunction<_ExtractCoverNative>>(
              'anymex_unrar_extract_cover')
          .asFunction<_ExtractCoverDart>();

  static _ExtractImagesDart get _extractImages => _extractImagesFn ??=
      _openLibrary()
          .lookup<NativeFunction<_ExtractImagesNative>>(
              'anymex_unrar_extract_images')
          .asFunction<_ExtractImagesDart>();

  /// Extracts the naturally-first image inside a `.cbr`/`.rar` archive
  /// directly to [targetCoverPath]. Returns `true` on success.
  static bool extractCover(String archivePath, String targetCoverPath) {
    return using((arena) {
      final arcPtr = archivePath.toNativeUtf8(allocator: arena);
      final outPtr = targetCoverPath.toNativeUtf8(allocator: arena);
      final rc = _extractCover(arcPtr, outPtr);
      return rc == 0;
    });
  }

  /// Extracts all non-hidden image pages inside a `.cbr`/`.rar` archive
  /// into [destDir] as naturally sorted `page_0000.<ext>` files.
  /// Returns the number of extracted images (`>= 0`) or throws on failure.
  static int extractImages(String archivePath, String destDir) {
    return using((arena) {
      final arcPtr = archivePath.toNativeUtf8(allocator: arena);
      final dirPtr = destDir.toNativeUtf8(allocator: arena);
      final rc = _extractImages(arcPtr, dirPtr);
      if (rc < 0) {
        throw FileSystemException(
          'UnRAR extraction failed (code $rc)',
          archivePath,
        );
      }
      return rc;
    });
  }
}
