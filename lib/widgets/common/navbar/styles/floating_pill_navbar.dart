import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/navbar/morphing_navbar_shell.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class FloatingPillNavBarStyle extends NavBarStyleDef {
  @override
  String get id => 'floatingPill';

  @override
  String get displayName => Get.context!.l10n.navbarDynamicPill;

  @override
  String get description => Get.context!.l10n.navbarDynamicPillDesc;

  @override
  Widget buildNavBar(BuildContext context, NavBarProps props) {
    return MorphingNavBarShell(
      props: props,
      mobileWidthFactor: 0.85,
      desktopBorderRadius: BorderRadius.circular(50),
      defaultMarginBuilder: (isDesktop, bottomPadding) => EdgeInsets.only(
        left: 0.0,
        right: 0.0,
        top: isDesktop ? 0 : 12,
        bottom: (isDesktop ? 0 : 12) + bottomPadding,
      ),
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
    const double selectedFlex = 2.4;
    const double unselectedFlex = 1.0;
    final totalFlex = selectedFlex + unselectedFlex * (itemCount - 1);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: SizedBox(
        height: 52,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final totalWidth = constraints.maxWidth;
            return Row(
              children: List.generate(itemCount, (index) {
                final isSelected = currentIndex == index;
                final flex = isSelected ? selectedFlex : unselectedFlex;
                final targetWidth = totalWidth * flex / totalFlex;

                return DragTarget<int>(
                  onWillAcceptWithDetails: (details) => details.data != index,
                  onAcceptWithDetails: (details) {
                    final fromIndex = details.data;
                    final toIndex = index;
                    if (fromIndex == toIndex) return;

                    HapticFeedback.lightImpact();
                    final settings = Get.find<Settings>();
                    final currentOrder =
                        List<String>.from(settings.navigationTabOrder);
                    if (fromIndex >= 0 &&
                        fromIndex < currentOrder.length &&
                        toIndex >= 0 &&
                        toIndex < currentOrder.length) {
                      final draggedItem = currentOrder.removeAt(fromIndex);
                      currentOrder.insert(toIndex, draggedItem);
                      settings.navigationTabOrder = currentOrder;

                      if (currentIndex == fromIndex) {
                        items[fromIndex].onTap(toIndex);
                      } else if (fromIndex < currentIndex &&
                          toIndex >= currentIndex) {
                        items[fromIndex].onTap(currentIndex - 1);
                      } else if (fromIndex > currentIndex &&
                          toIndex <= currentIndex) {
                        items[fromIndex].onTap(currentIndex + 1);
                      }
                    }
                  },
                  builder: (context, candidateData, rejectedData) {
                    final isHovered = candidateData.isNotEmpty;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 450),
                      curve: const Cubic(0.34, 1.56, 0.64, 1.0),
                      width: targetWidth,
                      transform: isHovered
                          ? Matrix4.diagonal3Values(1.05, 1.05, 1.0)
                          : Matrix4.identity(),
                      child: LongPressDraggable<int>(
                        data: index,
                        axis: Axis.horizontal,
                        onDragStarted: () {
                          HapticFeedback.mediumImpact();
                        },
                        feedback: Material(
                          color: Colors.transparent,
                          child: SizedBox(
                            width: targetWidth * 1.08,
                            height: 52,
                            child: Container(
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainer
                                    .opaque(0.95, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(
                                  color: theme.colorScheme.primary
                                      .opaque(0.6, iReallyMeanIt: true),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.opaque(0.35, iReallyMeanIt: true),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: _buildPillNavItem(
                                items[index],
                                isSelected,
                                theme,
                                false,
                              ),
                            ),
                          ),
                        ),
                        childWhenDragging: Opacity(
                          opacity: 0.25,
                          child: _buildPillNavItem(
                            items[index],
                            isSelected,
                            theme,
                            false,
                          ),
                        ),
                        child: GestureDetector(
                          onTap: () => items[index].onTap(index),
                          behavior: HitTestBehavior.opaque,
                          child: _buildPillNavItem(
                            items[index],
                            isSelected,
                            theme,
                            false,
                          ),
                        ),
                      ),
                    );
                  },
                );
              }),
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
    final itemCount = items.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: List.generate(itemCount, (index) {
          final item = items[index];
          final isSelected = currentIndex == index;
          final hasSubItems = isSelected &&
              (item.subWidget != null ||
                  (item.subItems != null && item.subItems!.isNotEmpty));
          return Padding(
            padding: EdgeInsets.only(bottom: index < itemCount - 1 ? 8 : 12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              decoration: BoxDecoration(
                color: hasSubItems
                    ? theme.colorScheme.onSurface
                        .opaque(0.04, iReallyMeanIt: true)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: hasSubItems
                      ? theme.colorScheme.onSurface
                          .opaque(0.08, iReallyMeanIt: true)
                      : Colors.transparent,
                  width: 0.8,
                ),
              ),
              padding: hasSubItems ? const EdgeInsets.all(6) : EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => item.onTap(index),
                    behavior: HitTestBehavior.opaque,
                    child: _buildPillNavItem(item, isSelected, theme, true),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOutCubic,
                    child: hasSubItems
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 8),
                              if (item.subWidget != null)
                                item.subWidget!
                              else
                                for (final sub in item.subItems!)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    child: buildSharedSubNavItem(theme, sub),
                                  ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPillNavItem(
    NavItem item,
    bool isSelected,
    ThemeData theme,
    bool isVertical,
  ) {
    final double horizontalPadding =
        isVertical ? 4.0 : (isSelected ? 18.0 : 12.0);
    final double verticalPadding = isVertical ? 6.0 : 10.0;
    final iconColor = isSelected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface.opaque(0.6, iReallyMeanIt: true);

    final content = [
      item.altIcon ??
          Icon(
            isSelected ? item.selectedIcon : item.unselectedIcon,
            color: iconColor,
            size: item.iconSize ?? 20,
          ),
      AnimatedSize(
        duration: const Duration(milliseconds: 450),
        curve: const Cubic(0.34, 1.56, 0.64, 1.0),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: isSelected ? 1.0 : 0.0,
          child: isSelected
              ? (isVertical
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 2),
                        AnymeXText(
                          item.label,
                          size: 10,
                          variant: TextVariant.semiBold,
                          color: theme.colorScheme.onPrimary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 8),
                        AnymeXText(
                          item.label,
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: theme.colorScheme.onPrimary,
                        ),
                      ],
                    ))
              : const SizedBox.shrink(),
        ),
      ),
    ];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: const Cubic(0.34, 1.56, 0.64, 1.0),
      width: isVertical ? 76 : null,
      height: isVertical ? 60 : null,
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: isSelected ? theme.colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(isVertical ? 16 : 30),
      ),
      child: isVertical
          ? Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: content,
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: content,
            ),
    );
  }
}
