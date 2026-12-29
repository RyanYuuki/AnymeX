import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Media/character.dart';
import 'package:anymex/models/Media/staff.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex/widgets/common/marquee_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_fullscreen_image_viewer.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/widgets/media_items/media_peek_popup.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/widgets/common/translatable_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:anymex/models/Media/voice_actor.dart';

import 'package:anymex/utils/logger.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';

import 'package:url_launcher/url_launcher.dart';

void showCharacterStaffSheet(BuildContext context,
    {required dynamic item, bool isCharacter = true, String? heroTag}) {
  AnymeXSheet.custom(
    CharacterStaffSheetContent(
      item: item,
      isCharacter: isCharacter,
      heroTag: heroTag,
    ),
    context,
    showDragHandle: true,
    borderRadius: 32.0,
  );
}

class CharacterStaffSheetContent extends StatefulWidget {
  final dynamic item;
  final bool isCharacter;
  final String? heroTag;

  const CharacterStaffSheetContent(
      {super.key, required this.item, this.isCharacter = true, this.heroTag});

  @override
  State<CharacterStaffSheetContent> createState() =>
      _CharacterStaffSheetContentState();
}

class _CharacterStaffSheetContentState
    extends State<CharacterStaffSheetContent> {
  late RxBool isFav;
  final RxBool showOnlyOnList = false.obs;
  final RxBool isExpanded = false.obs;
  late Future<dynamic> _detailsFuture;
  final anilistAuth = Get.find<AnilistAuth>();
  final anilistData = Get.find<AnilistData>();

  @override
  void initState() {
    super.initState();
   
    try {
      if (widget.item != null) {
        dynamic item = widget.item;
        bool? initialFav;
        try {
          initialFav = item.isFavourite;
        } catch (e) {
          initialFav = false;
        }
        isFav = (initialFav ?? false).obs;
      } else {
        isFav = false.obs;
      }
    } catch (e) {
      Logger.i("Error initializing isFav: $e");
      isFav = false.obs;
    }

    _detailsFuture = widget.isCharacter
        ? anilistData.getCharacterDetails(widget.item.id.toString())
        : anilistData.getStaffDetails(widget.item.id.toString());
    
   
    _detailsFuture.then((data) {
      if (mounted && data != null) {
        bool? remoteFav = data.isFavourite;
        
       
        bool initialFav = false;
        try {
          initialFav = widget.item.isFavourite ?? false;
        } catch (_) {}

       
        if (isFav.value == initialFav && remoteFav != null) {
          isFav.value = remoteFav;
        }
      }
    }).catchError((e) {
      Logger.i("Error loading details future: $e");
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: FutureBuilder(
        future: _detailsFuture,
        initialData: widget.item,
            builder: (context, snapshot) {
              final dynamic fullItem = snapshot.data;
              if (snapshot.connectionState == ConnectionState.done &&
                  fullItem == null) {
                return Center(child: AnymeXText(context.l10n.failedToLoadDetails));
              }

              final isLoading =
                  snapshot.connectionState == ConnectionState.waiting;

              String? initialDescription;
              try {
                initialDescription = (widget.item as dynamic).description;
              } catch (_) {}

              String? description = initialDescription;
              if (fullItem is Character || fullItem is Staff) {
                description =
                    (fullItem as dynamic).description ?? initialDescription;
              }

              List<Media> initialMedia = [];
              try {
                initialMedia = (widget.item as dynamic).media ?? [];
              } catch (_) {}

              List<Media> mediaList = initialMedia;
              if (fullItem is Character || fullItem is Staff) {
                final val = (fullItem as dynamic).media;
                if (val != null) mediaList = val;
              }

              final List<VoiceActor> voiceActors =
                  (fullItem is Character) ? fullItem.voiceActors : [];
              final List<Character> rawVoicedCharacters =
                  (!widget.isCharacter &&
                          fullItem is Staff &&
                          fullItem.characters != null)
                      ? fullItem.characters!
                      : [];

              final Set<String> seenCharacterIds = {};
              final List<Character> voicedCharacters = [];
              for (var char in rawVoicedCharacters) {
                if (char.id != null && !seenCharacterIds.contains(char.id)) {
                  seenCharacterIds.add(char.id!);
                  voicedCharacters.add(char);
                }
              }

              String sanitizedDesc =
                  (description ?? context.l10n.noInformationAvailable)
                      .replaceAll('<br>', '\n')
                      .replaceAll('<br/>', '\n')
                      .replaceAll('<i>', '*')
                      .replaceAll('</i>', '*')
                      .replaceAll('<b>', '**')
                      .replaceAll('</b>', '**');

              sanitizedDesc = sanitizedDesc.replaceAll('\n', '\n\n');

              final fullDescription = sanitizedDesc;

              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () {
                              if (widget.item.image != null &&
                                  widget.item.image!.isNotEmpty) {
                                final tag =
                                    widget.heroTag ?? widget.item.id.toString();
                                Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute(
                                    builder: (_) => AnymeXFullscreenImageViewer(
                                      imageUrl: widget.item.image!,
                                      tag: tag,
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Hero(
                              tag: widget.heroTag ?? widget.item.id.toString(),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: theme.outlineVariant
                                        .opaque(0.25, iReallyMeanIt: true),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black
                                          .opaque(0.28, iReallyMeanIt: true),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(19),
                                  child: AnymeXImage(
                                    imageUrl: widget.item.image ?? '',
                                    width: 116,
                                    height: 168,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnymeXText(
                                  widget.item.name ?? 'Unknown',
                                  size: 20,
                                  variant: TextVariant.bold,
                                  maxLines: 2,
                                ),
                                Builder(builder: (context) {
                                  String? nativeName;
                                  if (fullItem is Character ||
                                      fullItem is Staff) {
                                    nativeName =
                                        (fullItem as dynamic).nativeName;
                                  }
                                  if (nativeName == null ||
                                      nativeName.trim().isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: AnymeXText(
                                      nativeName,
                                      size: 13.5,
                                      color: theme.onSurfaceVariant,
                                      variant: TextVariant.semiBold,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }),
                                Builder(builder: (context) {
                                  List<String>? occupations;
                                  try {
                                    occupations =
                                        (fullItem?.primaryOccupations ??
                                                (widget.item as dynamic)
                                                    .primaryOccupations)
                                            ?.cast<String>();
                                  } catch (_) {}
                                  if (widget.isCharacter ||
                                      occupations == null ||
                                      occupations.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final occ in occupations.take(3))
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: theme.primaryContainer
                                                  .opaque(0.55,
                                                      iReallyMeanIt: true),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: AnymeXText(
                                              occ,
                                              size: 11,
                                              variant: TextVariant.semiBold,
                                              color: theme.onPrimaryContainer,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Obx(() {
                                      final favActive = isFav.value;
                                      final favCount = () {
                                        if (fullItem is Character ||
                                            fullItem is Staff) {
                                          return (fullItem as dynamic)
                                              .favourites;
                                        }
                                        try {
                                          return (widget.item as dynamic)
                                              .favourites;
                                        } catch (_) {
                                          return 0;
                                        }
                                      }() ??
                                          0;
                                      return Material(
                                        color: favActive
                                            ? theme.tertiary
                                            : theme.surfaceContainerHighest
                                                .opaque(0.5,
                                                    iReallyMeanIt: true),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: () async {
                                            if (!anilistAuth.isLoggedIn.value) {
                                              snackBar(context
                                                  .l10n.pleaseLoginToFavorite);
                                              return;
                                            }
                                            final previousState = isFav.value;
                                            isFav.value = !previousState;
                                            final success = await anilistAuth
                                                .toggleFavorite(
                                                    id: int.parse(widget
                                                        .item.id
                                                        .toString()),
                                                    type: widget.isCharacter
                                                        ? "CHARACTER"
                                                        : "STAFF");
                                            if (!success) {
                                              isFav.value = previousState;
                                              snackBar(Get.context!.l10n
                                                  .failedToUpdateAnilist);
                                            } else {
                                              snackBar(isFav.value
                                                  ? Get.context!.l10n
                                                      .addedToFavorites
                                                  : Get.context!.l10n
                                                      .removedFromFavorites);
                                            }
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 9),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  favActive
                                                      ? Icons.favorite_rounded
                                                      : Icons
                                                          .favorite_border_rounded,
                                                  color: favActive
                                                      ? theme.onTertiary
                                                      : theme.onSurface,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 7),
                                                AnymeXText(
                                                  '$favCount',
                                                  size: 13,
                                                  variant: TextVariant.bold,
                                                  color: favActive
                                                      ? theme.onTertiary
                                                      : theme.onSurface,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                    const SizedBox(width: 8),
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () async {
                                          final type = widget.isCharacter
                                              ? 'character'
                                              : 'staff';
                                          final url =
                                              'https://anilist.co/$type/${widget.item.id}';
                                          if (GetPlatform.isDesktop) {
                                            await Clipboard.setData(
                                                ClipboardData(text: url));
                                            snackBar(
                                                Get.context!.l10n
                                                    .linkCopiedToClipboard,
                                                duration: 2000);
                                          } else {
                                            Share.share(url);
                                          }
                                        },
                                        child: M3EShapeContainer(
                                          kind: M3EShapeKind.cookie9Sided,
                                          width: 40,
                                          height: 40,
                                          color: theme.surfaceContainerHighest
                                              .opaque(0.55,
                                                  iReallyMeanIt: true),
                                          child: Center(
                                            child: Icon(
                                              Icons.share_rounded,
                                              size: 18,
                                              color: theme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: AnymeXProgressIndicator()),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: theme.surfaceContainerHigh
                                    .opaque(0.45, iReallyMeanIt: true),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: theme.outlineVariant
                                      .opaque(0.18, iReallyMeanIt: true),
                                  width: 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                            if (widget.isCharacter &&
                                fullItem is Character) ...[
                              _buildBioRow(context.l10n.gender, fullItem.gender),
                              _buildBioRow(context.l10n.age, fullItem.age),
                              _buildBioRow(context.l10n.birthday, fullItem.dateOfBirth),
                              _buildBioRow(context.l10n.bloodType, fullItem.bloodType),
                            ],
                            if (!widget.isCharacter && fullItem is Staff) ...[
                              _buildBioRow(context.l10n.birth, fullItem.dateOfBirth),
                              _buildBioRow(context.l10n.age, fullItem.age?.toString()),
                              _buildBioRow(context.l10n.gender, fullItem.gender),
                              _buildBioRow(
                                  context.l10n.yearsActive, fullItem.yearsActive),
                              _buildBioRow(context.l10n.hometown, fullItem.homeTown),
                              _buildBioRow(context.l10n.bloodType, fullItem.bloodType),
                              Builder(builder: (context) {
                                if (fullItem.bloodType != null) {
                                  return const SizedBox.shrink();
                                }

                                String? bloodType;
                                final RegExp bloodRegex = RegExp(
                                    r"(?:\*\*|__)?Blood Type:?(?:\*\*|__)?\s*([ABO]{1,2})",
                                    caseSensitive: false);
                                final match =
                                    bloodRegex.firstMatch(description ?? "");
                                if (match != null) {
                                  bloodType = match.group(1);
                                }

                                if (bloodType != null) {
                                  return _buildBioRow(
                                      context.l10n.bloodType, bloodType.toUpperCase());
                                }
                                return const SizedBox.shrink();
                              }),
                            ],
                            if (widget.isCharacter &&
                                (fullItem as Character).bloodType == null)
                              Builder(builder: (context) {
                                String? bloodType;
                                final RegExp bloodRegex = RegExp(
                                    r"(?:\*\*|__)?Blood Type:?(?:\*\*|__)?\s*([ABO]{1,2})",
                                    caseSensitive: false);
                                final match =
                                    bloodRegex.firstMatch(description ?? "");
                                if (match != null) {
                                  bloodType = match.group(1);
                                }

                                if (bloodType != null) {
                                  return _buildBioRow(
                                      context.l10n.bloodType, bloodType.toUpperCase());
                                }
                                return const SizedBox.shrink();
                              }),
                            Builder(builder: (context) {
                              String? height;
                              final RegExp heightRegex = RegExp(
                                  r"(?:\*\*|__)?Height:?(?:\*\*|__)?\s*(.+?)(\n|$)",
                                  caseSensitive: false);
                              final match =
                                  heightRegex.firstMatch(description ?? "");
                              if (match != null) {
                                height = match.group(1)?.trim();
                              }

                              if (height != null) {
                                return _buildBioRow(context.l10n.height, height);
                              }
                              return const SizedBox.shrink();
                            }),
                            Builder(builder: (context) {
                              final List<String> knownKeys = [
                                "Occupation",
                                "Affiliation",
                                "Grade",
                                "Species",
                                "Status",
                                "Abilities",
                                "Level",
                                "Family",
                                "Cursed Technique",
                                "Weapon",
                                "Bounty",
                                "Devil Fruit",
                                "Nen Type",
                                "Quirk",
                                "Stand",
                                "Guild"
                              ];

                              List<Widget> extractedRows = [];
                              String tempDesc = fullDescription;

                              for (String key in knownKeys) {
                                final RegExp keyRegex = RegExp(
                                    r"(?:^|\n)(?:\*\*|__)?(" +
                                        RegExp.escape(key) +
                                        r"):(?:\*\*|__)?[\t ]*(.+?)(\n|$)",
                                    caseSensitive: false);
                                final match = keyRegex.firstMatch(tempDesc);

                                if (match != null) {
                                  String value = match.group(2)?.trim() ?? "";

                                  bool isValueAnotherKey = knownKeys.any((k) =>
                                      value.startsWith("__$k") ||
                                      value.startsWith("**$k"));

                                  if (value.isNotEmpty && !isValueAnotherKey) {
                                    final label = switch (key) {
                                      "Affiliation" => context.l10n.affiliation,
                                      "Grade" => context.l10n.grade,
                                      "Species" => context.l10n.species,
                                      "Abilities" => context.l10n.abilities,
                                      "Level" => context.l10n.level,
                                      "Family" => context.l10n.family,
                                      "Cursed Technique" =>
                                        context.l10n.cursedTechnique,
                                      "Weapon" => context.l10n.weapon,
                                      "Bounty" => context.l10n.bounty,
                                      "Devil Fruit" => context.l10n.devilFruit,
                                      "Nen Type" => context.l10n.nenType,
                                      "Quirk" => context.l10n.quirk,
                                      "Stand" => context.l10n.stand,
                                      "Guild" => context.l10n.guild,
                                      _ => key,
                                    };
                                    extractedRows.add(_buildBioRow(label, value));
                                  }
                                }
                              }

                              return Column(children: extractedRows);
                            }),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            StatefulBuilder(builder: (context, setState) {
                              String displayDesc = fullDescription;

                              final RegExp heightLineRegex = RegExp(
                                  r"(?:^|\n)(?:\*\*|__)?Height:?(?:\*\*|__)?[\t ]*.*(\n|$)",
                                  caseSensitive: false);
                              displayDesc = displayDesc
                                  .replaceAll(heightLineRegex, "\n")
                                  .trim();

                              final RegExp bloodLineRegex = RegExp(
                                  r"(?:^|\n)(?:\*\*|__)?Blood Type:?(?:\*\*|__)?[\t ]*.*(\n|$)",
                                  caseSensitive: false);
                              displayDesc = displayDesc
                                  .replaceAll(bloodLineRegex, "\n")
                                  .trim();

                              final List<String> knownKeys = [
                                "Occupation",
                                "Affiliation",
                                "Grade",
                                "Species",
                                "Status",
                                "Abilities",
                                "Level",
                                "Family",
                                "Cursed Technique",
                                "Weapon",
                                "Bounty",
                                "Devil Fruit",
                                "Nen Type",
                                "Quirk",
                                "Stand",
                                "Guild"
                              ];
                              for (String key in knownKeys) {
                                final RegExp keyRegex = RegExp(
                                    r"(?:^|\n)(?:\*\*|__)?(" +
                                        RegExp.escape(key) +
                                        r"):(?:\*\*|__)?[\t ]*.+?(\n|$)",
                                    caseSensitive: false);
                                displayDesc = displayDesc
                                    .replaceAll(keyRegex, "\n")
                                    .trim();
                              }

                              final RegExp separatorRegex =
                                  RegExp(r"\n\s*[-_]{2,}\s*\n");
                              displayDesc = displayDesc
                                  .replaceAll(separatorRegex, "\n\n")
                                  .trim();

                              return Column(
                                children: [
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOutCubic,
                                    child: isExpanded.value
                                        ? Container(
                                            width: double.infinity,
                                            margin: const EdgeInsets.only(
                                                bottom: 10),
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: theme.surfaceContainerHigh
                                                  .opaque(0.35,
                                                      iReallyMeanIt: true),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: theme.outlineVariant
                                                    .opaque(0.15,
                                                        iReallyMeanIt: true),
                                              ),
                                            ),
                                            child: TranslatableSynopsis(
                                              text: displayDesc,
                                              autoTranslate: TranslationService
                                                  .autoTranslateCharacterBio,
                                              contentBuilder: (ctx, text) =>
                                                  _buildDescriptionWithSpoilers(
                                                text,
                                                theme,
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  Center(
                                    child: Material(
                                      color: theme.surfaceContainerHighest
                                          .opaque(0.45, iReallyMeanIt: true),
                                      borderRadius: BorderRadius.circular(999),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: () {
                                          setState(() {
                                            isExpanded.value =
                                                !isExpanded.value;
                                          });
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 6),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                isExpanded.value
                                                    ? Icons.keyboard_arrow_up_rounded
                                                    : Icons.keyboard_arrow_down_rounded,
                                                color: theme.primary,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 4),
                                              AnymeXText(
                                                isExpanded.value
                                                    ? context.l10n.showLess
                                                    : context.l10n.readMore,
                                                size: 12,
                                                variant: TextVariant.semiBold,
                                                color: theme.primary,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }),
                            const SizedBox(height: 16),
                            if (widget.isCharacter &&
                                voiceActors.isNotEmpty) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: AnymeXText(
                                  context.l10n.voiceActors,
                                  variant: TextVariant.bold,
                                  size: 16,
                                  color: theme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildExpressiveCarousel(
                                children: [
                                  for (final actor in voiceActors)
                                    _buildExpressiveSheetCard(
                                      theme: theme,
                                      imageUrl: actor.image ?? '',
                                      title: actor.name ?? 'Unknown',
                                      topRightPill: actor.language,
                                      bottomRightIcon: Icons.mic_rounded,
                                      onTap: () => showCharacterStaffSheet(
                                        context,
                                        item: actor,
                                        isCharacter: false,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (voicedCharacters.isNotEmpty) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: AnymeXText(
                                  context.l10n.voicedCharacters,
                                  variant: TextVariant.bold,
                                  size: 16,
                                  color: theme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildExpressiveCarousel(
                                children: [
                                  for (final character in voicedCharacters)
                                    _buildExpressiveSheetCard(
                                      theme: theme,
                                      imageUrl: character.image ?? '',
                                      title: character.name ?? '?',
                                      bottomLeftPill:
                                          character.media?.firstOrNull?.title ??
                                              character.role,
                                      bottomRightIcon: Icons.person_rounded,
                                      onTap: () => showCharacterStaffSheet(
                                        context,
                                        item: character,
                                        isCharacter: true,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (mediaList.isNotEmpty) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    AnymeXText(widget.isCharacter
                                          ? context.l10n.appearsIn
                                          : context.l10n.worksAndRoles,
                                      variant: TextVariant.bold,
                                      size: 16,
                                    ),
                                    Obx(() {
                                      final active = showOnlyOnList.value;
                                      return Material(
                                        color: active
                                            ? theme.primary
                                            : theme.surfaceContainerHighest
                                                .opaque(0.45,
                                                    iReallyMeanIt: true),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: () {
                                            if (!anilistAuth.isLoggedIn.value) {
                                              snackBar(context.l10n
                                                  .pleaseLoginToUseThisFilter);
                                              return;
                                            }
                                            showOnlyOnList.value =
                                                !showOnlyOnList.value;
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 6),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  active
                                                      ? Icons
                                                          .check_circle_rounded
                                                      : Icons
                                                          .filter_list_rounded,
                                                  size: 15,
                                                  color: active
                                                      ? theme.onPrimary
                                                      : theme.onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 6),
                                                AnymeXText(
                                                  context.l10n.onMyList,
                                                  size: 12,
                                                  color: active
                                                      ? theme.onPrimary
                                                      : theme.onSurfaceVariant,
                                                  variant: TextVariant.semiBold,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Obx(() {
                                final filteredList = showOnlyOnList.value
                                    ? mediaList
                                        .where((m) => m.userStatus != null)
                                        .toList()
                                    : mediaList;

                                if (filteredList.isEmpty) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 20),
                                    child: Center(
                                      child: AnymeXText(showOnlyOnList.value
                                            ? context.l10n.noMediaFoundOnYourList
                                            : context.l10n.noMediaFound,
                                        variant: TextVariant.semiBold,
                                        color: theme.onSurface.withOpacity(0.5),
                                      ),
                                    ),
                                  );
                                }

                                final Map<int, List<Media>> groupedMedia = {};
                                final List<Media> unknownYearMedia = [];

                                for (var item in filteredList) {
                                  if (item.seasonYear != null) {
                                    if (!groupedMedia
                                        .containsKey(item.seasonYear)) {
                                      groupedMedia[item.seasonYear!] = [];
                                    }
                                    groupedMedia[item.seasonYear!]!.add(item);
                                  } else {
                                    Logger.i(
                                        "Missing seasonYear for ${item.title} (ID: ${item.id}) - StartDate: ${item.aired}");
                                    unknownYearMedia.add(item);
                                  }
                                }

                                final sortedYears = groupedMedia.keys.toList()
                                  ..sort((a, b) => b.compareTo(a));

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (unknownYearMedia.isNotEmpty) ...[
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 10),
                                        child: Row(
                                          children: [
                                            Expanded(
                                                child: Divider(
                                                    color: theme.primary
                                                        .withOpacity(0.3))),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10),
                                              child: AnymeXText(context.l10n.tba(unknownYearMedia.length.toString()),
                                                variant: TextVariant.bold,
                                                size: 16,
                                                color: theme.primary,
                                              ),
                                            ),
                                            Expanded(
                                                child: Divider(
                                                    color: theme.primary
                                                        .withOpacity(0.3))),
                                          ],
                                        ),
                                      ),
                                      _buildMediaExpressiveCarousel(
                                          context, unknownYearMedia, theme),
                                      const SizedBox(height: 12),
                                    ],
                                    ...sortedYears.map((year) {
                                      final mediaList = groupedMedia[year]!;
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 4, vertical: 10),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                    child: Divider(
                                                        color: theme.primary
                                                            .withOpacity(0.3))),
                                                Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 10),
                                                  child: AnymeXText("$year (${mediaList.length})",
                                                    variant: TextVariant.bold,
                                                    size: 16,
                                                    color: theme.primary,
                                                  ),
                                                ),
                                                Expanded(
                                                    child: Divider(
                                                        color: theme.primary
                                                            .withOpacity(0.3))),
                                              ],
                                            ),
                                          ),
                                          _buildMediaExpressiveCarousel(
                                              context, mediaList, theme),
                                          const SizedBox(height: 14),
                                        ],
                                      );
                                    }),
                                  ],
                                );
                              }),
                            ],
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
    );
  }

  Widget _buildExpressiveCarousel({required List<Widget> children}) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _buildMediaExpressiveCarousel(
    BuildContext context,
    List<Media> items,
    ColorScheme theme,
  ) {
    return _buildExpressiveCarousel(
      children: [
        for (int i = 0; i < items.length; i++)
          Builder(builder: (context) {
            final item = items[i];
            final isManga = item.type.toUpperCase() == 'MANGA';
            final parsedRating = double.tryParse(item.rating);
            final scoreText = (parsedRating != null && parsedRating > 0)
                ? (parsedRating % 1 == 0
                    ? parsedRating.toInt().toString()
                    : parsedRating.toStringAsFixed(1))
                : null;
            final tag =
                '${item.id}-${widget.isCharacter ? 'char' : 'staff'}-$i';
            return _buildExpressiveSheetCard(
              theme: theme,
              imageUrl: item.poster,
              title: item.title,
              topLeftCloverText: scoreText,
              topRightPill:
                  item.type.isNotEmpty ? item.type.toUpperCase() : null,
              bottomLeftPill: item.characterRole?.isNotEmpty == true
                  ? item.characterRole!.toUpperCase()
                  : null,
              bottomRightIcon: isManga
                  ? Icons.menu_book_rounded
                  : Icons.play_arrow_rounded,
              onTap: () => _openMediaDetails(context, item),
              onLongPress: () => MediaPeekPopup.showIfUntracked(
                context,
                item,
                isManga ? ItemType.manga : ItemType.anime,
                tag,
              ),
            );
          }),
      ],
    );
  }

  Widget _buildExpressiveSheetCard({
    required ColorScheme theme,
    required String imageUrl,
    required String title,
    String? topLeftCloverText,
    String? topRightPill,
    String? bottomLeftPill,
    required IconData bottomRightIcon,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    const double cardW = 136.0;
    const double posterH = 172.0;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: cardW,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: cardW,
              height: posterH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(8),
                      bottomLeft: Radius.circular(8),
                      bottomRight: Radius.circular(18),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: theme.outlineVariant
                              .opaque(0.25, iReallyMeanIt: true),
                          width: 0.8,
                        ),
                      ),
                      child: AnymeXImage(
                        imageUrl: imageUrl,
                        width: cardW,
                        height: posterH,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  if (topLeftCloverText != null &&
                      topLeftCloverText.isNotEmpty)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: M3EShapeContainer(
                        kind: getAppAccentShapeKind(),
                        width: 28,
                        height: 28,
                        color: theme.primary,
                        child: Center(
                          child: AnymeXText(
                            topLeftCloverText,
                            size: 9.5,
                            variant: TextVariant.bold,
                            color: theme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  if (topRightPill != null && topRightPill.isNotEmpty)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: CardOverlayPill(
                        text: topRightPill,
                        fontSize: 9,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        backgroundColor: theme.surfaceContainerHighest
                            .opaque(0.88, iReallyMeanIt: true),
                        textColor: theme.onSurface,
                      ),
                    ),
                  if (bottomLeftPill != null && bottomLeftPill.isNotEmpty)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      right: 36,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: CardOverlayPill(
                          text: bottomLeftPill,
                          fontSize: 8.5,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          backgroundColor: theme.secondaryContainer
                              .opaque(0.92, iReallyMeanIt: true),
                          textColor: theme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: M3EShapeContainer(
                      kind: getAppAccentShapeKind(),
                      width: 26,
                      height: 26,
                      color: theme.surfaceContainerLowest
                          .opaque(0.92, iReallyMeanIt: true),
                      child: Center(
                        child: Icon(
                          bottomRightIcon,
                          size: 14,
                          color: theme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            AnymeXText(
              title,
              size: 11.5,
              variant: TextVariant.bold,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _openMediaDetails(BuildContext context, Media item) {
    final tag =
        '${item.id}-${widget.isCharacter ? 'char' : 'staff'}-sheet';
    final isManga = item.type.toUpperCase() == 'MANGA';
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => isManga
            ? MangaDetailsPage(media: item, tag: tag)
            : AnimeDetailsPage(media: item, tag: tag),
      ),
    );
  }

  Widget _buildCharacterList(
      BuildContext context, List<Character> characters, dynamic theme) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      scrollDirection: Axis.horizontal,
      itemCount: characters.length,
      itemBuilder: (context, index) {
        final character = characters[index];
        final media = character.media?.firstOrNull;

        return Padding(
          padding: const EdgeInsets.only(right: 15),
          child: GestureDetector(
            onTap: () {
              showCharacterStaffSheet(
                context,
                item: character,
                isCharacter: true,
              );
            },
            child: SizedBox(
              width: 120,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Theme.of(context).cardColor,
                ),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AnymeXImage(
                        imageUrl: character.image ?? '',
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.9),
                            ],
                          ),
                          borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnymeXText(character.name ?? '?',
                              size: 12,
                              color: Colors.white,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              isMarquee: true,
                              variant: TextVariant.bold,
                            ),
                            if (media != null)
                              AnymeXText(media.title,
                                size: 10,
                                color: theme.primary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                isMarquee: true,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMediaGrid(
      BuildContext context, List<Media> mediaList, dynamic theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        spacing: 15,
        runSpacing: 15,
        alignment: WrapAlignment.start,
        children: mediaList.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          final tag =
              "${item.id}-${widget.isCharacter ? 'char' : 'staff'}-$index";

          return SizedBox(
            width: 120,
            child: GestureDetector(
              onSecondaryTap: () {
                final isManga = item.type.toUpperCase() == 'MANGA';
                MediaPeekPopup.showIfUntracked(
                  context,
                  item,
                  isManga ? ItemType.manga : ItemType.anime,
                  tag,
                );
              },
              onLongPress: () {
                final isManga = item.type.toUpperCase() == 'MANGA';
                MediaPeekPopup.showIfUntracked(
                  context,
                  item,
                  isManga ? ItemType.manga : ItemType.anime,
                  tag,
                );
              },
              onTap: () {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => AnimeDetailsPage(media: item, tag: tag),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 0.7,
                    child: Stack(
                      children: [
                        Hero(
                          tag: tag,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: Theme.of(context).cardColor,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: AnymeXImage(
                                imageUrl: item.poster,
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),

                        if (item.characterRole != null)
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(5, 20, 5, 5),
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(12),
                                  bottomRight: Radius.circular(12),
                                ),
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withOpacity(0.8),
                                    Colors.black,
                                  ],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: const [0.0, 0.4, 1.0],
                                ),
                              ),
                              child: MarqueeText(
                                item.characterRole?.toUpperCase() ?? '',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: theme.primary,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'Linotte',
                                  letterSpacing: 0.5,
                                  shadows: [
                                    Shadow(
                                      offset: const Offset(0, 1),
                                      blurRadius: 3.0,
                                      color: Colors.black.withOpacity(0.8),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // Rating thing
                        Positioned(
                          top: 4,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Icon(Iconsax.star1,
                                    size: 10, color: theme.primary),
                                const SizedBox(width: 2),
                                AnymeXText(
                                  item.rating.isNotEmpty ? item.rating : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Format
                        if (item.type.isNotEmpty) ...[
                          Positioned(
                            top: 5,
                            right: 5,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: theme.primary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: AnymeXText(
                                item.type.toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'Linotte',
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ]
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  AnymeXText(item.title,
                    variant: TextVariant.bold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    isMarquee: true,
                    size: 11,
                  )
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDescriptionWithSpoilers(String text, dynamic theme) {
    final spoilerRegex = RegExp(r'~!([\s\S]*?)!~');
    final parts = <Widget>[];
    int lastEnd = 0;

    for (final match in spoilerRegex.allMatches(text)) {
      final before = text.substring(lastEnd, match.start).trim();
      if (before.isNotEmpty) {
        parts.add(MarkdownBody(
          data: before,
          onTapLink: (text, href, title) {
            if (href != null) {
              launchUrl(
                Uri.parse(href),
                mode: LaunchMode.externalApplication,
              );
            }
          },
          styleSheet: MarkdownStyleSheet(
            p: TextStyle(
              fontSize: 14,
              color: theme.onSurface.withOpacity(0.8),
              fontFamily: 'Linotte',
            ),
            strong: TextStyle(
              fontWeight: FontWeight.bold,
              color: theme.primary,
            ),
            blockSpacing: 10,
          ),
        ));
      }
      parts.add(SpoilerWidget(text: match.group(1)?.trim() ?? ''));
      lastEnd = match.end;
    }

    final remaining = text.substring(lastEnd).trim();
    if (remaining.isNotEmpty) {
      parts.add(MarkdownBody(
        data: remaining,
        onTapLink: (text, href, title) {
          if (href != null) {
            launchUrl(
              Uri.parse(href),
              mode: LaunchMode.externalApplication,
            );
          }
        },
        styleSheet: MarkdownStyleSheet(
          p: TextStyle(
            fontSize: 14,
            color: theme.onSurface.withOpacity(0.8),
            fontFamily: 'Linotte',
          ),
          strong: TextStyle(
            fontWeight: FontWeight.bold,
            color: theme.primary,
          ),
          blockSpacing: 10,
        ),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: parts,
    );
  }
}

class SpoilerWidget extends StatefulWidget {
  final String text;
  final TextStyle? style;

  const SpoilerWidget({
    super.key,
    required this.text,
    this.style,
  });

  @override
  State<SpoilerWidget> createState() => _SpoilerWidgetState();
}

class _SpoilerWidgetState extends State<SpoilerWidget> {
  bool isRevealed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: () {
        setState(() {
          isRevealed = !isRevealed;
        });
      },
      child: isRevealed
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color:
                    theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.colorScheme.outline.withOpacity(0.1),
                ),
              ),
              child: MarkdownBody(
                data: widget.text.isNotEmpty ? widget.text : context.l10n.spoilers,
                shrinkWrap: true,
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(
                    fontSize: 14,
                    color: theme.colorScheme.onSurface.withOpacity(0.8),
                    fontFamily: 'Linotte',
                  ),
                  strong: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                  blockSpacing: 10,
                ),
              ),
            )
          : Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Iconsax.eye_slash,
                      size: 16, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  AnymeXText(
                    context.l10n.spoiler,
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class SpoilerSyntax extends md.InlineSyntax {
  SpoilerSyntax() : super(r'~!((?:.|\n)*?)!~');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final element = md.Element.text('spoiler', match[1] ?? '');
    parser.addNode(element);
    return true;
  }
}

class SpoilerElementBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    return SpoilerWidget(
      text: element.textContent,
      style: preferredStyle,
    );
  }
}

extension _CharacterStaffSheetExtension on _CharacterStaffSheetContentState {
  Widget _buildBioRow(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();

    final spoilerRegex = RegExp(r'~!([\s\S]*?)!~');
    final hasSpoiler = spoilerRegex.hasMatch(value);

    final hasLinks = RegExp(r'\[.+?\]\(.+?\)').hasMatch(value);

    if (!hasSpoiler && !hasLinks) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: AnymeXText(
                label,
                size: 13,
                variant: TextVariant.semiBold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AnymeXText(
                value,
                size: 13,
                maxLines: 10,
                variant: TextVariant.semiBold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      );
    }

    if (!hasSpoiler && hasLinks) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 140,
              child: AnymeXText("$label:",
                size: 14,
                variant: TextVariant.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MarkdownBody(
                data: value,
                shrinkWrap: true,
                onTapLink: (text, href, title) {
                  if (href != null) {
                    launchUrl(
                      Uri.parse(href),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurface,
                    fontFamily: 'Linotte',
                  ),
                  blockSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final widgets = <Widget>[];
    int lastEnd = 0;
    for (final match in spoilerRegex.allMatches(value)) {
      final before = value.substring(lastEnd, match.start).trim();
      if (before.isNotEmpty) {
        widgets.add(AnymeXText(before,
          size: 14,
          variant: TextVariant.semiBold,
          color: Theme.of(context).colorScheme.onSurface,
        ));
      }
      widgets.add(SpoilerWidget(text: match.group(1)?.trim() ?? ''));
      lastEnd = match.end;
    }
    final remaining = value.substring(lastEnd).trim();
    if (remaining.isNotEmpty) {
      widgets.add(AnymeXText(remaining,
        size: 14,
        variant: TextVariant.semiBold,
        color: Theme.of(context).colorScheme.onSurface,
      ));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: AnymeXText("$label:",
              size: 14,
              variant: TextVariant.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widgets,
            ),
          ),
        ],
      ),
    );
  }
}
