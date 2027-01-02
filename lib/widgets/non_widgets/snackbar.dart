import 'dart:io';
import 'dart:math' as math;

import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

import 'package:anymex/utils/theme_extensions.dart';
OverlayEntry? _currentSnackBar;

void _removeSnackBarEntry(OverlayEntry entry) {
  if (identical(_currentSnackBar, entry)) {
    _currentSnackBar = null;
  }
  if (entry.mounted) {
    entry.remove();
  }
}

void snackBar(
  String message, {
  int duration = 2000,
  String? title,
  Color? backgroundColor,
  SnackPosition? snackPosition,
  int? maxLines = 2,
  IconData? icon,
  Color? iconColor,
  bool showCloseButton = false,
  bool showDurationAnimation = true,
  VoidCallback? onTap,
}) {
  HapticFeedback.mediumImpact();
  final navigatorContext = Get.key.currentContext ?? Get.context;
  final theme = navigatorContext != null
      ? Theme.of(navigatorContext)
      : ThemeData.fallback();

  final overlayContext = Get.overlayContext;
  final overlayState = Get.key.currentState?.overlay ??
      (overlayContext != null
          ? Overlay.maybeOf(overlayContext, rootOverlay: true)
          : null) ??
      (navigatorContext != null
          ? Overlay.maybeOf(navigatorContext, rootOverlay: true)
          : null);

  if (overlayState == null) {
    final messenger = navigatorContext != null
        ? ScaffoldMessenger.maybeOf(navigatorContext)
        : null;
    if (messenger != null) {
      final fallbackMessage =
          title == null || title.isEmpty ? message : '$title: $message';
      messenger.showSnackBar(
        SnackBar(
          content: AnymeXText(fallbackMessage),
          duration: Duration(milliseconds: duration),
        ),
      );
    } else {
      debugPrint('[snackBar] Overlay unavailable. Message dropped: $message');
    }
    return;
  }

  final activeEntry = _currentSnackBar;
  if (activeEntry != null) {
    _removeSnackBarEntry(activeEntry);
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _SnackBarWidget(
      message: message,
      title: title,
      backgroundColor: backgroundColor,
      position: snackPosition ??
          getResponsiveValue(context,
              mobileValue: SnackPosition.BOTTOM,
              desktopValue: SnackPosition.TOP),
      maxLines: maxLines,
      icon: icon,
      iconColor: iconColor,
      showCloseButton: showCloseButton,
      showDurationAnimation: showDurationAnimation,
      duration: Duration(milliseconds: duration),
      theme: theme,
      onDismiss: () {
        _removeSnackBarEntry(entry);
      },
      onTap: onTap,
    ),
  );
  _currentSnackBar = entry;

  overlayState.insert(entry);
}

class _SnackBarWidget extends StatefulWidget {
  const _SnackBarWidget({
    required this.message,
    this.title,
    this.backgroundColor,
    required this.position,
    this.maxLines,
    this.icon,
    this.iconColor,
    required this.showCloseButton,
    required this.showDurationAnimation,
    required this.duration,
    required this.theme,
    required this.onDismiss,
    this.onTap,
  });

  final String message;
  final String? title;
  final Color? backgroundColor;
  final SnackPosition position;
  final int? maxLines;
  final IconData? icon;
  final Color? iconColor;
  final bool showCloseButton;
  final bool showDurationAnimation;
  final Duration duration;
  final ThemeData theme;
  final VoidCallback onDismiss;
  final VoidCallback? onTap;

  @override
  State<_SnackBarWidget> createState() => _SnackBarWidgetState();
}

class _SnackBarWidgetState extends State<_SnackBarWidget>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _progressController;

  late final Animation<double> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _progressAnimation;

  double _dragOffset = 0.0;
  bool _isDragging = false;
  bool _hasDismissed = false;

  @override
  void initState() {
    super.initState();

    _entryController = AnimationController(
      duration: const Duration(milliseconds: 380),
      vsync: this,
    );

    _progressController = AnimationController(
      duration: widget.duration,
      vsync: this,
    );

    final entryCurve = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInQuart,
    );

    _slideAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(entryCurve);
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
        reverseCurve: const Interval(0.4, 1.0, curve: Curves.easeIn),
      ),
    );

    _progressAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _progressController, curve: Curves.linear),
    );

    _entryController.forward();

    if (widget.showDurationAnimation) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _progressController.forward();
      });
    }

    Future.delayed(
      widget.duration + const Duration(milliseconds: 400),
      () {
        if (mounted) _dismiss();
      },
    );
  }

  void _dismiss() {
    if (_hasDismissed) return;
    _hasDismissed = true;
    _entryController.reverse().then((_) {
      if (mounted) widget.onDismiss();
    });
  }

  void _dismissWithSwipe(double direction) {
    if (!mounted || _hasDismissed) return;
    _hasDismissed = true;
    final screenWidth = MediaQuery.sizeOf(context).width;

    setState(() {
      _dragOffset = direction >= 0 ? screenWidth * 1.5 : -screenWidth * 1.5;
    });
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _entryController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  bool get _isTop => widget.position == SnackPosition.TOP;
  Color get _accentColor =>
      widget.iconColor ?? widget.theme.colorScheme.primary;
  Color get _bgColor =>
      widget.backgroundColor ?? widget.theme.colorScheme.surfaceContainerHigh;

  double get _swipeFadeOpacity {
    if (_dragOffset == 0.0) return 1.0;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final ratio = (_dragOffset.abs() / (screenWidth * 0.45)).clamp(0.0, 1.0);
    return 1.0 - ratio;
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final w = MediaQuery.sizeOf(context).width;
    final maxWidth =
        getResponsiveSize(context, mobileSize: w - 32.0, desktopSize: w * 0.38);

    final windowsTopOffset = (_isTop && Platform.isWindows) ? 40.0 : 0.0;

    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _entryController,
        builder: (ctx, _) {
          final slide = _slideAnimation.value;
          return IgnorePointer(
            ignoring: false,
            child: Align(
              alignment: _isTop ? Alignment.topCenter : Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(
                  top: _isTop ? topPad + 16 + windowsTopOffset : 0,
                  bottom: _isTop ? 0 : bottomPad + 24,
                  left: 16,
                  right: 16,
                ),
                child: AnimatedContainer(
                  duration: _isDragging
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(
                    _dragOffset,
                    _isTop ? -60 * slide : 60 * slide,
                    0,
                  ),
                  child: Opacity(
                    opacity: (_fadeAnimation.value * _swipeFadeOpacity)
                        .clamp(0.0, 1.0),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: _buildCard(ctx),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    final cs = widget.theme.colorScheme;

    return GestureDetector(
      onTap: () {
        if (widget.onTap != null) {
          widget.onTap!();
        }
        _dismiss();
      },
      onHorizontalDragStart: (_) {
        _isDragging = true;
        _progressController.stop();
      },
      onHorizontalDragUpdate: (details) {
        setState(() {
          _dragOffset += details.delta.dx;
        });
      },
      onHorizontalDragEnd: (details) {
        _isDragging = false;
        final velocity = details.velocity.pixelsPerSecond.dx;
        const threshold = 80.0;

        if (_dragOffset.abs() > threshold || velocity.abs() > 400) {
          final direction = velocity.abs() > 400 ? velocity : _dragOffset;
          _dismissWithSwipe(direction);
        } else {
          setState(() => _dragOffset = 0.0);
          if (widget.showDurationAnimation) _progressController.forward();
        }
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cs.outline.opaque(0.1, iReallyMeanIt: true),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.opaque(0.12, iReallyMeanIt: true),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: _accentColor.opaque(0.06, iReallyMeanIt: true),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildBody(cs),
                if (widget.showDurationAnimation) _buildTimerBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            _IconBubble(
              icon: widget.icon!,
              color: _accentColor,
              bgColor: _accentColor.opaque(0.12, iReallyMeanIt: true),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.title != null) ...[
                  AnymeXText(
                    widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: widget.theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                AnymeXText(
                  widget.message,
                  maxLines: widget.maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: widget.theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurface
                        .opaque(widget.title != null ? 0.65 : 0.85, iReallyMeanIt: true),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (widget.showCloseButton) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: _dismiss,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: cs.onSurface.opaque(0.07, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: cs.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            ),
          ] else ...[
            const SizedBox(width: 10),
            if (widget.showDurationAnimation)
              AnimatedBuilder(
                animation: _progressAnimation,
                builder: (_, __) => _ArcTimer(
                  progress: _progressAnimation.value,
                  color: _accentColor,
                  size: 26,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimerBar() {
    return AnimatedBuilder(
      animation: _progressAnimation,
      builder: (_, __) {
        return SizedBox(
          height: 3,
          child: Stack(
            children: [
              Container(color: _accentColor.opaque(0.08, iReallyMeanIt: true)),
              FractionallySizedBox(
                widthFactor: _progressAnimation.value,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _accentColor.opaque(0.9, iReallyMeanIt: true),
                        _accentColor.opaque(0.4, iReallyMeanIt: true),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble({
    required this.icon,
    required this.color,
    required this.bgColor,
  });

  final IconData icon;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class _ArcTimer extends StatelessWidget {
  const _ArcTimer({
    required this.progress,
    required this.color,
    required this.size,
  });

  final double progress;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ArcTimerPainter(progress: progress, color: color),
      ),
    );
  }
}

class _ArcTimerPainter extends CustomPainter {
  const _ArcTimerPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 2.5;

    final trackPaint = Paint()
      ..color = color.opaque(0.12, iReallyMeanIt: true)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arcPaint,
      );
    }

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final dotAngle = -math.pi / 2 + (2 * math.pi * progress);
    final dotX = center.dx + radius * math.cos(dotAngle);
    final dotY = center.dy + radius * math.sin(dotAngle);
    canvas.drawCircle(Offset(dotX, dotY), 2.8, dotPaint);
  }

  @override
  bool shouldRepaint(_ArcTimerPainter old) => old.progress != progress;
}

void successSnackBar(
  String message, {
  String? title,
  int duration = 2500,
  bool showDurationAnimation = true,
}) {
  snackBar(
    message,
    title: title,
    duration: duration,
    icon: Icons.check_circle_outline_rounded,
    iconColor: const Color(0xFF4CAF50),
    showDurationAnimation: showDurationAnimation,
  );
}

void errorSnackBar(
  String message, {
  String? title,
  int duration = 4000,
  bool showDurationAnimation = true,
}) {
  snackBar(
    message,
    title: title,
    duration: duration,
    icon: Icons.error_outline_rounded,
    iconColor: const Color(0xFFEF5350),
    showCloseButton: true,
    showDurationAnimation: showDurationAnimation,
  );
}

void infoSnackBar(
  String message, {
  String? title,
  int duration = 2500,
  bool showDurationAnimation = true,
  VoidCallback? onTap,
}) {
  snackBar(
    message,
    title: title,
    duration: duration,
    icon: Icons.info_outline_rounded,
    iconColor: const Color(0xFF42A5F5),
    showDurationAnimation: showDurationAnimation,
    onTap: onTap,
  );
}

void warningSnackBar(
  String message, {
  String? title,
  int duration = 3000,
  bool showDurationAnimation = true,
}) {
  snackBar(
    message,
    title: title,
    duration: duration,
    icon: Icons.warning_amber_rounded,
    iconColor: const Color(0xFFFFB74D),
    showDurationAnimation: showDurationAnimation,
  );
}
