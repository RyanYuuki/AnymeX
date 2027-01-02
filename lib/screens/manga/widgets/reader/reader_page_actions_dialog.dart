import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/reader_control_theme_registry.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

Future<void> showReaderPageActionsDialog(
  BuildContext context,
  ReaderController controller,
) {
  final pageIndex = (controller.currentPageIndex.value - 1)
      .clamp(0, controller.pageList.length - 1);
  final page = controller.pageList.isNotEmpty
      ? controller.pageList[pageIndex]
      : null;

  if (page == null) return Future.value();

  final headers = getPageImageHeaders(page.headers);
  final settings = Get.find<Settings>();
  final theme = ReaderControlThemeRegistry.resolve(
      settings.readerControlThemeRx.value);

  final preview = _PagePreview(
    pageUrl: page.url,
    headers: headers,
    pageNumber: pageIndex + 1,
    totalPages: controller.pageList.length,
  );

  return theme.showPageActionsSheet(
    context: context,
    controller: controller,
    preview: preview,
    pageUrl: page.url,
    headers: headers,
    pageNumber: pageIndex + 1,
    totalPages: controller.pageList.length,
    onSave: () => _savePage(context, page.url, headers),
    onShare: () => _sharePage(context, page.url, headers),
    onCopy: () => _copyPage(context, page.url),
  );
}

Future<Uint8List?> _fetchImageBytes(
  String pageUrl,
  Map<String, String>? headers,
) async {
  try {
    final client = HttpClient();
    final request = await client.getUrl(Uri.parse(pageUrl));
    headers?.forEach((k, v) => request.headers.add(k, v));
    final response = await request.close();
    final bytes = await response.expand((c) => c).toList();
    return Uint8List.fromList(bytes);
  } catch (_) {
    return null;
  }
}

Future<void> _savePage(
  BuildContext context,
  String pageUrl,
  Map<String, String>? headers,
) async {
  Navigator.pop(context);
  try {
    final bytes = await _fetchImageBytes(pageUrl, headers);
    if (bytes == null) throw Exception('Failed to fetch image');

    final fileName = 'anymex_${DateTime.now().millisecondsSinceEpoch}.jpg';

    if (Platform.isAndroid) {
      try {
        const platform = MethodChannel('com.ryan.anymex/utils');
        await platform.invokeMethod('saveImageToGallery', {
          'bytes': bytes,
          'name': fileName,
        });
        snackBar(Get.context!.l10n.pageSavedToPicturesAnymex, duration: 2500);
      } catch (_) {
        Future<bool> check(Permission p) async {
          var status = await p.status;
          if (!status.isGranted) status = await p.request();
          return status.isGranted;
        }

        await check(Permission.storage);
        await check(Permission.photos);
        await check(Permission.manageExternalStorage);

        final directory = Directory('/storage/emulated/0/Pictures/AnymeX');
        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }
        final file = File('${directory.path}/$fileName');
        await file.writeAsBytes(bytes);

        try {
          const platform = MethodChannel('com.ryan.anymex/utils');
          await platform.invokeMethod('scanFile', {'path': file.path});
        } catch (_) {}

        snackBar(Get.context!.l10n.pageSavedToPicturesAnymex, duration: 2500);
      }
    } else if (Platform.isIOS) {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: Get.context!.l10n.mangaPage);
    } else {
      String? downloadPath = (await getDownloadsDirectory())?.path;

      if (Platform.isLinux || Platform.isMacOS) {
        final home = Platform.environment['HOME'];
        if (home != null) {
          final cleanDownload = downloadPath?.replaceAll(RegExp(r'/$'), '');
          final cleanHome = home.replaceAll(RegExp(r'/$'), '');
          if (cleanDownload == null || cleanDownload == cleanHome) {
            downloadPath = '$cleanHome/Downloads';
          }
        }
      } else if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile != null &&
            (downloadPath == null || downloadPath == userProfile)) {
          downloadPath = '$userProfile\\Downloads';
        }
      }

      final path = downloadPath ?? '.';
      final saveDir = Directory('$path/AnymeX');
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final file = File('${saveDir.path}/$fileName');
      await file.writeAsBytes(bytes);
      snackBar(Get.context!.l10n.pageSavedToAnymex(path.toString()), duration: 2500);
    }
  } catch (e) {
    snackBar(Get.context!.l10n.failedToSavePage(e.toString()), duration: 2500);
  }
}

Future<void> _sharePage(
  BuildContext context,
  String pageUrl,
  Map<String, String>? headers,
) async {
  Navigator.pop(context);
  try {
    final bytes = await _fetchImageBytes(pageUrl, headers);
    if (bytes == null) throw Exception('Failed to fetch image');
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/share_page_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)], text: Get.context!.l10n.mangaPage);
  } catch (e) {
    snackBar(Get.context!.l10n.failedToSharePage(e.toString()), duration: 2500);
  }
}

Future<void> _copyPage(BuildContext context, String pageUrl) async {
  Navigator.pop(context);
  try {
    await Clipboard.setData(ClipboardData(text: pageUrl));
    snackBar(Get.context!.l10n.pageUrlCopiedToClipboard, duration: 1500);
  } catch (e) {
    snackBar(Get.context!.l10n.failedToCopy(e.toString()), duration: 2500);
  }
}

/// Preview of the long-pressed manga panel shown at the top of the
/// page actions sheet so the user can confirm which page is being
/// saved, shared, or copied.
class _PagePreview extends StatelessWidget {
  const _PagePreview({
    required this.pageUrl,
    required this.headers,
    required this.pageNumber,
    required this.totalPages,
  });

  final String pageUrl;
  final Map<String, String>? headers;
  final int pageNumber;
  final int totalPages;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1.0,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withOpacity(0.35),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.outline.withOpacity(0.2)),
            ),
            clipBehavior: Clip.antiAlias,
            child: AnymeXImage(
              imageUrl: pageUrl,
              headers: headers,
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
              radius: 0,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 8),
        AnymeXText(
          context.l10n.pageNumber('$pageNumber / $totalPages'),
          style: TextStyle(
            fontSize: 12,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
