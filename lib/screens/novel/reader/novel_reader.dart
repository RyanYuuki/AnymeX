import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:ui';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/media_comments_panel.dart';
import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:anymex/screens/novel/reader/widgets/bottom_controls.dart';
import 'package:anymex/screens/novel/reader/widgets/chapters_panel.dart';
import 'package:anymex/screens/novel/reader/widgets/novel_content.dart';
import 'package:anymex/screens/novel/reader/widgets/settings_view.dart';
import 'package:anymex/screens/novel/reader/widgets/top_controls.dart';
import 'package:anymex/screens/novel/reader/widgets/tts_floating_bar.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/utils/color_extractor.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class NovelReader extends StatefulWidget {
  final Chapter chapter;
  final Media media;
  final List<Chapter> chapters;
  final Source? source;

  const NovelReader({
    super.key,
    required this.chapter,
    required this.media,
    required this.chapters,
    this.source,
  });

  @override
  State<NovelReader> createState() => _NovelReaderState();
}

class _NovelReaderState extends State<NovelReader>
    with TickerProviderStateMixin {
  late NovelReaderController controller;
  final FocusNode _focusNode = FocusNode(debugLabel: 'NovelReaderShortcuts');
  VoidCallback? _unregisterShortcuts;

  @override
  void initState() {
    super.initState();
    controller = Get.put(NovelReaderController(
      initialChapter: widget.chapter,
      chapters: widget.chapters,
      media: widget.media,
      source: widget.source,
    ));
    _registerShortcuts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });

    final settings = Get.find<Settings>();
    final targetUrl = _colorTargetUrl(settings);
    if (settings.usePosterColor &&
        targetUrl.isNotEmpty &&
        ImageColorExtractor.getCachedColor(targetUrl) == null) {
      ImageColorExtractor.extractColor(targetUrl).then((c) {
        if (c != null && mounted) {
          setState(() {});
        }
      });
    }
  }

  String _colorTargetUrl(Settings settings) {
    final media = widget.media;
    final effectiveCover =
        (media.cover?.isNotEmpty == true ? media.cover! : media.poster);
    return settings.usePosterForBlur ? media.poster : effectiveCover;
  }

  Color? _resolvePosterColor() {
    final settings = Get.find<Settings>();
    if (!settings.usePosterColor) return null;
    final targetUrl = _colorTargetUrl(settings);
    if (targetUrl.isNotEmpty) {
      final extracted = ImageColorExtractor.getCachedColor(targetUrl);
      if (extracted != null) return extracted;
    }
    if (widget.media.color.isNotEmpty) {
      final parsed = AnymeXScaffold.parseColor(widget.media.color);
      if (parsed != null) return parsed;
    }
    return null;
  }

  @override
  void dispose() {
    _unregisterShortcuts?.call();
    _focusNode.dispose();
    Get.delete<NovelReaderController>();
    super.dispose();
  }


  void _scrollBy(double factor) {
    final sc = controller.scrollController;
    if (!sc.hasClients) return;
    final pos = sc.position;
    final target = (pos.pixels + pos.viewportDimension * factor)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    sc.animateTo(target,
        duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
  }

  void _scrollToEdge({required bool bottom}) {
    final sc = controller.scrollController;
    if (!sc.hasClients) return;
    final pos = sc.position;
    sc.animateTo(bottom ? pos.maxScrollExtent : pos.minScrollExtent,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _registerShortcuts() {
    final c = controller;
    _unregisterShortcuts = ShortcutService.maybe?.registerHandlers({
      'novel.scrollDown': () => _scrollBy(0.8),
      'novel.scrollUp': () => _scrollBy(-0.8),
      'novel.scrollTop': () => _scrollToEdge(bottom: false),
      'novel.scrollBottom': () => _scrollToEdge(bottom: true),
      'novel.nextChapter': () {
        if (c.canGoNext.value) c.goToNextChapter();
      },
      'novel.prevChapter': () {
        if (c.canGoPrevious.value) c.goToPreviousChapter();
      },
      'novel.fontIncrease': c.increaseFontSize,
      'novel.fontDecrease': c.decreaseFontSize,
      'novel.toggleControls': c.toggleControls,
      'novel.toggleSettings': c.toggleSettings,
      'novel.toggleTts': () => c.toggleTtsPlayback(),
      'novel.autoScroll': c.toggleAutoScroll,
      'novel.fullscreen': () => AnymeXTitleBar.toggleFullScreen(),
    }, immersive: true);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    return ShortcutService.maybe?.handle(event, ShortcutScope.novelReader) ??
        KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: _buildReader(context),
    );
  }

  Widget _buildReader(BuildContext context) {
    return Obx(() {
      Widget content = Scaffold(
        backgroundColor: controller.useSystemReaderTheme
            ? Colors.transparent
            : controller.readerBackgroundColor,
        body: Stack(
          children: [
            NovelContentWidget(controller: controller),
            NovelTopControls(controller: controller),
            NovelBottomControls(controller: controller),
            NovelChaptersPanel(controller: controller),
            NovelSettingsPanel(controller: controller),
            Obx(() {
              final isDesktop = MediaQuery.sizeOf(context).width > 600;
              final enabled = controller.showCommentsButton.value &&
                  controller.media.uniqueId.isNotEmpty;
              final show = controller.showControls.value && enabled;
              final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
              final rightInset = isDesktop &&
                      (controller.showSettings.value ||
                          controller.showComments.value)
                  ? paneWidth + 24.0
                  : 16.0;
              final barHeight = controller.bottomControlsHeight.value;
              final barInset = barHeight > 0
                  ? barHeight + 28.0
                  : (isDesktop ? 96.0 : 164.0);
              final bottomInset =
                  MediaQuery.paddingOf(context).bottom + barInset;
              final isActive = controller.showComments.value;

              return AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                right: rightInset,
                bottom: show ? bottomInset : -80.0,
                child: IgnorePointer(
                  ignoring: !show,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: show ? 1.0 : 0.0,
                    child: AnymeXShape(
                      size: isDesktop ? 48 : 54,
                      color: isActive
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surfaceContainerHigh,
                      onTap: () {
                        if (isDesktop) {
                          controller.toggleComments();
                          return;
                        }
                        final chapterNum =
                            controller.currentChapter.value.number ?? 1;
                        final maxCh = controller.chapters.isNotEmpty
                            ? controller.chapters.length
                            : int.tryParse(
                                controller.media.totalChapters ?? '');
                        AnymeXSheet.custom(
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.82,
                            child: MediaCommentsPanel(
                              media: controller.media,
                              controllerTag:
                                  '${controller.media.uniqueId}_novel',
                              isAnime: false,
                              currentNumber: chapterNum > 0 ? chapterNum : 1,
                              maxNumber: maxCh,
                              asSheet: true,
                              onClose: () => Navigator.of(context).pop(),
                            ),
                          ),
                          context,
                          showDragHandle: true,
                        );
                      },
                      child: Center(
                        child: Icon(
                          Icons.forum_rounded,
                          size: 22,
                          color: isActive
                              ? Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
            Obx(() {
              final isDesktop = MediaQuery.sizeOf(context).width > 600;
              if (!isDesktop ||
                  !controller.showComments.value ||
                  controller.media.uniqueId.isEmpty) {
                return const SizedBox.shrink();
              }
              final paneWidth = ReaderChaptersPanel.desktopPaneWidth(context);
              final chapterNum = controller.currentChapter.value.number ?? 1;
              final maxCh = controller.chapters.isNotEmpty
                  ? controller.chapters.length
                  : int.tryParse(controller.media.totalChapters ?? '');
              return Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: paneWidth,
                child: Material(
                  elevation: 8,
                  child: MediaCommentsPanel(
                    media: controller.media,
                    controllerTag: '${controller.media.uniqueId}_novel',
                    isAnime: false,
                    currentNumber: chapterNum > 0 ? chapterNum : 1,
                    maxNumber: maxCh,
                    onClose: () => controller.showComments.value = false,
                  ),
                ),
              );
            }),
            _buildOverscrollIndicator(context),
            NovelTtsFloatingBar(controller: controller),
          ],
        ),
      );
      if (!controller.useSystemReaderTheme) {
        final baseTheme = Theme.of(context);
        content = Theme(
          data: baseTheme.copyWith(
            colorScheme: controller.readerColorScheme,
            scaffoldBackgroundColor: controller.readerBackgroundColor,
          ),
          child: content,
        );
      }
      if (controller.useSystemReaderTheme) {
        final seedColor = _resolvePosterColor();
        final posterScheme = seedColor != null
            ? ColorScheme.fromSeed(
                brightness: Theme.of(context).brightness,
                seedColor: seedColor,
              )
            : null;
        final seedHex = seedColor != null
            ? '#${seedColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}'
            : '';
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: posterScheme ?? Theme.of(context).colorScheme,
          ),
          child: AnymeXScaffold(
            color: seedHex,
            body: content,
          ),
        );
      }
      return content;
    });
  }

  Widget _buildTtsFloater(BuildContext context) {
    return Obx(() {
      if (!controller.ttsEnabled.value) return const SizedBox.shrink();

      final rightInset = MediaQuery.paddingOf(context).right + 10;

      return Positioned(
        top: 0,
        bottom: 0,
        right: rightInset,
        child: IgnorePointer(
          ignoring: !controller.showControls.value,
          child: Center(
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOut,
              offset: controller.showControls.value
                  ? Offset.zero
                  : const Offset(1.2, 0),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: controller.showControls.value ? 1 : 0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 6),
                      decoration: BoxDecoration(
                        color: context.colors.surface.opaque(0.7),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                            color: context.colors.onSurface.opaque(0.18)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.opaque(0.15),
                            blurRadius: 14,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ttsMenuButton(
                            context: context,
                            icon: Icons.skip_previous_rounded,
                            tooltip: context.l10n.previousParagraph,
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              controller.ttsPrevious();
                            },
                          ),
                          const SizedBox(height: 4),
                          _ttsMenuButton(
                            context: context,
                            icon: controller.ttsPlaying.value
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            tooltip: controller.ttsPlaying.value
                                ? context.l10n.pauseTts
                                : context.l10n.playTts,
                            isActive: controller.ttsPlaying.value,
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              controller.toggleTtsPlayback();
                            },
                          ),
                          const SizedBox(height: 4),
                          _ttsMenuButton(
                            context: context,
                            icon: Icons.skip_next_rounded,
                            tooltip: context.l10n.nextParagraph,
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              controller.ttsNext();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _ttsMenuButton({
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool isActive = false,
  }) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        maximumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        backgroundColor: isActive
            ? context.colors.primary.opaque(0.2)
            : context.colors.surface.opaque(0.55),
        foregroundColor:
            isActive ? context.colors.primary : context.colors.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      icon: Icon(icon, size: 20),
    );
  }

  Widget _buildOverscrollIndicator(BuildContext context) {
    return Obx(() {
      if (!controller.isOverscrolling.value) return const SizedBox.shrink();

      final progress = controller.overscrollProgress.value;
      final isNext = controller.isOverscrollingNext.value;
      final currentIndex = controller.chapters
          .indexWhere((ch) => ch.link == controller.currentChapter.value.link);
      final targetIndex = isNext ? currentIndex + 1 : currentIndex - 1;
      final targetChapter =
          (targetIndex >= 0 && targetIndex < controller.chapters.length)
              ? controller.chapters[targetIndex]
              : null;

      final subtitleText = isNext ? 'Next Chapter' : 'Previous Chapter';
      final titleText =
          targetChapter?.title ?? 'Chapter ${targetChapter?.number ?? '?'}';

      final String displaySubtitle;
      final String displayTitle;
      if (targetChapter != null) {
        displaySubtitle = subtitleText;
        displayTitle = titleText;
      } else if (targetIndex < 0) {
        displaySubtitle = context.l10n.reachedTop;
        displayTitle = context.l10n.thisIsTheFirstChapterTitle;
      } else {
        displaySubtitle = context.l10n.reachedEnd;
        displayTitle = context.l10n.thisIsTheLastChapterTitle;
      }

      Color progressColor;
      if (progress < 0.5) {
        progressColor = Color.lerp(
          context.colors.primary.opaque(0.5),
          context.colors.primary,
          progress * 2,
        )!;
      } else if (progress < 0.8) {
        progressColor = context.colors.primary;
      } else {
        progressColor = Color.lerp(
          context.colors.primary,
          Colors.green,
          (progress - 0.8) * 5,
        )!;
      }

      return Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                context.colors.surface.opaque(0.95),
                context.colors.surface.opaque(0.0),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        value: 1.0,
                        strokeWidth: 8,
                        backgroundColor: context.colors.surfaceContainer,
                        color: context.colors.outline.opaque(0.2),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 8,
                        backgroundColor: Colors.transparent,
                        color: progressColor,
                      ),
                    ),
                    Icon(
                      isNext
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 26,
                      color: progressColor,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: progressColor.opaque(0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      AnymeXText(
                        displaySubtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.colors.onSurface.opaque(0.6),
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnymeXText(displayTitle,
                        size: 14,
                        variant: TextVariant.semiBold,
                        color: context.colors.onSurface,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        isMarquee: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
