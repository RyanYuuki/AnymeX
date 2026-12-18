import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/reader_view.dart';
import 'package:anymex/screens/manga/widgets/reader/tabbed_reader_settings.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/themed_controls.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/utils/color_extractor.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
