import 'dart:ui';

import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/navbar/navbar_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class NavBarCollapseScope extends InheritedWidget {
  final double progress;

  const NavBarCollapseScope({
    super.key,
    required this.progress,
    required super.child,
  });

  static double? maybeProgress(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<NavBarCollapseScope>()
        ?.progress;
  }

  @override
  bool updateShouldNotify(NavBarCollapseScope oldWidget) {
    return oldWidget.progress != progress;
  }
}

class MorphingNavBarShell extends StatefulWidget {
  final NavBarProps props;
  final double? mobileWidthFactor;
  final BorderRadius? desktopBorderRadius;
  final EdgeInsets Function(bool isDesktop, double bottomPadding)?
      defaultMarginBuilder;
  final Widget Function(
    BuildContext context,
    ThemeData theme,
    List<NavItem> items,
    int currentIndex,
  ) mobileRowBuilder;
  final Widget Function(
    BuildContext context,
    ThemeData theme,
    List<NavItem> items,
    int currentIndex,
  ) desktopRailBuilder;

  const MorphingNavBarShell({
    super.key,
    required this.props,
    this.mobileWidthFactor,
    this.desktopBorderRadius,
    this.defaultMarginBuilder,
    required this.mobileRowBuilder,
    required this.desktopRailBuilder,
  });

  @override
  State<MorphingNavBarShell> createState() => _MorphingNavBarShellState();
}

class _MorphingNavBarShellState extends State<MorphingNavBarShell>
    with TickerProviderStateMixin {
  late AnimationController _subWidgetController;
  late CurvedAnimation _subWidgetCurve;
  late AnimationController _collapseAnimController;
  late CurvedAnimation _collapseCurve;

  NavItem? get _currentItem {
    final items = widget.props.items;
    final index = widget.props.currentIndex;
    if (index < 0 || index >= items.length) return null;
    return items[index];
  }

  bool get _hasSubContent {
    final item = _currentItem;
    if (item == null) return false;
    return item.subWidget != null ||
        (item.subItems != null && item.subItems!.isNotEmpty);
  }

  bool get _canCollapse {
    final item = _currentItem;
    final enabled = !Get.isRegistered<Settings>() ||
        Get.find<Settings>().navBarCollapseAnimation;
    return enabled &&
        !widget.props.isDesktop &&
        item != null &&
        item.collapsibleSubWidget &&
        item.subWidget != null;
  }

  @override
  void initState() {
    super.initState();
    _subWidgetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: _hasSubContent ? 1.0 : 0.0,
    );
    _subWidgetCurve = CurvedAnimation(
      parent: _subWidgetController,
      curve: Curves.fastOutSlowIn,
    );
    final initialCollapsed =
        _canCollapse && (widget.props.collapseController?.isCollapsed ?? false);
    _collapseAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: initialCollapsed ? 1.0 : 0.0,
    );
    _collapseCurve = CurvedAnimation(
      parent: _collapseAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    widget.props.collapseController?.addListener(_onCollapseChanged);
  }

  @override
  void didUpdateWidget(MorphingNavBarShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.props.collapseController != widget.props.collapseController) {
      oldWidget.props.collapseController?.removeListener(_onCollapseChanged);
      widget.props.collapseController?.addListener(_onCollapseChanged);
    }

    if (_hasSubContent) {
      _subWidgetController.forward();
    } else {
      _subWidgetController.reverse();
    }

    if (oldWidget.props.currentIndex != widget.props.currentIndex) {
      widget.props.collapseController?.expand();
    }

    _syncCollapseAnimation();
  }

  void _onCollapseChanged() {
    _syncCollapseAnimation();
  }

  void _syncCollapseAnimation() {
    if (!mounted) return;
    final shouldCollapse =
        _canCollapse && (widget.props.collapseController?.isCollapsed ?? false);
    if (shouldCollapse) {
      _collapseAnimController.forward();
    } else {
      _collapseAnimController.reverse();
    }
  }

  @override
  void dispose() {
    widget.props.collapseController?.removeListener(_onCollapseChanged);
    _subWidgetCurve.dispose();
    _subWidgetController.dispose();
    _collapseCurve.dispose();
    _collapseAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = Get.find<Settings>();
    final isDesktop = widget.props.isDesktop;

    final borderRadius = widget.props.borderRadius ??
        (isDesktop && widget.desktopBorderRadius != null
            ? widget.desktopBorderRadius!
            : BorderRadius.circular(
                isDesktop ? 30.multiplyRadius() : 36.multiplyRadius(),
              ));

    final bottomPadding =
        isDesktop ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final defaultMargin = widget.defaultMarginBuilder?.call(
          isDesktop,
          bottomPadding,
        ) ??
        EdgeInsets.only(
          left: isDesktop ? 8 : 20,
          right: isDesktop ? 8 : 20,
          top: isDesktop ? 0 : 12,
          bottom: (isDesktop ? 0 : 12) + bottomPadding,
        );
    final finalMargin = widget.props.margin != null
        ? widget.props.margin!.copyWith(
            left: isDesktop ? widget.props.margin!.left : defaultMargin.left,
            right: isDesktop ? widget.props.margin!.right : defaultMargin.right,
            bottom: widget.props.margin!.bottom + bottomPadding,
          )
        : defaultMargin;

    if (isDesktop) {
      return RepaintBoundary(
        child: _buildSurfaceContainer(
          theme: theme,
          settings: settings,
          margin: finalMargin,
          borderRadius: borderRadius,
          child: widget.desktopRailBuilder(
            context,
            theme,
            widget.props.items,
            widget.props.currentIndex,
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _collapseCurve,
          builder: (context, _) {
            final t = _canCollapse ? _collapseCurve.value : 0.0;
            if (t <= 0.001) {
              return _buildUncollapsedMobile(
                context,
                theme,
                settings,
                finalMargin,
                borderRadius,
              );
            }
            return _buildMorphingMobile(
              context,
              theme,
              settings,
              finalMargin,
              borderRadius,
              t,
            );
          },
        ),
      ),
    );
  }

  Widget _buildSurfaceContainer({
    required ThemeData theme,
    required Settings settings,
    required EdgeInsets margin,
    required BorderRadius borderRadius,
    required Widget child,
    double surfaceOpacity = 1.0,
  }) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: theme.colorScheme.onSurface
              .opaque(0.12 * surfaceOpacity, iReallyMeanIt: true),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .opaque(0.12 * surfaceOpacity, iReallyMeanIt: true),
            blurRadius: 24,
            spreadRadius: 0,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Obx(() {
          final isTranslucent = settings.transculentBar;
          final baseAlpha = isTranslucent ? 0.3 : 0.95;
          final navContent = Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer
                  .withValues(alpha: baseAlpha * surfaceOpacity),
              borderRadius: borderRadius,
            ),
            child: child,
          );

          if (!isTranslucent) {
            return navContent;
          }

          return BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: 10 * surfaceOpacity,
              sigmaY: 10 * surfaceOpacity,
            ),
            child: navContent,
          );
        }),
      ),
    );
  }

  Widget _buildUncollapsedMobile(
    BuildContext context,
    ThemeData theme,
    Settings settings,
    EdgeInsets margin,
    BorderRadius borderRadius,
  ) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveWidth = screenWidth > 600 ? 480.0 : screenWidth;
    final targetWidth = widget.mobileWidthFactor != null
        ? effectiveWidth * widget.mobileWidthFactor!
        : (screenWidth > 600 ? 480.0 : null);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _subWidgetCurve,
          builder: (context, child) => ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: _subWidgetCurve.value,
              child: child,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
            child: _buildSubContent(theme),
          ),
        ),
        widget.mobileRowBuilder(
          context,
          theme,
          widget.props.items,
          widget.props.currentIndex,
        ),
      ],
    );

    return SizedBox(
      width: targetWidth,
      child: _buildSurfaceContainer(
        theme: theme,
        settings: settings,
        margin: margin,
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }

  Widget _buildMorphingMobile(
    BuildContext context,
    ThemeData theme,
    Settings settings,
    EdgeInsets margin,
    BorderRadius borderRadius,
    double t,
  ) {
    final items = widget.props.items;
    final currentIndex = widget.props.currentIndex.clamp(0, items.length - 1);
    final selectedItem = items[currentIndex];
    final hasRightItem = items.length >= 2;
    final rightIndex = currentIndex == items.length - 1
        ? items.length - 2
        : items.length - 1;
    final rightItem = hasRightItem ? items[rightIndex] : null;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveWidth = screenWidth > 600 ? 480.0 : screenWidth;
    final baseWidth = widget.mobileWidthFactor != null
        ? effectiveWidth * widget.mobileWidthFactor!
        : (effectiveWidth - margin.horizontal);
    final collapsedTotalWidth = effectiveWidth - 28.0;
    final currentWidth = lerpDouble(baseWidth, collapsedTotalWidth, t)!;

    const double circleSize = 54.0;
    const double uncollapsedSubHeight = 64.0;
    const double uncollapsedRowHeight = 58.0;
    final double totalHeight = lerpDouble(
      uncollapsedSubHeight + uncollapsedRowHeight,
      circleSize,
      t,
    )!;
    final double gap = 8.0 * t;

    final double leftWidth = lerpDouble(currentWidth, circleSize, t)!;
    final double leftHeight = lerpDouble(
      uncollapsedSubHeight + uncollapsedRowHeight,
      circleSize,
      t,
    )!;

    final double subLeft = lerpDouble(10, circleSize + gap, t)!;
    final double subRight = lerpDouble(
      10,
      hasRightItem ? circleSize + gap : 0,
      t,
    )!;
    final double subBottom = lerpDouble(uncollapsedRowHeight + 6, 0, t)!;

    final double rightScale = lerpDouble(0.7, 1.0, t)!;
    final double rightOpacity = ((t - 0.15) / 0.85).clamp(0.0, 1.0);
    final double rowOpacity = (1.0 - t * 2.2).clamp(0.0, 1.0);
    final double circleIconOpacity = ((t - 0.25) / 0.75).clamp(0.0, 1.0);

    return Padding(
      padding: EdgeInsets.only(bottom: margin.bottom, top: margin.top),
      child: SizedBox(
        width: currentWidth,
        height: totalHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              bottom: 0,
              width: leftWidth,
              height: leftHeight,
              child: _buildSurfaceContainer(
                theme: theme,
                settings: settings,
                margin: EdgeInsets.zero,
                borderRadius: BorderRadius.lerp(
                  borderRadius,
                  BorderRadius.circular(circleSize / 2),
                  t,
                )!,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    if (rowOpacity > 0.01)
                      Opacity(
                        opacity: rowOpacity,
                        child: widget.mobileRowBuilder(
                          context,
                          theme,
                          items,
                          currentIndex,
                        ),
                      ),
                    if (circleIconOpacity > 0.01)
                      Opacity(
                        opacity: circleIconOpacity,
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.props.collapseController?.expand();
                          },
                          borderRadius: BorderRadius.circular(circleSize / 2),
                          child: Center(
                            child: selectedItem.altIcon ??
                                Icon(
                                  selectedItem.selectedIcon,
                                  color: theme.colorScheme.primary,
                                  size: selectedItem.iconSize ?? 22,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (rightItem != null && rightOpacity > 0.01)
              Positioned(
                right: 0,
                bottom: 0,
                width: circleSize,
                height: circleSize,
                child: Transform.scale(
                  scale: rightScale,
                  child: _buildSurfaceContainer(
                    theme: theme,
                    settings: settings,
                    margin: EdgeInsets.zero,
                    surfaceOpacity: rightOpacity,
                    borderRadius: BorderRadius.circular(circleSize / 2),
                    child: Opacity(
                      opacity: rightOpacity,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          rightItem.onTap(rightIndex);
                        },
                        borderRadius: BorderRadius.circular(circleSize / 2),
                        child: Center(
                          child: rightItem.altIcon ??
                              Icon(
                                rightItem.unselectedIcon,
                                color: theme.colorScheme.onSurface
                                    .opaque(0.75, iReallyMeanIt: true),
                                size: rightItem.iconSize ?? 22,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (selectedItem.subWidget != null)
              Positioned(
                left: subLeft,
                right: subRight,
                bottom: subBottom,
                child: NavBarCollapseScope(
                  progress: t,
                  child: selectedItem.subWidget!,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubContent(ThemeData theme) {
    final item = _currentItem;
    if (item == null) return const SizedBox.shrink();
    if (item.subWidget != null) {
      return NavBarCollapseScope(
        progress: 0.0,
        child: item.subWidget!,
      );
    }
    if (item.subItems != null && item.subItems!.isNotEmpty) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final sub in item.subItems!)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: buildSharedSubNavItem(theme, sub),
              ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

Widget buildSharedSubNavItem(
  ThemeData theme,
  NavItem sub, {
  bool hideIconWhenActive = false,
}) {
  final active = sub.isSelected;
  final iconColor = active
      ? theme.colorScheme.primary
      : theme.colorScheme.onSurface.opaque(0.6, iReallyMeanIt: true);

  return Tooltip(
    message: sub.label,
    child: InkWell(
      onTap: () => sub.onTap(0),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? theme.colorScheme.primary.opaque(0.12, iReallyMeanIt: true)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? theme.colorScheme.primary.opaque(0.3, iReallyMeanIt: true)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!hideIconWhenActive || !active) ...[
              Icon(
                active ? sub.selectedIcon : sub.unselectedIcon,
                color: iconColor,
                size: 16,
              ),
              SizedBox(width: hideIconWhenActive ? 8 : 4),
            ],
            AnymeXText(
              sub.label,
              size: 11,
              variant: active ? TextVariant.semiBold : TextVariant.regular,
              color: iconColor,
            ),
          ],
        ),
      ),
    ),
  );
}
