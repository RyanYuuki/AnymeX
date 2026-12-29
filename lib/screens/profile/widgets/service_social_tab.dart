import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_profile.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ServiceSocialTab extends StatefulWidget {
  final ServicesType serviceType;
  final Profile user;

  const ServiceSocialTab({
    super.key,
    required this.serviceType,
    required this.user,
  });

  @override
  State<ServiceSocialTab> createState() => _ServiceSocialTabState();
}

class _ServiceSocialTabState extends State<ServiceSocialTab> {
  String _relation = 'followers';
  bool _loading = true;
  List<_SocialUser> _users = [];

  List<String> get _tabs => widget.serviceType == ServicesType.trakt
      ? const ['followers', 'following', 'friends']
      : const ['followers', 'following'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServiceSocialTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceType != widget.serviceType ||
        oldWidget.user.id != widget.user.id) {
      _relation = 'followers';
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final handler = Get.find<ServiceHandler>();
    final out = <_SocialUser>[];

    try {
      switch (widget.serviceType) {
        case ServicesType.kitsu:
          final uid = widget.user.id ?? handler.kitsuService.auth.userId;
          if (uid != null && uid.isNotEmpty) {
            final byFollower = _relation == 'following';
            final res = await handler.kitsuService.api.fetchFollows(
              uid,
              byFollower: byFollower,
              limit: 40,
            );
            final data = (res?['data'] as List<dynamic>?) ?? const [];
            final included = (res?['included'] as List<dynamic>?) ?? const [];
            final userMap = <String, Map<String, dynamic>>{};
            for (final inc in included.whereType<Map<String, dynamic>>()) {
              if (inc['type'] == 'users' && inc['id'] != null) {
                userMap[inc['id'].toString()] = inc;
              }
            }
            for (final raw in data.whereType<Map<String, dynamic>>()) {
              final followId = raw['id']?.toString();
              final relKey = byFollower ? 'followed' : 'follower';
              final targetId =
                  raw['relationships']?[relKey]?['data']?['id']?.toString();
              final uObj = targetId != null ? userMap[targetId] : null;
              final attrs = (uObj?['attributes'] as Map<String, dynamic>?) ?? const {};
              final avatarMap = attrs['avatar'] as Map<String, dynamic>?;
              out.add(_SocialUser(
                id: targetId ?? followId ?? '',
                followId: followId,
                name: attrs['name']?.toString() ??
                    attrs['slug']?.toString() ??
                    'User',
                avatarUrl: avatarMap?['small']?.toString() ??
                    avatarMap?['medium']?.toString(),
                isFollowing: byFollower,
              ));
            }
          }
          break;
        case ServicesType.trakt:
          final list = await handler.traktService.api.fetchSocialList(
            'me',
            relation: _relation,
          );
          for (final raw in list) {
            final u = (raw['user'] as Map<String, dynamic>?) ?? raw;
            final slug = u['ids']?['slug']?.toString() ??
                u['username']?.toString() ??
                '';
            final avatar = u['images']?['avatar']?['full']?.toString();
            out.add(_SocialUser(
              id: slug,
              name: u['name']?.toString().isNotEmpty == true
                  ? u['name'].toString()
                  : (u['username']?.toString() ?? slug),
              subtitle: u['username']?.toString(),
              avatarUrl: avatar,
              isFollowing: _relation == 'following' || _relation == 'friends',
            ));
          }
          break;
        default:
          break;
      }
    } catch (_) {
    }

    if (mounted) {
      setState(() {
        _users = out;
        _loading = false;
      });
    }
  }

  Future<void> _toggleFollow(_SocialUser u) async {
    final handler = Get.find<ServiceHandler>();
    if (widget.serviceType == ServicesType.kitsu) {
      final meId = widget.user.id ?? handler.kitsuService.auth.userId;
      if (meId == null || meId.isEmpty) return;
      if (u.isFollowing && u.followId != null) {
        final ok = await handler.kitsuService.api.unfollowUser(u.followId!);
        if (ok && mounted) {
          setState(() {
            u.isFollowing = false;
            u.followId = null;
          });
          snackBar(context.l10n.serviceUnfollowedUser(u.name));
        }
      } else {
        final fid = await handler.kitsuService.api.followUser(
          currentUserId: meId,
          targetUserId: u.id,
        );
        if (fid != null && mounted) {
          setState(() {
            u.isFollowing = true;
            u.followId = fid;
          });
          snackBar(context.l10n.serviceFollowedUser(u.name));
        }
      }
    } else if (widget.serviceType == ServicesType.trakt) {
      final ok = u.isFollowing
          ? await handler.traktService.api.unfollowUser(u.id)
          : await handler.traktService.api.followUser(u.id);
      if (ok && mounted) {
        setState(() => u.isFollowing = !u.isFollowing);
        snackBar(u.isFollowing
            ? context.l10n.serviceFollowedUser(u.name)
            : context.l10n.serviceUnfollowedUser(u.name));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canWrite = widget.serviceType.profileCapabilities.supportsFollowWrite;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              style: SegmentedButton.styleFrom(
                backgroundColor: colors.surface,
                selectedBackgroundColor: colors.primaryContainer,
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              showSelectedIcon: false,
              segments: _tabs.map((tab) {
                final selected = _relation == tab;
                final label = tab == 'followers'
                    ? context.l10n.serviceFollowersTab
                    : tab == 'following'
                        ? context.l10n.followingStatus
                        : context.l10n.serviceFriendsTab;
                return ButtonSegment<String>(
                  value: tab,
                  label: AnymeXText(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                );
              }).toList(),
              selected: {_relation},
              onSelectionChanged: (sel) {
                final next = sel.first;
                if (_relation == next) return;
                setState(() => _relation = next);
                _load();
              },
            ),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_users.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: AnymeXText(
                  context.l10n.serviceNoRelationFound(_relation),
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            ..._users.map((u) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.outlineVariant.opaque(0.25, iReallyMeanIt: true),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (u.avatarUrl != null && u.avatarUrl!.isNotEmpty)
                        AnymeXImage(
                          imageUrl: u.avatarUrl!,
                          width: 40,
                          height: 40,
                          radius: 20,
                          fit: BoxFit.cover,
                        )
                      else
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: colors.surfaceContainerHighest,
                          child: const Icon(Icons.person_rounded, size: 20),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(u.name, variant: TextVariant.semiBold, size: 14),
                            if (u.subtitle != null && u.subtitle!.isNotEmpty)
                              AnymeXText(
                                '@${u.subtitle}',
                                size: 12,
                                color: colors.onSurfaceVariant,
                              ),
                          ],
                        ),
                      ),
                      if (canWrite && u.id.isNotEmpty)
                        OutlinedButton(
                          onPressed: () => _toggleFollow(u),
                          child: AnymeXText(
                            u.isFollowing
                                ? context.l10n.unfollowAction
                                : context.l10n.followAction,
                            size: 12,
                          ),
                        ),
                    ],
                  ),
                )),
          const SizedBox(height: 100),
        ],
      ),
    );
  }
}

class _SocialUser {
  final String id;
  String? followId;
  final String name;
  final String? subtitle;
  final String? avatarUrl;
  bool isFollowing;

  _SocialUser({
    required this.id,
    this.followId,
    required this.name,
    this.subtitle,
    this.avatarUrl,
    this.isFollowing = false,
  });
}
