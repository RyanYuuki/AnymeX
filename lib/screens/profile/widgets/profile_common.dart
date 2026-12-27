import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';
import 'package:anymex/screens/profile/compatibility/compatibility_input_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/non_widgets/activity_composer_sheet.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:iconsax/iconsax.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';

String getFollowLabel({bool? isFollowing, bool? isFollower}) {
  if (isFollowing == true && isFollower == true) {
    return Get.context!.l10n.mutualStatus;
  }
  if (isFollowing == true) return Get.context!.l10n.followingStatus;
  if (isFollower == true) return Get.context!.l10n.followsYouStatus;
  return Get.context!.l10n.followAction;
}

Future<bool> confirmDiscardComposer(
  BuildContext context, {
  required GlobalKey<ActivityComposerSheetState> composerKey,
  required String discardTitle,
  required String discardMessage,
}) async {
  final hasUnsavedText =
      (composerKey.currentState?.text.trim().isNotEmpty ?? false);
  if (!hasUnsavedText) return true;

  bool discard = false;
  await AnymeXDialog(
    title: discardTitle,
    message: discardMessage,
    confirmText: context.l10n.discard,
    cancelText: context.l10n.keepEditing,
    onConfirm: () => discard = true,
  ).show(context);

  return discard;
}

void showPublicProfileOptionsSheet(
  BuildContext context,
  Profile user, {
  required String name,
  bool includeLeaderboard = true,
}) {
  final colors = context.colors;
  final options = <(String, IconData, VoidCallback)>[
    (
      context.l10n.viewOnAnilist,
      Icons.north_east_rounded,
      () {
        Navigator.pop(context);
        launchUrlString('https://anilist.co/user/$name');
      },
    ),
    (
      context.l10n.shareProfile,
      Iconsax.export,
      () {
        Navigator.pop(context);
        Share.share('https://anilist.co/user/$name');
      },
    ),
    (
      context.l10n.copyUserId,
      Iconsax.copy,
      () async {
        Navigator.pop(context);
        await Clipboard.setData(ClipboardData(text: user.id.toString()));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: AnymeXText(context.l10n.userIdCopiedToClipboard),
              backgroundColor: colors.surfaceContainerHighest,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
    ),
    (
      context.l10n.checkCompatibility,
      Iconsax.heart4,
      () {
        Navigator.pop(context);
        navigate(
          () => CompatibilityInputPage(
            prefillProfile: user,
            prefillUsername: name,
            useLoggedInUser: true,
          ),
        );
      },
    ),
    if (includeLeaderboard)
      (
        context.l10n.communityLeaderboard,
        Icons.emoji_events_outlined,
        () {
          Navigator.pop(context);
          LeaderboardSheet.show(context);
        },
      ),
  ];

  AnymeXSheet(
    showDragHandle: true,
    headerIcon: CircleAvatar(
      radius: 22,
      backgroundColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      child: Icon(Icons.more_horiz_rounded, color: colors.primary, size: 22),
    ),
    heroTitle: context.l10n.moreOptions,
    heroSubtitle: name,
    customWidget: AnymeXTileBuilder<(String, IconData, VoidCallback)>(
      items: options,
      isSelection: false,
      showChevron: (_) => true,
      getTitle: (item) => item.$1,
      getIcon: (item) => item.$2,
      onItemPressed: (item) => item.$3(),
    ),
  ).show(context);
}

class PlaceholderTab extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const PlaceholderTab({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 60),
      child: Center(
        child: Column(
          children: [
            Icon(
              icon,
              size: 48,
              color:
                  context.theme.colorScheme.onSurfaceVariant.withOpacity(0.3),
            ),
            const SizedBox(height: 16),
            AnymeXText(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: context.theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            AnymeXText(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color:
                    context.theme.colorScheme.onSurfaceVariant.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool compact;

  const StatRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(compact ? 7 : 8),
          decoration: BoxDecoration(
            color: context.theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(compact ? 7 : 8),
          ),
          child: Icon(
            icon,
            size: compact ? 15 : 16,
            color: context.theme.colorScheme.onSurfaceVariant,
          ),
        ),
        SizedBox(width: compact ? 12 : 15),
        Expanded(
          child: AnymeXText(
            label,
            style: TextStyle(
              fontSize: compact ? 12.5 : 14,
              color: context.theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        AnymeXText(
          value,
          style: TextStyle(
            fontSize: compact ? 14 : 15,
            fontWeight: FontWeight.bold,
            color: context.theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

void showActivityFilterSheet(
  BuildContext context, {
  required List<String> activityFilters,
  required VoidCallback onApply,
}) {
  final availableFilters = {
    'ANIME_LIST': context.l10n.animeProgressLabel,
    'MANGA_LIST': context.l10n.mangaProgressLabel,
    'TEXT': 'Status',
    'MESSAGE': context.l10n.messagesLabel,
  };

  final colors = context.colors;
  final keys = availableFilters.keys.toList();

  AnymeXSheet(
    showDragHandle: true,
    headerIcon: CircleAvatar(
      radius: 22,
      backgroundColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      child: Icon(Icons.filter_list_rounded, color: colors.primary, size: 22),
    ),
    heroTitle: context.l10n.filterActivity,
    customWidget: StatefulBuilder(
      builder: (ctx, setModalState) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnymeXTileBuilder<String>(
              items: keys,
              isRadio: false,
              isSelection: true,
              selectedItems: activityFilters,
              getTitle: (key) => availableFilters[key] ?? key,
              onItemPressed: (key) {
                setModalState(() {
                  if (activityFilters.contains(key)) {
                    activityFilters.remove(key);
                  } else {
                    activityFilters.add(key);
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onApply();
                },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: AnymeXText(
                  context.l10n.applyFilters,
                  variant: TextVariant.bold,
                ),
              ),
            ),
          ],
        );
      },
    ),
  ).show(context);
}

class ProfileDesktopTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  const ProfileDesktopTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = getResponsiveValue(
      context,
      mobileValue: false,
      desktopValue: true,
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 40.0 : 20.0),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: context.theme.colorScheme.outlineVariant.withOpacity(0.3),
            ),
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: labels.asMap().entries.map((entry) {
              final isSelected = selectedIndex == entry.key;
              return InkWell(
                onTap: () => onTabSelected(entry.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isSelected
                            ? context.theme.colorScheme.primary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: AnymeXText(
                    entry.value,
                    style: TextStyle(
                      fontFamily: 'Linotte',
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isSelected
                          ? context.theme.colorScheme.primary
                          : context.theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
