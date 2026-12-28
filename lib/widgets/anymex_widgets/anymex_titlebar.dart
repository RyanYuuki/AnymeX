import 'dart:io';
import 'dart:ui';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_animated_logo.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/controllers/discord/discord_rpc.dart';
import 'package:anymex/controllers/theme.dart';
import 'package:window_manager/window_manager.dart';
import 'package:win32/win32.dart';
import 'dart:ffi';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    hide isar;
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class AnymeXTitleBar {
  static final ValueNotifier<bool> isFullScreen = ValueNotifier(false);
  static final ValueNotifier<bool> isMaximized = ValueNotifier(false);
  static final ValueNotifier<bool> isFocused = ValueNotifier(true);

  static bool get isSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static final _WindowListener _listener = _WindowListener();

  static Future<void> initialize() async {
    if (!isSupported) return;

    final showNativeButtons = Platform.isMacOS;
    final windowOptions = WindowOptions(
      backgroundColor: null,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: showNativeButtons,
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: showNativeButtons,
      );
      await windowManager.show();
      await windowManager.focus();

      AnymeXTitleBar.isMaximized.value = await windowManager.isMaximized();
      await windowManager.setPreventClose(true);
      windowManager.removeListener(_listener);
      windowManager.addListener(_listener);
    });
  }

  static void listenToWin32() {
    final hwnd = GetForegroundWindow();

    final placement = calloc<WINDOWPLACEMENT>();
    GetWindowPlacement(hwnd, placement);

    final isMaximized = placement.ref.showCmd == SW_SHOWMAXIMIZED;
    AnymeXTitleBar.isMaximized.value = isMaximized;

    calloc.free(placement);
  }

  static Widget titleBar() => ValueListenableBuilder<bool>(
        valueListenable: isFullScreen,
        builder: (_, fullscreen, __) {
          return fullscreen ? const SizedBox.shrink() : const _TitleBarWidget();
        },
      );

  static Future<void> setFullScreen(bool enable) async {
    final currentlyFullScreen = await windowManager.isFullScreen();
    if (currentlyFullScreen == enable) {
      if (isFullScreen.value != enable) {
        isFullScreen.value = enable;
      }
      return;
    }
    await windowManager.setFullScreen(enable);
    isFullScreen.value = enable;
    WidgetsBinding.instance.scheduleForcedFrame();
  }

  static Future<void> toggleFullScreen() async {
    await windowManager.setFullScreen(!isFullScreen.value);
    isFullScreen.value = !isFullScreen.value;
  }
}

class _WindowListener extends WindowListener {
  bool _isClosing = false;

  Future<void> _sync() async {
    AnymeXTitleBar.isMaximized.value = await windowManager.isMaximized();
  }

  @override
  void onWindowMaximize() => _sync();

  @override
  void onWindowUnmaximize() => _sync();

  @override
  void onWindowFocus() => AnymeXTitleBar.isFocused.value = true;

  @override
  void onWindowBlur() => AnymeXTitleBar.isFocused.value = false;

  @override
  void onWindowResized() async {
    if (Platform.isWindows) {
      AnymeXTitleBar.listenToWin32();
    }
  }

  @override
  void onWindowClose() async {
    if (_isClosing) return;
    _isClosing = true;

    try {
      await windowManager.hide();
      await windowManager.setSkipTaskbar(true);
    } catch (_) {}

    try {
      await Future.wait([
        () async {
          try {
            if (Get.isRegistered<DiscordRPCController>()) {
              await DiscordRPCController.instance
                  .pause()
                  .timeout(const Duration(seconds: 1));
            }
          } catch (e) {
            debugPrint('Error clearing Discord presence on close: $e');
          }
        }(),
        () async {
          try {
            AnymeXExtensionBridge.dispose();
          } catch (e) {
            debugPrint('Error disposing AnymeXExtensionBridge: $e');
          }
        }(),
        () async {
          try {
            if (Get.isRegistered<AddonManager>()) {
              await Get.find<AddonManager>()
                  .get<TorrServerAddon>()
                  .stop()
                  .timeout(const Duration(seconds: 1));
            }
          } catch (e) {
            debugPrint('Error disposing TorrServerAddon: $e');
          }
        }(),
      ]);
    } finally {
      try {
        await windowManager.setPreventClose(false);
      } catch (_) {}
      await windowManager.destroy();
    }
  }
}

class _TitleBarWidget extends StatefulWidget {
  const _TitleBarWidget();

  @override
  State<_TitleBarWidget> createState() => _TitleBarWidgetState();
}

class _TitleBarWidgetState extends State<_TitleBarWidget> {
  bool _trafficLightsHovered = false;

  Future<void> _toggleMaximize() async {
    final maximized = await windowManager.isMaximized();
    if (maximized) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }

    AnymeXTitleBar.isMaximized.value = await windowManager.isMaximized();
  }

  Widget _buildTrafficLight({
    required Color color,
    required IconData icon,
    required VoidCallback onPressed,
    required bool isFocused,
    required bool isDark,
  }) {
    final active = isFocused || _trafficLightsHovered;
    final dotColor = active
        ? color
        : (isDark
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.black.withValues(alpha: 0.18));

    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.black.withValues(alpha: active ? 0.18 : 0.08),
              width: 0.5,
            ),
            boxShadow: _trafficLightsHovered
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: _trafficLightsHovered ? 1.0 : 0.0,
            child: Center(
              child: Icon(
                icon,
                size: 8.5,
                color: Colors.black.withValues(alpha: 0.72),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isOled = Get.find<ThemeController>().isOled;
    final defaultColor = context.colors.onSurface;

    final barContent = Container(
      height: 40,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: isOled ? 0.42 : 0.22)
            : Colors.white.withValues(alpha: isOled ? 0.72 : 0.35),
        border: Border(
          bottom: BorderSide(
            color: isOled
                ? Colors.transparent
                : defaultColor.withValues(alpha: isDark ? 0.06 : 0.08),
            width: 0.5,
          ),
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) {
                windowManager.startDragging();
              },
              onDoubleTap: _toggleMaximize,
            ),
          ),
          IgnorePointer(
            child: AnymeXText(
              'AnymeZ',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: defaultColor.withValues(alpha: 0.88),
                letterSpacing: 0.3,
              ),
            ),
          ),
          if (!Platform.isMacOS)
            Positioned(
              left: 14,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IgnorePointer(
                    child: AnymeXAnimatedLogo(
                      size: 26,
                      autoPlay: true,
                      color: defaultColor.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _TitleBarNavButtons(color: defaultColor),
                  if (Get.isRegistered<Settings>())
                    IgnorePointer(
                      child: Obx(() {
                        final isIncognito =
                            Get.find<Settings>().isIncognito.value;
                        return AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(scale: anim, child: child),
                          ),
                          child: isIncognito
                              ? Container(
                                  key: const ValueKey('incognito_pill'),
                                  margin: const EdgeInsets.only(left: 10),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: context.colors.error
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(20),
                                    border: AnymeXBorder.boxBorder(
                                      context,
                                      specularColor: context.colors.error
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Iconsax.eye_slash,
                                        size: 11,
                                        color: context.colors.error,
                                      ),
                                      const SizedBox(width: 4),
                                      AnymeXText(
                                        'Incognito',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: context.colors.error,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey('no_incognito'),
                                ),
                        );
                      }),
                    ),
                ],
              ),
            ),
          if (!Platform.isMacOS)
            Positioned(
              right: 10,
              child: MouseRegion(
                onEnter: (_) => setState(() => _trafficLightsHovered = true),
                onExit: (_) => setState(() => _trafficLightsHovered = false),
                child: ValueListenableBuilder<bool>(
                  valueListenable: AnymeXTitleBar.isFocused,
                  builder: (_, isFocused, __) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTrafficLight(
                          color: const Color(0xFFFEBC2E),
                          icon: Icons.remove_rounded,
                          onPressed: () => windowManager.minimize(),
                          isFocused: isFocused,
                          isDark: isDark,
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: AnymeXTitleBar.isMaximized,
                          builder: (_, isMaximized, __) {
                            return _buildTrafficLight(
                              color: const Color(0xFF28C840),
                              icon: isMaximized
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              onPressed: _toggleMaximize,
                              isFocused: isFocused,
                              isDark: isDark,
                            );
                          },
                        ),
                        _buildTrafficLight(
                          color: const Color(0xFFFF5F57),
                          icon: Icons.close_rounded,
                          onPressed: () => windowManager.close(),
                          isFocused: isFocused,
                          isDark: isDark,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: barContent,
        ),
      ),
    );
  }
}

class _TitleBarNavButtons extends StatelessWidget {
  final Color color;

  const _TitleBarNavButtons({required this.color});

  Widget _buildButton({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return Semantics(
      label: tooltip,
      button: true,
      enabled: enabled,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              icon,
              size: 16,
              color: color.withValues(alpha: enabled ? 0.9 : 0.28),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navHistory = AppNavHistory.instance;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: navHistory.canGoBack,
          builder: (_, canBack, __) => _buildButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            enabled: canBack,
            onPressed: () => navHistory.goBack(),
          ),
        ),
        const SizedBox(width: 2),
        ValueListenableBuilder<bool>(
          valueListenable: navHistory.canGoForward,
          builder: (_, canForward, __) => _buildButton(
            icon: Icons.arrow_forward_rounded,
            tooltip: 'Forward',
            enabled: canForward,
            onPressed: () => navHistory.goForward(),
          ),
        ),
      ],
    );
  }
}
