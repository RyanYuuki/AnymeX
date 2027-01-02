import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io' show Platform;
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/bottom_sheet.dart';
import 'package:anymex/services/cast/widgets/cast_device_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';


class NFColors {
  static const white = Color(0xFFFFFFFF);
  static const white70 = Color(0xB3FFFFFF);
  static const white50 = Color(0x80FFFFFF);
  static const netflixRed = Color(0xFFE50914);
}

String buildNFTitle(PlayerController c) {
  final epNum = c.currentEpisode.value.number;
  final epTitle = c.currentEpisode.value.title;
  if (epNum != 'Offline') {
    if (epTitle != null && epTitle.isNotEmpty) return 'E$epNum: $epTitle';
    return 'Episode $epNum';
  }
  return c.itemName ?? '';
}

void showNFMoreSheet(BuildContext context, PlayerController controller) {
  controller.showSheetWithPause(
    () => showModalBottomSheet(
      context: context,
      isDismissible: true,
      enableDrag: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => NFMoreSheet(controller: controller, ctx: context),
    ),
  );
}

class NFSeekButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const NFSeekButton({super.key, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(shape: BoxShape.circle),
        child: Icon(
          icon,
          color: NFColors.white,
          size: 56,
          shadows: const [Shadow(color: Colors.black54, blurRadius: 10)],
        ),
      ),
    );
  }
}

class NFCenterPlayPause extends StatelessWidget {
  final bool isPlaying;
  final bool isBuffering;
  final VoidCallback onTap;

  const NFCenterPlayPause({
    super.key,
    required this.isPlaying,
    required this.isBuffering,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        child: isBuffering
            ? const SizedBox(
                width: 72,
                height: 72,
                child: CircularProgressIndicator(
                    color: NFColors.netflixRed, strokeWidth: 4),
              )
            : Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(isPlaying),
                color: NFColors.white,
                size: 88,
                shadows: const [Shadow(color: Colors.black54, blurRadius: 15)],
              ),
      ),
    );
  }
}

class NFLabeledButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  const NFLabeledButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = enabled ? NFColors.white : NFColors.white50;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          AnymeXText(
            label,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class NFDesktopButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;
  final double size;

  const NFDesktopButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.enabled = true,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Icon(icon,
            color: enabled ? NFColors.white : NFColors.white50, size: size),
      ),
    );
  }
}

class NFRawButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const NFRawButton({super.key, required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(padding: const EdgeInsets.all(8), child: child),
    );
  }
}

class NFVerticalScrim extends StatelessWidget {
  final Widget child;
  final bool fromTop;
  final double height;

  const NFVerticalScrim({
    super.key,
    required this.child,
    required this.fromTop,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
          end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [Colors.black87, Colors.black45, Colors.transparent],
          stops: const [0.0, 0.4, 1.0],
        ),
      ),
      child: child,
    );
  }
}

class NFUnlockButton extends StatefulWidget {
  final VoidCallback onUnlock;
  const NFUnlockButton({super.key, required this.onUnlock});

  @override
  State<NFUnlockButton> createState() => _NFUnlockButtonState();
}

class _NFUnlockButtonState extends State<NFUnlockButton> {
  bool _confirm = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        if (_confirm) {
          widget.onUnlock();
        } else {
          setState(() => _confirm = true);
          Future.delayed(const Duration(seconds: 2),
              () => mounted ? setState(() => _confirm = false) : null);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _confirm
              ? Colors.white.opaque(0.25, iReallyMeanIt: true)
              : Colors.black.opaque(0.6, iReallyMeanIt: true),
          border: Border.all(color: NFColors.white70, width: 1.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_open_rounded,
                color: NFColors.white, size: 22),
            if (_confirm) ...[
              const SizedBox(width: 12),
              AnymeXText(context.l10n.tapAgainToUnlock,
                style: const TextStyle(
                  color: NFColors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NFMoreSheet extends StatelessWidget {
  final PlayerController controller;
  final BuildContext ctx;

  const NFMoreSheet({super.key, required this.controller, required this.ctx});

  @override
  Widget build(BuildContext context) {
    final titleBarHeight =
        (Platform.isWindows && !AnymeXTitleBar.isFullScreen.value) ? 40.0 : 0.0;
    final topInset = MediaQuery.paddingOf(context).top + titleBarHeight;
    final maxSheetHeight = (MediaQuery.sizeOf(context).height - topInset - 20.0)
        .clamp(120.0, MediaQuery.sizeOf(context).height * 0.75);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: context.colors.outline
                    .opaque(0.3, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            NFSheetTile(
              icon: Icons.high_quality_rounded,
              label: context.l10n.quality,
              onTap: () {
                Get.back();
                PlayerBottomSheets.showVideoQuality(ctx, controller);
              },
            ),
            NFSheetTile(
              icon: Icons.speed_rounded,
              label: context.l10n.playbackSpeed2,
              onTap: () {
                Get.back();
                controller.isSpeedPaneOpened.value = true;
              },
            ),
            NFSheetTile(
              icon: Icons.music_note_rounded,
              label: context.l10n.audioTrack2,
              onTap: () {
                Get.back();
                PlayerBottomSheets.showAudioTracks(ctx, controller);
              },
            ),
            if (!controller.isNativePlayer)
              NFSheetTile(
                icon: Icons.tune_rounded,
                label: context.l10n.pictureShaders,
                onTap: () {
                  Get.back();
                  controller.openColorProfileBottomSheet(ctx);
                },
              ),
            if (Platform.isIOS &&
                controller.isNativePlayer &&
                controller.isAirplayAvailable.value)
              NFSheetTile(
                icon: Icons.airplay_rounded,
                label: controller.airPlayDeviceName.value ?? 'AirPlay',
                onTap: () {
                  Get.back();
                  controller.showAirPlayPicker();
                },
              ),
            NFSheetTile(
              icon: Icons.cast_rounded,
              label: context.l10n.castToDevice2,
              onTap: () {
                Get.back();
                CastDeviceDialog.show(ctx, controller);
              },
            ),
            if (!controller.isOffline.value)
              NFSheetTile(
                icon: Icons.cloud_rounded,
                label: context.l10n.server,
                onTap: () {
                  Get.back();
                  PlayerBottomSheets.showVideoServers(ctx, controller);
                },
              ),
            NFSheetTile(
              icon: Icons.settings_outlined,
              label: context.l10n.playerSettings2,
              onTap: () {
                Get.back();
                controller.isSettingsPaneOpened.value =
                    !controller.isSettingsPaneOpened.value;
              },
            ),
            NFSheetTile(
              icon: Icons.lock_outline_rounded,
              label: context.l10n.lockScreen,
              onTap: () {
                Get.back();
                controller.isLocked.value = true;
              },
            ),
            if (MediaQuery.sizeOf(context).width < 600)
              Obx(() => NFSheetTile(
                    icon: controller.isOrientationLocked.value
                        ? Icons.screen_lock_rotation_rounded
                        : Icons.screen_rotation_rounded,
                    label: controller.isOrientationLocked.value
                        ? 'Unlock orientation'
                        : 'Lock orientation',
                    onTap: () {
                      Get.back();
                      controller.toggleOrientation();
                    },
                  )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class NFSheetTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const NFSheetTile(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: NFColors.white70, size: 26),
      title: AnymeXText(
        label,
        style: const TextStyle(
          color: NFColors.white,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
    );
  }
}

class VerticalScrim extends StatelessWidget {
  final Widget child;
  final bool fromTop;
  final double height;

  const VerticalScrim({
    super.key,
    required this.child,
    required this.fromTop,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
          end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [Colors.black87, Colors.black45, Colors.transparent],
          stops: const [0.0, 0.4, 1.0],
        ),
      ),
      child: child,
    );
  }
}
