import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/media_comments_panel.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/reader_view.dart';
import 'package:anymex/screens/manga/widgets/reader/tabbed_reader_settings.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/themed_controls.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/utils/color_extractor.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_shape.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class ReadingPage extends StatefulWidget {
  final Media anilistData;
  final List<Chapter> chapterList;
  final Chapter currentChapter;
  final bool shouldTrack;

  const ReadingPage({
    super.key,
    required this.anilistData,
    required this.chapterList,
    required this.currentChapter,
    required this.shouldTrack,
  });

  @override
  State<ReadingPage> createState() => _ReadingPageState();
}

class _ReadingPageState extends State<ReadingPage> {
  late final ReaderController controller =
      Get.put(ReaderController(shouldTrack: widget.shouldTrack));
  final FocusNode _focusNode = FocusNode();
  VoidCallback? _unregisterShortcuts;

  @override
  void initState() {
    super.initState();
    controller.init(
        widget.anilistData, widget.chapterList, widget.currentChapter);
    _registerShortcuts();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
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
    final media = widget.anilistData;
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
    if (widget.anilistData.color.isNotEmpty) {
      final parsed = AnymeXScaffold.parseColor(widget.anilistData.color);
      if (parsed != null) return parsed;
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller.attachRouteCompletion(ModalRoute.of(context)?.completed);
  }

  @override
  void dispose() {
    _unregisterShortcuts?.call();
    _focusNode.dispose();
    Get.delete<ReaderController>();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }


  void _step({required bool next}) {
    final currentPage = controller.currentPageIndex.value;
    final totalPages = controller.pageList.length;
    if (next) {
      if (currentPage < totalPages) controller.navigateToPage(currentPage);
    } else {
      if (currentPage > 1) controller.navigateToPage(currentPage - 2);
    }
  }

  void _registerShortcuts() {
    bool reversed() => controller.readingDirection.value.reversed;

    _unregisterShortcuts = ShortcutService.maybe?.registerHandlers({
      'reader.nextPage': () => _step(next: true),
      'reader.prevPage': () => _step(next: false),
      'reader.pageRight': () => _step(next: !reversed()),
      'reader.pageLeft': () => _step(next: reversed()),
      'reader.nextChapter': () => controller.chapterNavigator(true),
      'reader.prevChapter': () => controller.chapterNavigator(false),
      'reader.toggleControls': controller.toggleControls,
      'reader.autoScroll': controller.toggleAutoScroll,
      'reader.fullscreen': () => AnymeXTitleBar.toggleFullScreen(),
    }, immersive: true);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final shortcuts = ShortcutService.maybe;
    if (shortcuts != null &&
        ShortcutService.isSupported &&
        shortcuts.enabled.value) {
      return shortcuts.handle(event, ShortcutScope.mangaReader);
    }
    return _handleKeyEvent(event);
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      final currentPage = controller.currentPageIndex.value;
      final totalPages = controller.pageList.length;

      final isReversed = controller.readingDirection.value.reversed;
      bool isNext = false;
      bool isPrev = false;

      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        isNext = true;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        isPrev = true;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        isNext = !isReversed;
        isPrev = isReversed;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        isNext = isReversed;
        isPrev = !isReversed;
      }

      if (isNext) {
        if (currentPage < totalPages) {
          controller.navigateToPage(currentPage);
        }
        return KeyEventResult.handled;
      } else if (isPrev) {
        if (currentPage > 1) {
          controller.navigateToPage(currentPage - 2);
        }
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _showChaptersSheet(BuildContext sheetContext) {
    AnymeXSheet.custom(
      ReaderChaptersPanel(
        isVisible: true,
        asSheet: true,
        onClose: () => Navigator.of(sheetContext).pop(),
        chapters: controller.chapterList,
        currentChapter: controller.currentChapter.value,
        onChapterTap: (index, _) {
          Navigator.of(sheetContext).pop();
          controller.navigateToChapter(index);
        },
        onSwitchMode: () {
          controller.preferChaptersSheet.value = false;
          Navigator.of(sheetContext).pop();
          controller.showChapters.value = true;
        },
      ),
      sheetContext,
      showDragHandle: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width <= 600;
    final seedColor = _resolvePosterColor();
    final posterScheme = seedColor != null
        ? ColorScheme.fromSeed(
            brightness: Theme.of(context).brightness,
            seedColor: seedColor,
          )
        : null;

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: posterScheme ?? Theme.of(context).colorScheme,
      ),
      child: Builder(
        builder: (themedCtx) => Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKey,
          child: GestureDetector(
            onTap: () {
              _focusNode.requestFocus();
            },
            child: Scaffold(
              backgroundColor: Colors.black,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  ReaderView(controller: controller),
                  const ThemedReaderTopControls(),
                  const ThemedReaderBottomControls(),
                  const ThemedReaderCenterControls(),
                  Obx(() => ReaderChaptersPanel(
                        isVisible: controller.showChapters.value,
                        onClose: () => controller.showChapters.value = false,
                        chapters: controller.chapterList,
                        currentChapter: controller.currentChapter.value,
                        onChapterTap: (index, _) {
                          controller.showChapters.value = false;
                          controller.navigateToChapter(index);
                        },
                        onSwitchMode: isMobile
                            ? () {
                                controller.preferChaptersSheet.value = true;
                                controller.showChapters.value = false;
                                _showChaptersSheet(themedCtx);
                              }
                            : null,
                      )),
                  MangaSettingsPanel(controller: controller),
                  Obx(() {
                    final enabled = controller.showCommentsButton.value &&
                        controller.media.uniqueId.isNotEmpty;
                    final show = controller.showControls.value &&
                        !controller.showAutoScrollControls.value &&
                        enabled;
                    final paneWidth =
                        ReaderChaptersPanel.desktopPaneWidth(themedCtx);
                    final isDesktop = !isMobile;
                    final rightInset = isDesktop &&
                            (controller.showSettings.value ||
                                controller.showComments.value)
                        ? paneWidth + 24.0
                        : 16.0;
                    final barHeight = controller.bottomControlsHeight.value;
                    final barInset = barHeight > 0
                        ? barHeight + (isDesktop ? 24.0 : 28.0)
                        : (isDesktop ? 96.0 : 164.0);
                    final bottomInset =
                        MediaQuery.paddingOf(themedCtx).bottom + barInset;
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
                                ? Theme.of(themedCtx)
                                    .colorScheme
                                    .primaryContainer
                                : Theme.of(themedCtx)
                                    .colorScheme
                                    .surfaceContainerHigh,
                            onTap: () {
                              if (isDesktop) {
                                controller.toggleComments();
                                return;
                              }
                              final chapterNum =
                                  controller.currentChapter.value?.number ?? 1;
                              final maxCh = controller.chapterList.isNotEmpty
                                  ? controller.chapterList.length
                                  : int.tryParse(
                                      controller.media.totalChapters ?? '');
                              AnymeXSheet.custom(
                                SizedBox(
                                  height:
                                      MediaQuery.sizeOf(themedCtx).height *
                                          0.82,
                                  child: MediaCommentsPanel(
                                    media: controller.media,
                                    controllerTag:
                                        '${controller.media.uniqueId}_manga',
                                    isAnime: false,
                                    currentNumber:
                                        chapterNum > 0 ? chapterNum : 1,
                                    maxNumber: maxCh,
                                    asSheet: true,
                                    onClose: () =>
                                        Navigator.of(themedCtx).pop(),
                                  ),
                                ),
                                themedCtx,
                                showDragHandle: true,
                              );
                            },
                            child: Center(
                              child: Icon(
                                Icons.forum_rounded,
                                size: 22,
                                color: isActive
                                    ? Theme.of(themedCtx)
                                        .colorScheme
                                        .onPrimaryContainer
                                    : Theme.of(themedCtx)
                                        .colorScheme
                                        .onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  Obx(() {
                    final show = controller.showComments.value;
                    if (isMobile || !show || controller.media.uniqueId.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    final paneWidth =
                        ReaderChaptersPanel.desktopPaneWidth(themedCtx);
                    final chapterNum =
                        controller.currentChapter.value?.number ?? 1;
                    final maxCh = controller.chapterList.isNotEmpty
                        ? controller.chapterList.length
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
                          controllerTag: '${controller.media.uniqueId}_manga',
                          isAnime: false,
                          currentNumber: chapterNum > 0 ? chapterNum : 1,
                          maxNumber: maxCh,
                          onClose: () => controller.showComments.value = false,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
