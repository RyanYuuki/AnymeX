import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:convert';
import 'dart:io';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/screens/novel/reader/utils/novel_block_parser.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_toast.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class NovelContentWidget extends StatefulWidget {
  final NovelReaderController controller;
  const NovelContentWidget({super.key, required this.controller});

  @override
  State<NovelContentWidget> createState() => _NovelContentWidgetState();
}

class _NovelContentWidgetState extends State<NovelContentWidget> {
  DateTime? _lastDragEnd;
  bool get _isDragRecent => _lastDragEnd == null
      ? false
      : DateTime.now().difference(_lastDragEnd!).inMilliseconds < 350;
  void _onDragEnd() => _lastDragEnd = DateTime.now();

  void _openDictionary(String word) {
    if (word.trim().isEmpty) return;
    ContextMenuController.removeAny();
    AnymeXSheet.custom(
      _DictionarySheet(word: word.trim()),
      context,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      contextMenuBuilder: (context, selectableRegionState) {
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: selectableRegionState.contextMenuAnchors,
          buttonItems: [
            ...selectableRegionState.contextMenuButtonItems,
            ContextMenuButtonItem(
              label: context.l10n.dictionary,
              onPressed: () async {
                selectableRegionState
                    .copySelection(SelectionChangedCause.toolbar);
                await Future.delayed(const Duration(milliseconds: 100));
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                _openDictionary(data?.text ?? '');
              },
            ),
            ContextMenuButtonItem(
              label: 'Highlight',
              onPressed: () async {
                final highlightColor = context.colors.primary.toARGB32();
                selectableRegionState
                    .copySelection(SelectionChangedCause.toolbar);
                await Future.delayed(const Duration(milliseconds: 100));
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                final text = (data?.text ?? '').trim();
                if (text.isNotEmpty) {
                  widget.controller.addHighlight(text, highlightColor);
                  AnymeXToast.show(message: 'Highlighted');
                }
              },
            ),
            ContextMenuButtonItem(
              label: 'Bookmark',
              onPressed: () async {
                selectableRegionState
                    .copySelection(SelectionChangedCause.toolbar);
                await Future.delayed(const Duration(milliseconds: 100));
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                widget.controller.addBookmark(preview: data?.text?.trim());
                AnymeXToast.show(message: 'Bookmark saved');
              },
            ),
          ],
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_isDragRecent) return;
          HapticFeedback.lightImpact();
          widget.controller.toggleControls();
        },
        onVerticalDragEnd: (details) {
          _onDragEnd();
          if (widget.controller.swipeGestures.value) {
            if (details.primaryVelocity != null) {
              final isScrollingDown = details.primaryVelocity! < 0;
              final scrollPosition = widget.controller.scrollController.offset;
              final maxScroll = widget.controller.scrollController.hasClients
                  ? widget.controller.scrollController.position.maxScrollExtent
                  : 0;
              if (isScrollingDown && scrollPosition >= maxScroll - 20) {
                if (widget.controller.canGoNext.value) {
                  widget.controller.goToNextChapter();
                }
              } else if (!isScrollingDown && scrollPosition <= 20) {
                if (widget.controller.canGoPrevious.value) {
                  widget.controller.goToPreviousChapter();
                }
              }
            }
          }
        },
        onHorizontalDragEnd: (details) {
          _onDragEnd();
          widget.controller.handleSwipe(details, true);
        },
        child: Container(
          color: Colors.transparent,
          child: SafeArea(
            child: Obx(() {
              if (widget.controller.loadingState.value ==
                  LoadingState.loading) {
                return _buildLoadingState(context);
              }
              if (widget.controller.loadingState.value == LoadingState.error ||
                  widget.controller.novelContent.value.isEmpty) {
                return _buildEmptyState(context);
              }
              return _buildContent(context);
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ExpressiveLoadingIndicator(color: context.colors.primary),
          const SizedBox(height: 16),
          AnymeXText(context.l10n.loadingChapter,
              style: TextStyle(
                  color: context.colors.onSurface.opaque(0.7), fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.book_outlined,
              size: 48, color: context.colors.onSurface.opaque(0.5)),
          const SizedBox(height: 16),
          AnymeXText(context.l10n.noContentAvailable,
              style: TextStyle(
                  fontSize: 18,
                  color: context.colors.onSurface.opaque(0.7),
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final hasDesktopTitleBar =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    return Listener(
      onPointerDown: widget.controller.onPointerDown,
      onPointerUp: widget.controller.onPointerUp,
      child: NotificationListener<ScrollNotification>(
        onNotification: widget.controller.onScrollNotification,
        child: Obx(() {
          final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
          final leftPaneInset = isDesktop && widget.controller.showChapters.value
              ? paneWidth + 12.0
              : 0.0;
          final rightPaneInset =
              isDesktop && widget.controller.showSettings.value
                  ? paneWidth + 12.0
                  : 0.0;
          final topOffset = isDesktop ? (hasDesktopTitleBar ? 52.0 : 12.0) : 0.0;
          final basePadH = widget.controller.paddingHorizontal.value;
          final desktopPadH = isDesktop ? 32.0 + basePadH : basePadH;
          final padV = widget.controller.paddingVertical.value;
          final blocks = widget.controller.parsedBlocks;
          final requestedBlock = widget.controller.requestedScrollBlock.value;
          if (requestedBlock >= 0 &&
              blocks.isNotEmpty &&
              widget.controller.scrollController.hasClients) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              widget.controller.requestedScrollBlock.value = -1;
              final ratio = requestedBlock / blocks.length.clamp(1, 999999);
              final target = (ratio *
                      widget.controller.scrollController.position.maxScrollExtent)
                  .clamp(
                0.0,
                widget.controller.scrollController.position.maxScrollExtent,
              );
              widget.controller.scrollController.animateTo(
                target,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            });
          }

          return AnimatedPadding(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(
              left: leftPaneInset,
              right: rightPaneInset,
              top: topOffset,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? 760 : double.infinity,
                ),
                child: widget.controller.pageReaderMode.value
                    ? _buildPaginatedView(
                        context,
                        blocks,
                        desktopPadH,
                        isDesktop ? 56 + padV : padV,
                        isDesktop ? 96 + padV : padV,
                      )
                    : CustomScrollView(
                        controller: widget.controller.scrollController,
                        physics: const AlwaysScrollableScrollPhysics(
                            parent: ClampingScrollPhysics()),
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              desktopPadH,
                              isDesktop ? 56 + padV : padV,
                              desktopPadH,
                              isDesktop ? 96 + padV : padV,
                            ),
                            sliver: SliverList.builder(
                              itemCount: blocks.length,
                              itemBuilder: (context, index) =>
                                  _buildBlockWidget(context, blocks[index]),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPaginatedView(
    BuildContext context,
    List<NovelBlock> blocks,
    double padH,
    double padTop,
    double padBottom,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pages = _paginateBlocks(
          context,
          blocks,
          (constraints.maxWidth - padH * 2).clamp(180.0, 760.0),
          (constraints.maxHeight - padTop - padBottom).clamp(200.0, 2000.0),
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (widget.controller.totalPages.value != pages.length) {
            widget.controller.totalPages.value = pages.length;
          }
        });
        return PageView.builder(
          controller: widget.controller.pageController,
          itemCount: pages.length,
          onPageChanged: (page) =>
              widget.controller.onPageChanged(page, pages.length),
          itemBuilder: (context, pageIdx) {
            final pageBlocks = pages[pageIdx];
            return Padding(
              padding: EdgeInsets.fromLTRB(padH, padTop, padH, padBottom),
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: pageBlocks
                      .map((b) => _buildBlockWidget(context, b))
                      .toList(),
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<List<NovelBlock>> _paginateBlocks(
    BuildContext context,
    List<NovelBlock> blocks,
    double maxWidth,
    double maxHeight,
  ) {
    if (blocks.isEmpty) return [[]];
    final baseStyle = _getBaseTextStyle(context);
    final pSpacing = widget.controller.paragraphSpacing.value;
    final pages = <List<NovelBlock>>[];
    var current = <NovelBlock>[];
    double usedHeight = 0;

    for (final block in blocks) {
      double h;
      if (block is NovelTextBlock) {
        final painter = TextPainter(
          text: TextSpan(
            text: block.plainText,
            style: block.headingLevel > 0
                ? baseStyle.copyWith(
                    fontSize: baseStyle.fontSize! + (7 - block.headingLevel) * 2,
                    fontWeight: FontWeight.bold,
                  )
                : baseStyle,
          ),
          textDirection: TextDirection.ltr,
          textAlign: widget.controller.textAlignment,
        )..layout(maxWidth: maxWidth);
        h = painter.height + pSpacing;
        painter.dispose();
      } else if (block is NovelImageBlock) {
        h = 240;
      } else {
        h = 24;
      }

      if (current.isNotEmpty && usedHeight + h > maxHeight) {
        pages.add(current);
        current = [block];
        usedHeight = h;
      } else {
        current.add(block);
        usedHeight += h;
      }
    }
    if (current.isNotEmpty) {
      pages.add(current);
    }
    return pages.isEmpty ? [[]] : pages;
  }

  Widget _buildBlockWidget(BuildContext context, NovelBlock block) {
    final pSpacing = widget.controller.paragraphSpacing.value;

    if (block is NovelDividerBlock) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: pSpacing * 0.75),
        child: Divider(color: context.colors.outlineVariant.opaque(0.4)),
      );
    }

    if (block is NovelImageBlock) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: pSpacing),
        child: AnymeXImage(
          imageUrl: block.src,
          fit: BoxFit.contain,
          radius: 8,
        ),
      );
    }

    final textBlock = block as NovelTextBlock;
    final baseStyle = _getBaseTextStyle(context);
    final isHeading = textBlock.headingLevel > 0;
    final effectiveStyle = isHeading
        ? baseStyle.copyWith(
            fontSize: (baseStyle.fontSize ?? 16) + (7 - textBlock.headingLevel) * 2,
            fontWeight: FontWeight.bold,
          )
        : (textBlock.isBlockquote
            ? baseStyle.copyWith(fontStyle: FontStyle.italic)
            : baseStyle);

    final activeLink = widget.controller.currentChapter.value.link ?? '';
    final chapterHighlights = widget.controller.highlights
        .where((h) => (h['chapterLink'] ?? '') == activeLink)
        .toList();

    final ttsSegIdx = widget.controller.ttsHighlightedElement.value;
    final isTtsBlock = ttsSegIdx >= 0 &&
        ttsSegIdx < widget.controller.ttsSegments.length &&
        widget.controller.ttsSegments[ttsSegIdx]
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim() ==
            textBlock.plainText;

    final inlineChildren = <InlineSpan>[];
    for (final span in textBlock.spans) {
      if (span is NovelRubySpan) {
        inlineChildren.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXText(
                  span.rubyText,
                  maxLines: null,
                  overflow: TextOverflow.visible,
                  style: effectiveStyle.copyWith(
                    fontSize: ((effectiveStyle.fontSize ?? 16) * 0.55)
                        .clamp(9.0, 14.0),
                    height: 1.0,
                    color: (effectiveStyle.color ?? context.colors.onSurface)
                        .opaque(0.75),
                  ),
                ),
                AnymeXText(
                  span.baseText,
                  maxLines: null,
                  overflow: TextOverflow.visible,
                  style: effectiveStyle,
                ),
              ],
            ),
          ),
        );
      } else if (span is NovelTextSpan) {
        var style = effectiveStyle;
        if (span.bold) style = style.copyWith(fontWeight: FontWeight.bold);
        if (span.italic) style = style.copyWith(fontStyle: FontStyle.italic);
        if (span.underline) {
          style = style.copyWith(decoration: TextDecoration.underline);
        }
        if (span.strikethrough) {
          style = style.copyWith(decoration: TextDecoration.lineThrough);
        }
        if (span.code) {
          style = style.copyWith(
            fontFamily: 'monospace',
            backgroundColor: context.colors.surfaceContainerHigh,
          );
        }
        if (span.footnoteTarget != null) {
          style = style.copyWith(
            color: context.colors.primary,
            decoration: TextDecoration.underline,
          );
        }

        Color? bgColor;
        for (final h in chapterHighlights) {
          final target = (h['text'] ?? '').toString();
          if (target.isNotEmpty && span.text.contains(target)) {
            bgColor = Color((h['color'] as int?) ?? context.colors.primary.toARGB32())
                .opaque(0.28);
            break;
          }
        }
        if (bgColor != null) {
          style = style.copyWith(backgroundColor: bgColor);
        }

        inlineChildren.add(
          TextSpan(
            text: span.text,
            style: style,
            recognizer: span.footnoteTarget != null
                ? (TapGestureRecognizer()
                  ..onTap = () => _showFootnotePreview(context, span.footnoteTarget!))
                : null,
          ),
        );
      }
    }

    Widget content = Text.rich(
      TextSpan(children: inlineChildren),
      textAlign: widget.controller.textAlignment,
    );

    if (isTtsBlock) {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: context.colors.primary.opaque(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: content,
      );
    }

    if (textBlock.isBlockquote) {
      content = Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: context.colors.primary, width: 3),
          ),
        ),
        child: content,
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        top: isHeading ? pSpacing * 0.6 : 0,
        bottom: pSpacing,
      ),
      child: content,
    );
  }

  void _showFootnotePreview(BuildContext context, String target) {
    final blocks = widget.controller.parsedBlocks;
    final match = blocks
        .whereType<NovelTextBlock>()
        .where((b) => b.plainText.toLowerCase().contains(target.toLowerCase()))
        .firstOrNull;
    AnymeXDialog(
      title: target,
      message: match?.plainText ?? target,
      showCancelButton: false,
      confirmText: context.l10n.close,
      onConfirm: () {},
    ).show(context);
  }

  TextStyle _getBaseTextStyle(BuildContext context) {
    return TextStyle(
      fontSize: widget.controller.fontSize.value,
      height: widget.controller.lineHeight.value,
      color: widget.controller.useSystemReaderTheme
          ? Theme.of(context).textTheme.bodyLarge?.color
          : widget.controller.readerTextColor,
      fontFamily: widget.controller.fontFamilyName.isEmpty
          ? null
          : widget.controller.fontFamilyName,
      letterSpacing: widget.controller.letterSpacing.value,
      wordSpacing: widget.controller.wordSpacing.value,
    );
  }
}

class _DictionarySheet extends StatefulWidget {
  final String word;
  const _DictionarySheet({required this.word});
  @override
  State<_DictionarySheet> createState() => _DictionarySheetState();
}

class _DictionarySheetState extends State<_DictionarySheet> {
  bool _loading = true;
  String? _error;
  List<_DictEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    _lookup();
  }

  Future<void> _lookup() async {
    try {
      final uri = Uri.parse(
          'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(widget.word)}');
      final client = HttpClient();
      final request = await client.getUrl(uri);
      final response = await request.close();
      final body = await response.transform(const Utf8Decoder()).join();
      client.close();
      if (response.statusCode == 200) {
        final data = jsonDecode(body) as List;
        final entries = <_DictEntry>[];
        for (final item in data) {
          for (final meaning in (item['meanings'] as List? ?? [])) {
            final pos = meaning['partOfSpeech'] as String? ?? '';
            for (final def in (meaning['definitions'] as List? ?? []).take(2)) {
              entries.add(_DictEntry(
                  partOfSpeech: pos,
                  definition: def['definition'] as String? ?? '',
                  example: def['example'] as String?));
            }
          }
        }
        if (mounted) {
          setState(() {
            _entries = entries;
            _loading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = context.l10n.noDefinitionFoundForWord(widget.word);
            _loading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = context.l10n.couldNotReachDictionary;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
              child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: colors.onSurface.opaque(0.2, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          AnymeXText(widget.word,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: colors.primary)),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            AnymeXText(_error!, style: TextStyle(color: colors.error))
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _entries.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (context, i) {
                  final e = _entries[i];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(e.partOfSpeech,
                          style: TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: colors.onSurface.opaque(0.6, iReallyMeanIt: true))),
                      const SizedBox(height: 4),
                      AnymeXText(e.definition, style: const TextStyle(fontSize: 15)),
                      if (e.example != null) ...[
                        const SizedBox(height: 4),
                        AnymeXText('"${e.example}"',
                            style: TextStyle(
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                color: colors.onSurface.opaque(0.55, iReallyMeanIt: true)))
                      ],
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _DictEntry {
  final String partOfSpeech, definition;
  final String? example;
  const _DictEntry(
      {required this.partOfSpeech, required this.definition, this.example});
}
