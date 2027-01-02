import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/database/isar_models/custom_list.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/utils/theme_extensions.dart';

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final OfflineStorageController controller =
        Get.find<OfflineStorageController>();

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.libraryStatistics,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            16, AnymeXHeaderScope.of(context), 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Anime Library Section
            _sectionTitle(context, context.l10n.animeLibrary),
            StreamBuilder<List<OfflineMedia>>(
              stream: controller.watchAnimeLibrary(),
              builder: (context, snapshot) {
                final library = snapshot.data ?? [];
                return _buildLibrarySection(
                  context,
                  context.l10n.animeCountLabel(library.length),
                  library,
                );
              },
            ),
            const SizedBox(height: 24),

            // Manga Library Section
            _sectionTitle(context, context.l10n.mangaLibrary),
            StreamBuilder<List<OfflineMedia>>(
              stream: controller.watchMangaLibrary(),
              builder: (context, snapshot) {
                final library = snapshot.data ?? [];
                return _buildLibrarySection(
                  context,
                  context.l10n.mangaCountLabel(library.length),
                  library,
                );
              },
            ),
            const SizedBox(height: 24),

            // Novel Library Section
            _sectionTitle(context, context.l10n.novelLibrary),
            StreamBuilder<List<OfflineMedia>>(
              stream: controller.watchNovelLibrary(),
              builder: (context, snapshot) {
                final library = snapshot.data ?? [];
                return _buildLibrarySection(
                  context,
                  context.l10n.novelCountLabel(library.length),
                  library,
                );
              },
            ),
            const SizedBox(height: 24),

            // Anime Custom Lists Section
            _sectionTitle(context, context.l10n.animeCustomLists),
            StreamBuilder<List<CustomList>>(
              stream: controller.watchCustomLists(ItemType.anime),
              builder: (context, snapshot) {
                final lists = snapshot.data
                        ?.where((l) =>
                            l.mediaTypeIndex == ItemType.anime.index &&
                            !controller.isCustomListHidden(
                                l.listName, l.mediaTypeIndex))
                        .toList() ??
                    [];
                return _buildCustomListsSection(context, lists, controller);
              },
            ),
            const SizedBox(height: 24),

            // Manga Custom Lists Section
            _sectionTitle(context, context.l10n.mangaCustomLists),
            StreamBuilder<List<CustomList>>(
              stream: controller.watchCustomLists(ItemType.manga),
              builder: (context, snapshot) {
                final lists = snapshot.data
                        ?.where((l) =>
                            l.mediaTypeIndex == ItemType.manga.index &&
                            !controller.isCustomListHidden(
                                l.listName, l.mediaTypeIndex))
                        .toList() ??
                    [];
                return _buildCustomListsSection(context, lists, controller);
              },
            ),
            const SizedBox(height: 24),

            // Novel Custom Lists Section
            _sectionTitle(context, context.l10n.novelCustomLists),
            StreamBuilder<List<CustomList>>(
              stream: controller.watchCustomLists(ItemType.novel),
              builder: (context, snapshot) {
                final lists = snapshot.data
                        ?.where((l) =>
                            l.mediaTypeIndex == ItemType.novel.index &&
                            !controller.isCustomListHidden(
                                l.listName, l.mediaTypeIndex))
                        .toList() ??
                    [];
                return _buildCustomListsSection(context, lists, controller);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnymeXText(
        title,
        variant: TextVariant.bold,
        size: 18,
        color: context.colors.onSurface,
      ),
    );
  }

  Widget _buildLibrarySection(
      BuildContext context, String title, List<OfflineMedia> library) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXText(
          title,
          variant: TextVariant.semiBold,
          size: 14,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        if (library.isEmpty)
          AnymeXText(
            context.l10n.noItemsInThisLibrary,
            size: 13,
            color: colors.onSurfaceVariant.withOpacity(0.7),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainer.opaque(0.4, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colors.outline.opaque(0.08, iReallyMeanIt: true),
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: library.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                thickness: 0.6,
                color: colors.outline.opaque(0.08, iReallyMeanIt: true),
              ),
              itemBuilder: (context, index) {
                final media = library[index];
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnymeXText(
                        media.name ?? context.l10n.unnamedMedia,
                        variant: TextVariant.semiBold,
                      ),
                      const SizedBox(height: 2),
                      AnymeXText(
                        context.l10n.id(media.mediaId.toString()),
                        size: 12,
                        color: colors.onSurfaceVariant,
                      ),
                      if (media.type != null)
                        AnymeXText(
                          context.l10n.type(media.type.toString()),
                          size: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      if (media.genres != null && media.genres!.isNotEmpty)
                        AnymeXText(
                          'Genres: ${media.genres!.join(', ')}',
                          size: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      AnymeXText(
                        'Episodes/Chapters: ${media.totalEpisodes ?? media.totalChapters ?? 'N/A'}',
                        size: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildCustomListsSection(
    BuildContext context,
    List<CustomList> customLists,
    OfflineStorageController controller,
  ) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXText(
          context.l10n.totalLists(customLists.length.toString()),
          variant: TextVariant.semiBold,
          size: 14,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        if (customLists.isEmpty)
          AnymeXText(
            context.l10n.noCustomListsAvailable,
            size: 13,
            color: colors.onSurfaceVariant.withOpacity(0.7),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainer.opaque(0.4, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colors.outline.opaque(0.08, iReallyMeanIt: true),
              ),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: customLists.length,
              itemBuilder: (context, index) {
                final customList = customLists[index];
                final listName = customList.listName ?? '';

                return StreamBuilder<CustomListData>(
                  stream: controller.watchCustomListData(
                      listName, ItemType.values[customList.mediaTypeIndex]),
                  builder: (context, snapshot) {
                    final listData = snapshot.data?.listData ?? [];

                    return ExpansionTile(
                      title: AnymeXText(listName),
                      subtitle: AnymeXText(
                        context.l10n.items(listData.length.toString()),
                        size: 12,
                        color: colors.onSurfaceVariant,
                      ),
                      children: listData.isEmpty
                          ? [
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: AnymeXText(
                                    context.l10n.noMediaInThisList),
                              )
                            ]
                          : listData.map((media) {
                              return ListTile(
                                title: AnymeXText(
                                    media.name ?? context.l10n.unnamedMedia),
                                subtitle: AnymeXText(
                                  context.l10n.id(media.mediaId.toString()),
                                  size: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              );
                            }).toList(),
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}