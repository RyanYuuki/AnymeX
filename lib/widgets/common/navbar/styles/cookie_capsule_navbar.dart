import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/navbar/morphing_navbar_shell.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class CookieCapsuleNavBarStyle extends NavBarStyleDef {
  @override
  String get id => 'cookieCapsule';

  @override
  String get displayName => 'Cookie Capsule';

  @override
  String get description =>
      'Scalloped cookie indicator that rolls and rotates to the active tab';

  @override
  Widget buildNavBar(BuildContext context, NavBarProps props) {
    return MorphingNavBarShell(
      props: props,
      desktopBorderRadius: BorderRadius.circular(54),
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
    const cookieCurve = Cubic(0.34, 1.4, 0.64, 1.0);
    const cookieDuration = Duration(milliseconds: 550);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: SizedBox(
        height: 58,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth / itemCount;
            final safeIdx = currentIndex.clamp(0, itemCount - 1);

            return Stack(
              children: [
                AnimatedPositioned(
                  duration: cookieDuration,
                  curve: cookieCurve,
                  left: safeIdx * itemWidth + (itemWidth - 40) / 2,
                  top: 0,
                  width: 40,
                  height: 40,
                  child: AnimatedRotation(
                    duration: cookieDuration,
                    curve: cookieCurve,
                    turns: safeIdx * 0.25,
                    child: M3EShapeContainer(
                      kind: M3EShapeKind.cookie12Sided,
                      width: 40,
                      height: 40,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                Row(
                  children: List.generate(itemCount, (index) {
                    final item = items[index];
                    final isSelected = safeIdx == index;
                    final iconColor = isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant;
                    final labelColor = isSelected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant
                            .opaque(0.78, iReallyMeanIt: true);

                    return Expanded(
                      child: GestureDetector(
                        onTap: () => item.onTap(index),
                        behavior: HitTestBehavior.opaque,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 40,
                              child: Center(
                                child: item.altIcon ??
                                    Icon(
                                      isSelected
                                          ? item.selectedIcon
                                          : item.unselectedIcon,
                                      size: item.iconSize ?? 20,
                                      color: iconColor,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            AnymeXText(
                              item.label,
                              size: 10,
                              variant: TextVariant.bold,
                              color: labelColor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ],
            );
          },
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
    final selectedTabIdx = (currentIndex - tabStart).clamp(0, tabCount - 1);
    const cookieCurve = Cubic(0.34, 1.4, 0.64, 1.0);
    const cookieDuration = Duration(milliseconds: 550);

    return SizedBox(
      width: 108,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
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
              Container(
                width: 40,
                height: 2,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant
                      .opaque(0.45, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ],
            if (tabCount > 0)
              SizedBox(
                width: 82,
                height: tabCount * 76.0 + (tabCount - 1) * 4.0,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedPositioned(
                      duration: cookieDuration,
                      curve: cookieCurve,
                      left: 15,
                      top: 4.0 + selectedTabIdx * 80.0,
                      width: 52,
                      height: 52,
                      child: AnimatedRotation(
                        duration: cookieDuration,
                        curve: cookieCurve,
                        turns: selectedTabIdx * 0.25,
                        child: M3EShapeContainer(
                          kind: M3EShapeKind.cookie12Sided,
                          width: 52,
                          height: 52,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = tabStart; i < items.length; i++) ...[
                          if (i > tabStart) const SizedBox(height: 4),
                          _buildCookieDesktopItem(
                            theme: theme,
                            item: items[i],
                            index: i,
                            isSelected: currentIndex == i,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCookieDesktopItem({
    required ThemeData theme,
    required NavItem item,
    required int index,
    required bool isSelected,
  }) {
    bool isHovered = false;
    return StatefulBuilder(
      builder: (context, setHoverState) {
        final iconColor = isSelected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurfaceVariant;
        final labelColor = (isSelected || isHovered)
            ? theme.colorScheme.onSurface
            : theme.colorScheme.onSurfaceVariant
                .opaque(0.78, iReallyMeanIt: true);

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setHoverState(() => isHovered = true),
          onExit: (_) => setHoverState(() => isHovered = false),
          child: GestureDetector(
            onTap: () => item.onTap(index),
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              width: 82,
              height: 76,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: Center(
                        child: TweenAnimationBuilder<Color?>(
                          duration: const Duration(milliseconds: 300),
                          tween: ColorTween(end: iconColor),
                          builder: (context, color, _) => Icon(
                            isSelected
                                ? item.selectedIcon
                                : item.unselectedIcon,
                            size: 24,
                            color: color ?? iconColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: AnymeXText(
                        item.label,
                        size: 12,
                        variant: TextVariant.bold,
                        color: labelColor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
