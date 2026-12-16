import 'package:anymex/screens/novel/reader/controller/reader_controller.dart';
import 'package:anymex/widgets/common/reader_chapters_panel.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NovelChaptersPanel extends StatelessWidget {
  final NovelReaderController controller;

  const NovelChaptersPanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      return ReaderChaptersPanel(
        isVisible: controller.showChapters.value,
        onClose: () => controller.showChapters.value = false,
        chapters: controller.chapters,
        currentChapter: controller.currentChapter.value,
        onChapterTap: (originalIndex, _) =>
            controller.navigateToChapter(originalIndex),
      );
    });
  }
}
