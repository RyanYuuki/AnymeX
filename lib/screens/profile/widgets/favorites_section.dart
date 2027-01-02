import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/widgets/media_characters_section.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/anime/studio_details_page.dart';
import 'package:anymex/screens/anime/widgets/character_staff_sheet.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/screens/profile/widgets/stats_overview_cards.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_chip.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';

class FavoritesSection extends StatelessWidget {
  static const double _firstSectionTopGap = 20;
  static const double _sectionGap = 14;
  static const double _headerToContentGap = 10;

  final Profile user;
  final bool needsPadding;

  const FavoritesSection({
    super.key,
    required this.user,
    this.needsPadding = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (user.favourites?.anime.isNotEmpty ?? false) ...[
          const SizedBox(height: _firstSectionTopGap),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: SectionHeader(
              title: context.l10n.favouriteAnime,
              icon: IconlyBold.video,
            ),
          ),
          const SizedBox(height: _headerToContentGap),
          _buildMediaFavCarousel(context, user.favourites!.anime, true),
        ],
        if (user.favourites?.manga.isNotEmpty ?? false) ...[
          const SizedBox(height: _sectionGap),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: SectionHeader(
              title: context.l10n.favouriteManga,
              icon: IconlyBold.document,
            ),
          ),
          const SizedBox(height: _headerToContentGap),
          _buildMediaFavCarousel(context, user.favourites!.manga, false),
        ],
        if (user.favourites?.characters.isNotEmpty ?? false) ...[
          const SizedBox(height: _sectionGap),
          _buildPersonCarousel(
            context,
            context.l10n.favouriteCharacters,
            <PersonItem>[
              for (final c in user.favourites!.characters)
                PersonItem(id: c.id, name: c.name, image: c.image),
            ],
            true,
          ),
        ],
        if (user.favourites?.staff.isNotEmpty ?? false) ...[
          const SizedBox(height: _sectionGap),
          _buildPersonCarousel(
            context,
            context.l10n.favouriteStaff,
            <PersonItem>[
              for (final s in user.favourites!.staff)
                PersonItem(id: s.id, name: s.name, image: s.image),
            ],
            false,
          ),
        ],
        if (user.favourites?.studios.isNotEmpty ?? false) ...[
          const SizedBox(height: _sectionGap),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: SectionHeader(
              title: context.l10n.favouriteStudios,
              icon: Icons.business_rounded,
            ),
          ),
          const SizedBox(height: _headerToContentGap),
          Padding(
            padding: needsPadding
                ? const EdgeInsets.symmetric(horizontal: 20.0)
                : EdgeInsets.zero,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: user.favourites!.studios
                  .map(
                    (studio) => AnymeXChip(
                      label: studio.name ?? '',
                      isSelected: false,
                      showCheck: false,
                      onSelected: (_) {
                        if (studio.id != null) {
                          showStudioDetailsSheet(
                            context,
                            int.parse(studio.id!),
                            studio.name ?? '',
                          );
                        }
                      },
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMediaFavCarousel(
    BuildContext context,
    List<FavouriteMedia> items,
    bool isAnime,
  ) {
    final mediaList = items
        .map(
          (item) => Media(
            id: item.id ?? '',
            title: item.title ?? '?',
            poster: item.cover ?? '',
            serviceType: ServicesType.anilist,
            mediaType: isAnime ? ItemType.anime : ItemType.manga,
          ),
        )
        .toList();

    return ReusableCarousel(
      data: mediaList,
      title: '',
      type: isAnime ? ItemType.anime : ItemType.manga,
      variant: DataVariant.regular,
      onItemTap: (item) {
        final media = item as Media;
        if (media.id.isEmpty) return;
        final mediaTag =
            'profile_fav_${isAnime ? 'anime' : 'manga'}_${media.id}';
        if (isAnime) {
          navigateWithAnimation(
              () => AnimeDetailsPage(media: media, tag: mediaTag));
        } else if (media.mediaType == ItemType.novel) {
          navigateWithAnimation(() => NovelDetailsPage(media: media));
        } else {
          navigateWithAnimation(
              () => MangaDetailsPage(media: media, tag: mediaTag));
        }
      },
    );
  }

  Widget _buildPersonCarousel(
    BuildContext context,
    String title,
    List<PersonItem> items,
    bool isCharacter,
  ) {
    return buildPeopleSection(
      context: context,
      title: title,
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return buildPeopleCard(
          context: context,
          name: item.name ?? context.l10n.unknown,
          subtitle: isCharacter ? context.l10n.characters : context.l10n.staff,
          imageUrl: item.image ?? '',
          onTap: () {
            if (item.id != null) {
              showCharacterStaffSheet(
                context,
                item: item,
                isCharacter: isCharacter,
              );
            }
          },
        );
      },
    );
  }
}

class PersonItem {
  final String? id;
  final String? name;
  final String? image;
  const PersonItem({this.id, this.name, this.image});
}
