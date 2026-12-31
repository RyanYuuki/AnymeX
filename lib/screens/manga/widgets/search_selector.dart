import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image_button.dart';
import 'package:anymex/screens/search/search_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';

void searchTypeSheet(BuildContext context) {
  final isSimkl = serviceHandler.serviceType.value == ServicesType.simkl;
  if (isSimkl) {
    navigate(() => const SearchPage(
          searchTerm: '',
          isManga: false,
        ));
    return;
  }
  showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      builder: (context) {
        final button1Cover = (isSimkl
                    ? serviceHandler.simklService.trendingMovies
                    : serviceHandler.anilistService.trendingAnimes)
                .firstWhere((e) => e.cover != null)
                .cover ??
            '';
        final button2Cover = (isSimkl
                    ? serviceHandler.simklService.trendingSeries
                    : serviceHandler.anilistService.trendingMangas)
                .firstWhere((e) => e.cover != null)
                .cover ??
            '';
        return Container(
          padding: const EdgeInsets.all(10),
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.multiplyRadius()),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              AnymeXText(context.l10n.searchUpper,
                size: 20,
                variant: TextVariant.semiBold,
              ),
              const SizedBox(
                height: 10,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildSearchTile(context, "MANGA", button1Cover, false),
                  _buildSearchTile(context, "NOVEL", button2Cover, true),
                ],
              ),
              20.height()
            ],
          ),
        );
      });
}

void showMediaSearchPickerSheet(
  BuildContext context, {
  bool autoFocus = true,
}) {
  final isSimkl = serviceHandler.serviceType.value == ServicesType.simkl;
  final animeCover = (isSimkl
              ? serviceHandler.simklService.trendingMovies
              : serviceHandler.anilistService.trendingAnimes)
          .firstWhereOrNull((e) => e.cover != null)
          ?.cover ??
      '';
  final mangaCover = (isSimkl
              ? serviceHandler.simklService.trendingSeries
              : serviceHandler.anilistService.trendingMangas)
          .firstWhereOrNull((e) => e.cover != null)
          ?.cover ??
      '';
  final novelCover = mangaCover.isNotEmpty ? mangaCover : animeCover;

  showModalBottomSheet(
    context: context,
    backgroundColor: context.colors.surface,
    builder: (sheetContext) {
      final isDesktop = MediaQuery.sizeOf(sheetContext).width > 600;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnymeXText(
                sheetContext.l10n.searchUpper,
                size: 20,
                variant: TextVariant.semiBold,
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  const spacing = 10.0;
                  final tileWidth = ((constraints.maxWidth - (spacing * 2)) / 3)
                      .clamp(92.0, 220.0);
                  final tileHeight = isDesktop ? 84.0 : 70.0;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildSearchTypeTile(
                        buttonText: sheetContext.l10n.anime.toUpperCase(),
                        imageUrl: animeCover,
                        type: ItemType.anime,
                        width: tileWidth,
                        height: tileHeight,
                        autoFocus: autoFocus,
                      ),
                      const SizedBox(width: spacing),
                      _buildSearchTypeTile(
                        buttonText: sheetContext.l10n.manga.toUpperCase(),
                        imageUrl: mangaCover,
                        type: ItemType.manga,
                        width: tileWidth,
                        height: tileHeight,
                        autoFocus: autoFocus,
                      ),
                      const SizedBox(width: spacing),
                      _buildSearchTypeTile(
                        buttonText: sheetContext.l10n.novel.toUpperCase(),
                        imageUrl: novelCover,
                        type: ItemType.novel,
                        width: tileWidth,
                        height: tileHeight,
                        autoFocus: autoFocus,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

ImageButton _buildSearchTypeTile({
  required String buttonText,
  required String imageUrl,
  required ItemType type,
  required double width,
  required double height,
  required bool autoFocus,
}) {
  return ImageButton(
    width: width,
    height: height,
    buttonText: buttonText,
    backgroundImage: imageUrl,
    borderRadius: 16.multiplyRadius(),
    onPressed: () {
      Get.back();
      navigate(() => SearchPage(
            searchTerm: '',
            isManga: type == ItemType.manga,
            type: type,
            autoFocus: autoFocus,
          ));
    },
  );
}

ImageButton _buildSearchTile(
    BuildContext context, String buttonText, String imageUrl, bool isNovel) {
  final isDesktop = MediaQuery.sizeOf(context).width > 600;

  return _buildSearchTypeTile(
    buttonText: buttonText,
    imageUrl: imageUrl,
    type: isNovel ? ItemType.novel : ItemType.manga,
    width: isDesktop ? 300 : MediaQuery.sizeOf(context).width / 2 - 40,
    height: !isDesktop ? 70 : 90,
    autoFocus: false,
  );
}
