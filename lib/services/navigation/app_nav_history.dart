import 'package:flutter/material.dart';

/// Tracks push/pop navigation history on the root Navigator so desktop and
/// media-detail headers can provide browser-style Back and Forward buttons.
class AppNavHistory extends NavigatorObserver {
  AppNavHistory._();

  static final AppNavHistory instance = AppNavHistory._();

  /// Route name used for video player screens so Forward navigation never
  /// re-opens a disposed stream or creates a duplicate PlayerController.
  static const String playerRouteName = '/anymex_player';

  static const int _maxForwardEntries = 25;

  final ValueNotifier<bool> canGoBack = ValueNotifier<bool>(false);
  final ValueNotifier<bool> canGoForward = ValueNotifier<bool>(false);

  final List<Route<dynamic> Function()> _forwardStack = [];
  final Set<Route<dynamic>> _playerRoutes = {};
  bool _isGoingForward = false;

  /// Marks a live route as a video player screen so popping/minimizing it
  /// never adds it to the Forward navigation stack.
  void markAsPlayerRoute(Route<dynamic>? route) {
    if (route != null) {
      _playerRoutes.add(route);
    }
  }

  void _syncState([NavigatorState? nav]) {
    final targetNav = nav ?? navigator;
    canGoBack.value = targetNav?.canPop() ?? false;
    canGoForward.value = _forwardStack.isNotEmpty;
  }

  /// Navigates back one route (respecting `PopScope` so the video player can
  /// minimize into the floating mini-player instead of immediately disposing).
  Future<bool> goBack() async {
    final nav = navigator;
    if (nav == null || !nav.canPop()) {
      _syncState(nav);
      return false;
    }
    return nav.maybePop();
  }

  /// Re-opens the most recently popped page route from forward history.
  Future<void> goForward() async {
    final nav = navigator;
    if (nav == null || _forwardStack.isEmpty) {
      _syncState(nav);
      return;
    }

    final factory = _forwardStack.removeLast();
    _isGoingForward = true;
    try {
      nav.push(factory());
    } finally {
      _isGoingForward = false;
      _syncState(nav);
    }
  }

  /// Clears forward history (useful for tests or explicit resets).
  void clearForward() {
    _forwardStack.clear();
    _syncState();
  }

  bool _isPlayerRoute(Route<dynamic> route) {
    return route.settings.name == playerRouteName ||
        _playerRoutes.contains(route);
  }

  Route<dynamic> Function()? _cloneRouteFactory(Route<dynamic> route) {
    if (route is! PageRoute) return null;
    if (_isPlayerRoute(route)) return null;

    if (route is MaterialPageRoute) {
      final builder = route.builder;
      final settings = route.settings;
      final maintainState = route.maintainState;
      final fullscreenDialog = route.fullscreenDialog;
      final allowSnapshotting = route.allowSnapshotting;
      final barrierDismissible = route.barrierDismissible;
      return () => MaterialPageRoute<dynamic>(
            builder: builder,
            settings: settings,
            maintainState: maintainState,
            fullscreenDialog: fullscreenDialog,
            allowSnapshotting: allowSnapshotting,
            barrierDismissible: barrierDismissible,
          );
    }

    if (route is PageRouteBuilder) {
      final pageBuilder = route.pageBuilder;
      final transitionsBuilder = route.transitionsBuilder;
      final transitionDuration = route.transitionDuration;
      final reverseTransitionDuration = route.reverseTransitionDuration;
      final settings = route.settings;
      final opaque = route.opaque;
      final barrierDismissible = route.barrierDismissible;
      final barrierColor = route.barrierColor;
      final barrierLabel = route.barrierLabel;
      final maintainState = route.maintainState;
      final fullscreenDialog = route.fullscreenDialog;
      final allowSnapshotting = route.allowSnapshotting;
      return () => PageRouteBuilder<dynamic>(
            pageBuilder: pageBuilder,
            transitionsBuilder: transitionsBuilder,
            transitionDuration: transitionDuration,
            reverseTransitionDuration: reverseTransitionDuration,
            settings: settings,
            opaque: opaque,
            barrierDismissible: barrierDismissible,
            barrierColor: barrierColor,
            barrierLabel: barrierLabel,
            maintainState: maintainState,
            fullscreenDialog: fullscreenDialog,
            allowSnapshotting: allowSnapshotting,
          );
    }

    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (!_isGoingForward && route is PageRoute && !_isPlayerRoute(route)) {
      _forwardStack.clear();
    }
    _syncState();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    final factory = _cloneRouteFactory(route);
    _playerRoutes.remove(route);
    if (factory != null) {
      _forwardStack.add(factory);
      if (_forwardStack.length > _maxForwardEntries) {
        _forwardStack.removeAt(0);
      }
    }
    _syncState();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _playerRoutes.remove(route);
    _syncState();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _syncState();
  }
}
