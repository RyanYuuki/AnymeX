import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class EpisodePickerSheet extends StatefulWidget {
  final bool isAnime;
  final int initial;
  final int? max;
  final Function(int number) onSelected;

  const EpisodePickerSheet({
    super.key,
    required this.isAnime,
    required this.initial,
    required this.max,
    required this.onSelected,
  });

  static Future<int?> show(
    BuildContext context, {
    required bool isAnime,
    required int initial,
    required int? max,
  }) {
    return AnymeXSheet.custom<int>(
      EpisodePickerSheet(
        isAnime: isAnime,
        initial: initial,
        max: max,
        onSelected: (number) => Navigator.of(context).pop(number),
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  State<EpisodePickerSheet> createState() => _EpisodePickerSheetState();
}

class _EpisodePickerSheetState extends State<EpisodePickerSheet> {
  late final TextEditingController _controller;
  late int _selected;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
    _controller = TextEditingController(text: '${widget.initial}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value < 1 || (widget.max != null && value > widget.max!)) {
      setState(() => _error = context.l10n.invalidNumber);
      return;
    }
    widget.onSelected(value);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colors;
    final max = widget.max;
    final limit = max ?? ((widget.initial + 20) > 24 ? widget.initial + 20 : 24);
    final numbers = List<int>.generate(limit, (index) => index + 1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
          AnymeXText(
            widget.isAnime
                ? context.l10n.selectEpisode
                : context.l10n.selectChapter,
            size: 16,
            variant: TextVariant.bold,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _confirm(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              labelText: widget.isAnime
                  ? context.l10n.enterEpisodeNumber
                  : context.l10n.enterChapterNumber,
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1,
              ),
              itemCount: numbers.length,
              itemBuilder: (context, index) {
                final number = numbers[index];
                final selected = number == _selected;
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selected = number;
                      _controller.text = '$number';
                      _error = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnymeXContainer(
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest,
                    radius: 10,
                    alignment: Alignment.center,
                    child: AnymeXText(
                      '$number',
                      size: 13,
                      variant: selected ? TextVariant.bold : TextVariant.regular,
                      color: selected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurface,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: AnymeXButton(
            height: 54,
            borderRadius: BorderRadius.circular(18),
            backgroundColor: colorScheme.primary,
            onTap: _confirm,
            child: AnymeXText(
              context.l10n.confirm,
              size: 16,
              variant: TextVariant.bold,
              color: colorScheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: AnymeXButton(
            variant: ButtonVariant.outline,
            height: 48,
            borderColor: colorScheme.primary,
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.of(context).pop(null),
            child: AnymeXText(
              context.l10n.cancel,
              size: 14,
              variant: TextVariant.semiBold,
              color: colorScheme.primary,
            ),
          ),
        ),
      ],
    );
  }
}
