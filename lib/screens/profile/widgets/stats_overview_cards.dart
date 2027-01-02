import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/screens/profile/widgets/user_media_list_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class DesktopStatsGrid extends StatelessWidget {
  final Profile user;

  const DesktopStatsGrid({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final anime = user.stats?.animeStats;
    final manga = user.stats?.mangaStats;
    final days = anime?.minutesWatched != null
        ? (int.tryParse(anime!.minutesWatched!) ?? 0) ~/ 1440
        : 0;
    final meanScore = anime?.meanScore ?? '0';

    final animeThumbs = user.favourites?.anime
            .where((f) => f.cover != null)
            .take(1)
            .map((f) => f.cover!)
            .toList() ??
        [];
    final mangaThumbs = user.favourites?.manga
            .where((f) => f.cover != null)
            .take(1)
            .map((f) => f.cover!)
            .toList() ??
        [];

    final userId = int.tryParse(user.id ?? '') ?? 0;
    final serviceType = Get.find<ServiceHandler>().serviceType.value;

    final items = [
      if (serviceType.supportsAnime) ...[
        _StatCard(
          label: (serviceType.isSimkl || serviceType.isTrakt)
              ? 'MOVIES & SHOWS'
              : context.l10n.animeUpper,
          value: anime?.animeCount ?? '0',
          sub: 'entries',
          color: context.colors.primary,
          thumbnails: animeThumbs,
          onTap: () => navigate(
            () => UserMediaListPage(
              userId: userId,
              type: 'ANIME',
              userName: user.name ?? 'User',
              favourites: user.favourites?.anime,
              sectionOrder: user.animeSectionOrder,
            ),
          ),
        ),
        _StatCard(
          label: context.l10n.days,
          value: days.toString(),
          sub: 'watched',
          color: context.colors.onSurface,
        ),
        _StatCard(
          label: context.l10n.mean,
          value: meanScore,
          sub: 'score',
          color: context.colors.primary,
        ),
      ],
      if (serviceType.supportsManga) ...[
        _StatCard(
          label: context.l10n.chaptersUpper,
          value: manga?.chaptersRead ?? '0',
          sub: 'read',
          color: context.colors.primary,
          thumbnails: mangaThumbs,
          onTap: () => navigate(
            () => UserMediaListPage(
              userId: userId,
              type: 'MANGA',
              userName: user.name ?? 'User',
              favourites: user.favourites?.manga,
              sectionOrder: user.mangaSectionOrder,
            ),
          ),
        ),
        _StatCard(
          label: context.l10n.volumes,
          value: manga?.volumesRead ?? '0',
          sub: 'read',
          color: context.colors.onSurface,
        ),
        _StatCard(
          label: context.l10n.mean,
          value: manga?.meanScore ?? '0',
          sub: 'score',
          color: context.colors.primary,
        ),
      ],
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1140),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: items.isEmpty ? 1 : items.length,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 2.0,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final hasThumbs =
                item.thumbnails != null && item.thumbnails!.isNotEmpty;
            final isClickable = item.onTap != null;

            return AnymexOnTap(
              onTap: item.onTap,
              child: AnymeXContainer(
                clipBehavior: Clip.antiAlias,
                color: context.colors.surfaceContainerHigh
                    .opaque(0.3, iReallyMeanIt: true),
                radius: 16,
                border: Border.all(
                  color: context.colors.outlineVariant.opaque(0.15, iReallyMeanIt: true),
                  width: 1.0,
                ),
                shadow: hasThumbs
                    ? BoxShadow(
                        color: Colors.black.opaque(0.45, iReallyMeanIt: true),
                        blurRadius: 20,
                        spreadRadius: 2,
                        offset: const Offset(0, 8),
                      )
                    : null,
                child: Stack(
                  children: [
                    if (hasThumbs)
                      Positioned.fill(
                        child: AnymeXImage(
                          imageUrl: item.thumbnails!.first,
                          fit: BoxFit.cover,
                          radius: 0,
                        ),
                      ),
                    if (hasThumbs)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.opaque(0.55, iReallyMeanIt: true),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnymeXText(
                            item.label,
                            isMarquee: true,
                            variant: TextVariant.semiBold,
                            size: 9,
                            color: hasThumbs
                                ? Colors.white.opaque(0.7, iReallyMeanIt: true)
                                : context.colors.onSurfaceVariant
                                    .opaque(0.6, iReallyMeanIt: true),
                            style: const TextStyle(letterSpacing: 1.2),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AnymeXText(
                                item.value,
                                isMarquee: true,
                                variant: TextVariant.bold,
                                size: 18,
                                color: hasThumbs ? Colors.white : item.color,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          AnymeXText(
                            item.sub,
                            isMarquee: true,
                            size: 11,
                            color: hasThumbs
                                ? Colors.white.opaque(0.8, iReallyMeanIt: true)
                                : context.colors.onSurfaceVariant
                                    .opaque(0.8, iReallyMeanIt: true),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (hasThumbs && isClickable)
                      Positioned(
                        right: 8,
                        top: 6,
                        child: Icon(
                          Icons.arrow_outward_rounded,
                          size: 14,
                          color: Colors.white.opaque(0.7, iReallyMeanIt: true),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class HighlightCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool compact;
  final String? imageUrl;

  const HighlightCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
    this.compact = false,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return _PressableHighlightCard(
      label: label,
      value: value,
      icon: icon,
      color: color,
      onTap: onTap,
      compact: compact,
      imageUrl: imageUrl,
    );
  }
}

class ScoreCard extends StatelessWidget {
  final String label;
  final String value;
  final bool compact;

  const ScoreCard({
    super.key,
    required this.label,
    required this.value,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: context.colors.secondaryContainer.opaque(0.35, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(compact ? 14 : 16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: AnymeXText(
              label,
              isMarquee: true,
              variant: TextVariant.semiBold,
              size: compact ? 11 : 12,
              color: context.colors.onSurfaceVariant,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          AnymeXText(
            '$value%',
            variant: TextVariant.bold,
            size: compact ? 14 : 16,
            color: context.colors.primary,
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const SectionHeader({
    super.key,
    required this.title,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          color: context.colors.primary,
          size: 20,
        ),
        const SizedBox(width: 8),
        AnymeXText(
          title,
          variant: TextVariant.bold,
          size: 16,
        ),
      ],
    );
  }
}

class _StatCard {
  final String label;
  final String value;
  final String sub;
  final Color color;
  final List<String>? thumbnails;
  final VoidCallback? onTap;

  const _StatCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
    this.thumbnails,
    this.onTap,
  });
}

class _PressableHighlightCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool compact;
  final String? imageUrl;

  const _PressableHighlightCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
    this.compact = false,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = compact ? 24.0 : 18.0;
    return AnymexOnTap(
      onTap: onTap,
      child: AnymeXContainer(
        color: colors.surfaceContainer.opaque(0.35, iReallyMeanIt: true),
        radius: radius,
        clipBehavior: Clip.antiAlias,
        border: Border.all(
          color: imageUrl != null
              ? colors.outlineVariant.opaque(0.15, iReallyMeanIt: true)
              : colors.outlineVariant.opaque(0.3, iReallyMeanIt: true),
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (imageUrl != null)
              Positioned.fill(
                child: AnymeXImage(
                  imageUrl: imageUrl!,
                  fit: BoxFit.cover,
                  radius: 0,
                ),
              ),
            if (imageUrl != null)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.opaque(0.55, iReallyMeanIt: true),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: compact ? 8 : 20,
                horizontal: compact ? 14 : 18,
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: imageUrl != null
                          ? Colors.white.opaque(0.9, iReallyMeanIt: true)
                          : color,
                      size: compact ? 18 : 28,
                    ),
                    SizedBox(height: compact ? 4 : 10),
                    AnymeXText(
                      value,
                      variant: TextVariant.bold,
                      size: compact ? 16 : 20,
                      color: imageUrl != null ? Colors.white : colors.onSurface,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AnymeXText(
                      label,
                      variant: TextVariant.semiBold,
                      size: compact ? 10 : 12,
                      color: imageUrl != null
                          ? Colors.white.opaque(0.8, iReallyMeanIt: true)
                          : colors.onSurfaceVariant,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            if (imageUrl != null)
              Positioned(
                right: 12,
                top: 12,
                child: Icon(
                  Icons.arrow_outward_rounded,
                  size: 14,
                  color: Colors.white.opaque(0.7, iReallyMeanIt: true),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
