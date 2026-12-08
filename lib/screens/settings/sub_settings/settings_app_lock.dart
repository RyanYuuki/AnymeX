import 'dart:math' as math;
import 'package:anymex/controllers/security/app_lock_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class SettingsAppLock extends StatefulWidget {
  const SettingsAppLock({super.key});

  @override
  State<SettingsAppLock> createState() => _SettingsAppLockState();
}

class _SettingsAppLockState extends State<SettingsAppLock> {
  final AppLockController _controller = Get.find<AppLockController>();

  final List<Map<String, dynamic>> _timeoutOptions = [
    {'title': 'Immediately', 'seconds': 0, 'subtitle': 'Lock as soon as app goes to background'},
    {'title': '30 seconds', 'seconds': 30, 'subtitle': 'Lock after 30 seconds in background'},
    {'title': '1 minute', 'seconds': 60, 'subtitle': 'Lock after 1 minute in background'},
    {'title': '2 minutes', 'seconds': 120, 'subtitle': 'Lock after 2 minutes in background'},
    {'title': '5 minutes', 'seconds': 300, 'subtitle': 'Lock after 5 minutes in background'},
    {'title': '15 minutes', 'seconds': 900, 'subtitle': 'Lock after 15 minutes in background'},
    {'title': '30 minutes', 'seconds': 1800, 'subtitle': 'Lock after 30 minutes in background'},
    {'title': '1 hour', 'seconds': 3600, 'subtitle': 'Lock after 1 hour in background'},
    {'title': 'On App Restart Only', 'seconds': -1, 'subtitle': 'Only lock when app is closed and reopened'},
    {'title': 'Never', 'seconds': -2, 'subtitle': 'Never auto-lock (lock manually only)'},
  ];

  String _getTimeoutTitle(int seconds) {
    for (final opt in _timeoutOptions) {
      if (opt['seconds'] == seconds) return opt['title'] as String;
    }
    return '$seconds seconds';
  }

  String _getLockTypeName(AppLockType type) {
    switch (type) {
      case AppLockType.pin4:
        return '4-Digit PIN';
      case AppLockType.pin6:
        return '6-Digit PIN';
      case AppLockType.pattern:
        return 'Pattern Lock';
    }
  }

  String _getDotStyleName(PatternDotStyle style) {
    switch (style) {
      case PatternDotStyle.circle:
        return 'Classic Circle';
      case PatternDotStyle.glow:
        return 'Glowing Orb';
      case PatternDotStyle.diamond:
        return 'Neon Diamond';
      case PatternDotStyle.heart:
        return 'Anime Heart';
      case PatternDotStyle.star:
        return 'Anime Star';
    }
  }

  String _getPatternDotName(int dotIndex) {
    final names = [
      'Top-Left (1)',
      'Top-Center (2)',
      'Top-Right (3)',
      'Middle-Left (4)',
      'Center Dot (5)',
      'Middle-Right (6)',
      'Bottom-Left (7)',
      'Bottom-Center (8)',
      'Bottom-Right (9)',
    ];
    if (dotIndex >= 0 && dotIndex < names.length) {
      return names[dotIndex];
    }
    return 'Dot ${dotIndex + 1}';
  }

  void _showInitialLockTypeDialog() {
    AnymeXDialog(
      title: 'Choose Lock Type',
      showCancelButton: false,
      confirmText: context.l10n.cancel,
      onConfirm: () {},
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AnymeXText(
              'Select how you would like to secure AnymeX:',
              size: 12,
              color: context.colors.onSurfaceVariant,
            ),
          ),
          AnymeXTile(
            icon: Icons.pin_rounded,
            title: '4-Digit PIN',
            subtitle: 'Fast and convenient numeric lock',
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            onTap: () {
              Navigator.of(context).pop();
              _showSetPinDialog(isInitialEnable: true, pinLength: 4);
            },
          ),
          AnymeXTile(
            icon: Icons.password_rounded,
            title: '6-Digit PIN',
            subtitle: 'Enhanced security numeric passcode',
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            onTap: () {
              Navigator.of(context).pop();
              _showSetPinDialog(isInitialEnable: true, pinLength: 6);
            },
          ),
          AnymeXTile(
            icon: Icons.pattern_rounded,
            title: 'Pattern Lock (3×3 Grid)',
            subtitle: 'Gesture-based connected pattern',
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            onTap: () {
              Navigator.of(context).pop();
              _showSetPatternDialog(isInitialEnable: true);
            },
          ),
        ],
      ),
    ).show(context);
  }

  void _showLockTypeDialog() {
    final options = <Map<String, dynamic>>[
      {
        'type': AppLockType.pin4,
        'title': '4-Digit PIN',
        'subtitle': 'Fast and convenient numeric lock',
      },
      {
        'type': AppLockType.pin6,
        'title': '6-Digit PIN',
        'subtitle': 'Enhanced security numeric passcode',
      },
      {
        'type': AppLockType.pattern,
        'title': 'Pattern Lock (3×3 Grid)',
        'subtitle': 'Gesture-based connected pattern',
      },
    ];

    AnymeXDialog(
      title: 'Select Lock Type',
      showCancelButton: false,
      confirmText: context.l10n.cancel,
      onConfirm: () {},
      contentWidget: AnymeXTileBuilder<Map<String, dynamic>>(
        items: options,
        isRadio: true,
        isSelected: (opt) => _controller.lockType.value == opt['type'],
        getTitle: (opt) => opt['title'] as String,
        getSubtitle: (opt) => opt['subtitle'] as String,
        onItemPressed: (opt) {
          final type = opt['type'] as AppLockType;
          Navigator.of(context).pop();
          if (_controller.lockType.value == type) return;
          if (type == AppLockType.pin4) {
            _showSetPinDialog(isInitialEnable: false, pinLength: 4);
          } else if (type == AppLockType.pin6) {
            _showSetPinDialog(isInitialEnable: false, pinLength: 6);
          } else {
            _showSetPatternDialog(isInitialEnable: false);
          }
        },
      ),
    ).show(context);
  }

  void _showSetPinDialog(
      {required bool isInitialEnable, required int pinLength}) {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AnymeXDialog(
          title: isInitialEnable
              ? 'Set $pinLength-Digit PIN'
              : 'Enter New $pinLength-Digit PIN',
          confirmText: 'Save PIN',
          cancelText: context.l10n.cancel,
          autoDismiss: false,
          contentWidget: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXText(
                'Enter $pinLength-digit PIN',
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: pinLength,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: '•' * pinLength,
                  counterText: '',
                  filled: true,
                  fillColor: context.colors.surfaceContainer,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setDialogState(() => errorText = null),
              ),
              const SizedBox(height: 14),
              AnymeXText(
                'Confirm $pinLength-digit PIN',
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: pinLength,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: '•' * pinLength,
                  counterText: '',
                  filled: true,
                  fillColor: context.colors.surfaceContainer,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  errorText: errorText,
                ),
                onChanged: (_) => setDialogState(() => errorText = null),
              ),
            ],
          ),
          onConfirm: () {
            final pin = pinController.text.trim();
            final confirm = confirmController.text.trim();

            if (pin.length != pinLength) {
              setDialogState(
                  () => errorText = 'PIN must be exactly $pinLength digits');
              return;
            }
            if (pin != confirm) {
              setDialogState(() => errorText = 'PINs do not match');
              return;
            }

            final lockType =
                pinLength == 6 ? AppLockType.pin6 : AppLockType.pin4;
            _controller.setLockType(lockType);

            if (isInitialEnable) {
              _controller.enableAppLock(pin);
              snackBar('App Lock enabled successfully!');
            } else {
              _controller.updatePin(pin);
              snackBar('PIN updated successfully!');
            }
            Navigator.of(dialogCtx).pop();
          },
        ),
      ),
    );
  }

  void _showSetPatternDialog({required bool isInitialEnable}) {
    String? firstPattern;
    String status = 'Draw your pattern (connect at least 4 dots)';
    String? errorMessage;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AnymeXDialog(
          title: isInitialEnable ? 'Set Pattern Lock' : 'Change Pattern Lock',
          showCancelButton: false,
          confirmText: 'Cancel',
          onConfirm: () {},
          contentWidget: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnymeXText(
                status,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: errorMessage != null
                      ? context.colors.error
                      : context.colors.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 4),
                AnymeXText(
                  errorMessage!,
                  size: 11,
                  color: context.colors.error,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 16),
              _PatternSetupCanvas(
                dotStyle: _controller.patternDotStyle.value,
                showTrail: _controller.showPatternTrail.value,
                primaryColor: context.colors.primary,
                dotColor: context.colors.onSurfaceVariant
                    .opaque(0.35, iReallyMeanIt: true),
                onPatternComplete: (dots) {
                  final patternStr = dots.join('-');
                  if (dots.length < 4) {
                    setDialogState(() {
                      errorMessage = 'Connect at least 4 dots';
                    });
                    return;
                  }

                  if (firstPattern == null) {
                    setDialogState(() {
                      firstPattern = patternStr;
                      status = 'Draw pattern again to confirm';
                      errorMessage = null;
                    });
                  } else {
                    if (patternStr == firstPattern) {
                      _controller.setLockType(AppLockType.pattern);
                      if (isInitialEnable) {
                        _controller.enableAppLock(patternStr);
                        snackBar('Pattern Lock enabled successfully!');
                      } else {
                        _controller.updatePin(patternStr);
                        snackBar('Pattern Lock updated successfully!');
                      }
                      Navigator.of(dialogCtx).pop();
                    } else {
                      setDialogState(() {
                        firstPattern = null;
                        status = 'Draw your pattern (connect at least 4 dots)';
                        errorMessage = 'Patterns did not match. Try again.';
                      });
                    }
                  }
                },
              ),
              const SizedBox(height: 12),
              if (firstPattern != null)
                TextButton.icon(
                  onPressed: () {
                    setDialogState(() {
                      firstPattern = null;
                      status = 'Draw your pattern (connect at least 4 dots)';
                      errorMessage = null;
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const AnymeXText('Redo Pattern',
                      style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDisableLockDialog() {
    if (_controller.lockType.value == AppLockType.pattern) {
      String? errorText;
      showDialog(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AnymeXDialog(
            title: 'Disable App Lock',
            showCancelButton: false,
            confirmText: 'Cancel',
            onConfirm: () {},
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXText(
                  'Draw your current pattern to turn off App Lock:',
                  style: TextStyle(
                    fontSize: 13,
                    color: errorText != null
                        ? context.colors.error
                        : context.colors.onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                _PatternSetupCanvas(
                  dotStyle: _controller.patternDotStyle.value,
                  showTrail: _controller.showPatternTrail.value,
                  primaryColor: context.colors.primary,
                  dotColor: context.colors.onSurfaceVariant
                      .opaque(0.35, iReallyMeanIt: true),
                  onPatternComplete: (dots) {
                    final patternStr = dots.join('-');
                    if (_controller.verifyPin(patternStr)) {
                      Navigator.of(dialogCtx).pop();
                      _controller.disableAppLock();
                      snackBar('App Lock disabled.');
                    } else {
                      setDialogState(() => errorText = 'Incorrect pattern');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final pinController = TextEditingController();
      String? errorText;
      final pinLength =
          _controller.lockType.value == AppLockType.pin6 ? 6 : 4;

      showDialog(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (context, setDialogState) => AnymeXDialog(
            title: 'Disable App Lock',
            confirmText: 'Disable',
            cancelText: context.l10n.cancel,
            autoDismiss: false,
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  'Enter current $pinLength-digit PIN to turn off App Lock:',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinController,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: pinLength,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    hintText: '•' * pinLength,
                    counterText: '',
                    filled: true,
                    fillColor: context.colors.surfaceContainer,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    errorText: errorText,
                  ),
                  onChanged: (_) => setDialogState(() => errorText = null),
                ),
              ],
            ),
            onConfirm: () {
              final pin = pinController.text.trim();
              if (_controller.verifyPin(pin)) {
                Navigator.of(dialogCtx).pop();
                _controller.disableAppLock();
                snackBar('App Lock disabled.');
              } else {
                setDialogState(() => errorText = 'Incorrect PIN');
              }
            },
          ),
        ),
      );
    }
  }

  void _showChangeLockDialog() {
    if (_controller.lockType.value == AppLockType.pattern) {
      String? errorText;
      showDialog(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AnymeXDialog(
            title: 'Verify Current Pattern',
            showCancelButton: false,
            confirmText: 'Cancel',
            onConfirm: () {},
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXText(
                  'Draw your current pattern to proceed:',
                  style: TextStyle(
                    fontSize: 13,
                    color: errorText != null
                        ? context.colors.error
                        : context.colors.onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                _PatternSetupCanvas(
                  dotStyle: _controller.patternDotStyle.value,
                  showTrail: _controller.showPatternTrail.value,
                  primaryColor: context.colors.primary,
                  dotColor: context.colors.onSurfaceVariant
                      .opaque(0.35, iReallyMeanIt: true),
                  onPatternComplete: (dots) {
                    final patternStr = dots.join('-');
                    if (_controller.verifyPin(patternStr)) {
                      Navigator.of(dialogCtx).pop();
                      _showSetPatternDialog(isInitialEnable: false);
                    } else {
                      setDialogState(() => errorText = 'Incorrect pattern');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final oldPinController = TextEditingController();
      String? errorText;
      final pinLength =
          _controller.lockType.value == AppLockType.pin6 ? 6 : 4;

      showDialog(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (context, setDialogState) => AnymeXDialog(
            title: 'Verify Current PIN',
            confirmText: 'Next',
            cancelText: context.l10n.cancel,
            autoDismiss: false,
            contentWidget: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  'Enter your current $pinLength-digit PIN to proceed:',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: oldPinController,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: pinLength,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    hintText: '•' * pinLength,
                    counterText: '',
                    filled: true,
                    fillColor: context.colors.surfaceContainer,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    errorText: errorText,
                  ),
                  onChanged: (_) => setDialogState(() => errorText = null),
                ),
              ],
            ),
            onConfirm: () {
              final oldPin = oldPinController.text.trim();
              if (_controller.verifyPin(oldPin)) {
                Navigator.of(dialogCtx).pop();
                _showSetPinDialog(
                    isInitialEnable: false, pinLength: pinLength);
              } else {
                setDialogState(() => errorText = 'Incorrect PIN');
              }
            },
          ),
        ),
      );
    }
  }

  void _showDotStylePicker() {
    AnymeXDialog(
      title: context.l10n.patternDotStyle,
      showCancelButton: false,
      confirmText: context.l10n.actionClose,
      onConfirm: () {},
      contentWidget: AnymeXTileBuilder<PatternDotStyle>(
        items: PatternDotStyle.values,
        isRadio: true,
        isSelected: (style) => _controller.patternDotStyle.value == style,
        getTitle: _getDotStyleName,
        onItemPressed: (style) {
          _controller.setPatternDotStyle(style);
          Navigator.of(context).pop();
        },
      ),
    ).show(context);
  }

  void _showSecretPinDigitPicker() {
    AnymeXDialog(
      title: 'Emergency Secret Key',
      showCancelButton: false,
      confirmText: context.l10n.actionClose,
      onConfirm: () {},
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AnymeXText(
            'Select which number on the keypad triggers the emergency reset when held for 5 seconds:',
            size: 12,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: List.generate(10, (index) {
              final digit = index.toString();
              return Obx(() {
                final isSelected = _controller.secretPinDigit.value == digit;
                return InkWell(
                  borderRadius: BorderRadius.circular(25),
                  onTap: () {
                    _controller.setSecretPinDigit(digit);
                    Navigator.of(context).pop();
                    snackBar('Secret reset key set to $digit');
                  },
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? context.colors.primary
                          : context.colors.surfaceContainerHighest
                              .opaque(0.5, iReallyMeanIt: true),
                    ),
                    child: Center(
                      child: AnymeXText(
                        digit,
                        size: 18,
                        variant: TextVariant.bold,
                        color: isSelected
                            ? context.colors.onPrimary
                            : context.colors.onSurface,
                      ),
                    ),
                  ),
                );
              });
            }),
          ),
        ],
      ),
    ).show(context);
  }

  void _showSecretPatternDotPicker() {
    AnymeXDialog(
      title: 'Emergency Secret Dot',
      showCancelButton: false,
      confirmText: context.l10n.actionClose,
      onConfirm: () {},
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AnymeXText(
            'Select which dot on the 3×3 pattern grid triggers the emergency reset when held for 5 seconds:',
            size: 12,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 180,
            height: 180,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
              ),
              itemCount: 9,
              itemBuilder: (ctx, index) {
                return Obx(() {
                  final isSelected =
                      _controller.secretPatternDot.value == index;
                  return InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () {
                      _controller.setSecretPatternDot(index);
                      Navigator.of(context).pop();
                      snackBar(
                          'Secret reset dot set to ${_getPatternDotName(index)}');
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? context.colors.primary
                            : context.colors.surfaceContainerHighest
                                .opaque(0.5, iReallyMeanIt: true),
                        border: Border.all(
                          color: isSelected
                              ? context.colors.primary
                              : context.colors.outline
                                  .opaque(0.2, iReallyMeanIt: true),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: AnymeXText(
                          '${index + 1}',
                          size: 15,
                          variant: TextVariant.bold,
                          color: isSelected
                              ? context.colors.onPrimary
                              : context.colors.onSurface,
                        ),
                      ),
                    ),
                  );
                });
              },
            ),
          ),
        ],
      ),
    ).show(context);
  }

  void _showTimeoutPicker() {
    AnymeXDialog(
      title: 'Auto-Lock Timeout',
      showCancelButton: false,
      confirmText: context.l10n.actionClose,
      onConfirm: () {},
      contentWidget: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.55,
        ),
        child: SingleChildScrollView(
          child: AnymeXTileBuilder<Map<String, dynamic>>(
            items: _timeoutOptions,
            isRadio: true,
            isSelected: (opt) =>
                _controller.timeoutSeconds.value == opt['seconds'],
            getTitle: (opt) => opt['title'] as String,
            getSubtitle: (opt) => opt['subtitle'] as String,
            onItemPressed: (opt) {
              _controller.setTimeoutSeconds(opt['seconds'] as int);
              Navigator.of(context).pop();
            },
          ),
        ),
      ),
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.securityAppLock,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx),
            16.0,
            30.0,
          ),
          child: Obx(
            () => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXSectionBuilder(
                  title: 'App Protection',
                  children: [
                    AnymeXTile.toggle(
                      icon: Icons.lock_outline_rounded,
                      title: context.l10n.appLock,
                      subtitle: _controller.isEnabled.value
                          ? 'Protection is active with ${_getLockTypeName(_controller.lockType.value)}'
                          : 'Lock AnymeX with PIN, Pattern, or Biometrics',
                      value: _controller.isEnabled.value,
                      onChanged: (val) {
                        if (val) {
                          _showInitialLockTypeDialog();
                        } else {
                          _showDisableLockDialog();
                        }
                      },
                    ),
                    if (_controller.isEnabled.value) ...[
                      AnymeXTile(
                        icon: Icons.lock_clock_rounded,
                        title: context.l10n.lockType,
                        subtitle:
                            _getLockTypeName(_controller.lockType.value),
                        onTap: _showLockTypeDialog,
                      ),
                      AnymeXTile(
                        icon: Icons.password_rounded,
                        title: _controller.lockType.value ==
                                AppLockType.pattern
                            ? 'Change Pattern'
                            : 'Change PIN',
                        subtitle: _controller.lockType.value ==
                                AppLockType.pattern
                            ? 'Update your 3×3 pattern lock'
                            : 'Update your security PIN',
                        onTap: _showChangeLockDialog,
                      ),
                      if (_controller.isBiometricsSupported.value)
                        AnymeXTile.toggle(
                          icon: _controller.biometricIcon,
                          title: _controller.biometricDisplayName,
                          subtitle:
                              'Unlock quickly using ${_controller.biometricDisplayName}',
                          value: _controller.biometricsEnabled.value,
                          onChanged: (val) async {
                            if (val) {
                              final verified =
                                  await _controller.authenticateBiometric(
                                reason:
                                    'Scan fingerprint or face to enable Biometric Unlock',
                              );
                              if (verified) {
                                _controller.setBiometricsEnabled(true);
                                snackBar('Biometric unlock enabled');
                              } else {
                                snackBar(
                                    'Biometric verification cancelled or failed');
                              }
                            } else {
                              _controller.setBiometricsEnabled(false);
                            }
                          },
                        ),
                    ],
                  ],
                ),
                if (_controller.isEnabled.value) ...[
                  if (_controller.lockType.value ==
                      AppLockType.pattern) ...[
                    AnymeXSectionBuilder(
                      title: 'Pattern Customization',
                      children: [
                        AnymeXTile(
                          icon: Icons.scatter_plot_rounded,
                          title: context.l10n.patternDotStyle,
                          subtitle: _getDotStyleName(
                              _controller.patternDotStyle.value),
                          onTap: _showDotStylePicker,
                        ),
                        AnymeXTile.toggle(
                          icon: Icons.gesture_rounded,
                          title: context.l10n.showPatternTrail,
                          subtitle:
                              'Display connecting lines while drawing pattern',
                          value: _controller.showPatternTrail.value,
                          onChanged: (val) {
                            _controller.setShowPatternTrail(val);
                          },
                        ),
                      ],
                    ),
                  ],
                  AnymeXSectionBuilder(
                    title: 'Emergency Recovery',
                    children: [
                      AnymeXTile.toggle(
                        icon: Icons.restore_rounded,
                        title: context.l10n.allowEmergencyReset,
                        subtitle:
                            'Enable secret 5s hold bypass to safely reset lock',
                        value: _controller.allowEmergencyReset.value,
                        onChanged: (val) {
                          _controller.setAllowEmergencyReset(val);
                        },
                      ),
                      if (_controller.allowEmergencyReset.value) ...[
                        if (_controller.lockType.value ==
                            AppLockType.pattern)
                          AnymeXTile(
                            icon: Icons.touch_app_rounded,
                            title: 'Secret Emergency Dot',
                            subtitle: _getPatternDotName(
                                _controller.secretPatternDot.value),
                            onTap: _showSecretPatternDotPicker,
                          )
                        else
                          AnymeXTile(
                            icon: Icons.pin_drop_rounded,
                            title: 'Secret Emergency Key',
                            subtitle:
                                'Key ${_controller.secretPinDigit.value} (press & hold for 5s)',
                            onTap: _showSecretPinDigitPicker,
                          ),
                        Container(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.colors.primary
                                .opaque(0.08, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: context.colors.primary
                                  .opaque(0.18, iReallyMeanIt: true),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: context.colors.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AnymeXText(
                                  _controller.lockType.value ==
                                          AppLockType.pattern
                                      ? 'If forgotten, press & hold ${_getPatternDotName(_controller.secretPatternDot.value)} for 5s to safely reset. Your downloads, library, and account logins will be preserved.'
                                      : 'If forgotten, press & hold "${_controller.secretPinDigit.value}" for 5s to safely reset. Your downloads, library, and account logins will be preserved.',
                                  size: 11,
                                  color: context.colors.onSurfaceVariant,
                                  maxLines: 4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  AnymeXSectionBuilder(
                    title: 'Lock Behavior',
                    children: [
                      AnymeXTile(
                        icon: Icons.timer_outlined,
                        title: context.l10n.lockAfter,
                        subtitle: _getTimeoutTitle(
                            _controller.timeoutSeconds.value),
                        onTap: _showTimeoutPicker,
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.shield_outlined,
                        title: context.l10n.privacyScreenInAppSwitcher,
                        subtitle:
                            'Hide app content with privacy blur when switching apps',
                        value: _controller.hideInRecentApps.value,
                        onChanged: (val) {
                          _controller.setHideInRecentApps(val);
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.notifications_paused_outlined,
                        title: context.l10n.lockOnNotificationShade,
                        subtitle:
                            'Also lock when pulling down the status bar or notification panel',
                        value: _controller.lockOnNotificationShade.value,
                        onChanged: (val) {
                          _controller.setLockOnNotificationShade(val);
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.vibration_rounded,
                        title: context.l10n.hapticFeedback,
                        subtitle:
                            'Vibrate when pressing keypad or drawing pattern',
                        value: _controller.hapticsEnabled.value,
                        onChanged: (val) {
                          _controller.setHapticsEnabled(val);
                        },
                      ),
                    ],
                  ),
                  AnymeXSectionBuilder(
                    title: 'Instant Action',
                    children: [
                      AnymeXTile(
                        icon: Icons.lock_clock_rounded,
                        title: context.l10n.lockAppNow,
                        subtitle:
                            'Immediately lock AnymeX to test lock screen & custom dots',
                        onTap: () {
                          _controller.lockManually();
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PatternSetupCanvas extends StatefulWidget {
  final PatternDotStyle dotStyle;
  final bool showTrail;
  final Color primaryColor;
  final Color dotColor;
  final ValueChanged<List<int>> onPatternComplete;

  const _PatternSetupCanvas({
    required this.dotStyle,
    required this.showTrail,
    required this.primaryColor,
    required this.dotColor,
    required this.onPatternComplete,
  });

  @override
  State<_PatternSetupCanvas> createState() => _PatternSetupCanvasState();
}

class _PatternSetupCanvasState extends State<_PatternSetupCanvas> {
  final List<int> _selectedDots = [];
  Offset? _currentTouch;

  Offset? _lastTouchPos;

  int? _getIntermediateDot(int a, int b) {
    final rowA = a ~/ 3, colA = a % 3;
    final rowB = b ~/ 3, colB = b % 3;
    final dRow = (rowA - rowB).abs();
    final dCol = (colA - colB).abs();
    if ((dRow == 0 && dCol == 2) ||
        (dRow == 2 && dCol == 0) ||
        (dRow == 2 && dCol == 2)) {
      final midRow = (rowA + rowB) ~/ 2;
      final midCol = (colA + colB) ~/ 2;
      return midRow * 3 + midCol;
    }
    return null;
  }

  void _onPanStart(DragStartDetails details, BoxConstraints constraints) {
    _lastTouchPos = details.localPosition;
    _handleTouch(details.localPosition, constraints.maxWidth, isStart: true);
  }

  void _onPanUpdate(DragUpdateDetails details, BoxConstraints constraints) {
    _handleTouch(details.localPosition, constraints.maxWidth);
  }

  void _onPanEnd(DragEndDetails details) {
    _lastTouchPos = null;
    if (_selectedDots.isNotEmpty) {
      widget.onPatternComplete(List<int>.from(_selectedDots));
    }
    setState(() {
      _selectedDots.clear();
      _currentTouch = null;
    });
  }

  void _handleTouch(Offset localPos, double size, {bool isStart = false}) {
    final cellSize = size / 3;
    const hitRadius = 40.0;

    int? checkHit(Offset pos) {
      for (int i = 0; i < 9; i++) {
        final row = i ~/ 3;
        final col = i % 3;
        final center = Offset((col + 0.5) * cellSize, (row + 0.5) * cellSize);
        if ((pos - center).distance <= hitRadius) {
          return i;
        }
      }
      return null;
    }

    final List<int> newlyHitDots = [];
    if (!isStart && _lastTouchPos != null) {
      final dist = (localPos - _lastTouchPos!).distance;
      final steps = (dist / 14).ceil().clamp(1, 10);
      for (int s = 1; s <= steps; s++) {
        final samplePos = Offset.lerp(_lastTouchPos!, localPos, s / steps)!;
        final hit = checkHit(samplePos);
        if (hit != null &&
            !_selectedDots.contains(hit) &&
            !newlyHitDots.contains(hit)) {
          newlyHitDots.add(hit);
        }
      }
    } else {
      final hit = checkHit(localPos);
      if (hit != null && !_selectedDots.contains(hit)) {
        newlyHitDots.add(hit);
      }
    }

    _lastTouchPos = localPos;

    if (newlyHitDots.isNotEmpty) {
      final controller = Get.find<AppLockController>();
      controller.vibrateLight();
      setState(() {
        for (final hit in newlyHitDots) {
          if (_selectedDots.isNotEmpty) {
            final last = _selectedDots.last;
            final intermediate = _getIntermediateDot(last, hit);
            if (intermediate != null && !_selectedDots.contains(intermediate)) {
              _selectedDots.add(intermediate);
            }
          }
          if (!_selectedDots.contains(hit)) {
            _selectedDots.add(hit);
          }
        }
        _currentTouch = localPos;
      });
    } else {
      setState(() {
        _currentTouch = localPos;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const double size = 260;
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              onPanStart: (d) => _onPanStart(d, constraints),
              onPanUpdate: (d) => _onPanUpdate(d, constraints),
              onPanEnd: _onPanEnd,
              child: CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _PatternSetupPainter(
                  selectedDots: _selectedDots,
                  currentTouch: _currentTouch,
                  primaryColor: widget.primaryColor,
                  dotColor: widget.dotColor,
                  dotStyle: widget.dotStyle,
                  showTrail: widget.showTrail,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PatternSetupPainter extends CustomPainter {
  final List<int> selectedDots;
  final Offset? currentTouch;
  final Color primaryColor;
  final Color dotColor;
  final PatternDotStyle dotStyle;
  final bool showTrail;

  _PatternSetupPainter({
    required this.selectedDots,
    required this.currentTouch,
    required this.primaryColor,
    required this.dotColor,
    required this.dotStyle,
    required this.showTrail,
  });

  void _drawDiamond(Canvas canvas, Offset center, double size, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy - size)
      ..lineTo(center.dx + size, center.dy)
      ..lineTo(center.dx, center.dy + size)
      ..lineTo(center.dx - size, center.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawHeart(Canvas canvas, Offset center, double size, Paint paint) {
    final path = Path();
    final s = size;
    path.moveTo(center.dx, center.dy + s * 0.6);
    path.cubicTo(
      center.dx - s * 1.1,
      center.dy - s * 0.1,
      center.dx - s * 1.1,
      center.dy - s * 0.8,
      center.dx,
      center.dy - s * 0.3,
    );
    path.cubicTo(
      center.dx + s * 1.1,
      center.dy - s * 0.8,
      center.dx + s * 1.1,
      center.dy - s * 0.1,
      center.dx,
      center.dy + s * 0.6,
    );
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawStar(Canvas canvas, Offset center, double outerR, double innerR,
      Paint paint) {
    final path = Path();
    const points = 5;
    const step = math.pi / points;
    for (int i = 0; i < points * 2; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = i * step - math.pi / 2;
      final x = center.dx + r * math.cos(angle);
      final y = center.dy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cellSize = size.width / 3;

    final List<Offset> dotCenters = List.generate(9, (i) {
      final row = i ~/ 3;
      final col = i % 3;
      return Offset((col + 0.5) * cellSize, (row + 0.5) * cellSize);
    });

    if (showTrail && selectedDots.length > 1) {
      final linePaint = Paint()
        ..color = primaryColor.opaque(0.7, iReallyMeanIt: true)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;

      for (int i = 0; i < selectedDots.length - 1; i++) {
        canvas.drawLine(
          dotCenters[selectedDots[i]],
          dotCenters[selectedDots[i + 1]],
          linePaint,
        );
      }
    }

    if (showTrail && selectedDots.isNotEmpty && currentTouch != null) {
      final rubberBandPaint = Paint()
        ..color = primaryColor.opaque(0.5, iReallyMeanIt: true)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        dotCenters[selectedDots.last],
        currentTouch!,
        rubberBandPaint,
      );
    }

    for (int i = 0; i < 9; i++) {
      final center = dotCenters[i];
      final isSelected = selectedDots.contains(i);

      if (isSelected) {
        switch (dotStyle) {
          case PatternDotStyle.circle:
            final outerPaint = Paint()
              ..color = primaryColor.opaque(0.2, iReallyMeanIt: true)
              ..style = PaintingStyle.fill;
            canvas.drawCircle(center, 18, outerPaint);

            final ringPaint = Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0;
            canvas.drawCircle(center, 18, ringPaint);

            final innerPaint = Paint()..color = primaryColor;
            canvas.drawCircle(center, 6, innerPaint);
            break;

          case PatternDotStyle.glow:
            final glowPaint = Paint()
              ..color = primaryColor.opaque(0.3, iReallyMeanIt: true)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
            canvas.drawCircle(center, 20, glowPaint);

            final ringPaint = Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0;
            canvas.drawCircle(center, 16, ringPaint);

            final corePaint = Paint()..color = primaryColor;
            canvas.drawCircle(center, 7, corePaint);
            break;

          case PatternDotStyle.diamond:
            final outerPaint = Paint()
              ..color = primaryColor.opaque(0.2, iReallyMeanIt: true)
              ..style = PaintingStyle.fill;
            _drawDiamond(canvas, center, 18, outerPaint);

            final ringPaint = Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0;
            _drawDiamond(canvas, center, 18, ringPaint);

            final innerPaint = Paint()..color = primaryColor;
            _drawDiamond(canvas, center, 6, innerPaint);
            break;

          case PatternDotStyle.heart:
            final outerPaint = Paint()
              ..color = primaryColor.opaque(0.25, iReallyMeanIt: true)
              ..style = PaintingStyle.fill;
            _drawHeart(canvas, center, 15, outerPaint);

            final ringPaint = Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0;
            _drawHeart(canvas, center, 15, ringPaint);

            final innerPaint = Paint()..color = primaryColor;
            _drawHeart(canvas, center, 7, innerPaint);
            break;

          case PatternDotStyle.star:
            final outerPaint = Paint()
              ..color = primaryColor.opaque(0.25, iReallyMeanIt: true)
              ..style = PaintingStyle.fill;
            _drawStar(canvas, center, 18, 9, outerPaint);

            final ringPaint = Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0;
            _drawStar(canvas, center, 18, 9, ringPaint);

            final innerPaint = Paint()..color = primaryColor;
            _drawStar(canvas, center, 7, 3.5, innerPaint);
            break;
        }
      } else {
        switch (dotStyle) {
          case PatternDotStyle.circle:
            final dotPaint = Paint()..color = dotColor;
            canvas.drawCircle(center, 5, dotPaint);
            break;

          case PatternDotStyle.glow:
            final glowPaint = Paint()
              ..color = dotColor.opaque(0.25, iReallyMeanIt: true)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
            canvas.drawCircle(center, 8, glowPaint);
            final dotPaint = Paint()..color = dotColor;
            canvas.drawCircle(center, 4, dotPaint);
            break;

          case PatternDotStyle.diamond:
            final dotPaint = Paint()..color = dotColor;
            _drawDiamond(canvas, center, 5, dotPaint);
            break;

          case PatternDotStyle.heart:
            final dotPaint = Paint()..color = dotColor;
            _drawHeart(canvas, center, 5, dotPaint);
            break;

          case PatternDotStyle.star:
            final dotPaint = Paint()..color = dotColor;
            _drawStar(canvas, center, 6, 3, dotPaint);
            break;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PatternSetupPainter oldDelegate) {
    return true;
  }
}
