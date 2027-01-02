import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/screens/library/online/anime_list.dart';
import 'package:anymex/screens/library/online/manga_list.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

///
class ListStatusCard extends StatelessWidget {
  final String title;
  final List<TypeStat> statuses;
  final int userId;
  final String userName;
  final bool isAnime;

  const ListStatusCard({
    super.key,
    required this.title,
    required this.statuses,
    required this.userId,
    required this.userName,
    required this.isAnime,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop =
        getResponsiveValue(context, mobileValue: false, desktopValue: true);
    final order = ['CURRENT', 'COMPLETED', 'PAUSED', 'DROPPED', 'PLANNING'];

    final statusConfig = {
      'CURRENT': {
        'label': title == 'ANIME LIST' ? 'Watching' : 'Reading',
        'color': colors.primary,
      },
      'COMPLETED': {'label': 'Completed', 'color': colors.secondary},
      'PAUSED': {'label': 'On Hold', 'color': colors.tertiary},
      'DROPPED': {'label': 'Dropped', 'color': colors.error},
      'PLANNING': {'label': 'Planning', 'color': colors.onSurfaceVariant},
    };

    return AnymeXContainer(
      width: double.infinity,
      color: colors.surfaceContainerLow.opaque(0.35, iReallyMeanIt: true),
      radius: isDesktop ? 16 : 12,
      border: Border.all(
        color: colors.outlineVariant.opaque(0.3, iReallyMeanIt: true),
      ),
      padding: EdgeInsets.all(isDesktop ? 20 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXText(
            title,
            variant: TextVariant.bold,
            size: isDesktop ? 12 : 10.5,
            color: colors.onSurfaceVariant,
            style: const TextStyle(letterSpacing: 1.5),
          ),
          SizedBox(height: isDesktop ? 16 : 8),
          ...List.generate(order.length, (index) {
            final typeStr = order[index];
            final config = statusConfig[typeStr]!;
            final color = config['color'] as Color;
            final label = config['label'] as String;

            final match = statuses
                .where((s) => s.type.toUpperCase() == typeStr.toUpperCase())
                .toList();
            final count = match.isNotEmpty ? match.first.count : 0;

            final mappedTabForNav = typeStr == 'CURRENT'
                ? (isAnime ? 'WATCHING' : 'READING')
                : (typeStr == 'COMPLETED' && isAnime)
                    ? 'COMPLETED TV'
                    : typeStr;
            final canOpen = count > 0;

            return AnymexOnTap(
              onTap: canOpen
                  ? () async {
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) =>
                            const Center(child: AnymeXProgressIndicator()),
                      );

                      final auth = Get.find<AnilistAuth>();
                      final type = isAnime ? 'ANIME' : 'MANGA';
                      final lists = await auth.fetchUserMediaList(userId, type);

                      if (context.mounted) Navigator.pop(context);

                      final data = lists['All'] ?? [];
                      if (isAnime) {
                        navigate(() => AnimeList(
                              data: data,
                              title: context.l10n.anime,
                              initialTab: mappedTabForNav,
                              userName: userName,
                            ));
                      } else {
                        navigate(() => AnilistMangaList(
                              data: data,
                              title: context.l10n.manga,
                              initialTab: mappedTabForNav,
                              userName: userName,
                            ));
                      }
                    }
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: isDesktop ? 4.0 : 1.5),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        AnymeXText(
                          label,
                          size: isDesktop ? 14 : 12,
                          color: colors.onSurfaceVariant,
                        ),
                        AnymeXText(
                          count.toString(),
                          variant: TextVariant.bold,
                          size: isDesktop ? 15 : 13,
                          color:
                              count > 0 ? color : color.opaque(0.5, iReallyMeanIt: true),
                        ),
                      ],
                    ),
                    if (index < order.length - 1)
                      Divider(
                        height: isDesktop ? 24 : 14,
                        thickness: 0.5,
                        color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
