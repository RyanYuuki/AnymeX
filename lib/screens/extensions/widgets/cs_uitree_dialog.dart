import 'dart:async';

import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';

Future<void> showCsUiTreeSettings(
  BuildContext context,
  CloudStreamSource source,
) async {
  final cs3Path = await Cs3IsolatedClient.resolveCs3Path(source);
  if (!context.mounted) return;
  if (cs3Path == null || cs3Path.isEmpty) {
    errorSnackBar(
      'Reinstall ${source.name ?? 'this plugin'} to enable Desktop settings.',
    );
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => CsUiTreeDialog(
      title: source.name ?? 'Extension Settings',
      pluginPath: cs3Path,
    ),
  );
}

class _UiNode {
  final Map<String, dynamic> raw;
  final int id;
  final String kind;
  final bool enabled;
  final bool tappable;
  final String? words;
  final List<_UiNode> children;

  _UiNode(this.raw)
      : id = (raw['id'] as num?)?.toInt() ?? -1,
        kind = raw['kind']?.toString() ?? 'other',
        enabled = raw['enabled'] != false,
        tappable = raw['tappable'] == true,
        words = _firstNonEmpty(raw['text'], raw['label']),
        children = raw['children'] is List
            ? (raw['children'] as List)
                .whereType<Map>()
                .map((e) => _UiNode(Map<String, dynamic>.from(e)))
                .toList()
            : const [];

  bool get isGroup => kind == 'row' || kind == 'column' || kind == 'list';
  bool get isToggle => kind == 'switch' || kind == 'checkbox' || kind == 'radio';

  String? str(String key) => raw[key]?.toString();
  bool flag(String key) => raw[key] == true;
  int? intVal(String key) => (raw[key] as num?)?.toInt();

  static String? _firstNonEmpty(dynamic a, dynamic b) {
    final s1 = a?.toString().trim() ?? '';
    if (s1.isNotEmpty) return s1;
    final s2 = b?.toString().trim() ?? '';
    return s2.isNotEmpty ? s2 : null;
  }
}

sealed class _UiPart {
  final String key;
  const _UiPart(this.key);
}

class _SayPart extends _UiPart {
  final String text;
  final bool heading;
  const _SayPart(this.text, this.heading, super.key);
}

class _PressPart extends _UiPart {
  final int id;
  final String text;
  final String? note;
  final bool main;
  final bool enabled;
  final String? value;
  final bool selected;
  const _PressPart(
    this.id,
    this.text,
    this.note,
    this.main,
    this.enabled,
    super.key, [
    this.value,
    this.selected = false,
  ]);
}

class _PressGroupPart extends _UiPart {
  final List<_PressPart> items;
  final bool isChoiceGroup;
  const _PressGroupPart(this.items, this.isChoiceGroup, super.key);
}

class _TurnPart extends _UiPart {
  final int id;
  final String text;
  final String? note;
  final bool on;
  final bool enabled;
  final String toggleKind;
  const _TurnPart(
    this.id,
    this.text,
    this.note,
    this.on,
    this.enabled,
    this.toggleKind,
    super.key,
  );
}

class _RadioGroupPart extends _UiPart {
  final List<_TurnPart> items;
  const _RadioGroupPart(this.items, super.key);
}

class _WritePart extends _UiPart {
  final _UiNode node;
  final String? label;
  const _WritePart(this.node, this.label, super.key);
}

class _ChoosePart extends _UiPart {
  final int id;
  final String? label;
  final List<String> options;
  final int selected;
  final bool enabled;
  const _ChoosePart(
    this.id,
    this.label,
    this.options,
    this.selected,
    this.enabled,
    super.key,
  );
}

class _SlidePart extends _UiPart {
  final int id;
  final String? label;
  final String? subtitle;
  final int value;
  final int max;
  final bool enabled;
  const _SlidePart(
    this.id,
    this.label,
    this.subtitle,
    this.value,
    this.max,
    this.enabled,
    super.key,
  );
}

class _ProgressPart extends _UiPart {
  const _ProgressPart(super.key);
}

class _SmallAction {
  final int id;
  final String text;
  final IconData? icon;
  final bool enabled;
  final String role;
  const _SmallAction(this.id, this.text, this.icon, this.enabled, this.role);
}

class _LinePart extends _UiPart {
  final String text;
  final String? note;
  final _TurnPart? turn;
  final List<_SmallAction> actions;
  const _LinePart(this.text, this.note, this.turn, this.actions, super.key);
}

class _LineGroupPart extends _UiPart {
  final List<_LinePart> items;
  const _LineGroupPart(this.items, super.key);
}

class _ToggleGroupPart extends _UiPart {
  final List<_TurnPart> items;
  const _ToggleGroupPart(this.items, super.key);
}

class _BarPart extends _UiPart {
  final String? title;
  final String? note;
  final List<_SmallAction> left;
  final List<_SmallAction> right;
  const _BarPart(this.title, this.note, this.left, this.right, super.key);
}

class _ChipsPart extends _UiPart {
  final List<_SmallAction> items;
  const _ChipsPart(this.items, super.key);
}

class _ButtonsPart extends _UiPart {
  final List<_PressPart> items;
  const _ButtonsPart(this.items, super.key);
}

const _arrowGlyphs = {'›', '>', '→', '❯', '»', '〉', '⟩', '▸', '▶'};
const _selectedGlyphs = {'●', '◉', '✓', '✔', '☑'};
const _choiceSectionKeywords = {
  'preset',
  'presets',
  'theme',
  'layout',
  'style',
  'mode',
  'quality',
};
const _inlineActionLabels = {
  'test',
  'ping',
  'check',
  'open',
  'edit',
  'delete',
  'remove',
  'reset',
  'copy',
};
final _alnumRegex = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _wordSplitRegex = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

bool _isGlyphOnly(String text) => !_alnumRegex.hasMatch(text);

List<String> _joinTexts(List<String> texts) {
  final out = <String>[];
  String? held;
  for (final raw in texts) {
    final t = raw.trim();
    if (t.isEmpty || _arrowGlyphs.contains(t)) continue;
    if (_isGlyphOnly(t) && t.runes.length <= 3) {
      held = held == null ? t : '$held $t';
    } else {
      out.add(held == null ? t : '$held $t');
      held = null;
    }
  }
  if (held != null) out.add(held);
  return out;
}

(String?, String) _splitLeadingGlyph(String text) {
  final runes = text.runes.toList();
  var cut = -1;
  for (var i = 0; i < runes.length; i++) {
    final ch = String.fromCharCode(runes[i]);
    if (_alnumRegex.hasMatch(ch)) {
      cut = i;
      break;
    }
  }
  if (cut <= 0) return (null, text);
  final head = String.fromCharCodes(runes.sublist(0, cut)).trim();
  final tail = String.fromCharCodes(runes.sublist(cut)).trim();
  final badPrefix =
      RegExp(r'''[\(\["'#@+\-]''').hasMatch(head) || head.runes.length > 3;
  if (head.isEmpty || tail.isEmpty || badPrefix) return (null, text);
  return (head, tail);
}

bool _echoesTitle(String note, String title) {
  Set<String> words(String s) => s
      .toLowerCase()
      .split(_wordSplitRegex)
      .where((w) => w.length > 2)
      .toSet();
  final t = words(title);
  final n = words(note);
  if (t.isEmpty || !n.containsAll(t)) return false;
  return n.difference(t).length <= 2;
}

bool _isChoiceSectionHeading(String text) {
  final lower = text.trim().toLowerCase();
  if (_choiceSectionKeywords.contains(lower)) return true;
  final words = lower.split(_wordSplitRegex).where((w) => w.isNotEmpty);
  return words.length <= 2 && words.any(_choiceSectionKeywords.contains);
}

bool _looksLikeSliderDescription(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return false;
  return trimmed.length > 26 || trimmed.endsWith('.');
}

bool _isInlineActionText(String text) {
  final lower = text.trim().toLowerCase();
  if (lower.isEmpty || lower.contains(' ')) return false;
  return _inlineActionLabels.contains(lower) || lower.length <= 6;
}

List<_UiNode> _flattenAll(_UiNode n) =>
    n.isGroup ? n.children.expand(_flattenAll).toList() : [n];

List<_UiNode> _flattenUnits(_UiNode n) =>
    n.isGroup && !n.tappable ? n.children.expand(_flattenUnits).toList() : [n];

(IconData, String)? _matchIcon(String label, String? words) {
  final l = label.toLowerCase().trim();
  final tokens = l.split(RegExp(r'[\s\-_]+'));
  final w = words?.trim();
  if ((w != null && const {'‹', '<', '←', '❮', '〈'}.contains(w)) ||
      l == 'back' ||
      l == 'navigate up') {
    return (Icons.arrow_back_rounded, 'back');
  }
  if ((w != null && const {'✕', '×', '✖', 'x', 'X'}.contains(w)) ||
      l == 'close' ||
      l == 'dismiss') {
    return (Icons.close_rounded, 'close');
  }
  if (tokens.contains('up')) return (Icons.arrow_upward_rounded, 'up');
  if (tokens.contains('down')) return (Icons.arrow_downward_rounded, 'down');
  if (tokens.contains('delete') || tokens.contains('remove')) {
    return (Icons.delete_outline_rounded, 'delete');
  }
  if (tokens.contains('edit')) return (Icons.edit_outlined, 'edit');
  if (tokens.contains('reset') ||
      tokens.contains('refresh') ||
      tokens.contains('reload')) {
    return (Icons.refresh_rounded, 'refresh');
  }
  if (tokens.contains('search')) return (Icons.search_rounded, 'search');
  if (tokens.contains('settings')) return (Icons.settings_outlined, 'settings');
  if (l == 'add' || tokens.contains('add')) return (Icons.add_rounded, 'add');
  return null;
}

_SmallAction? _toSmallAction(_UiNode n) {
  String? words = n.str('text')?.trim();
  if (words == null || words.isEmpty) {
    for (final leaf in _flattenAll(n)) {
      final candidate = leaf.str('text')?.trim();
      if (candidate != null && candidate.isNotEmpty) {
        words = candidate;
        break;
      }
    }
  }
  final iconInfo = (words == null || words.isEmpty || _isGlyphOnly(words))
      ? _matchIcon(n.str('label') ?? '', words)
      : null;
  if (iconInfo == null &&
      (words == null || words.isEmpty || words.length > 18)) {
    return null;
  }
  return _SmallAction(
    n.id,
    words ?? '',
    iconInfo?.$1,
    n.enabled,
    iconInfo?.$2 ?? '',
  );
}

_UiPart? _tryBuildBar(_UiNode n) {
  if (n.kind != 'row' || n.tappable) return null;
  final units = _flattenUnits(n)
      .where((u) => u.kind != 'image' && u.kind != 'other')
      .toList();
  final texts = units.where((u) => u.kind == 'text' && !u.tappable).toList();
  final presses = units.where((u) => u.tappable && !u.isToggle).toList();
  if (presses.isEmpty || presses.length + texts.length != units.length) {
    return null;
  }
  final smalls = <_SmallAction>[];
  for (final p in presses) {
    final s = _toSmallAction(p);
    if (s == null) return null;
    smalls.add(s);
  }
  final words = _joinTexts(
    texts.map((e) => e.words).whereType<String>().toList(),
  );
  if (words.length > 2) return null;
  final left = smalls.where((s) => s.role == 'back').toList();
  final right =
      smalls.where((s) => s.role != 'back' && s.role != 'close').toList();
  if (words.isEmpty && left.isEmpty) {
    if (right.length >= 2 && right.every((s) => s.icon == null)) {
      return _ChipsPart(right, 'n${n.id}');
    }
    return null;
  }
  if (right.length > 3) return null;
  return _BarPart(
    words.isNotEmpty ? words[0] : null,
    words.length > 1 ? words[1] : null,
    left,
    right,
    'n${n.id}',
  );
}

_LinePart? _tryBuildLine(_UiNode n) {
  if (n.kind != 'row') return null;
  final units = _flattenAll(n);
  if (units.any((u) =>
      u.kind == 'field' ||
      u.kind == 'dropdown' ||
      u.kind == 'slider' ||
      u.kind == 'page')) {
    return null;
  }
  final toggles = units.where((u) => u.isToggle).toList();
  final presses = units
      .where((u) =>
          !u.isToggle &&
          (u.kind == 'button' ||
              u.kind == 'iconButton' ||
              (u.tappable && !u.isGroup)))
      .toList();
  if (toggles.length > 1 || presses.isEmpty) return null;
  final pressIds = presses.map((p) => p.id).toSet();
  final rawTexts = units
      .where((u) =>
          u.kind == 'text' &&
          !u.tappable &&
          !pressIds.contains(u.id) &&
          u.words != null)
      .map((u) => u.words!)
      .toList();
  var texts = _joinTexts(rawTexts);
  if (texts.length > 1) {
    texts = texts.where((t) => t.length > 1).toList();
  }
  final actions = <_SmallAction>[];
  for (final p in presses) {
    final s = _toSmallAction(p);
    if (s == null) return null;
    actions.add(s);
  }
  final toggle = toggles.isNotEmpty ? toggles.first : null;
  final text = texts.isNotEmpty ? texts.first : toggle?.words;
  if (text == null || text.isEmpty) return null;
  final note = texts.length > 1 ? texts.skip(1).join(' · ') : null;
  return _LinePart(
    text,
    note,
    toggle == null
        ? null
        : _TurnPart(
            toggle.id,
            text,
            null,
            toggle.flag('checked'),
            toggle.enabled,
            toggle.kind,
            'n${toggle.id}',
          ),
    actions,
    'n${n.id}',
  );
}

List<_UiPart> _extractParts(_UiNode root) {
  final out = <_UiPart>[];

  String? takeLabel() {
    if (out.isEmpty) return null;
    final last = out.last;
    if (last is _SayPart && !last.heading) {
      out.removeLast();
      return last.text;
    }
    return null;
  }

  (String?, String?) takeSliderLabels(int value) {
    if (out.isNotEmpty) {
      final last = out.last;
      if (last is _SayPart && last.text.trim() == value.toString()) {
        out.removeLast();
      }
    }
    String? title;
    String? subtitle;
    for (var k = 1; k <= 2; k++) {
      final idx = out.length - k;
      if (idx < 0) break;
      final candidate = out[idx];
      if (candidate is _SayPart &&
          !candidate.heading &&
          candidate.text.length <= 40 &&
          !candidate.text.trimRight().endsWith('.')) {
        title = candidate.text;
        out.removeAt(idx);
        break;
      }
    }
    title ??= takeLabel();
    if (out.isNotEmpty) {
      final prev = out.last;
      if (prev is _SayPart &&
          !prev.heading &&
          _looksLikeSliderDescription(prev.text)) {
        subtitle = prev.text;
        out.removeLast();
      }
    }
    return (title, subtitle);
  }

  void walk(_UiNode n) {
    if (n.isGroup) {
      final leaves = _flattenAll(n);
      final texts =
          leaves.where((l) => l.kind == 'text' && l.words != null).toList();
      final toggles = leaves.where((l) => l.isToggle).toList();
      final hasActions = leaves.any((l) =>
          !l.isToggle && (l.kind == 'button' || l.kind == 'iconButton'));

      if (n.kind != 'list' && toggles.isEmpty) {
        final bar = _tryBuildBar(n);
        if (bar != null) {
          out.add(bar);
          return;
        }
      }

      if (n.kind != 'list' && hasActions && toggles.length <= 1) {
        final line = _tryBuildLine(n);
        if (line != null) {
          out.add(line);
          return;
        }
      }

      if (n.kind != 'list' &&
          toggles.length == 1 &&
          !hasActions &&
          leaves.every((l) =>
              l.isToggle ||
              l.kind == 'text' ||
              l.kind == 'image' ||
              l.kind == 'other')) {
        final t = toggles.first;
        final own = t.words;
        final joined = _joinTexts(texts.map((e) => e.words!).toList());
        final title = own ?? (joined.isNotEmpty ? joined.first : '');
        final noteParts = own != null
            ? joined
            : (joined.length > 1 ? joined.sublist(1) : const <String>[]);
        final note = noteParts.isNotEmpty ? noteParts.join(' · ') : null;
        if (title.isNotEmpty || note != null) {
          out.add(_TurnPart(
            t.id,
            title.isNotEmpty ? title : (note ?? ''),
            title.isNotEmpty ? note : null,
            t.flag('checked'),
            t.enabled,
            t.kind,
            'n${t.id}',
          ));
          return;
        }
      }

      final bar = _tryBuildBar(n);
      if (bar != null) {
        out.add(bar);
        return;
      }
      final line = _tryBuildLine(n);
      if (line != null) {
        out.add(line);
        return;
      }
      if (n.tappable &&
          leaves.every((l) =>
              l.kind == 'text' || l.kind == 'image' || l.kind == 'other')) {
        final rawWords = texts.map((e) => e.words!).toList();
        final isSelected = rawWords.any((w) {
              final t = w.trim();
              return _selectedGlyphs.contains(t) ||
                  t.toLowerCase() == 'selected' ||
                  t.toLowerCase() == 'active';
            }) ||
            n.flag('selected') ||
            n.flag('checked');
        final cleanedRaw = rawWords.where((w) {
          final t = w.trim();
          return !_selectedGlyphs.contains(t);
        }).toList();
        final joined = _joinTexts(cleanedRaw);
        String? fallbackWord;
        for (final l in leaves) {
          if (l.words != null) {
            fallbackWord = l.words;
            break;
          }
        }
        final words = joined.isNotEmpty
            ? joined
            : [
                if ((fallbackWord ?? n.words) != null)
                  (fallbackWord ?? n.words)!,
              ];
        if (words.isNotEmpty) {
          final value = (words.length >= 3 && words.last.length <= 24)
              ? words.last
              : null;
          final noteParts = value != null
              ? words.sublist(1, words.length - 1)
              : words.sublist(1);
          final note = noteParts.isNotEmpty ? noteParts.join(' · ') : null;
          out.add(_PressPart(
            n.id,
            words.first,
            note,
            false,
            n.enabled,
            'n${n.id}',
            value,
            isSelected,
          ));
          return;
        }
      }
      for (final child in n.children) {
        walk(child);
      }
      return;
    }

    if (n.isToggle) {
      out.add(_TurnPart(
        n.id,
        n.words ?? takeLabel() ?? '',
        null,
        n.flag('checked'),
        n.enabled,
        n.kind,
        'n${n.id}',
      ));
    } else if (n.kind == 'field') {
      out.add(_WritePart(n, takeLabel(), 'n${n.id}'));
    } else if (n.kind == 'dropdown') {
      final options = n.raw['options'] is List
          ? (n.raw['options'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      out.add(_ChoosePart(
        n.id,
        takeLabel(),
        options,
        n.intVal('selected') ?? -1,
        n.enabled,
        'n${n.id}',
      ));
    } else if (n.kind == 'slider') {
      final value = n.intVal('value') ?? 0;
      final rawLabel = n.str('label')?.trim();
      final (title, subtitle) = takeSliderLabels(value);
      out.add(_SlidePart(
        n.id,
        (rawLabel != null && rawLabel.isNotEmpty) ? rawLabel : title,
        subtitle,
        value,
        (n.intVal('max') ?? 100).clamp(1, 100000),
        n.enabled,
        'n${n.id}',
      ));
    } else if (n.kind == 'progress') {
      out.add(_ProgressPart('n${n.id}'));
    } else if (n.kind == 'button') {
      final w = n.words;
      if (w != null) {
        out.add(_PressPart(n.id, w, null, true, n.enabled, 'n${n.id}'));
      }
    } else if (n.kind == 'iconButton' &&
        const {'close', 'dismiss', 'back'}.contains(n.words?.toLowerCase())) {
      return;
    } else if (n.tappable) {
      out.add(_PressPart(
        n.id,
        n.words ?? 'Action',
        null,
        n.kind != 'text',
        n.enabled,
        'n${n.id}',
      ));
    } else if (n.kind == 'text' && n.words != null) {
      out.add(_SayPart(n.words!, n.flag('heading'), 'n${n.id}'));
    }
  }

  walk(root);

  final seen = <String>{};
  final deduped = <_UiPart>[];
  for (final p in out) {
    if (seen.add(p.key)) deduped.add(p);
  }

  final merged = <_UiPart>[];
  for (var i = 0; i < deduped.length; i++) {
    final p = deduped[i];
    if (p is _TurnPart && i + 1 < deduped.length) {
      final next = deduped[i + 1];
      if (next is _PressPart && next.main && _isInlineActionText(next.text)) {
        merged.add(_LinePart(
          p.text,
          p.note,
          p,
          [_SmallAction(next.id, next.text, null, next.enabled, '')],
          'line_${p.id}',
        ));
        i++;
        continue;
      }
    }
    merged.add(p);
  }
  return merged;
}

List<_UiPart> _groupParts(List<_UiPart> parts) {
  final out = <_UiPart>[];
  var i = 0;
  while (i < parts.length) {
    final p = parts[i];
    final prevSay = out.isNotEmpty && out.last is _SayPart
        ? (out.last as _SayPart).text
        : null;

    if (p is _PressPart && p.main && p.text.length <= 28) {
      final items = <_PressPart>[p];
      var j = i + 1;
      while (j < parts.length) {
        final next = parts[j];
        if (next is _PressPart && next.main && next.text.length <= 28) {
          items.add(next);
          j++;
        } else {
          break;
        }
      }
      out.add(items.length > 1 ? _ButtonsPart(items, 'btns_${p.key}') : p);
      i = j;
      continue;
    }

    if (p is _TurnPart && p.toggleKind == 'radio') {
      final items = <_TurnPart>[p];
      var j = i + 1;
      while (j < parts.length) {
        final next = parts[j];
        if (next is _TurnPart && next.toggleKind == 'radio') {
          items.add(next);
          j++;
        } else {
          break;
        }
      }
      out.add(_RadioGroupPart(items, 'rg_${p.key}'));
      i = j;
      continue;
    }

    if (p is _LinePart) {
      final items = <_LinePart>[p];
      var j = i + 1;
      while (j < parts.length && parts[j] is _LinePart) {
        items.add(parts[j] as _LinePart);
        j++;
      }
      out.add(_LineGroupPart(items, 'lg_${p.key}'));
      i = j;
      continue;
    }

    if (p is _TurnPart) {
      final items = <_TurnPart>[p];
      var j = i + 1;
      while (j < parts.length) {
        final next = parts[j];
        if (next is _TurnPart && next.toggleKind == p.toggleKind) {
          items.add(next);
          j++;
        } else {
          break;
        }
      }
      out.add(_ToggleGroupPart(items, 'tg_${p.key}'));
      i = j;
      continue;
    }

    if (p is _PressPart && !p.main) {
      final items = <_PressPart>[p];
      var j = i + 1;
      while (j < parts.length) {
        final next = parts[j];
        if (next is _PressPart && !next.main) {
          items.add(next);
          j++;
        } else {
          break;
        }
      }
      final isChoiceGroup = (prevSay != null && _isChoiceSectionHeading(prevSay)) ||
          items.any((it) => it.selected);
      out.add(_PressGroupPart(items, isChoiceGroup, 'pg_${p.key}'));
      i = j;
      continue;
    }

    out.add(p);
    i++;
  }
  return out;
}

class CsUiTreeDialog extends StatefulWidget {
  final String title;
  final String pluginPath;

  const CsUiTreeDialog({
    super.key,
    required this.title,
    required this.pluginPath,
  });

  @override
  State<CsUiTreeDialog> createState() => _CsUiTreeDialogState();
}

class _CsUiTreeDialogState extends State<CsUiTreeDialog> {
  static final Map<String, Future<void>> _pendingByPlugin = {};

  int? _session;
  bool _remoteClosed = false;
  bool _didAct = false;
  bool _needsRestart = false;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _windows = const [];
  int? _expandedDropdownId;
  final Map<int, TextEditingController> _controllers = {};
  final Map<int, FocusNode> _focusNodes = {};
  final Map<int, Timer> _debounceTimers = {};
  final Map<int, String> _lastSentText = {};

  @override
  void initState() {
    super.initState();
    Cs3IsolatedClient.addEventListener(_onEvent);
    _boot();
  }

  @override
  void dispose() {
    Cs3IsolatedClient.removeEventListener(_onEvent);
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    final session = _session;
    final path = widget.pluginPath;
    final shouldReload = _didAct || _needsRestart;
    final shouldClose = session != null && !_remoteClosed;
    if (shouldClose || shouldReload) {
      final prev = _pendingByPlugin[path] ?? Future.value();
      final next = prev.catchError((_) {}).then((_) async {
        if (shouldClose) {
          await Cs3IsolatedClient.closeUi(session: session, force: true)
              .catchError((_) => <String, dynamic>{});
        }
        if (shouldReload) {
          await Cs3IsolatedClient.reloadPlugin(path)
              .catchError((_) => <String, dynamic>{});
        }
      });
      _pendingByPlugin[path] = next;
      unawaited(next.whenComplete(() {
        if (_pendingByPlugin[path] == next) {
          _pendingByPlugin.remove(path);
        }
      }));
    }
    super.dispose();
  }

  Future<void> _boot() async {
    try {
      final pending = _pendingByPlugin[widget.pluginPath];
      if (pending != null) {
        await pending.catchError((_) {});
      }
      if (!mounted) return;
      await Cs3IsolatedClient.loadPlugin(widget.pluginPath);
      if (!mounted) return;
      final res = await Cs3IsolatedClient.openSettings(widget.pluginPath);
      final err = res['error'];
      if (err != null) {
        if (mounted) {
          setState(() {
            _error = err.toString();
            _loading = false;
          });
        }
        return;
      }
      final resultObj = res['result'];
      final session = resultObj is Map
          ? (resultObj['session'] as num?)?.toInt()
          : (res['session'] as num?)?.toInt();
      if (session == null) {
        if (mounted) {
          setState(() {
            _error = 'No settings window opened for this plugin.';
            _loading = false;
          });
        }
        return;
      }
      _session = session;
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _onEvent(Map<String, dynamic> ev) {
    if (!mounted) return;
    final evSession = (ev['session'] as num?)?.toInt();
    final name = ev['event']?.toString();
    if (name == 'ui') {
      if (_session != null && evSession != null && evSession != _session) {
        return;
      }
      _session ??= evSession;
      final rawWindows = ev['windows'];
      final next = rawWindows is List
          ? rawWindows
              .whereType<Map>()
              .where((e) => e['hidden'] != true)
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _windows = next;
        _loading = false;
      });
    } else if (name == 'uiClosed') {
      if (_session == null || evSession != _session) return;
      _remoteClosed = true;
      if (ev['reason']?.toString() == 'restart') {
        _needsRestart = true;
      }
      if (ev['error'] != null) {
        setState(() {
          _error = ev['error'].toString();
          _loading = false;
        });
      } else if (mounted) {
        Navigator.of(context).maybePop();
      }
    } else if (name == 'toast') {
      final msg = ev['text']?.toString() ?? ev['message']?.toString();
      if (msg != null && msg.isNotEmpty) {
        successSnackBar(msg);
      }
    }
  }

  Future<void> _act(int nodeId, String action, [dynamic value]) async {
    final session = _session;
    if (session == null) return;
    _didAct = true;
    try {
      await Cs3IsolatedClient.uiAction(
        session: session,
        node: nodeId,
        action: action,
        value: value,
      );
    } catch (e) {
      errorSnackBar(e.toString());
    }
  }

  Future<void> _requestClose() async {
    final session = _session;
    if (session == null || _remoteClosed) {
      Navigator.of(context).maybePop();
      return;
    }
    _remoteClosed = true;
    if (mounted) Navigator.of(context).maybePop();
    await Cs3IsolatedClient.closeUi(session: session, force: true)
        .catchError((_) => <String, dynamic>{});
  }

  TextEditingController _controllerFor(int nodeId, String initial) {
    final focus = _focusNodes.putIfAbsent(nodeId, () => FocusNode());
    final existing = _controllers[nodeId];
    if (existing != null) {
      if (!focus.hasFocus && existing.text != initial) {
        _lastSentText[nodeId] = initial;
        existing.value = TextEditingValue(
          text: initial,
          selection: TextSelection.collapsed(offset: initial.length),
        );
      }
      return existing;
    }
    _lastSentText[nodeId] = initial;
    return _controllers[nodeId] = TextEditingController(text: initial);
  }

  void _onFieldChanged(int nodeId, String value) {
    if (_lastSentText[nodeId] == value) return;
    _debounceTimers[nodeId]?.cancel();
    _debounceTimers[nodeId] = Timer(const Duration(milliseconds: 350), () {
      _lastSentText[nodeId] = value;
      _act(nodeId, 'text', value);
    });
  }

  void _onFieldSubmitted(int nodeId, String value) {
    _debounceTimers[nodeId]?.cancel();
    _lastSentText[nodeId] = value;
    _act(nodeId, 'text', value).then((_) => _act(nodeId, 'submit'));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final activeWindow = _windows.isNotEmpty ? _windows.last : null;
    final rawRoot = activeWindow?['root'];
    final wholeParts = rawRoot is Map
        ? _extractParts(_UiNode(Map<String, dynamic>.from(rawRoot)))
        : const <_UiPart>[];

    final named = activeWindow?['title']?.toString().trim();
    final hasNamed = named != null && named.isNotEmpty;
    final leadIdx = wholeParts.indexWhere(
      (p) => p is! _PressPart || _alnumRegex.hasMatch(p.text),
    );
    final leadSay = leadIdx >= 0 ? wholeParts[leadIdx] : null;
    final firstHeading = (!hasNamed &&
            leadSay is _SayPart &&
            leadSay.heading &&
            leadSay.text.length < 60)
        ? leadSay
        : null;
    final firstBar = wholeParts.isNotEmpty && wholeParts.first is _BarPart
        ? wholeParts.first as _BarPart
        : null;
    final barredTitle = (!hasNamed &&
            firstHeading == null &&
            (firstBar?.title?.length ?? 99) < 60)
        ? firstBar?.title
        : null;

    final headerTitle = hasNamed
        ? named
        : (firstHeading?.text ?? barredTitle ?? widget.title);

    final kept = firstHeading != null
        ? [
            for (var i = 0; i < wholeParts.length; i++)
              if (i != leadIdx) wholeParts[i],
          ]
        : wholeParts;

    final topBar = (kept.isNotEmpty && kept.first is _BarPart)
        ? kept.first as _BarPart
        : null;

    final resolvedTitle = (topBar?.title != null &&
            topBar!.title!.trim().isNotEmpty &&
            topBar.title!.length < 60)
        ? topBar.title!
        : headerTitle;

    final bodyParts = _groupParts(
      topBar == null
          ? kept
          : [
              if (topBar.note != null)
                _SayPart(topBar.note!, false, '${topBar.key}n'),
              ...kept.skip(1),
            ],
    );

    return AnymeXDialog(
      width: 540,
      showCancelButton: false,
      showConfirmButton: false,
      autoDismiss: false,
      onConfirm: _requestClose,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(resolvedTitle, topBar),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: colors.outlineVariant.opaque(0.3, iReallyMeanIt: true),
          ),
          const SizedBox(height: 12),
          _buildBody(bodyParts, activeWindow),
        ],
      ),
    );
  }

  Widget _buildHeader(String headerTitle, _BarPart? topBar) {
    return Row(
      children: [
        if (topBar != null)
          for (final action in topBar.left) ...[
            _buildPillAction(action, emphasized: true),
            const SizedBox(width: 8),
          ],
        Expanded(
          child: AnymeXText(
            headerTitle,
            variant: TextVariant.bold,
            size: 17,
            maxLines: 1,
          ),
        ),
        if (topBar != null)
          for (final action in topBar.right) ...[
            const SizedBox(width: 6),
            _buildPillAction(action, emphasized: true),
          ],
      ],
    );
  }

  Widget _buildBody(
    List<_UiPart> parts,
    Map<String, dynamic>? activeWindow,
  ) {
    final colors = context.colors;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: AnymeXProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 36, color: colors.error),
            const SizedBox(height: 12),
            AnymeXText(
              _error!,
              maxLines: 8,
              textAlign: TextAlign.center,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      );
    }
    if (activeWindow?['root'] is! Map || parts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: AnymeXText(
            'No configurable settings found.',
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _buildPart(parts, i),
        ],
      ],
    );
  }

  Widget _buildPart(List<_UiPart> parts, int index) {
    final part = parts[index];
    final colors = context.colors;
    switch (part) {
      case _SayPart():
        final next = index + 1 < parts.length ? parts[index + 1] : null;
        final isSectionLabel = !part.heading &&
            part.text.length <= 28 &&
            !part.text.trimRight().endsWith('.') &&
            (next is _PressGroupPart ||
                next is _RadioGroupPart ||
                next is _LineGroupPart ||
                next is _ToggleGroupPart ||
                next is _ChoosePart ||
                next is _ButtonsPart ||
                next is _SlidePart);
        return Padding(
          padding: EdgeInsets.only(
            left: 4,
            right: 4,
            top: (part.heading || isSectionLabel) ? 8 : 0,
            bottom: 2,
          ),
          child: AnymeXText(
            part.text,
            variant: (part.heading || isSectionLabel)
                ? TextVariant.semiBold
                : TextVariant.regular,
            size: part.heading ? 14 : (isSectionLabel ? 12 : 13),
            color: isSectionLabel
                ? colors.primary
                : (part.heading ? colors.onSurface : colors.onSurfaceVariant),
            maxLines: 12,
          ),
        );
      case _PressPart():
        if (part.main) {
          return Align(
            alignment: Alignment.centerLeft,
            child: AnymeXButton(
              onTap: part.enabled ? () => _act(part.id, 'click') : () {},
              borderRadius: BorderRadius.circular(20),
              child: AnymeXText(
                part.text,
                variant: TextVariant.semiBold,
                color: colors.onPrimary,
                maxLines: 1,
              ),
            ),
          );
        }
        return _buildPressGroup(_PressGroupPart([part], false, part.key));
      case _PressGroupPart():
        return _buildPressGroup(part);
      case _RadioGroupPart():
        final hasLeading =
            part.items.any((it) => _splitLeadingGlyph(it.text).$1 != null);
        final hasSubtitle =
            part.items.any((it) => (it.note ?? '').isNotEmpty);
        return AnymeXTileBuilder<_TurnPart>(
          items: part.items,
          isRadio: true,
          isSelection: true,
          isSelected: (item) => item.on,
          getTitle: (item) => _splitLeadingGlyph(item.text).$2,
          getSubtitle: hasSubtitle ? (item) => item.note ?? '' : null,
          getLeading:
              hasLeading ? (item) => _glyphBadge(_splitLeadingGlyph(item.text).$1) : null,
          isEnabled: (item) => item.enabled,
          onItemPressed: (item) => _act(item.id, 'click'),
        );
      case _ToggleGroupPart():
        return AnymeXSectionBuilder(
          children: [for (final t in part.items) _buildTurnTile(t)],
        );
      case _LineGroupPart():
        return AnymeXSectionBuilder(
          children: [for (final l in part.items) _buildLineTile(l)],
        );
      case _ButtonsPart():
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < part.items.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildPillAction(
                  _SmallAction(
                    part.items[i].id,
                    part.items[i].text,
                    null,
                    part.items[i].enabled,
                    '',
                  ),
                  emphasized: false,
                ),
              ],
            ],
          ),
        );
      case _ChipsPart():
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < part.items.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildPillAction(part.items[i], emphasized: false),
              ],
            ],
          ),
        );
      case _TurnPart():
        return _buildTurnTile(part);
      case _ChoosePart():
        return _buildChooseTile(part);
      case _LinePart():
        return _buildLineTile(part);
      case _BarPart():
        return _buildBarRow(part);
      case _SlidePart():
        return AnymeXTile.slider(
          title: part.label ?? 'Value',
          subtitle: part.subtitle,
          value: part.value.toDouble().clamp(0, part.max.toDouble()),
          min: 0,
          max: part.max.toDouble(),
          divisions: part.max <= 100 ? part.max : 100,
          enabled: part.enabled,
          backgroundColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(18),
          onChanged:
              part.enabled ? (v) => _act(part.id, 'slide', v.round()) : null,
        );
      case _WritePart():
        return _buildField(part);
      case _ProgressPart():
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(child: AnymeXProgressIndicator()),
        );
    }
  }

  Widget _buildPressGroup(_PressGroupPart group) {
    final colors = context.colors;
    final hasLeading =
        group.items.any((it) => _splitLeadingGlyph(it.text).$1 != null);
    final hasSubtitle =
        group.items.any((it) => (_cleanNote(it) ?? '').isNotEmpty);
    final hasTrailing = group.items.any((it) => it.value != null);
    if (group.isChoiceGroup) {
      return AnymeXTileBuilder<_PressPart>(
        items: group.items,
        isRadio: true,
        isSelection: true,
        isSelected: (item) => item.selected,
        getTitle: (item) => _splitLeadingGlyph(item.text).$2,
        getSubtitle: hasSubtitle ? (item) => _cleanNote(item) ?? '' : null,
        getLeading: hasLeading
            ? (item) => _glyphBadge(_splitLeadingGlyph(item.text).$1)
            : null,
        isEnabled: (item) => item.enabled,
        onItemPressed: (item) => _act(item.id, 'click'),
      );
    }
    return AnymeXTileBuilder<_PressPart>(
      items: group.items,
      isSelection: false,
      getTitle: (item) => _splitLeadingGlyph(item.text).$2,
      getSubtitle: hasSubtitle ? (item) => _cleanNote(item) ?? '' : null,
      getLeading: hasLeading
          ? (item) => _glyphBadge(_splitLeadingGlyph(item.text).$1)
          : null,
      showChevron: (_) => true,
      isEnabled: (item) => item.enabled,
      getTrailing: hasTrailing
          ? (item) => item.value == null
              ? const SizedBox.shrink()
              : AnymeXText(
                  item.value!,
                  size: 12,
                  color: colors.onSurfaceVariant,
                  maxLines: 1,
                )
          : null,
      onItemPressed: (item) => _act(item.id, 'click'),
    );
  }

  String? _cleanNote(_PressPart part) {
    final (_, title) = _splitLeadingGlyph(part.text);
    final (glyph, _) = _splitLeadingGlyph(part.text);
    String? note = part.note;
    if (note != null) {
      final (ng, nw) = _splitLeadingGlyph(note);
      if (ng != null && ng == glyph) note = nw;
      if (_echoesTitle(note, title)) note = null;
    }
    return note;
  }

  Widget _glyphBadge(String? glyph) {
    if (glyph == null) return const SizedBox.shrink();
    return AnymeXText(glyph, size: 16, maxLines: 1);
  }

  Widget _buildTurnTile(_TurnPart part) {
    final (glyph, title) = _splitLeadingGlyph(part.text);
    final leading = glyph == null
        ? null
        : AnymeXContainer(
            width: 36,
            height: 36,
            radius: 10,
            color: context.colors.surface,
            alignment: Alignment.center,
            child: AnymeXText(glyph, size: 16, maxLines: 1),
          );
    if (part.toggleKind == 'radio') {
      return AnymeXTile.radio(
        leading: leading,
        title: title,
        subtitle: part.note,
        selected: part.on,
        enabled: part.enabled,
        onTap: part.enabled ? () => _act(part.id, 'click') : null,
      );
    }
    if (part.toggleKind == 'checkbox') {
      return AnymeXTile.checkbox(
        leading: leading,
        title: title,
        subtitle: part.note,
        value: part.on,
        enabled: part.enabled,
        onChanged: part.enabled ? (v) => _act(part.id, 'check', v) : null,
      );
    }
    return AnymeXTile.toggle(
      leading: leading,
      title: title,
      subtitle: part.note,
      value: part.on,
      enabled: part.enabled,
      onChanged: part.enabled ? (v) => _act(part.id, 'check', v) : null,
    );
  }

  Widget _buildChooseTile(_ChoosePart part) {
    final colors = context.colors;
    final selectedText =
        (part.selected >= 0 && part.selected < part.options.length)
            ? part.options[part.selected]
            : null;
    final expanded = _expandedDropdownId == part.id;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnymeXTile(
          title: part.label ?? selectedText ?? 'Select option',
          subtitle: part.label != null ? selectedText : null,
          enabled: part.enabled,
          backgroundColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(18),
          showChevron: false,
          trailing: Icon(
            expanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            color: colors.onSurfaceVariant,
          ),
          onTap: part.enabled
              ? () => setState(() {
                    _expandedDropdownId = expanded ? null : part.id;
                  })
              : null,
        ),
        if (expanded) ...[
          const SizedBox(height: 6),
          AnymeXTileBuilder<int>(
            items: [for (var i = 0; i < part.options.length; i++) i],
            selectedItem: part.selected,
            isRadio: true,
            isSelection: true,
            getTitle: (i) => part.options[i],
            isEnabled: (_) => part.enabled,
            onItemPressed: (i) {
              setState(() => _expandedDropdownId = null);
              _act(part.id, 'select', i);
            },
          ),
        ],
      ],
    );
  }

  Widget _buildLineTile(_LinePart part) {
    final turn = part.turn;
    final isCheckbox = turn?.toggleKind == 'checkbox';
    final trailingActions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final action in part.actions) ...[
          const SizedBox(width: 6),
          _buildPillAction(action, emphasized: false),
        ],
        if (turn != null && !isCheckbox) ...[
          const SizedBox(width: 8),
          Switch(
            value: turn.on,
            onChanged: turn.enabled ? (v) => _act(turn.id, 'check', v) : null,
          ),
        ],
      ],
    );
    return AnymeXTile(
      leading: (turn != null && isCheckbox)
          ? Checkbox(
              value: turn.on,
              onChanged:
                  turn.enabled ? (v) => _act(turn.id, 'check', v ?? false) : null,
            )
          : null,
      title: part.text,
      subtitle: part.note,
      showChevron: false,
      enabled: turn?.enabled ?? true,
      trailing: trailingActions,
      onTap: (turn != null && turn.enabled)
          ? () => _act(turn.id, 'check', !turn.on)
          : null,
    );
  }

  Widget _buildBarRow(_BarPart part) {
    return Row(
      children: [
        for (final action in part.left) ...[
          _buildPillAction(action, emphasized: false),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (part.title != null)
                AnymeXText(
                  part.title!,
                  variant: TextVariant.semiBold,
                  size: 14,
                  maxLines: 2,
                ),
              if (part.note != null)
                AnymeXText(
                  part.note!,
                  size: 12,
                  color: context.colors.onSurfaceVariant,
                  maxLines: 2,
                ),
            ],
          ),
        ),
        for (final action in part.right) ...[
          const SizedBox(width: 6),
          _buildPillAction(action, emphasized: false),
        ],
      ],
    );
  }

  Widget _buildPillAction(_SmallAction action, {required bool emphasized}) {
    final colors = context.colors;
    final bg = emphasized
        ? colors.primaryContainer
        : colors.surfaceContainerHighest.opaque(0.75, iReallyMeanIt: true);
    final fg = emphasized ? colors.onPrimaryContainer : colors.onSurface;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.enabled ? () => _act(action.id, 'click') : null,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: action.icon != null ? 9 : 12,
            vertical: action.icon != null ? 8 : 7,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (action.icon != null)
                Icon(action.icon, size: 17, color: fg)
              else
                AnymeXText(
                  action.text,
                  variant: TextVariant.semiBold,
                  size: 12,
                  color: fg,
                  maxLines: 1,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(_WritePart part) {
    final colors = context.colors;
    final input = part.node.str('input') ?? 'text';
    final hint = part.node.str('hint');
    final initial = part.node.str('text') ?? '';
    final ctrl = _controllerFor(part.node.id, initial);
    final focus = _focusNodes[part.node.id]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (part.label != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: AnymeXText(
              part.label!,
              variant: TextVariant.semiBold,
              size: 12,
              color: colors.primary,
            ),
          ),
        ],
        TextField(
          controller: ctrl,
          focusNode: focus,
          enabled: part.node.enabled,
          obscureText: input == 'password',
          maxLines: input == 'multiline' ? 3 : 1,
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            isDense: true,
          ),
          onChanged: (v) => _onFieldChanged(part.node.id, v),
          onSubmitted: (v) => _onFieldSubmitted(part.node.id, v),
        ),
      ],
    );
  }
}
