import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/screens/community/user_recommendations_page.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/recommend_sheet.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

class ReasonsSheet extends StatefulWidget {
  final CommunityMedia item;
  final ItemType mediaItemType;
  final String? voteMediaType;
  final String? voteMediaId;

  const ReasonsSheet({
    super.key,
    required this.item,
    required this.mediaItemType,
    this.voteMediaType,
    this.voteMediaId,
  });

  static void show(
    BuildContext context, {
    required CommunityMedia item,
    required ItemType mediaItemType,
    String? voteMediaType,
    String? voteMediaId,
  }) {
    AnymeXSheet.custom(
      ReasonsSheet(
        item: item,
        mediaItemType: mediaItemType,
        voteMediaType: voteMediaType,
        voteMediaId: voteMediaId,
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  State<ReasonsSheet> createState() => _ReasonsSheetState();
}

class _ReasonsSheetState extends State<ReasonsSheet> {
  // Admin check
  bool _isAdmin = false;
  bool _adminLoading = true;

  // Vote state
  VoteResult? _votes;
  String? _userVote;
  bool _voteLoading = false;

  ServiceHandler get _sh => Get.find<ServiceHandler>();

  @override
  void initState() {
    super.initState();
    _runAdminCheck();
    if (CommunityService.votingEnabled &&
        widget.voteMediaType != null &&
        widget.voteMediaId != null) {
      _loadVotes();
    }
  }

  // ─────────────────────────────────────────────
  // Current-user helpers
  // ─────────────────────────────────────────────

  int? get _myId {
    final profile = _sh.profileData.value;
    return int.tryParse(profile.id ?? '');
  }

  ServicesType get _serviceType => _sh.serviceType.value;

  bool _isMyReason(ReasonEntry reason) {
    final myId = _myId;
    if (myId == null) return false;
    return reason.userIdFor(_serviceType) == myId;
  }

  bool get _hasMyReason {
    return widget.item.reasons.any(_isMyReason);
  }

  /// Same visibility logic as RecommendIconButton:
  /// hidden when bot env vars not set OR user not logged in.
  bool get _canAddRecommendation =>
      CommunityService.votingEnabled && _sh.isLoggedIn.value;

  // ─────────────────────────────────────────────
  // Admin check
  // ─────────────────────────────────────────────

  Future<void> _runAdminCheck() async {
    final profile = _sh.profileData.value;
    final isAdmin = await CommunityService.checkIsAdmin(
      serviceType: _serviceType,
      profile: profile,
    );
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
      _adminLoading = false;
    });
  }

  // ─────────────────────────────────────────────
  // Voting
  // ─────────────────────────────────────────────

  Future<void> _loadVotes() async {
    final profile = _sh.profileData.value;
    int? anilistId;
    int? malId;
    int? simklId;

    if (_serviceType == ServicesType.anilist) {
      anilistId = int.tryParse(profile.id ?? '');
    } else if (_serviceType == ServicesType.mal) {
      malId = int.tryParse(profile.id ?? '');
    } else if (_serviceType == ServicesType.simkl) {
      simklId = int.tryParse(profile.id ?? '');
    }

    final result = await CommunityService.fetchVotes(
      widget.voteMediaType!,
      widget.voteMediaId!,
      anilistUserId: anilistId,
      malUserId: malId,
      simklUserId: simklId,
    );
    if (mounted) {
      setState(() {
        _votes = result;
        if (result != null) _userVote = result.userVote;
      });
    }
  }

  Future<void> _castVote(String direction) async {
    if (_voteLoading) return;

    final profile = _sh.profileData.value;
    int? anilistId;
    int? malId;
    int? simklId;
    String displayName = 'User';

    if (_serviceType == ServicesType.anilist) {
      anilistId = int.tryParse(profile.id ?? '');
      displayName = profile.name ?? 'User';
    } else if (_serviceType == ServicesType.mal) {
      malId = int.tryParse(profile.id ?? '');
      displayName = profile.name ?? 'User';
    } else if (_serviceType == ServicesType.simkl) {
      simklId = int.tryParse(profile.id ?? '');
      displayName = profile.name ?? 'User';
    }

    if (anilistId == null && malId == null && simklId == null) return;

    setState(() => _voteLoading = true);

    final result = await CommunityService.castVote(
      mediaType: widget.voteMediaType!,
      mediaId: widget.voteMediaId!,
      direction: direction,
      anilistUserId: anilistId,
      malUserId: malId,
      simklUserId: simklId,
      displayName: displayName,
    );

    if (mounted) {
      setState(() {
        _voteLoading = false;
        if (result != null) {
          _votes = result;
          _userVote = result.userVote;
        }
      });
    }
  }

  // ─────────────────────────────────────────────
  // Edit / Delete
  // ─────────────────────────────────────────────

  Future<void> _editReason(ReasonEntry reason) async {
    await AnymeXSheet.custom(
      EditReasonForm(
        initialText: reason.text,
        onSave: (newReason) async {
          final profile = _sh.profileData.value;
          final error = await CommunityService.editReason(
            mediaType: widget.voteMediaType ?? 'anime',
            mediaId: widget.voteMediaId ?? widget.item.media.id.toString(),
            newReason: newReason,
            serviceType: _serviceType,
            profile: profile,
          );

          if (!mounted) return;
          if (error == null) {
            successSnackBar(context.l10n.reasonUpdated);
          } else {
            errorSnackBar(error);
          }
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  Future<void> _deleteReason() async {
    bool confirmed = false;
    await AnymeXDialog(
      title: context.l10n.deleteReason,
      message: _isAdmin
          ? context.l10n.thisReasonWillBeDeletedImmediately
          : context.l10n.deletionRequestSentToAdmins,
      confirmText: context.l10n.delete,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        confirmed = true;
      },
    ).show(context);
    if (!confirmed) return;

    final profile = _sh.profileData.value;
    final (error, pending) = await CommunityService.deleteReasonWithStatus(
      mediaType: widget.voteMediaType ?? 'anime',
      mediaId: widget.voteMediaId ?? widget.item.media.id.toString(),
      serviceType: _serviceType,
      profile: profile,
      isAdmin: _isAdmin,
    );

    if (!mounted) return;
    if (error == null) {
      if (pending) {
        successSnackBar(context.l10n.deletionRequestSentToAdminsFor);
      } else {
        successSnackBar(context.l10n.reasonDeleted);
      }
      Navigator.of(context).pop();
    } else {
      errorSnackBar(error);
    }
  }

  // ─────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reasons = widget.item.reasons;
    final showVoteBar = CommunityService.votingEnabled &&
        widget.voteMediaType != null &&
        widget.voteMediaId != null;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(colors),
          const SizedBox(height: 16),
          // Reasons list
          Expanded(
            child: reasons.isEmpty
                ? _buildEmptyState(colors)
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: reasons.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: EdgeInsets.only(
                            bottom: index < reasons.length - 1 ? 10 : 0),
                        child: _buildReasonCard(colors, reasons[index], index),
                      );
                    },
                  ),
          ),
          // Bottom section: vote bar + add button
          if (showVoteBar || _canAddRecommendation)
            _buildBottomSection(colors, showVoteBar),
        ],
      ),
    );
  }

  Widget _buildHeader(ColorScheme colors) {
    final item = widget.item;
    final posterUrl = item.media.poster;
    final title = item.displayTitle;
    final count = item.reasonCount;

    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: AnymeXImage(
            imageUrl: posterUrl,
            width: 40,
            height: 56,
            radius: 8,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXText(
                title,
                variant: TextVariant.bold,
                size: 14,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              AnymeXText(
                count == 1
                    ? context.l10n.n1Recommendation
                    : context.l10n.recommendations2(count.toString()),
                size: 12,
                color: colors.onSurfaceVariant,
                variant: TextVariant.semiBold,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.close_rounded, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildEmptyState(ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.rate_review_outlined,
                size: 48, color: colors.onSurfaceVariant.opaque(0.4, iReallyMeanIt: true)),
            const SizedBox(height: 16),
            AnymeXText(context.l10n.noRecommendationsYet,
              size: 14,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 6),
            AnymeXText(context.l10n.beTheFirstToRecommendThis,
              size: 12,
              color: colors.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReasonCard(ColorScheme colors, ReasonEntry reason, int index) {
    final isMine = _isMyReason(reason);
    final canEditOrDelete = isMine || (_isAdmin && !_adminLoading);

    final serviceType = _serviceType;
    final username = reason.usernameFor(serviceType) ?? 'Unknown';
    final avatarUrl = reason.avatarFor(serviceType);
    final fallbackLetter =
        username.trim().isNotEmpty ? username.trim()[0] : '?';

    // Navigate to THIS reason author's profile (not the entry-level author)
    void navigateProfile() {
      if (reason.user != null) {
        navigateToReasonAuthorProfile(reason, serviceType);
      }
    }

    void navigateUserRecs() {
      if (reason.user != null) {
        navigate(() => UserRecommendationsPage(user: reason.user!));
      }
    }

    final hasValidProfile = reason.user?.userIdFor(serviceType) != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMine
            ? colors.primaryContainer.opaque(0.25, iReallyMeanIt: true)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border:
            isMine ? Border.all(color: colors.primary.opaque(0.2, iReallyMeanIt: true)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author row
          Row(
            children: [
              // Avatar
              AnymeXDecoratedAvatar(
                avatarUrl: avatarUrl,
                size: 36,
              ),
              const SizedBox(width: 10),
              // Username + date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: hasValidProfile ? navigateProfile : null,
                      onLongPress: reason.user != null ? navigateUserRecs : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: AnymeXText(username,
                              variant: TextVariant.semiBold,
                              size: 13,
                              color:
                                  hasValidProfile ? colors.primary : colors.onSurface,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (reason.user?.isAdmin == true) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.verified_rounded,
                                size: 14, color: colors.primary),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (reason.addedAt != null) ...[
                          AnymeXText(_formatDate(reason.addedAt!),
                            size: 11,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                        if (reason.editedAt != null) ...[
                          if (reason.addedAt != null) const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              border: Border.all(
                                  color: colors.outlineVariant, width: 0.5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: AnymeXText(context.l10n.edited,
                              size: 9,
                              color: colors.onSurfaceVariant,
                              variant: TextVariant.semiBold,
                            ),
                          ),
                        ],
                        if (isMine) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.opaque(0.4, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: AnymeXText(context.l10n.you,
                              size: 9,
                              color: colors.primary,
                              variant: TextVariant.semiBold,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Reason text
          if (reason.text.isNotEmpty) ...[
            const SizedBox(height: 10),
            AnymeXText(
              reason.text,
                maxLines: 9999,

              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: colors.onSurface,
                height: 1.5,
              ),
            ),
          ],
          // Edit / Delete buttons
          if (canEditOrDelete) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _editReason(reason),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_rounded,
                              size: 14, color: colors.onSurfaceVariant),
                          const SizedBox(width: 3),
                          AnymeXText(context.l10n.edit,
                            size: 11,
                            color: colors.onSurfaceVariant,
                            variant: TextVariant.semiBold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _deleteReason,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              size: 14, color: colors.error),
                          const SizedBox(width: 3),
                          AnymeXText(context.l10n.delete,
                            size: 11,
                            color: colors.error,
                            variant: TextVariant.semiBold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomSection(ColorScheme colors, bool showVoteBar) {
    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.opaque(0.3, iReallyMeanIt: true)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Vote bar
          if (showVoteBar) ...[
            _buildVoteBar(colors),
            if (_canAddRecommendation && !_hasMyReason) const SizedBox(height: 10),
          ],
          // Add recommendation button — hidden when not logged in or bot env not set
          if (_canAddRecommendation && !_hasMyReason)
            AnymeXButton(
              width: double.infinity,
              height: 46,
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.of(context).pop();
                RecommendSheet.show(
                  context,
                  widget.item.media,
                  widget.mediaItemType,
                  existingEntry: widget.item.rawJson,
                );
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, size: 18, color: colors.onPrimary),
                  const SizedBox(width: 6),
                  AnymeXText(
                    context.l10n.addYourRecommendation,
                    variant: TextVariant.semiBold,
                    color: colors.onPrimary,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVoteBar(ColorScheme colors) {
    final upvotes = _votes?.upvotes ?? 0;
    final downvotes = _votes?.downvotes ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outline.opaque(0.12, iReallyMeanIt: true)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: _voteLoading
          ? const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: AnymeXProgressIndicator(),
              ),
            )
          : Row(
              children: [
                AnymeXText(context.l10n.wasThisHelpful,
                  size: 13,
                  color: colors.onSurfaceVariant,
                  variant: TextVariant.semiBold,
                ),
                const Spacer(),
                _ReasonsVoteButton(
                  icon: Icons.thumb_up_rounded,
                  count: upvotes,
                  active: _userVote == 'up',
                  isUpvote: true,
                  onTap: () => _castVote('up'),
                ),
                const SizedBox(width: 12),
                _ReasonsVoteButton(
                  icon: Icons.thumb_down_rounded,
                  count: downvotes,
                  active: _userVote == 'down',
                  isUpvote: false,
                  onTap: () => _castVote('down'),
                ),
              ],
            ),
    );
  }

  // ─────────────────────────────────────────────
  // Date formatting
  // ─────────────────────────────────────────────

  String _formatDate(String isoString) {
    try {
      final dateTime = DateTime.parse(isoString);
      return DateFormat('MMM d, yyyy').format(dateTime);
    } catch (_) {
      return isoString;
    }
  }
}

// ─────────────────────────────────────────────
// Helper widgets
// ─────────────────────────────────────────────

class EditReasonForm extends StatefulWidget {
  final String initialText;
  final String? hintText;
  final Future<void> Function(String newReason) onSave;

  const EditReasonForm({
    super.key,
    required this.initialText,
    this.hintText,
    required this.onSave,
  });

  @override
  State<EditReasonForm> createState() => _EditReasonFormState();
}

class _EditReasonFormState extends State<EditReasonForm> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.edit_rounded, color: colors.tertiary, size: 20),
            const SizedBox(width: 8),
            AnymeXText(
              context.l10n.editReason,
              variant: TextVariant.semiBold,
              size: 15,
              color: colors.onSurface,
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 700,
          autofocus: true,
          decoration: InputDecoration(
            hintText: widget.hintText ?? context.l10n.whyAreYouRecommendingThisMin,
            filled: true,
            fillColor: colors.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.primary, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AnymeXButton(
          width: double.infinity,
          height: 46,
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            final newReason = _controller.text.trim();
            if (newReason.length < 30) {
              warningSnackBar(context.l10n.pleaseWriteAtLeast30Characters);
              return;
            }
            Navigator.of(context).pop();
            widget.onSave(newReason);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.save_rounded, size: 18, color: colors.onPrimary),
              const SizedBox(width: 6),
              AnymeXText(
                context.l10n.saveChanges2,
                variant: TextVariant.semiBold,
                color: colors.onPrimary,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReasonsVoteButton extends StatelessWidget {
  final IconData icon;
  final int count;
  final bool active;
  final bool isUpvote;
  final VoidCallback onTap;

  const _ReasonsVoteButton({
    required this.icon,
    required this.count,
    required this.active,
    required this.isUpvote,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final activeColor = isUpvote ? colors.primary : colors.error;
    final activeBgColor = isUpvote
        ? colors.primary.opaque(0.15, iReallyMeanIt: true)
        : colors.error.opaque(0.15, iReallyMeanIt: true);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? activeBgColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border:
                active ? Border.all(color: activeColor.opaque(0.2, iReallyMeanIt: true)) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.1 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                child: Icon(
                  icon,
                  size: 18,
                  color: active ? activeColor : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              AnymeXText('$count',
                size: 13,
                color: active ? activeColor : colors.onSurfaceVariant,
                variant: TextVariant.semiBold,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
