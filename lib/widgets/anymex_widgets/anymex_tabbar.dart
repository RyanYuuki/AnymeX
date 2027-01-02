import 'dart:math' as math;

import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AnymeXTabBarTheme { shapeMorph, expandingCapsule }

enum AnymeXTabBarSize { s, m, l }

typedef _TabPalette = ({
  Color active,
  Color onActive,
  Color inactive,
  Color onInactive,
});

class AnymeXTabBar extends StatelessWidget {
  final List<String> selectTabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final AnymeXTabBarTheme theme;
  final AnymeXTabBarSize size;
  final double? height;
  final double? width;
  final Axis direction;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? activeTextColor;
  final Color? inactiveTextColor;
  final List<IconData?>? icons;
  final List<Widget Function(Color color, double size)?>? iconBuilders;
  final double? minTabWidth;

  const AnymeXTabBar({
    super.key,
    required this.selectTabs,
    required this.selectedIndex,
    required this.onTabSelected,
    this.theme = AnymeXTabBarTheme.expandingCapsule,
    this.size = AnymeXTabBarSize.m,
    this.height,
    this.width,
    this.direction = Axis.horizontal,
    this.activeColor,
    this.inactiveColor,
    this.activeTextColor,
    this.inactiveTextColor,
    this.icons,
    this.iconBuilders,
    this.minTabWidth,
  });

  bool get _isMorph => theme == AnymeXTabBarTheme.shapeMorph;

  double get _scale => switch (size) {
        AnymeXTabBarSize.s => 0.68,
        AnymeXTabBarSize.m => _isMorph ? 0.95 : 0.78,
        AnymeXTabBarSize.l => _isMorph ? 1.05 : 0.92,
      };

  double get _fontSize => switch (size) {
        AnymeXTabBarSize.s => 10.5,
        AnymeXTabBarSize.m => _isMorph ? 12.5 : 11.5,
        AnymeXTabBarSize.l => 13.0,
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final total = selectTabs.length;
    final palette = (
      active: activeColor ?? colors.secondary,
      onActive: activeTextColor ?? colors.onSecondary,
      inactive:
          inactiveColor ?? colors.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
      onInactive: inactiveTextColor ?? colors.onSurfaceVariant,
    );

    if (direction == Axis.vertical) {
      return _buildVerticalBar(context, palette);
    }

    Widget buildBar(double width) {
      final gap = (_isMorph ? 5.0 : 6.0) * _scale;
      return Container(
        height: height ?? (_isMorph ? 52 : 46) * _scale,
        width: width,
        padding: _isMorph ? EdgeInsets.all(5 * _scale) : EdgeInsets.zero,
        decoration: _isMorph
            ? BoxDecoration(
                color: palette.inactive,
                borderRadius: BorderRadius.circular(32 * _scale),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) SizedBox(width: gap),
              _buildTab(context, i, palette),
            ],
          ],
        ),
      );
    }

    if (minTabWidth != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final naturalTabWidth = constraints.maxWidth / total;
          final tabWidth = math.max(naturalTabWidth, minTabWidth!);
          final contentWidth = tabWidth * total;
          final isScrollable = contentWidth > constraints.maxWidth + 1;
          var showLeftFade = false;
          var showRightFade = isScrollable;

          return StatefulBuilder(
            builder: (context, setFadeState) {
              final scrollView = NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.metrics.axis == Axis.horizontal) {
                    final nextLeft = notification.metrics.pixels > 4;
                    final nextRight = notification.metrics.pixels <
                        notification.metrics.maxScrollExtent - 4;
                    if (nextLeft != showLeftFade ||
                        nextRight != showRightFade) {
                      setFadeState(() {
                        showLeftFade = nextLeft;
                        showRightFade = nextRight;
                      });
                    }
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: buildBar(contentWidth),
                ),
              );

              if (!showLeftFade && !showRightFade) return scrollView;

              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => LinearGradient(
                  colors: [
                    showLeftFade ? Colors.transparent : Colors.white,
                    Colors.white,
                    Colors.white,
                    showRightFade ? Colors.transparent : Colors.white,
                  ],
                  stops: const [0.0, 0.08, 0.92, 1.0],
                ).createShader(bounds),
                child: scrollView,
              );
            },
          );
        },
      );
    }

    return buildBar(double.infinity);
  }

  Widget _buildVerticalBar(BuildContext context, _TabPalette palette) {
    final total = selectTabs.length;
    final railWidth = width ?? 76.0;
    final gap = 6.0 * _scale;
    return SizedBox(
      width: railWidth,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) SizedBox(height: gap),
              _buildVerticalTab(context, i, palette),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalTab(
    BuildContext context,
    int index,
    _TabPalette palette,
  ) {
    final selected = selectedIndex == index;
    final label = selectTabs[index];
    final icon = icons != null && index < icons!.length ? icons![index] : null;
    final iconBuilder = iconBuilders != null && index < iconBuilders!.length
        ? iconBuilders![index]
        : null;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 280);

    return Builder(
      builder: (tabContext) {
        void select() {
          if (selected) return;
          HapticFeedback.lightImpact();
          onTabSelected(index);
          Scrollable.ensureVisible(
            tabContext,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: 0.5,
          );
        }

        final fg = selected ? palette.onActive : palette.onInactive;
        final bg = selected ? palette.active : palette.inactive;
        final radius = BorderRadius.circular(selected ? 22 : 14);

        return Semantics(
          button: true,
          selected: selected,
          label: label,
          onTap: select,
          excludeSemantics: true,
          child: _buildPressable(
            onTap: select,
            enabled: true,
            child: AnimatedContainer(
              duration: animDuration,
              curve: const Cubic(0.3, 1.4, 0.5, 1),
              padding: EdgeInsets.symmetric(
                horizontal: 6,
                vertical: selected ? 14 : 10,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: radius,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (iconBuilder != null)
                    iconBuilder(fg, 18)
                  else if (icon != null)
                    Icon(icon, size: 18, color: fg),
                  AnimatedSize(
                    duration: animDuration,
                    curve: const Cubic(0.3, 1.4, 0.5, 1),
                    alignment: Alignment.topCenter,
                    child: selected
                        ? Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: AnimatedOpacity(
                              opacity: selected ? 1.0 : 0.0,
                              duration: animDuration,
                              curve: Curves.easeOut,
                              child: AnymeXText(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _animatedValue(
    BuildContext context, {
    required double value,
    required Duration duration,
    required Curve curve,
    required Widget Function(double value) builder,
  }) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: reduceMotion ? Duration.zero : duration,
      curve: curve,
      builder: (context, current, _) => builder(current),
    );
  }

  Widget _buildPressable({
    required VoidCallback onTap,
    required bool enabled,
    required Widget child,
  }) {
    bool pressed = false;
    return StatefulBuilder(
      builder: (context, setState) {
        void setPressed(bool value) {
          if (enabled) setState(() => pressed = value);
        }

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setPressed(true),
            onTapUp: (_) => setPressed(false),
            onTapCancel: () => setPressed(false),
            onTap: onTap,
            child: AnimatedScale(
              scale: pressed ? 0.94 : 1,
              duration: const Duration(milliseconds: 200),
              curve: const Cubic(0.3, 1.6, 0.5, 1),
              child: child,
            ),
          ),
        );
      },
    );
  }

  Widget _buildTab(BuildContext context, int index, _TabPalette palette) {
    final selected = selectedIndex == index;
    final label = selectTabs[index];
    final icon = icons != null && index < icons!.length ? icons![index] : null;
    final iconBuilder = iconBuilders != null && index < iconBuilders!.length
        ? iconBuilders![index]
        : null;

    return _animatedValue(
      context,
      value: selected ? (_isMorph ? 1.45 : 1.85) : 1.0,
      duration: Duration(milliseconds: _isMorph ? 450 : 350),
      curve: _isMorph ? const Cubic(0.3, 1.5, 0.5, 1) : Curves.ease,
      builder: (grow) => Expanded(
        flex: math.max(1, (grow * 1000).round()),
        child: Builder(
          builder: (tabContext) {
            void select() {
              if (selected) return;
              HapticFeedback.lightImpact();
              onTabSelected(index);
              Scrollable.ensureVisible(
                tabContext,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                alignment: 0.5,
              );
            }

            return Semantics(
              button: true,
              selected: selected,
              label: label,
              onTap: select,
              excludeSemantics: true,
              child: _buildPressable(
                onTap: select,
                enabled: _isMorph,
                child: _isMorph
                    ? _buildMorph(
                        context,
                        selected,
                        label,
                        icon,
                        iconBuilder,
                        palette,
                      )
                    : _buildCapsule(
                        context,
                        selected,
                        label,
                        icon,
                        iconBuilder,
                        palette,
                      ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMorph(
    BuildContext context,
    bool selected,
    String label,
    IconData? icon,
    Widget Function(Color color, double size)? iconBuilder,
    _TabPalette palette,
  ) {
    final accent = palette.active;
    final textColor = selected ? palette.onActive : palette.onInactive;
    final iconColor = selected ? accent : palette.onInactive;
    final hasIcon =
        iconBuilder != null || icon != null || _TabGlyph.supports(label);

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: selected ? accent : accent.opaque(0, iReallyMeanIt: true)),
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      builder: (context, color, child) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(26 * _scale),
        ),
        child: child,
      ),
      child: _content(
        radius: 26 * _scale,
        children: [
          if (hasIcon) ...[
            _animatedValue(
              context,
              value: (selected ? 40 : 22) * _scale,
              duration: const Duration(milliseconds: 350),
              curve: Curves.ease,
              builder: (badgeWidth) => SizedBox(
                width: badgeWidth,
                height: 40 * _scale,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: 40 * _scale,
                      height: 40 * _scale,
                      child: _buildShape(context, selected, palette.onActive),
                    ),
                    Center(
                      child: _icon(
                        label,
                        icon,
                        iconBuilder,
                        20 * _scale,
                        iconColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: 8 * _scale),
          ],
          AnymeXText(
            label,
            maxLines: 1,
            size: _fontSize,
            variant: selected ? TextVariant.bold : TextVariant.regular,
            color: textColor,
          ),
        ],
      ),
    );
  }

  Widget _buildShape(BuildContext context, bool selected, Color color) {
    return AnimatedOpacity(
      opacity: selected ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      child: _animatedValue(
        context,
        value: selected ? 1 : 0,
        duration: const Duration(milliseconds: 600),
        curve: const Cubic(0.3, 1.4, 0.5, 1),
        builder: (t) => Transform.rotate(
          angle: t * math.pi / 2,
          child: Transform.scale(
            scale: 0.4 + 0.6 * t,
            child: CustomPaint(
              size: Size.square(40 * _scale),
              painter: _ScallopPainter(color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCapsule(
    BuildContext context,
    bool selected,
    String label,
    IconData? icon,
    Widget Function(Color color, double size)? iconBuilder,
    _TabPalette palette,
  ) {
    final background = selected ? palette.active : palette.inactive;
    final foreground = selected ? palette.onActive : palette.onInactive;
    final hasIcon =
        iconBuilder != null || icon != null || _TabGlyph.supports(label);

    return _animatedValue(
      context,
      value: (selected ? 24 : 16) * _scale,
      duration: const Duration(milliseconds: 350),
      curve: Curves.ease,
      builder: (radius) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: background),
        duration: const Duration(milliseconds: 250),
        curve: Curves.ease,
        builder: (context, color, child) => DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
        child: _content(
          radius: radius,
          children: [
            if (hasIcon)
              _icon(label, icon, iconBuilder, 19 * _scale, foreground),
            _animatedValue(
              context,
              value: selected || !hasIcon ? 1 : 0,
              duration: const Duration(milliseconds: 350),
              curve: Curves.ease,
              builder: (t) => Padding(
                padding: EdgeInsets.only(left: hasIcon ? 8 * _scale * t : 0),
                child: ClipRect(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 180 * _scale * t),
                    child: AnymeXText(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      size: _fontSize,
                      variant: TextVariant.semiBold,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content({required double radius, required List<Widget> children}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: OverflowBox(
        minWidth: 0,
        maxWidth: double.infinity,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _icon(
    String label,
    IconData? icon,
    Widget Function(Color color, double size)? iconBuilder,
    double size,
    Color color,
  ) {
    if (iconBuilder != null) {
      return iconBuilder(color, size);
    }
    if (_TabGlyph.supports(label)) {
      return CustomPaint(
        size: Size.square(size),
        painter: _TabGlyph(label.toLowerCase(), color),
      );
    }
    return Icon(icon, size: size, color: color);
  }
}

class _ScallopPainter extends CustomPainter {
  final Color color;

  const _ScallopPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;

    canvas.scale(size.width / 40);
    canvas.translate(20, 20);
    canvas.drawCircle(Offset.zero, 15, paint);

    const petals = [
      Offset(13, 0),
      Offset(-13, 0),
      Offset(0, 13),
      Offset(0, -13),
      Offset(9.2, 9.2),
      Offset(-9.2, 9.2),
      Offset(9.2, -9.2),
      Offset(-9.2, -9.2),
    ];

    for (final petal in petals) {
      canvas.drawCircle(petal, 6, paint);
    }
  }

  @override
  bool shouldRepaint(_ScallopPainter oldDelegate) => oldDelegate.color != color;
}

class _TabGlyph extends CustomPainter {
  final String name;
  final Color color;

  const _TabGlyph(this.name, this.color);

  static bool supports(String label) =>
      const {'anime', 'manga', 'novel'}.contains(label.toLowerCase());

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    const corner = Radius.circular(2);

    switch (name) {
      case 'anime':
        path
          ..addRect(const Rect.fromLTWH(3, 9, 18, 11))
          ..moveTo(3, 9)
          ..lineTo(4, 4)
          ..lineTo(20, 4)
          ..lineTo(21, 9)
          ..moveTo(9, 4)
          ..lineTo(7, 9)
          ..moveTo(15, 4)
          ..lineTo(13, 9);
        break;
      case 'manga':
        path
          ..moveTo(12, 6)
          ..cubicTo(10, 4, 6, 4, 3, 5)
          ..lineTo(3, 19)
          ..cubicTo(6, 18, 10, 18, 12, 20)
          ..cubicTo(14, 18, 18, 18, 21, 19)
          ..lineTo(21, 5)
          ..cubicTo(18, 4, 14, 4, 12, 6)
          ..close()
          ..moveTo(12, 6)
          ..lineTo(12, 20);
        break;
      case 'novel':
        path
          ..moveTo(6, 3)
          ..lineTo(19, 3)
          ..lineTo(19, 21)
          ..lineTo(6, 21)
          ..arcToPoint(const Offset(4, 19), radius: corner)
          ..lineTo(4, 5)
          ..arcToPoint(const Offset(6, 3), radius: corner)
          ..close()
          ..moveTo(4, 19)
          ..arcToPoint(const Offset(6, 17), radius: corner)
          ..lineTo(19, 17)
          ..moveTo(11, 3)
          ..lineTo(11, 11)
          ..lineTo(13.5, 9)
          ..lineTo(16, 11)
          ..lineTo(16, 3);
        break;
    }

    canvas.scale(size.width / 24);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TabGlyph oldDelegate) =>
      oldDelegate.name != name || oldDelegate.color != color;
}
