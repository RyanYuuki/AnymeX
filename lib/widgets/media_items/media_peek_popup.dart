import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/list_editor.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/non_widgets/reasons_sheet.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class MediaPeekPopup {
  static void show(
    BuildContext context,
    Media media,
    ItemType type,
    String tag, {
    int? anilistUserId,
    int? malUserId,
    String? anilistUsername,
    String? malUsername,
    int? simklUserId,
    String? simklUsername,
    String? author,
    String? avatarUrl,
    String? reason,
    String? voteMediaType,
    String? voteMediaId,
    List<ReasonEntry>? reasons,
    Map<String, dynamic>? rawJson,
  }) {
    final service = media.serviceType.onlineService;
    if (!service.isLoggedIn.value) {
      AnymeXDialog(
        title: 'Login Required',
        message: 'You need to login to access this feature.',
        confirmText: 'OK',
        onConfirm: () {},
      ).show(context);
      return;
    }

    final isManga = type == ItemType.manga;
    service.setCurrentMedia(media.id.toString(), isManga: isManga);
    final currentMedia = service.currentMedia;
    final tracked = currentMedia.value;
    final animeStatus = (tracked.watchingStatus ?? '').obs;
    final animeScore = (double.tryParse(tracked.score ?? '') ?? 0.0).obs;
    final animeProgress = (int.tryParse(tracked.episodeCount ?? '') ?? 0).obs;

    AnymeXSheet.custom(
      ListEditorModal(
        animeStatus: animeStatus,
        isManga: isManga,
        animeScore: animeScore,
        animeProgress: animeProgress,
        currentAnime: currentMedia,
        media: media,
        onUpdate: (id, score, status, progress, season, startedAt, completedAt,
            isPrivate) async {
          final listId = service.currentMedia.value.id ?? media.id;
          await service.updateListEntry(UpdateListEntryParams(
            listId: listId,
            isAnime: !isManga,
            score: score,
            status: status,
            season: season,
            progress: progress,
            startedAt: startedAt,
            completedAt: completedAt,
            isPrivate: isPrivate,
          ));
          currentMedia.value.score = score.toString();
          currentMedia.value.watchingStatus = status;
          currentMedia.value.episodeCount = progress.toString();
          currentMedia.value.startedAt = startedAt;
          currentMedia.value.completedAt = completedAt;
          currentMedia.value.isPrivate = isPrivate;
          animeStatus.value = status;
          animeScore.value = score;
          animeProgress.value = progress;
        },
        onDelete: (s) async {
          final listId = service.currentMedia.value.mediaListId ?? media.id;
          await service.deleteListEntry(listId, isAnime: !isManga);
          animeStatus.value = '';
        },
      ),
      context,
    );
  }

  static void showIfUntracked(
    BuildContext context,
    Media? media,
    ItemType type,
    String tag,
  ) {
    if (media == null) return;
    show(context, media, type, tag);
  }
}
