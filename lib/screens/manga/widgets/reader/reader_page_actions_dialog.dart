import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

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

  return AnymeXSheet.custom(
    _ReaderPageActionsSheet(
      pageUrl: page.url,
      headers: getPageImageHeaders(page.headers),
    ),
    context,
    showDragHandle: true,
  );
}

class _ReaderPageActionsSheet extends StatelessWidget {
  const _ReaderPageActionsSheet({
    required this.pageUrl,
    required this.headers,
  });

  final String pageUrl;
  final Map<String, String>? headers;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: AnymeXText(
                  context.l10n.pageActions,
                  size: 17,
                  variant: TextVariant.bold,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: colors.surfaceContainerHighest
                    .opaque(0.6, iReallyMeanIt: true),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.pop(context),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _ActionButton(
                icon: Icons.save_alt_rounded,
                label: context.l10n.save,
                onTap: () => _savePage(context),
              ),
              _ActionButton(
                icon: Icons.share_rounded,
                label: context.l10n.share,
                onTap: () => _sharePage(context),
              ),
              _ActionButton(
                icon: Icons.content_copy_rounded,
                label: context.l10n.copyUrl,
                onTap: () => _copyPage(context),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Future<Uint8List?> _fetchImageBytes() async {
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

  Future<void> _savePage(BuildContext context) async {
    Navigator.pop(context);
    try {
      final bytes = await _fetchImageBytes();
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

  Future<void> _sharePage(BuildContext context) async {
    Navigator.pop(context);
    try {
      final bytes = await _fetchImageBytes();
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

  Future<void> _copyPage(BuildContext context) async {
    Navigator.pop(context);
    try {
      await Clipboard.setData(ClipboardData(text: pageUrl));
      snackBar(Get.context!.l10n.pageUrlCopiedToClipboard, duration: 1500);
    } catch (e) {
      snackBar(Get.context!.l10n.failedToCopy(e.toString()), duration: 2500);
    }
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 90,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28, color: colors.primary),
                const SizedBox(height: 6),
                AnymeXText(
                  label,
                  size: 12,
                  color: colors.onSurface,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
