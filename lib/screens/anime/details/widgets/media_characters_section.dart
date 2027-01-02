import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/l10n/ui_labels.dart';
import 'package:anymex/models/Media/character.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/Media/staff.dart';
import 'package:anymex/screens/anime/widgets/character_staff_sheet.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/utils/ui_extensions/sizing.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:flutter/material.dart';

Widget buildPeopleSection({
  required BuildContext context,
  required String title,
  required int itemCount,
  required IndexedWidgetBuilder itemBuilder,
}) {
  if (itemCount == 0) return const SizedBox.shrink();

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: AnymeXText(
          title,
          size: 16,
          variant: TextVariant.bold,
          color: context.colors.primary,
        ),
      ),
      SizedBox(
        height: 110,
        child: ShaderMask(
          shaderCallback: (Rect bounds) {
            return const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0.0, 0.90, 1.0],
            ).createShader(bounds);
          },
          blendMode: BlendMode.dstIn,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: itemCount,
            cacheExtent: 1000,
            physics: const BouncingScrollPhysics(),
            itemBuilder: itemBuilder,
          ),
        ),
      ),
    ],
  ).bottomSpacing(16);
}

Widget buildPeopleCard({
  required BuildContext context,
  required String name,
  required String subtitle,
  required String imageUrl,
  required VoidCallback onTap,
  int? favourites,
  String? secondaryName,
  String? secondaryImageUrl,
  IconData secondaryIcon = Icons.mic_rounded,
}) {
  final colors = context.colors;

  return GestureDetector(
    onTap: onTap,
    child: Container(
      width: 260,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.3, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.onSurface.opaque(0.08, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        children: [
          Stack(
            children: [
              AnymeXImage(
                imageUrl: imageUrl,
                width: 55,
                height: 80,
                radius: 10,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
              ),
              if (favourites != null && favourites > 0)
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.opaque(0.65, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.favorite_rounded,
                          size: 8,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 2),
                        AnymeXText(
                          favourites.toString(),
                          size: 8,
                          color: Colors.white,
                          variant: TextVariant.bold,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnymeXText(
                  name,
                  size: 13,
                  variant: TextVariant.bold,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AnymeXText(
                    subtitle,
                    size: 11,
                    color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (secondaryName != null && secondaryName.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(secondaryIcon, size: 12, color: colors.primary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: AnymeXText(
                          secondaryName,
                          size: 11,
                          variant: TextVariant.semiBold,
                          color: colors.primary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (secondaryImageUrl != null && secondaryImageUrl.isNotEmpty) ...[
            const SizedBox(width: 8),
            AnymeXImage(
              imageUrl: secondaryImageUrl,
              width: 50,
              height: 70,
              radius: 10,
              fadeInDuration: Duration.zero,
              fadeOutDuration: Duration.zero,
            ),
          ],
        ],
      ),
    ),
  );
}

Widget buildCharactersSection(BuildContext context, Media media) {
  final characters = media.characters ?? [];
  return buildPeopleSection(
    context: context,
    title: media.mediaType.isManga
        ? context.l10n.characters
        : context.l10n.charactersAndVoiceActors,
    itemCount: characters.length,
    itemBuilder: (context, index) => buildCharacterCard(context, characters[index]),
  );
}

Widget buildCharacterCard(BuildContext context, Character character) {
  final va = character.voiceActors.isNotEmpty ? character.voiceActors.first : null;
  return buildPeopleCard(
    context: context,
    name: character.name ?? context.l10n.unknown,
    subtitle: uiLabel(context.l10n, character.role ?? 'Main'),
    imageUrl: character.image ?? '',
    favourites: character.favourites,
    secondaryName: va != null ? (va.name ?? context.l10n.unknownVa) : null,
    secondaryImageUrl: va?.image,
    secondaryIcon: Icons.mic_rounded,
    onTap: () {
      showCharacterStaffSheet(context, item: character, isCharacter: true);
    },
  );
}

Widget buildStaffSection(BuildContext context, Media media) {
  final staffList = media.staff ?? [];
  return buildPeopleSection(
    context: context,
    title: context.l10n.staff,
    itemCount: staffList.length,
    itemBuilder: (context, index) => buildStaffCard(context, staffList[index]),
  );
}

Widget buildStaffCard(BuildContext context, Staff staff) {
  final occupation = (staff.primaryOccupations != null &&
          staff.primaryOccupations!.isNotEmpty)
      ? staff.primaryOccupations!.first
      : null;
  return buildPeopleCard(
    context: context,
    name: staff.name ?? context.l10n.unknown,
    subtitle: staff.role ?? '',
    imageUrl: staff.image ?? '',
    favourites: staff.favourites,
    secondaryName: occupation != null && occupation != staff.role
        ? occupation
        : null,
    secondaryIcon: Icons.work_rounded,
    onTap: () {
      showCharacterStaffSheet(context, item: staff, isCharacter: false);
    },
  );
}
