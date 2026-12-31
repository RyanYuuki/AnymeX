import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

/// Opens a searchable bottom sheet to pick a Google Translate target language.
/// Returns the selected language code (or `''` for Off), or `null` if dismissed.
Future<String?> showTranslationLanguagePicker(BuildContext context,
    {bool allowOff = true}) {
  final current = TranslationService.targetLanguage;
  final entries = kGoogleTranslateLanguages.entries.toList();

  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      String query = '';
      return StatefulBuilder(
        builder: (ctx, setState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? entries
              : entries
                  .where((e) =>
                      e.value.toLowerCase().contains(q) ||
                      e.key.toLowerCase().contains(q))
                  .toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            minChildSize: 0.45,
            builder: (ctx, scrollController) => Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ctx.colors.onSurfaceVariant.opaque(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Icon(Icons.translate_rounded, color: ctx.colors.primary),
                      const SizedBox(width: 10),
                      AnymeXText(
                        ctx.l10n.translateTo,
                        variant: TextVariant.bold,
                        size: 18,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    autofocus: false,
                    onChanged: (v) => setState(() => query = v),
                    decoration: InputDecoration(
                      hintText: ctx.l10n.searchLanguage,
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor:
                          ctx.colors.surfaceContainerHighest.opaque(0.45),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: filtered.length + (allowOff && q.isEmpty ? 1 : 0),
                    itemBuilder: (ctx, index) {
                      if (allowOff && q.isEmpty && index == 0) {
                        final selected = current.isEmpty;
                        return ListTile(
                          leading: Icon(
                            Icons.block_rounded,
                            color: selected
                                ? ctx.colors.primary
                                : ctx.colors.onSurfaceVariant,
                          ),
                          title: Text(ctx.l10n.labelOff),
                          trailing: selected
                              ? Icon(Icons.check_rounded,
                                  color: ctx.colors.primary)
                              : null,
                          onTap: () {
                            TranslationService.setTargetLanguage('');
                            Navigator.of(ctx).pop('');
                          },
                        );
                      }
                      final entry =
                          filtered[index - (allowOff && q.isEmpty ? 1 : 0)];
                      final selected = current == entry.key;
                      return ListTile(
                        title: Text(entry.value),
                        subtitle: Text(entry.key),
                        trailing: selected
                            ? Icon(Icons.check_rounded,
                                color: ctx.colors.primary)
                            : null,
                        onTap: () {
                          TranslationService.setTargetLanguage(entry.key);
                          Navigator.of(ctx).pop(entry.key);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
