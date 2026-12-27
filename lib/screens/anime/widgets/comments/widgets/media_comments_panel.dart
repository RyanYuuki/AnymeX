import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/comments/comments_section.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comments_controller.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/comment_input_bar.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/episode_picker_sheet.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class MediaCommentsPanel extends StatefulWidget {
  final Media media;
  final String controllerTag;
  final bool isAnime;
  final double currentNumber;
  final int? maxNumber;
  final VoidCallback onClose;
  final bool asSheet;

  const MediaCommentsPanel({
    super.key,
    required this.media,
    required this.controllerTag,
    required this.isAnime,
    required this.currentNumber,
    this.maxNumber,
    required this.onClose,
    this.asSheet = false,
  });

  static bool supportsComments(Media media) {
    if (media.uniqueId.isEmpty || media.id.isEmpty || media.id == '0') {
      return false;
    }
    return media.serviceType != ServicesType.offline &&
        media.serviceType != ServicesType.extensions;
  }

  @override
  State<MediaCommentsPanel> createState() => _MediaCommentsPanelState();
}

class _MediaCommentsPanelState extends State<MediaCommentsPanel> {
  late CommentSectionController _controller;
  bool _followCurrent = true;

  double get _effectiveCurrent =>
      widget.currentNumber > 0 ? widget.currentNumber : 1;

  String _formatNumber(double value) {
    if (value % 1 == 0) return value.toInt().toString();
    var str = value.toStringAsFixed(4);
    while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
      str = str.substring(0, str.length - 1);
    }
    return str;
  }

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<CommentSectionController>(tag: widget.controllerTag)) {
      _controller =
          Get.find<CommentSectionController>(tag: widget.controllerTag);
    } else {
      _controller = Get.put(
        CommentSectionController(
          media: widget.media,
          initialProgress: _effectiveCurrent.round(),
          initialTagFilter: _effectiveCurrent,
        ),
        tag: widget.controllerTag,
      );
    }
  }

  @override
  void didUpdateWidget(MediaCommentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentNumber != widget.currentNumber) {
      _controller.updateProgress(_effectiveCurrent.round());
      if (_followCurrent) {
        _controller.setTagFilter(_effectiveCurrent);
      }
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _pickNumber() async {
    final active = _controller.activeTagFilter.value ?? _effectiveCurrent;
    final picked = await EpisodePickerSheet.show(
      context,
      isAnime: widget.isAnime,
      initial: active.round() < 1 ? 1 : active.round(),
      max: widget.maxNumber != null && widget.maxNumber! > 0
          ? widget.maxNumber
          : null,
      latest: _effectiveCurrent.round(),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _followCurrent = picked.toDouble() == _effectiveCurrent;
    });
    _controller.setTagFilter(picked.toDouble());
  }

  void _selectCurrent() {
    setState(() {
      _followCurrent = true;
    });
    _controller.setTagFilter(_effectiveCurrent);
  }

  void _selectAll() {
    setState(() {
      _followCurrent = false;
    });
    _controller.setTagFilter(null);
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnymeXContainer(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        borderRadius: BorderRadius.circular(20),
        color: selected
            ? colors.primary.opaque(0.18, iReallyMeanIt: true)
            : colors.surfaceContainerHighest.opaque(0.45, iReallyMeanIt: true),
        border: Border.all(
          color: selected
              ? colors.primary.opaque(0.55, iReallyMeanIt: true)
              : colors.outlineVariant.opaque(0.25, iReallyMeanIt: true),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
            ],
            AnymeXText(
              label,
              size: 12,
              variant: selected ? TextVariant.bold : TextVariant.semiBold,
              color: selected ? colors.primary : colors.onSurface,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final unit =
        widget.isAnime ? context.l10n.playerEpisode : context.l10n.playerChapter;

    return Material(
      color: widget.asSheet ? Colors.transparent : colors.surfaceContainerLow,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Obx(() => AnymeXText(
                        '${context.l10n.comments} (${_controller.totalCommentsCount.value})',
                        size: 16,
                        variant: TextVariant.bold,
                        color: colors.onSurface,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )),
                ),
                Obx(() {
                  final currentSort = _controller.currentSort.value;
                  final sortOptions = [
                    ('newest', context.l10n.sortNewest),
                    ('oldest', context.l10n.sortOldest),
                    ('top', context.l10n.sortTop),
                    ('controversial', context.l10n.sortControversial),
                  ];
                  return AnymeXPopupMenuButton<String>(
                    title: context.l10n.sort,
                    items: [
                      for (final s in sortOptions)
                        AnymeXMenuItem<String>(
                          value: s.$1,
                          title: s.$2,
                          leadingIcon: currentSort == s.$1
                              ? Icons.check_rounded
                              : Icons.sort_rounded,
                          color: currentSort == s.$1 ? colors.primary : null,
                        ),
                    ],
                    onSelected: (sort) {
                      if (sort != null) _controller.setSort(sort);
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.sort_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  );
                }),
                const SizedBox(width: 6),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: widget.onClose,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Obx(() {
                final active = _controller.activeTagFilter.value;
                final isAll = active == null;
                final isCurrent = active != null && active == _effectiveCurrent;
                final isCustom = active != null && active != _effectiveCurrent;
                final pickLabel = isCustom
                    ? '$unit ${_formatNumber(active)}'
                    : (widget.isAnime
                        ? context.l10n.selectEpisode
                        : context.l10n.selectChapter);

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _filterChip(
                        label: context.l10n.all,
                        selected: isAll,
                        onTap: _selectAll,
                      ),
                      const SizedBox(width: 6),
                      _filterChip(
                        label:
                            '${context.l10n.currentLabel} (${_formatNumber(_effectiveCurrent)})',
                        selected: isCurrent,
                        onTap: _selectCurrent,
                      ),
                      const SizedBox(width: 6),
                      _filterChip(
                        label: pickLabel,
                        selected: isCustom,
                        icon: Icons.dialpad_rounded,
                        onTap: _pickNumber,
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
          Divider(
            height: 1,
            color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: CommentSection(
                media: widget.media,
                showHeader: false,
                showInlineInput: false,
                controllerTag: widget.controllerTag,
              ),
            ),
          ),
          Divider(
            height: 1,
            color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
          ),
          SafeArea(
            top: false,
            child: _controller.isLoggedIn
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                    child: CommentInputBar(controller: _controller),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: AnymeXText(
                      context.l10n.needLoginToComment,
                      color: colors.onSurfaceVariant,
                      size: 13,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
