import 'dart:math' as math;

import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Connects a page-level floating quick-nav dock to the episode list's
/// "Go to Episode" dialog without coupling them through GetX globals.
class EpisodeJumpController {
  VoidCallback? _openGoToDialog;
  final ValueNotifier<bool> canJump = ValueNotifier<bool>(false);

  void attach({
    required VoidCallback openGoToDialog,
    required bool available,
  }) {
    _openGoToDialog = openGoToDialog;
    if (canJump.value != available) {
      canJump.value = available;
    }
  }

  void updateAvailability(bool available) {
    if (canJump.value != available) {
      canJump.value = available;
    }
  }

  void detach(VoidCallback openGoToDialog) {
    if (_openGoToDialog == openGoToDialog) {
      _openGoToDialog = null;
      if (canJump.value) {
        canJump.value = false;
      }
    }
  }

  void openGoToDialog() => _openGoToDialog?.call();

  void dispose() {
    _openGoToDialog = null;
    canJump.dispose();
  }
}

/// Parses a user-entered episode number string such as "1112", " 042 ", or "12.5".
/// Returns null for blank, non-numeric, or non-positive values.
double? parseEpisodeQueryNumber(String raw) {
  var cleaned = raw.trim();
  if (cleaned.isEmpty) return null;
  cleaned = cleaned.replaceFirst(RegExp(r'^(?:ep|episode)\.?\s*', caseSensitive: false), '');
  if (cleaned.isEmpty) return null;
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value.isInfinite || value < 0) {
    return null;
  }
  return value;
}

/// Finds the index of the episode matching [targetNumber] numerically.
/// Supports integer queries matching "01", "1", or "1.0", and decimal queries
/// matching filler/recap entries like "12.5".
int findEpisodeIndexByNumber(List<Episode> episodes, double targetNumber) {
  const epsilon = 1e-6;
  for (int i = 0; i < episodes.length; i++) {
    final parsed = double.tryParse(episodes[i].number.trim());
    if (parsed != null && (parsed - targetNumber).abs() < epsilon) {
      return i;
    }
  }
  return -1;
}

/// Returns a concise real range label such as "1–1180" from [episodes], or null
/// if no numeric episode numbers exist.
String? describeEpisodeNumberBounds(List<Episode> episodes) {
  double? minVal;
  double? maxVal;
  String? minLabel;
  String? maxLabel;

  for (final ep in episodes) {
    final parsed = double.tryParse(ep.number.trim());
    if (parsed == null || parsed.isNaN || parsed.isInfinite) continue;
    if (minVal == null || parsed < minVal) {
      minVal = parsed;
      minLabel = formatEpisodeNumberLabel(ep.number);
    }
    if (maxVal == null || parsed > maxVal) {
      maxVal = parsed;
      maxLabel = formatEpisodeNumberLabel(ep.number);
    }
  }

  if (minLabel == null || maxLabel == null) return null;
  if (minLabel == maxLabel) return minLabel;
  return '$minLabel-$maxLabel';
}

/// Shows a modal dialog where the user can manually type an episode number to jump to.
/// Returns the matched [Episode], or null if dismissed.
Future<Episode?> showGoToEpisodeDialog(
  BuildContext context, {
  required List<Episode> episodes,
  List<Episode> fallbackEpisodes = const [],
}) {
  return showDialog<Episode>(
    context: context,
    builder: (dialogContext) => _GoToEpisodeDialog(
      episodes: episodes,
      fallbackEpisodes: fallbackEpisodes,
    ),
  );
}

class _GoToEpisodeDialog extends StatefulWidget {
  const _GoToEpisodeDialog({
    required this.episodes,
    required this.fallbackEpisodes,
  });

  final List<Episode> episodes;
  final List<Episode> fallbackEpisodes;

  @override
  State<_GoToEpisodeDialog> createState() => _GoToEpisodeDialogState();
}

class _GoToEpisodeDialogState extends State<_GoToEpisodeDialog> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _errorText;

  List<Episode> get _allSearchable =>
      widget.fallbackEpisodes.isNotEmpty ? widget.fallbackEpisodes : widget.episodes;

  String? get _boundsLabel => describeEpisodeNumberBounds(widget.episodes) ??
      describeEpisodeNumberBounds(_allSearchable);

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _textController.text.trim();
    final parsed = parseEpisodeQueryNumber(raw);
    if (parsed == null) {
      setState(() {
        _errorText = 'Enter a valid episode number.';
      });
      _focusNode.requestFocus();
      return;
    }

    int idx = findEpisodeIndexByNumber(widget.episodes, parsed);
    if (idx >= 0) {
      Navigator.of(context).pop(widget.episodes[idx]);
      return;
    }

    if (widget.fallbackEpisodes.isNotEmpty) {
      idx = findEpisodeIndexByNumber(widget.fallbackEpisodes, parsed);
      if (idx >= 0) {
        Navigator.of(context).pop(widget.fallbackEpisodes[idx]);
        return;
      }
    }

    final displayNum = formatEpisodeNumberLabel(raw);
    final bounds = _boundsLabel;
    setState(() {
      _errorText = bounds != null
          ? 'Episode $displayNum not found (available: $bounds).'
          : 'Episode $displayNum not found.';
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bounds = _boundsLabel;
    final fieldRadius = BorderRadius.circular(14);

    return AnymeXDialog(
      title: 'Go to Episode',
      confirmText: 'Go',
      autoDismiss: false,
      onConfirm: _submit,
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bounds != null) ...[
            AnymeXText(
              'Available episodes: $bounds',
              size: 12.5,
              color: colors.onSurfaceVariant,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _textController,
            focusNode: _focusNode,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.go,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              labelText: 'Episode number',
              hintText: bounds != null ? 'e.g. ${_extractMaxHint(bounds)}' : 'e.g. 1',
              errorText: _errorText,
              filled: true,
              fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.45),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: fieldRadius,
                borderSide: BorderSide(
                  color: colors.outline.withValues(alpha: 0.25),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: fieldRadius,
                borderSide: BorderSide(
                  color: colors.outline.withValues(alpha: 0.25),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: fieldRadius,
                borderSide: BorderSide(
                  color: colors.primary,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: fieldRadius,
                borderSide: BorderSide(
                  color: colors.error,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: fieldRadius,
                borderSide: BorderSide(
                  color: colors.error,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _extractMaxHint(String bounds) {
    final parts = bounds.split('-');
    return parts.last.trim();
  }
}

/// Floating vertical dock with Go to Top, Go to Episode, and Go to Bottom buttons.
class EpisodeQuickNavDock extends StatelessWidget {
  const EpisodeQuickNavDock({
    super.key,
    required this.canGoTop,
    required this.canGoBottom,
    required this.canJumpToEpisode,
    required this.onGoTop,
    required this.onGoToEpisode,
    required this.onGoBottom,
  });

  final bool canGoTop;
  final bool canGoBottom;
  final bool canJumpToEpisode;
  final VoidCallback onGoTop;
  final VoidCallback onGoToEpisode;
  final VoidCallback onGoBottom;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dockColor = colors.surfaceContainerHigh.withValues(
      alpha: isDark ? 0.92 : 0.96,
    );
    final dividerColor = colors.outline.withValues(alpha: isDark ? 0.22 : 0.16);
    final borderColor = colors.outline.withValues(alpha: isDark ? 0.26 : 0.18);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: dockColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderColor, width: 1),
        ),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DockButton(
              tooltip: 'Go to top',
              enabled: canGoTop,
              onPressed: onGoTop,
              child: const Icon(Icons.vertical_align_top_rounded, size: 19),
            ),
            Container(height: 1, width: 26, color: dividerColor),
            _DockButton(
              tooltip: 'Go to episode',
              enabled: canJumpToEpisode,
              accent: true,
              onPressed: onGoToEpisode,
              child: const Text(
                'EP',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  height: 1.0,
                ),
              ),
            ),
            Container(height: 1, width: 26, color: dividerColor),
            _DockButton(
              tooltip: 'Go to bottom',
              enabled: canGoBottom,
              onPressed: onGoBottom,
              child: const Icon(Icons.vertical_align_bottom_rounded, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
    required this.child,
    this.accent = false,
  });

  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;
  final Widget child;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final activeColor = accent ? colors.primary : colors.onSurface;
    final fgColor = enabled
        ? activeColor
        : colors.onSurface.withValues(alpha: 0.34);

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          hoverColor: activeColor.withValues(alpha: 0.10),
          focusColor: activeColor.withValues(alpha: 0.16),
          splashColor: activeColor.withValues(alpha: 0.18),
          child: MouseRegion(
            cursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: IconTheme(
                  data: IconThemeData(color: fgColor),
                  child: DefaultTextStyle(
                    style: TextStyle(color: fgColor),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Computes the vertical bottom offset for [EpisodeQuickNavDock] so it clears
/// the mobile bottom navigation bar, minimized mini player, and download pill.
double computeEpisodeQuickNavBottomOffset({
  required bool isDesktop,
  required double bottomPadding,
  required bool hasMiniPlayer,
  required bool miniPlayerLarge,
  required bool hasDownloadIndicator,
}) {
  if (!isDesktop) {
    return 156.0 + bottomPadding;
  }
  double offset = 20.0 + bottomPadding;
  if (hasMiniPlayer) {
    final miniHeight = miniPlayerLarge ? 279.0 : 196.0;
    offset = math.max(offset, miniHeight + 28.0);
  }
  if (hasDownloadIndicator) {
    offset += 54.0;
  }
  return offset;
}
