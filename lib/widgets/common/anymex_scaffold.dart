import 'dart:io';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_header.dart';
import 'package:flutter/gestures.dart';
import 'package:anymex/widgets/common/seasonal_effects_overlay.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shimmer/shimmer.dart';
import 'package:anymex/widgets/common/grain_texture.dart';

enum GradientVariant {
  subtle,
  softVignette,
  centerFocus,
  edgeFade,
  warmTone,
  coolTone,
  dynamicFlow,
  minimalDark,
}

class AnymeXScaffold extends StatelessWidget {
  final Widget? body;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final FloatingActionButtonAnimator? floatingActionButtonAnimator;
  final List<Widget>? persistentFooterButtons;
  final Widget? drawer;
  final DrawerCallback? onDrawerChanged;
  final Widget? endDrawer;
  final DrawerCallback? onEndDrawerChanged;
  final Widget? bottomNavigationBar;
  final Widget? bottomSheet;
  final Color? backgroundColor;
  final bool? resizeToAvoidBottomInset;
  final bool primary;
  final bool? extendBody;

  final DragStartBehavior drawerDragStartBehavior;
  final double? drawerEdgeDragWidth;
  final bool drawerEnableOpenDragGesture;
  final bool endDrawerEnableOpenDragGesture;
  final String? restorationId;

  final Alignment begin;
  final Alignment end;
  final String color;
  final bool disabled;
  final bool isTabScreen;
  final bool extendBehindTitleBar;
  final bool? isOled;

  final bool showHeader;
  final String? headerTitle;
  final String? headerSubtitle;
  final Widget? headerAction;
  final Widget? headerBottom;
  final double? headerBottomHeight;
  final bool headerEnableSearch;
  final TextEditingController? headerSearchController;
  final ValueChanged<String>? onHeaderSearchChanged;
  final ValueChanged<String>? onHeaderSearchSubmitted;
  final VoidCallback? onHeaderSearchClear;
  final String? headerSearchHint;

  const AnymeXScaffold({
    super.key,
    this.body,
    this.appBar,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.floatingActionButtonAnimator,
    this.persistentFooterButtons,
    this.extendBody,
    this.drawer,
    this.onDrawerChanged,
    this.endDrawer,
    this.onEndDrawerChanged,
    this.bottomNavigationBar,
    this.bottomSheet,
    this.backgroundColor,
    this.resizeToAvoidBottomInset,
    this.primary = true,
    this.drawerDragStartBehavior = DragStartBehavior.start,
    this.drawerEdgeDragWidth,
    this.drawerEnableOpenDragGesture = true,
    this.endDrawerEnableOpenDragGesture = true,
    this.restorationId,
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
    this.color = '',
    this.disabled = false,
    this.isTabScreen = false,
    this.extendBehindTitleBar = false,
    this.showHeader = false,
    this.headerTitle,
    this.headerSubtitle,
    this.headerAction,
    this.headerBottom,
    this.headerBottomHeight,
    this.headerEnableSearch = false,
    this.headerSearchController,
    this.onHeaderSearchChanged,
    this.onHeaderSearchSubmitted,
    this.onHeaderSearchClear,
    this.headerSearchHint,
    this.isOled,
  });

  static final Map<String, ColorScheme> _colorSchemeCache = {};

  // Existence of the liquid background file, checked once per path instead
  // of on every build: synchronous disk I/O on the UI thread causes jank.
  // A stale entry only matters if the file is deleted externally while the
  // app runs (Image.file then falls back to the container colour) — the
  // path is cleared at startup in main.dart.
  static final Map<String, bool> _liquidBgExistsCache = {};

  static bool _liquidBgExists(String path) {
    if (path.isEmpty) return false;
    return _liquidBgExistsCache.putIfAbsent(
        path, () => File(path).existsSync());
  }

  ColorScheme _getTheme(BuildContext context, Settings settings) {
    if (color.isEmpty || !settings.usePosterColor) {
      return context.colors;
    }
    final brightnessName = Theme.of(context).brightness.name;
    final key = '${color}_$brightnessName';
    return _colorSchemeCache.putIfAbsent(key, () {
      final parsedColor = _parseColor(color) ?? context.colors.primary;
      return ColorScheme.fromSeed(
        brightness: Theme.of(context).brightness,
        seedColor: parsedColor,
      );
    });
  }

  static Color? parseColor(String hex) => _parseColor(hex);

  static Color? _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '').trim();
      if (clean.length == 6) {
        return Color(int.parse('0xFF$clean'));
      } else if (clean.length == 8) {
        return Color(int.parse('0x$clean'));
      }
      final directInt = int.tryParse(clean);
      if (directInt != null) {
        return Color(directInt);
      }
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<Settings>();
    final isDesktop = Platform.isWindows;
    final isOled = this.isOled ?? Get.find<ThemeController>().isOled;

    final resolvedBody = showHeader
        ? _HeaderBodyShell(
            title: headerTitle ?? '',
            subtitle: headerSubtitle,
            action: headerAction,
            headerBottom: headerBottom,
            headerBottomHeight: headerBottomHeight,
            enableSearch: headerEnableSearch,
            searchController: headerSearchController,
            onSearchChanged: onHeaderSearchChanged,
            onSearchSubmitted: onHeaderSearchSubmitted,
            onSearchClear: onHeaderSearchClear,
            searchHint: headerSearchHint,
            child: body ?? const SizedBox.shrink(),
          )
        : body;

    final scaffold = Scaffold(
      appBar: appBar,
      body: resolvedBody,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: floatingActionButtonLocation,
      floatingActionButtonAnimator: floatingActionButtonAnimator,
      persistentFooterButtons: persistentFooterButtons,
      drawer: drawer,
      extendBody: extendBody ?? false,
      onDrawerChanged: onDrawerChanged,
      endDrawer: endDrawer,
      onEndDrawerChanged: onEndDrawerChanged,
      bottomNavigationBar: bottomNavigationBar,
      bottomSheet: bottomSheet,
      backgroundColor: backgroundColor ?? Colors.transparent,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      primary: primary,
      drawerDragStartBehavior: drawerDragStartBehavior,
      drawerEdgeDragWidth: drawerEdgeDragWidth,
      drawerEnableOpenDragGesture: drawerEnableOpenDragGesture,
      endDrawerEnableOpenDragGesture: endDrawerEnableOpenDragGesture,
      restorationId: restorationId,
    );

    final ch = scaffold;

    return Obx(() {
      settings.liquidBackgroundPath;
      settings.retainOriginalColor;
      settings.usePosterColor;
      final theme = _getTheme(context, settings);
      final themedCh = (color.isNotEmpty && settings.usePosterColor)
          ? Theme(
              data: Theme.of(context).copyWith(colorScheme: theme),
              child: ch,
            )
          : ch;

      final brightnessFactor = Get.find<ThemeController>().themeBrightness;
      final oledBg = ThemeController.applyBrightnessToColor(
        theme.brightness == Brightness.dark ? Colors.black : Colors.white,
        theme.brightness,
        brightnessFactor,
      );

      if (disabled) {
        return Container(
          color: isOled
              ? oledBg
              : isTabScreen
                  ? Colors.transparent
                  : theme.surface,
          child: themedCh,
        );
      }

      final liquidMode = settings.liquidMode;

      Widget content;
      if (liquidMode) {
        content = _buildLiquidMode(
          context: context,
          theme: theme,
          isOled: isOled,
          brightnessFactor: brightnessFactor,
          child: themedCh,
        );
      } else {
        content = Stack(
          children: [
            Positioned.fill(
              child: Container(
                color: isOled ? oledBg : theme.surface,
              ),
            ),
            if (!settings.disableGradient && !isOled)
              Positioned.fill(
                child: _buildLightweightGlow(
                  theme: theme,
                  begin: begin,
                  end: end,
                ),
              ),
            const Positioned.fill(
              child: SeasonalEffectsOverlay(),
            ),
            themedCh,
          ],
        );
      }

      final useGrain = settings.useGrainTexture;
      final intensity = settings.grainIntensity;

      return Stack(
        children: [
          content,
          if (useGrain && intensity > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: GrainTexture(
                  color: Colors.black,
                  opacity: intensity,
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildLiquidMode({
    required BuildContext context,
    required ColorScheme theme,
    required bool isOled,
    required double brightnessFactor,
    required Widget child,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final hasCustomBg =
        _liquidBgExists(settingsController.liquidBackgroundPath);
    final imagePath = hasCustomBg
        ? "file://${settingsController.liquidBackgroundPath}"
        : 'assets/images/bg_glass.png';

    final fallbackColor = isOled
        ? ThemeController.applyBrightnessToColor(
            isDark ? Colors.black : Colors.white,
            theme.brightness,
            brightnessFactor,
          )
        : theme.surface;

    final Color? tintColor = settingsController.retainOriginalColor
        ? null
        : theme.primary.withValues(alpha: isDark ? 0.6 : 0.35);

    Color? brightnessScrim;
    if ((brightnessFactor - 1.0).abs() >= 0.001) {
      if (isDark) {
        if (brightnessFactor < 1.0) {
          brightnessScrim = Colors.black.withValues(
            alpha: ((1.0 - brightnessFactor) / 0.5).clamp(0.0, 1.0) * 0.65,
          );
        } else {
          brightnessScrim = Colors.white.withValues(
            alpha: ((brightnessFactor - 1.0) / 0.5).clamp(0.0, 1.0) * 0.20,
          );
        }
      } else {
        if (brightnessFactor < 1.0) {
          brightnessScrim = Colors.black.withValues(
            alpha: ((1.0 - brightnessFactor) / 0.5).clamp(0.0, 1.0) * 0.30,
          );
        } else {
          brightnessScrim = Colors.white.withValues(
            alpha: ((brightnessFactor - 1.0) / 0.5).clamp(0.0, 1.0) * 0.55,
          );
        }
      }
    }

    Widget bgLayer = _buildCachedColorFilteredImage(
      context: context,
      imagePath: imagePath,
      color: isDark ? tintColor : (hasCustomBg ? tintColor : null),
    );

    if (!isDark && !hasCustomBg) {
      bgLayer = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          -1, 0, 0, 0, 255,
          0, -1, 0, 0, 255,
          0, 0, -1, 0, 255,
          0, 0, 0, 1, 0,
        ]),
        child: bgLayer,
      );
    }

    return Container(
      color: fallbackColor,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  bgLayer,
                  if (!isDark &&
                      !hasCustomBg &&
                      !settingsController.retainOriginalColor)
                    ColoredBox(
                      color: theme.primary.withValues(alpha: 0.14),
                    ),
                  if (!isDark)
                    ColoredBox(
                      color: theme.surface.withValues(
                        alpha: hasCustomBg ? 0.65 : 0.45,
                      ),
                    ),
                  if (brightnessScrim != null)
                    ColoredBox(color: brightnessScrim),
                ],
              ),
            ),
          ),
          const Positioned.fill(
            child: SeasonalEffectsOverlay(),
          ),
          child,
        ],
      ),
    );
  }

  Widget _buildGradientOverlay({
    required GradientVariant gradientVariant,
    required ColorScheme theme,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: _getGradient(gradientVariant, theme),
      ),
    );
  }

  Gradient _getGradient(GradientVariant variant, ColorScheme theme) {
    switch (variant) {
      case GradientVariant.subtle:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.surface.opaque(0.65),
            theme.surface.opaque(0.5),
            theme.primary.opaque(0.4),
            theme.surface.opaque(0.6),
          ],
          stops: const [0.0, 0.4, 0.7, 1.0],
        );

      case GradientVariant.softVignette:
        return RadialGradient(
          center: Alignment.center,
          radius: 1.2,
          colors: [
            theme.surface.opaque(0.2),
            theme.surface.opaque(0.35),
            theme.surface.opaque(0.5),
            theme.surface.opaque(0.6),
          ],
          stops: const [0.0, 0.4, 0.7, 1.0],
        );

      case GradientVariant.centerFocus:
        return RadialGradient(
          center: Alignment.center,
          radius: 0.8,
          colors: [
            theme.surface.opaque(0.15),
            theme.surface.opaque(0.3),
            theme.surface.opaque(0.45),
            theme.surface.opaque(0.55),
          ],
          stops: const [0.0, 0.35, 0.65, 1.0],
        );

      case GradientVariant.edgeFade:
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.surface.opaque(0.5),
            theme.surface.opaque(0.2),
            theme.surface.opaque(0.2),
            theme.surface.opaque(0.5),
          ],
          stops: const [0.0, 0.2, 0.8, 1.0],
        );

      case GradientVariant.warmTone:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.surface.opaque(0.4),
            Color.lerp(theme.surface, theme.primaryContainer, 0.1)!.opaque(0.3),
            Color.lerp(theme.surface, theme.secondaryContainer, 0.1)!
                .opaque(0.25),
            theme.surface.opaque(0.45),
          ],
          stops: const [0.0, 0.25, 0.75, 1.0],
        );

      case GradientVariant.coolTone:
        return LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            theme.surface.opaque(0.4),
            Color.lerp(theme.surface, theme.primaryContainer, 0.05)!
                .opaque(0.3),
            Color.lerp(theme.surface, theme.tertiaryContainer, 0.05)!
                .opaque(0.25),
            theme.surface.opaque(0.45),
          ],
          stops: const [0.0, 0.3, 0.7, 1.0],
        );

      case GradientVariant.dynamicFlow:
        return SweepGradient(
          center: Alignment.center,
          startAngle: 0,
          endAngle: 3.14159 * 2,
          colors: [
            theme.surface.opaque(0.4),
            theme.surface.opaque(0.25),
            theme.surface.opaque(0.35),
            theme.surface.opaque(0.3),
            theme.surface.opaque(0.4),
          ],
          stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
        );

      case GradientVariant.minimalDark:
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.surface.opaque(0.3),
            theme.surface.opaque(0.25),
            theme.surface.opaque(0.25),
            theme.surface.opaque(0.3),
          ],
          stops: const [0.0, 0.3, 0.7, 1.0],
        );
    }
  }

  Widget _buildCachedColorFilteredImage({
    required BuildContext context,
    required String imagePath,
    Color? color,
  }) {
    final isFile = imagePath.startsWith('file://');
    return isFile
        ? Image.file(
            File(imagePath.replaceFirst('file://', '')),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
            color: color,
            colorBlendMode: color != null ? BlendMode.color : null,
            gaplessPlayback: true,
          )
        : Image.asset(
            imagePath,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
            color: color,
            colorBlendMode: color != null ? BlendMode.color : null,
            gaplessPlayback: true,
          );
  }

  Widget _buildLightweightGlow({
    required ColorScheme theme,
    required Alignment begin,
    required Alignment end,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              theme.surface.withValues(alpha: isDark ? 0.3 : 0.0),
              theme.primary.withValues(alpha: isDark ? 0.4 : 0.14),
            ],
            begin: begin,
            end: end,
          ),
        ),
      ),
    );
  }
}

BoxShadow glowingShadow(BuildContext context) {
  final controller = Get.find<Settings>();
  if (controller.glowMultiplier == 0.0) {
    return const BoxShadow(color: Colors.transparent);
  } else {
    return BoxShadow(
      color: context.colors.primary.opaque(0.4, iReallyMeanIt: true),
      blurRadius: 50.0.multiplyBlur(),
      spreadRadius: 1.0.multiplyGlow(),
      offset: const Offset(-2.0, 0),
    );
  }
}

BoxShadow lightGlowingShadow(BuildContext context) {
  final controller = Get.find<Settings>();
  if (controller.glowMultiplier == 0.0) {
    return const BoxShadow(color: Colors.transparent);
  } else {
    return BoxShadow(
      color: context.colors.primary
          .opaque(Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.6),
      blurRadius: 59.0.multiplyBlur(),
      spreadRadius: 1.0.multiplyGlow(),
      offset: const Offset(-1.0, 0),
    );
  }
}

Shimmer placeHolderWidget(BuildContext context) {
  return Shimmer.fromColors(
    baseColor: context.colors.surfaceContainer,
    highlightColor: context.colors.primary,
    child: Container(
      width: 80,
      height: 80,
      color: context.colors.secondaryContainer,
    ),
  );
}

class AnymeXHeaderScope extends InheritedWidget {
  final double topPadding;

  const AnymeXHeaderScope({
    super.key,
    required this.topPadding,
    required super.child,
  });

  static double of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<AnymeXHeaderScope>()
            ?.topPadding ??
        0.0;
  }

  @override
  bool updateShouldNotify(AnymeXHeaderScope oldWidget) =>
      topPadding != oldWidget.topPadding;
}

class _HeaderBodyShell extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget? headerBottom;
  final double? headerBottomHeight;
  final bool enableSearch;
  final TextEditingController? searchController;
  final ValueChanged<String>? onSearchChanged;
  final ValueChanged<String>? onSearchSubmitted;
  final VoidCallback? onSearchClear;
  final String? searchHint;
  final Widget child;

  const _HeaderBodyShell({
    required this.title,
    this.subtitle,
    this.action,
    this.headerBottom,
    this.headerBottomHeight,
    this.enableSearch = false,
    this.searchController,
    this.onSearchChanged,
    this.onSearchSubmitted,
    this.onSearchClear,
    this.searchHint,
    required this.child,
  });

  @override
  State<_HeaderBodyShell> createState() => _HeaderBodyShellState();
}

class _HeaderBodyShellState extends State<_HeaderBodyShell> {
  final _headerKey = GlobalKey<AnymeXHeaderState>();
  final _isHeaderVisible = ValueNotifier<bool>(true);
  double _previousScrollOffset = 0;
  static const double _scrollThreshold = 50.0;

  void _handleScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;

    final currentOffset = metrics.pixels;

    if (currentOffset <= metrics.viewportDimension * 0.5) {
      if (!_isHeaderVisible.value) _isHeaderVisible.value = true;
      _previousScrollOffset = currentOffset;
      return;
    }

    if (currentOffset >= metrics.maxScrollExtent) return;

    if ((currentOffset - _previousScrollOffset).abs() > _scrollThreshold) {
      final shouldBeVisible = currentOffset < _previousScrollOffset;
      if (_isHeaderVisible.value != shouldBeVisible) {
        _isHeaderVisible.value = shouldBeVisible;
      }
      _previousScrollOffset = currentOffset;
    }
  }

  @override
  void dispose() {
    _isHeaderVisible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double headerContentHeight = widget.subtitle != null ? 80.0 : 64.0;
    final double bottomHeight = widget.headerBottom != null
        ? (widget.headerBottomHeight ?? 52.0)
        : 0.0;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final totalHeaderHeight =
        headerContentHeight + statusBarHeight + 24.0 + bottomHeight;

    final childWithPadding = AnymeXHeaderScope(
      topPadding: totalHeaderHeight,
      child: widget.child,
    );

    return SafeArea(
      top: false,
      bottom: false,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          _handleScrollNotification(n);
          return false;
        },
        child: ValueListenableBuilder<bool>(
          valueListenable: _isHeaderVisible,
          builder: (context, isVisible, _) {
            return Stack(
              children: [
                Positioned.fill(
                  child: childWithPadding,
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeInOut,
                  top: isVisible ? 0 : -(totalHeaderHeight + 20.0),
                  left: 0,
                  right: 0,
                  child: AnymeXHeader(
                    key: _headerKey,
                    title: widget.title,
                    subtitle: widget.subtitle,
                    action: widget.action,
                    bottom: widget.headerBottom,
                    enableSearch: widget.enableSearch,
                    searchController: widget.searchController,
                    onSearchChanged: widget.onSearchChanged,
                    onSearchSubmitted: widget.onSearchSubmitted,
                    onSearchClear: widget.onSearchClear,
                    searchHint: widget.searchHint,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
