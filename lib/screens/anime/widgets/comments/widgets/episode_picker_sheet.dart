import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class EpisodePickerSheet extends StatefulWidget {
  final bool isAnime;
  final int initial;
  final int? max;
  final int? latest;
  final Function(int number) onSelected;

  const EpisodePickerSheet({
    super.key,
    required this.isAnime,
    required this.initial,
    required this.max,
    this.latest,
    required this.onSelected,
  });

  static Future<int?> show(
    BuildContext context, {
    required bool isAnime,
    required int initial,
    required int? max,
    int? latest,
  }) {
    return AnymeXSheet.custom<int>(
      EpisodePickerSheet(
        isAnime: isAnime,
        initial: initial,
        max: max,
        latest: latest,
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

  void _step(int delta) {
    final next = _selected + delta;
    if (next < 1) return;
    if (widget.max != null && next > widget.max!) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selected = next;
      _controller.text = '$next';
      _error = null;
    });
  }

  void _confirm() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null ||
        value < 1 ||
        (widget.max != null && value > widget.max!)) {
      setState(() => _error = context.l10n.invalidNumber);
      return;
    }
    widget.onSelected(value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final max = widget.max;
    final limit = max ?? ((widget.initial + 20) > 24 ? widget.initial + 20 : 24);
    final numbers = List<int>.generate(limit, (index) => index + 1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            M3EShapeContainer(
              kind: getAppAccentShapeKind(),
              width: 44,
              height: 44,
              color: colors.primaryContainer,
              child: Center(
                child: Icon(
                  widget.isAnime
                      ? Icons.play_arrow_rounded
                      : Icons.menu_book_rounded,
                  color: colors.onPrimaryContainer,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(
                    widget.isAnime
                        ? context.l10n.selectEpisode
                        : context.l10n.selectChapter,
                    size: 19,
                    variant: TextVariant.bold,
                    color: colors.onSurface,
                  ),
                  const SizedBox(height: 1),
                  AnymeXText(
                    max != null ? '1 – $max' : '1 – $limit+',
                    size: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            if (widget.latest != null &&
                widget.latest! > 0 &&
                _selected != widget.latest) ...[
              Material(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    final target = widget.latest!;
                    setState(() {
                      _selected = target;
                      _controller.text = '$target';
                      _error = null;
                    });
                    widget.onSelected(target);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.restore_rounded,
                          size: 14,
                          color: colors.onPrimaryContainer,
                        ),
                        const SizedBox(width: 4),
                        AnymeXText(
                          '${context.l10n.currentLabel} (${widget.latest})',
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: colors.onPrimaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Material(
              color: colors.surfaceContainerHighest,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).pop(null),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _confirm(),
                onChanged: (val) {
                  final parsed = int.tryParse(val.trim());
                  setState(() {
                    if (parsed != null && parsed >= 1) {
                      _selected = parsed;
                    }
                    _error = null;
                  });
                },
                decoration: InputDecoration(
                  hintText: widget.isAnime
                      ? context.l10n.enterEpisodeNumber
                      : context.l10n.enterChapterNumber,
                  errorText: _error,
                  filled: true,
                  fillColor: colors.surfaceContainerHigh,
                  prefixIcon: Icon(
                    Icons.tag_rounded,
                    size: 19,
                    color: colors.onSurfaceVariant,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: colors.surfaceContainerHigh,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
                right: Radius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _step(-1),
                child: SizedBox(
                  width: 46,
                  height: 50,
                  child: Icon(
                    Icons.remove_rounded,
                    size: 20,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 3),
            Material(
              color: colors.surfaceContainerHigh,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(8),
                right: Radius.circular(18),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _step(1),
                child: SizedBox(
                  width: 46,
                  height: 50,
                  child: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 224,
          child: GridView.builder(
            physics: const BouncingScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.05,
            ),
            itemCount: numbers.length,
            itemBuilder: (context, index) {
              final number = numbers[index];
              final selected = number == _selected;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selected = number;
                      _controller.text = '$number';
                      _error = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(selected ? 999 : 14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.primary
                          : colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(selected ? 999 : 14),
                    ),
                    child: AnymeXText(
                      '$number',
                      size: 13.5,
                      variant:
                          selected ? TextVariant.bold : TextVariant.semiBold,
                      color: selected ? colors.onPrimary : colors.onSurface,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(null),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: AnymeXText(
                  context.l10n.cancel,
                  size: 14.5,
                  variant: TextVariant.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  minimumSize: const Size.fromHeight(50),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: AnymeXText(
                  context.l10n.confirm,
                  size: 14.5,
                  variant: TextVariant.bold,
                  color: colors.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
