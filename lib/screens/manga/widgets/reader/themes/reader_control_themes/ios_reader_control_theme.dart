import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/auto_scroll_menu.dart';
import 'package:anymex/screens/manga/widgets/reader/bottom_controls.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/reader_control_theme.dart';
import 'package:anymex/screens/manga/widgets/reader/top_controls.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class IOSReaderControlTheme extends ReaderControlTheme {
  @override
  String get id => 'ios';

  @override
  String get name => 'iOS 26';

  @override
  Widget buildTopControls(BuildContext context, ReaderController controller) {
    return ReaderTopControls(controller: controller, isIos: true);
  }

  @override
  Widget buildBottomControls(
      BuildContext context, ReaderController controller) {
    return ReaderBottomControls(controller: controller, isIos: true);
  }

  @override
  Widget buildCenterControls(
      BuildContext context, ReaderController controller) {
    return const ReaderAutoScrollMenu(theme: AutoScrollTheme.ios);
  }

  @override
  Future<void> showPageActionsSheet({
    required BuildContext context,
    required ReaderController controller,
    required Widget preview,
    required String pageUrl,
    required Map<String, String>? headers,
    required int pageNumber,
    required int totalPages,
    required VoidCallback onSave,
    required VoidCallback onShare,
    required VoidCallback onCopy,
  }) async {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: preview,
        actions: [
          CupertinoActionSheetAction(
            onPressed: onSave,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.save_alt_rounded, size: 20, color: context.colors.onSurface),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.save,
                  color: context.colors.onSurface,
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: onShare,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.share_rounded, size: 20, color: context.colors.onSurface),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.share,
                  color: context.colors.onSurface,
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: onCopy,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.content_copy_rounded, size: 20, color: context.colors.onSurface),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.copyUrl,
                  color: context.colors.onSurface,
                ),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: AnymeXText(
            context.l10n.cancel,
            color: context.colors.onSurface,
          ),
        ),
      ),
    );
  }
}
