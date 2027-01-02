import 'dart:ui';

import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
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

  static double peekProgress(BuildContext context) {
    return context
            .getInheritedWidgetOfExactType<NavBarCollapseScope>()
            ?.progress ??
        0.0;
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

  final GlobalKey _rowMeasureKey = GlobalKey();
  final GlobalKey _subMeasureKey = GlobalKey();
  double _measuredRowHeight = 66.0;
  double _measuredSubHeight = 76.0;
  Widget? _cachedSubContent;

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
    _subWidgetController.addStatusListener(_onSubStatusChanged);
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
    _scheduleHeightMeasurement();
  }

  void _onSubStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !_hasSubContent && mounted) {
      setState(() {
        _cachedSubContent = null;
      });
    }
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
    _scheduleHeightMeasurement();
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

  void _scheduleHeightMeasurement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      double? newRowHeight;
      double? newSubHeight;

      final rowContext = _rowMeasureKey.currentContext;
      if (rowContext != null) {
        final renderObject = rowContext.findRenderObject();
        if (renderObject is RenderBox && renderObject.hasSize) {
          final h = renderObject.size.height;
          if (h > 0 && (h - _measuredRowHeight).abs() > 0.5) {
            newRowHeight = h;
          }
        }
      }

      final subContext = _subMeasureKey.currentContext;
      if (subContext != null) {
        final renderObject = subContext.findRenderObject();
        if (renderObject is RenderBox && renderObject.hasSize) {
          final rawH = renderObject.size.height;
          final h = rawH > 0.5 ? rawH + 12.0 : 0.0;
          if ((h - _measuredSubHeight).abs() > 0.5) {
            newSubHeight = h;
          }
        }
      }

      if (newRowHeight != null || newSubHeight != null) {
        setState(() {
          if (newRowHeight != null) _measuredRowHeight = newRowHeight;
          if (newSubHeight != null) _measuredSubHeight = newSubHeight;
        });
      }
    });
  }

  @override
  void dispose() {
    widget.props.collapseController?.removeListener(_onCollapseChanged);
    _subWidgetController.removeStatusListener(_onSubStatusChanged);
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
          context: context,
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

    final mobileRow = NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleHeightMeasurement();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: KeyedSubtree(
          key: _rowMeasureKey,
          child: widget.mobileRowBuilder(
            context,
            theme,
            widget.props.items,
            widget.props.currentIndex,
          ),
        ),
      ),
    );

    if (_hasSubContent) {
      _cachedSubContent = _buildActiveSubContent(theme);
    }
    final subContent = _cachedSubContent ?? const SizedBox.shrink();
    final hasVisibleSub =
        _hasSubContent || !_subWidgetController.isDismissed;

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
            return AnimatedBuilder(
              animation: Listenable.merge([_collapseCurve, _subWidgetCurve]),
              child: mobileRow,
              builder: (context, cachedRow) => _buildUnifiedMobile(
                context: context,
                theme: theme,
                settings: settings,
                margin: finalMargin,
                borderRadius: borderRadius,
                availableWidth: availableWidth,
                mobileRow: cachedRow!,
                subContent: subContent,
                hasVisibleSub: hasVisibleSub,
                t: _collapseCurve.value,
                subFactor: _subWidgetCurve.value,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSurfaceContainer({
    required BuildContext context,
    required ThemeData theme,
    required Settings settings,
    required EdgeInsets margin,
    required BorderRadius borderRadius,
    required Widget child,
    double surfaceOpacity = 1.0,
    bool grouped = false,
  }) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: AnymeXBorder.boxBorder(
          context,
          width: 0.75 * surfaceOpacity,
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
                  .opaque(baseAlpha * surfaceOpacity, iReallyMeanIt: true),
              borderRadius: borderRadius,
            ),
            child: child,
          );

          if (!isTranslucent) {
            return navContent;
          }

          final filter = ImageFilter.blur(
            sigmaX: 10 * surfaceOpacity,
            sigmaY: 10 * surfaceOpacity,
          );

          return grouped
              ? BackdropFilter.grouped(filter: filter, child: navContent)
              : BackdropFilter(filter: filter, child: navContent);
        }),
      ),
    );
  }

  Widget _buildUnifiedMobile({
    required BuildContext context,
    required ThemeData theme,
    required Settings settings,
    required EdgeInsets margin,
    required BorderRadius borderRadius,
    required double availableWidth,
    required Widget mobileRow,
    required Widget subContent,
    required bool hasVisibleSub,
    required double t,
    required double subFactor,
  }) {
    final items = widget.props.items;
    final currentIndex = widget.props.currentIndex.clamp(0, items.length - 1);
    final selectedItem = items[currentIndex];
    final hasRightItem = items.length >= 2;
    final rightIndex = currentIndex == items.length - 1
        ? items.length - 2
        : items.length - 1;
    final rightItem = hasRightItem ? items[rightIndex] : null;

    final effectiveWidth = availableWidth > 600 ? 480.0 : availableWidth;
    final baseWidth = (widget.mobileWidthFactor != null
            ? effectiveWidth * widget.mobileWidthFactor!
            : effectiveWidth) -
        margin.horizontal;
    final collapsedTotalWidth = effectiveWidth - 28.0;
    final currentWidth = lerpDouble(baseWidth, collapsedTotalWidth, t)!;

    const double circleSize = 54.0;
    final double rowHeight = _measuredRowHeight;
    final double activeSubHeight =
        hasVisibleSub ? _measuredSubHeight * subFactor : 0.0;
    final double expandedHeight = activeSubHeight + rowHeight;
    final double totalHeight = lerpDouble(expandedHeight, circleSize, t)!;
    final double gap = 8.0 * t;

    final double leftWidth = lerpDouble(currentWidth, circleSize, t)!;
    final double leftHeight = lerpDouble(expandedHeight, circleSize, t)!;

    final double subLeft = lerpDouble(10, circleSize + gap, t)!;
    final double subRight = lerpDouble(
      10,
      hasRightItem ? circleSize + gap : 10,
      t,
    )!;
    final double subBottom = lerpDouble(rowHeight + 4, 0, t)!;

    final double rightScale = lerpDouble(0.7, 1.0, t)!;
    final double rightOpacity = ((t - 0.15) / 0.85).clamp(0.0, 1.0);
    final double rowOpacity = (1.0 - t * 2.2).clamp(0.0, 1.0);
    final double circleIconOpacity = ((t - 0.25) / 0.75).clamp(0.0, 1.0);
    final bool showRight = rightItem != null && rightOpacity > 0.01;
    final bool showRow = rowOpacity > 0.01;
    final bool showCircleIcon = circleIconOpacity > 0.01;

    return Padding(
      padding: EdgeInsets.only(
        left: margin.left * (1.0 - t),
        right: margin.right * (1.0 - t),
        bottom: margin.bottom,
        top: margin.top,
      ),
      child: SizedBox(
        width: currentWidth,
        height: totalHeight,
        child: BackdropGroup(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                key: const ValueKey('morph_left_surface'),
                left: 0,
                bottom: 0,
                width: leftWidth,
                height: leftHeight,
                child: _buildSurfaceContainer(
                  context: context,
                  theme: theme,
                  settings: settings,
                  margin: EdgeInsets.zero,
                  grouped: true,
                  borderRadius: BorderRadius.lerp(
                    borderRadius,
                    BorderRadius.circular(circleSize / 2),
                    t,
                  )!,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Visibility(
                        key: const ValueKey('morph_bottom_row'),
                        visible: showRow,
                        maintainState: true,
                        maintainAnimation: true,
                        maintainSize: true,
                        child: IgnorePointer(
                          ignoring: !showRow,
                          child: Opacity(
                            opacity: rowOpacity,
                            child: OverflowBox(
                              alignment: Alignment.bottomLeft,
                              minWidth: baseWidth,
                              maxWidth: baseWidth,
                              minHeight: 0,
                              maxHeight: double.infinity,
                              child: mobileRow,
                            ),
                          ),
                        ),
                      ),
                      Visibility(
                        key: const ValueKey('morph_collapsed_icon'),
                        visible: showCircleIcon,
                        maintainState: true,
                        maintainAnimation: true,
                        maintainSize: true,
                        child: IgnorePointer(
                          ignoring: !showCircleIcon,
                          child: Opacity(
                            opacity: circleIconOpacity,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  widget.props.collapseController?.expand();
                                },
                                borderRadius:
                                    BorderRadius.circular(circleSize / 2),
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
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (rightItem != null)
                Positioned(
                  key: const ValueKey('morph_right_circle'),
                  right: 0,
                  bottom: 0,
                  width: circleSize,
                  height: circleSize,
                  child: Visibility(
                    visible: showRight,
                    maintainState: true,
                    maintainAnimation: true,
                    maintainSize: true,
                    child: IgnorePointer(
                      ignoring: !showRight,
                      child: Transform.scale(
                        scale: rightScale,
                        child: _buildSurfaceContainer(
                          context: context,
                          theme: theme,
                          settings: settings,
                          margin: EdgeInsets.zero,
                          grouped: true,
                          surfaceOpacity: rightOpacity,
                          borderRadius: BorderRadius.circular(circleSize / 2),
                          child: Opacity(
                            opacity: rightOpacity,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  rightItem.onTap(rightIndex);
                                },
                                borderRadius:
                                    BorderRadius.circular(circleSize / 2),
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
                    ),
                  ),
                ),
              Positioned(
                key: const ValueKey('morph_sub_content'),
                left: subLeft,
                right: subRight,
                bottom: subBottom,
                child: Visibility(
                  visible: hasVisibleSub,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainSize: true,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: subFactor,
                      child: NotificationListener<SizeChangedLayoutNotification>(
                        onNotification: (_) {
                          _scheduleHeightMeasurement();
                          return false;
                        },
                        child: SizeChangedLayoutNotifier(
                          child: KeyedSubtree(
                            key: _subMeasureKey,
                            child: NavBarCollapseScope(
                              progress: t,
                              child: subContent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveSubContent(ThemeData theme) {
    final item = _currentItem;
    if (item == null) return const SizedBox.shrink();
    if (item.subWidget != null) {
      return item.subWidget!;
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
