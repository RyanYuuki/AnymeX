import 'package:anymex/services/background/anilist_background_sync.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/image_upload_service.dart';
import 'dart:convert';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/models/Anilist/anilist_user_settings.dart';
import 'package:anymex/utils/al_about_me.dart';
import 'package:anymex/utils/markdown.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_icon_wrapper.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/helper/scroll_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/database/kv_helper.dart';
import 'package:anymex/services/anilist_notification_service.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

const _fallbackTitleLanguageValues = ['ROMAJI', 'ENGLISH', 'NATIVE'];
const _fallbackStaffNameLanguageValues = ['ROMAJI_WESTERN', 'ROMAJI', 'NATIVE'];
const _fallbackScoreFormatValues = [
  'POINT_100',
  'POINT_10_DECIMAL',
  'POINT_10',
  'POINT_5',
  'POINT_3',
];
const _rowOrderValues = ['score', 'title', 'updatedAt', 'id'];
const _activityMergeTimeValues = [360, 720, 1440, 2880, 4320, 10080, 20160, 29160];

String _pretty(String raw) => raw
    .split('_')
    .where((p) => p.isNotEmpty)
    .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase())
    .join(' ');

String _activityMergeLabel(int m) {
  final l = Get.context!.l10n;
  return switch (m) {
    360 => l.hoursCount(6),
    720 => l.hoursCount(12),
    1440 => l.daysCount(1),
    2880 => l.daysCount(2),
    4320 => l.daysCount(3),
    10080 => l.weeksCount(1),
    20160 => l.weeksCount(2),
    29160 => l.alwaysLabel,
    _ => '$m minutes',
  };
}

String _titleLanguageLabel(String v) {
  final l = Get.context!.l10n;
  return switch (v) {
    'ROMAJI' => l.romajiExample,
    'ENGLISH' => l.englishExample,
    'NATIVE' => l.nativeExample,
    _ => _pretty(v),
  };
}

String _staffNameLanguageLabel(String v) {
  final l = Get.context!.l10n;
  return switch (v) {
    'ROMAJI_WESTERN' => l.romajiWesternExample,
    'ROMAJI' => l.romajiStaffExample,
    'NATIVE' => l.nativeStaffExample,
    _ => _pretty(v),
  };
}

String _scoreFormatLabel(String v) {
  final l = Get.context!.l10n;
  return switch (v) {
    'POINT_100' => l.scoreFormat100,
    'POINT_10_DECIMAL' => l.scoreFormat10Decimal,
    'POINT_10' => l.scoreFormat10,
    'POINT_5' => l.scoreFormat5,
    'POINT_3' => l.scoreFormat3,
    _ => _pretty(v),
  };
}

String _rowOrderLabel(String v) {
  final l = Get.context!.l10n;
  return switch (v) {
    'score' => 'Score',
    'title' => 'Title',
    'updatedAt' => l.lastUpdated,
    'id' => l.lastAdded,
    _ => _pretty(v),
  };
}

const _animeBaseSectionOrder = ['Watching', 'Planning', 'Completed', 'Dropped', 'Paused', 'Rewatching'];
const _mangaBaseSectionOrder = ['Reading', 'Planning', 'Completed', 'Dropped', 'Paused', 'Rereading'];
const _fallbackAnimeCompletedSplitSections = [
  'Completed TV', 'Completed Movie', 'Completed OVA', 'Completed ONA',
  'Completed TV Short', 'Completed Special', 'Completed Music',
];
const _fallbackMangaCompletedSplitSections = [
  'Completed Manga', 'Completed Novel', 'Completed One Shot',
];
const _animeCompletedFormats = ['TV', 'MOVIE', 'OVA', 'ONA', 'TV_SHORT', 'SPECIAL', 'MUSIC'];
const _mangaCompletedFormats = ['MANGA', 'NOVEL', 'ONE_SHOT'];

const _legacyTimezoneMap = <String, String>{
  'Etc/UTC': '00:00', 'UTC': '00:00', 'Asia/Kolkata': '05:30', 'Asia/Tokyo': '09:00',
  'Asia/Seoul': '09:00', 'Asia/Shanghai': '08:00', 'Asia/Bangkok': '07:00',
  'Asia/Singapore': '08:00', 'Asia/Dubai': '04:00', 'Europe/London': '00:00',
  'Europe/Paris': '01:00', 'Europe/Berlin': '01:00', 'Europe/Moscow': '03:00',
  'America/New_York': '-05:00', 'America/Chicago': '-06:00',
  'America/Denver': '-07:00', 'America/Los_Angeles': '-08:00',
  'America/Toronto': '-05:00', 'America/Sao_Paulo': '-03:00',
  'Australia/Sydney': '11:00', 'Australia/Melbourne': '11:00',
  'Pacific/Auckland': '13:00',
  'Asia/Hong_Kong': '08:00', 'Asia/Manila': '08:00', 'Asia/Taipei': '08:00',
  'Asia/Jakarta': '07:00', 'Asia/Kuala_Lumpur': '08:00', 'Asia/Karachi': '05:00',
  'Asia/Dhaka': '06:00', 'Europe/Rome': '01:00', 'Europe/Madrid': '01:00',
  'Europe/Athens': '02:00', 'Europe/Istanbul': '03:00', 'America/Mexico_City': '-06:00',
  'America/Bogota': '-05:00', 'America/Argentina/Buenos_Aires': '-03:00',
  'America/Phoenix': '-07:00', 'Australia/Brisbane': '10:00', 'Australia/Perth': '08:00',
  'Pacific/Honolulu': '-10:00',
};

String _normalizeTimezoneValue(String? value) {
  final raw = (value ?? '').trim();
  if (raw.isEmpty) {
    final minutes = DateTime.now().timeZoneOffset.inMinutes;
    final sign = minutes < 0 ? '-' : '';
    final abs = minutes.abs();
    return '$sign${(abs ~/ 60).toString().padLeft(2, '0')}:${(abs % 60).toString().padLeft(2, '0')}';
  }
  
  if (raw.startsWith('Etc/GMT') || raw.startsWith('GMT')) {
    final signMatch = RegExp(r'GMT([+-]?)(\d+)').firstMatch(raw);
    if (signMatch != null) {
      final sign = signMatch.group(1) ?? '';
      final hours = int.tryParse(signMatch.group(2) ?? '0') ?? 0;
      final offsetSign = (sign == '-') ? '' : '-';
      return '$offsetSign${hours.toString().padLeft(2, '0')}:00';
    }
  }

  final converted = _legacyTimezoneMap[raw] ?? raw;
  final normalized = converted.startsWith('+') ? converted.substring(1) : converted;
  return RegExp(r'^-?\d{2}:\d{2}$').hasMatch(normalized) ? normalized : '00:00';
}

String _timezoneLabel(String value) {
  final names = <String>[];
  for (final entry in _legacyTimezoneMap.entries) {
    if (entry.value == value) {
      final parts = entry.key.split('/');
      names.add(parts.last.replaceAll('_', ' '));
    }
  }

  final sign = value.startsWith('-') ? '' : '+';
  final offsetLabel = '(GMT$sign$value)';
  
  if (names.isNotEmpty) {
    final namesStr = names.take(2).join(', ');
    return '$namesStr $offsetLabel';
  }
  return offsetLabel;
}

String _formatOffset(int minutes) {
  final sign = minutes < 0 ? '-' : '';
  final abs = minutes.abs();
  return '$sign${(abs ~/ 60).toString().padLeft(2, '0')}:${(abs % 60).toString().padLeft(2, '0')}';
}

List<String> _buildTimezoneOffsets() {
  final offsets = <int>{
    for (var m = -12 * 60; m <= 14 * 60; m += 30) m,
    -570, -210, 345, 525, 765,
  }.toList()..sort();
  return offsets.map(_formatOffset).toList(growable: false);
}

bool _hasAnySection(List<String> sectionOrder, List<String> candidates) {
  final current = sectionOrder.map((e) => e.trim().toLowerCase()).toSet();
  return candidates.any((v) => current.contains(v.toLowerCase()));
}

List<String> _buildCompletedSectionsFromMediaFormats(
  List<String> allMediaFormats, {required bool anime}) {
  final preferred = anime ? _animeCompletedFormats : _mangaCompletedFormats;
  final available = allMediaFormats.toSet();
  final sections = [for (final f in preferred) if (available.contains(f)) 'Completed ${_pretty(f)}'];
  if (sections.isNotEmpty) return sections;
  return anime ? _fallbackAnimeCompletedSplitSections : _fallbackMangaCompletedSplitSections;
}

List<String> _sectionOrderOptions({
  required List<String> base,
  required List<String> splitCompletedSections,
  required bool splitCompleted,
}) => [base.first, base[1], if (splitCompleted) ...splitCompletedSections else 'Completed', ...base.skip(3)];

List<String> _normalizeSectionOrder(List<String> source, List<String> allowedValues) {
  final allowedByKey = {for (final v in allowedValues) v.toLowerCase(): v};
  final seen = <String>{};
  final ordered = <String>[];
  for (final item in source) {
    final canonical = allowedByKey[item.trim().toLowerCase()];
    if (canonical == null || !seen.add(canonical)) continue;
    ordered.add(canonical);
  }
  for (final v in allowedValues) {
    if (seen.add(v)) ordered.add(v);
  }
  return ordered;
}


class SettingsAnilistApi extends StatefulWidget {
  final bool embedded;

  const SettingsAnilistApi({super.key, this.embedded = false});

  @override
  State<SettingsAnilistApi> createState() => _SettingsAnilistApiState();
}

class _SettingsAnilistApiState extends State<SettingsAnilistApi> {
  final _auth = Get.find<AnilistAuth>();
  final _aboutController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _aboutPreview = false;
  bool _aboutEditorExpanded = false;
  bool _aboutPreviewExpanded = true;
  bool _isUploadingAboutImage = false;
  String? _error;
  String? _initialSnapshot;
  AnilistUserSettings? _settings;

  List<String> _titleLanguageValues = List.from(_fallbackTitleLanguageValues);
  List<String> _staffNameLanguageValues = List.from(_fallbackStaffNameLanguageValues);
  List<String> _scoreFormatValues = List.from(_fallbackScoreFormatValues);
  List<String> _animeCompletedSplitSections = List.from(_fallbackAnimeCompletedSplitSections);
  List<String> _mangaCompletedSplitSections = List.from(_fallbackMangaCompletedSplitSections);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _saveSettings();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final cached = _auth.cachedSettings;
    final cachedMeta = _auth.cachedMetadata;
    if (cached != null) {
      _applySettings(cached, cachedMeta);
    } else {
      setState(() { _loading = true; _error = null; });
    }
    try {
      final fetched = await _auth.fetchUserSettings();
      final metadata = await _auth.fetchSettingsMetadata();
      if (fetched == null && cached == null) {
        setState(() { _error = context.l10n.unableToLoadAnilistSettings; _loading = false; });
        return;
      }
      if (fetched != null) {
        _auth.cachedSettings = fetched;
        _auth.cachedMetadata = metadata;
        _auth.syncProfileCustomListNames(fetched);
        _applySettings(fetched, metadata);
      }
    } catch (e) {
      if (_settings == null) {
        setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
      }
    }
  }

  void _applySettings(AnilistUserSettings fetched, AnilistSettingsMetadata? metadata) {
    _aboutController.text = fetched.about ?? '';
    final meta = metadata ?? const AnilistSettingsMetadata(
      titleLanguageValues: [], staffNameLanguageValues: [],
      scoreFormatValues: [], mediaFormatValues: [],
    );
    final mediaFormats = List<String>.from(meta.mediaFormatValues);
    final animeSplit = _buildCompletedSectionsFromMediaFormats(mediaFormats, anime: true);
    final mangaSplit = _buildCompletedSectionsFromMediaFormats(mediaFormats, anime: false);
    final applied = fetched.copyWith(
      splitCompletedAnime: fetched.splitCompletedAnime ||
          _hasAnySection(fetched.animeSectionOrder, animeSplit),
      splitCompletedManga: fetched.splitCompletedManga ||
          _hasAnySection(fetched.mangaSectionOrder, mangaSplit),
    );
    _initialSnapshot = jsonEncode(applied.copyWith(
      about: _aboutController.text.trim().isEmpty ? null : _aboutController.text.trim(),
      timezone: (applied.timezone ?? '').trim().isEmpty ? null : applied.timezone!.trim(),
    ).toGraphQlVariables());
    setState(() {
      _settings = applied;
      _titleLanguageValues = meta.titleLanguageValues.isEmpty
          ? List.from(_fallbackTitleLanguageValues)
          : List.from(meta.titleLanguageValues.where((v) => !v.contains('STYLISED')));
      _staffNameLanguageValues = meta.staffNameLanguageValues.isEmpty
          ? List.from(_fallbackStaffNameLanguageValues)
          : List.from(meta.staffNameLanguageValues);
      _scoreFormatValues = meta.scoreFormatValues.isEmpty
          ? List.from(_fallbackScoreFormatValues)
          : List.from(meta.scoreFormatValues);
      _animeCompletedSplitSections = animeSplit;
      _mangaCompletedSplitSections = mangaSplit;
      _loading = false;
    });
  }

  Future<void> _saveSettings() async {
    final current = _settings;
    if (current == null || _saving) return;
    final aboutText = _aboutController.text;
    final updated = current.copyWith(
      about: aboutText.trim().isEmpty ? null : aboutText.trim(),
      timezone: (current.timezone ?? '').trim().isEmpty ? null : current.timezone!.trim(),
    );
    final serialized = jsonEncode(updated.toGraphQlVariables());
    if (_initialSnapshot != null && _initialSnapshot == serialized) return;
    if (mounted) {
      setState(() { _saving = true; _error = null; });
    } else {
      _saving = true;
    }
    try {
      final saved = await _auth.updateUserSettings(updated);
      _initialSnapshot = jsonEncode((saved ?? updated).toGraphQlVariables());
      if (mounted) {
        setState(() { _settings = saved ?? updated; _saving = false; });
      } else {
        _settings = saved ?? updated;
        _saving = false;
      }
      final anilistData = Get.find<AnilistData>();
      anilistData.fetchAnilistHomepage();
      anilistData.fetchAnilistMangaPage();
      _auth.fetchUserAnimeList(force: true);
      _auth.fetchUserMangaList(force: true);
      snackBar(Get.context!.l10n.settingsSavedSuccessfully, snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      if (mounted) {
        setState(() { _saving = false; _error = e.toString().replaceFirst('Exception: ', ''); });
      } else {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      }
      snackBar(_error ?? context.l10n.failedToSave, snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _update(void Function(AnilistUserSettings s) updater) {
    final s = _settings;
    if (s == null) return;
    updater(s);
    _auth.cachedSettings = s;
    _auth.syncProfileCustomListNames(s);
    setState(() {});
  }

  // About

  Future<void> _attachAboutImage() async {
    if (_isUploadingAboutImage) return;
    final l10n = context.l10n;
    setState(() => _isUploadingAboutImage = true);
    try {
      final outcome = await ImageAttachmentHelper.pickAndUpload(
        onPicked: () => snackBar(l10n.uploadingImage),
      );
      if (outcome != null && mounted) {
        ImageAttachmentHelper.insertInto(
          _aboutController,
          outcome.url,
          ImageEmbedFlavor.anilist,
          mimeType: outcome.mimeType,
        );
        setState(() {});
      }
    } catch (e) {
      snackBar(ImageAttachmentHelper.message(e, l10n));
    } finally {
      if (mounted) setState(() => _isUploadingAboutImage = false);
    }
  }

  void _insertAboutText(String text) {
    final sel = _aboutController.selection;
    final val = _aboutController.text;
    final start = sel.isValid ? sel.start : val.length;
    final end = sel.isValid ? sel.end : val.length;
    _aboutController.value = TextEditingValue(
      text: val.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  void _wrapAboutSelection({required String prefix, required String suffix, String placeholder = 'text'}) {
    final sel = _aboutController.selection;
    final val = _aboutController.text;
    final hasSel = sel.isValid && sel.start != sel.end;
    final start = sel.isValid ? sel.start : val.length;
    final end = sel.isValid ? sel.end : val.length;
    final selected = hasSel ? val.substring(start, end) : placeholder;
    final wrapped = '$prefix$selected$suffix';
    _aboutController.value = TextEditingValue(
      text: val.replaceRange(start, end, wrapped),
      selection: hasSel
          ? TextSelection(baseOffset: start, extentOffset: start + wrapped.length)
          : TextSelection(baseOffset: start + prefix.length, extentOffset: start + prefix.length + selected.length),
    );
  }

  String _previewAbout(String input) {
    var text = input;
    final hasMarkdown = RegExp(
      r'(^|\n)\s*(#{1,6}\s|>\s|(?:\*|-|\d+\.)\s|```|~~|\*\*|__|' r'\[[^\]]+\]\(|!\[[^\]]*\]\(|(?:_{3,}|-{3,}|\*{3,})\s*$)',
      multiLine: true,
    ).hasMatch(text);
    if (hasMarkdown) text = parseMarkdown(text);
    return text.replaceAllMapped(
      RegExp(r'''(?<!["\\'>])(https?://(?:www\.)?anilist\.co/(?:anime|manga)/\d+(?:/[^\s<]*)?)''', caseSensitive: false),
      (m) { final url = m[1] ?? ''; return '<a href="$url">$url</a>'; },
    );
  }

  // pickers

  Future<void> _showOptionPicker<T>({
    required String title,
    required List<T> items,
    required T value,
    required String Function(T) itemLabel,
    required ValueChanged<T> onChanged,
  }) async {
    final selected = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) {
        final maxH = MediaQuery.of(sheetCtx).size.height * 0.72;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 44, height: 4, margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: context.colors.outline.opaque(0.45), borderRadius: BorderRadius.circular(999))),
              Align(alignment: Alignment.centerLeft,
                child: AnymeXText(title, style: TextStyle(color: context.colors.onSurface, fontSize: 17, fontWeight: FontWeight.w700))),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: (maxH - 90).clamp(120.0, 560.0)),
                child: ListView.separated(
                  shrinkWrap: true, primary: false, itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final item = items[index];
                    final sel = item == value;
                    return Material(
                      color: sel ? context.colors.primary.opaque(0.16) : context.colors.surfaceContainer.opaque(0.72),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(sheetCtx, item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                          child: Row(children: [
                            Expanded(child: AnymeXText(itemLabel(item),
                              style: TextStyle(color: context.colors.onSurface, fontSize: 15,
                                fontWeight: sel ? FontWeight.w700 : FontWeight.w500))),
                            Icon(sel ? Icons.check_circle_rounded : Icons.circle_outlined, size: 19,
                              color: sel ? context.colors.primary : context.colors.onSurface.opaque(0.5)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      },
    );
    if (selected != null) onChanged(selected);
  }

  Future<void> _editSectionOrder({
    required String title,
    required List<String> current,
    required List<String> allowedValues,
    required ValueChanged<List<String>> onApply,
  }) async {
    var order = _normalizeSectionOrder(current, allowedValues);
    await showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: context.colors.surface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: AnymeXText(context.l10n.sectionOrder(title.toString()), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                TextButton(onPressed: () { onApply(order); Navigator.pop(context); }, child: AnymeXText(context.l10n.done2)),
              ]),
              const SizedBox(height: 8),
              AnymeXText(context.l10n.dragToReorderStatusSections,
                style: TextStyle(fontSize: 13, color: context.colors.onSurface.opaque(0.65))),
              const SizedBox(height: 12),
              SizedBox(
                height: 340,
                child: ReorderableListView.builder(
                  itemCount: order.length,
                  onReorder: (old, neu) {
                    if (neu > old) neu -= 1;
                    final next = List<String>.from(order);
                    next.insert(neu, next.removeAt(old));
                    setModalState(() => order = next);
                  },
                  itemBuilder: (_, i) => Card(
                    key: ValueKey('section-${order[i]}'),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(leading: const Icon(Icons.drag_indicator_rounded), title: AnymeXText(_pretty(order[i]))),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _editCustomLists({
    required String title,
    required List<String> current,
    required ValueChanged<List<String>> onApply,
  }) async {
    var local = List<String>.from(current);
    final inputController = TextEditingController();
    await showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          void addItem() {
            final next = inputController.text.trim();
            if (next.isEmpty || local.any((i) => i.toLowerCase() == next.toLowerCase())) {
              inputController.clear(); return;
            }
            setModalState(() => local = [...local, next]);
            inputController.clear();
          }
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 10,
                bottom: MediaQuery.viewInsetsOf(context).bottom + 14),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 44, height: 4, margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: context.colors.outline.opaque(0.45), borderRadius: BorderRadius.circular(999))),
                Row(children: [
                  Expanded(child: AnymeXText(title, style: TextStyle(color: context.colors.onSurface, fontSize: 18, fontWeight: FontWeight.w700))),
                  TextButton(onPressed: () { onApply(local); Navigator.pop(sheetContext); }, child: AnymeXText(context.l10n.done2)),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(
                    controller: inputController, onSubmitted: (_) => addItem(),
                    decoration: InputDecoration(
                      hintText: context.l10n.newCustomListName, filled: true,
                      fillColor: context.colors.surfaceContainer.opaque(0.72),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: context.colors.outline.opaque(0.25))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: context.colors.primary.opaque(0.75), width: 1.25)),
                    ),
                  )),
                  const SizedBox(width: 10),
                  FilledButton(onPressed: addItem,
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: EdgeInsets.zero),
                    child: const Icon(Icons.add_rounded)),
                ]),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.48),
                  child: local.isEmpty
                      ? Container(width: double.infinity, padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: context.colors.surfaceContainer.opaque(0.6), borderRadius: BorderRadius.circular(14)),
                          child: AnymeXText(context.l10n.noCustomListsYet2, style: TextStyle(color: context.colors.onSurface.opaque(0.65))))
                      : ListView.separated(
                          shrinkWrap: true, itemCount: local.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, index) => Material(
                            color: context.colors.surfaceContainer.opaque(0.72),
                            borderRadius: BorderRadius.circular(14),
                            child: ListTile(dense: true, title: AnymeXText(local[index]),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: context.colors.error),
                                onPressed: () => setModalState(() { local = List.from(local)..removeAt(index); }),
                              )),
                          ),
                        ),
                ),
              ]),
            ),
          );
        },
      ),
    );
    inputController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      if (_loading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (_error != null && _settings == null) {
        return _buildError();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) _buildInlineError(),
          _buildGeneralSection(),
          _buildNotificationSection(),
          _buildListSection(),
          _buildOtherSection(),
        ],
      );
    }

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.anilistSettings2,
      body: Builder(
        builder: (ctx) => _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null && _settings == null
                        ? _buildError()
                        : ScrollWrapper(
                            comfortPadding: false,
                            customPadding:
                                EdgeInsets.fromLTRB(16, AnymeXHeaderScope.of(ctx), 16, 28),
                            children: [
                              if (_error != null) _buildInlineError(),
                              _buildGeneralSection(),
                              _buildNotificationSection(),
                              _buildListSection(),
                              _buildOtherSection(),
                            ],
                          )
      )
    );
  }

  Widget _buildGeneralSection() {
    final s = _settings!;
    final titleValues = _titleLanguageValues.contains(s.titleLanguage)
        ? _titleLanguageValues
        : <String>[..._titleLanguageValues, s.titleLanguage];
    final staffValues = _staffNameLanguageValues.contains(s.staffNameLanguage)
        ? _staffNameLanguageValues
        : <String>[..._staffNameLanguageValues, s.staffNameLanguage];
    final mergeValues = <int>[..._activityMergeTimeValues];
    if (!mergeValues.contains(s.activityMergeTime)) {
      mergeValues.add(s.activityMergeTime);
    }
    mergeValues.sort();

    return AnymeXSectionBuilder(
      title: context.l10n.animeManga,
      children: [
        AnymeXTile(
            icon: Icons.title_rounded,
            title: context.l10n.titleLanguage,
            subtitle: _titleLanguageLabel(s.titleLanguage),
            onTap: () => _showOptionPicker<String>(
                title: context.l10n.titleLanguage,
                items: titleValues,
                value: s.titleLanguage,
                itemLabel: _titleLanguageLabel,
                onChanged: (v) => _update((s) => s.titleLanguage = v))),
        AnymeXTile(
            icon: Icons.record_voice_over_rounded,
            title: context.l10n.staffCharacterNameLanguage,
            subtitle: _staffNameLanguageLabel(s.staffNameLanguage),
            onTap: () => _showOptionPicker<String>(
                title: context.l10n.staffCharacterNameLanguage,
                items: staffValues,
                value: s.staffNameLanguage,
                itemLabel: _staffNameLanguageLabel,
                onChanged: (v) => _update((s) => s.staffNameLanguage = v))),
        AnymeXTile(
            icon: Icons.schedule_rounded,
            title: context.l10n.activityMergeTime,
            subtitle: _activityMergeLabel(s.activityMergeTime),
            onTap: () => _showOptionPicker<int>(
                title: context.l10n.activityMergeTime,
                items: mergeValues,
                value: s.activityMergeTime,
                itemLabel: _activityMergeLabel,
                onChanged: (v) => _update((s) => s.activityMergeTime = v))),
        AnymeXTile.toggle(
            icon: Icons.notifications_active_rounded,
            title: context.l10n.airingAnimeNotifications,
            subtitle: context.l10n.enableNotificationsForUpcomingAiringEpisodes,
            value: s.airingNotifications,
            onChanged: (v) => _update((s) => s.airingNotifications = v)),
        AnymeXTile.toggle(
            icon: Icons.warning_amber_rounded,
            title: context.l10n.n18Content,
            subtitle: context.l10n.enableNsfwAdultEntriesInAnilist,
            value: s.displayAdultContent,
            onChanged: (v) => _update((s) => s.displayAdultContent = v)),
      ],
    );
  }

  Future<void> _toggleAlarmManager(bool value) async {
    if (!value) {
      KvHelper.set(kUseAlarmKey, false);
      await AnilistBackgroundSync.syncSettings();
      AnilistNotificationService.instance.restartPolling();
      setState(() {});
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.useAlarmManager),
        content: Text(ctx.l10n.alarmManagerWarning),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.l10n.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.l10n.useAction)),
        ],
      ),
    );
    if (confirmed != true) return;

    var status = await Permission.scheduleExactAlarm.status;
    if (!status.isGranted) {
      status = await Permission.scheduleExactAlarm.request();
    }
    if (!status.isGranted) {
      if (mounted) snackBar(context.l10n.alarmManagerPermissionRequired);
      return;
    }
    KvHelper.set(kUseAlarmKey, true);
    await AnilistBackgroundSync.syncSettings();
    AnilistNotificationService.instance.restartPolling();
    if (mounted) setState(() {});
  }

  Widget _buildNotificationSection() {
    final enabled =
        KvHelper.get<bool>('anilist_notifications_enabled', defaultVal: true);
    final airing =
        KvHelper.get<bool>('anilist_notif_airing', defaultVal: true);
    final social =
        KvHelper.get<bool>('anilist_notif_social', defaultVal: true);
    final activity =
        KvHelper.get<bool>('anilist_notif_activity', defaultVal: true);
    final interval =
        KvHelper.get<int>('anilist_polling_interval_minutes', defaultVal: 30);

    final intervalLabels = {
      15: context.l10n.minutesCount(15),
      30: context.l10n.minutesCount(30),
      60: context.l10n.hoursCount(1),
      180: context.l10n.hoursCount(3),
    };

    final useAlarm = AnilistBackgroundSync.useAlarm;
    final alarmInterval = AnilistBackgroundSync.alarmInterval;
    final alarmLabels = {
      1: context.l10n.minutesCount(1),
      5: context.l10n.minutesCount(5),
      10: context.l10n.minutesCount(10),
      15: context.l10n.minutesCount(15),
      30: context.l10n.minutesCount(30),
    };

    return AnymeXSectionBuilder(
      title: context.l10n.notificationsSync,
      children: [
        AnymeXTile.toggle(
          icon: Icons.notifications_active_rounded,
          title: context.l10n.enableNotifications,
          subtitle: context.l10n.syncAnilistNotificationsWithDeviceNotifications,
          value: enabled,
          onChanged: (v) {
            KvHelper.set('anilist_notifications_enabled', v);
            AnilistNotificationService.instance.restartPolling();
            setState(() {});
          },
        ),
        if (enabled) ...[
          AnymeXTile.toggle(
            icon: Icons.play_circle_outline_rounded,
            title: context.l10n.airingAlerts,
            subtitle:
                context.l10n.notifyWhenAnimeOnYour,
            value: airing,
            onChanged: (v) {
              KvHelper.set('anilist_notif_airing', v);
              AnilistBackgroundSync.syncSettings();
              setState(() {});
            },
          ),
          AnymeXTile.toggle(
            icon: Icons.people_outline_rounded,
            title: context.l10n.socialAlerts,
            subtitle: context.l10n.notifyOnNewFollowers,
            value: social,
            onChanged: (v) {
              KvHelper.set('anilist_notif_social', v);
              AnilistBackgroundSync.syncSettings();
              setState(() {});
            },
          ),
          AnymeXTile.toggle(
            icon: Icons.favorite_border_rounded,
            title: context.l10n.activityAlerts,
            subtitle:
                context.l10n.notifyWhenSomeoneLikesOr,
            value: activity,
            onChanged: (v) {
              KvHelper.set('anilist_notif_activity', v);
              AnilistBackgroundSync.syncSettings();
              setState(() {});
            },
          ),
          AnymeXTile.toggle(
            icon: Icons.notifications_none_rounded,
            title: context.l10n.showSeparateNotifications,
            subtitle: context.l10n.separateNotificationsSubtitle,
            value: AnilistBackgroundSync.separateNotifications,
            onChanged: (v) {
              KvHelper.set(kSeparateNotificationsKey, v);
              AnilistBackgroundSync.syncSettings();
              setState(() {});
            },
          ),
          if (AnilistBackgroundSync.supported)
            AnymeXTile.toggle(
              icon: Icons.alarm_rounded,
              title: context.l10n.useAlarmManager,
              subtitle: context.l10n.alarmManagerSubtitle,
              value: useAlarm,
              onChanged: (v) => _toggleAlarmManager(v),
            ),
          if (useAlarm)
            AnymeXTile(
              icon: Icons.alarm_on_rounded,
              title: context.l10n.alarmInterval,
              subtitle: alarmLabels[alarmInterval] ??
                  context.l10n.minutesCount(alarmInterval),
              onTap: () => _showOptionPicker<int>(
                title: context.l10n.alarmInterval,
                items: alarmLabels.keys.toList(),
                value: alarmInterval,
                itemLabel: (v) =>
                    alarmLabels[v] ?? context.l10n.minutesCount(v),
                onChanged: (v) {
                  KvHelper.set(kAlarmIntervalKey, v);
                  AnilistBackgroundSync.syncSettings();
                  AnilistNotificationService.instance.restartPolling();
                  setState(() {});
                },
              ),
            )
          else
            AnymeXTile(
              icon: Icons.timer_outlined,
              title: context.l10n.syncInterval,
              subtitle: intervalLabels[interval] ?? '$interval Minutes',
              onTap: () => _showOptionPicker<int>(
                title: context.l10n.syncInterval,
                items: intervalLabels.keys.toList(),
                value: interval,
                itemLabel: (v) => intervalLabels[v] ?? '$v Minutes',
                onChanged: (v) {
                  KvHelper.set('anilist_polling_interval_minutes', v);
                  AnilistNotificationService.instance.restartPolling();
                  setState(() {});
                },
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildListSection() {
    final s = _settings!;
    final scoreValues = _scoreFormatValues.contains(s.scoreFormat)
        ? _scoreFormatValues
        : <String>[..._scoreFormatValues, s.scoreFormat];
    final rowValues = _rowOrderValues.contains(s.rowOrder)
        ? _rowOrderValues
        : <String>[..._rowOrderValues, s.rowOrder];
    final animeSections = _sectionOrderOptions(
        base: _animeBaseSectionOrder,
        splitCompletedSections: _animeCompletedSplitSections,
        splitCompleted: s.splitCompletedAnime);
    final mangaSections = _sectionOrderOptions(
        base: _mangaBaseSectionOrder,
        splitCompletedSections: _mangaCompletedSplitSections,
        splitCompleted: s.splitCompletedManga);

    return AnymeXSectionBuilder(
      title: context.l10n.listOptions,
      children: [
        AnymeXTile(
            icon: Icons.scoreboard_rounded,
            title: context.l10n.scoringSystem,
            subtitle: _scoreFormatLabel(s.scoreFormat),
            onTap: () => _showOptionPicker<String>(
                title: context.l10n.scoringSystem,
                items: scoreValues,
                value: s.scoreFormat,
                itemLabel: _scoreFormatLabel,
                onChanged: (v) => _update((s) => s.scoreFormat = v))),
        AnymeXTile(
            icon: Icons.sort_rounded,
            title: context.l10n.defaultListOrder,
            subtitle: _rowOrderLabel(s.rowOrder),
            onTap: () => _showOptionPicker<String>(
                title: context.l10n.defaultListOrder,
                items: rowValues,
                value: s.rowOrder,
                itemLabel: _rowOrderLabel,
                onChanged: (v) => _update((s) => s.rowOrder = v))),
        AnymeXTile.toggle(
            icon: Icons.view_stream_rounded,
            title: context.l10n.splitCompletedAnimeList,
            subtitle:
                context.l10n.separateCompletedAnimeListIntoSections,
            value: s.splitCompletedAnime,
            onChanged: (v) => _update((s) {
                  s.splitCompletedAnime = v;
                  s.animeSectionOrder = _normalizeSectionOrder(
                      s.animeSectionOrder,
                      _sectionOrderOptions(
                          base: _animeBaseSectionOrder,
                          splitCompletedSections:
                              _animeCompletedSplitSections,
                          splitCompleted: v));
                })),
        AnymeXTile.toggle(
            icon: Icons.view_stream_rounded,
            title: context.l10n.splitCompletedMangaList,
            subtitle:
                context.l10n.separateCompletedMangaListIntoSections,
            value: s.splitCompletedManga,
            onChanged: (v) => _update((s) {
                  s.splitCompletedManga = v;
                  s.mangaSectionOrder = _normalizeSectionOrder(
                      s.mangaSectionOrder,
                      _sectionOrderOptions(
                          base: _mangaBaseSectionOrder,
                          splitCompletedSections:
                              _mangaCompletedSplitSections,
                          splitCompleted: v));
                })),
        AnymeXTile(
            icon: Icons.list_alt_rounded,
            title: context.l10n.animeCustomLists,
            subtitle: s.animeCustomLists.isEmpty
                ? context.l10n.noListsAdded
                : s.animeCustomLists.join(', '),
            onTap: () => _editCustomLists(
                title: context.l10n.animeCustomLists,
                current: s.animeCustomLists,
                onApply: (v) {
                  _update((s) => s.animeCustomLists = v);
                  _saveSettings();
                })),
        AnymeXTile(
            icon: Icons.menu_book_rounded,
            title: context.l10n.mangaCustomLists,
            subtitle: s.mangaCustomLists.isEmpty
                ? context.l10n.noListsAdded
                : s.mangaCustomLists.join(', '),
            onTap: () => _editCustomLists(
                title: context.l10n.mangaCustomLists,
                current: s.mangaCustomLists,
                onApply: (v) {
                  _update((s) => s.mangaCustomLists = v);
                  _saveSettings();
                })),
        AnymeXTile(
            icon: Icons.reorder_rounded,
            title: context.l10n.animeSectionOrder,
            subtitle:
                context.l10n.dragToReorderItems(_normalizeSectionOrder(s.animeSectionOrder, animeSections).length.toString()),
            onTap: () => _editSectionOrder(
                title: context.l10n.anime,
                current: s.animeSectionOrder,
                allowedValues: animeSections,
                onApply: (v) => _update((s) => s.animeSectionOrder = v))),
        AnymeXTile(
            icon: Icons.reorder_rounded,
            title: context.l10n.mangaSectionOrder,
            subtitle:
                context.l10n.dragToReorderItems((_normalizeSectionOrder(s.mangaSectionOrder, mangaSections).length).toString()),
            onTap: () => _editSectionOrder(
                title: context.l10n.manga,
                current: s.mangaSectionOrder,
                allowedValues: mangaSections,
                onApply: (v) => _update((s) => s.mangaSectionOrder = v))),
      ],
    );
  }

  Widget _buildOtherSection() {
    final s = _settings!;
    final tzValues = _buildTimezoneOffsets().toList(growable: true);
    final tzValue = _normalizeTimezoneValue(s.timezone);
    if (!tzValues.contains(tzValue)) tzValues.add(tzValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXSectionBuilder(
          title: context.l10n.privacySafety,
          children: [
            AnymeXTile.toggle(
              icon: Icons.lock_rounded,
              title: context.l10n.restrictMessagesToFollowing,
              subtitle: context.l10n.allowOnlyUsersIFollowTo,
              value: s.restrictMessagesToFollowing,
              onChanged: (v) => _update((s) => s.restrictMessagesToFollowing = v),
            ),
          ],
        ),
        AnymeXSectionBuilder(
          title: context.l10n.regionTimezone,
          children: [
            AnymeXTile(
              icon: Icons.public_rounded,
              title: context.l10n.selectTimezone,
              subtitle: _timezoneLabel(tzValue),
              onTap: () => _showOptionPicker<String>(
                title: context.l10n.selectTimezone,
                items: tzValues,
                value: tzValue,
                itemLabel: _timezoneLabel,
                onChanged: (v) => _update((s) => s.timezone = v),
              ),
            ),
          ],
        ),
        AnymeXSectionBuilder(
          title: context.l10n.profileBio,
          children: [
            _buildAboutEditor(),
          ],
        ),
      ],
    );
  }

  Widget _buildAboutEditor() {
    final toolbar = <(IconData, VoidCallback)>[
      (Icons.format_bold_rounded, () => _wrapAboutSelection(prefix: '**', suffix: '**')),
      (Icons.format_italic_rounded, () => _wrapAboutSelection(prefix: '*', suffix: '*')),
      (Icons.strikethrough_s_rounded, () => _wrapAboutSelection(prefix: '~~', suffix: '~~')),
      (Icons.visibility_off_rounded, () => _wrapAboutSelection(prefix: '~!', suffix: '!~', placeholder: 'spoiler')),
      (Icons.link_rounded, () => _insertAboutText('[title](https://example.com)')),
      (Icons.image_rounded, () => _insertAboutText('![alt](https://image.url)')),
      (Icons.add_photo_alternate_rounded, () => _attachAboutImage()),
      (Icons.ondemand_video_rounded, () => _insertAboutText('[Video](https://youtube.com/watch?v=)')),
      (Icons.format_list_numbered_rounded, () => _insertAboutText('1. Item\n2. Item\n')),
      (Icons.format_list_bulleted_rounded, () => _insertAboutText('- Item\n- Item\n')),
      (Icons.title_rounded, () => _insertAboutText('## Heading\n')),
      (Icons.format_quote_rounded, () => _insertAboutText('> Quote\n')),
      (Icons.code_rounded, () => _wrapAboutSelection(prefix: '`', suffix: '`', placeholder: 'code')),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnymeXIcon(Icons.notes_rounded, size: 30, color: context.colors.primary),
        const SizedBox(width: 20),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: AnymeXText(context.l10n.about, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.colors.onSurface))),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: AnymeXText(context.l10n.edit)),
                ButtonSegment(value: true, label: AnymeXText(context.l10n.preview)),
              ],
              selected: {_aboutPreview}, showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _aboutPreview = v.first),
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ),
            if (!_aboutPreview)
              IconButton(
                tooltip: _aboutEditorExpanded ? context.l10n.collapseEditor : context.l10n.expandEditor,
                onPressed: () => setState(() => _aboutEditorExpanded = !_aboutEditorExpanded),
                icon: Icon(_aboutEditorExpanded ? Icons.unfold_less_rounded : Icons.unfold_more_rounded, size: 20),
                visualDensity: VisualDensity.compact,
                color: context.colors.onSurface.opaque(0.82),
              ),
          ]),
          const SizedBox(height: 10),
          if (!_aboutPreview) ...[
            Container(
              decoration: BoxDecoration(
                color: context.colors.surfaceContainer.opaque(0.72),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.colors.outline.opaque(0.25)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(children: [
                  for (final (icon, onTap) in toolbar)
                    IconButton(onPressed: onTap, icon: Icon(icon, size: 19),
                      visualDensity: VisualDensity.compact, color: context.colors.onSurface.opaque(0.82)),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _aboutController,
              minLines: _aboutEditorExpanded ? 12 : 7,
              maxLines: _aboutEditorExpanded ? 24 : 12,
              style: TextStyle(fontSize: 15, color: context.colors.onSurface, height: 1.35),
              decoration: InputDecoration(
                hintText: context.l10n.writeYourAnilistBio,
                filled: true, fillColor: context.colors.surfaceContainer.opaque(0.72),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: context.colors.outline.opaque(0.25))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: context.colors.primary.opaque(0.75), width: 1.25)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ] else
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 120),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainer.opaque(0.72),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.colors.outline.opaque(0.25)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Spacer(),
                  IconButton(
                    tooltip: _aboutPreviewExpanded ? context.l10n.collapsePreview : context.l10n.expandPreview,
                    onPressed: () => setState(() => _aboutPreviewExpanded = !_aboutPreviewExpanded),
                    icon: Icon(_aboutPreviewExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, size: 22),
                    visualDensity: VisualDensity.compact,
                    color: context.colors.onSurface.opaque(0.82),
                  ),
                ]),
                if (_aboutPreviewExpanded)
                  _aboutController.text.trim().isEmpty
                      ? AnymeXText(context.l10n.nothingToPreviewYet,
                          style: TextStyle(color: context.colors.onSurface.opaque(0.6), fontSize: 14))
                      : AnilistAboutMe(about: _previewAbout(_aboutController.text)),
              ]),
            ),
        ])),
      ]),
    );
  }

  Widget _buildError() => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      AnymeXText(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.colors.error)),
      const SizedBox(height: 12),
      ElevatedButton.icon(onPressed: _loadSettings,
        icon: const Icon(Icons.refresh_rounded), label: AnymeXText(context.l10n.retry)),
    ]),
  ));

  Widget _buildInlineError() => Card(
    color: context.colors.errorContainer.opaque(0.75),
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      leading: Icon(Icons.error_outline_rounded, color: context.colors.error),
      title: AnymeXText(_error!, style: TextStyle(color: context.colors.onErrorContainer)),
      trailing: IconButton(
        onPressed: () => setState(() => _error = null),
        icon: const Icon(Icons.close_rounded)),
    ),
  );
}
