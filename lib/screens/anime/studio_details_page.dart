import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/media_items/media_item.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';

void showStudioDetailsSheet(
    BuildContext context, int studioId, String studioName,
    {bool initialOnlyOnList = false}) {
  Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black.opaque(0.5, iReallyMeanIt: true),
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) {
        return GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: false,
            body: GestureDetector(
              onTap: () {},
              child: Align(
                alignment: Alignment.bottomCenter,
                child: StudioDetailsSheetContent(
                  studioId: studioId,
                  studioName: studioName,
                  initialOnlyOnList: initialOnlyOnList,
                ),
              ),
            ),
          ),
        );
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
              .animate(CurvedAnimation(
                  parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        );
      },
    ),
  );
}

class StudioDetailsSheetContent extends StatefulWidget {
  final int studioId;
  final String studioName;
  final bool initialOnlyOnList;

  const StudioDetailsSheetContent({
    super.key,
    required this.studioId,
    required this.studioName,
    this.initialOnlyOnList = false,
  });

  @override
  State<StudioDetailsSheetContent> createState() =>
      _StudioDetailsSheetContentState();
}

class _StudioDetailsSheetContentState extends State<StudioDetailsSheetContent> {
  Map<String, List<Media>>? _yearMedia;
  int _favouritesCount = 0;
  bool _isLoading = true;
  late final RxBool showOnlyOnList;
  late RxBool isFav;
  final anilistAuth = Get.find<AnilistAuth>();

  @override
  void initState() {
    super.initState();
    showOnlyOnList = widget.initialOnlyOnList.obs;
    _initFavoriteStatus();
    _loadStudioData();
  }

  void _initFavoriteStatus() {
    final user = anilistAuth.profileData.value;
    if (user.favourites?.studios != null) {
      final isFavorited = user.favourites!.studios
          .any((s) => s.id == widget.studioId.toString());
      isFav = isFavorited.obs;
    } else {
      isFav = false.obs;
    }
  }

  Future<void> _loadStudioData() async {
    try {
      final data = await AnilistData.fetchStudioDetails(widget.studioId);
      if (mounted) {
        setState(() {
          _yearMedia = data.$1;
          _favouritesCount = data.$2;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.onSurface.opaque(0.2, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: AnymeXText(widget.studioName,
                          variant: TextVariant.bold,
                          size: 20,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          isMarquee: true,
                        ),
                      ),
                      Obx(() => GestureDetector(
                            onTap: () async {
                              if (!anilistAuth.isLoggedIn.value) {
                                snackBar(context.l10n.pleaseLoginToFavorite);
                                return;
                              }

                              bool previousState = isFav.value;
                              isFav.value = !previousState;

                              setState(() {
                                if (isFav.value) {
                                  _favouritesCount++;
                                } else {
                                  _favouritesCount--;
                                }
                              });

                              bool success = await anilistAuth.toggleFavorite(
                                  id: widget.studioId, type: "STUDIO");

                              if (!success) {
                                isFav.value = previousState;
                                setState(() {
                                  if (!isFav.value) {
                                    _favouritesCount--;
                                  } else {
                                    _favouritesCount++;
                                  }
                                });
                                snackBar(Get.context!.l10n.failedToUpdateAnilist);
                              } else {
                                snackBar(isFav.value
                                    ? context.l10n.addedToFavorites
                                    : context.l10n.removedFromFavorites);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                  color: isFav.value
                                      ? Colors.red.opaque(0.2, iReallyMeanIt: true)
                                      : theme.surfaceContainerHighest
                                          .opaque(0.5, iReallyMeanIt: true),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isFav.value
                                        ? Colors.red.opaque(0.5, iReallyMeanIt: true)
                                        : Colors.transparent,
                                    width: 1,
                                  )),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isFav.value
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: isFav.value
                                        ? Colors.red
                                        : theme.onSurface,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  AnymeXText("$_favouritesCount",
                                    size: 14,
                                    variant: TextVariant.bold,
                                    color: isFav.value
                                        ? Colors.red
                                        : theme.onSurface,
                                  ),
                                ],
                              ),
                            ),
                          )),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 20,
                  endIndent: 20,
                  color: theme.onSurface.opaque(0.1, iReallyMeanIt: true),
                ),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_yearMedia == null || _yearMedia!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(
                      child: AnymeXText(context.l10n.noMediaFoundForThisStudio,
                        variant: TextVariant.regular,
                        size: 16,
                        color: theme.onSurface.opaque(0.6, iReallyMeanIt: true),
                      ),
                    ),
                  )
                else
                  _buildMediaList(context),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMediaList(BuildContext context) {
    final theme = context.colors;

    return Obx(() {
      final Map<String, List<Media>> filteredYearMedia = {};

      for (final entry in _yearMedia!.entries) {
        final filteredList = showOnlyOnList.value
            ? entry.value.where((m) => m.userStatus != null).toList()
            : entry.value;

        if (filteredList.isNotEmpty) {
          filteredYearMedia[entry.key] = filteredList;
        }
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () {
                  if (!anilistAuth.isLoggedIn.value) {
                    snackBar(context.l10n.pleaseLoginToUseThisFilter);
                    return;
                  }
                  showOnlyOnList.value = !showOnlyOnList.value;
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: showOnlyOnList.value
                              ? theme.primary
                              : theme.onSurface.opaque(0.4, iReallyMeanIt: true),
                          width: 2,
                        ),
                        color: showOnlyOnList.value
                            ? theme.primary
                            : Colors.transparent,
                      ),
                      child: showOnlyOnList.value
                          ? Icon(Icons.check, size: 14, color: theme.onPrimary)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    AnymeXText(context.l10n.onMyList,
                      size: 14,
                      color: theme.onSurface.opaque(0.7, iReallyMeanIt: true),
                      variant: TextVariant.bold,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (filteredYearMedia.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                child: AnymeXText(showOnlyOnList.value
                      ? context.l10n.noMediaFoundOnYourList
                      : context.l10n.noMediaFound,
                  variant: TextVariant.semiBold,
                  color: theme.onSurface.opaque(0.5, iReallyMeanIt: true),
                ),
              ),
            )
          else
            ...filteredYearMedia.entries.map((entry) {
              final year = entry.key;
              final mediaList = entry.value;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                            child:
                                Divider(color: theme.primary.opaque(0.3, iReallyMeanIt: true))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: AnymeXText("$year (${mediaList.length})",
                            variant: TextVariant.bold,
                            size: 18,
                            color: theme.primary,
                          ),
                        ),
                        Expanded(
                            child:
                                Divider(color: theme.primary.opaque(0.3, iReallyMeanIt: true))),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Obx(() {
                      final isDesktop = getPlatform(context);
                      final cardHeight = getCardHeight(
                        settingsController.cardStyle,
                        isDesktop,
                      );
                      final cardWidth = isDesktop ? 150.0 : 112.0;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 15,
                        alignment: WrapAlignment.start,
                        children: mediaList.map((media) {
                          return SizedBox(
                            width: cardWidth,
                            height: cardHeight,
                            child: GridAnimeCard(
                              data: media,
                              isManga: false,
                              variant: CardVariant.search,
                              tagPrefix: 'studio',
                            ),
                          );
                        }).toList(),
                      );
                    }),
                  ),
                  const SizedBox(height: 30),
                ],
              );
            }),
        ],
      );
    });
  }
}
