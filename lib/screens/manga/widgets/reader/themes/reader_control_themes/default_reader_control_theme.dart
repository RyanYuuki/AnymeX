import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/auto_scroll_menu.dart';
import 'package:anymex/screens/manga/widgets/reader/bottom_controls.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/reader_control_theme.dart';
import 'package:anymex/screens/manga/widgets/reader/top_controls.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

class DefaultReaderControlTheme extends ReaderControlTheme {
  @override
  String get id => 'default';

  @override
  String get name => 'Default';

  @override
  Widget buildTopControls(BuildContext context, ReaderController controller) {
    return ReaderTopControls(controller: controller);
  }

  @override
  Widget buildBottomControls(
      BuildContext context, ReaderController controller) {
    return ReaderBottomControls(controller: controller);
  }

  @override
  Widget buildCenterControls(
      BuildContext context, ReaderController controller) {
    return const ReaderAutoScrollMenu(theme: AutoScrollTheme.material);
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
    final colors = context.colors;

    return AnymeXSheet.custom(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          preview,
          const SizedBox(height: 20),
          ...List.generate(3, (index) {
            final action = [
              (
                icon: Icons.save_alt_rounded,
                label: context.l10n.save,
                onTap: onSave,
              ),
              (
                icon: Icons.share_rounded,
                label: context.l10n.share,
                onTap: onShare,
              ),
              (
                icon: Icons.content_copy_rounded,
                label: context.l10n.copyUrl,
                onTap: onCopy,
              ),
            ][index];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (index > 0) const SizedBox(height: 8),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: action.onTap,
                    child: Container(
                      width: double.infinity,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer
                            .opaque(0.45, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            action.icon,
                            size: 20,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            action.label,
                            size: 13,
                            variant: TextVariant.semiBold,
                            color: colors.onSurface,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
      context,
      showDragHandle: true,
      borderRadius: 32,
    );
  }
}


