// ignore_for_file: prefer_const_constructors

import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/anime/studio_details_page.dart';
import 'package:anymex/screens/anime/widgets/watch_order_page.dart';
import 'package:anymex/screens/anime/widgets/manga_order_page.dart';
import 'package:anymex/models/mangaupdates/manga_order.dart';
import 'package:anymex/models/mangaupdates/news_item.dart';
import 'package:anymex/screens/news/news_page.dart';
import 'package:anymex/screens/anime/widgets/social_section.dart';
import 'package:anymex/utils/anime_adaptation_util.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';

import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/screens/search/search_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:get/get.dart';

class AnimeStats extends StatelessWidget {
  final Media data;
  final String countdown;
  final List<TrackedMedia>? friendsWatching;
  final String? totalEpisodes;
  final ServicesType? serviceType;

  const AnimeStats({
    super.key,
    required this.data,
    required this.countdown,
    this.friendsWatching,
    this.totalEpisodes,
    this.serviceType,
  });

  bool get _hasSeasonsContent {
    final list = data.relations
        ?.where((e) =>
            e.relationType == 'SEQUEL' || e.relationType == 'PREQUEL')
        .take(2)
        .toList() ??
        [];
    return list.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final serviceHandler = Get.find<ServiceHandler>();
    final isSimkl = serviceHandler.serviceType.value == ServicesType.simkl;
    final covers = (isSimkl
            ? [
                ...serviceHandler.simklService.trendingMovies,
                ...serviceHandler.simklService.trendingSeries
              ]
            : [
                ...serviceHandler.anilistService.trendingAnimes,
                ...serviceHandler.anilistService.trendingMangas,
              ])
        .where((e) => e.cover != null && (e.cover?.isNotEmpty ?? false))
        .toList();
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final colorScheme = context.colors;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (countdown != '0') ...[
            _buildCountdownCard(context),
            const SizedBox(height: 16),
          ],
          _buildCollapsibleSectionContainer(
            context,
            icon: Icons.analytics_outlined,
            title: context.l10n.statistics,
            child: _buildStatsGrid(context),
            isInitiallyExpanded: true,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildInfoCard(
                  context,
                  icon: Icons.language_rounded,
                  title: context.l10n.romajiTitle,
                  content: AnymeXText(data.romajiTitle,
                    variant: TextVariant.semiBold,
                    size: 15,
                    maxLines: 3,
                    autoResize: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildCollapsibleInfoCard(
            context,
            icon: Icons.description_outlined,
            title: context.l10n.synopsis,
            content: AnymeXText(data.description,
              size: 15,
              color: colorScheme.onSurface.opaque(0.9),
              maxLines: 100,
              stripHtml: true,
            ),
            isInitiallyExpanded: true,
          ),
          if (data.synonyms.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildChipSection(
              context,
              title: context.l10n.synonyms,
              icon: Icons.translate_rounded,
              chips: data.synonyms.map((s) => _ChipData(label: s)).toList(),
            ),
          ],
          if (data.tags.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildChipSection(
              context,
              title: context.l10n.tags2,
              icon: Icons.label_rounded,
              chips: data.tags
                  .map((t) => _ChipData(
                        label: '${t.name} (${t.rank}%)',
                        onTap: () => navigate(() => SearchPage(
                              searchTerm: '',
                              isManga: false,
                              initialFilters: {
                                'tags': [t.name]
                              },
                            )),
                      ))
                  .toList(),
            ),
          ],
          if (data.externalLinks != null && data.externalLinks!.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildChipSection(
              context,
              title: context.l10n.externalStreamingLinks,
              icon: Icons.open_in_new_rounded,
              chips: data.externalLinks!
                  .map((link) => _ChipData(
                        label: link.site,
                        onTap: () => launchUrlString(link.url, mode: LaunchMode.externalApplication),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 16),
          _buildSectionContainer(
            context,
            icon: Icons.category_rounded,
            title: context.l10n.genres,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 15),
              shrinkWrap: true,
              itemCount: data.genres.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                childAspectRatio: 1,
                crossAxisCount: getResponsiveCrossAxisCount(
                  context,
                  baseColumns: 2,
                  maxColumns: 4,
                ),
                mainAxisSpacing: 10,
                mainAxisExtent: isDesktop ? 80 : 60,
                crossAxisSpacing: 10,
              ),
              itemBuilder: (context, index) {
                final e = data.genres[index];
                return ImageButton(
                  buttonText: e,
                  height: 80,
                  width: 1000,
                  onPressed: () {
                    if (serviceHandler.serviceType.value ==
                        ServicesType.anilist) {
                      navigate(() => SearchPage(
                            searchTerm: '',
                            isManga: false,
                            initialFilters: {
                              'genres': [e]
                            },
                          ));
                    }
                  },
                  backgroundImage: (index < covers.length) ? covers[index].cover! : data.cover ?? data.poster,
                );
              },
            ),
          ),
          if (friendsWatching != null && friendsWatching!.isNotEmpty) ...[
            const SizedBox(height: 16),
            SocialSection(
              friends: friendsWatching!,
              totalEpisodes: totalEpisodes,
            ),
          ],
          if (_hasSeasonsContent) ...[
            const SizedBox(height: 16),
            _buildSeasons(context),
          ],
          if (serviceType != null &&
              (serviceType != ServicesType.simkl)) ...[
            const SizedBox(height: 16),
            _buildOthersSection(context),
          ],
        ],
      ),
    );
  }


  Widget _buildChipSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<_ChipData> chips,
  }) {
    final colorScheme = context.colors;
    final color = colorScheme.primary;
    return _buildCollapsibleInfoCard(
      context,
      icon: icon,
      title: title,
      isInitiallyExpanded: false,
      content: Align(
        alignment: Alignment.topLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: chips.map((chip) {
            return GestureDetector(
              onTap: chip.onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: color.withOpacity(0.35),
                    width: 1,
                  ),
                ),
                child: AnymeXText(chip.label,
                  size: 12,
                  variant: TextVariant.semiBold,
                  color: color,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
  Widget _buildOthersSection(BuildContext context) {
    final colorScheme = context.colors;
    return _buildCollapsibleSectionContainer(
        context,
        icon: Icons.more,
        title: context.l10n.others,
        child: Column(
          children: [
             FutureBuilder<List<NewsItem>>(
              future: MangaAnimeUtil.getAnimeNews(data),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.isEmpty) return const SizedBox.shrink();
                
                return Column(
                  children: [
                    GestureDetector(
                      onTap: () {
                        navigate(() => NewsPage(media: data, news: snapshot.data!));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.opaque(0.4),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: colorScheme.outline.opaque(0.2),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.opaque(0.15, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.newspaper_rounded,
                                size: 22,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnymeXText(context.l10n.recentNews,
                                    variant: TextVariant.bold,
                                    size: 14,
                                  ),
                                  const SizedBox(height: 4),
                                  AnymeXText(context.l10n.readLatestUpdatesAboutThisAnime,
                                    variant: TextVariant.regular,
                                    size: 13,
                                    color: colorScheme.onSurface.opaque(0.6),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: colorScheme.primary.opaque(0.7),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                );
              }
            ),
            GestureDetector(
              onTap: () {
                navigate(() => WatchOrderPage(title: data.title, media: data));
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest
                      .opaque(0.4, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: colorScheme.outline.opaque(0.2),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.primary
                            .opaque(0.15, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.playlist_play_rounded,
                        size: 22,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(context.l10n.watchOrder,
                            variant: TextVariant.bold,
                            size: 14,
                          ),
                          const SizedBox(height: 4),
                          AnymeXText(context.l10n.viewTheChronologicalWatchOrderOf,
                            variant: TextVariant.regular,
                            size: 13,
                            color: colorScheme.onSurface.opaque(0.6),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: colorScheme.primary.opaque(0.7),
                    ),
                  ],
                ),
              ),
            ),
            FutureBuilder<List<MangaOrderSeason>>(
              future: MangaAnimeUtil.getMangaOrder(data),
              builder: (context, snapshot) {
                final seasons = snapshot.data;
                if (seasons == null || seasons.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () {
                        navigate(() => MangaOrderPage(
                              media: data,
                              initialData: seasons,
                            ));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest
                              .opaque(0.4, iReallyMeanIt: true),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: colorScheme.outline.opaque(0.2),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colorScheme.primary
                                    .opaque(0.15, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.auto_stories_rounded,
                                size: 22,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnymeXText(context.l10n.mangaOrder,
                                    variant: TextVariant.bold,
                                    size: 14,
                                  ),
                                  const SizedBox(height: 4),
                                  AnymeXText(context.l10n.viewMangaOrderOf,
                                    variant: TextVariant.regular,
                                    size: 13,
                                    color:
                                        colorScheme.onSurface.opaque(0.6),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: colorScheme.primary.opaque(0.7),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ));
  }

  Widget _buildSeasons(BuildContext context) {
    final filteredRelations = data.relations
            ?.where((element) =>
                element.relationType == 'SEQUEL' ||
                element.relationType == 'PREQUEL')
            .take(2)
            .toList() ??
        [];

    return filteredRelations.isEmpty
        ? const SizedBox.shrink()
        : _buildSectionContainer(context,
            icon: Icons.tv_rounded,
            title: context.l10n.seasons,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 5,
                  mainAxisAlignment: getResponsiveValue(context,
                      mobileValue: MainAxisAlignment.spaceBetween,
                      desktopValue: MainAxisAlignment.center),
                  children: filteredRelations
                      .map((relation) => Expanded(
                            child: ImageButton(
                              height: getResponsiveSize(context,
                                  mobileSize: 60, desktopSize: 80),
                              buttonText: relation.title,
                              subText: relation.relationType,
                              onPressed: () {
                                final isMangaRelation = relation.type == 'MANGA';
                                final media = Media(
                                  id: relation.id.toString(),
                                  title: relation.title,
                                  poster: relation.poster,
                                  cover: relation.cover,
                                  type: relation.type,
                                  mediaType: isMangaRelation
                                      ? ItemType.manga
                                      : ItemType.anime,
                                  serviceType: ServicesType.anilist,
                                );

                                navigate(
                                  () => isMangaRelation
                                      ? MangaDetailsPage(
                                          media: media,
                                          tag: relation.id.toString(),
                                        )
                                      : AnimeDetailsPage(
                                          media: media,
                                          tag: relation.id.toString(),
                                        ),
                                );
                              },
                              backgroundImage: relation.cover.isNotEmpty
                                  ? relation.cover
                                  : relation.poster,
                              imageProportion: 0.5,
                          )))
                      .toList(),
                ),
              ],
            ));
  }

  Widget _buildCountdownCard(BuildContext context) {
    final colorScheme = context.colors;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: Get.isDarkMode
              ? [
                  colorScheme.primaryContainer.opaque(0.3),
                  colorScheme.primary.opaque(0.15),
                ]
              : [
                  colorScheme.surfaceContainer.opaque(0.6, iReallyMeanIt: true),
                  colorScheme.surfaceContainer,
                  colorScheme.surfaceContainer.opaque(0.6, iReallyMeanIt: true),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.primary.opaque(0.3, iReallyMeanIt: true),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: AnymeXText(context.l10n.episodeReleasesIn((data.nextAiringEpisode?.episode).toString()),
                  variant: TextVariant.bold,
                  size: 13,
                  color: colorScheme.onSurface.opaque(0.7),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnymeXText(countdown,
            size: getResponsiveSize(context, mobileSize: 18, desktopSize: 22),
            variant: TextVariant.bold,
            color: colorScheme.primary,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionContainer(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final colorScheme = context.colors;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.opaque(0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outline.opaque(0.2),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.opaque(0.15, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 24,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              AnymeXText(title,
                variant: TextVariant.bold,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _buildInfoCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget content,
  }) {
    final colorScheme = context.colors;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.opaque(0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outline.opaque(0.15, iReallyMeanIt: true),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colorScheme.primary.opaque(0.15, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              AnymeXText(title,
                variant: TextVariant.bold,
                size: 16,
              ),
            ],
          ),
          const SizedBox(height: 12),
          content,
        ],
      ),
    );
  }

  Widget _buildCollapsibleInfoCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget content,
    bool isInitiallyExpanded = false,
  }) {
    final colorScheme = context.colors;
    
    return _CollapsibleBox(
      isInitiallyExpanded: isInitiallyExpanded,
      header: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorScheme.primary.opaque(0.15, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          AnymeXText(title,
            variant: TextVariant.bold,
            size: 16,
          ),
        ],
      ),
      content: content,
      colorScheme: colorScheme,
    );
  }

  Widget _buildCollapsibleSectionContainer(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget child,
    bool isInitiallyExpanded = true,
  }) {
    final colorScheme = context.colors;

    return _CollapsibleBox(
      isInitiallyExpanded: isInitiallyExpanded,
      header: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.primary.opaque(0.15, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 24,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          AnymeXText(title,
            variant: TextVariant.bold,
            size: 20,
          ),
        ],
      ),
      content: child,
      colorScheme: colorScheme,
      padding: const EdgeInsets.all(24),
    );
  }

  Widget _buildStatsGrid(BuildContext context) {
    final colorScheme = context.colors;
    final ratingValue = (data.rating.isNotEmpty && data.rating != 'N/A' && data.rating != '?')
        ? '${data.rating}/10'
        : 'N/A';

    final stats = [
      {
        'label': 'Type',
        'value': data.type,
        'icon': Icons.video_library_outlined
      },
      {
        'label': 'Rating',
        'value': ratingValue,
        'icon': Icons.star_outline_rounded
      },
      {'label': 'Format', 'value': data.format, 'icon': Icons.style_outlined},
      {
        'label': 'Status',
        'value': data.status,
        'icon': Icons.radio_button_checked_outlined
      },
      {
        'label': context.l10n.popularity,
        'value': data.popularity,
        'icon': Icons.trending_up_rounded
      },
      {
        'label': 'Episodes',
        'value': data.totalEpisodes,
        'icon': Icons.movie_outlined
      },
      if (data.season != 'N/A' && data.season != '?' && data.season.isNotEmpty)
        {
          'label': 'Season',
          'value': data.season,
          'icon': Icons.calendar_today_outlined
        },
      {
        'label': 'Duration',
        'value': data.duration,
        'icon': Icons.timer_outlined
      },
      {
        'label': context.l10n.premiered,
        'value': data.premiered,
        'icon': Icons.event_outlined
      },
      if (data.studios?.isNotEmpty ?? false)
        {
          'label': context.l10n.studio,
          'value': data.studios?.first ?? '',
          'icon': Icons.business_outlined,
          'onTap': () async {
            final studioName = data.studios?.first ?? '';
            if (studioName.isEmpty) return;
            final studioId = await AnilistData.fetchStudioIdByName(studioName);
            if (studioId != null) {
              if (!context.mounted) return;
              showStudioDetailsSheet(
                context,
                studioId,
                studioName,
              );
            }
          },
        },
    ];

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      itemCount: stats.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 75,
      ),
      itemBuilder: (context, index) {
        final stat = stats[index];
        final onTap = stat['onTap'] as Function?;
        return GestureDetector(
          onTap: onTap != null ? () => onTap() : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: colorScheme.surface.opaque(0.4),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.primary.opaque(0.1),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      stat['icon'] as IconData,
                      size: 16,
                      color: colorScheme.primary.opaque(0.7),
                    ),
                    const SizedBox(width: 6),
                    AnymeXText(stat['label'].toString(),
                      variant: TextVariant.regular,
                      size: 11,
                      color: colorScheme.onSurface.opaque(0.6),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnymeXText(stat['value'].toString(),
                  variant: TextVariant.bold,
                  size: 15,
                  color: colorScheme.primary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CollapsibleBox extends StatefulWidget {
  final Widget header;
  final Widget content;
  final bool isInitiallyExpanded;
  final ColorScheme colorScheme;
  final EdgeInsetsGeometry padding;

  const _CollapsibleBox({
    required this.header,
    required this.content,
    required this.colorScheme,
    this.isInitiallyExpanded = false,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  State<_CollapsibleBox> createState() => _CollapsibleBoxState();
}

class _CollapsibleBoxState extends State<_CollapsibleBox> with SingleTickerProviderStateMixin {
  late bool isExpanded;
  late AnimationController _controller;
  late Animation<double> _iconTurns;

  @override
  void initState() {
    super.initState();
    isExpanded = widget.isInitiallyExpanded;
    _controller = AnimationController(duration: const Duration(milliseconds: 300), vsync: this);
    _iconTurns = Tween<double>(begin: 0.0, end: 0.5).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    if (isExpanded) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    setState(() {
      isExpanded = !isExpanded;
      if (isExpanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: Container(
        padding: widget.padding,
        decoration: BoxDecoration(
          color: widget.colorScheme.surfaceContainerHighest.opaque(0.35),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: widget.colorScheme.outline.opaque(0.15, iReallyMeanIt: true),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: widget.header),
                RotationTransition(
                  turns: _iconTurns,
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: widget.colorScheme.primary,
                  ),
                ),
              ],
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Column(
                children: [
                  const SizedBox(height: 20),
                  widget.content,
                ],
              ),
              crossFadeState: isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 300),
              sizeCurve: Curves.easeInOut,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipData {
  final String label;
  final VoidCallback? onTap;

  _ChipData({
    required this.label,
    this.onTap,
  });
}
