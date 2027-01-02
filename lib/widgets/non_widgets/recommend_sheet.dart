import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/community_service.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/non_widgets/reasons_sheet.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';

class RecommendSheet extends StatefulWidget {
  final Media media;
  final ItemType mediaItemType;

  /// Pre-existing entry data from the media peek popup (skips API check).
  final Map<String, dynamic>? existingEntry;

  const RecommendSheet({
    super.key,
    required this.media,
    required this.mediaItemType,
    this.existingEntry,
  });

  static void show(BuildContext context, Media media, ItemType mediaItemType,
      {Map<String, dynamic>? existingEntry}) {
    AnymeXSheet.custom(
      RecommendSheet(
        media: media,
        mediaItemType: mediaItemType,
        existingEntry: existingEntry,
      ),
      context,
      showDragHandle: true,
    );
  }

  @override
  State<RecommendSheet> createState() => _RecommendSheetState();
}

class _RecommendSheetState extends State<RecommendSheet> {
  Object? _checkResult;
  bool _isAdmin = false;
  bool _submitting = false;
  final _reasonController = TextEditingController();

  ServiceHandler get _sh => Get.find<ServiceHandler>();

  String get _botMediaType {
    final t = widget.media.type.toUpperCase();
    if (t == 'MANGA') return 'manga';
    if (t == 'MOVIE') return 'movie';
    if (t == 'SERIES') return 'show';
    return 'anime';
  }

  (String id, String idType) get _idAndType {
    final serviceType = widget.media.serviceType;
    if (serviceType == ServicesType.simkl) {
      final rawId = widget.media.id.split('*').first;
      return (rawId, 'simkl');
    }
    if (serviceType == ServicesType.mal) {
      return (widget.media.id, 'mal');
    }
    return (widget.media.id, 'anilist');
  }

  @override
  void initState() {
    super.initState();
    if (widget.existingEntry != null) {
      // Use pre-existing entry data — skip API check
      _checkResult = widget.existingEntry;
    } else {
      _runCheck();
    }
    _runAdminCheck();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _runCheck() async {
    final (id, idType) = _idAndType;
    final entry = await CommunityService.checkIfExists(
      mediaType: _botMediaType,
      id: id,
      idType: idType,
    );
    if (!mounted) return;
    setState(() {
      _checkResult = entry ?? false;
    });
  }

  Future<void> _runAdminCheck() async {
    final isAdmin = await CommunityService.checkIsAdmin(
      serviceType: _sh.serviceType.value,
      profile: _sh.profileData.value,
    );
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
    });
  }

  Future<void> _submit() async {
    final reason = _reasonController.text.trim();
    if (reason.length < 30) {
      warningSnackBar(context.l10n.pleaseWriteAtLeast30Characters);
      return;
    }

    setState(() => _submitting = true);

    final serviceType = _sh.serviceType.value;
    final profile = _sh.profileData.value;

    final error = await CommunityService.submitRecommendation(
      media: widget.media,
      reason: reason,
      serviceType: serviceType,
      profile: profile,
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (error == null) {
      successSnackBar(context.l10n.recommendationSubmitted);
      if (_checkResult is Map) {
        // Adding a reason to an existing entry — refresh instead of pop
        _reasonController.clear();
        _runCheck();
      } else {
        Navigator.of(context).pop();
      }
    } else {
      errorSnackBar(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _buildBody(colors);
  }

  Widget _buildBody(ColorScheme colors) {
    if (!CommunityService.votingEnabled) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Icon(Icons.link_off_rounded,
                size: 40, color: colors.onSurfaceVariant),
            const SizedBox(height: 12),
            AnymeXText(
              context.l10n.botUrlNotConfigured,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_checkResult == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: AnymeXProgressIndicator()),
      );
    }

    if (_checkResult is Map) {
      return _buildAlreadyAdded(colors, _checkResult as Map<String, dynamic>);
    }

    return _buildSubmitForm(colors);
  }

  bool _isOwner(Map<String, dynamic> entry) {
    final user = entry['user'] as Map<String, dynamic>? ?? {};
    final serviceType = _sh.serviceType.value;
    final profile = _sh.profileData.value;
    final myId = int.tryParse(profile.id ?? '');
    if (myId == null) return false;

    if (serviceType == ServicesType.anilist) {
      final al = user['anilist'] as Map<String, dynamic>?;
      return al != null && al['id'] == myId;
    } else if (serviceType == ServicesType.mal) {
      final mal = user['mal'] as Map<String, dynamic>?;
      return mal != null && mal['id'] == myId;
    } else if (serviceType == ServicesType.simkl) {
      final simkl = user['simkl'] as Map<String, dynamic>?;
      return simkl != null && simkl['id'] == myId;
    }
    return false;
  }

  /// Normalize old-format entries (no `reasons[]` array) into new format in-memory.
  /// Old format has top-level `reason` + `user`; new format has `reasons[]` array.
  static Map<String, dynamic> _ensureMigrated(Map<String, dynamic> entry) {
    final reasons = entry['reasons'] as List<dynamic>?;
    if (reasons != null && reasons.isNotEmpty) {
      return entry; // already new format
    }

    final text = entry['reason']?.toString() ?? '';
    final user = entry['user'] as Map<String, dynamic>?;
    if (text.isEmpty && user == null) return entry; // nothing to migrate

    final migrated = Map<String, dynamic>.from(entry);
    migrated['reasons'] = [
      {
        'user': user ?? {},
        'author': entry['author']?.toString(),
        'text': text,
        'added_at': null,
      },
    ];
    return migrated;
  }

  bool _userHasReason(Map<String, dynamic> entry) {
    final migrated = _ensureMigrated(entry);
    final reasonsList = migrated['reasons'] as List<dynamic>?;
    if (reasonsList == null || reasonsList.isEmpty) return false;

    final serviceType = _sh.serviceType.value;
    final profile = _sh.profileData.value;
    final myId = int.tryParse(profile.id ?? '');
    if (myId == null) return false;

    for (final r in reasonsList) {
      final reason = r as Map<String, dynamic>;
      final user = reason['user'] as Map<String, dynamic>? ?? {};

      if (serviceType == ServicesType.anilist) {
        final al = user['anilist'] as Map<String, dynamic>?;
        if (al != null && al['id'] == myId) return true;
      } else if (serviceType == ServicesType.mal) {
        final mal = user['mal'] as Map<String, dynamic>?;
        if (mal != null && mal['id'] == myId) return true;
      } else if (serviceType == ServicesType.simkl) {
        final simkl = user['simkl'] as Map<String, dynamic>?;
        if (simkl != null && simkl['id'] == myId) return true;
      }
    }
    // Old format: if reasons has one entry and no user matched, check entry-level user as fallback
    if (reasonsList.length == 1 && entry['user'] != null) {
      final topUser = entry['user'] as Map<String, dynamic>;
      if (serviceType == ServicesType.anilist) {
        final al = topUser['anilist'] as Map<String, dynamic>?;
        if (al != null && al['id'] == myId) return true;
      } else if (serviceType == ServicesType.mal) {
        final mal = topUser['mal'] as Map<String, dynamic>?;
        if (mal != null && mal['id'] == myId) return true;
      } else if (serviceType == ServicesType.simkl) {
        final simkl = topUser['simkl'] as Map<String, dynamic>?;
        if (simkl != null && simkl['id'] == myId) return true;
      }
    }
    return false;
  }

  Map<String, dynamic>? _findUserReason(Map<String, dynamic> entry) {
    final migrated = _ensureMigrated(entry);
    final reasonsList = migrated['reasons'] as List<dynamic>?;
    if (reasonsList == null || reasonsList.isEmpty) return null;

    final serviceType = _sh.serviceType.value;
    final profile = _sh.profileData.value;
    final myId = int.tryParse(profile.id ?? '');
    if (myId == null) return null;

    for (final r in reasonsList) {
      final reason = r as Map<String, dynamic>;
      final user = reason['user'] as Map<String, dynamic>? ?? {};

      if (serviceType == ServicesType.anilist) {
        final al = user['anilist'] as Map<String, dynamic>?;
        if (al != null && al['id'] == myId) return reason;
      } else if (serviceType == ServicesType.mal) {
        final mal = user['mal'] as Map<String, dynamic>?;
        if (mal != null && mal['id'] == myId) return reason;
      } else if (serviceType == ServicesType.simkl) {
        final simkl = user['simkl'] as Map<String, dynamic>?;
        if (simkl != null && simkl['id'] == myId) return reason;
      }
    }
    // Old format fallback: if single reason and no per-reason user matched, use entry-level user
    if (reasonsList.length == 1 && entry['user'] != null) {
      final topUser = entry['user'] as Map<String, dynamic>;
      if (serviceType == ServicesType.anilist) {
        final al = topUser['anilist'] as Map<String, dynamic>?;
        if (al != null && al['id'] == myId) {
          return reasonsList[0] as Map<String, dynamic>;
        }
      } else if (serviceType == ServicesType.mal) {
        final mal = topUser['mal'] as Map<String, dynamic>?;
        if (mal != null && mal['id'] == myId) {
          return reasonsList[0] as Map<String, dynamic>;
        }
      } else if (serviceType == ServicesType.simkl) {
        final simkl = topUser['simkl'] as Map<String, dynamic>?;
        if (simkl != null && simkl['id'] == myId) {
          return reasonsList[0] as Map<String, dynamic>;
        }
      }
    }
    return null;
  }

  Future<void> _editReason(String currentReason) async {
    await AnymeXSheet.custom(
      EditReasonForm(
        initialText: currentReason,
        hintText: context.l10n.whyAreYouRecommendingThisMin,
        onSave: (newReason) async {
          final error = await CommunityService.editReason(
            mediaType: _botMediaType,
            mediaId: _idAndType.$1,
            newReason: newReason,
            serviceType: _sh.serviceType.value,
            profile: _sh.profileData.value,
            isAdmin: _isAdmin,
          );
          if (error == null) {
            successSnackBar(Get.context!.l10n.reasonUpdated);
            _runCheck();
          } else {
            errorSnackBar(error);
          }
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  Future<void> _deleteEntry() async {
    bool confirmed = false;
    await AnymeXDialog(
      title: context.l10n.deleteRecommendation,
      message: _isAdmin
          ? context.l10n.entryDeletedImmediately
          : context.l10n.deletionRequestSentToAdmins,
      confirmText: context.l10n.delete,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        confirmed = true;
      },
    ).show(context);
    if (!confirmed) return;

    final (error, pending) = await CommunityService.deleteEntryWithStatus(
      mediaType: _botMediaType,
      mediaId: _idAndType.$1,
      serviceType: _sh.serviceType.value,
      profile: _sh.profileData.value,
      isAdmin: _isAdmin,
    );

    if (error == null) {
      if (pending) {
        successSnackBar(Get.context!.l10n.deletionRequestSentToAdminsFor);
      } else {
        successSnackBar(Get.context!.l10n.entryDeleted(_idAndType.$2));
      }
      if (mounted) Navigator.of(context).pop();
    } else {
      errorSnackBar(error);
    }
  }

  Future<void> _deleteReason() async {
    bool confirmed = false;
    await AnymeXDialog(
      title: context.l10n.removeYourReason,
      message: _isAdmin
          ? context.l10n.reasonRemovedImmediately
          : context.l10n.removalRequestSentToAdmins,
      confirmText: context.l10n.remove,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        confirmed = true;
      },
    ).show(context);
    if (!confirmed) return;

    final (error, pending) = await CommunityService.deleteReasonWithStatus(
      mediaType: _botMediaType,
      mediaId: _idAndType.$1,
      serviceType: _sh.serviceType.value,
      profile: _sh.profileData.value,
      isAdmin: _isAdmin,
    );

    if (error == null) {
      if (pending) {
        successSnackBar(Get.context!.l10n.removalRequestSentToAdminsFor);
      } else {
        successSnackBar(Get.context!.l10n.yourReasonHasBeenRemoved);
      }
      _runCheck();
    } else {
      errorSnackBar(error);
    }
  }

  Future<void> _editOtherReason(Map<String, dynamic> reason) async {
    final currentText = reason['text']?.toString() ?? '';
    await AnymeXSheet.custom(
      EditReasonForm(
        initialText: currentText,
        hintText: context.l10n.editRecommendationReasonMin30Chars,
        onSave: (newReason) async {
          final error = await CommunityService.editReason(
            mediaType: _botMediaType,
            mediaId: _idAndType.$1,
            newReason: newReason,
            serviceType: _sh.serviceType.value,
            profile: _sh.profileData.value,
            isAdmin: true,
          );
          if (error == null) {
            successSnackBar(Get.context!.l10n.reasonUpdated);
            _runCheck();
          } else {
            errorSnackBar(error);
          }
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  Future<void> _deleteOtherReason(Map<String, dynamic> reason) async {
    bool confirmed = false;
    await AnymeXDialog(
      title: context.l10n.deleteReason,
      message: context.l10n.thisReasonWillBeDeletedImmediately,
      confirmText: context.l10n.delete,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        confirmed = true;
      },
    ).show(context);

    if (!confirmed) return;

    final error = await CommunityService.deleteReason(
      mediaType: _botMediaType,
      mediaId: _idAndType.$1,
      serviceType: _sh.serviceType.value,
      profile: _sh.profileData.value,
      isAdmin: true,
    );

    if (error == null) {
      successSnackBar(Get.context!.l10n.reasonDeleted);
      _runCheck();
    } else {
      errorSnackBar(error);
    }
  }

  Widget _buildAlreadyAdded(ColorScheme colors, Map<String, dynamic> entry) {
    // Migrate old format (no reasons[]) → new format in-memory for uniform handling
    final migrated = _ensureMigrated(entry);
    final serviceType = widget.media.serviceType;

    // Current user's info
    final profile = _sh.profileData.value;
    final myAvatar = profile.avatar;
    final myId = int.tryParse(profile.id ?? '');

    // Check user state
    final userHasReason = _userHasReason(entry);
    final userReason = _findUserReason(entry);
    final isOwner = _isOwner(entry);
    final canEditOrDelete = isOwner || _isAdmin;

    // User reason's avatar (if available from reason's own user block)
    String? userReasonAvatar;
    if (userReason != null) {
      final rUser = userReason['user'] as Map<String, dynamic>? ?? {};
      final rService = serviceType == ServicesType.simkl
          ? rUser['simkl'] as Map<String, dynamic>?
          : serviceType == ServicesType.mal
              ? (rUser['mal'] as Map<String, dynamic>? ??
                  rUser['anilist'] as Map<String, dynamic>?)
              : (rUser['anilist'] as Map<String, dynamic>? ??
                  rUser['mal'] as Map<String, dynamic>?);
      userReasonAvatar = rService?['avatar']?.toString();
    }
    // For old format: also check entry-level user for avatar
    if (userReasonAvatar == null && userReason == null && userHasReason) {
      final topUser = entry['user'] as Map<String, dynamic>? ?? {};
      final tService = serviceType == ServicesType.simkl
          ? topUser['simkl'] as Map<String, dynamic>?
          : serviceType == ServicesType.mal
              ? (topUser['mal'] as Map<String, dynamic>? ??
                  topUser['anilist'] as Map<String, dynamic>?)
              : (topUser['anilist'] as Map<String, dynamic>? ??
                  topUser['mal'] as Map<String, dynamic>?);
      userReasonAvatar = tService?['avatar']?.toString();
    }
    // Prefer avatar from the reason's own user block, then current profile
    final myDisplayAvatar = userReasonAvatar ?? myAvatar;
    final poster = entry['poster']?.toString() ?? widget.media.poster;
    final title = entry['title']?.toString() ?? widget.media.title;

    // Get other users' reasons (filter by user ID, not text)
    final reasonsList = (migrated['reasons'] as List<dynamic>?) ?? [];
    final otherReasons = reasonsList.where((r) {
      final reasonMap = r as Map<String, dynamic>;
      final rUser = reasonMap['user'] as Map<String, dynamic>? ?? {};
      if (serviceType == ServicesType.anilist) {
        final al = rUser['anilist'] as Map<String, dynamic>?;
        if (al != null && al['id'] == myId) return false;
      } else if (serviceType == ServicesType.mal) {
        final mal = rUser['mal'] as Map<String, dynamic>?;
        if (mal != null && mal['id'] == myId) return false;
      } else if (serviceType == ServicesType.simkl) {
        final simkl = rUser['simkl'] as Map<String, dynamic>?;
        if (simkl != null && simkl['id'] == myId) return false;
      }
      return true;
    }).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header with poster and title
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AnymeXImage(
                  imageUrl: poster,
                  width: 48,
                  height: 68,
                  fit: BoxFit.cover,
                  radius: 0,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: colors.onSurface),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.check_circle_rounded,
                            size: 14, color: colors.primary),
                        const SizedBox(width: 4),
                        AnymeXText(context.l10n.alreadyRecommended,
                            style:
                                TextStyle(fontSize: 12, color: colors.primary)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // User's reason or add form
          if (userHasReason && userReason != null) ...[
            // Show user's own reason
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.primaryContainer.opaque(0.3, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnymeXDecoratedAvatar(
                        avatarUrl: myDisplayAvatar,
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                      AnymeXText(context.l10n.yourRecommendation,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: colors.onSurface)),
                    ],
                  ),
                  if (userReason['text']?.toString().isNotEmpty == true) ...[
                    const SizedBox(height: 8),
                    AnymeXText(
                      '"${userReason['text']}"',
                      style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                          height: 1.5),
                    ),
                  ],
                  if (canEditOrDelete) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AnymeXButton(
                            onTap: () => _editReason(
                                userReason['text']?.toString() ?? ''),
                            variant: ButtonVariant.outline,
                            elevation: 0,
                            width: double.infinity,
                            height: 42,
                            foregroundColor: colors.primary,
                            borderColor: colors.primary.opaque(0.35, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.edit_rounded,
                                    size: 16, color: colors.primary),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: AnymeXText(
                                    context.l10n.editReason,
                                    variant: TextVariant.semiBold,
                                    size: 13,
                                    color: colors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AnymeXButton(
                            onTap: _deleteReason,
                            elevation: 0,
                            width: double.infinity,
                            height: 42,
                            backgroundColor: colors.error,
                            foregroundColor: colors.onError,
                            borderRadius: BorderRadius.circular(12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 16, color: colors.onError),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: AnymeXText(
                                    context.l10n.remove,
                                    variant: TextVariant.semiBold,
                                    size: 13,
                                    color: colors.onError,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            // Show "Add Your Recommendation" form
            _buildAddReasonForm(colors),
          ],

          // Other users' recommendations
          if (otherReasons.isNotEmpty) ...[
            const SizedBox(height: 16),
            AnymeXText(context.l10n.otherRecommendations,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: colors.onSurfaceVariant)),
            const SizedBox(height: 8),
            ...otherReasons.map((r) {
              final reason = r as Map<String, dynamic>;
              final reasonUser = reason['user'] as Map<String, dynamic>? ?? {};
              final rService = serviceType == ServicesType.simkl
                  ? reasonUser['simkl'] as Map<String, dynamic>?
                  : serviceType == ServicesType.mal
                      ? (reasonUser['mal'] as Map<String, dynamic>? ??
                          reasonUser['anilist'] as Map<String, dynamic>?)
                      : (reasonUser['anilist'] as Map<String, dynamic>? ??
                          reasonUser['mal'] as Map<String, dynamic>?);
              final rAvatar = rService?['avatar']?.toString();
              final rUsername = rService?['username']?.toString() ??
                  reason['author']?.toString() ??
                  'Unknown';
              final rText = reason['text']?.toString() ?? '';
              final rIsAdmin = reasonUser['isAdmin'] == true;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer
                        .opaque(0.45, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AnymeXDecoratedAvatar(
                            avatarUrl: rAvatar,
                            size: 24,
                          ),
                          const SizedBox(width: 6),
                          AnymeXText(rUsername,
                              style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12,
                                  color: colors.onSurface)),
                          if (rIsAdmin) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.verified_rounded,
                                size: 13, color: colors.primary),
                          ],
                          const Spacer(),
                          if (_isAdmin) ...[
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => _editOtherReason(reason),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.edit_rounded,
                                          size: 13,
                                          color: colors.onSurfaceVariant),
                                      const SizedBox(width: 2),
                                      AnymeXText(context.l10n.edit,
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => _deleteOtherReason(reason),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.delete_outline_rounded,
                                          size: 13, color: colors.error),
                                      const SizedBox(width: 2),
                                      AnymeXText(context.l10n.delete,
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: colors.error,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (rText.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        AnymeXText(
                          '"$rText"',
                          style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                              height: 1.4),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildAddReasonForm(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.add_comment_rounded, color: colors.primary, size: 18),
              const SizedBox(width: 8),
              AnymeXText(context.l10n.addYourRecommendation,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: colors.onSurface)),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonController,
            minLines: 2,
            maxLines: 5,
            maxLength: 700,
            decoration: InputDecoration(
              hintText: context.l10n.whyAreYouRecommendingThisMin,
              hintStyle:
                  TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              filled: true,
              fillColor: colors.surfaceContainerHighest
                  .opaque(0.35, iReallyMeanIt: true),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.primary, width: 1.5),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: TextStyle(fontSize: 13, color: colors.onSurface),
          ),
          const SizedBox(height: 10),
          AnymeXButton(
            onTap: _submitting ? null : _submit,
            elevation: 0,
            width: double.infinity,
            height: 46,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            disabledBackgroundColor:
                colors.surfaceContainerHighest.opaque(0.5, iReallyMeanIt: true),
            disabledForegroundColor: colors.onSurfaceVariant,
            borderRadius: BorderRadius.circular(14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _submitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: AnymeXProgressIndicator(
                            strokeWidth: 2, color: colors.onPrimary))
                    : Icon(Icons.send_rounded,
                        size: 16, color: colors.onPrimary),
                const SizedBox(width: 8),
                AnymeXText(
                  _submitting
                      ? context.l10n.submitting
                      : context.l10n.addRecommendation,
                  variant: TextVariant.semiBold,
                  size: 14,
                  color: _submitting
                      ? colors.onSurfaceVariant
                      : colors.onPrimary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitForm(ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.recommend_rounded, color: colors.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: AnymeXText(
                context.l10n.recommendTitle(widget.media.title),
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: colors.onSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AnymeXText(
          context.l10n.tellTheCommunityWhyThisDeserves,
          style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _reasonController,
          minLines: 3,
          maxLines: 6,
          maxLength: 700,
          decoration: InputDecoration(
            hintText: context.l10n.whyIsThisUnderratedMin30,
            hintStyle: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            filled: true,
            fillColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.primary, width: 1.5),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          style: TextStyle(fontSize: 13, color: colors.onSurface),
        ),
        const SizedBox(height: 16),
        AnymeXButton(
          onTap: _submitting ? null : _submit,
          elevation: 0,
          width: double.infinity,
          height: 48,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          disabledBackgroundColor:
              colors.surfaceContainerHighest.opaque(0.5, iReallyMeanIt: true),
          disabledForegroundColor: colors.onSurfaceVariant,
          borderRadius: BorderRadius.circular(14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _submitting
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: AnymeXProgressIndicator(
                          strokeWidth: 2, color: colors.onPrimary))
                  : Icon(Icons.send_rounded, size: 18, color: colors.onPrimary),
              const SizedBox(width: 8),
              AnymeXText(
                _submitting
                    ? context.l10n.submitting
                    : context.l10n.submitRecommendation,
                variant: TextVariant.semiBold,
                size: 14,
                color: _submitting ? colors.onSurfaceVariant : colors.onPrimary,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
