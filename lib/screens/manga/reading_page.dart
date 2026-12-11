import 'package:anymex/database/isar_models/chapter.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/manga/controller/reader_controller.dart';
import 'package:anymex/screens/manga/widgets/reader/reader_view.dart';
import 'package:anymex/screens/manga/widgets/reader/themes/setup/themed_controls.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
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

  // ------------------------------------------------ configurable shortcuts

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
      // Unmatched keys bubble up to the global shortcuts (Esc, F11, ...).
      return shortcuts.handle(event, ShortcutScope.mangaReader);
    }
    _handleKeyEvent(event);
    return KeyEventResult.ignored;
  }

  /// Original hard-coded arrow-key navigation; used on non-desktop platforms
  /// or when the user turned custom shortcuts off.
  void _handleKeyEvent(KeyEvent event) {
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
      } else if (isPrev) {
        if (currentPage > 1) {
          controller.navigateToPage(currentPage - 2);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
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
            ],
          ),
        ),
      ),
    );
  }
}
