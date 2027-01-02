import 'package:anymex/database/comments/model/comment.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

Widget buildCommentTag(BuildContext context, String tag) {
  final colorScheme = context.colors;
  final lower = tag.toLowerCase();

  Color tagColor = colorScheme.primary;
  if (lower.contains('spoiler')) {
    tagColor = colorScheme.error;
  } else if (lower.contains('theory')) {
    tagColor = colorScheme.tertiary;
  } else if (lower.contains('review')) {
    tagColor = colorScheme.secondary;
  }

  return AnymeXContainer(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    color: tagColor.opaque(0.1, iReallyMeanIt: true),
    borderRadius: BorderRadius.circular(8),
    border: Border.all(
      color: tagColor.opaque(0.2, iReallyMeanIt: true),
      width: 1,
    ),
    child: AnymeXText(
      tag,
      color: tagColor,
      size: 11,
      variant: TextVariant.bold,
      maxLines: 1,
    ),
  );
}

Widget buildCommentActionPill({
  required BuildContext context,
  required String label,
  required VoidCallback onTap,
  IconData? icon,
  bool isDestructive = false,
}) {
  final colorScheme = context.colors;
  final bgColor = isDestructive
      ? colorScheme.errorContainer.opaque(0.55, iReallyMeanIt: true)
      : colorScheme.surfaceContainerHighest.opaque(0.45, iReallyMeanIt: true);
  final fgColor =
      isDestructive ? colorScheme.onErrorContainer : colorScheme.onSurfaceVariant;

  return Material(
    color: bgColor,
    borderRadius: BorderRadius.circular(999),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: fgColor),
              const SizedBox(width: 4),
            ],
            AnymeXText(
              label,
              color: fgColor,
              size: 11.5,
              variant: TextVariant.semiBold,
              maxLines: 1,
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildCommentVoteButton({
  required IconData icon,
  required int count,
  required bool isActive,
  required bool isUpvote,
  required VoidCallback onTap,
  required ColorScheme colorScheme,
  required BorderRadius borderRadius,
}) {
  final activeBg = isUpvote ? colorScheme.primary : colorScheme.tertiary;
  final activeFg = isUpvote ? colorScheme.onPrimary : colorScheme.onTertiary;
  final bgColor = isActive
      ? activeBg
      : colorScheme.surfaceContainerHighest.opaque(0.45, iReallyMeanIt: true);
  final fgColor = isActive ? activeFg : colorScheme.onSurfaceVariant;

  return Material(
    color: bgColor,
    borderRadius: borderRadius,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      borderRadius: borderRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fgColor),
            const SizedBox(width: 4),
            AnymeXText(
              count > 999 ? '${(count / 1000).toStringAsFixed(1)}k' : '$count',
              size: 11.5,
              variant: TextVariant.bold,
              color: fgColor,
              maxLines: 1,
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildCommentVotePair({
  required ColorScheme colorScheme,
  required int likes,
  required int dislikes,
  required int? userVote,
  required VoidCallback onUpvote,
  required VoidCallback onDownvote,
}) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      buildCommentVoteButton(
        icon: Icons.arrow_upward_rounded,
        count: likes,
        isActive: userVote == 1,
        isUpvote: true,
        onTap: onUpvote,
        colorScheme: colorScheme,
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(999),
          right: Radius.circular(4),
        ),
      ),
      const SizedBox(width: 2),
      buildCommentVoteButton(
        icon: Icons.arrow_downward_rounded,
        count: dislikes,
        isActive: userVote == -1,
        isUpvote: false,
        onTap: onDownvote,
        colorScheme: colorScheme,
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(4),
          right: Radius.circular(999),
        ),
      ),
    ],
  );
}

Widget buildCommentMoreButton({
  required ColorScheme colorScheme,
  required VoidCallback onTap,
}) {
  return Material(
    color: colorScheme.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Icon(
          Icons.more_horiz_rounded,
          size: 16,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}

String resolveCommentNameplateUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.endsWith('.webm')) {
    return trimmed
        .replaceAll('asset.webm', 'static.png')
        .replaceAll('.webm', '.png');
  }
  return trimmed;
}

Widget buildCommentCardShell({
  required BuildContext context,
  required Comment comment,
  required Widget child,
  int depth = 0,
  EdgeInsetsGeometry margin = const EdgeInsets.symmetric(vertical: 4),
  bool wrapDefaultCard = true,
}) {
  final colorScheme = context.colors;
  final commentum = Get.isRegistered<CommentumService>()
      ? Get.find<CommentumService>()
      : null;
  final hasNameplate = (commentum?.renderNameplates.value ?? true) &&
      comment.nameplateTheme != null &&
      comment.nameplateTheme!.trim().isNotEmpty;

  final cardRadius = BorderRadius.circular(depth == 0 ? 22 : 18);
  final cardPadding = EdgeInsets.all(depth == 0 ? 14 : 12);

  if (hasNameplate) {
    final nameplateImg = resolveCommentNameplateUrl(comment.nameplateTheme!);

    return AnymeXContainer(
      margin: margin,
      borderRadius: cardRadius,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: cardRadius,
        image: DecorationImage(
          image: CachedNetworkImageProvider(nameplateImg),
          fit: BoxFit.cover,
        ),
        border: Border.all(
          color: Colors.white.opaque(0.14, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      child: AnymeXContainer(
        padding: cardPadding,
        color: Colors.black.opaque(0.55, iReallyMeanIt: true),
        child: child,
      ),
    );
  }

  if (!wrapDefaultCard) {
    return child;
  }

  return AnymeXContainer(
    margin: margin,
    padding: cardPadding,
    color: depth == 0
        ? colorScheme.surfaceContainerHigh.opaque(0.45, iReallyMeanIt: true)
        : colorScheme.surfaceContainer.opaque(0.38, iReallyMeanIt: true),
    borderRadius: cardRadius,
    border: Border.all(
      color: colorScheme.outlineVariant.opaque(0.16, iReallyMeanIt: true),
      width: 0.8,
    ),
    child: child,
  );
}
