import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/watchium/watchium_service.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/media_comments_panel.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/control_button.dart';
import 'package:anymex/services/cast/widgets/cast_device_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class PlayerControlItemMeta {
  final String id;
  final String name;
  final IconData icon;
  final String defaultSlot;

  const PlayerControlItemMeta({
    required this.id,
    required this.name,
    required this.icon,
    required this.defaultSlot,
  });
}

List<PlayerControlItemMeta> get playerControlCatalog => [
  const PlayerControlItemMeta(
    id: 'lock',
    name: 'Lock Controls',
    icon: Icons.lock_rounded,
    defaultSlot: 'top',
  ),
  const PlayerControlItemMeta(
    id: 'pip',
    name: 'Picture in Picture',
    icon: Icons.picture_in_picture_rounded,
    defaultSlot: 'top',
  ),
  const PlayerControlItemMeta(
    id: 'settings',
    name: 'Player Settings',
    icon: Icons.settings_rounded,
    defaultSlot: 'top',
  ),
  const PlayerControlItemMeta(
    id: 'chapters',
    name: 'Chapters',
    icon: Icons.bookmarks_rounded,
    defaultSlot: 'left',
  ),
  const PlayerControlItemMeta(
    id: 'playlist',
    name: 'Playlist',
    icon: Icons.playlist_play_rounded,
    defaultSlot: 'left',
  ),
  PlayerControlItemMeta(
    id: 'screenshot',
    name: Get.context!.l10n.screenshot,
    icon: Icons.photo_camera_rounded,
    defaultSlot: 'left',
  ),
  const PlayerControlItemMeta(
    id: 'comments',
    name: 'Comments',
    icon: Icons.forum_rounded,
    defaultSlot: 'left',
  ),
  const PlayerControlItemMeta(
    id: 'torrent',
    name: 'Torrent Files',
    icon: Icons.folder_zip_rounded,
    defaultSlot: 'left',
  ),
  PlayerControlItemMeta(
    id: 'shaders',
    name: Get.context!.l10n.shadersLabel,
    icon: Icons.tune_rounded,
    defaultSlot: 'right',
  ),
  const PlayerControlItemMeta(
    id: 'source',
    name: 'Quality',
    icon: Icons.high_quality_rounded,
    defaultSlot: 'right',
  ),
  const PlayerControlItemMeta(
    id: 'tracks',
    name: 'Subtitles',
    icon: Icons.subtitles_rounded,
    defaultSlot: 'right',
  ),
  const PlayerControlItemMeta(
    id: 'audio',
    name: 'Audio',
    icon: Icons.volume_up_rounded,
    defaultSlot: 'right',
  ),
  const PlayerControlItemMeta(
    id: 'sync_subs',
    name: 'Sync Subs',
    icon: Icons.sync_rounded,
    defaultSlot: 'popup',
  ),
  const PlayerControlItemMeta(
    id: 'speed',
    name: 'Speed',
    icon: Icons.speed_rounded,
    defaultSlot: 'right',
  ),
  PlayerControlItemMeta(
    id: 'orientation',
    name: Get.context!.l10n.orientationLabel,
    icon: Icons.screen_rotation_rounded,
    defaultSlot: 'popup',
  ),
  const PlayerControlItemMeta(
    id: 'aspect_ratio',
    name: 'Aspect Ratio',
    icon: Icons.fit_screen,
    defaultSlot: 'right',
  ),
  const PlayerControlItemMeta(
    id: 'external_player',
    name: 'External Player',
    icon: Icons.launch_rounded,
    defaultSlot: 'popup',
  ),
  const PlayerControlItemMeta(
    id: 'watch_together',
    name: 'Watch Together',
    icon: Icons.people_outline_rounded,
    defaultSlot: 'popup',
  ),
  const PlayerControlItemMeta(
    id: 'cast',
    name: 'Cast to Device',
    icon: Icons.cast_rounded,
    defaultSlot: 'popup',
  ),
  PlayerControlItemMeta(
    id: 'autoplay_next',
    name: Get.context!.l10n.autoPlayNextEpisode,
    icon: Icons.play_circle_outline_rounded,
    defaultSlot: 'top',
  ),
];

Map<String, dynamic> readPlayerControlConfig() {
  final raw = PlayerUiKeys.bottomControlsSettings.get<String>('{}');
  try {
    return Map<String, dynamic>.from(json.decode(raw) as Map);
  } catch (_) {
    return {};
  }
}

List<String> resolvePlayerTopButtonIds(Map<String, dynamic> decodedConfig) {
  if (decodedConfig.containsKey('topButtonIds')) {
    return List<String>.from(decodedConfig['topButtonIds'] ?? []);
  }
  return ['lock', 'pip', 'settings'];
}

List<String> resolvePlayerPopupButtonIds(Map<String, dynamic> decodedConfig) {
  if (decodedConfig.containsKey('popupButtonIds')) {
    return List<String>.from(decodedConfig['popupButtonIds'] ?? []);
  }
  return [];
}

String playerControlLabel(
  BuildContext context,
  PlayerController controller,
  String id,
) {
  if (id == 'orientation') {
    return controller.isOrientationLocked.value
        ? context.l10n.unlockOrientation
        : context.l10n.lockOrientation;
  }
  for (final item in playerControlCatalog) {
    if (item.id == id) return item.name;
  }
  return switch (id) {
    'airplay' => 'AirPlay',
    _ => id,
  };
}

IconData playerControlIcon(PlayerController controller, String id) {
  if (id == 'orientation') {
    return controller.isOrientationLocked.value
        ? Icons.screen_lock_rotation_rounded
        : Icons.screen_rotation_rounded;
  }
  if (id == 'watch_together' &&
      Get.isRegistered<WatchiumService>() &&
      Get.find<WatchiumService>().inRoom.value) {
    return Icons.people_rounded;
  }
  if (id == 'autoplay_next') {
    return controller.settings.autoPlayNextEpisode
        ? Icons.play_circle_filled_rounded
        : Icons.play_circle_outline_rounded;
  }
  for (final item in playerControlCatalog) {
    if (item.id == id) return item.icon;
  }
  return switch (id) {
    'airplay' => Icons.airplay_rounded,
    _ => Icons.more_horiz_rounded,
  };
}

Widget buildPlayerPopupMenuButton(
  BuildContext context,
  PlayerController controller,
  List<String> popupIds, {
  Widget? child,
}) {
  return AnymeXPopupMenuButton<String>(
    items: [
      for (final id in popupIds)
        AnymeXMenuItem<String>(
          value: id,
          title: playerControlLabel(context, controller, id),
          leadingIcon: playerControlIcon(controller, id),
        ),
    ],
    onSelected: (id) {
      if (id != null) {
        triggerPlayerControlAction(context, controller, id);
      }
    },
    child: child ??
        const Padding(
          padding: EdgeInsets.all(6),
          child: Icon(
            Icons.more_horiz_rounded,
            size: 22,
          ),
        ),
  );
}

void triggerPlayerControlAction(
  BuildContext context,
  PlayerController controller,
  String id,
) {
  switch (id) {
    case 'playlist':
      controller.isEpisodePaneOpened.value =
          !controller.isEpisodePaneOpened.value;
      break;
    case 'screenshot':
      controller.captureCurrentFrame(context);
      break;
    case 'autoplay_next':
      controller.settings.autoPlayNextEpisode =
          !controller.settings.autoPlayNextEpisode;
      break;
    case 'comments':
      controller.isCommentsPaneOpened.value =
          !controller.isCommentsPaneOpened.value;
      break;
    case 'chapters':
      controller.isChaptersPaneOpened.value =
          !controller.isChaptersPaneOpened.value;
      break;
    case 'shaders':
      controller.openColorProfileBottomSheet(context);
      break;
    case 'source':
      controller.isSourcePaneOpened.value =
          !controller.isSourcePaneOpened.value;
      break;
    case 'tracks':
      controller.isTracksPaneOpened.value =
          !controller.isTracksPaneOpened.value;
      break;
    case 'audio':
      controller.isAudioPaneOpened.value =
          !controller.isAudioPaneOpened.value;
      break;
    case 'sync_subs':
      controller.isSyncSubsPaneOpened.value =
          !controller.isSyncSubsPaneOpened.value;
      break;
    case 'speed':
      controller.isSpeedPaneOpened.value =
          !controller.isSpeedPaneOpened.value;
      break;
    case 'orientation':
      controller.toggleOrientation();
      break;
    case 'aspect_ratio':
      controller.toggleVideoFit();
      break;
    case 'external_player':
      controller.launchExternalPlayer();
      break;
    case 'cast':
      CastDeviceDialog.show(context, controller);
      break;
    case 'lock':
      controller.isLocked.value = true;
      break;
    case 'pip':
      controller.enterPip();
      break;
    case 'airplay':
      controller.showAirPlayPicker();
      break;
    case 'settings':
      if (controller.isPreview) return;
      controller.isSettingsPaneOpened.value =
          !controller.isSettingsPaneOpened.value;
      break;
    case 'watch_together':
      if (!Get.isRegistered<WatchiumService>()) return;
      final watchium = Get.find<WatchiumService>();
      if (watchium.inRoom.value) {
        watchium.isPartyPaneOpened.value = !watchium.isPartyPaneOpened.value;
      } else {
        controller.isWatchTogetherPaneOpened.value =
            !controller.isWatchTogetherPaneOpened.value;
      }
      break;
    default:
      break;
  }
}

Map<String, Widget> buildPlayerControlButtonMap(
  BuildContext context,
  PlayerController controller,
) {
  return {
    'chapters': ControlButton(
      icon: Icons.bookmarks_rounded,
      onPressed: () {
        controller.isChaptersPaneOpened.value =
            !controller.isChaptersPaneOpened.value;
      },
      tooltip: context.l10n.chapters,
      compact: true,
    ),
    'playlist': ControlButton(
      icon: Icons.playlist_play_rounded,
      onPressed: () {
        controller.isEpisodePaneOpened.value =
            !controller.isEpisodePaneOpened.value;
      },
      tooltip: context.l10n.playlist,
      compact: true,
    ),
    'screenshot': ControlButton(
      icon: Icons.photo_camera_rounded,
      onPressed: () => controller.captureCurrentFrame(context),
      tooltip: context.l10n.screenshot,
      compact: true,
    ),
    'shaders': ControlButton(
      icon: Icons.tune_rounded,
      onPressed: () => controller.openColorProfileBottomSheet(context),
      tooltip: context.l10n.shadersColorProfiles,
      compact: true,
    ),
    'source': ControlButton(
      icon: Icons.high_quality_rounded,
      onPressed: () {
        controller.isSourcePaneOpened.value =
            !controller.isSourcePaneOpened.value;
      },
      tooltip: context.l10n.playerQuality,
      compact: true,
    ),
    'tracks': ControlButton(
      icon: Icons.subtitles_rounded,
      onPressed: () {
        controller.isTracksPaneOpened.value =
            !controller.isTracksPaneOpened.value;
      },
      tooltip: context.l10n.playerSubtitles,
      compact: true,
    ),
    'audio': ControlButton(
      icon: Icons.volume_up_rounded,
      onPressed: () {
        controller.isAudioPaneOpened.value =
            !controller.isAudioPaneOpened.value;
      },
      tooltip: context.l10n.audio,
      compact: true,
    ),
    'sync_subs': ControlButton(
      icon: Icons.sync_rounded,
      onPressed: () {
        controller.isSyncSubsPaneOpened.value =
            !controller.isSyncSubsPaneOpened.value;
      },
      tooltip: context.l10n.syncSubtitles,
      compact: true,
    ),
    'speed': ControlButton(
      icon: Icons.speed_rounded,
      onPressed: () {
        controller.isSpeedPaneOpened.value =
            !controller.isSpeedPaneOpened.value;
      },
      tooltip: context.l10n.playerSpeed,
      compact: true,
    ),
    'orientation': Obx(() {
      final isLocked = controller.isOrientationLocked.value;
      return ControlButton(
        icon: isLocked
            ? Icons.screen_lock_rotation_rounded
            : Icons.screen_rotation_rounded,
        onPressed: () => controller.toggleOrientation(),
        tooltip: isLocked ? context.l10n.unlockOrientation : context.l10n.lockOrientation,
        compact: true,
      );
    }),
    'aspect_ratio': ControlButton(
      icon: Icons.fit_screen,
      onPressed: () => controller.toggleVideoFit(),
      onLongPress: controller.resetVideoFit,
      tooltip: context.l10n.aspectRatio,
      compact: true,
    ),
    'external_player': ControlButton(
      icon: Icons.launch_rounded,
      onPressed: () => controller.launchExternalPlayer(),
      tooltip: context.l10n.externalPlayer,
      compact: true,
    ),
    'watch_together': Obx(() {
      if (!Get.isRegistered<WatchiumService>()) {
        return ControlButton(
          icon: Icons.people_outline_rounded,
          onPressed: () {},
          tooltip: context.l10n.watchTogether,
          compact: true,
        );
      }
      final watchium = Get.find<WatchiumService>();
      final inRoom = watchium.inRoom.value;
      final unread = watchium.unreadChatCount.value;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          ControlButton(
            icon: inRoom
                ? Icons.people_rounded
                : Icons.people_outline_rounded,
            onPressed: () {
              if (inRoom) {
                watchium.isPartyPaneOpened.value =
                    !watchium.isPartyPaneOpened.value;
              } else {
                controller.isWatchTogetherPaneOpened.value =
                    !controller.isWatchTogetherPaneOpened.value;
              }
            },
            tooltip: inRoom ? context.l10n.watchTogetherInRoom : context.l10n.watchTogether,
            compact: true,
          ),
          if (inRoom)
            Positioned(
              right: unread > 0 ? -3 : 1,
              top: unread > 0 ? -3 : 1,
              child: IgnorePointer(
                child: unread > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        constraints:
                            const BoxConstraints(minWidth: 16, minHeight: 16),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            height: 1.0,
                          ),
                        ),
                      )
                    : Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: 1.5,
                          ),
                        ),
                      ),
              ),
            ),
        ],
      );
    }),
    'cast': ControlButton(
      icon: Icons.cast_rounded,
      onPressed: () => CastDeviceDialog.show(context, controller),
      tooltip: context.l10n.castToDevice,
      compact: true,
    ),
    'lock': ControlButton(
      icon: Icons.lock_rounded,
      onPressed: () => controller.isLocked.value = true,
      tooltip: context.l10n.lockControls,
      compact: true,
    ),
    'pip': ControlButton(
      icon: Icons.picture_in_picture_rounded,
      onPressed: () => controller.enterPip(),
      tooltip: context.l10n.pictureInPicture,
      compact: true,
    ),
    'airplay': ControlButton(
      icon: Icons.airplay_rounded,
      onPressed: () => controller.showAirPlayPicker(),
      tooltip: 'AirPlay',
      compact: true,
    ),
    'settings': ControlButton(
      icon: Icons.settings_rounded,
      onPressed: () {
        if (controller.isPreview) return;
        controller.isSettingsPaneOpened.value =
            !controller.isSettingsPaneOpened.value;
      },
      tooltip: context.l10n.labelSettings,
      compact: true,
    ),
    'comments': ControlButton(
      icon: Icons.forum_rounded,
      onPressed: () {
        if (controller.isPreview) return;
        controller.isCommentsPaneOpened.value =
            !controller.isCommentsPaneOpened.value;
      },
      tooltip: context.l10n.comments,
      compact: true,
    ),
    'autoplay_next': Obx(() {
      return autoPlayButton(
        enabled: controller.settings.autoPlayNextEpisode,
        tooltip: context.l10n.autoPlayNextEpisode,
        onTap: () {
          controller.settings.autoPlayNextEpisode =
              !controller.settings.autoPlayNextEpisode;
        },
      );
    }),
  };
}

Widget autoPlayButton({
  required bool enabled,
  required VoidCallback onTap,
  String? tooltip,
  double width = 44,
  double height = 24,
}) {
  final thumbSize = height - 4;
  final toggle = GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: width,
      height: height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: enabled ? Colors.white : const Color(0x802B252A),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: enabled ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: thumbSize,
          height: thumbSize,
          decoration: BoxDecoration(
            color: enabled ? Colors.black : const Color(0xFFEAE6EA),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Icon(
              enabled ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: enabled ? thumbSize * 0.72 : thumbSize * 0.65,
              color: enabled ? Colors.white : Colors.black,
            ),
          ),
        ),
      ),
    ),
  );

  if (tooltip == null || tooltip.isEmpty) {
    return toggle;
  }
  return Tooltip(
    message: tooltip,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: toggle,
    ),
  );
}

bool isPlayerControlButtonEnabled(String id, PlayerController controller) {
  if (!shouldDisplayPlayerControl(id, controller)) return false;
  final config = readPlayerControlConfig();
  final hiddenIds =
      (config['hiddenButtonIds'] as List<dynamic>?)?.cast<String>() ?? [];
  if (hiddenIds.contains(id)) return false;
  final buttonConfigs =
      (config['buttonConfigs'] as Map<String, dynamic>?) ?? {};
  final entry = buttonConfigs[id] as Map<String, dynamic>?;
  if (entry != null && entry['visible'] == false) return false;
  return true;
}

bool shouldDisplayPlayerControl(String id, PlayerController controller) {
  if (id == 'orientation' && !(Platform.isAndroid || Platform.isIOS)) {
    return false;
  }
  if (id == 'pip' && !(Platform.isAndroid || Platform.isIOS)) {
    return false;
  }
  if (id == 'airplay' && (!Platform.isIOS || !controller.isNativePlayer)) {
    return false;
  }
  if (id == 'shaders' && controller.isNativePlayer) {
    return false;
  }
  if (id == 'sync_subs' && controller.isNativePlayer) {
    return false;
  }
  if (id == 'watch_together' && controller.isOffline.value) {
    return false;
  }
  if (id == 'torrent' && !controller.isTorrentStream.value) {
    return false;
  }
  if (id == 'chapters' && controller.chapters.isEmpty && controller.skipSegments.isEmpty) {
    return false;
  }
  if (id == 'comments' &&
      (controller.isOffline.value ||
          !MediaCommentsPanel.supportsComments(controller.anilistData))) {
    return false;
  }
  if (id == 'screenshot' && controller.isNativePlayer) {
    return false;
  }
  return true;
}
