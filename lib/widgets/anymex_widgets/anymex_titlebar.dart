import 'dart:io';
import 'dart:ui';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_animated_logo.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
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
      await windowManager.setAlwaysOnTop(true);
      await windowManager.focus();
      await windowManager.setAlwaysOnTop(false);

      AnymeXTitleBar.isMaximized.value = await windowManager.isMaximized();
      await windowManager.setPreventClose(true);
      windowManager.removeListener(_listener);
      windowManager.addListener(_listener);
    });
  }

  static bool _isTogglingFullScreen = false;
  static int _winSavedStyle = 0;
  static bool _winWasMaximized = false;
  static int _winSavedLeft = 0;
  static int _winSavedTop = 0;
  static int _winSavedRight = 0;
  static int _winSavedBottom = 0;

  static int _getMainHwnd() {
    final active = GetActiveWindow();
    if (active != 0) return active;
    return GetForegroundWindow();
  }

  static void _setWindowsFullScreenNative(bool enable) {
    final hwnd = _getMainHwnd();
    if (hwnd == 0) return;

    if (enable) {
      _winSavedStyle = GetWindowLongPtr(hwnd, GWL_STYLE);
      _winWasMaximized = IsZoomed(hwnd) != 0;
      final rect = calloc<RECT>();
      try {
        if (GetWindowRect(hwnd, rect) != 0) {
          _winSavedLeft = rect.ref.left;
          _winSavedTop = rect.ref.top;
          _winSavedRight = rect.ref.right;
          _winSavedBottom = rect.ref.bottom;
        }
      } finally {
        calloc.free(rect);
      }

      final monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      final monitorInfo = calloc<MONITORINFO>();
      try {
        monitorInfo.ref.cbSize = sizeOf<MONITORINFO>();
        if (GetMonitorInfo(monitor, monitorInfo) != 0) {
          final rc = monitorInfo.ref.rcMonitor;
          SetWindowLongPtr(
            hwnd,
            GWL_STYLE,
            _winSavedStyle & ~WS_OVERLAPPEDWINDOW,
          );
          SetWindowPos(
            hwnd,
            HWND_TOP,
            rc.left,
            rc.top,
            rc.right - rc.left,
            rc.bottom - rc.top,
            SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_ASYNCWINDOWPOS,
          );
        }
      } finally {
        calloc.free(monitorInfo);
      }
    } else {
      final restoredStyle = _winSavedStyle != 0
          ? (_winSavedStyle | WS_OVERLAPPEDWINDOW)
          : WS_OVERLAPPEDWINDOW;
      SetWindowLongPtr(hwnd, GWL_STYLE, restoredStyle);
      if (_winWasMaximized) {
        ShowWindowAsync(hwnd, SW_SHOWMAXIMIZED);
        SetWindowPos(
          hwnd,
          0,
          0,
          0,
          0,
          0,
          SWP_NOMOVE |
              SWP_NOSIZE |
              SWP_NOZORDER |
              SWP_NOACTIVATE |
              SWP_FRAMECHANGED |
              SWP_ASYNCWINDOWPOS,
        );
      } else {
        SetWindowPos(
          hwnd,
          0,
          _winSavedLeft,
          _winSavedTop,
          _winSavedRight - _winSavedLeft,
          _winSavedBottom - _winSavedTop,
          SWP_NOZORDER |
              SWP_NOACTIVATE |
              SWP_FRAMECHANGED |
              SWP_ASYNCWINDOWPOS,
        );
      }
    }
  }

  static void listenToWin32() {
    final hwnd = _getMainHwnd();
    if (hwnd == 0) return;

    final placement = calloc<WINDOWPLACEMENT>();
    placement.ref.length = sizeOf<WINDOWPLACEMENT>();
    if (GetWindowPlacement(hwnd, placement) != 0) {
      final isMaximized = placement.ref.showCmd == SW_SHOWMAXIMIZED;
      AnymeXTitleBar.isMaximized.value = isMaximized;
    }

    calloc.free(placement);
  }

  static Widget titleBar() => ValueListenableBuilder<bool>(
        valueListenable: isFullScreen,
        builder: (_, fullscreen, __) {
          return fullscreen ? const SizedBox.shrink() : const _TitleBarWidget();
        },
      );

  static Future<void> setFullScreen(bool enable) async {
    if (_isTogglingFullScreen) return;
    _isTogglingFullScreen = true;
    try {
      if (Platform.isWindows) {
        if (isFullScreen.value == enable) return;
        isFullScreen.value = enable;
        _setWindowsFullScreenNative(enable);
        return;
      }

      final currentlyFullScreen = await windowManager.isFullScreen();
      if (currentlyFullScreen == enable) {
        if (isFullScreen.value != enable) {
          isFullScreen.value = enable;
        }
        return;
      }
      isFullScreen.value = enable;
      await windowManager.setFullScreen(enable);
    } finally {
      _isTogglingFullScreen = false;
    }
  }

  static Future<void> toggleFullScreen() async {
    if (_isTogglingFullScreen) return;
    if (Platform.isWindows) {
      await setFullScreen(!isFullScreen.value);
      return;
    }
    final currentlyFullScreen = await windowManager.isFullScreen();
    await setFullScreen(!currentlyFullScreen);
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
    if (Platform.isWindows && !AnymeXTitleBar._isTogglingFullScreen) {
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
            ? Colors.white.opaque(0.22, iReallyMeanIt: true)
            : Colors.black.opaque(0.18, iReallyMeanIt: true));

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
              color: Colors.black.opaque(active ? 0.18 : 0.08, iReallyMeanIt: true),
              width: 0.5,
            ),
            boxShadow: _trafficLightsHovered
                ? [
                    BoxShadow(
                      color: color.opaque(0.35, iReallyMeanIt: true),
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
                color: Colors.black.opaque(0.72, iReallyMeanIt: true),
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
            ? Colors.black.opaque(isOled ? 0.42 : 0.22, iReallyMeanIt: true)
            : Colors.white.opaque(0.35, iReallyMeanIt: true),
        border: Border(
          bottom: BorderSide(
            color: isOled
                ? Colors.transparent
                : defaultColor.opaque(isDark ? 0.06 : 0.08, iReallyMeanIt: true),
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
              'AnymeX',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: defaultColor.opaque(0.88, iReallyMeanIt: true),
                letterSpacing: 0.3,
              ),
            ),
          ),
          if (!Platform.isMacOS)
            Positioned(
              left: 14,
              child: IgnorePointer(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnymeXAnimatedLogo(
                      size: 26,
                      autoPlay: true,
                      color: defaultColor.opaque(0.85, iReallyMeanIt: true),
                    ),
                    if (Get.isRegistered<Settings>())
                      Obx(() {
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
                                        .opaque(0.14, iReallyMeanIt: true),
                                    borderRadius: BorderRadius.circular(20),
                                    border: AnymeXBorder.boxBorder(
                                      context,
                                      specularColor: context.colors.error
                                          .opaque(0.45, iReallyMeanIt: true),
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
                  ],
                ),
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
