import 'dart:io';

import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_binding.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Lists every keyboard shortcut, lets the user search, change, add, delete
/// and reset them.
class SettingsShortcuts extends StatefulWidget {
  const SettingsShortcuts({super.key});

  @override
  State<SettingsShortcuts> createState() => _SettingsShortcutsState();
}

class _SettingsShortcutsState extends State<SettingsShortcuts> {
  final TextEditingController _search = TextEditingController();
  late final ShortcutService _service = ShortcutService.maybe ??
      Get.put(ShortcutService(), permanent: true);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(ShortcutAction a, String q) {
    if (q.isEmpty) return true;
    final haystack = [
      a.title,
      a.category,
      a.scope.label,
      ...a.searchTags,
      for (final b in _service.bindingsFor(a)) ...[
        b.display,
        b.displayParts.join('+'),
      ],
    ].join(' ').toLowerCase();
    // every word in the query must appear somewhere
    return q
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(haystack.contains);
  }

  Future<void> _confirmResetAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset all shortcuts?'),
        content: const Text(
            'Every shortcut goes back to its default. Your custom keys '
            'and deleted shortcuts will be restored to the defaults.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset all')),
        ],
      ),
    );
    if (ok == true) _service.resetAll();
  }

  Future<void> _record(ShortcutAction action, {ShortcutBinding? replacing}) async {
    _service.isRecording.value = true;
    try {
      final result = await showDialog<_RecordResult>(
        context: context,
        barrierDismissible: true,
        builder: (_) => _RecordDialog(
          action: action,
          service: _service,
          replacing: replacing,
        ),
      );
      if (result == null) return; // cancelled
      final binding = result.binding;
      if (binding == null) {
        _service.resetAction(action); // Backspace => back to default
        return;
      }
      if (replacing != null) {
        _service.replaceBinding(action, replacing, binding,
            replaceConflicts: result.replaceConflicts);
      } else {
        _service.addBinding(action, binding,
            replaceConflicts: result.replaceConflicts);
      }
    } finally {
      _service.isRecording.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'Keyboard Shortcuts',
      headerEnableSearch: true,
      headerSearchController: _search,
      headerSearchHint: 'Search actions or keys (e.g. "volume", "ctrl k")',
      onHeaderSearchChanged: (_) => setState(() {}),
      onHeaderSearchClear: () => setState(() {}),
      headerAction: Obx(() {
        _service.revision.value;
        return IconButton(
          tooltip: 'Reset all to defaults',
          icon: const Icon(Icons.restart_alt_rounded),
          onPressed: _service.hasAnyCustomization ? _confirmResetAll : null,
        );
      }),
      body: Builder(
        builder: (ctx) => Obx(() {
          _service.revision.value; // rebuild on any change
          final enabled = _service.enabled.value;
          final q = _search.text.trim().toLowerCase();
          final scheme = Theme.of(ctx).colorScheme;

          final children = <Widget>[];

          if (q.isEmpty) {
            children.add(_buildMasterSwitch(ctx, enabled));
            children.add(const SizedBox(height: 8));
            if (!ShortcutService.isSupported) {
              children.add(_infoBanner(ctx,
                  'Keyboard shortcuts are only available on desktop (macOS, Linux and Windows).'));
            }
          }

          var anyResult = false;
          final sectionMode = q.isEmpty ? 'browse' : 'search';
          for (final scope in ShortcutScope.values) {
            final actions = ShortcutActions.all
                .where((a) => a.scope == scope && _matches(a, q))
                .toList();
            if (actions.isEmpty) continue;
            anyResult = true;

            final byCategory = <String, List<ShortcutAction>>{};
            for (final a in actions) {
              byCategory.putIfAbsent(a.category, () => []).add(a);
            }
            children.add(ExpansionTile(
              key: PageStorageKey<String>(
                  'shortcut-scope-${scope.name}-$sectionMode'),
              initiallyExpanded: q.isNotEmpty || scope == ShortcutScope.global,
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              childrenPadding: const EdgeInsets.only(left: 12),
              title: Text(
                scope.label,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              subtitle: Text('${actions.length} actions'),
              children: [
                for (final entry in byCategory.entries)
                  ExpansionTile(
                    key: PageStorageKey<String>(
                        'shortcut-category-${scope.name}-${entry.key}-$sectionMode'),
                    initiallyExpanded:
                        q.isNotEmpty || entry.key == byCategory.keys.first,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                    childrenPadding: const EdgeInsets.only(left: 8, right: 4),
                    title: Text(
                      entry.key,
                      style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            letterSpacing: 0.5,
                          ),
                    ),
                    subtitle: Text('${entry.value.length} actions'),
                    children: [
                      for (final a in entry.value)
                        _ActionRow(
                          action: a,
                          service: _service,
                          dimmed: !enabled,
                          onAdd: () => _record(a),
                          onEdit: (b) => _record(a, replacing: b),
                        ),
                    ],
                  ),
              ],
            ));
          }

          if (!anyResult) {
            children.add(Padding(
              padding: const EdgeInsets.only(top: 80),
              child: Column(
                children: [
                  Icon(Icons.search_off_rounded,
                      size: 56, color: scheme.onSurface.withOpacity(0.2)),
                  const SizedBox(height: 12),
                  Text('No shortcuts match "$q"',
                      style: TextStyle(
                          color: scheme.onSurface.withOpacity(0.5))),
                ],
              ),
            ));
          }

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, AnymeXHeaderScope.of(ctx), 16, 40),
            children: children,
          );
        }),
      ),
    );
  }

  Widget _buildMasterSwitch(BuildContext ctx, bool enabled) {
    final scheme = Theme.of(ctx).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: SwitchListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        secondary: Icon(Icons.keyboard_rounded, color: scheme.primary),
        title: const Text('Enable keyboard shortcuts'),
        subtitle: Text(Platform.isMacOS
            ? 'Click a key combo to change it, × to delete it, + to add another. ⌘ is Command.'
            : 'Click a key combo to change it, × to delete it, + to add another.'),
        value: enabled,
        onChanged: _service.setEnabled,
      ),
    );
  }

  Widget _infoBanner(BuildContext ctx, String text) {
    final scheme = Theme.of(ctx).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Icon(Icons.info_outline_rounded, color: scheme.onSecondaryContainer),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: TextStyle(color: scheme.onSecondaryContainer))),
      ]),
    );
  }
}

// =============================================================== action row

class _ActionRow extends StatelessWidget {
  final ShortcutAction action;
  final ShortcutService service;
  final bool dimmed;
  final VoidCallback onAdd;
  final ValueChanged<ShortcutBinding> onEdit;

  const _ActionRow({
    required this.action,
    required this.service,
    required this.dimmed,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bindings = service.bindingsFor(action);
    final customized = service.isCustomized(action);

    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: customized
              ? Border.all(color: scheme.primary.withOpacity(0.5))
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(action.title,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  if (customized)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('Customized',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: scheme.primary)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (bindings.isEmpty)
                    Text('Not set',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic)),
                  for (final b in bindings)
                    _KeyChip(
                      binding: b,
                      onTap: () => onEdit(b),
                      onDelete: () => service.removeBinding(action, b),
                    ),
                  Tooltip(
                    message: 'Add another shortcut',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onAdd,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: scheme.outlineVariant, width: 1),
                        ),
                        child: Icon(Icons.add_rounded,
                            size: 16, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 40,
              child: customized
                  ? IconButton(
                      tooltip: 'Reset to default',
                      icon: const Icon(Icons.restart_alt_rounded, size: 20),
                      onPressed: () => service.resetAction(action),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyChip extends StatelessWidget {
  final ShortcutBinding binding;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _KeyChip({
    required this.binding,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Click to change',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(binding.display,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(width: 2),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onDelete,
                child: Tooltip(
                  message: 'Delete this shortcut',
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(Icons.close_rounded,
                        size: 14, color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================ record dialog

class _RecordResult {
  final ShortcutBinding? binding; // null => reset to default
  final bool replaceConflicts;
  const _RecordResult.bind(ShortcutBinding this.binding,
      {this.replaceConflicts = false});
  const _RecordResult.reset()
      : binding = null,
        replaceConflicts = false;
}

/// Compact recorder: press a combo and it is applied immediately.
/// Esc cancels, Backspace resets to default, and if the combo is taken the
/// user can press another one or choose "Rebind anyway".
class _RecordDialog extends StatefulWidget {
  final ShortcutAction action;
  final ShortcutService service;
  final ShortcutBinding? replacing;

  const _RecordDialog({
    required this.action,
    required this.service,
    this.replacing,
  });

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final FocusNode _focus = FocusNode();
  ShortcutBinding? _captured;
  List<ShortcutAction> _conflicts = const [];
  bool _done = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _finish(_RecordResult? result) {
    if (_done) return;
    _done = true;
    Navigator.pop(context, result);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final b = ShortcutBinding.fromEvent(event);
    if (b == null) return KeyEventResult.handled; // only modifiers so far

    final plain = !b.ctrl && !b.alt && !b.shift && !b.meta;
    if (plain && event.logicalKey == LogicalKeyboardKey.escape) {
      _finish(null); // cancel
      return KeyEventResult.handled;
    }
    if (plain && event.logicalKey == LogicalKeyboardKey.backspace) {
      _finish(const _RecordResult.reset());
      return KeyEventResult.handled;
    }

    final conflicts = widget.service.conflictsFor(b, widget.action);
    if (conflicts.isEmpty) {
      _finish(_RecordResult.bind(b));
    } else {
      setState(() {
        _captured = b;
        _conflicts = conflicts;
      });
    }
    return KeyEventResult.handled; // swallow everything while recording
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final captured = _captured;

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Dialog(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.action.title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.keyboard_outlined,
                        size: 20, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: _conflicts.isEmpty
                                ? scheme.outlineVariant
                                : scheme.error),
                      ),
                      child: Text(
                        captured?.display ?? 'Press new combination…',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                if (captured != null && _conflicts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Already used by ${_conflicts.map((c) => '"${c.title}"').join(', ')}',
                    style: TextStyle(color: scheme.error, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => _finish(_RecordResult.bind(captured,
                          replaceConflicts: true)),
                      child: const Text(
                          'Rebind anyway (current command loses it)'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Esc to cancel · Backspace to reset · press a new combo after a conflict',
                  style: TextStyle(
                      color: scheme.onSurfaceVariant.withOpacity(0.7),
                      fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
