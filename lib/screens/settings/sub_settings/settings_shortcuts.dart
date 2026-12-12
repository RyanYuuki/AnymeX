import 'dart:io';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_binding.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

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
    return q
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(haystack.contains);
  }

  Future<void> _confirmResetAll() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AnymeXDialog(
        title: l10n.resetAllShortcutsTitle,
        message: l10n.resetAllShortcutsMessage,
        cancelText: l10n.cancel,
        confirmText: l10n.resetAll,
        cancelResultGetter: () => false,
        confirmResultGetter: () => true,
        onConfirm: () {},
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
      if (result == null) return;
      final binding = result.binding;
      if (binding == null) {
        _service.resetAction(action);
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
    final l10n = context.l10n;
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: l10n.keyboardShortcuts,
      headerEnableSearch: true,
      headerSearchController: _search,
      headerSearchHint: l10n.searchShortcutsHint,
      onHeaderSearchChanged: (_) => setState(() {}),
      onHeaderSearchClear: () => setState(() {}),
      headerAction: Obx(() {
        _service.revision.value;
        return IconButton(
          tooltip: l10n.resetAllToDefaults,
          icon: const Icon(Icons.restart_alt_rounded),
          onPressed: _service.hasAnyCustomization ? _confirmResetAll : null,
        );
      }),
      body: Builder(
        builder: (ctx) => Obx(() {
          _service.revision.value;
          final enabled = _service.enabled.value;
          final q = _search.text.trim().toLowerCase();
          final scheme = Theme.of(ctx).colorScheme;
          final ctxL10n = ctx.l10n;

          final children = <Widget>[];

          if (q.isEmpty) {
            children.add(_buildMasterSwitch(ctx, enabled));
            children.add(const SizedBox(height: 8));
            if (!ShortcutService.isSupported) {
              children.add(_infoBanner(ctx, ctxL10n.keyboardShortcutsDesktopOnly));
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
              title: AnymeXText.bold(
                scope.label,
                size: 16,
                color: scheme.primary,
              ),
              subtitle: AnymeXText(
                ctxL10n.shortcutActionCount(actions.length),
                size: 12,
                color: scheme.onSurfaceVariant,
              ),
              children: [
                for (final entry in byCategory.entries)
                  ExpansionTile(
                    key: PageStorageKey<String>(
                        'shortcut-category-${scope.name}-${entry.key}-$sectionMode'),
                    initiallyExpanded:
                        q.isNotEmpty || entry.key == byCategory.keys.first,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                    childrenPadding: const EdgeInsets.only(left: 8, right: 4),
                    title: AnymeXText.semiBold(
                      entry.key,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                      style: const TextStyle(letterSpacing: 0.5),
                    ),
                    subtitle: AnymeXText(
                      ctxL10n.shortcutActionCount(entry.value.length),
                      size: 12,
                      color: scheme.onSurfaceVariant,
                    ),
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
                  AnymeXText(
                    ctxL10n.noShortcutsMatch(q),
                    color: scheme.onSurface.withOpacity(0.5),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                  ),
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
    final l10n = ctx.l10n;
    return AnymeXTile.toggle(
      icon: Icons.keyboard_rounded,
      title: l10n.enableKeyboardShortcuts,
      subtitle: Platform.isMacOS ? l10n.shortcutsHintMac : l10n.shortcutsHint,
      value: enabled,
      onChanged: _service.setEnabled,
    );
  }

  Widget _infoBanner(BuildContext ctx, String text) {
    final scheme = Theme.of(ctx).colorScheme;
    return AnymeXContainer(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(12),
      child: Row(children: [
        Icon(Icons.info_outline_rounded, color: scheme.onSecondaryContainer),
        const SizedBox(width: 10),
        Expanded(
          child: AnymeXText(
            text,
            color: scheme.onSecondaryContainer,
            maxLines: 4,
          ),
        ),
      ]),
    );
  }
}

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
    final l10n = context.l10n;
    final bindings = service.bindingsFor(action);
    final customized = service.isCustomized(action);

    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: AnymeXContainer(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: customized
            ? Border.all(color: scheme.primary.withOpacity(0.5))
            : null,
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText.semiBold(
                    action.title,
                    size: 15,
                    maxLines: 3,
                  ),
                  if (customized)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: AnymeXText(
                        l10n.customized,
                        size: 11,
                        color: scheme.primary,
                      ),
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
                    AnymeXText(
                      l10n.notSet,
                      color: scheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  for (final b in bindings)
                    _KeyChip(
                      binding: b,
                      onTap: () => onEdit(b),
                      onDelete: () => service.removeBinding(action, b),
                    ),
                  Tooltip(
                    message: l10n.addAnotherShortcut,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onAdd,
                      child: AnymeXContainer(
                        padding: const EdgeInsets.all(6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: scheme.outlineVariant, width: 1),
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
                      tooltip: l10n.resetToDefault,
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
    final l10n = context.l10n;
    return Tooltip(
      message: l10n.clickToChange,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: AnymeXContainer(
          padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnymeXText.semiBold(binding.display, size: 13),
              const SizedBox(width: 2),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onDelete,
                child: Tooltip(
                  message: l10n.deleteThisShortcut,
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

class _RecordResult {
  final ShortcutBinding? binding;
  final bool replaceConflicts;
  const _RecordResult.bind(ShortcutBinding this.binding,
      {this.replaceConflicts = false});
  const _RecordResult.reset()
      : binding = null,
        replaceConflicts = false;
}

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
    if (b == null) return KeyEventResult.handled;

    final plain = !b.ctrl && !b.alt && !b.shift && !b.meta;
    if (plain && event.logicalKey == LogicalKeyboardKey.escape) {
      _finish(null);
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
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final captured = _captured;
    final hasConflicts = captured != null && _conflicts.isNotEmpty;

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: AnymeXDialog(
        title: widget.action.title,
        width: 400,
        cancelText: l10n.cancel,
        cancelResultGetter: () => null,
        onCancel: () => _done = true,
        confirmText: hasConflicts ? l10n.rebindAnyway : l10n.resetToDefault,
        isConfirmEnabled:
            hasConflicts || widget.service.isCustomized(widget.action),
        confirmResultGetter: () => hasConflicts
            ? _RecordResult.bind(captured, replaceConflicts: true)
            : const _RecordResult.reset(),
        onConfirm: () => _done = true,
        contentWidget: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.keyboard_outlined,
                    size: 20, color: scheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: AnymeXContainer(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _conflicts.isEmpty
                          ? scheme.outlineVariant
                          : scheme.error,
                    ),
                    child: AnymeXText.semiBold(
                      captured?.display ?? l10n.pressNewCombination,
                      size: 14,
                    ),
                  ),
                ),
              ],
            ),
            if (hasConflicts) ...[
              const SizedBox(height: 10),
              AnymeXText(
                l10n.shortcutAlreadyUsedBy(
                  _conflicts.map((c) => '"${c.title}"').join(', '),
                ),
                size: 13,
                color: scheme.error,
                maxLines: 5,
              ),
              const SizedBox(height: 4),
              AnymeXText(
                l10n.rebindConflictNote,
                size: 12,
                color: scheme.onSurfaceVariant,
                maxLines: 3,
              ),
            ],
            const SizedBox(height: 12),
            AnymeXText(
              l10n.recordShortcutInstructions,
              size: 12,
              color: scheme.onSurfaceVariant.withOpacity(0.7),
              maxLines: 3,
            ),
          ],
        ),
      ),
    );
  }
}
