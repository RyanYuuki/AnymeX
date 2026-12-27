import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:ui';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';

class AnymeXSheetRow {
  final String label;
  final Widget? labelTrailing;
  final String? value;
  final Widget? valueWidget;
  final Color? labelColor;
  final Color? valueColor;

  const AnymeXSheetRow({
    required this.label,
    this.labelTrailing,
    this.value,
    this.valueWidget,
    this.labelColor,
    this.valueColor,
  });
}

class AnymeXSheetFooterCard {
  final String overline;
  final String title;
  final Widget? trailing;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const AnymeXSheetFooterCard({
    required this.overline,
    required this.title,
    this.trailing,
    this.backgroundColor,
    this.onTap,
  });
}

class AnymeXSheet extends StatefulWidget {
  final Widget? headerIcon;
  final String? heroTitle;
  final String? heroSubtitle;
  final String? title;
  final String? message;
  final Widget? contentWidget;
  final Widget? customWidget;
  final List<AnymeXSheetRow> rows;
  final AnymeXSheetFooterCard? footerCard;
  final String? primaryButtonText;
  final VoidCallback? onPrimaryPressed;
  final bool isPrimaryLoading;
  final Color? primaryButtonColor;
  final Color? primaryButtonTextColor;
  final String? disclaimerText;
  final Color? backgroundColor;
  final bool showDragHandle;
  final bool enableDrag;
  final double borderRadius;

  const AnymeXSheet({
    super.key,
    this.headerIcon,
    this.heroTitle,
    this.heroSubtitle,
    this.title,
    this.message,
    this.contentWidget,
    this.customWidget,
    this.rows = const [],
    this.footerCard,
    this.primaryButtonText,
    this.onPrimaryPressed,
    this.isPrimaryLoading = false,
    this.primaryButtonColor,
    this.primaryButtonTextColor,
    this.disclaimerText,
    this.backgroundColor,
    this.showDragHandle = false,
    this.enableDrag = true,
    this.borderRadius = 32.0,
  });

  static Future<T?> custom<T>(
    Widget widget,
    BuildContext context, {
    bool showDragHandle = false,
    double borderRadius = 32.0,
    bool useRootNavigator = true,
  }) =>
      AnymeXSheet(
        customWidget: widget,
        showDragHandle: showDragHandle,
        borderRadius: borderRadius,
      ).show<T>(context, useRootNavigator: useRootNavigator);

  Future<T?> show<T>(
    BuildContext context, {
    bool isDismissible = true,
    bool enableDrag = true,
    bool useRootNavigator = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      showDragHandle: false,
      useRootNavigator: useRootNavigator,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      // AnymeX handles drag dismissal itself. Disable the route's competing
      // drag recognizer so both handlers cannot move the sheet at once.
      enableDrag: false,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 400),
        reverseDuration: Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (context) => AnymeXSheet(
        headerIcon: headerIcon,
        heroTitle: heroTitle,
        heroSubtitle: heroSubtitle,
        title: title,
        message: message,
        contentWidget: contentWidget,
        customWidget: customWidget,
        rows: rows,
        footerCard: footerCard,
        primaryButtonText: primaryButtonText,
        onPrimaryPressed: onPrimaryPressed,
        isPrimaryLoading: isPrimaryLoading,
        primaryButtonColor: primaryButtonColor,
        primaryButtonTextColor: primaryButtonTextColor,
        disclaimerText: disclaimerText,
        backgroundColor: backgroundColor,
        showDragHandle: showDragHandle,
        enableDrag: enableDrag,
        borderRadius: borderRadius,
      ),
    );
  }

  @override
  State<AnymeXSheet> createState() => _AnymeXSheetState();
}

class _AnymeXSheetState extends State<AnymeXSheet> {
  Animation<double>? _routeAnimation;
  bool _isRouteAnimating = false;
  bool _isLayoutMoving = false;
  double? _lastBottomInset;
  Size? _lastScreenSize;
  Timer? _layoutSettleTimer;
  double _dragDismissOffset = 0.0;
  bool _isDismissing = false;
  bool _isPointerDown = false;

  void _handleDragRelease() {
    _isPointerDown = false;
    if (!widget.enableDrag) return;
    if (_isDismissing) return;
    if (_dragDismissOffset > 70.0) {
      _isDismissing = true;
      Navigator.of(context).maybePop();
    } else if (_dragDismissOffset > 0 && mounted) {
      setState(() => _dragDismissOffset = 0.0);
    }
  }

  bool get _isMoving => _isRouteAnimating || _isLayoutMoving;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final routeAnim = ModalRoute.of(context)?.animation;
    if (routeAnim != _routeAnimation) {
      _routeAnimation?.removeStatusListener(_onRouteStatusChanged);
      _routeAnimation = routeAnim;
      if (routeAnim != null) {
        _isRouteAnimating =
            routeAnim.status == AnimationStatus.forward ||
            routeAnim.status == AnimationStatus.reverse;
        routeAnim.addStatusListener(_onRouteStatusChanged);
      } else {
        _isRouteAnimating = false;
      }
    }

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenSize = MediaQuery.sizeOf(context);
    if ((_lastBottomInset != null && _lastBottomInset != bottomInset) ||
        (_lastScreenSize != null && _lastScreenSize != screenSize)) {
      _markLayoutMoving();
    }
    _lastBottomInset = bottomInset;
    _lastScreenSize = screenSize;
  }

  void _onRouteStatusChanged(AnimationStatus status) {
    final animating =
        status == AnimationStatus.forward || status == AnimationStatus.reverse;
    if (animating != _isRouteAnimating && mounted) {
      setState(() => _isRouteAnimating = animating);
    }
  }

  void _markLayoutMoving() {
    _layoutSettleTimer?.cancel();
    if (!_isLayoutMoving && mounted) {
      setState(() => _isLayoutMoving = true);
    }
    _layoutSettleTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && _isLayoutMoving) {
        setState(() => _isLayoutMoving = false);
      }
    });
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatusChanged);
    _layoutSettleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final immediateBlur = UISettingsKeys.immediateBlur.get<bool>(false);
    final sheetBlurEnabled = UISettingsKeys.sheetBlurEnabled.get<bool>(false);
    final sheetBlurAmount = UISettingsKeys.sheetBlurAmount.get<double>(20.0);
    final enableBlur =
        (immediateBlur || !_isMoving) && sheetBlurEnabled && sheetBlurAmount > 0;

    final baseBg = widget.backgroundColor ?? colors.surface;
    final sheetBg = enableBlur ? baseBg.withValues(alpha: 0.72) : baseBg;
    final primaryTextColor = colors.onSurface;
    final secondaryTextColor =
        colors.onSurface.opaque(0.6, iReallyMeanIt: true);
    final cardBg = colors.surfaceContainer;
    final buttonBg = widget.primaryButtonColor ?? colors.primary;
    final buttonFg = widget.primaryButtonTextColor ?? colors.onPrimary;

    final scrollContent = Listener(
      onPointerDown: (_) {
        if (widget.enableDrag) _isPointerDown = true;
      },
      onPointerUp: (_) => _handleDragRelease(),
      onPointerCancel: (_) => _handleDragRelease(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (!widget.enableDrag ||
              _isDismissing ||
              notification.metrics.axis != Axis.vertical) {
            return false;
          }
          if (notification is ScrollUpdateNotification) {
            if (!_isPointerDown && notification.dragDetails == null) {
              return false;
            }
            if (notification.metrics.pixels <
                notification.metrics.minScrollExtent) {
              final pull = (notification.metrics.minScrollExtent -
                      notification.metrics.pixels)
                  .clamp(0.0, 400.0);
              if (pull != _dragDismissOffset && mounted) {
                setState(() => _dragDismissOffset = pull);
              }
            } else if (_dragDismissOffset > 0 && mounted) {
              setState(() => _dragDismissOffset = 0.0);
            }
          } else if (notification is OverscrollNotification) {
            if (!_isPointerDown && notification.dragDetails == null) {
              return false;
            }
            if (notification.overscroll < 0 &&
                notification.metrics.pixels <=
                    notification.metrics.minScrollExtent) {
              final next = (_dragDismissOffset - notification.overscroll)
                  .clamp(0.0, 400.0);
              if (next != _dragDismissOffset && mounted) {
                setState(() => _dragDismissOffset = next);
              }
            }
          } else if (notification is ScrollEndNotification) {
            _handleDragRelease();
          }
          return false;
        },
        child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, widget.showDragHandle ? 0 : 20, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
                if (widget.headerIcon != null) ...[
                  widget.headerIcon!,
                  const SizedBox(height: 12),
                ],
                if (widget.heroTitle != null &&
                    widget.heroTitle!.isNotEmpty) ...[
                  AnymeXText(
                    widget.heroTitle!,
                    size: 24,
                    variant: TextVariant.bold,
                    color: primaryTextColor,
                  ),
                ],
                if (widget.heroSubtitle != null &&
                    widget.heroSubtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  AnymeXText(
                    widget.heroSubtitle!,
                    size: 13,
                    variant: TextVariant.regular,
                    color: secondaryTextColor,
                  ),
                ],
                if (widget.title != null && widget.heroTitle == null) ...[
                  AnymeXText(
                    widget.title!,
                    size: 18,
                    variant: TextVariant.bold,
                    color: primaryTextColor,
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.customWidget != null) ...[
                  if (widget.heroTitle != null || widget.headerIcon != null)
                    const SizedBox(height: 16),
                  widget.customWidget!,
                ],
                if (widget.contentWidget != null) ...[
                  if (widget.heroTitle != null || widget.headerIcon != null)
                    const SizedBox(height: 16),
                  widget.contentWidget!,
                ],
                if (widget.message != null &&
                    widget.customWidget == null &&
                    widget.contentWidget == null) ...[
                  const SizedBox(height: 10),
                  AnymeXText(
                    widget.message!,
                    textAlign: TextAlign.center,
                    size: 14,
                    color: secondaryTextColor,
                  ),
                ],
                if (widget.rows.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  ...widget.rows.map((row) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          AnymeXText(
                            row.label,
                            size: 14,
                            color: row.labelColor ?? secondaryTextColor,
                          ),
                          if (row.labelTrailing != null) ...[
                            const SizedBox(width: 6),
                            row.labelTrailing!,
                          ],
                          const Spacer(),
                          if (row.valueWidget != null)
                            row.valueWidget!
                          else if (row.value != null)
                            AnymeXText(
                              row.value!,
                              size: 14,
                              variant: TextVariant.semiBold,
                              color: row.valueColor ?? primaryTextColor,
                            ),
                        ],
                      ),
                    );
                  }),
                ],
                if (widget.footerCard != null) ...[
                  const SizedBox(height: 14),
                  AnymexOnTap(
                    onTap: widget.footerCard!.onTap,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: widget.footerCard!.backgroundColor ?? cardBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnymeXText(
                                  widget.footerCard!.overline.toUpperCase(),
                                  size: 10,
                                  variant: TextVariant.bold,
                                  color: secondaryTextColor,
                                ),
                                const SizedBox(height: 4),
                                AnymeXText(
                                  widget.footerCard!.title,
                                  size: 14,
                                  variant: TextVariant.bold,
                                  color: primaryTextColor,
                                ),
                              ],
                            ),
                          ),
                          if (widget.footerCard!.trailing != null)
                            widget.footerCard!.trailing!,
                        ],
                      ),
                    ),
                  ),
                ],
                if (widget.primaryButtonText != null) ...[
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: widget.isPrimaryLoading
                          ? null
                          : widget.onPrimaryPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: buttonBg,
                        foregroundColor: buttonFg,
                        disabledBackgroundColor:
                            buttonBg.withValues(alpha: 0.6),
                        disabledForegroundColor:
                            buttonFg.withValues(alpha: 0.6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            widget.borderRadius.clamp(18.0, 36.0),
                          ),
                        ),
                      ),
                      child: widget.isPrimaryLoading
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: buttonFg,
                              ),
                            )
                          : AnymeXText(
                              widget.primaryButtonText!,
                              size: 16,
                              variant: TextVariant.bold,
                              color: buttonFg,
                            ),
                    ),
                  ),
                ],
                if (widget.disclaimerText != null &&
                    widget.disclaimerText!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: AnymeXText(
                      widget.disclaimerText!,
                      size: 12,
                      color: secondaryTextColor,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );

    final dragHandle = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        if (widget.enableDrag) _isPointerDown = true;
      },
      onVerticalDragUpdate: (details) {
        if (!widget.enableDrag) return;
        setState(() {
          _dragDismissOffset =
              (_dragDismissOffset + details.delta.dy).clamp(0.0, 400.0);
        });
      },
      onVerticalDragEnd: (details) {
        _isPointerDown = false;
        if (!widget.enableDrag) return;
        if (_dragDismissOffset > 70.0 || (details.primaryVelocity ?? 0) > 700) {
          _isDismissing = true;
          Navigator.of(context).maybePop();
        } else {
          setState(() => _dragDismissOffset = 0.0);
        }
      },
      onVerticalDragCancel: () {
        _isPointerDown = false;
        if (widget.enableDrag) {
          setState(() => _dragDismissOffset = 0.0);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 14),
        child: Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: secondaryTextColor.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
    );

    final sheetContent = widget.showDragHandle
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [dragHandle, Flexible(child: scrollContent)],
          )
        : scrollContent;

    return SafeArea(
      top: false,
      child: AnimatedPadding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: _dragDismissOffset),
          duration: _isPointerDown
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (context, offset, child) => Transform.translate(
            offset: Offset(0, offset),
            child: child,
          ),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height *
                  (Theme.of(context).platform == TargetPlatform.iOS
                      ? 0.90
                      : 0.88),
            ),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color: colors.outline.opaque(0.1, iReallyMeanIt: true),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                blurRadius: 30,
                offset: const Offset(0, 10),
                spreadRadius: -2,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (enableBlur)
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: sheetBlurAmount,
                      sigmaY: sheetBlurAmount,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              // Material between the decorated sheet container and its content
              // so ListTiles inside sheets paint ink splashes on this (nearest)
              // Material instead of being hidden behind the sheet background.
              Material(
                color: Colors.transparent,
                child: sheetContent,
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

Future<String?> showLoginMethodSheet({
  required BuildContext context,
  required String title,
  required String serviceName,
  bool showTokenOption = false,
}) {
  final colors = context.colors;
  final options = [
    (
      id: 'browser_internal',
      icon: Icons.open_in_new_rounded,
      title: context.l10n.internalBrowser,
      subtitle: context.l10n.loginInsideTheAppRecommended,
    ),
    (
      id: 'browser_external',
      icon: Icons.explore_outlined,
      title: context.l10n.externalBrowser,
      subtitle: context.l10n.loginUsingYourDefaultBrowser,
    ),
    if (showTokenOption)
      (
        id: 'token',
        icon: Icons.vpn_key_rounded,
        title: context.l10n.loginWithToken,
        subtitle: context.l10n.manuallyPasteOauthAccessToken,
      ),
  ];

  return AnymeXSheet(
    showDragHandle: true,
    headerIcon: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          Icons.login_rounded,
          size: 20,
          color: colors.primary,
        ),
      ),
    ),
    heroTitle: title,
    heroSubtitle: 'Select how you want to sign in to $serviceName',
    customWidget: Column(
      mainAxisSize: MainAxisSize.min,
      children: options.asMap().entries.map((entry) {
        final index = entry.key;
        final option = entry.value;
        final isFirst = index == 0;
        final isLast = index == options.length - 1;
        final radius = BorderRadius.vertical(
          top: Radius.circular(isFirst ? 16 : 4),
          bottom: Radius.circular(isLast ? 16 : 4),
        );

        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 2),
          child: AnymeXTile(
            style: TileStyle.modern,
            borderRadius: radius,
            backgroundColor:
                colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
            icon: option.icon,
            title: option.title,
            subtitle: option.subtitle,
            onTap: () => Navigator.pop(context, option.id),
          ),
        );
      }).toList(),
    ),
  ).show<String>(context);
}
