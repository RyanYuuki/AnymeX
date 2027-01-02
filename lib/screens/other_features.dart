import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/misc/calendar.dart';
import 'package:anymex/screens/anime/misc/list_exporter.dart';
import 'package:anymex/screens/anime/misc/recommendation.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';

class OtherFeaturesPage extends StatelessWidget {
  const OtherFeaturesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = context.colors;

    return AnymeXScaffold(
      body: Column(children: [
        AnymeXHeader(title: context.l10n.otherFeatures),
        const SizedBox(height: 32),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              Row(
                children: [
                  Icon(
                    Icons.play_circle_outline,
                    color: colorScheme.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  AnymeXText(
                    context.l10n.anime,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 170,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _FeatureCard(
                        icon: Icons.calendar_month_rounded,
                        title: context.l10n.calendar,
                        description: context.l10n.trackAiringSchedules,
                        accentColor: colorScheme.primary,
                        onTap: () => navigate(() => const Calendar()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _FeatureCard(
                        icon: Icons.auto_awesome,
                        title: context.l10n.aiPicks,
                        description: context.l10n.personalizedRecommendations,
                        accentColor: colorScheme.primary,
                        onTap: () => navigate(() => const AIRecommendation(
                              isManga: false,
                            )),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _FeatureCard(
                icon: Icons.file_upload_rounded,
                title: context.l10n.listExporter,
                description: context.l10n.exportYourAnimeList,
                accentColor: colorScheme.primary,
                isFullWidth: true,
                onTap: () =>
                    navigate(() => const ListExporterPage(isManga: false)),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Icon(
                    Icons.menu_book_rounded,
                    color: colorScheme.tertiary,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  AnymeXText(
                    context.l10n.manga,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _FeatureCard(
                icon: Icons.auto_awesome,
                title: context.l10n.aiPicks,
                description: context.l10n.smartMangaSuggestions,
                accentColor: colorScheme.tertiary,
                isFullWidth: true,
                onTap: () => navigate(() => const AIRecommendation(
                      isManga: true,
                    )),
              ),
              const SizedBox(height: 12),
              _FeatureCard(
                icon: Icons.file_upload_rounded,
                title: context.l10n.listExporter,
                description: context.l10n.exportYourMangaList,
                accentColor: colorScheme.tertiary,
                isFullWidth: true,
                onTap: () =>
                    navigate(() => const ListExporterPage(isManga: true)),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ]),
    );
  }
}

typedef NestedHeader = AnymeXHeader;

class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color? accentColor;
  final bool isFullWidth;
  final VoidCallback onTap;

  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.description,
    this.accentColor,
    this.isFullWidth = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = context.colors;
    final effectiveAccent = accentColor ?? cs.primary;

    return AnymexOnTap(
      onTap: onTap,
      inkWell: true,
      borderRadius: BorderRadius.circular(16),
      child: AnymeXCard(
        color: cs.surfaceContainerHighest.opaque(0.3, iReallyMeanIt: true),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: cs.outline.opaque(0.12, iReallyMeanIt: true),
            width: 1,
          ),
        ),
        padding: EdgeInsets.all(isFullWidth ? 20 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnymeXContainer(
              padding: const EdgeInsets.all(12),
              color: effectiveAccent.opaque(0.12, iReallyMeanIt: true),
              radius: 12,
              child: Icon(
                icon,
                color: effectiveAccent,
                size: isFullWidth ? 28 : 24,
              ),
            ),
            SizedBox(height: isFullWidth ? 16 : 12),
            AnymeXText(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            AnymeXText(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant.opaque(0.8, iReallyMeanIt: true),
                height: 1.3,
              ),
              maxLines: isFullWidth ? 2 : 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
