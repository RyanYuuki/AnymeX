import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/translation_language_picker.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';

class TranslatableSynopsis extends StatefulWidget {
  final String text;
  final int maxLines;
  final double? size;
  final TextStyle? style;
  final bool? autoTranslate;
  final Widget Function(BuildContext context, String displayText)? contentBuilder;

  const TranslatableSynopsis({
    super.key,
    required this.text,
    this.maxLines = 100,
    this.size,
    this.style,
    this.autoTranslate,
    this.contentBuilder,
  });

  @override
  State<TranslatableSynopsis> createState() => _TranslatableSynopsisState();
}

class _TranslatableSynopsisState extends State<TranslatableSynopsis> {
  String? _translated;
  String? _translatedLang;
  bool _loading = false;
  bool _showTranslated = false;

  bool get _shouldAutoTranslate =>
      (widget.autoTranslate ?? TranslationService.autoTranslateMedia) &&
      TranslationService.targetLanguage.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_shouldAutoTranslate) {
      _translate(TranslationService.targetLanguage);
    }
  }

  @override
  void didUpdateWidget(covariant TranslatableSynopsis oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _translated = null;
      _translatedLang = null;
      _showTranslated = false;
      if (_shouldAutoTranslate) {
        _translate(TranslationService.targetLanguage);
      }
    }
  }

  Future<void> _translate(String lang) async {
    if (_loading || lang.isEmpty || widget.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      final result =
          await TranslationService.instance.translate(widget.text, to: lang);
      if (!mounted) return;
      setState(() {
        _translated = result;
        _translatedLang = lang;
        _showTranslated = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = context.l10n.translationFailed(e.toString());
      setState(() => _loading = false);
      snackBar(msg);
    }
  }

  Future<void> _onTap() async {
    if (_loading) return;
    if (_showTranslated) {
      setState(() => _showTranslated = false);
      return;
    }
    var lang = TranslationService.targetLanguage;
    if (lang.isEmpty) {
      final picked =
          await showTranslationLanguagePicker(context, allowOff: false);
      if (picked == null || picked.isEmpty) return;
      lang = picked;
    }
    if (_translated != null && _translatedLang == lang) {
      setState(() => _showTranslated = true);
      return;
    }
    await _translate(lang);
  }

  Future<void> _onLongPress() async {
    if (_loading) return;
    final picked =
        await showTranslationLanguagePicker(context, allowOff: false);
    if (picked == null || picked.isEmpty) return;
    await _translate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final displayText =
        (_showTranslated && _translated != null) ? _translated! : widget.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.contentBuilder != null)
          widget.contentBuilder!(context, displayText)
        else
          AnymeXText(
            displayText,
            size: widget.size ?? 14,
            color: widget.style?.color ?? context.colors.onSurface.opaque(0.9),
            maxLines: widget.maxLines,
            isMarquee: false,
            style: widget.style,
          ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _onTap,
          onLongPress: _onLongPress,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_loading)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.colors.primary,
                  ),
                )
              else
                Icon(
                  Icons.translate_rounded,
                  size: 15,
                  color: _showTranslated
                      ? context.colors.primary
                      : context.colors.onSurfaceVariant,
                ),
              const SizedBox(width: 5),
              AnymeXText(
                _loading
                    ? context.l10n.translating
                    : (_showTranslated
                        ? context.l10n.showOriginal
                        : (TranslationService.targetLanguage.isEmpty
                            ? context.l10n.translate
                            : context.l10n.translateToLang(
                                TranslationService.languageName(
                                    TranslationService.targetLanguage)))),
                size: 12,
                variant: TextVariant.semiBold,
                color: _showTranslated
                    ? context.colors.primary
                    : context.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
