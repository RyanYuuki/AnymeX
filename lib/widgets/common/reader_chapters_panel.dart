import 'dart:io';

import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

class ReaderChaptersPanel extends StatefulWidget {
  final bool isVisible;
  final VoidCallback onClose;
  final List<Chapter> chapters;
  final Chapter? currentChapter;
  final void Function(int originalIndex, Chapter chapter) onChapterTap;
  final bool asSheet;
  final VoidCallback? onSwitchMode;
  final Widget? bookmarksTab;

  static double desktopPaneWidth(BuildContext context) {
    return (MediaQuery.sizeOf(context).width * 0.25).clamp(280.0, 360.0);
  }

  const ReaderChaptersPanel({
    super.key,
    required this.isVisible,
    required this.onClose,
    required this.chapters,
    required this.currentChapter,
    required this.onChapterTap,
    this.asSheet = false,
    this.onSwitchMode,
    this.bookmarksTab,
  });

  @override
  State<ReaderChaptersPanel> createState() => _ReaderChaptersPanelState();
}

class _ReaderChaptersPanelState extends State<ReaderChaptersPanel> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  bool _reversed = false;
  int _tabIndex = 0;
  int _selectedScanlatorIndex = 0;
  int _selectedChunkIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncFiltersToCurrent();
  }

  @override
  void didUpdateWidget(covariant ReaderChaptersPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      _syncFiltersToCurrent();
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
    }
  }

  List<String> _extractScanlators() {
    final scanlatorsSet = <String>{};
    for (final ch in widget.chapters) {
      if (ch.scanlators != null && ch.scanlators!.isNotEmpty) {
        for (final group in ch.scanlators!) {
          if (group.trim().isNotEmpty) scanlatorsSet.add(group.trim());
        }
      } else if (ch.scanlator?.isNotEmpty == true) {
        scanlatorsSet.add(ch.scanlator!.trim());
      }
    }
    return scanlatorsSet.toList();
  }

  bool _chapterMatchesScanlator(Chapter c, String scanlator) {
    if (c.scanlators != null && c.scanlators!.isNotEmpty) {
      return c.scanlators!.any((g) => g.trim() == scanlator);
    }
    return c.scanlator?.trim() == scanlator;
  }

  int _chapterChunkSize(int count) {
    if (count <= 12) return count;
    if (count <= 50) return 12;
    return 24;
  }

  List<List<Chapter>> _buildChunks(List<Chapter> list) {
    if (list.isEmpty) return const [];
    final size = _chapterChunkSize(list.length);
    return chunkChapter(list, size);
  }

  void _syncFiltersToCurrent() {
    final cur = widget.currentChapter;
    final scanlators = _extractScanlators();
    var scanIdx = 0;
    if (cur != null && scanlators.isNotEmpty) {
      final matchedScan =
          scanlators.indexWhere((s) => _chapterMatchesScanlator(cur, s));
      if (matchedScan >= 0) {
        scanIdx = matchedScan + 1;
      }
    }
    _selectedScanlatorIndex = scanIdx;

    final filteredByScan = (scanIdx == 0 || scanIdx > scanlators.length)
        ? widget.chapters
        : widget.chapters
            .where((c) => _chapterMatchesScanlator(c, scanlators[scanIdx - 1]))
            .toList();
    final chunks = _buildChunks(filteredByScan);
    var chunkIdx = 0;
    if (cur != null && chunks.isNotEmpty) {
      for (var i = 1; i < chunks.length; i++) {
        if (chunks[i].any((c) => _isSameChapter(c, cur))) {
          chunkIdx = i;
          break;
        }
      }
    }
    _selectedChunkIndex = chunkIdx;
  }

  Widget _buildDropdownPill({
    required BuildContext context,
    required String label,
  }) {
    final colors = context.colors;
    final containerBg = Color.lerp(
            colors.surfaceContainerHighest, colors.primaryContainer, 0.1)!
        .opaque(0.3, iReallyMeanIt: true);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.outline.opaque(0.12, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnymeXText(
            label,
            size: 12.5,
            variant: TextVariant.semiBold,
            color: colors.onSurface,
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToCurrent() {
    if (!_scrollController.hasClients) return;
    final items = _filteredItems();
    final cur = widget.currentChapter;
    if (cur == null) return;
    final idx = items.indexWhere((e) => _isSameChapter(e.$2, cur));
    if (idx < 0) return;
    final targetOffset = (idx * 52.0 - 120.0).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  bool _isSameChapter(Chapter a, Chapter b) {
    if (a.link != null && b.link != null && a.link == b.link) return true;
    if (a.number != null && b.number != null && a.number == b.number) {
      return a.title == b.title;
    }
    return identical(a, b);
  }

  List<(int, Chapter)> _filteredItems() {
    final query = _searchQuery.trim().toLowerCase();
    final scanlators = _extractScanlators();
    final safeScanIndex = _selectedScanlatorIndex.clamp(0, scanlators.length);
    final selectedScan =
        safeScanIndex > 0 ? scanlators[safeScanIndex - 1] : null;

    final scanFiltered = <(int, Chapter)>[];
    for (int i = 0; i < widget.chapters.length; i++) {
      final ch = widget.chapters[i];
      if (selectedScan != null && !_chapterMatchesScanlator(ch, selectedScan)) {
        continue;
      }
      scanFiltered.add((i, ch));
    }

    final chunks = _buildChunks(scanFiltered.map((e) => e.$2).toList());
    final safeChunkIndex =
        chunks.isNotEmpty ? _selectedChunkIndex.clamp(0, chunks.length - 1) : 0;
    final allowedChapters =
        (query.isEmpty && chunks.isNotEmpty && safeChunkIndex > 0)
            ? chunks[safeChunkIndex].toSet()
            : null;

    final indexed = <(int, Chapter)>[];
    for (final entry in scanFiltered) {
      final ch = entry.$2;
      if (allowedChapters != null && !allowedChapters.contains(ch)) {
        continue;
      }
      if (query.isEmpty) {
        indexed.add(entry);
      } else {
        final title = (ch.title ?? '').toLowerCase();
        final numStr = ch.number?.toString() ?? '';
        if (title.contains(query) || numStr.contains(query)) {
          indexed.add(entry);
        }
      }
    }
    if (_reversed) {
      return indexed.reversed.toList();
    }
    return indexed;
  }

  String _formatChapterNumber(double? number) {
    if (number == null) return '-';
    if (number % 1 == 0) return number.toInt().toString();
    var str = number.toStringAsFixed(2);
    while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
      str = str.substring(0, str.length - 1);
    }
    return str;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.asSheet) {
      return SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: _buildPanelBody(context),
      );
    }
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    if (isDesktop) {
      return _buildDesktopPanel(context);
    }
    return _buildMobileDrawer(context);
  }

  Widget _buildDesktopPanel(BuildContext context) {
    final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
    final topInset =
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
            ? 52.0
            : MediaQuery.paddingOf(context).top + 12;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      top: topInset,
      bottom: 12,
      left: widget.isVisible ? 12 : -(paneWidth + 24),
      width: paneWidth,
      child: IgnorePointer(
        ignoring: !widget.isVisible,
        child: Material(
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: context.colors.outline.opaque(0.1, iReallyMeanIt: true),
              ),
              boxShadow: [
                BoxShadow(
                  color: context.colors.shadow.opaque(0.18),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: _buildPanelBody(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileDrawer(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = (screenWidth * 0.85).clamp(280.0, 380.0);

    return Stack(
      children: [
        IgnorePointer(
          ignoring: !widget.isVisible,
          child: GestureDetector(
            onTap: widget.onClose,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: widget.isVisible ? 1.0 : 0.0,
              child: Container(
                color: Colors.black.opaque(0.55, iReallyMeanIt: true),
              ),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          top: 0,
          bottom: 0,
          left: widget.isVisible ? 0 : -drawerWidth - 8,
          width: drawerWidth,
          child: IgnorePointer(
            ignoring: !widget.isVisible,
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(36),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(36),
                  ),
                  child: SafeArea(
                    right: false,
                    maintainBottomViewPadding: true,
                    minimum: EdgeInsets.only(
                      top: MediaQuery.viewPaddingOf(context).top,
                      bottom: MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    child: _buildPanelBody(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPanelBody(BuildContext context) {
    final items = _filteredItems();
    final scanlatorsList = _extractScanlators();
    final safeScanIndex =
        _selectedScanlatorIndex.clamp(0, scanlatorsList.length);
    final scanFilteredChapters = safeScanIndex == 0
        ? widget.chapters
        : widget.chapters
            .where((c) =>
                _chapterMatchesScanlator(c, scanlatorsList[safeScanIndex - 1]))
            .toList();
    final chunks = _buildChunks(scanFilteredChapters);
    final safeChunkIndex =
        chunks.isNotEmpty ? _selectedChunkIndex.clamp(0, chunks.length - 1) : 0;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: AnymeXText(
                  context.l10n.chaptersCount(items.length),
                  size: 16,
                  variant: TextVariant.bold,
                  color: context.colors.onSurface,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _buildHeaderIconButton(
                context,
                icon: Icons.swap_vert_rounded,
                isActive: _reversed,
                onTap: () => setState(() => _reversed = !_reversed),
              ),
              if (widget.onSwitchMode != null) ...[
                const SizedBox(width: 6),
                _buildHeaderIconButton(
                  context,
                  icon: widget.asSheet
                      ? Icons.view_sidebar_rounded
                      : Icons.vertical_align_bottom_rounded,
                  onTap: widget.onSwitchMode!,
                ),
              ],
              const SizedBox(width: 6),
              _buildHeaderIconButton(
                context,
                icon: Icons.close_rounded,
                onTap: widget.onClose,
              ),
            ],
          ),
        ),
        if (widget.bookmarksTab != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: _buildTabPill(
                    context,
                    label: context.l10n.chapters,
                    selected: _tabIndex == 0,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTabPill(
                    context,
                    label: 'Saved',
                    selected: _tabIndex == 1,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
        if (widget.bookmarksTab != null && _tabIndex == 1)
          Expanded(child: widget.bookmarksTab!)
        else ...[
        if (scanlatorsList.isNotEmpty || chunks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (scanlatorsList.isNotEmpty) ...[
                    AnymeXPopupMenuButton<int>(
                      title: context.l10n.scanlators,
                      theme: Theme.of(context),
                      items: [
                        AnymeXMenuItem<int>(
                          title: context.l10n.all,
                          value: 0,
                          trailing: safeScanIndex == 0
                              ? Icon(Icons.check_rounded,
                                  size: 16, color: context.colors.primary)
                              : null,
                          color:
                              safeScanIndex == 0 ? context.colors.primary : null,
                          onTap: () => setState(() {
                            _selectedScanlatorIndex = 0;
                            _selectedChunkIndex = 0;
                          }),
                        ),
                        ...List.generate(scanlatorsList.length, (i) {
                          final menuIndex = i + 1;
                          final isSelected = safeScanIndex == menuIndex;
                          return AnymeXMenuItem<int>(
                            title: scanlatorsList[i],
                            value: menuIndex,
                            trailing: isSelected
                                ? Icon(Icons.check_rounded,
                                    size: 16, color: context.colors.primary)
                                : null,
                            color: isSelected ? context.colors.primary : null,
                            onTap: () => setState(() {
                              _selectedScanlatorIndex = menuIndex;
                              _selectedChunkIndex = 0;
                            }),
                          );
                        }),
                      ],
                      child: _buildDropdownPill(
                        context: context,
                        label: safeScanIndex == 0
                            ? context.l10n.all
                            : scanlatorsList[safeScanIndex - 1],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (chunks.isNotEmpty)
                    AnymeXPopupMenuButton<int>(
                      title: context.l10n.chapterRange,
                      theme: Theme.of(context),
                      items: List.generate(chunks.length, (index) {
                        final isSelected = safeChunkIndex == index;
                        final label = index == 0
                            ? context.l10n
                                .allWithCount('${scanFilteredChapters.length}')
                            : context.l10n.chRangeWithCount(
                                chunks[index].first.formattedNumber,
                                chunks[index].last.formattedNumber,
                                '${chunks[index].length}',
                              );
                        return AnymeXMenuItem<int>(
                          title: label,
                          value: index,
                          trailing: isSelected
                              ? Icon(Icons.check_rounded,
                                  size: 16, color: context.colors.primary)
                              : null,
                          color: isSelected ? context.colors.primary : null,
                          onTap: () => setState(() {
                            _selectedChunkIndex = index;
                          }),
                        );
                      }),
                      child: _buildDropdownPill(
                        context: context,
                        label: safeChunkIndex == 0
                            ? context.l10n.all
                            : context.l10n.chRange(
                                chunks[safeChunkIndex].first.formattedNumber,
                                chunks[safeChunkIndex].last.formattedNumber,
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v),
            style: TextStyle(
              color: context.colors.onSurface,
              fontSize: 13,
            ),
            decoration: InputDecoration(
              hintText: context.l10n.searchChapters,
              hintStyle: TextStyle(
                color: context.colors.onSurfaceVariant,
                fontSize: 13,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 18,
                color: context.colors.onSurfaceVariant,
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: Icon(
                        Icons.clear_rounded,
                        size: 16,
                        color: context.colors.onSurfaceVariant,
                      ),
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: context.colors.surfaceContainer,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            itemCount: items.length,
            itemBuilder: (context, idx) {
              final (origIndex, ch) = items[idx];
              final isCurrent = widget.currentChapter != null &&
                  _isSameChapter(ch, widget.currentChapter!);
              final radius = isCurrent ? 16.0 : 24.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => widget.onChapterTap(origIndex, ch),
                    borderRadius: BorderRadius.circular(radius),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? context.colors.primaryContainer
                            : context.colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(radius),
                      ),
                      child: Row(
                        children: [
                          if (ch.number != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isCurrent
                                    ? context.colors.primary.opaque(0.18)
                                    : context.colors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: AnymeXText(
                                _formatChapterNumber(ch.number),
                                size: 11,
                                variant: TextVariant.bold,
                                color: isCurrent
                                    ? context.colors.onPrimaryContainer
                                    : context.colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: AnymeXText(
                              ch.title ?? context.l10n.unknownChapter,
                              size: 13,
                              variant: isCurrent
                                  ? TextVariant.semiBold
                                  : TextVariant.regular,
                              color: isCurrent
                                  ? context.colors.onPrimaryContainer
                                  : context.colors.onSurface,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCurrent) ...[
                            const SizedBox(width: 8),
                            Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: context.colors.onPrimaryContainer,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        ],
      ],
    );
  }

  Widget _buildTabPill(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? context.colors.primaryContainer
                : context.colors.surfaceContainer,
            borderRadius: BorderRadius.circular(selected ? 14 : 20),
          ),
          child: AnymeXText(
            label,
            size: 13,
            variant: selected ? TextVariant.bold : TextVariant.semiBold,
            color: selected
                ? context.colors.onPrimaryContainer
                : context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderIconButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isActive
                ? context.colors.primaryContainer
                : context.colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(isActive ? 12 : 18),
          ),
          child: Icon(
            icon,
            size: 18,
            color: isActive
                ? context.colors.onPrimaryContainer
                : context.colors.onSurface,
          ),
        ),
      ),
    );
  }
}
