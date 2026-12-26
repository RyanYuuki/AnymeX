import 'dart:io';

import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:flutter/services.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controller/player_utils.dart';
import 'dart:async';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/double_tap_pause.dart';

class DoubleTapSeekWidget extends StatefulWidget {
  final PlayerController controller;

  const DoubleTapSeekWidget({
    super.key,
    required this.controller,
  });

  @override
  State<DoubleTapSeekWidget> createState() => _DoubleTapSeekWidgetState();
}

class _DoubleTapSeekWidgetState extends State<DoubleTapSeekWidget>
    with TickerProviderStateMixin {
  late final Settings _settings;
  late final DoubleTapPauseHandler _doubleTapPause;
  int _leftTapCount = 0;
  int _rightTapCount = 0;
  Timer? _leftHideTimer;
  Timer? _rightHideTimer;
  Timer? _setRateDebounceTimer;
  Timer? _rateVerifyTimer;
  Timer? _holdResetTimer;
  Timer? _leftTapTimer;
  Timer? _rightTapTimer;
  Timer? _dragSeekThrottleTimer;
  Duration? _pendingDragSeekTarget;
  Duration? _seekChainTarget;
  int _lastLeftTapTime = 0;
  int _lastRightTapTime = 0;
  Offset? _lastLeftTapPos;
  Offset? _lastRightTapPos;

  static const Duration _indicatorTimeout = Duration(milliseconds: 900);
  static const Duration _setRateDebounceTimeout = Duration(milliseconds: 200);
  static const Duration _dragSeekThrottle = Duration(milliseconds: 80);

  bool _isHolding = false;
  double _currentSpeed = 1.0;
  double _previousSpeed = 1.0;
  double _pendingSpeed = 1.0;

  static const double _fixedHoldSpeed = 2.0;
  static const double _defaultMaxHoldSpeed = 5.0;
  double _holdMinSpeed = _fixedHoldSpeed;
  double _holdMaxSpeed = _defaultMaxHoldSpeed;
  bool _hadControlsBeforeHold = false;
  Timer? _holdStartTimer;

  double _initialSwipeY = 0.0;
  bool _isDragging = false;
  bool _longPressStarted = false;

  bool _isHorizontalDragging = false;
  bool _showSeekTime = false;
  Duration _dragCurrentPosition = Duration.zero;
  Duration _dragStartPlayerPosition = Duration.zero;
  int _dragSeekDirection = 0;
  bool _wasPlayingBeforeSeek = false;
  late AnimationController _speedAnimationController;
  late Animation<double> _speedScaleAnimation;
  late AnimationController _glowAnimationController;
  late Animation<double> _glowAnimation;
  late AnimationController _chevronAnimationController;
  late AnimationController _rippleAnimationController;
  late final FocusNode _playerFocusNode;
  VoidCallback? _unregisterShortcuts;

  @override
  void initState() {
    super.initState();
    _settings = Get.find<Settings>();
    _doubleTapPause = DoubleTapPauseHandler(
      isEnabled: () => _settings.doubleTapToPause,
      canPause: () =>
          !widget.controller.isLocked.value && !_isFollowMode(),
      onPause: () {
        HapticFeedback.lightImpact();
        widget.controller.togglePlayPause(showUi: false);
      },
      onCommitSingleTap: _commitSingleTap,
    );
    _playerFocusNode = FocusNode(debugLabel: 'PlayerKeyboardShortcuts');
    _registerShortcuts();
    _speedAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _speedScaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _speedAnimationController,
      curve: Curves.elasticOut,
    ));

    _glowAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _glowAnimation = Tween<double>(
      begin: 0.3,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _glowAnimationController,
      curve: Curves.easeInOut,
    ));

    _chevronAnimationController = AnimationController(
      duration: const Duration(milliseconds: 650),
      vsync: this,
    );

    _rippleAnimationController = AnimationController(
      duration: const Duration(milliseconds: 450),
      vsync: this,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refocusPlayerForShortcuts();
      }
    });
  }

  @override
  void didUpdateWidget(covariant DoubleTapSeekWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _unregisterShortcuts?.call();
      _registerShortcuts();
    }
  }

  @override
  void dispose() {
    _leftHideTimer?.cancel();
    _rightHideTimer?.cancel();
    _holdStartTimer?.cancel();
    _setRateDebounceTimer?.cancel();
    _rateVerifyTimer?.cancel();
    _holdResetTimer?.cancel();
    _leftTapTimer?.cancel();
    _rightTapTimer?.cancel();
    _dragSeekThrottleTimer?.cancel();
    _doubleTapPause.dispose();
    _speedAnimationController.dispose();
    _glowAnimationController.dispose();
    _chevronAnimationController.dispose();
    _rippleAnimationController.dispose();
    _unregisterShortcuts?.call();
    _playerFocusNode.dispose();
    super.dispose();
  }


  void _registerShortcuts() {
    void stepSpeed(double delta) {
      final c = widget.controller;
      final next = (c.playbackSpeed.value + delta).clamp(0.25, 4.0).toDouble();
      c.setRate(double.parse(next.toStringAsFixed(2)));
      c.onUserInteraction();
    }

    void stepVolume(double delta) {
      final c = widget.controller;
      final next = (c.volume.value + delta).clamp(0.0, 2.0).toDouble();
      c.setVolume(double.parse(next.toStringAsFixed(2)));
      c.onUserInteraction();
    }

    void togglePane(Rx<bool> Function(PlayerController) select) {
      final c = widget.controller;
      final pane = select(c);
      final wasOpen = pane.value;
      c.closePanes();
      if (!wasOpen) {
        pane.value = true;
      }
      c.onUserInteraction();
    }

    _unregisterShortcuts = ShortcutService.maybe?.registerHandlers({
      'player.playPause': () => widget.controller.togglePlayPause(),
      'player.seekForward': _handleRightSeek,
      'player.seekBackward': _handleLeftSeek,
      'player.seekForwardLong': () => widget.controller.megaSeek(30),
      'player.seekBackwardLong': () => widget.controller.megaSeek(-30),
      'player.skipSegment': () => widget.controller.performSkipAction(),
      'player.speedUp': () => stepSpeed(0.25),
      'player.speedDown': () => stepSpeed(-0.25),
      'player.speedReset': () => widget.controller.setRate(1.0),
      'player.volumeUp': () => stepVolume(0.05),
      'player.volumeDown': () => stepVolume(-0.05),
      'player.mute': () => widget.controller.toggleMute(),
      'player.fullscreen': () => widget.controller.toggleFullScreen(),
      'player.toggleControls': () => widget.controller.toggleControls(),
      'player.toggleTimestampMode': () =>
          widget.controller.toggleTimestampMode(),
      'player.openChaptersPane': () =>
          togglePane((c) => c.isChaptersPaneOpened),
      'player.openEpisodePlaylist': () =>
          togglePane((c) => c.isEpisodePaneOpened),
      'player.openSubtitlesPane': () =>
          togglePane((c) => c.isTracksPaneOpened),
      'player.openAudioPane': () => togglePane((c) => c.isAudioPaneOpened),
      'player.openSourceQualityPane': () =>
          togglePane((c) => c.isSourcePaneOpened),
      'player.openSubtitleSyncPane': () =>
          togglePane((c) => c.isSyncSubsPaneOpened),
      'player.videoFit': () => widget.controller.toggleVideoFit(),
      'player.nextEpisode': () {
        final c = widget.controller;
        if (c.hasNextEpisode) c.navigator(true);
      },
      'player.prevEpisode': () {
        final c = widget.controller;
        if (c.hasPreviousEpisode) c.navigator(false);
      },
      for (var i = 1; i <= 6; i++)
        'player.shader$i': () {
          final c = widget.controller;
          if (!c.isNativePlayer) c.applyShaderByIndex(i - 1);
        },
      'player.shaderClear': () {
        final c = widget.controller;
        if (!c.isNativePlayer) c.clearShaders();
      },
    }, immersive: true);
  }

  void _refocusPlayerForShortcuts() {
    final primary = FocusManager.instance.primaryFocus;
    final context = primary?.context;
    if (context != null && context.widget is EditableText) return;
    if (!_playerFocusNode.hasFocus) {
      _playerFocusNode.requestFocus();
    }
  }

  bool _isFollowMode() {
    try {
      final watchium = Get.find<WatchiumService>();
      return watchium.inRoom.value &&
          watchium.followHost.value &&
          !watchium.isHost.value;
    } catch (_) {
      return false;
    }
  }

  void _handleLeftSeek({Offset? tapPosition}) {
    if (widget.controller.isLocked.value) return;
    if (_isFollowMode()) return;
    HapticFeedback.lightImpact();
    _performSeek(isLeft: true, tapPosition: tapPosition);
  }

  void _handleRightSeek({Offset? tapPosition}) {
    if (widget.controller.isLocked.value) return;
    if (_isFollowMode()) return;
    HapticFeedback.lightImpact();
    _performSeek(isLeft: false, tapPosition: tapPosition);
  }

  void _performSeek({required bool isLeft, Offset? tapPosition}) {
    if (widget.controller.isLocked.value) return;
    if (_isFollowMode()) return;

    final durationMs = widget.controller.episodeDuration.value.inMilliseconds;
    final seekStep = Duration(
      seconds: widget.controller.playerSettings.seekDuration,
    );
    final isSwitchingSide = isLeft ? _rightTapCount > 0 : _leftTapCount > 0;
    final basePosition =
        (!isSwitchingSide && _seekChainTarget != null)
            ? _seekChainTarget!
            : widget.controller.currentPosition.value;
    final rawTarget = isLeft ? basePosition - seekStep : basePosition + seekStep;
    final target = Duration(
      milliseconds: durationMs > 0
          ? rawTarget.inMilliseconds.clamp(0, durationMs)
          : rawTarget.inMilliseconds.clamp(0, 1 << 30),
    );
    _seekChainTarget = target;

    _leftHideTimer?.cancel();
    _rightHideTimer?.cancel();

    setState(() {
      if (isLeft) {
        _leftTapCount += 1;
        _rightTapCount = 0;
        _lastLeftTapPos = tapPosition ?? _lastLeftTapPos;
      } else {
        _rightTapCount += 1;
        _leftTapCount = 0;
        _lastRightTapPos = tapPosition ?? _lastRightTapPos;
      }
    });

    _chevronAnimationController.forward(from: 0);
    _rippleAnimationController.forward(from: 0);
    widget.controller.seekTo(target);

    if (isLeft) {
      _leftHideTimer = Timer(_indicatorTimeout, () {
        if (!mounted) return;
        setState(() {
          _leftTapCount = 0;
          _lastLeftTapPos = null;
          _seekChainTarget = null;
        });
      });
    } else {
      _rightHideTimer = Timer(_indicatorTimeout, () {
        if (!mounted) return;
        setState(() {
          _rightTapCount = 0;
          _lastRightTapPos = null;
          _seekChainTarget = null;
        });
      });
    }
  }

  void _startHold() {
    if (widget.controller.isLocked.value) return;
    if (!widget.controller.isPlaying.value || _isDragging) return;

    _cancelAllTapTimers();
    _holdResetTimer?.cancel();
    _longPressStarted = true;

    _previousSpeed = widget.controller.playbackSpeed.value;
    _hadControlsBeforeHold = widget.controller.showControls.value;
    _computeHoldSpeedRange();

    _holdStartTimer?.cancel();
    _holdStartTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted && !_isDragging && _longPressStarted) {
        setState(() {
          _isHolding = true;
          _currentSpeed = _holdMinSpeed;
        });

        if (_hadControlsBeforeHold) {
          widget.controller.toggleControls(val: false);
        }

        _setPlaybackRate(_currentSpeed, instant: true);

        _speedAnimationController.forward();
        _glowAnimationController.repeat(reverse: true);

        HapticFeedback.mediumImpact();
      }
    });
  }

  void _endHold() {
    if (widget.controller.isLocked.value) return;
    _longPressStarted = false;
    _holdStartTimer?.cancel();

    if (_isHolding) {
      setState(() {
        _isHolding = false;
        _currentSpeed = _previousSpeed;
      });

      _setPlaybackRate(_previousSpeed, instant: true);
      final restoreControls = _hadControlsBeforeHold;
      _hadControlsBeforeHold = false;
      if (restoreControls) {
        widget.controller.toggleControls(val: true);
      }

      _speedAnimationController.reverse();
      _glowAnimationController.reset();

      HapticFeedback.lightImpact();
      _holdResetTimer?.cancel();
      _holdResetTimer = Timer(const Duration(milliseconds: 500), () {
        if (mounted && !_isHolding) {
          _setPlaybackRate(_previousSpeed, instant: true);
        }
      });
    }
  }

  void _setPlaybackRate(double rate, {bool instant = false}) {
    if (widget.controller.isLocked.value) return;
    try {
      _pendingSpeed = rate;

      _setRateDebounceTimer?.cancel();
      _rateVerifyTimer?.cancel();

      if (instant) {
        widget.controller.setRate(rate, updateSession: false);

        _rateVerifyTimer = Timer(const Duration(milliseconds: 200), () {
          if (mounted) {
            final currentRate = widget.controller.playbackSpeed.value;
            if ((currentRate - rate).abs() > 0.1) {
              widget.controller.setRate(rate, updateSession: false);
            }
          }
        });
      } else {
        _setRateDebounceTimer = Timer(_setRateDebounceTimeout, () {
          if (mounted) {
            widget.controller.setRate(_pendingSpeed, updateSession: false);

            _rateVerifyTimer = Timer(const Duration(milliseconds: 200), () {
              if (mounted) {
                final currentRate = widget.controller.playbackSpeed.value;
                if ((currentRate - _pendingSpeed).abs() > 0.1) {
                  widget.controller
                      .setRate(_pendingSpeed, updateSession: false);
                }
              }
            });
          }
        });
      }
    } catch (e) {
      debugPrint('Error setting playback rate: $e');
    }
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (widget.controller.isLocked.value) return;
    if (_isFollowMode()) return;
    if (_isHolding || _longPressStarted) return;
    if (!_settings.enableSlideToSeek) return;

    _cancelAllTapTimers();
    _isHorizontalDragging = true;
    _dragStartPlayerPosition = widget.controller.currentPosition.value;
    _dragCurrentPosition = _dragStartPlayerPosition;
    _pendingDragSeekTarget = null;
    _dragSeekDirection = 0;
    _wasPlayingBeforeSeek = widget.controller.isPlaying.value;
    _hadControlsBeforeHold = widget.controller.showControls.value;

    if (_wasPlayingBeforeSeek) {
      widget.controller.pause();
    }
    if (_hadControlsBeforeHold) {
      widget.controller.toggleControls(val: false);
    }

    setState(() => _showSeekTime = true);
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_isHorizontalDragging) return;
    if (widget.controller.isLocked.value) return;
    if (_isFollowMode()) return;
    if (!_settings.enableSlideToSeek) return;

    final screenWidth = MediaQuery.sizeOf(context).width;
    const sensitivity = 0.80;
    final totalMs = widget.controller.episodeDuration.value.inMilliseconds;
    if (totalMs <= 0) return;

    final msPerPixel = (totalMs * sensitivity) / screenWidth;
    final deltaMs = (details.delta.dx * msPerPixel).round();

    final newMs =
        (_dragCurrentPosition.inMilliseconds + deltaMs).clamp(0, totalMs);
    final newPosition = Duration(milliseconds: newMs);
    final direction = deltaMs > 0 ? 1 : (deltaMs < 0 ? -1 : _dragSeekDirection);

    setState(() {
      _dragSeekDirection = direction;
      _dragCurrentPosition = newPosition;
    });

    _pendingDragSeekTarget = newPosition;
    if (_dragSeekThrottleTimer == null || !_dragSeekThrottleTimer!.isActive) {
      _dragSeekThrottleTimer = Timer(_dragSeekThrottle, () {
        final target = _pendingDragSeekTarget;
        _pendingDragSeekTarget = null;
        if (mounted && _isHorizontalDragging && target != null) {
          widget.controller.seekTo(target);
        }
      });
    }
  }

  void _finishHorizontalDrag({bool cancelled = false}) {
    if (!_isHorizontalDragging) return;

    _dragSeekThrottleTimer?.cancel();
    _dragSeekThrottleTimer = null;
    final target = _pendingDragSeekTarget ?? _dragCurrentPosition;
    _pendingDragSeekTarget = null;

    _isHorizontalDragging = false;
    setState(() => _showSeekTime = false);

    if (!cancelled) {
      widget.controller.seekTo(target);
    } else {
      widget.controller.seekTo(_dragStartPlayerPosition);
    }

    if (_wasPlayingBeforeSeek) {
      widget.controller.play();
    }
    final restoreControls = _hadControlsBeforeHold;
    _hadControlsBeforeHold = false;
    if (restoreControls) {
      widget.controller.toggleControls(val: true);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    _finishHorizontalDrag();
  }

  void _onHorizontalDragCancel() {
    _finishHorizontalDrag(cancelled: true);
  }

  void _computeHoldSpeedRange() {
    if (_settings.relativeHoldSpeed) {
      _holdMaxSpeed = _previousSpeed > _defaultMaxHoldSpeed
          ? _previousSpeed
          : _defaultMaxHoldSpeed;
      _holdMinSpeed = (_previousSpeed * 2).clamp(0.25, _holdMaxSpeed);
    } else {
      _holdMinSpeed = _fixedHoldSpeed;
      _holdMaxSpeed = _defaultMaxHoldSpeed;
    }
  }

  void _updateSpeedFromSwipe(double deltaY) {
    if (widget.controller.isLocked.value) return;
    if (!_isHolding) return;

    const double maxSwipeDistance = 100.0;
    final double minSpeed = _holdMinSpeed;
    final double maxSpeed = _holdMaxSpeed;
    if (maxSpeed <= minSpeed) return;

    double normalizedDelta = (-deltaY / maxSwipeDistance).clamp(0.0, 1.0);
    double newSpeed = minSpeed + (normalizedDelta * (maxSpeed - minSpeed));

    newSpeed = (newSpeed * 2).round() / 2;
    newSpeed = newSpeed.clamp(minSpeed, maxSpeed).toDouble();

    if (newSpeed != _currentSpeed) {
      setState(() {
        _currentSpeed = newSpeed;
      });

      _setPlaybackRate(_currentSpeed);
      HapticFeedback.selectionClick();
    }
  }

  Widget _buildSpeedIndicator() {
    if (!_isHolding) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Align(
      alignment: Alignment.topCenter,
      child: AnimatedBuilder(
        animation: Listenable.merge([_speedScaleAnimation, _glowAnimation]),
        builder: (context, child) {
          return Transform.scale(
            scale: _speedScaleAnimation.value,
            child: Container(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.opaque(0.15),
                        border: Border.all(
                          color: colorScheme.primary
                              .opaque(_glowAnimation.value * 0.5),
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.primary
                                .opaque(_glowAnimation.value * 0.2),
                            blurRadius: 12,
                            spreadRadius: 2,
                            offset: const Offset(0, 0),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fast_forward_rounded,
                            size: 18,
                            color: colorScheme.primary.opaque(0.9),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 42,
                            child: AnymeXText(
                              '${_currentSpeed.toStringAsFixed(_currentSpeed == _currentSpeed.toInt() ? 0 : 1)}x',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                                height: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor:
                            _holdMaxSpeed > _holdMinSpeed
                                ? ((_currentSpeed - _holdMinSpeed) /
                                        (_holdMaxSpeed - _holdMinSpeed))
                                    .clamp(0.0, 1.0)
                                : 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: LinearGradient(
                              colors: [
                                colorScheme.primary.opaque(0.18),
                                colorScheme.tertiary.opaque(0.18),
                              ],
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
        },
      ),
    );
  }

  Widget _buildDragSeekHud() {
    if (!_showSeekTime) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalMs = widget.controller.episodeDuration.value.inMilliseconds;
    final progress = totalMs > 0
        ? (_dragCurrentPosition.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final isForward = _dragSeekDirection >= 0;
    final icon =
        isForward ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded;
    final accent = colorScheme.secondaryContainer;
    final container = colorScheme.secondary;
    final onContainer = colorScheme.onSecondary;
    final surface = colorScheme.surfaceContainerHighest;
    final border = colorScheme.outlineVariant.withValues(alpha: 0.34);

    return Align(
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: _showSeekTime ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: AnimatedSlide(
          offset: _showSeekTime ? Offset.zero : const Offset(0, -0.18),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: Container(
                width: 248,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: border),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.24),
                      blurRadius: 32,
                      spreadRadius: 1,
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(30),
                              color: colorScheme.secondaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: container,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              switchInCurve: Curves.easeOutBack,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animation) =>
                                  ScaleTransition(
                                scale: animation,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                              child: Icon(
                                icon,
                                key: ValueKey(icon),
                                color: onContainer,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnymeXText(
                                  PlayerUtils.formatDuration(
                                      _dragCurrentPosition),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                AnymeXText(
                                  '/ ${PlayerUtils.formatDuration(widget.controller.episodeDuration.value)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeekIndicator({
    required bool isLeft,
    required int tapCount,
    required double zoneWidthFraction,
  }) {
    if (tapCount == 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final zoneWidth = size.width * zoneWidthFraction;
    final totalSeekSeconds =
        widget.controller.playerSettings.seekDuration * tapCount;
    final tapPos = isLeft ? _lastLeftTapPos : _lastRightTapPos;
    final rippleCenter = tapPos ?? Offset(zoneWidth * 0.5, size.height * 0.5);

    return SizedBox(
      width: zoneWidth,
      height: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.horizontal(
          left: isLeft ? Radius.zero : const Radius.circular(140),
          right: isLeft ? const Radius.circular(140) : Radius.zero,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.28),
            ),
            AnimatedBuilder(
              animation: _rippleAnimationController,
              builder: (context, _) {
                final t = Curves.easeOutCubic
                    .transform(_rippleAnimationController.value);
                final radius = 24.0 + t * (zoneWidth * 1.15);
                final opacity = (1.0 - t) * 0.26;
                return Positioned(
                  left: rippleCenter.dx - radius,
                  top: rippleCenter.dy - radius,
                  child: Container(
                    width: radius * 2,
                    height: radius * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colorScheme.primary.withValues(alpha: opacity),
                    ),
                  ),
                );
              },
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _chevronAnimationController,
                    builder: (context, _) {
                      final progress = _chevronAnimationController.value;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(3, (index) {
                          final orderedIndex = isLeft ? (2 - index) : index;
                          final phase = (progress * 3 - orderedIndex).clamp(0.0, 1.0);
                          final wave = (phase < 0.5 ? phase * 2 : (1.0 - phase) * 2)
                              .clamp(0.0, 1.0);
                          final opacity = 0.35 + (wave * 0.65);
                          return Align(
                            widthFactor: 0.62,
                            child: Icon(
                              isLeft
                                  ? Icons.chevron_left_rounded
                                  : Icons.chevron_right_rounded,
                              size: 36,
                              color: Colors.white.withValues(alpha: opacity),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  AnymeXText(
                    '${isLeft ? '-' : '+'}${totalSeekSeconds}s',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      shadows: const [
                        Shadow(
                          color: Colors.black54,
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _cancelAllTapTimers() {
    _leftTapTimer?.cancel();
    _rightTapTimer?.cancel();
  }

  void _onLeftTap(TapDownDetails details) {
    if (_doubleTapPause.consumeTap()) return;
    if (widget.controller.playerSettings.seekDuration == 0 ||
        widget.controller.isLocked.value) {
      _handleSingleTap();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastRightTapTime = 0;
    if (_leftTapCount > 0 || now - _lastLeftTapTime < 250) {
      _cancelAllTapTimers();
      _lastLeftTapTime = now;
      if (_isFollowMode()) return;
      if (widget.controller.showControls.value) {
        widget.controller.toggleControls(val: false);
      }
      _handleLeftSeek(tapPosition: details.localPosition);
    } else {
      _cancelAllTapTimers();
      _lastLeftTapTime = now;
      _leftTapTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted) _handleSingleTap();
      });
    }
  }

  void _onRightTap(TapDownDetails details) {
    if (_doubleTapPause.consumeTap()) return;
    if (widget.controller.playerSettings.seekDuration == 0 ||
        widget.controller.isLocked.value) {
      _handleSingleTap();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastLeftTapTime = 0;
    if (_rightTapCount > 0 || now - _lastRightTapTime < 250) {
      _cancelAllTapTimers();
      _lastRightTapTime = now;
      if (_isFollowMode()) return;
      if (widget.controller.showControls.value) {
        widget.controller.toggleControls(val: false);
      }
      _handleRightSeek(tapPosition: details.localPosition);
    } else {
      _cancelAllTapTimers();
      _lastRightTapTime = now;
      _rightTapTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted) _handleSingleTap();
      });
    }
  }

  void _handleSingleTap() {
    if (_doubleTapPause.consumeTap()) return;
    _commitSingleTap();
  }

  void _commitSingleTap() {
    _cancelAllTapTimers();
    if (_isDragging || _isHorizontalDragging || _isHolding || _longPressStarted) {
      return;
    }
    _refocusPlayerForShortcuts();
    if (widget.controller.isLocked.value) {
      widget.controller.toggleControls();
      return;
    }
    widget.controller.toggleControls();
  }

  KeyEventResult _handleKeyboard(FocusNode node, KeyEvent event) {
    if (widget.controller.isLocked.value) return KeyEventResult.ignored;
    final shortcuts = ShortcutService.maybe;
    if (shortcuts != null &&
        ShortcutService.isSupported &&
        shortcuts.enabled.value) {
      return shortcuts.handle(event, ShortcutScope.player);
    }
    return _handleLegacyKeyboard(node, event);
  }

  KeyEventResult _handleLegacyKeyboard(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isControlPressed = HardwareKeyboard.instance.isControlPressed;
    final isShaderHotkey = !widget.controller.isNativePlayer &&
        isControlPressed &&
        (key == LogicalKeyboardKey.digit0 ||
            key == LogicalKeyboardKey.digit1 ||
            key == LogicalKeyboardKey.digit2 ||
            key == LogicalKeyboardKey.digit3 ||
            key == LogicalKeyboardKey.digit4 ||
            key == LogicalKeyboardKey.digit5 ||
            key == LogicalKeyboardKey.digit6);
    final isNavOrPlaybackKey = key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.space;

    if (!isShaderHotkey && !isNavOrPlaybackKey) {
      return KeyEventResult.ignored;
    }

    if (event is KeyUpEvent) {
      return KeyEventResult.handled;
    }

    if (event is KeyRepeatEvent) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _handleLeftSeek();
      } else if (key == LogicalKeyboardKey.arrowRight) {
        _handleRightSeek();
      }
      return KeyEventResult.handled;
    }

    if (event is KeyDownEvent) {
      if (isShaderHotkey) {
        if (key == LogicalKeyboardKey.digit1) {
          widget.controller.applyShaderByIndex(0);
        } else if (key == LogicalKeyboardKey.digit2) {
          widget.controller.applyShaderByIndex(1);
        } else if (key == LogicalKeyboardKey.digit3) {
          widget.controller.applyShaderByIndex(2);
        } else if (key == LogicalKeyboardKey.digit4) {
          widget.controller.applyShaderByIndex(3);
        } else if (key == LogicalKeyboardKey.digit5) {
          widget.controller.applyShaderByIndex(4);
        } else if (key == LogicalKeyboardKey.digit6) {
          widget.controller.applyShaderByIndex(5);
        } else if (key == LogicalKeyboardKey.digit0) {
          widget.controller.clearShaders();
        }
        return KeyEventResult.handled;
      }

      if (key == LogicalKeyboardKey.arrowLeft) {
        _handleLeftSeek();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.arrowRight) {
        _handleRightSeek();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.space) {
        widget.controller.togglePlayPause();
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final enableSwipe = _settings.enableSwipeControls;
    final enableSlide = _settings.enableSlideToSeek;
    final enableHold = _settings.enableHoldToSeek;
    final brightnessWidth = PlayerUiKeys.brightnessGestureWidth
        .get<double>(0.35)
        .clamp(0.10, 0.45);
    final volumeWidth = PlayerUiKeys.volumeGestureWidth
        .get<double>(0.35)
        .clamp(0.10, 0.45);
    final overlayWidth =
        (1.0 - brightnessWidth - volumeWidth).clamp(0.10, 0.80);

    final gestureTree = Focus(
      focusNode: _playerFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyboard,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: enableSwipe
            ? (details) {
                _cancelAllTapTimers();
                if (!_longPressStarted && !_isHolding) {
                  _isDragging = true;
                  widget.controller.onVerticalDragStart(context, details);
                } else if (_isHolding) {
                  _initialSwipeY = details.globalPosition.dy;
                }
              }
            : null,
        onVerticalDragEnd: enableSwipe
            ? (details) {
                if (!_isHolding && _isDragging) {
                  _isDragging = false;
                  widget.controller.onVerticalDragEnd(context, details);
                }
              }
            : null,
        onVerticalDragUpdate: enableSwipe
            ? (details) {
                if (_isHolding) {
                  final deltaY = details.globalPosition.dy - _initialSwipeY;
                  _updateSpeedFromSwipe(deltaY);
                } else if (_isDragging) {
                  widget.controller.onVerticalDragUpdate(context, details);
                }
              }
            : null,
        onHorizontalDragStart: enableSlide ? _onHorizontalDragStart : null,
        onHorizontalDragUpdate: enableSlide ? _onHorizontalDragUpdate : null,
        onHorizontalDragEnd: enableSlide ? _onHorizontalDragEnd : null,
        onHorizontalDragCancel: enableSlide ? _onHorizontalDragCancel : null,
        onLongPressStart: enableHold
            ? (details) {
                _initialSwipeY = details.globalPosition.dy;
                _startHold();
              }
            : null,
        onLongPressEnd: enableHold ? (_) => _endHold() : null,
        onLongPressCancel: enableHold ? _endHold : null,
        onLongPressMoveUpdate: enableHold
            ? (details) {
                if (_isHolding) {
                  final deltaY = details.globalPosition.dy - _initialSwipeY;
                  _updateSpeedFromSwipe(deltaY);
                }
              }
            : null,
        child: Container(
          color: Colors.transparent,
          child: Stack(
            children: [
              Row(
                children: [
                  Expanded(
                    flex: (brightnessWidth * 100).round(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapDown: _onLeftTap,
                      child: Container(color: Colors.transparent),
                    ),
                  ),
                  Expanded(
                    flex: (overlayWidth * 100).round(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _handleSingleTap,
                      child: Container(color: Colors.transparent),
                    ),
                  ),
                  Expanded(
                    flex: (volumeWidth * 100).round(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapDown: _onRightTap,
                      child: Container(color: Colors.transparent),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: _buildSeekIndicator(
                    isLeft: true,
                    tapCount: _leftTapCount,
                    zoneWidthFraction: brightnessWidth,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: _buildSeekIndicator(
                    isLeft: false,
                    tapCount: _rightTapCount,
                    zoneWidthFraction: volumeWidth,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: MediaQuery.sizeOf(context).height * 0.05,
                child: IgnorePointer(child: _buildSpeedIndicator()),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: IgnorePointer(child: _buildDragSeekHud()),
              ),
            ],
          ),
        ),
      ),
    );

    return Positioned.fill(
      child: Obx(
        () => MouseRegion(
          cursor: widget.controller.showControls.value
              ? SystemMouseCursors.basic
              : SystemMouseCursors.none,
          onHover: (_) {
            if (!Platform.isAndroid && !Platform.isIOS) {
              widget.controller.toggleControls(val: true);
            }
          },
          child: gestureTree,
        ),
      ),
    );
  }
}
