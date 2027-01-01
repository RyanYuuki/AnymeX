import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/database/isar_models/custom_list.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final OfflineStorageController controller =
        Get.find<OfflineStorageController>();

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.libraryStatistics,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx) + 12.0,
            16.0,
            24.0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Anime Library Section
              AnymeXText(
                context.l10n.animeLibrary,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
              AnymeXText(
                context.l10n.mangaLibrary,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
              AnymeXText(
                context.l10n.novelLibrary,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
              AnymeXText(
                context.l10n.animeCustomLists,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
              AnymeXText(
                context.l10n.mangaCustomLists,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
              AnymeXText(
                context.l10n.novelCustomLists,
                variant: TextVariant.bold,
                size: 20,
              ),
              const SizedBox(height: 8),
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
      ),
    );
  }

  Widget _buildLibrarySection(
      BuildContext context, String title, List<OfflineMedia> library) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXText(
          title,
          variant: TextVariant.semiBold,
          size: 16,
        ),
        const SizedBox(height: 8),
        library.isEmpty
            ? AnymeXText(
                context.l10n.noItemsInThisLibrary,
                size: 14,
                color: context.colors.onSurfaceVariant,
              )
            : AnymeXSectionBuilder(
                children: library.map((media) {
                  return AnymeXTile(
                    title: media.name ?? context.l10n.unnamedMedia,
                    showChevron: false,
                    subtitleWidget: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(context.l10n.id(media.mediaId.toString())),
                        if (media.type != null)
                          AnymeXText(context.l10n.type(media.type.toString())),
                        if (media.genres != null && media.genres!.isNotEmpty)
                          AnymeXText('Genres: ${media.genres!.join(', ')}'),
                        AnymeXText(
                          'Episodes/Chapters: ${media.totalEpisodes ?? media.totalChapters ?? 'N/A'}',
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
      ],
    );
  }

  Widget _buildCustomListsSection(
    BuildContext context,
    List<CustomList> customLists,
    OfflineStorageController controller,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXText(
          context.l10n.totalLists((customLists.length).toString()),
          variant: TextVariant.semiBold,
          size: 16,
        ),
        const SizedBox(height: 8),
        customLists.isEmpty
            ? AnymeXText(
                context.l10n.noCustomListsAvailable,
                size: 14,
                color: context.colors.onSurfaceVariant,
              )
            : Column(
                children: customLists.map((customList) {
                  final listName = customList.listName ?? '';

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: StreamBuilder<CustomListData>(
                      stream: controller.watchCustomListData(
                          listName, ItemType.values[customList.mediaTypeIndex]),
                      builder: (context, snapshot) {
                        final listData = snapshot.data?.listData ?? [];

                        return AnymeXExpansionTile(
                          title: listName,
                          subtitle:
                              context.l10n.items(listData.length.toString()),
                          initialExpanded: false,
                          content: listData.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: AnymeXText(
                                    context.l10n.noMediaInThisList,
                                    color: context.colors.onSurfaceVariant,
                                  ),
                                )
                              : Column(
                                  children: listData.map((media) {
                                    return AnymeXTile(
                                      title: media.name ??
                                          context.l10n.unnamedMedia,
                                      subtitle: context.l10n
                                          .id(media.mediaId.toString()),
                                      showChevron: false,
                                    );
                                  }).toList(),
                                ),
                        );
                      },
                    ),
                  );
                }).toList(),
              ),
      ],
    );
  }
}
