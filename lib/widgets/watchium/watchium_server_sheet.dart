import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/watchium/watchium_models.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/watch/watch_view.dart';
import 'package:anymex/screens/anime/widgets/track_dialog.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:anymex/l10n/l10n_extension.dart';

void showWatchiumServerSheet({
  required BuildContext context,
  required WatchiumAnimeContent content,
}) {
  final servers = content.availableServers;
  if (servers.isEmpty) {
    errorSnackBar(context.l10n.noServersAvailableForThisRoom);
    return;
  }

  AnymeXSheet.custom(
    _WatchiumServerSheetContent(content: content),
    context,
    showDragHandle: true,
  );
}

Future<void> openWatchiumContentDirectly({
  required BuildContext context,
  required WatchiumAnimeContent content,
  String? preferredServerId,
}) async {
  final playableServers = content.availableServers
      .where((s) => s.url != null && s.url!.isNotEmpty)
      .toList();
  if (playableServers.isEmpty) {
    errorSnackBar(context.l10n.noServersAvailableForThisRoom);
    return;
  }

  WatchiumAnimeServer selected = playableServers.first;
  if (preferredServerId != null && preferredServerId.isNotEmpty) {
    final match =
        playableServers.where((s) => s.serverId == preferredServerId);
    if (match.isNotEmpty) {
      selected = match.first;
    }
  }

  await _openWatchiumPlayer(context, content, selected);
}

Future<void> _openWatchiumPlayer(
  BuildContext context,
  WatchiumAnimeContent content,
  WatchiumAnimeServer server,
) async {
  final video = server.toVideo();
  if (video.url == null || video.url!.isEmpty) {
    errorSnackBar(context.l10n.thisServerHasNoPlayableUrl);
    return;
  }

  final allTracks = content.availableServers
      .where((s) => s.url != null && s.url!.isNotEmpty)
      .map((s) => s.toVideo())
      .toList();

  final episode = Episode(
    number: content.episodeNumber.toString(),
    title: context.l10n.episode7(content.episodeNumber.toString()),
  );

  final animeId = content.anilistId?.toString() ??
      content.malId?.toString() ??
      content.animeId;
  final media = Media(
    id: animeId,
    idMal: content.malId?.toString() ?? '0',
    title: content.animeTitle,
    romajiTitle: content.animeTitle,
    poster: content.animeCoverImage ?? '?',
    largePoster: content.animeCoverImage ?? '?',
    totalEpisodes: content.totalEpisodes?.toString() ?? '?',
    serviceType: ServicesType.anilist,
  );

  final dbId = '${animeId}_${ServicesType.anilist.name}_anime';
  final savedTracking = DynamicKeys.trackingPermission.get<bool?>(dbId);
  bool shouldTrack = false;

  if (savedTracking != null) {
    shouldTrack = savedTracking;
  } else if (General.shouldAskForTrack.get(true)) {
    shouldTrack = await showTrackingDialog(context, dbId: dbId) ?? false;
  }

  navigate(
    () => WatchScreen(
      episodeSrc: video,
      currentEpisode: episode,
      episodeList: [episode],
      anilistData: media,
      episodeTracks: allTracks,
      shouldTrack: shouldTrack,
    ),
  );
}

class _WatchiumServerSheetContent extends StatelessWidget {
  final WatchiumAnimeContent content;
  const _WatchiumServerSheetContent({required this.content});

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final servers = content.availableServers;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHeader(context, theme),
        const Divider(height: 1, thickness: 0.5),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: servers
                .map(
                  (server) => _ServerTile(
                    server: server,
                    onTap: () {
                      Navigator.pop(context);
                      _openPlayer(context, server);
                    },
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.primaryContainer.opaque(0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(HugeIcons.strokeRoundedPlay,
                size: 20, color: theme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(context.l10n.chooseQuality,
                    variant: TextVariant.bold,
                    size: 16),
                AnymeXText(context.l10n.selectStreamingServerQualityToWatch,
                  size: 12,
                  color: theme.onSurface.opaque(0.5),
                ),
              ],
            ),
          ),
          AnymexOnTap(
            onTap: () => Navigator.pop(context),
            child:
                Icon(Icons.close_rounded, color: theme.onSurface.opaque(0.5)),
          ),
        ],
      ),
    );
  }

  void _openPlayer(BuildContext context, WatchiumAnimeServer server) {
    _openWatchiumPlayer(context, content, server);
  }
}

class _ServerTile extends StatelessWidget {
  final WatchiumAnimeServer server;
  final VoidCallback onTap;

  const _ServerTile({
    required this.server,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final hasUrl = server.url != null && server.url!.isNotEmpty;
    final isHls = server.type.toLowerCase() == 'hls';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnymexOnTap(
        onTap: hasUrl ? onTap : null,
        child: Opacity(
          opacity: hasUrl ? 1.0 : 0.5,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.surfaceContainer.opaque(0.3),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.outline.opaque(0.15),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasUrl
                        ? theme.primaryContainer.opaque(0.3)
                        : theme.surfaceContainerHighest,
                  ),
                  child: Icon(
                    hasUrl
                        ? Icons.play_arrow_rounded
                        : Icons.block,
                    size: 16,
                    color: hasUrl
                        ? theme.primary
                        : theme.onSurface.opaque(0.3),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText((server.quality ?? server.serverName)
                            .toUpperCase(),
                        variant: TextVariant.bold,
                        size: 14,
                        maxLines: 10,
                      ),
                      if (server.quality != null) ...[
                        const SizedBox(height: 2),
                        AnymeXText(server.serverName.toUpperCase(),
                          variant: TextVariant.semiBold,
                          size: 11,
                          color: theme.onSurface.opaque(0.6),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isHls)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border:
                          Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                    ),
                    child: const AnymeXText('HLS',
                        style: TextStyle(
                            fontSize: 10,
                            color: Colors.orange,
                            fontWeight: FontWeight.w600)),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border:
                          Border.all(color: Colors.green.withValues(alpha: 0.3)),
                    ),
                    child: AnymeXText(context.l10n.direct,
                        style: const TextStyle(
                            fontSize: 10,
                            color: Colors.green,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
