import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/profile/widgets/stats_overview_cards.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/al_about_me.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/common/translatable_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';

class AboutSection extends StatelessWidget {
  final String aboutText;
  final bool needsPadding;
  final bool isDesktop;
  final bool isExpanded;
  final VoidCallback? onToggle;

  const AboutSection({
    super.key,
    required this.aboutText,
    this.needsPadding = true,
    this.isDesktop = false,
    this.isExpanded = true,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Padding(
          padding: needsPadding
              ? const EdgeInsets.symmetric(horizontal: 20.0)
              : EdgeInsets.zero,
          child: Row(
            children: [
              Expanded(
                child: SectionHeader(
                    title: context.l10n.about, icon: IconlyLight.profile),
              ),
              if (!isDesktop && onToggle != null)
                AnymexOnTap(
                  onTap: onToggle,
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 24,
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: needsPadding
              ? const EdgeInsets.symmetric(horizontal: 20.0)
              : EdgeInsets.zero,
          child: AnymeXContainer(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: context.colors.surfaceContainerLow.opaque(0.35, iReallyMeanIt: true),
            radius: 16,
            border: Border.all(
              color: context.colors.outlineVariant.opaque(0.3, iReallyMeanIt: true),
            ),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: (!isDesktop && !isExpanded)
                  ? SizedBox(
                      height: 160,
                      child: ClipRect(
                        child: SingleChildScrollView(
                          physics: const NeverScrollableScrollPhysics(),
                          child: AnilistAboutMe(about: aboutText),
                        ),
                      ),
                    )
                  : TranslatableSynopsis(
                      text: aboutText,
                      autoTranslate:
                          TranslationService.autoTranslateProfileBio,
                      contentBuilder: (ctx, text) =>
                          AnilistAboutMe(about: text),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
