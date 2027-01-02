import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:flutter/material.dart';

abstract class ReaderControlTheme {
  String get id;
  String get name;

  Widget buildTopControls(BuildContext context, ReaderController controller);
  Widget buildBottomControls(BuildContext context, ReaderController controller);
  Widget buildCenterControls(BuildContext context, ReaderController controller);

  /// Shows the long-press page actions sheet (save / share / copy URL).
  /// The [preview] widget is built by the caller and laid out by the theme;
  /// [onSave], [onShare], [onCopy] are invoked when the user picks an action.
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
  });
}
