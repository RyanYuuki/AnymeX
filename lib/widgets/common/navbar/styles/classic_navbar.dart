import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/navbar/morphing_navbar_shell.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ClassicNavBarStyle extends NavBarStyleDef {
  @override
  String get id => 'classic';

  @override
  String get displayName => 'Classic';

  @override
  String get description => Get.context!.l10n.navbarClassicDesc;

  @override
  Widget buildNavBar(BuildContext context, NavBarProps props) {
    return _ClassicNavBar(props: props);
  }
}

class _ClassicNavBar extends StatefulWidget {
  final NavBarProps props;

  const _ClassicNavBar({required this.props});

  @override
  State<_ClassicNavBar> createState() => _ClassicNavBarState();
}

class _ClassicNavBarState extends State<_ClassicNavBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _indicatorController;
  late Animation<double> _indicatorPosition;
  int _previousIndex = 0;

  @override
  void initState() {
    super.initState();
    _previousIndex = widget.props.currentIndex;
    _indicatorController = AnimationController(
      duration: const Duration(milliseconds: 320),
      vsync: this,
    );
    _indicatorPosition = Tween<double>(
      begin: widget.props.currentIndex.toDouble(),
      end: widget.props.currentIndex.toDouble(),
    ).animate(CurvedAnimation(
      parent: _indicatorController,
      curve: Curves.easeOutCubic,
    ));
  }

  @override
  void didUpdateWidget(_ClassicNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.props.currentIndex != widget.props.currentIndex) {
      _previousIndex = oldWidget.props.currentIndex;
      _indicatorPosition = Tween<double>(
        begin: _previousIndex.toDouble(),
        end: widget.props.currentIndex.toDouble(),
      ).animate(CurvedAnimation(
        parent: _indicatorController,
        curve: Curves.easeOutCubic,
      ));
      _indicatorController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _indicatorController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MorphingNavBarShell(
      props: widget.props,
      desktopBorderRadius: BorderRadius.circular(50),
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
    return SizedBox(
      height: 58,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final itemWidth = totalWidth / itemCount;

          return Stack(
            children: [
              AnimatedBuilder(
                animation: _indicatorPosition,
                builder: (context, _) {
                  final pos = _indicatorPosition.value;
                  return Positioned(
                    left: pos * itemWidth + 4,
                    top: 4,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: itemWidth - 8,
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(25.multiplyRadius()),
                        color: theme.colorScheme.primary
                            .opaque(0.14, iReallyMeanIt: true),
                        border: Border.all(
                          color: theme.colorScheme.primary
                              .opaque(0.2, iReallyMeanIt: true),
                          width: 0.6,
                        ),
                      ),
                    ),
                  );
                },
              ),
              Row(
                children: List.generate(itemCount, (index) {
                  final item = items[index];
                  final isSelected = currentIndex == index;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => item.onTap(index),
                      behavior: HitTestBehavior.opaque,
                      child: _buildMobileNavItem(item, isSelected, theme),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMobileNavItem(
    NavItem item,
    bool isSelected,
    ThemeData theme,
  ) {
    final activeColor = theme.colorScheme.primary;
    final inactiveColor =
        theme.colorScheme.onSurface.opaque(0.45, iReallyMeanIt: true);

    return SizedBox(
      height: 58,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          item.altIcon ??
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Icon(
                  isSelected ? item.selectedIcon : item.unselectedIcon,
                  key: ValueKey(isSelected),
                  color: isSelected ? activeColor : inactiveColor,
                  size: item.iconSize ?? 22,
                ),
              ),
          const SizedBox(height: 3),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnymeXText(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                size: isSelected ? 10.5 : 10,
                variant:
                    isSelected ? TextVariant.semiBold : TextVariant.regular,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
          ),
        ],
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
    const gap = 4.0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: SingleChildScrollView(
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
              padding: EdgeInsets.only(bottom: index < itemCount - 1 ? gap : 0),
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
                padding:
                    hasSubItems ? const EdgeInsets.all(6) : EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildDesktopNavItem(item, isSelected, theme, index),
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
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 2),
                                      child: buildSharedSubNavItem(
                                        theme,
                                        sub,
                                        hideIconWhenActive: true,
                                      ),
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
      ),
    );
  }

  Widget _buildDesktopNavItem(
    NavItem item,
    bool isSelected,
    ThemeData theme,
    int index,
  ) {
    bool isHovered = false;
    return StatefulBuilder(
      builder: (context, setHoverState) {
        return MouseRegion(
          onEnter: (_) => setHoverState(() => isHovered = true),
          onExit: (_) => setHoverState(() => isHovered = false),
          child: AnymexOnTap(
            margin: 0,
            scale: 0.97,
            onTap: () => item.onTap(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 56,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: isSelected
                    ? theme.colorScheme.primary
                        .opaque(0.14, iReallyMeanIt: true)
                    : isHovered
                        ? theme.colorScheme.onSurface
                            .opaque(0.06, iReallyMeanIt: true)
                        : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary
                          .opaque(0.2, iReallyMeanIt: true)
                      : Colors.transparent,
                  width: 0.6,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    width: 3,
                    height: isSelected ? 24 : 0,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  item.altIcon ??
                      AnimatedScale(
                        scale: isHovered || isSelected ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          isSelected ? item.selectedIcon : item.unselectedIcon,
                          key: ValueKey(isSelected),
                          color: isSelected
                              ? theme.colorScheme.primary
                              : isHovered
                                  ? theme.colorScheme.onSurface
                                      .opaque(0.85, iReallyMeanIt: true)
                                  : theme.colorScheme.onSurface
                                      .opaque(0.5, iReallyMeanIt: true),
                          size: item.iconSize ?? 22,
                        ),
                      ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
