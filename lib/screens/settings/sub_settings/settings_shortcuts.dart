import 'dart:async';
import 'dart:io';

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_binding.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

sealed class _ShortcutPageItem {
  const _ShortcutPageItem();
}

class _MasterSectionItem extends _ShortcutPageItem {
  const _MasterSectionItem();
}

class _ScopeSectionItem extends _ShortcutPageItem {
  final ShortcutScope scope;
  final Map<String, List<ShortcutAction>> byCategory;

  const _ScopeSectionItem({
    required this.scope,
    required this.byCategory,
  });
}

class _EmptySearchItem extends _ShortcutPageItem {
  final String query;

  const _EmptySearchItem(this.query);
}

class SettingsShortcuts extends StatefulWidget {
  const SettingsShortcuts({super.key});

  @override
  State<SettingsShortcuts> createState() => _SettingsShortcutsState();
}

class _SettingsShortcutsState extends State<SettingsShortcuts> {
  final TextEditingController _search = TextEditingController();
  late final ShortcutService _service = ShortcutService.maybe ??
      Get.put(ShortcutService(), permanent: true);
  final Set<String> _expandedCategories = <String>{};
  Timer? _searchDebounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final firstGlobal = ShortcutActions.all
        .where((a) => a.scope == ShortcutScope.global)
        .firstOrNull;
    if (firstGlobal != null) {
      _expandedCategories
          .add('${ShortcutScope.global.name}::${firstGlobal.category}');
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      setState(() => _query = value.trim().toLowerCase());
    });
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

  IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('navigation')) return Icons.explore_outlined;
    if (lower.contains('tracker') || lower.contains('service')) {
      return Icons.sync_rounded;
    }
    if (lower.contains('library')) return Icons.video_library_outlined;
    if (lower.contains('history')) return Icons.history_rounded;
    if (lower.contains('settings')) return Icons.settings_outlined;
    if (lower.contains('appearance')) return Icons.palette_outlined;
    if (lower.contains('window')) return Icons.desktop_windows_outlined;
    if (lower.contains('playback') || lower.contains('control')) {
      return Icons.play_arrow_rounded;
    }
    if (lower.contains('audio') || lower.contains('volume')) {
      return Icons.volume_up_outlined;
    }
    if (lower.contains('subtitle')) return Icons.subtitles_outlined;
    if (lower.contains('shader') || lower.contains('video')) {
      return Icons.tune_rounded;
    }
    if (lower.contains('pane')) return Icons.view_sidebar_outlined;
    if (lower.contains('scroll') || lower.contains('page')) {
      return Icons.swap_vert_rounded;
    }
    if (lower.contains('chapter')) return Icons.skip_next_rounded;
    if (lower.contains('tts') || lower.contains('speech')) {
      return Icons.record_voice_over_outlined;
    }
    return Icons.keyboard_rounded;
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

  Future<void> _record(ShortcutAction action,
      {ShortcutBinding? replacing}) async {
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

  List<_ShortcutPageItem> _buildItems(String q) {
    final items = <_ShortcutPageItem>[];
    if (q.isEmpty) {
      items.add(const _MasterSectionItem());
    }

    var anyResult = false;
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
      items.add(_ScopeSectionItem(scope: scope, byCategory: byCategory));
    }

    if (!anyResult) {
      items.add(_EmptySearchItem(q));
    }
    return items;
  }

  Widget _buildMasterSection(BuildContext ctx, bool enabled) {
    final colors = ctx.colors;
    final l10n = ctx.l10n;

    return AnymeXSectionBuilder(
      children: [
        AnymeXTile.toggle(
          icon: Icons.keyboard_rounded,
          title: l10n.enableKeyboardShortcuts,
          subtitle:
              Platform.isMacOS ? l10n.shortcutsHintMac : l10n.shortcutsHint,
          value: enabled,
          onChanged: _service.setEnabled,
        ),
        if (!ShortcutService.isSupported)
          AnymeXTile(
            icon: Icons.info_outline_rounded,
            iconColor: colors.onSecondaryContainer,
            iconBackgroundColor: colors.secondaryContainer,
            title: l10n.keyboardShortcutsDesktopOnly,
            showChevron: false,
          ),
      ],
    );
  }

  Widget _buildKeyPills(
    BuildContext context,
    ShortcutAction action,
    List<ShortcutBinding> bindings,
    bool customized,
  ) {
    final colors = context.colors;
    final l10n = context.l10n;
    final foregroundColor =
        customized ? colors.onPrimary : colors.onSurfaceVariant;

    return AnymeXPills(
      style: PillStyle.connective,
      wrap: true,
      scrollable: false,
      outerRadius: 12,
      innerRadius: 4,
      gap: 3,
      scrollPadding: const EdgeInsets.only(top: 6),
      items: [
        if (bindings.isEmpty)
          PillItem(
            isSelected: false,
            onTap: () => _record(action),
            child: AnymeXText(
              l10n.notSet,
              size: 12,
              color: colors.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        for (final b in bindings)
          PillItem(
            isSelected: customized,
            onTap: () => _record(action, replacing: b),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXText.semiBold(
                  b.display,
                  size: 12,
                  color: foregroundColor,
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: l10n.deleteThisShortcut,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _service.removeBinding(action, b),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: foregroundColor.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        PillItem(
          isSelected: false,
          onTap: () => _record(action),
          child: Tooltip(
            message: l10n.addAnotherShortcut,
            child: Icon(
              Icons.add_rounded,
              size: 16,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionTile(
    BuildContext context,
    ShortcutAction action, {
    required bool enabled,
  }) {
    final colors = context.colors;
    final l10n = context.l10n;
    final bindings = _service.bindingsFor(action);
    final customized = _service.isCustomized(action);

    return Opacity(
      opacity: enabled ? 1.0 : 0.5,
      child: AnymeXTile(
        title: action.title,
        showChevron: false,
        onTap: () => _record(action),
        subtitleWidget: _buildKeyPills(context, action, bindings, customized),
        trailing: customized
            ? IconButton(
                tooltip: l10n.resetToDefault,
                icon: Icon(
                  Icons.restart_alt_rounded,
                  size: 20,
                  color: colors.primary,
                ),
                onPressed: () => _service.resetAction(action),
              )
            : null,
      ),
    );
  }

  Widget _buildScopeSection(
    BuildContext ctx,
    _ScopeSectionItem item, {
    required bool enabled,
  }) {
    final l10n = ctx.l10n;

    return AnymeXSectionBuilder(
      title: item.scope.label,
      children: [
        for (final entry in item.byCategory.entries)
          _buildCategoryExpansionTile(
            ctx,
            scope: item.scope,
            category: entry.key,
            actions: entry.value,
            enabled: enabled,
            l10n: l10n,
          ),
      ],
    );
  }

  AnymeXExpansionTile _buildCategoryExpansionTile(
    BuildContext ctx, {
    required ShortcutScope scope,
    required String category,
    required List<ShortcutAction> actions,
    required bool enabled,
    required dynamic l10n,
  }) {
    final expansionId = '${scope.name}::$category';
    final isExpanded =
        _query.isNotEmpty || _expandedCategories.contains(expansionId);

    return AnymeXExpansionTile(
      key: PageStorageKey<String>(
        'shortcut-cat-$expansionId-${_query.isEmpty ? 'browse' : 'search'}',
      ),
      icon: _categoryIcon(category),
      title: category,
      subtitle: l10n.shortcutActionCount(actions.length),
      initialExpanded: isExpanded,
      contentMargin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      onExpansionChanged: (expanded) {
        if (_query.isNotEmpty) return;
        setState(() {
          if (expanded) {
            _expandedCategories.add(expansionId);
          } else {
            _expandedCategories.remove(expansionId);
          }
        });
      },
      content: isExpanded
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final action in actions)
                  _buildActionTile(ctx, action, enabled: enabled),
              ],
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _buildEmptySearch(BuildContext ctx, String query) {
    final colors = ctx.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 56,
            color: colors.onSurface.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 12),
          AnymeXText(
            ctx.l10n.noShortcutsMatch(query),
            color: colors.onSurface.withValues(alpha: 0.5),
            textAlign: TextAlign.center,
            maxLines: 3,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final horizontalPadding = isDesktop ? 24.0 : 16.0;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: l10n.keyboardShortcuts,
      headerEnableSearch: true,
      headerSearchController: _search,
      headerSearchHint: l10n.searchShortcutsHint,
      onHeaderSearchChanged: _onSearchChanged,
      onHeaderSearchClear: () {
        _searchDebounce?.cancel();
        setState(() => _query = '');
      },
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
          final items = _buildItems(_query);

          return ListView.builder(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AnymeXHeaderScope.of(ctx) + 8,
              horizontalPadding,
              40,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return switch (item) {
                _MasterSectionItem() => _buildMasterSection(ctx, enabled),
                _ScopeSectionItem() =>
                  _buildScopeSection(ctx, item, enabled: enabled),
                _EmptySearchItem() => _buildEmptySearch(ctx, item.query),
              };
            },
          );
        }),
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
    final colors = context.colors;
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
                    size: 20, color: colors.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: AnymeXContainer(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _conflicts.isEmpty
                          ? colors.outlineVariant
                          : colors.error,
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
                color: colors.error,
                maxLines: 5,
              ),
              const SizedBox(height: 4),
              AnymeXText(
                l10n.rebindConflictNote,
                size: 12,
                color: colors.onSurfaceVariant,
                maxLines: 3,
              ),
            ],
            const SizedBox(height: 12),
            AnymeXText(
              l10n.recordShortcutInstructions,
              size: 12,
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
              maxLines: 3,
            ),
          ],
        ),
      ),
    );
  }
}
