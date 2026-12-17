import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anymex/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const Duration _uploadTimeout = Duration(seconds: 150);

enum ImageEmbedFlavor { anilist, comment }

String imageEmbedFor(String url, ImageEmbedFlavor flavor, {String? mimeType}) {
  final clean = url.trim();
  if (flavor == ImageEmbedFlavor.comment) {
    final alt = mimeType == 'image/gif' ? 'gif' : 'image';
    return '![$alt]($clean)';
  }
  return 'img($clean)';
}

class PickedImage {
  final Uint8List bytes;
  final String fileName;
  final String mimeType;

  const PickedImage({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });
}

enum PickErrorCode { unreadable, unsupportedType, tooLarge }

class ImageAttachmentException implements Exception {
  final PickErrorCode code;

  const ImageAttachmentException(this.code);
}

class PickedImageReader {
  static const int maxImageBytes = 20 * 1024 * 1024;
  static const int maxGifBytes = 50 * 1024 * 1024;

  static Future<PickedImage?> pick() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      return _prepare(bytes, file.name);
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null || bytes.isEmpty) {
      throw const ImageAttachmentException(PickErrorCode.unreadable);
    }
    return _prepare(bytes, file.name);
  }

  static PickedImage _prepare(Uint8List bytes, String rawName) {
    if (bytes.isEmpty) {
      throw const ImageAttachmentException(PickErrorCode.unreadable);
    }

    final mime = sniffMime(bytes);
    if (mime == null) {
      throw const ImageAttachmentException(PickErrorCode.unsupportedType);
    }

    final limit = mime == 'image/gif' ? maxGifBytes : maxImageBytes;
    if (bytes.length > limit) {
      throw const ImageAttachmentException(PickErrorCode.tooLarge);
    }

    final ext = extensionFor(mime);
    String name = rawName.trim();
    if (name.isEmpty) name = 'image$ext';
    final dot = name.lastIndexOf('.');
    if (dot >= 0) name = name.substring(0, dot);
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (name.isEmpty) name = 'image';
    if (!name.toLowerCase().endsWith(ext)) name = '$name$ext';

    return PickedImage(bytes: bytes, fileName: name, mimeType: mime);
  }

  static String? sniffMime(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (b.length >= 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47 &&
        b[4] == 0x0D &&
        b[5] == 0x0A &&
        b[6] == 0x1A &&
        b[7] == 0x0A) {
      return 'image/png';
    }
    if (b.length >= 6 &&
        (String.fromCharCodes(b.sublist(0, 6)) == 'GIF87a' ||
            String.fromCharCodes(b.sublist(0, 6)) == 'GIF89a')) {
      return 'image/gif';
    }
    if (b.length >= 12 &&
        String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    if (b.length >= 2 && b[0] == 0x42 && b[1] == 0x4D) {
      return 'image/bmp';
    }
    if (b.length >= 12 &&
        String.fromCharCodes(b.sublist(4, 8)) == 'ftyp' &&
        String.fromCharCodes(b.sublist(8, 12)).startsWith('avif')) {
      return 'image/avif';
    }
    return null;
  }

  static String extensionFor(String mime) => switch (mime) {
        'image/jpeg' => '.jpg',
        'image/png' => '.png',
        'image/gif' => '.gif',
        'image/webp' => '.webp',
        'image/bmp' => '.bmp',
        'image/avif' => '.avif',
        _ => '.img',
      };
}

abstract class ImageHost {
  const ImageHost();

  Future<String> upload(Uint8List bytes, String fileName, String mimeType);

  bool get showsOnAniList => true;
}

class UploadOutcome {
  final String url;
  final bool showsOnAniList;
  final String mimeType;

  const UploadOutcome({
    required this.url,
    required this.showsOnAniList,
    required this.mimeType,
  });
}

enum UploadErrorCode { rateLimited, refused, noUrl, unreachable }

class UploadFailure implements Exception {
  final UploadErrorCode code;

  const UploadFailure(this.code);
}

class CatboxHost extends ImageHost {
  static const String uploadUrl = 'https://catbox.moe/user/api.php';

  final http.Client client;

  const CatboxHost({required this.client});

  @override
  Future<String> upload(Uint8List bytes, String fileName, String mimeType) async {
    final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
      ..headers['User-Agent'] = 'AnymeX (Android; comment attachments)'
      ..fields['reqtype'] = 'fileupload'
      ..files.add(http.MultipartFile.fromBytes(
        'fileToUpload',
        bytes,
        filename: fileName,
        contentType: _mediaType(mimeType),
      ));

    final response = await client.send(request).timeout(_uploadTimeout);
    final body = utf8.decode(await response.stream.toBytes(), allowMalformed: true).trim();
    if (response.statusCode == 429) {
      throw const UploadFailure(UploadErrorCode.rateLimited);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const UploadFailure(UploadErrorCode.refused);
    }
    if (body.startsWith('https://files.catbox.moe/') && !body.contains(RegExp(r'\s'))) {
      return body;
    }
    throw const UploadFailure(UploadErrorCode.noUrl);
  }
}

class ImgbbHost extends ImageHost {
  static const String siteUrl = 'https://imgbb.com';
  static const String uploadUrl = 'https://imgbb.com/json';

  final http.Client client;

  const ImgbbHost({required this.client});

  @override
  Future<String> upload(Uint8List bytes, String fileName, String mimeType) async {
    String? token;
    try {
      final page = await client.get(
        Uri.parse(siteUrl),
        headers: const {'User-Agent': 'Mozilla/5.0'},
      );
      if (page.statusCode == 200) {
        token = RegExp(r'auth_token\s*=\s*"([^"]+)"')
            .firstMatch(page.body)
            ?.group(1);
      }
    } catch (_) {}

    final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
      ..headers['User-Agent'] = 'Mozilla/5.0'
      ..headers['Accept'] = 'application/json'
      ..headers['Origin'] = siteUrl
      ..headers['Referer'] = '$siteUrl/'
      ..headers['X-Requested-With'] = 'XMLHttpRequest'
      ..fields['type'] = 'file'
      ..fields['action'] = 'upload'
      ..fields['name'] = fileName
      ..fields['timestamp'] = DateTime.now().millisecondsSinceEpoch.toString()
      ..files.add(http.MultipartFile.fromBytes(
        'source',
        bytes,
        filename: fileName,
        contentType: _mediaType(mimeType),
      ));
    if (token != null && token.isNotEmpty) {
      request.fields['auth_token'] = token;
    }

    final response = await client.send(request).timeout(_uploadTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const UploadFailure(UploadErrorCode.refused);
    }
    final body = utf8.decode(await response.stream.toBytes(), allowMalformed: true);
    final decoded = jsonDecode(body);
    if (decoded is Map && decoded['success'] is Map) {
      final image = decoded['image'];
      if (image is Map) {
        final url = image['url']?.toString() ?? image['display_url']?.toString();
        if (url != null && url.isNotEmpty) return url;
      }
    }
    throw const UploadFailure(UploadErrorCode.noUrl);
  }
}

class ImgdbHost extends ImageHost {
  static const String uploadUrl = 'https://imgdb.io/api/v1/upload';

  final http.Client client;

  const ImgdbHost({required this.client});

  @override
  Future<String> upload(Uint8List bytes, String fileName, String mimeType) async {
    final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
      ..fields['ttl'] = '0'
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
        contentType: _mediaType(mimeType),
      ));

    final response = await client.send(request).timeout(_uploadTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const UploadFailure(UploadErrorCode.refused);
    }
    final body = utf8.decode(await response.stream.toBytes(), allowMalformed: true);
    final decoded = jsonDecode(body);
    if (decoded is Map && decoded['url'] is String && decoded['url'].isNotEmpty) {
      return decoded['url'];
    }
    throw const UploadFailure(UploadErrorCode.noUrl);
  }
}

class ImageUploader {
  final List<ImageHost> hosts;
  final Duration cooldown;
  final DateTime Function() now;
  final List<DateTime> _benchedUntil;

  ImageUploader({
    List<ImageHost>? configuredHosts,
    this.cooldown = const Duration(minutes: 10),
    DateTime Function()? now,
  })  : hosts = configuredHosts ?? defaultHosts(),
        now = now ?? DateTime.now,
        _benchedUntil = List.generate(
          (configuredHosts ?? defaultHosts()).length,
          (_) => DateTime.fromMillisecondsSinceEpoch(0),
        );

  static List<ImageHost> defaultHosts() => [
        CatboxHost(client: http.Client()),
        ImgbbHost(client: http.Client()),
        ImgdbHost(client: http.Client()),
      ];

  static final ImageUploader shared = ImageUploader();

  Future<UploadOutcome> upload(Uint8List bytes, String fileName, String mimeType) async {
    final current = now();
    var order = <int>[];
    for (var i = 0; i < hosts.length; i++) {
      if (!_benchedUntil[i].isAfter(current)) order.add(i);
    }
    if (order.isEmpty) order = List.generate(hosts.length, (i) => i);

    UploadFailure last = const UploadFailure(UploadErrorCode.unreachable);
    for (final index in order) {
      try {
        final url = await hosts[index].upload(bytes, fileName, mimeType);
        _benchedUntil[index] = DateTime.fromMillisecondsSinceEpoch(0);
        return UploadOutcome(
          url: url,
          showsOnAniList: hosts[index].showsOnAniList,
          mimeType: mimeType,
        );
      } on UploadFailure catch (e) {
        last = e;
        _benchedUntil[index] = current.add(cooldown);
      } catch (_) {
        last = const UploadFailure(UploadErrorCode.unreachable);
        _benchedUntil[index] = current.add(cooldown);
      }
    }
    throw last;
  }
}

class ImageAttachmentHelper {
  static Future<UploadOutcome?> pickAndUpload({void Function()? onPicked}) async {
    final image = await PickedImageReader.pick();
    if (image == null) return null;
    onPicked?.call();
    final outcome = await ImageUploader.shared.upload(
      image.bytes,
      image.fileName,
      image.mimeType,
    );
    return outcome;
  }

  static void insertInto(
    TextEditingController controller,
    String url,
    ImageEmbedFlavor flavor, {
    String? mimeType,
  }) {
    final embed = imageEmbedFor(url, flavor, mimeType: mimeType);
    final text = controller.text;
    final selection = controller.selection;
    final hasValidSelection =
        selection.start >= 0 && selection.end >= selection.start;
    final startIdx = hasValidSelection ? selection.start : text.length;
    final endIdx = hasValidSelection ? selection.end : text.length;

    final prefix = startIdx > 0 &&
            !text.substring(0, startIdx).endsWith(' ') &&
            !text.substring(0, startIdx).endsWith('\n')
        ? '\n'
        : '';
    final suffix = endIdx < text.length &&
            !text.substring(endIdx).startsWith(' ') &&
            !text.substring(endIdx).startsWith('\n')
        ? '\n'
        : '\n';

    final inserted = '$prefix$embed$suffix';
    controller.text = text.replaceRange(startIdx, endIdx, inserted);
    controller.selection = TextSelection.collapsed(offset: startIdx + inserted.length);
  }

  static String message(Object error, AppLocalizations l10n) {
    if (error is ImageAttachmentException) {
      return switch (error.code) {
        PickErrorCode.unreadable => l10n.imageAttachmentUnreadable,
        PickErrorCode.unsupportedType => l10n.imageAttachmentUnsupportedType,
        PickErrorCode.tooLarge => l10n.imageAttachmentTooLarge,
      };
    }
    if (error is UploadFailure) {
      return switch (error.code) {
        UploadErrorCode.rateLimited => l10n.imageHostRateLimited,
        UploadErrorCode.refused => l10n.imageHostRefused,
        UploadErrorCode.noUrl => l10n.imageHostNoUrl,
        UploadErrorCode.unreachable => l10n.imageHostUnreachable,
      };
    }
    return l10n.imageAttachmentFailed;
  }
}

http.MediaType _mediaType(String mime) {
  final parts = mime.split('/');
  if (parts.length == 2) return http.MediaType(parts[0], parts[1]);
  return http.MediaType('application', 'octet-stream');
}
