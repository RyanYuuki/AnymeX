import 'dart:async';
import 'dart:io';

import 'package:anymex/controllers/services/torrent/torrent_service.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Holds a live [PlayerController] across route pops so leaving the player on
/// desktop shrinks playback into a floating YouTube-style mini-player instead
/// of killing the stream.
class MiniPlayerService extends GetxService {
  static MiniPlayerService get instance {
    if (Get.isRegistered<MiniPlayerService>()) {
      return Get.find<MiniPlayerService>();
    }
    return Get.put(MiniPlayerService(), permanent: true);
  }

  final Rxn<PlayerController> activeController = Rxn<PlayerController>();
  final RxBool isMinimized = false.obs;
  final RxBool isLargeSize = false.obs;
  final Rxn<Offset> customOffset = Rxn<Offset>();

  Widget Function(PlayerController controller)? _restoreBuilder;
  VoidCallback? _onCloseCleanup;
  bool _wasFullScreen = false;
  bool suppressNextMinimize = false;

  bool get isSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  bool get hasActivePlayer => activeController.value != null;

  bool isOwning(PlayerController? controller) {
    if (controller == null) return false;
    return isMinimized.value && identical(activeController.value, controller);
  }

  /// Registers the active route metadata so either `PopScope` or an explicit
  /// minimize button can transition the player cleanly into the mini-player.
  void attach({
    required PlayerController controller,
    required Widget Function(PlayerController controller) restoreBuilder,
    VoidCallback? onCloseCleanup,
  }) {
    activeController.value = controller;
    _restoreBuilder = restoreBuilder;
    _onCloseCleanup = onCloseCleanup;
    isMinimized.value = false;
  }

  /// Detaches route ownership on normal (non-minimized) player disposal.
  void detachIfMatches(PlayerController controller) {
    if (identical(activeController.value, controller) && !isMinimized.value) {
      activeController.value = null;
      _restoreBuilder = null;
      _onCloseCleanup = null;
    }
  }

  /// Closes any currently minimized player before launching a different video.
  void prepareForNewPlayback() {
    if (isMinimized.value || activeController.value != null) {
      close();
    }
  }

  /// Minimizes the currently attached player into the floating mini-player.
  /// Returns `true` when the player transitioned into mini-player mode.
  bool minimize({PlayerController? target}) {
    if (!isSupported) return false;
    if (suppressNextMinimize) {
      suppressNextMinimize = false;
      return false;
    }

    final controller = target ?? activeController.value;
    if (controller == null || controller.isClosed || _restoreBuilder == null) {
      return false;
    }

    // Leave Watch Together rooms normally instead of minimizing them.
    try {
      if (Get.isRegistered<WatchiumService>() &&
          Get.find<WatchiumService>().inRoom.value) {
        return false;
      }
    } catch (_) {}

    activeController.value = controller;
    _wasFullScreen = AnymeXTitleBar.isFullScreen.value;
    controller.closePanes();
    controller.isPipMode.value = true;
    isMinimized.value = true;

    if (AnymeXTitleBar.isFullScreen.value) {
      unawaited(AnymeXTitleBar.setFullScreen(false));
    }

    return true;
  }

  /// Called by player back buttons to minimize to the floating mini-player on
  /// desktop (or leave normally when in Watch Together / on mobile).
  Future<void> minimizeOrBack(BuildContext context) async {
    final shouldLeave = await WatchiumService.confirmAndLeave(context);
    if (!shouldLeave) return;
    if (!context.mounted) return;
    Navigator.of(context).maybePop();
  }

  /// Re-opens the full video player route reusing the exact same live
  /// [PlayerController] instance without reloading or buffering.
  void restore() {
    final controller = activeController.value;
    final builder = _restoreBuilder;
    if (!isMinimized.value ||
        controller == null ||
        controller.isClosed ||
        builder == null) {
      return;
    }

    final nav = AppNavHistory.instance.navigator ?? Get.key.currentState;
    if (nav == null) return;

    // Unmount the floating overlay first so only one Video widget is mounted.
    isMinimized.value = false;
    controller.isPipMode.value = false;

    nav.push(
      MaterialPageRoute<dynamic>(
        settings: const RouteSettings(name: AppNavHistory.playerRouteName),
        builder: (_) => builder(controller),
      ),
    );

    if (_wasFullScreen && Platform.isWindows) {
      unawaited(AnymeXTitleBar.setFullScreen(true));
    }
  }

  /// Stops playback, persists progress, and disposes the active player.
  void close() {
    final controller = activeController.value;
    final cleanup = _onCloseCleanup;

    isMinimized.value = false;
    activeController.value = null;
    _restoreBuilder = null;
    _onCloseCleanup = null;
    _wasFullScreen = false;
    suppressNextMinimize = false;

    if (controller != null && !controller.isClosed) {
      controller.isPipMode.value = false;
    }

    cleanup?.call();

    try {
      if (controller != null && controller.isTorrentStream.value) {
        unawaited(TorrentService.instance.stopStream());
      }
    } catch (_) {}

    if (controller != null) {
      if (Get.isRegistered<PlayerController>() &&
          identical(Get.find<PlayerController>(), controller)) {
        Get.delete<PlayerController>(force: true);
      } else if (!controller.isClosed) {
        controller.delete();
      }
    }
  }

  /// Closes the player screen directly without shrinking to mini-player.
  void closeFromPlayer(BuildContext context) {
    suppressNextMinimize = true;
    Navigator.of(context).pop();
  }

  void toggleSize() {
    isLargeSize.value = !isLargeSize.value;
  }

  void updateOffset(Offset delta, Size viewportSize, Size cardSize) {
    const margin = 12.0;
    final topSafe = AnymeXTitleBar.isFullScreen.value ? margin : 52.0;
    final current = customOffset.value ??
        Offset(
          viewportSize.width - cardSize.width - 18.0,
          viewportSize.height - cardSize.height - 18.0,
        );
    final nextX = (current.dx + delta.dx)
        .clamp(margin, (viewportSize.width - cardSize.width - margin).clamp(margin, double.infinity));
    final nextY = (current.dy + delta.dy)
        .clamp(topSafe, (viewportSize.height - cardSize.height - margin).clamp(topSafe, double.infinity));
    customOffset.value = Offset(nextX, nextY);
  }
}
