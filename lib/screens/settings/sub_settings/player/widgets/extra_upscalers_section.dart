import 'dart:async';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/utils/shaders.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class ExtraUpscalersSection extends StatefulWidget {
  final VoidCallback? onChanged;

  const ExtraUpscalersSection({super.key, this.onChanged});

  @override
  State<ExtraUpscalersSection> createState() => _ExtraUpscalersSectionState();
}

class _ExtraUpscalersSectionState extends State<ExtraUpscalersSection> {
  late String _extraUpscaler;
  late bool _krigBilateral;
  late bool _ssimDownscaler;

  @override
  void initState() {
    super.initState();
    _extraUpscaler = PlayerShaders.getSelectedExtraUpscaler();
    _krigBilateral = PlayerShaders.getSelectedKrigBilateral();
    _ssimDownscaler = PlayerShaders.getSelectedSSimDownscaler();
  }

  void _applyLive() {
    if (Get.isRegistered<PlayerController>()) {
      unawaited(Get.find<PlayerController>().reapplyShaderPipeline());
    }
    widget.onChanged?.call();
  }

  void _selectUpscaler(String id) {
    setState(() => _extraUpscaler = id);
    PlayerUiKeys.shaderExtraUpscaler.set(id);
    HapticFeedback.lightImpact();
    _applyLive();
  }

  void _toggleKrig(bool value) {
    setState(() => _krigBilateral = value);
    PlayerUiKeys.shaderKrigBilateral.set(value);
    HapticFeedback.lightImpact();
    _applyLive();
  }

  void _toggleSsim(bool value) {
    setState(() => _ssimDownscaler = value);
    PlayerUiKeys.shaderSSimDownscaler.set(value);
    HapticFeedback.lightImpact();
    _applyLive();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colorScheme;
    final cardBg = colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXSectionBuilder(
          title: 'Extra Upscalers (ArtCNN / CuNNy / FSRCNNX)',
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 74,
              ),
              itemCount: PlayerShaders.extraUpscalers.length,
              itemBuilder: (context, index) {
                final u = PlayerShaders.extraUpscalers[index];
                final isSelected = _extraUpscaler == u.id;
                return InkWell(
                  onTap: () => _selectUpscaler(u.id),
                  borderRadius: BorderRadius.circular(isSelected ? 24 : 16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSelected ? colors.primaryContainer : cardBg,
                      borderRadius: BorderRadius.circular(isSelected ? 24 : 16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText.semiBold(
                          u.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: isSelected
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          u.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected
                                ? colors.onPrimaryContainer
                                    .withValues(alpha: 0.8)
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnymeXText(
                'Replaces Anime4K when active. On 1080p monitors, ArtCNN/CuNNy/FSRCNNX auto-engage for 720p/480p video.',
                style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.85),
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AnymeXSectionBuilder(
          title: 'Quality Companions',
          children: [
            AnymeXTile.toggle(
              title: 'KrigBilateral (Chroma)',
              subtitle: 'Sharpens 4:2:0 colored edges on all videos incl. 1080p',
              value: _krigBilateral,
              onChanged: _toggleKrig,
            ),
            const SizedBox(height: 8),
            AnymeXTile.toggle(
              title: 'SSimDownscaler',
              subtitle: 'Crisper downscaling for 1440p/4K → 1080p displays',
              value: _ssimDownscaler,
              onChanged: _toggleSsim,
            ),
          ],
        ),
      ],
    );
  }
}
