import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/profile/widgets/stats_overview_cards.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';

class ServiceFavoritesSection extends StatefulWidget {
  final ServicesType serviceType;
  final Profile user;

  const ServiceFavoritesSection({
    super.key,
    required this.serviceType,
    required this.user,
  });

  @override
  State<ServiceFavoritesSection> createState() =>
      _ServiceFavoritesSectionState();
}

class _ServiceFavoritesSectionState extends State<ServiceFavoritesSection> {
  bool _loading = true;
  List<_FavCardItem> _items = [];
  List<Media> _mediaItems = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServiceFavoritesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceType != widget.serviceType ||
        oldWidget.user.id != widget.user.id) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final handler = Get.find<ServiceHandler>();
    final out = <_FavCardItem>[];
    final mediaOut = <Media>[];

    try {
      switch (widget.serviceType) {
        case ServicesType.kitsu:
          final uid = widget.user.id ?? handler.kitsuService.auth.userId;
          if (uid != null && uid.isNotEmpty) {
            final res = await handler.kitsuService.api
                .fetchUserFavorites(uid, limit: 20);
            final data = (res?['data'] as List<dynamic>?) ?? const [];
            final included = (res?['included'] as List<dynamic>?) ?? const [];
            final itemMap = <String, Map<String, dynamic>>{};
            for (final inc in included.whereType<Map<String, dynamic>>()) {
              final key = '${inc['type']}:${inc['id']}';
              itemMap[key] = inc;
            }
            for (final raw in data.whereType<Map<String, dynamic>>()) {
              final rel = raw['relationships']?['item']?['data']
                  as Map<String, dynamic>?;
              if (rel == null) continue;
              final relType = rel['type']?.toString() ?? '';
              final relId = rel['id']?.toString() ?? '';
              final target = itemMap['$relType:$relId'];
              final attrs =
                  (target?['attributes'] as Map<String, dynamic>?) ?? const {};
              final title = attrs['canonicalTitle']?.toString() ??
                  attrs['name']?.toString() ??
                  'Favorite';
              final img = attrs['posterImage']?['medium']?.toString() ??
                  attrs['image']?['original']?.toString();
              if (relId.isNotEmpty &&
                  (relType == 'anime' || relType == 'manga')) {
                mediaOut.add(
                  Media(
                    id: relId,
                    title: title,
                    poster: img ?? '',
                    serviceType: ServicesType.kitsu,
                    mediaType:
                        relType == 'manga' ? ItemType.manga : ItemType.anime,
                  ),
                );
              } else {
                out.add(_FavCardItem(title: title, imageUrl: img));
              }
            }
          }
          break;
        case ServicesType.trakt:
          final res = await Future.wait([
            handler.traktService.api
                .fetchUserFavorites('me', isMovie: true, limit: 12),
            handler.traktService.api
                .fetchUserFavorites('me', isMovie: false, limit: 12),
          ]);
          for (final raw in [...res[0], ...res[1]]) {
            final media = (raw['movie'] ?? raw['show']) as Map<String, dynamic>?;
            if (media == null) continue;
            final posters = media['images']?['poster'];
            String? img;
            if (posters is List && posters.isNotEmpty) {
              final first = posters.first.toString();
              img = first.startsWith('http') ? first : 'https://$first';
            }
            final ids = media['ids'] as Map<String, dynamic>?;
            final mediaId = ids?['trakt']?.toString() ?? '';
            final title = media['title']?.toString() ?? 'Favorite';
            if (mediaId.isNotEmpty) {
              mediaOut.add(
                Media(
                  id: mediaId,
                  title: title,
                  poster: img ?? '',
                  serviceType: ServicesType.trakt,
                  mediaType: ItemType.anime,
                ),
              );
            } else {
              out.add(_FavCardItem(title: title, imageUrl: img));
            }
          }
          break;
        case ServicesType.mangabaka:
          var stacks = await handler.mangabakaService.api.fetchMyStacksV2();
          if (stacks.isEmpty) {
            final username = widget.user.userName?.trim().isNotEmpty == true
                ? widget.user.userName!.trim()
                : (widget.user.name?.trim() ?? '');
            if (username.isNotEmpty) {
              stacks = await handler.mangabakaService.api
                  .fetchUserStacksV2(username);
            }
          }
          if (!mounted) return;
          for (final s in stacks) {
            final covers = s['covers'];
            String? img;
            if (covers is List && covers.isNotEmpty) {
              img = covers.first?.toString();
            }
            final count = (s['entry_count'] as num?)?.toInt() ?? 0;
            out.add(_FavCardItem(
              title: s['title']?.toString() ?? 'Stack',
              subtitle: context.l10n.serviceSeriesCount(count),
              imageUrl: img,
            ));
          }
          break;
        default:
          break;
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _items = out;
        _mediaItems = mediaOut;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || (_items.isEmpty && _mediaItems.isEmpty)) {
      return const SizedBox.shrink();
    }
    final colors = context.colors;
    final title = widget.serviceType == ServicesType.mangabaka
        ? context.l10n.serviceStacksTitle
        : context.l10n.serviceFavoritesTitle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SectionHeader(
            title: title,
            icon: IconlyLight.heart,
          ),
        ),
        const SizedBox(height: 10),
        if (_mediaItems.isNotEmpty)
          ReusableCarousel(
            data: _mediaItems,
            title: '',
            type: ItemType.anime,
            variant: DataVariant.regular,
            onItemTap: (_) {},
          ),
        if (_items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              height: 160,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final item = _items[i];
                  return SizedBox(
                    width: 104,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                          AnymeXContainer(
                            radius: 10,
                            clipBehavior: Clip.antiAlias,
                            child: AnymeXImage(
                              imageUrl: item.imageUrl!,
                              width: 104,
                              height: 120,
                              radius: 0,
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          AnymeXContainer(
                            width: 104,
                            height: 120,
                            radius: 10,
                            color: colors.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child:
                                const Icon(Icons.collections_bookmark_rounded),
                          ),
                        const SizedBox(height: 4),
                        AnymeXText(
                          item.title,
                          size: 11.5,
                          variant: TextVariant.semiBold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (item.subtitle != null)
                          AnymeXText(
                            item.subtitle!,
                            size: 10,
                            color: colors.onSurfaceVariant,
                            maxLines: 1,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _FavCardItem {
  final String title;
  final String? subtitle;
  final String? imageUrl;

  const _FavCardItem({
    required this.title,
    this.subtitle,
    this.imageUrl,
  });
}
