import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class LinkedAccountsBadges extends StatelessWidget {
  final Map<String, dynamic>? linkedAccounts;
  final double fontSize;
  final double iconSize;
  final bool interactive;
  final String? excludeService;

  const LinkedAccountsBadges({
    super.key,
    required this.linkedAccounts,
    this.fontSize = 9.0,
    this.iconSize = 12.0,
    this.interactive = true,
    this.excludeService,
  });

  @override
  Widget build(BuildContext context) {
    if (linkedAccounts == null || linkedAccounts!.isEmpty) {
      return const SizedBox.shrink();
    }

    final normExclude = excludeService?.toLowerCase();
    const providers = <(String, String)>[
      ('anilist', 'AniList'),
      ('mal', 'MAL'),
      ('simkl', 'Simkl'),
      ('trakt', 'Trakt'),
      ('kitsu', 'Kitsu'),
      ('mangaupdates', 'MangaUpdates'),
      ('mangabaka', 'MangaBaka'),
      ('discord', 'Discord'),
    ];

    final badges = <Widget>[];
    for (final (key, label) in providers) {
      final excludeKey = key == 'mal' ? 'myanimelist' : key;
      if (normExclude == key || normExclude == excludeKey) continue;
      final entry = linkedAccounts![key];
      final username = entry is Map ? entry['username']?.toString() : null;
      if (username == null || username.isEmpty) continue;

      final url = switch (key) {
        'anilist' => 'https://anilist.co/user/$username',
        'mal' => 'https://myanimelist.net/profile/$username',
        'simkl' => 'https://simkl.com/$username',
        'trakt' => 'https://trakt.tv/users/$username',
        'kitsu' => 'https://kitsu.app/users/$username',
        'mangaupdates' => 'https://www.mangaupdates.com/user.html?id=$username',
        'discord' => 'https://discord.com/users/${entry is Map ? (entry['id'] ?? username) : username}',
        _ => '',
      };
      badges.add(_buildBadge(
        context: context,
        key: key,
        label: label,
        username: username,
        url: url,
      ));
    }

    if (badges.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: badges
          .expand((w) => [w, const SizedBox(width: 4)])
          .take(badges.length * 2 - 1)
          .toList(),
    );
  }

  Widget _buildBadge({
    required BuildContext context,
    required String key,
    required String label,
    required String username,
    required String url,
  }) {
    final colors = context.colors;
    final serviceType = switch (key) {
      'anilist' => ServicesType.anilist,
      'mal' => ServicesType.mal,
      'simkl' => ServicesType.simkl,
      'trakt' => ServicesType.trakt,
      'kitsu' => ServicesType.kitsu,
      'mangaupdates' => ServicesType.mangaupdates,
      'mangabaka' => ServicesType.mangabaka,
      _ => null,
    };

    final Widget icon = serviceType?.iconAsset != null
        ? Image.asset(
            serviceType!.iconAsset!,
            width: iconSize,
            height: iconSize,
            color: serviceType.tintIcon ? colors.primary : null,
            errorBuilder: (_, __, ___) => Icon(
              Icons.link_rounded,
              size: iconSize,
              color: colors.primary,
            ),
          )
        : Icon(
            Icons.discord,
            size: iconSize,
            color: colors.primary,
          );

    final badge = Container(
      width: iconSize + 6,
      height: iconSize + 6,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.5),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: colors.outline.opaque(0.25, iReallyMeanIt: true),
          width: 0.8,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.contain,
        child: icon,
      ),
    );

    if (!interactive || url.isEmpty) return badge;

    return Tooltip(
      message: context.l10n.tapToOpenProfile(label.toString(), username.toString()),
      child: InkWell(
        onTap: () async {
          final uri = Uri.parse(url);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        borderRadius: BorderRadius.circular(5),
        child: badge,
      ),
    );
  }
}
