import 'dart:async';

/// Double-tap-to-pause gesture policy.
///
/// This lives in its own file so the seek gesture widget does not own this
/// feature's logic. [consumeTap] is the only integration point and is a no-op
/// unless the "double tap to pause" setting is enabled — in that case the
/// normal single-tap action is delayed just enough to tell the two gestures
/// apart, and a double tap toggles playback without revealing the hub.
class DoubleTapPauseHandler {
  DoubleTapPauseHandler({
    required this.isEnabled,
    required this.canPause,
    required this.onPause,
    required this.onCommitSingleTap,
  });

  /// Whether the opt-in setting is currently on.
  final bool Function() isEnabled;

  /// False when the player is locked or in a follow session.
  final bool Function() canPause;

  /// Toggles playback without revealing the hub/controls.
  final void Function() onPause;

  /// The player's normal single-tap action (toggle controls).
  final void Function() onCommitSingleTap;

  Timer? _singleTapTimer;
  int _lastTapTime = 0;

  static const Duration _doubleTapWindow = Duration(milliseconds: 250);
  // Slightly longer than the double-tap window so a second tap can never
  // arrive after the single-tap timer has already revealed the hub.
  static const Duration _singleTapDelay = Duration(milliseconds: 280);

  /// Returns true when this handler consumed the tap.
  bool consumeTap() {
    if (!isEnabled()) {
      _reset();
      return false;
    }

    _singleTapTimer?.cancel();

    final now = DateTime.now().millisecondsSinceEpoch;
    final isDoubleTap =
        _lastTapTime != 0 &&
        now - _lastTapTime < _doubleTapWindow.inMilliseconds;
    _lastTapTime = isDoubleTap ? 0 : now;

    if (isDoubleTap) {
      if (canPause()) onPause();
      return true;
    }

    _singleTapTimer = Timer(_singleTapDelay, () {
      _lastTapTime = 0;
      onCommitSingleTap();
    });
    return true;
  }

  void _reset() {
    _singleTapTimer?.cancel();
    _lastTapTime = 0;
  }

  void dispose() => _reset();
}
