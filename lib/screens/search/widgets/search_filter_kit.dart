import 'dart:ui';

import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

bool isFilterDesktop(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 650;

class FilterSidePane extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final Widget child;

  const FilterSidePane({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final paneWidth = (size.width * 0.36).clamp(340.0, 440.0);
    final topInset = MediaQuery.paddingOf(context).top + 12;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 14;
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return IgnorePointer(
      ignoring: !isOpen,
      child: Stack(
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
            opacity: isOpen ? 1.0 : 0.0,
            child: GestureDetector(
              onTap: onClose,
              behavior: HitTestBehavior.opaque,
              child: Container(
                color: Colors.black.withValues(alpha: 0.36),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            top: topInset,
            bottom: bottomInset,
            right: isOpen ? 14 : -(paneWidth + 28),
            width: paneWidth,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color:
                        colors.surface.withValues(alpha: isDark ? 0.88 : 0.94),
                    borderRadius: BorderRadius.circular(26),
                    border: AnymeXBorder.boxBorder(
                      context,
                      width: 0.9,
                      specularColor: isDark
                          ? Colors.white.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.65),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.45 : 0.14),
                        blurRadius: 32,
                        offset: const Offset(-6, 8),
                      ),
                    ],
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FilterFloatingActions extends StatelessWidget {
  final VoidCallback onApply;
  final VoidCallback onReset;
  final int activeCount;
  final bool isResetting;
  final String applyLabel;
  final EdgeInsets margin;

  const FilterFloatingActions({
    super.key,
    required this.onApply,
    required this.onReset,
    this.activeCount = 0,
    this.isResetting = false,
    this.applyLabel = 'Apply Filters',
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = activeCount > 0 ? '$applyLabel ($activeCount)' : applyLabel;

    return Positioned(
      left: margin.left,
      right: margin.right,
      bottom: margin.bottom,
      child: Row(
        children: [
          Expanded(
            child: _buildIosButton(
              context: context,
              height: 48,
              onTap: onApply,
              color: colors.primary,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: colors.onPrimary,
                  ),
                  const SizedBox(width: 8),
                  AnymeXText.semiBold(
                    label,
                    size: 14,
                    color: colors.onPrimary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Reset',
            child: _buildIosButton(
              context: context,
              width: 48,
              height: 48,
              onTap: isResetting ? null : onReset,
              color: colors.surfaceContainerHighest,
              child: isResetting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(colors.primary),
                      ),
                    )
                  : Icon(
                      Icons.restart_alt_rounded,
                      size: 20,
                      color: colors.onSurface,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIosButton({
    required BuildContext context,
    double? width,
    required double height,
    required VoidCallback? onTap,
    required Color color,
    required Widget child,
  }) {
    return AnymeXBorder(
      radius: 50,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(50),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(50),
          child: SizedBox(
            width: width,
            height: height,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

Widget buildFilterHeroIcon(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      shape: BoxShape.circle,
    ),
    child: Center(
      child: Icon(
        Icons.tune_rounded,
        size: 20,
        color: colors.primary,
      ),
    ),
  );
}

Widget buildFilterHeader(
  BuildContext context, {
  String title = 'Filters',
  String subtitle = 'Refine your search results',
  VoidCallback? onClose,
}) {
  final colors = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            buildFilterHeroIcon(context),
            const Spacer(),
            if (onClose != null)
              IconButton(
                onPressed: onClose,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: colors.onSurface.opaque(0.7, iReallyMeanIt: true),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AnymeXText(
          title,
          size: 24,
          variant: TextVariant.bold,
          color: colors.onSurface,
        ),
        const SizedBox(height: 3),
        AnymeXText(
          subtitle,
          size: 13,
          variant: TextVariant.regular,
          color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
        ),
      ],
    ),
  );
}

Widget buildFilterSectionCard(
  BuildContext context, {
  required String title,
  required IconData icon,
  Widget? trailing,
  required Widget child,
}) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: colors.surfaceContainer.opaque(0.42, iReallyMeanIt: true),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: colors.primary),
            const SizedBox(width: 7),
            AnymeXText.semiBold(
              title,
              size: 13,
              color: colors.onSurface.opaque(0.88, iReallyMeanIt: true),
            ),
            if (trailing != null) ...[
              const Spacer(),
              trailing,
            ],
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}
