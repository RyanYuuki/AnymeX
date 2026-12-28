import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/screens/settings/sub_settings/contributors/contributors.dart';
import 'package:anymex/screens/settings/sub_settings/settings_donation.dart';
import 'package:anymex/screens/settings/sub_settings/widgets/about_deps.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/policy_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_animated_logo.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:iconsax/iconsax.dart';
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

Future<void> launchUrlHelper(String link) async {
  final url = Uri.parse(link);
  if (await canLaunchUrl(url)) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } else {
    throw 'Could not launch $link';
  }
}

class _ForkInfo {
  final String name;
  final String description;
  final String repoUrl;
  final String devName;
  final String devAvatarUrl;
  final String devProfileUrl;
  final String? discordUrl;

  const _ForkInfo({
    required this.name,
    required this.description,
    required this.repoUrl,
    required this.devName,
    required this.devAvatarUrl,
    required this.devProfileUrl,
    this.discordUrl,
  });
}

List<_ForkInfo> _forks = [
  _ForkInfo(
    name: 'NyanTV',
    description: Get.context!.l10n.anymexForkOptimisedForTv,
    repoUrl: 'https://github.com/NyanTV/NyanTV',
    devName: 'hoemotion',
    devAvatarUrl: 'https://avatars.githubusercontent.com/u/86238378?v=4',
    devProfileUrl: 'https://github.com/hoemotion',
    discordUrl: 'https://discord.gg/WWCdh2NpUv',
  ),
];

class _AddedFeatureItem {
  final IconData icon;
  final String title;
  final String subtitle;

  const _AddedFeatureItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}

const List<_AddedFeatureItem> _windowsForkFeatures = [
  _AddedFeatureItem(
    icon: Icons.movie_creation_outlined,
    title: 'In-player clip recorder',
    subtitle: 'Set IN and OUT with [ and ], fast FFmpeg copy, burned-sub Share Mode, and yt-dlp fallback.',
  ),
  _AddedFeatureItem(
    icon: Icons.download_for_offline_outlined,
    title: 'AnymeX Downloader (yt-dlp)',
    subtitle: 'Direct MKV/MP4 downloads, multi-audio preservation, separate/soft/hard subs, season range slider, and Downloads tab.',
  ),
  _AddedFeatureItem(
    icon: Icons.video_library_outlined,
    title: 'Local media hub & Fix Match',
    subtitle: 'Automatic cover and metadata matching, search, sorting, and manual cover/series linking for local folders.',
  ),
  _AddedFeatureItem(
    icon: Icons.auto_fix_high_outlined,
    title: 'Expanded D3D11 shaders',
    subtitle: 'Anime4K Ultra, bilateral denoise pre-pass, ArtCNN, CuNNy, FSRCNNX, RAVU, KrigBilateral, and SSimDownscaler.',
  ),
  _AddedFeatureItem(
    icon: Icons.cloud_off_outlined,
    title: 'Offline-first sync queue',
    subtitle: 'Queues AniList and MAL progress updates offline with automatic retry and conflict checks.',
  ),
  _AddedFeatureItem(
    icon: Icons.skip_next_outlined,
    title: 'Next-episode preloader & mini-player',
    subtitle: 'Preloads the next episode 30 seconds early and keeps video running in a corner PiP window.',
  ),
  _AddedFeatureItem(
    icon: Icons.swap_horiz_rounded,
    title: 'Provider switcher, jump dock & servers',
    subtitle: 'Switch provider mid-episode keeping position, Go to Top/EP/Bottom dock, global default/backup servers, and quick server pill.',
  ),
  _AddedFeatureItem(
    icon: Icons.subtitles_outlined,
    title: 'Subtitle & navigation upgrades',
    subtitle: 'Header-aware fetching, UTF-8/WebVTT fixes, English-first ranking, audio-based auto policy, Back/Forward history, and mouse side buttons.',
  ),
  _AddedFeatureItem(
    icon: Icons.brightness_6_outlined,
    title: 'Theme fixes & brightness slider',
    subtitle: 'Light, OLED, and Liquid Mode fixes, faithful custom/monochrome colors, 50% to 150% brightness slider, and pinned Settings button.',
  ),
];

const String _upstreamRepoUrl = 'https://github.com/RyanYuuki/AnymeX';
const String _forkRepoUrl = 'https://github.com/blackravenbackup-design/AnymeX';
const String _forkMaintainerUrl = 'https://github.com/blackravenbackup-design';
const String _upstreamBaseVersion = 'v3.2.3+45';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.about,
      body: Builder(
        builder: (ctx) => SuperListView(
                  padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 30.0),
                  children: [
                    SizedBox(height: AnymeXHeaderScope.of(ctx)),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Column(
                          children: [
                            const SizedBox(height: 40),
                            Container(
                              width: double.infinity,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainer
                                    .opaque(0.5),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black
                                        .opaque(0.1, iReallyMeanIt: true),
                                    blurRadius: 10,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  const SizedBox(height: 50),
                                  FutureBuilder<PackageInfo>(
                                    future: PackageInfo.fromPlatform(),
                                    builder: (context, snapshot) {
                                      final version = snapshot.hasData
                                          ? '${snapshot.data!.version}+${snapshot.data!.buildNumber}'
                                          : '';
                                      return ProfileInfo(
                                        username: "AnymeZ",
                                        version: "v$version",
                                        subtitle:
                                            "Windows fork of AnymeX (based on $_upstreamBaseVersion)",
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  InfoCard(
                                    onTap: () async {
                                      await launchUrlHelper(_upstreamRepoUrl);
                                    },
                                    leading: const CircleAvatar(
                                      backgroundImage: NetworkImage(
                                          'https://avatars.githubusercontent.com/u/108048963?s=400&u=7f67531c27c5ebbbcde943f9576a0bfdb98909c8&v=4'),
                                    ),
                                    title: 'Original Author & Team (All Credit)',
                                    subtitle:
                                        'RyanYuuki & the AnymeX team created the core app, UI, and tracking engine.',
                                    trailing: IconButton(
                                      onPressed: () async {
                                        await launchUrlHelper(_upstreamRepoUrl);
                                      },
                                      icon: const Icon(Iconsax.code5),
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  InfoCard(
                                    onTap: () async {
                                      await launchUrlHelper(_forkMaintainerUrl);
                                    },
                                    leading: const CircleAvatar(
                                      backgroundImage: NetworkImage(
                                          'https://avatars.githubusercontent.com/u/280568437?v=4'),
                                    ),
                                    title: 'Windows Fork Maintainer',
                                    subtitle:
                                        'RAVEN (blackravenbackup-design) · Windows features, fixes, and builds.',
                                    trailing: IconButton(
                                      onPressed: () async {
                                        await launchUrlHelper(_forkRepoUrl);
                                      },
                                      icon: const Icon(
                                          HugeIcons.strokeRoundedGithub),
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Positioned(
                          top: -5,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                                width: 90,
                                height: 90,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.colorScheme.primary,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black
                                          .opaque(0.2, iReallyMeanIt: true),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const AnymeXAnimatedLogo(
                                  size: 70,
                                  autoPlay: true,
                                )),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer.opaque(0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: CustomSection(
                        icon: Icons.desktop_windows_rounded,
                        title: 'Added in AnymeZ (Windows)',
                        subtitle:
                            'Windows features added on top of upstream AnymeX $_upstreamBaseVersion',
                        items: _windowsForkFeatures
                            .map(
                              (feature) => CustomListTile(
                                leading: Icon(feature.icon),
                                title: feature.title,
                                subtitle: feature.subtitle,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                          color: context.colors.surfaceContainer.opaque(0.5),
                          borderRadius: BorderRadius.circular(12)),
                      child: CustomSection(
                        icon: Iconsax.link_circle,
                        title: context.l10n.social,
                        subtitle:
                            'Upstream AnymeX community channels',
                        items: [
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper(
                                  Get.find<Settings>().telegramUrl.value);
                            },
                            leading:
                                const Icon(HugeIcons.strokeRoundedTelegram),
                            title: context.l10n.telegram,
                          ),
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper(
                                  Get.find<Settings>().discordUrl.value);
                            },
                            leading: const Icon(HugeIcons.strokeRoundedDiscord),
                            title: context.l10n.discord,
                          ),
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper(
                                  'https://www.reddit.com/r/AnymeX_/');
                            },
                            leading: const Icon(HugeIcons.strokeRoundedReddit),
                            title: context.l10n.reddit,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer.opaque(0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: CustomSection(
                        icon: Iconsax.code_circle,
                        title: context.l10n.development,
                        subtitle: context.l10n.exploreTheProjectAndContribute,
                        items: [
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper(_forkRepoUrl);
                            },
                            leading: const Icon(HugeIcons.strokeRoundedGithub),
                            title: 'AnymeZ GitHub',
                            subtitle:
                                'Windows fork source code and releases (blackravenbackup-design/AnymeX)',
                          ),
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper('$_forkRepoUrl/issues');
                            },
                            leading: const Icon(Icons.bug_report),
                            title: 'AnymeZ Issues',
                            subtitle:
                                'Report bugs or request Windows fork features',
                          ),
                          CustomListTile(
                            onTap: () async {
                              await launchUrlHelper(_upstreamRepoUrl);
                            },
                            leading: const Icon(Iconsax.code5),
                            title: 'Upstream AnymeX (RyanYuuki)',
                            subtitle:
                                'Original repository and multi-platform project',
                          ),
                          CustomListTile(
                            onTap: () {
                              navigate(() => const ContributorsPage());
                            },
                            leading: const Icon(Icons.group_rounded),
                            title: 'Upstream Contributors',
                            subtitle:
                                'RyanYuuki and the AnymeX team who built the core app',
                          ),
                          CustomListTile(
                            onTap: () {
                              navigate(() => const SettingsDonation());
                            },
                            leading: const Icon(Icons.favorite_rounded,
                                color: Colors.pinkAccent),
                            title: 'Support Upstream AnymeX',
                            subtitle: context.l10n.donateViaUpiOrPaypalTo,
                          ),
                          CustomListTile(
                            onTap: () {
                              navigate(() => const _ForksPage());
                            },
                            leading: const Icon(Icons.call_split_rounded),
                            title: context.l10n.forks,
                            subtitle: context.l10n.communityForksOfAnymex,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer.opaque(0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: CustomSection(
                        icon: Iconsax.info_circle,
                        title: context.l10n.others,
                        subtitle: context.l10n.otherStuffs,
                        items: [
                          CustomListTile(
                            onTap: () async {
                              await showPolicySheet(context, PolicyType.tos);
                            },
                            leading: const Icon(HugeIcons.strokeRoundedPolicy),
                            title: context.l10n.termsOfServicePrivacyPolicy,
                          ),
                          CustomListTile(
                            onTap: () async {
                              await showPolicySheet(
                                  context, PolicyType.commentPolicy);
                            },
                            leading:
                                const Icon(HugeIcons.strokeRoundedAlertSquare),
                            title: context.l10n.commentPolicy,
                          ),
                          // CustomListTile(
                          //   onTap: () async {
                          //     await showPolicySheet(
                          //         context, PolicyType.watchTogetherPolicy);
                          //   },
                          //   leading: const Icon(Icons.people_rounded),
                          //   title: context.l10n.watchTogetherPolicy,
                          // ),
                          CustomListTile(
                            onTap: () async {
                              snackBar(context.l10n.checkingForUpdates);
                              Get.find<Settings>().checkForUpdates(context, manualCheck: true);
                            },
                            leading: const Icon(Icons.system_update),
                            title: context.l10n.checkForUpdates,
                            subtitle:
                                'Checks AnymeZ releases on blackravenbackup-design/AnymeX',
                          ),
                          CustomListTile(
                            leading: const Icon(Iconsax.toggle_on),
                            title: context.l10n.enableBetaUpdates,
                            subtitle: 'Checks AnymeZ pre-releases on GitHub',
                            trailing: Obx(
                              () => Switch(
                                value: Get.find<Settings>()
                                    .enableBetaUpdates
                                    .value,
                                onChanged: (value) {
                                  Get.find<Settings>()
                                      .saveBetaUpdateToggle(value);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                )
      ),
    );
  }
}

class _ForksPage extends StatelessWidget {
  const _ForksPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return AnymeXScaffold(
      body: Column(
        children: [
          NestedHeader(title: context.l10n.forks),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _forks.length,
              itemBuilder: (context, index) {
                final fork = _forks[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer.opaque(0.5),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.outlineVariant.withOpacity(0.35),
                      width: 1,
                    ),
                  ),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    onTap: () async => launchUrlHelper(fork.repoUrl),
                    leading: CircleAvatar(
                      backgroundImage:
                          CachedNetworkImageProvider(fork.devAvatarUrl),
                      backgroundColor: colors.primaryContainer,
                    ),
                    title: AnymeXText(
                      fork.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          fork.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withOpacity(0.6),
                          ),
                        ),
                        AnymeXText(
                          'by ${fork.devName}',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(HugeIcons.strokeRoundedGithub),
                          onPressed: () async => launchUrlHelper(fork.repoUrl),
                        ),
                        if (fork.discordUrl != null)
                          IconButton(
                            icon: const Icon(HugeIcons.strokeRoundedDiscord),
                            onPressed: () async =>
                                launchUrlHelper(fork.discordUrl!),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
