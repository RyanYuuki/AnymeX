import 'dart:ui' as ui;

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/player/media_kit_player.dart';
import 'package:anymex/utils/color_extractor.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Width the duplicate video surface is laid out at before being scaled over
/// the whole screen. The blur and upscale turn it into a soft glow, so a tiny
/// resolution is all we need (and keeps the GPU cost negligible).
const double _kAmbientWidth = 72;

/// Gaussian sigma applied to the tiny ambient surface. [percent] is the user
/// facing blur setting (0-100).
double ambientBlurSigma(double percent) =>
    (1.0 + percent.clamp(0, 100) / 100 * 7.0).toDouble();

/// Opacity of the black dimming layer for the user facing brightness setting
/// (0-100, where 100 leaves the glow untouched).
double ambientDimOpacity(double brightnessPercent) =>
    (1 - brightnessPercent.clamp(0, 100) / 100).toDouble();

/// Draws a blurred glow built from the live video behind the player, so
/// letterbox / pillarbox areas blend with the scene instead of being black.
///
/// The video surface is rendered a second time at a tiny resolution and
/// blurred: no frame capture, no copies, and it follows the scene in real
/// time. Only texture based engines can be drawn twice; the native platform
/// view engine falls back to a static glow derived from the poster color.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.controller});

  final PlayerController controller;

  /// A second, independent video surface for the same player. Returns null
  /// when the engine cannot render its output twice (platform views).
  Widget? _videoSurface(double blurSigma) {
    // Rebuilds whenever the player is (re)initialized or the engine changes.
    controller.playerReloadVersion.value;
    try {
      final base = controller.basePlayer;
      if (base is! MediaKitPlayer) return null;
      final videoController = base.nativeVideoController;
      return ValueListenableBuilder<Rect?>(
        valueListenable: videoController.rect,
        builder: (context, rect, _) {
          final aspectRatio = rect != null && rect.height > 0
              ? rect.width / rect.height
              : 16 / 9;
          return _AmbientSurface(
            blurSigma: blurSigma,
            aspectRatio: aspectRatio,
            surface: Video(
              controller: videoController,
              controls: null,
              fit: BoxFit.cover,
              fill: Colors.transparent,
              resumeUponEnteringForegroundMode: false,
              subtitleViewConfiguration:
                  const SubtitleViewConfiguration(visible: false),
            ),
          );
        },
      );
    } catch (_) {
      return null;
    }
  }

  Color _fallbackColor(BuildContext context) {
    final media = controller.anilistData;
    if (media.color.isNotEmpty) {
      final parsed = AnymeXScaffold.parseColor(media.color);
      if (parsed != null) return parsed;
    }
    if (media.poster.isNotEmpty) {
      final cached = ImageColorExtractor.getCachedColor(media.poster);
      if (cached != null) return cached;
    }
    return Theme.of(context).colorScheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<Settings>();
    return Obx(() {
      if (!settings.ambientMode) {
        return const SizedBox.shrink();
      }
      final blur = ambientBlurSigma(settings.ambientBlur);
      final dim = ambientDimOpacity(settings.ambientBrightness);
      final surface = _videoSurface(blur);

      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (surface != null)
              surface
            else
              _FallbackGlow(color: _fallbackColor(context)),
            if (dim > 0)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: dim),
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _AmbientSurface extends StatelessWidget {
  const _AmbientSurface({
    required this.surface,
    required this.blurSigma,
    required this.aspectRatio,
  });

  final Widget surface;
  final double blurSigma;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _kAmbientWidth,
          height: _kAmbientWidth / aspectRatio,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blurSigma,
              sigmaY: blurSigma,
            ),
            child: surface,
          ),
        ),
      ),
    );
  }
}

class _FallbackGlow extends StatelessWidget {
  const _FallbackGlow({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 1.1,
            colors: [
              color.withValues(alpha: 0.9),
              color.withValues(alpha: 0.35),
              Colors.black,
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}
