import 'dart:io';

import 'package:flutter/services.dart';

/// A single key combination, e.g. `Ctrl+Shift+K` or `Space`.
///
/// Stored by [LogicalKeyboardKey.keyId] so it survives restarts and is
/// independent of the key label.
class ShortcutBinding {
  final int keyId;
  final bool ctrl;
  final bool alt;
  final bool shift;
  final bool meta;

  const ShortcutBinding(
    this.keyId, {
    this.ctrl = false,
    this.alt = false,
    this.shift = false,
    this.meta = false,
  });

  /// Plain key without modifiers.
  factory ShortcutBinding.key(LogicalKeyboardKey key,
          {bool ctrl = false,
          bool alt = false,
          bool shift = false,
          bool meta = false}) =>
      ShortcutBinding(key.keyId,
          ctrl: ctrl, alt: alt, shift: shift, meta: meta);

  /// "Primary" modifier: Cmd on macOS, Ctrl everywhere else.
  factory ShortcutBinding.mod(LogicalKeyboardKey key,
          {bool alt = false, bool shift = false}) =>
      Platform.isMacOS
          ? ShortcutBinding(key.keyId, meta: true, alt: alt, shift: shift)
          : ShortcutBinding(key.keyId, ctrl: true, alt: alt, shift: shift);

  /// Captures the combination currently being pressed.
  static ShortcutBinding? fromEvent(KeyEvent event) {
    final key = event.logicalKey;
    if (isModifierKey(key)) return null;
    final kb = HardwareKeyboard.instance;
    return ShortcutBinding(
      key.keyId,
      ctrl: kb.isControlPressed,
      alt: kb.isAltPressed,
      shift: kb.isShiftPressed,
      meta: kb.isMetaPressed,
    );
  }

  static bool isModifierKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.control ||
      key == LogicalKeyboardKey.controlLeft ||
      key == LogicalKeyboardKey.controlRight ||
      key == LogicalKeyboardKey.alt ||
      key == LogicalKeyboardKey.altLeft ||
      key == LogicalKeyboardKey.altRight ||
      key == LogicalKeyboardKey.shift ||
      key == LogicalKeyboardKey.shiftLeft ||
      key == LogicalKeyboardKey.shiftRight ||
      key == LogicalKeyboardKey.meta ||
      key == LogicalKeyboardKey.metaLeft ||
      key == LogicalKeyboardKey.metaRight ||
      key == LogicalKeyboardKey.capsLock ||
      key == LogicalKeyboardKey.fn ||
      key == LogicalKeyboardKey.numLock ||
      key == LogicalKeyboardKey.scrollLock;

  bool get hasCommandModifier => ctrl || alt || meta;

  LogicalKeyboardKey get key => LogicalKeyboardKey(keyId);

  bool matches(KeyEvent event) {
    if (event.logicalKey.keyId != keyId) return false;
    final kb = HardwareKeyboard.instance;
    return kb.isControlPressed == ctrl &&
        kb.isAltPressed == alt &&
        kb.isShiftPressed == shift &&
        kb.isMetaPressed == meta;
  }

  // ---------------------------------------------------------------- storage

  String serialize() =>
      '$keyId:${ctrl ? 1 : 0}${alt ? 1 : 0}${shift ? 1 : 0}${meta ? 1 : 0}';

  static ShortcutBinding? parse(String raw) {
    final parts = raw.split(':');
    if (parts.length != 2 || parts[1].length != 4) return null;
    final id = int.tryParse(parts[0]);
    if (id == null) return null;
    final m = parts[1];
    return ShortcutBinding(
      id,
      ctrl: m[0] == '1',
      alt: m[1] == '1',
      shift: m[2] == '1',
      meta: m[3] == '1',
    );
  }

  // ---------------------------------------------------------------- display

  /// Human readable parts, e.g. `['Ctrl', 'Shift', 'K']` or `['⌘', 'K']`.
  List<String> get displayParts {
    final mac = Platform.isMacOS;
    return [
      if (ctrl) mac ? '⌃' : 'Ctrl',
      if (alt) mac ? '⌥' : 'Alt',
      if (shift) mac ? '⇧' : 'Shift',
      if (meta) mac ? '⌘' : 'Super',
      _keyLabel(key),
    ];
  }

  String get display =>
      displayParts.join(Platform.isMacOS ? ' ' : ' + ');

  static String _keyLabel(LogicalKeyboardKey k) {
    final special = <LogicalKeyboardKey, String>{
      LogicalKeyboardKey.space: 'Space',
      LogicalKeyboardKey.enter: 'Enter',
      LogicalKeyboardKey.numpadEnter: 'Num Enter',
      LogicalKeyboardKey.escape: 'Esc',
      LogicalKeyboardKey.tab: 'Tab',
      LogicalKeyboardKey.backspace: 'Backspace',
      LogicalKeyboardKey.delete: 'Delete',
      LogicalKeyboardKey.arrowUp: '↑',
      LogicalKeyboardKey.arrowDown: '↓',
      LogicalKeyboardKey.arrowLeft: '←',
      LogicalKeyboardKey.arrowRight: '→',
      LogicalKeyboardKey.pageUp: 'Page Up',
      LogicalKeyboardKey.pageDown: 'Page Down',
      LogicalKeyboardKey.home: 'Home',
      LogicalKeyboardKey.end: 'End',
      LogicalKeyboardKey.insert: 'Insert',
      LogicalKeyboardKey.comma: ',',
      LogicalKeyboardKey.period: '.',
      LogicalKeyboardKey.slash: '/',
      LogicalKeyboardKey.backslash: '\\',
      LogicalKeyboardKey.semicolon: ';',
      LogicalKeyboardKey.quote: "'",
      LogicalKeyboardKey.bracketLeft: '[',
      LogicalKeyboardKey.bracketRight: ']',
      LogicalKeyboardKey.minus: '-',
      LogicalKeyboardKey.equal: '=',
      LogicalKeyboardKey.backquote: '`',
    };
    final s = special[k];
    if (s != null) return s;
    final label = k.keyLabel;
    if (label.isNotEmpty) {
      return label.length == 1 ? label.toUpperCase() : label;
    }
    return k.debugName ?? 'Key ${k.keyId}';
  }

  @override
  bool operator ==(Object other) =>
      other is ShortcutBinding &&
      other.keyId == keyId &&
      other.ctrl == ctrl &&
      other.alt == alt &&
      other.shift == shift &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(keyId, ctrl, alt, shift, meta);

  @override
  String toString() => display;
}
