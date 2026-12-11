import 'dart:convert';
import 'dart:io';

import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_binding.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Keeps the user's key bindings and routes key events to the screens that
/// registered handlers for them.
///
/// * Defaults come from [ShortcutActions].
/// * Only differences from the defaults are stored (so new defaults shipped in
///   later versions still reach users who never touched an action).
/// * An action with an empty override list is "deleted" by the user.
class ShortcutService extends GetxService {
  static const _overridesKey = 'keyboard_shortcuts_overrides_v1';
  static const _enabledKey = 'keyboard_shortcuts_enabled_v1';

  /// Shortcuts are a desktop feature (macOS, Linux and Windows).
  static bool get isSupported =>
      Platform.isMacOS || Platform.isLinux || Platform.isWindows;

  static ShortcutService? get maybe =>
      Get.isRegistered<ShortcutService>() ? Get.find<ShortcutService>() : null;

  /// Bumped on every change so UIs can rebuild with `Obx`.
  final RxInt revision = 0.obs;
  final RxBool enabled = true.obs;

  /// While true (key-recording dialog open) no shortcut fires.
  final RxBool isRecording = false.obs;

  final Map<String, List<ShortcutBinding>> _overrides = {};
  final Map<String, VoidCallback> _handlers = {};
  int _immersiveDepth = 0;

  bool get isImmersive => _immersiveDepth > 0;

  @override
  void onInit() {
    super.onInit();
    _load();
  }

  // ---------------------------------------------------------------- storage

  void _load() {
    enabled.value = KvHelper.get<bool>(_enabledKey, defaultVal: true);
    _overrides.clear();
    try {
      final raw = KvHelper.get<String>(_overridesKey, defaultVal: '');
      if (raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      decoded.forEach((id, list) {
        if (!ShortcutActions.byId.containsKey(id)) return;
        _overrides[id] = [
          for (final s in (list as List))
            if (ShortcutBinding.parse(s as String) case final b?) b,
        ];
      });
    } catch (e) {
      debugPrint('ShortcutService: failed to load overrides: $e');
      _overrides.clear();
    }
  }

  void _save() {
    KvHelper.set(
      _overridesKey,
      jsonEncode({
        for (final e in _overrides.entries)
          e.key: [for (final b in e.value) b.serialize()],
      }),
    );
    revision.value++;
  }

  void setEnabled(bool value) {
    enabled.value = value;
    KvHelper.set(_enabledKey, value);
    revision.value++;
  }

  // ---------------------------------------------------------------- queries

  List<ShortcutBinding> bindingsFor(ShortcutAction action) =>
      _overrides[action.id] ?? action.defaults;

  bool isCustomized(ShortcutAction action) {
    final o = _overrides[action.id];
    if (o == null) return false;
    return !listEquals(o, action.defaults);
  }

  bool get hasAnyCustomization =>
      ShortcutActions.all.any((a) => isCustomized(a));

  /// Actions that would clash with [binding] if it were assigned to [action].
  ///
  /// Two actions clash when they share a scope, or when one of them is global
  /// (a scoped binding would shadow the global one while that screen is open).
  List<ShortcutAction> conflictsFor(
      ShortcutBinding binding, ShortcutAction action) {
    return [
      for (final other in ShortcutActions.all)
        if (other.id != action.id &&
            (other.scope == action.scope ||
                other.scope == ShortcutScope.global ||
                action.scope == ShortcutScope.global) &&
            bindingsFor(other).contains(binding))
          other,
    ];
  }

  // -------------------------------------------------------------- mutations

  void addBinding(ShortcutAction action, ShortcutBinding binding,
      {bool replaceConflicts = false}) {
    if (replaceConflicts) {
      for (final c in conflictsFor(binding, action)) {
        _overrides[c.id] = [...bindingsFor(c)]..remove(binding);
      }
    }
    final list = [...bindingsFor(action)];
    if (!list.contains(binding)) list.add(binding);
    _overrides[action.id] = list;
    _save();
  }

  void replaceBinding(ShortcutAction action, ShortcutBinding old,
      ShortcutBinding next,
      {bool replaceConflicts = false}) {
    if (replaceConflicts) {
      for (final c in conflictsFor(next, action)) {
        _overrides[c.id] = [...bindingsFor(c)]..remove(next);
      }
    }
    final list = [...bindingsFor(action)];
    final i = list.indexOf(old);
    if (i == -1) {
      if (!list.contains(next)) list.add(next);
    } else if (list.contains(next) && old != next) {
      list.removeAt(i);
    } else {
      list[i] = next;
    }
    _overrides[action.id] = list;
    _save();
  }

  void removeBinding(ShortcutAction action, ShortcutBinding binding) {
    _overrides[action.id] = [...bindingsFor(action)]..remove(binding);
    _save();
  }

  void clearBindings(ShortcutAction action) {
    _overrides[action.id] = [];
    _save();
  }

  void resetAction(ShortcutAction action) {
    _overrides.remove(action.id);
    _save();
  }

  void resetAll() {
    _overrides.clear();
    _save();
  }

  // --------------------------------------------------------------- handlers

  /// Registers callbacks for [actions]. Call the returned function in
  /// `dispose()`. If [immersive] is true, actions flagged with
  /// `blockInImmersive` (tab switching, opening settings) are suppressed for
  /// as long as these handlers are alive (video player / reader open).
  VoidCallback registerHandlers(Map<String, VoidCallback> actions,
      {bool immersive = false}) {
    _handlers.addAll(actions);
    if (immersive) _immersiveDepth++;
    var disposed = false;
    return () {
      if (disposed) return;
      disposed = true;
      for (final e in actions.entries) {
        if (identical(_handlers[e.key], e.value)) _handlers.remove(e.key);
      }
      if (immersive && _immersiveDepth > 0) _immersiveDepth--;
    };
  }

  // --------------------------------------------------------------- dispatch

  bool _isTyping() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Returns [KeyEventResult.handled] when [event] triggered a shortcut of
  /// [scope]. Global shortcuts are handled by the root focus node and by
  /// the reader/player when they forward unmatched events.
  KeyEventResult handle(KeyEvent event, ShortcutScope scope) {
    if (!isSupported || !enabled.value || isRecording.value) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (ShortcutBinding.isModifierKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }

    final typing = _isTyping();
    final isRepeat = event is KeyRepeatEvent;

    for (final action in ShortcutActions.all) {
      if (action.scope != scope) continue;
      if (isRepeat && !action.allowRepeat) continue;
      if (action.blockInImmersive && isImmersive) continue;
      final handler = _handlers[action.id];
      if (handler == null) continue;

      for (final b in bindingsFor(action)) {
        if (!b.matches(event)) continue;
        // Don't steal plain typing keys from text fields.
        if (typing && !_allowedWhileTyping(b)) continue;
        handler();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  bool _allowedWhileTyping(ShortcutBinding b) {
    if (b.hasCommandModifier) return true;
    final k = b.key;
    return k == LogicalKeyboardKey.escape ||
        (k.keyId >= LogicalKeyboardKey.f1.keyId &&
            k.keyId <= LogicalKeyboardKey.f12.keyId);
  }
}
