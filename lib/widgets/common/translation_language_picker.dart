import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

/// Opens a searchable bottom sheet to pick a Google Translate target language.
/// Returns the selected language code (or `''` for Off), or `null` if dismissed.
Future<String?> showTranslationLanguagePicker(BuildContext context,
    {bool allowOff = true}) {
  final current = TranslationService.targetLanguage;
  final entries = kGoogleTranslateLanguages.entries.toList();
  String query = '';

  Widget row(BuildContext ctx, String code, String title, bool selected) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: selected
              ? ctx.colors.primaryContainer.opaque(0.35, iReallyMeanIt: true)
              : ctx.colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(50),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: AnymeXText(title, variant: TextVariant.semiBold),
            trailing: selected
                ? Icon(Icons.check_circle_rounded, color: ctx.colors.primary)
                : null,
            onTap: () {
              TranslationService.setTargetLanguage(code);
              Navigator.of(ctx).pop(code);
            },
          ),
        ),
      );

  return AnymeXSheet.custom<String>(
    StatefulBuilder(
      builder: (ctx, setState) {
        final q = query.trim().toLowerCase();
        final filtered = q.isEmpty
            ? entries
            : entries
                .where((e) =>
                    e.value.toLowerCase().contains(q) ||
                    e.key.toLowerCase().contains(q))
                .toList();
        final showOff = allowOff && q.isEmpty;
        final media = MediaQuery.of(ctx);

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (media.size.height - media.viewInsets.bottom) * 0.75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ctx.colors.surfaceContainer
                          .opaque(0.45, iReallyMeanIt: true),
                    ),
                    child: Icon(Icons.translate_rounded,
                        size: 20, color: ctx.colors.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: AnymeXText(
                      ctx.l10n.translateTo,
                      variant: TextVariant.bold,
                      size: 18,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: ctx.colors.surfaceContainerHighest
                          .opaque(0.6, iReallyMeanIt: true),
                      shape: const CircleBorder(),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AnymeXSearchBar(
                hintText: ctx.l10n.searchLanguage,
                padding: EdgeInsets.zero,
                onChanged: (v) => setState(() => query = v),
                onClear: () => setState(() => query = ''),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length + (showOff ? 1 : 0),
                  itemBuilder: (ctx, index) {
                    if (showOff && index == 0) {
                      return row(ctx, '', ctx.l10n.labelOff, current.isEmpty);
                    }
                    final entry = filtered[index - (showOff ? 1 : 0)];
                    return row(
                        ctx, entry.key, entry.value, current == entry.key);
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
    context,
    showDragHandle: true,
  );
}
