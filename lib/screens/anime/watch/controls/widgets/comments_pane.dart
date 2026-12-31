import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/episodes_pane.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/media_comments_panel.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class CommentsPane extends StatelessWidget {
  final PlayerController controller;

  const CommentsPane({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isVisible = controller.isCommentsPaneOpened.value;
      final epNum =
          double.tryParse(controller.currentEpisode.value.number.trim()) ?? 1;
      final maxEp = controller.episodeList.isNotEmpty
          ? controller.episodeList.length
          : int.tryParse(controller.anilistData.totalEpisodes);

      return EpisodeSidePane(
        isVisible: isVisible,
        onOverlayTap: () => controller.isCommentsPaneOpened.value = false,
        child: MediaCommentsPanel(
          media: controller.anilistData,
          controllerTag: '${controller.anilistData.uniqueId}_player',
          isAnime: true,
          currentNumber: epNum > 0 ? epNum : 1,
          maxNumber: maxEp,
          onClose: () => controller.isCommentsPaneOpened.value = false,
        ),
      );
    });
  }
}
