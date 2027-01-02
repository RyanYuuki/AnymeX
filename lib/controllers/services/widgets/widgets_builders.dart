import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/community/user_recommendations_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/big_carousel_gate.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/common/future_reusable_carousel.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/media_items/media_peek_popup.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/l10n/ui_labels.dart';
import 'package:anymex/utils/theme_extensions.dart';

Widget buildSection(String title, dynamic data,
    {DataVariant variant = DataVariant.regular,
    bool isLoading = false,
    ItemType type = ItemType.anime,
    Source? source}) {
  if (data is Stream) {
    return StreamBuilder(
      stream: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return buildLoader(title);
        }
        return ReusableCarousel(
          data: snapshot.data ?? [],
          title: title,
          type: type,
          variant: variant,
          isLoading: isLoading,
          source: source,
        );
      },
    );
  }
  return ReusableCarousel(
    data: data,
    title: title,
    type: type,
    variant: variant,
    isLoading: isLoading,
    source: source,
  );
}

Widget buildUnderratedSection(String title, List<CommunityMedia> data,
    {ItemType type = ItemType.anime, VoidCallback? onSeeAll}) {
  if (data.isEmpty) return const SizedBox.shrink();
  return _UnderratedCarousel(
    title: title,
    data: data,
    type: type,
    onSeeAll: onSeeAll,
  );
}

Widget buildLoader(String title) {
  return ReusableCarousel(
    data: const [],
    title: title,
    isLoading: true,
  );
}

Widget buildChip(String label) {
  final colors = Get.context?.colors ?? Get.theme.colorScheme;
  return AnymeXContainer(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 10),
    color: colors.primary,
    radius: 10,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: AnymeXText(
        label,
        variant: TextVariant.bold,
        color: colors.onPrimary,
        size: 14,
      ),
    ),
  );
}

Widget buildBigCarousel(List<Media> data, bool isManga, {CarouselType? type}) {
  return BigCarousel(
      data: data,
      carouselType:
          type ?? (isManga ? CarouselType.manga : CarouselType.anime));
}

Widget buildMangaSection(String title, List<Media> data,
    {bool isAnilist = false}) {
  return ReusableCarousel(
    data: data,
    title: title,
    type: ItemType.manga,
    variant: isAnilist ? DataVariant.anilist : DataVariant.regular,
  );
}

Widget buildUnderratedMangaSection(String title, List<CommunityMedia> data,
    {VoidCallback? onSeeAll}) {
  if (data.isEmpty) return const SizedBox.shrink();
  return _UnderratedCarousel(
    title: title,
    data: data,
    type: ItemType.manga,
    onSeeAll: onSeeAll,
  );
}

Widget buildFutureSection(
  String title,
  Future<List<dynamic>> future, {
  DataVariant variant = DataVariant.regular,
  ItemType type = ItemType.anime,
  Source? source,
  Widget? errorWidget,
  Widget? emptyWidget,
}) {
  return FutureReusableCarousel(
    future: future,
    title: title,
    variant: variant,
    type: type,
    source: source,
    errorWidget: errorWidget,
    emptyWidget: emptyWidget,
  );
}

class _UnderratedCarousel extends StatelessWidget {
  final String title;
  final List<CommunityMedia> data;
  final ItemType type;
  final VoidCallback? onSeeAll;

  const _UnderratedCarousel({
    required this.title,
    required this.data,
    required this.type,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (data.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20.0, right: 12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AnymeXText(
                  uiLabel(context.l10n, title),
                  variant: TextVariant.regular,
                  size: 17,
                  color: colors.primary,
                ),
                if (onSeeAll != null)
                  AnymexOnTap(
                    onTap: onSeeAll,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnymeXText(
                          context.l10n.homeSeeAll,
                          variant: TextVariant.regular,
                          size: 13,
                          color: colors.primary.opaque(0.7, iReallyMeanIt: true),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 13,
                          color: colors.primary.opaque(0.7, iReallyMeanIt: true),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Obx(() {
            final cardHeight = getCardHeight(
                settingsController.cardStyle, getPlatform(context));
            return SizedBox(
              height: cardHeight + 15,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 15, top: 5, bottom: 10),
                itemCount: data.length,
                itemBuilder: (context, index) {
                  final item = data[index];
                  return _UnderratedCard(
                    item: item,
                    type: type,
                  );
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _UnderratedCard extends StatelessWidget {
  final CommunityMedia item;
  final ItemType type;

  const _UnderratedCard({
    required this.item,
    required this.type,
  });

  String get _mediaType {
    final id = item.media.id;
    if (id.endsWith('*MOVIE')) return 'movie';
    if (id.endsWith('*SERIES')) return 'show';
    return type == ItemType.manga ? 'manga' : 'anime';
  }

  String get _mediaId {
    final id = item.media.id;
    if (id.contains('*')) return id.split('*').first;
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final carouselData = item.toCarouselData(isManga: type == ItemType.manga);
    final tag = 'underrated-${carouselData.id}';

    return AnymexOnTap(
      onTap: () => _navigateToDetails(context),
      onLongPress: () => _showPeekPopup(context),
      child: Stack(
        children: [
          MediaCardGate(
            itemData: carouselData,
            tag: tag,
            variant: DataVariant.underrated,
            type: type,
          ),
          if (item.author != null && item.author!.isNotEmpty)
            Positioned(
              top: 6,
              left: 6,
              child: _buildAuthorBadge(context),
            ),
        ],
      ),
    );
  }

  Widget _buildAuthorBadge(BuildContext context) {
    final colors = context.colors;
    final serviceHandler = Get.find<ServiceHandler>();
    final serviceType = serviceHandler.serviceType.value;
    final isAnilist = serviceType == ServicesType.anilist;
    final author = item.usernameFor(serviceType);
    final avatarUrl = item.avatarFor(serviceType);
    final hasAuthor = author != null && author.isNotEmpty;
    final isAdmin = item.isFirstReasonAdmin;

    final badge = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isAdmin ? 115 : 100),
      child: AnymeXContainer(
        padding: const EdgeInsets.only(
          left: 3,
          right: 10,
          top: 3,
          bottom: 3,
        ),
        margin: const EdgeInsets.only(left: 5),
        color: colors.secondaryContainer.opaque(0.85, iReallyMeanIt: true),
        radius: 50,
        border: Border.all(
          color: colors.outline.opaque(0.15, iReallyMeanIt: true),
          width: 1,
        ),
        shadow: BoxShadow(
          color: Colors.black.opaque(0.1, iReallyMeanIt: true),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnymeXDecoratedAvatar(
              avatarUrl: avatarUrl,
              size: 24,
            ),
            const SizedBox(width: 3),
            Flexible(
              child: AnymeXText(
                author ?? 'Unknown',
                maxLines: 1,
                autoResize: true,
                minFontSize: 6,
                overflow: TextOverflow.ellipsis,
                size: 10,
                color: colors.onSecondaryContainer,
                style: const TextStyle(letterSpacing: 0.2),
              ),
            ),
            if (isAdmin)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Icon(
                  Icons.verified_rounded,
                  size: 11,
                  color: colors.onSecondaryContainer,
                ),
              ),
          ],
        ),
      ),
    );

    if (!hasAuthor) return badge;

    final hasValidProfile = item.firstReason?.user != null;

    return AnymexOnTap(
      onTap: () => _navigateToAuthorProfile(context, isAnilist),
      onLongPress: hasValidProfile ? _navigateToUserRecs : null,
      child: badge,
    );
  }

  Future<void> _navigateToAuthorProfile(
      BuildContext context, bool isAnilist) async {
    navigateToAuthorProfile(item);
  }

  void _navigateToUserRecs() {
    final user = item.firstReason?.user;
    if (user != null) {
      navigate(() => UserRecommendationsPage(user: user));
    }
  }

  void _showPeekPopup(BuildContext context) {
    final serviceType = Get.find<ServiceHandler>().serviceType.value;
    MediaPeekPopup.show(
      context,
      item.media,
      type,
      'underrated-${item.media.id}',
      author: item.usernameFor(serviceType),
      avatarUrl: item.avatarFor(serviceType),
      reason: item.reason,
      anilistUserId: item.anilistUserId,
      malUserId: item.malUserId,
      anilistUsername: item.anilistUsername,
      malUsername: item.malUsername,
      simklUserId: item.simklUserId,
      simklUsername: item.simklUsername,
      voteMediaType: _mediaType,
      voteMediaId: _mediaId,
      reasons: item.reasons,
      rawJson: item.rawJson,
    );
  }

  void _navigateToDetails(BuildContext context) {
    final media = item.media;
    final tag = 'underrated-${media.id}';
    if (type == ItemType.novel) {
      navigateWithAnimation(() => NovelDetailsPage(media: media));
    } else if (type == ItemType.manga) {
      navigateWithAnimation(() => MangaDetailsPage(media: media, tag: tag));
    } else {
      navigateWithAnimation(() => AnimeDetailsPage(media: media, tag: tag));
    }
  }
}

/// Builds a vertical stack of [ReusableCarousel] widgets for enabled
/// anime/manga scoped Home custom or tag lists.
Widget buildScopedHomeListCarousels(
  BuildContext context, {
  required Map<String, bool> resolvedMap,
  required Map<String, List<TrackedMedia>> animeLists,
  required Map<String, List<TrackedMedia>> mangaLists,
  DataVariant variant = DataVariant.anilist,
}) {
  final enabledKeys = resolvedMap.entries
      .where((e) => e.value)
      .map((e) => e.key)
      .toList();
  if (enabledKeys.isEmpty) return const SizedBox.shrink();

  final active = <({
    bool isManga,
    String name,
    List<TrackedMedia> entries,
  })>[];
  final nameCounts = <String, int>{};

  for (final key in enabledKeys) {
    final parsed = Settings.parseAnilistCustomListKey(key);
    if (parsed == null) continue;
    final listMap = parsed.isManga ? mangaLists : animeLists;
    final entries = listMap[parsed.listName];
    if (entries == null || entries.isEmpty) continue;
    final lower = parsed.listName.trim().toLowerCase();
    nameCounts[lower] = (nameCounts[lower] ?? 0) + 1;
    active.add((
      isManga: parsed.isManga,
      name: parsed.listName,
      entries: entries,
    ));
  }

  if (active.isEmpty) return const SizedBox.shrink();

  return Column(
    children: active.map((entry) {
      final duplicate = (nameCounts[entry.name.trim().toLowerCase()] ?? 0) > 1;
      final typeLabel = entry.isManga ? context.l10n.manga : context.l10n.anime;
      final title = duplicate ? '${entry.name} ($typeLabel)' : entry.name;
      return ReusableCarousel(
        data: entry.entries,
        title: title,
        variant: variant,
        type: entry.isManga ? ItemType.manga : ItemType.anime,
      );
    }).toList(),
  );
}
