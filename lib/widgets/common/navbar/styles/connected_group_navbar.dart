import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/navbar/morphing_navbar_shell.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:flutter/material.dart';

class ConnectedGroupNavBarStyle extends NavBarStyleDef {
  @override
  String get id => 'connectedGroup';

  @override
  String get displayName => 'Connected Group';

  @override
  String get description =>
      'Material 3 Expressive connected rail with morphing group corners';

  @override
  Widget buildNavBar(BuildContext context, NavBarProps props) {
    return MorphingNavBarShell(
      props: props,
      desktopBorderRadius: BorderRadius.circular(40),
      mobileRowBuilder: _buildMobileRow,
      desktopRailBuilder: _buildDesktopRail,
    );
  }

  Widget _buildMobileRow(
    BuildContext context,
    ThemeData theme,
    List<NavItem> items,
    int currentIndex,
  ) {
    final itemCount = items.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: SizedBox(
        height: 50,
        child: Row(
          children: List.generate(itemCount, (index) {
            final item = items[index];
            final isSelected = currentIndex == index;
            final leftR = (index == 0) ? 24.0 : 8.0;
            final rightR = (index == itemCount - 1) ? 24.0 : 8.0;
            final radius = isSelected
                ? BorderRadius.circular(25)
                : BorderRadius.horizontal(
                    left: Radius.circular(leftR),
                    right: Radius.circular(rightR),
                  );
            final fgColor = isSelected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant;
            final bgColor = isSelected
                ? theme.colorScheme.primary.opaque(0.75, iReallyMeanIt: true)
                : theme.colorScheme.surfaceContainerHighest
                    .opaque(0.12, iReallyMeanIt: true);

            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 3),
                child: GestureDetector(
                  onTap: () => item.onTap(index),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 420),
                    curve: const Cubic(0.34, 1.56, 0.64, 1.0),
                    height: 48,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: radius,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        item.altIcon ??
                            Icon(
                              isSelected
                                  ? item.selectedIcon
                                  : item.unselectedIcon,
                              size: item.iconSize ?? 20,
                              color: fgColor,
                            ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          item.label,
                          size: 10,
                          variant: TextVariant.bold,
                          color: fgColor,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildDesktopRail(
    BuildContext context,
    ThemeData theme,
    List<NavItem> items,
    int currentIndex,
  ) {
    final hasProfile = items.isNotEmpty && items.first.altIcon != null;
    final tabStart = hasProfile ? 1 : 0;
    final tabCount = items.length - tabStart;
    const springCurve = Cubic(0.34, 1.56, 0.64, 1.0);
    const animDuration = Duration(milliseconds: 420);

    return SizedBox(
      width: 108,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (hasProfile) ...[
              GestureDetector(
                onTap: () => items.first.onTap(0),
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Center(child: items.first.altIcon!),
                ),
              ),
              const SizedBox(height: 16),
            ],
            for (int i = tabStart; i < items.length; i++) ...[
              Builder(builder: (context) {
                final item = items[i];
                final tabIdx = i - tabStart;
                final isSelected = currentIndex == i;
                final topMargin =
                    tabIdx == 0 ? 0.0 : (tabIdx % 3 == 1 ? 12.0 : 3.0);
                final topR = (tabIdx == 0 || tabIdx % 3 == 1) ? 28.0 : 8.0;
                final bottomR =
                    (tabIdx == 0 || tabIdx == tabCount - 1 || tabIdx % 3 == 0)
                        ? 28.0
                        : 8.0;
                final radius = isSelected
                    ? BorderRadius.circular(36)
                    : BorderRadius.only(
                        topLeft: Radius.circular(topR),
                        topRight: Radius.circular(topR),
                        bottomLeft: Radius.circular(bottomR),
                        bottomRight: Radius.circular(bottomR),
                      );
                final fgColor = isSelected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurfaceVariant;
                final bgColor = isSelected
                    ? theme.colorScheme.primary.opaque(0.75, iReallyMeanIt: true)
                    : theme.colorScheme.surfaceContainerHighest
                        .opaque(0.14, iReallyMeanIt: true);

                return Padding(
                  padding: EdgeInsets.only(top: topMargin),
                  child: _buildConnectedDesktopItem(
                    item: item,
                    index: i,
                    isSelected: isSelected,
                    radius: radius,
                    fgColor: fgColor,
                    bgColor: bgColor,
                    duration: animDuration,
                    curve: springCurve,
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedDesktopItem({
    required NavItem item,
    required int index,
    required bool isSelected,
    required BorderRadius radius,
    required Color fgColor,
    required Color bgColor,
    required Duration duration,
    required Curve curve,
  }) {
    bool isHovered = false;
    return StatefulBuilder(
      builder: (context, setHoverState) {
        final effectiveBg = isHovered && !isSelected
            ? Color.lerp(bgColor, Colors.white, 0.08)!
            : bgColor;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setHoverState(() => isHovered = true),
          onExit: (_) => setHoverState(() => isHovered = false),
          child: GestureDetector(
            onTap: () => item.onTap(index),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: duration,
              curve: curve,
              width: isSelected ? 72 : 82,
              height: isSelected ? 72 : 64,
              decoration: BoxDecoration(
                color: effectiveBg,
                borderRadius: radius,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isSelected ? item.selectedIcon : item.unselectedIcon,
                    size: 24,
                    color: fgColor,
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: AnymeXText(
                      item.label,
                      size: 12,
                      variant: TextVariant.bold,
                      color: fgColor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
