import 'dart:async';

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/controllers/track/track_binding.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/controller/media_details_controller.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

class RateAndCompleteDialog extends StatefulWidget {
  final Media media;
  final int progress;
  final bool isAnime;
  final int? season;

  const RateAndCompleteDialog({
    super.key,
    required this.media,
    required this.progress,
    this.isAnime = true,
    this.season,
  });

  /// Rate & Complete is only for media that is finished upstream.
  /// A releasing/ongoing title must not prompt (or be marked completed)
  /// just because the user caught up with the latest episode/chapter.
  static bool isFinishedStatus(String? status) {
    final s = (status ?? '').trim().toLowerCase();
    if (s.isEmpty) return false;
    final isOngoing = s.contains('releasing') ||
        (s.contains('airing') && !s.contains('finish')) ||
        s.contains('current') ||
        s.contains('ongoing') ||
        s.contains('upcoming') ||
        s.contains('tba');
    if (isOngoing) return false;
    return s.contains('finish') ||
        s.contains('completed') ||
        s.contains('released') ||
        s.contains('ended') ||
        s == 'complete';
  }

  static bool isAlreadyCompletedAndRated(
    Media media, {
    required bool isAnime,
  }) {
    if (media.serviceType == ServicesType.extensions) {
      if (!Get.isRegistered<TrackBindingController>()) return false;
      final bindings = Get.find<TrackBindingController>().getBindingsFor(media.id);
      return bindings.isNotEmpty &&
          bindings.every(
              (b) => b.status.toUpperCase() == 'COMPLETED' && (b.score ?? 0) > 0);
    }

    final service = media.serviceType.onlineService;
    final list = isAnime ? service.animeList : service.mangaList;
    final cur = service.currentMedia.value.id == media.id
        ? service.currentMedia.value
        : list.firstWhereOrNull(
            (e) => e.id == media.id || e.mediaListId == media.id,
          );
    final initStatus = (cur?.watchingStatus ?? '').toUpperCase();
    final initScore = double.tryParse(cur?.score ?? '0') ?? 0.0;
    return initStatus == 'COMPLETED' && initScore > 0;
  }

  static void maybeScheduleAfterExit({
    required Media media,
    required int progress,
    required bool isAnime,
    required bool hasNextItem,
    required bool alreadyCompletedAndRated,
    int? season,
    Future<dynamic>? routeCompleted,
  }) {
    if (alreadyCompletedAndRated || progress <= 0) return;
    if (!isFinishedStatus(media.status)) return;
    if (!General.promptToRateOnCompletion.get<bool>(true)) return;

    if (media.serviceType == ServicesType.extensions) {
      if (!Get.isRegistered<TrackBindingController>()) return;
      final bindings = Get.find<TrackBindingController>().getBindingsFor(media.id);
      final reachedFinal = bindings.any((b) => hasReachedFinalMediaProgress(
            progress: progress,
            totalCountRaw: b.totalEpisodes,
            mediaStatus: media.status,
            hasNextItem: hasNextItem,
            canMarkComplete: true,
          ));
      if (!reachedFinal) return;
      scheduleAfterRouteExit(
        media: media,
        progress: progress,
        isAnime: isAnime,
        season: season,
        routeCompleted: routeCompleted,
      );
      return;
    }

    final service = media.serviceType.onlineService;
    if (!service.isLoggedIn.value) return;
    final list = isAnime ? service.animeList : service.mangaList;
    final fallbackEntry = service.currentMedia.value.id == media.id
        ? service.currentMedia.value
        : list.firstWhereOrNull(
            (e) => e.id == media.id || e.mediaListId == media.id,
          );
    final isSimklMultiSeason = isAnime &&
        media.serviceType == ServicesType.simkl &&
        season != null &&
        season > 1;
    final reachedFinal = hasReachedFinalMediaProgress(
      progress: progress,
      totalCountRaw: isAnime ? media.totalEpisodes : media.totalChapters,
      fallbackTotalCountRaw: fallbackEntry?.totalEpisodes,
      mediaStatus: media.status,
      hasNextItem: hasNextItem,
      canMarkComplete: true,
      ignoreTotalCountComparison: isSimklMultiSeason,
    );
    if (!reachedFinal) return;

    scheduleAfterRouteExit(
      media: media,
      progress: progress,
      isAnime: isAnime,
      season: season,
      routeCompleted: routeCompleted,
    );
  }

  static void scheduleAfterRouteExit({
    required Media media,
    required int progress,
    bool isAnime = true,
    int? season,
    Future<dynamic>? routeCompleted,
  }) {
    Future<void> showWhenReady() async {
      if (!isFinishedStatus(media.status)) return;
      if (routeCompleted != null) {
        try {
          await routeCompleted;
        } catch (_) {}
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = Get.context ?? Get.overlayContext;
        if (ctx == null || !ctx.mounted) return;
        if (Get.isDialogOpen ?? false) return;

        if (media.serviceType == ServicesType.extensions) {
          if (!Get.isRegistered<TrackBindingController>()) return;
          final trackCtrl = Get.find<TrackBindingController>();
          if (!trackCtrl.hasAnyBinding(media.id)) return;
        } else {
          if (!media.serviceType.onlineService.isLoggedIn.value) return;
        }

        showDialog<void>(
          context: ctx,
          barrierDismissible: true,
          builder: (_) => RateAndCompleteDialog(
            media: media,
            progress: progress,
            isAnime: isAnime,
            season: season,
          ),
        );
      });
    }

    unawaited(showWhenReady());
  }

  @override
  State<RateAndCompleteDialog> createState() => _RateAndCompleteDialogState();
}

class _RateAndCompleteDialogState extends State<RateAndCompleteDialog> {
  late double _localScore;
  late bool _markCompleted;
  String _fallbackStatus = 'CURRENT';

  bool get _isExtension =>
      widget.media.serviceType == ServicesType.extensions;

  bool get _usesAnilistFormat {
    if (widget.media.serviceType == ServicesType.anilist) return true;
    if (_isExtension && Get.isRegistered<TrackBindingController>()) {
      return Get.find<TrackBindingController>()
          .getBindingsFor(widget.media.id)
          .any((b) => b.tracker == Tracker.anilist);
    }
    return false;
  }

  String get _scoreFormat {
    if (_usesAnilistFormat &&
        Get.isRegistered<AnilistAuth>() &&
        Get.find<AnilistAuth>().isLoggedIn.value) {
      return Get.find<AnilistAuth>().cachedSettings?.scoreFormat ??
          'POINT_10_DECIMAL';
    }
    return 'POINT_10';
  }

  double get _maxScore => switch (_scoreFormat) {
        'POINT_100' => 100.0,
        'POINT_10_DECIMAL' || 'POINT_10' => 10.0,
        'POINT_5' => 5.0,
        'POINT_3' => 3.0,
        _ => 10.0,
      };

  int get _divisions => switch (_scoreFormat) {
        'POINT_100' => 100,
        'POINT_10_DECIMAL' => 100,
        'POINT_10' => 10,
        'POINT_5' => 5,
        'POINT_3' => 3,
        _ => 10,
      };

  double _normalizedToFormat(double normalized) {
    if (normalized <= 0) return 0.0;
    if (_scoreFormat == 'POINT_3') {
      if (normalized >= 75.0) return 3.0;
      if (normalized >= 35.0) return 2.0;
      return 1.0;
    }
    if (_usesAnilistFormat && Get.isRegistered<AnilistAuth>()) {
      return Get.find<AnilistAuth>()
          .convertNormalizedToFormat(normalized)
          .clamp(0.0, _maxScore);
    }
    return (normalized / 10.0).clamp(0.0, _maxScore);
  }

  double _formatToNormalized(double formatScore) {
    if (formatScore <= 0) return 0.0;
    return switch (_scoreFormat) {
      'POINT_100' => formatScore,
      'POINT_10_DECIMAL' || 'POINT_10' => formatScore * 10.0,
      'POINT_5' => formatScore * 20.0,
      'POINT_3' => formatScore >= 3.0
          ? 100.0
          : (formatScore >= 2.0 ? 50.0 : 10.0),
      _ => formatScore * 10.0,
    };
  }

  String _scoreLabel(BuildContext context, double score) {
    if (score <= 0) return context.l10n.unrated;
    return switch (_scoreFormat) {
      'POINT_100' => '${score.round()} / 100',
      'POINT_10_DECIMAL' => '${score.toStringAsFixed(1)} / 10',
      'POINT_10' => '${score.round()} / 10',
      'POINT_5' => '${score.round()} / 5',
      'POINT_3' => switch (score.round()) {
          3 => ':)',
          2 => ':|',
          _ => ':(',
        },
      _ => '${score.round()} / 10',
    };
  }

  @override
  void initState() {
    super.initState();
    double initialNormalized = 0.0;
    bool isRepeating = false;

    if (_isExtension) {
      if (Get.isRegistered<TrackBindingController>()) {
        final bindings =
            Get.find<TrackBindingController>().getBindingsFor(widget.media.id);
        if (bindings.isNotEmpty) {
          initialNormalized = bindings.first.score ?? 0.0;
          _fallbackStatus = bindings.first.status;
          isRepeating = bindings
              .any((b) => b.status.trim().toUpperCase() == 'REPEATING');
        }
      }
    } else {
      final service = widget.media.serviceType.onlineService;
      final list = widget.isAnime ? service.animeList : service.mangaList;
      final TrackedMedia? tracked =
          service.currentMedia.value.id == widget.media.id
              ? service.currentMedia.value
              : list.firstWhereOrNull(
                  (e) =>
                      e.id == widget.media.id ||
                      e.mediaListId == widget.media.id,
                );
      if (tracked != null) {
        initialNormalized = double.tryParse(tracked.score ?? '0') ?? 0.0;
        if ((tracked.watchingStatus ?? '').isNotEmpty) {
          _fallbackStatus = tracked.watchingStatus!;
          isRepeating =
              _fallbackStatus.trim().toUpperCase() == 'REPEATING';
        }
      }
    }

    _markCompleted = !isRepeating;
    _localScore = _normalizedToFormat(initialNormalized);
  }

  Future<void> _save() async {
    final normalizedScore = _formatToNormalized(_localScore);
    final double? scoreParam = normalizedScore > 0 ? normalizedScore : null;
    final targetStatus = _markCompleted ? 'COMPLETED' : _fallbackStatus;
    final completedDate = _markCompleted ? DateTime.now() : null;

    try {
      if (_isExtension) {
        if (!Get.isRegistered<TrackBindingController>()) return;
        final trackCtrl = Get.find<TrackBindingController>();
        final bindings = trackCtrl.getBindingsFor(widget.media.id);
        await Future.wait(bindings.map((binding) {
          return trackCtrl.updateBindingFields(
            widget.media.id,
            binding,
            progress: widget.progress,
            status: _markCompleted ? 'COMPLETED' : binding.status,
            score: scoreParam,
            completedAt: completedDate,
          );
        }));
      } else {
        final service = widget.media.serviceType.onlineService;
        final malId = (widget.media.idMal.isNotEmpty &&
                widget.media.idMal != '0')
            ? widget.media.idMal
            : null;
        await service.updateListEntry(UpdateListEntryParams(
          listId: widget.media.id,
          syncIds: malId != null ? [malId] : null,
          status: targetStatus,
          progress: widget.progress,
          score: scoreParam,
          isAnime: widget.isAnime,
          season: widget.season,
          completedAt: completedDate,
        ));
        service.setCurrentMedia(widget.media.id, isManga: !widget.isAnime);

        if (Get.isRegistered<MediaDetailsController>()) {
          final detailsCtrl = Get.find<MediaDetailsController>();
          if (detailsCtrl.media.value.id == widget.media.id) {
            detailsCtrl.mediaStatus.value = targetStatus;
            detailsCtrl.mediaProgress.value = widget.progress;
            if (scoreParam != null) {
              detailsCtrl.mediaScore.value = scoreParam;
            }
            detailsCtrl.isListedMedia.value = true;
          }
        }
      }

      snackBar(Get.context!.l10n.listEntryUpdatedSuccessfully);
    } catch (e) {
      Logger.e('Failed to save rating from completion popup: $e');
      errorSnackBar(Get.context!.l10n.failedToUpdateListEntry);
    }
  }

  Widget _buildScoreSelector(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_scoreFormat == 'POINT_3') {
      const options = [(1.0, ':('), (2.0, ':|'), (3.0, ':)')];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Iconsax.star5, size: 16, color: colorScheme.primary),
              const SizedBox(width: 6),
              AnymeXText(
                context.l10n.detailsScore,
                size: 13,
                variant: TextVariant.semiBold,
              ),
              const Spacer(),
              AnymeXText(
                _scoreLabel(context, _localScore),
                size: 13,
                variant: TextVariant.bold,
                color: colorScheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: options.map((opt) {
              final selected = _localScore.round() == opt.$1.round();
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() {
                        _localScore = selected ? 0.0 : opt.$1;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected
                            ? colorScheme.primary
                            : colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AnymeXText(
                        opt.$2,
                        size: 14,
                        variant: TextVariant.bold,
                        color: selected
                            ? colorScheme.onPrimary
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Iconsax.star5, size: 16, color: colorScheme.primary),
            const SizedBox(width: 6),
            AnymeXText(
              context.l10n.detailsScore,
              size: 13,
              variant: TextVariant.semiBold,
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: AnymeXText(
                _scoreLabel(context, _localScore),
                size: 12,
                variant: TextVariant.bold,
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
          ),
          child: Slider(
            value: _localScore.clamp(0.0, _maxScore),
            min: 0.0,
            max: _maxScore,
            divisions: _divisions,
            onChanged: (val) => setState(() => _localScore = val),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnymeXDialog(
      title: context.l10n.rateAndComplete,
      confirmText: _markCompleted
          ? context.l10n.completeAndSave
          : context.l10n.save,
      cancelText: context.l10n.notNow,
      onConfirm: () => unawaited(_save()),
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnymeXImage(
                imageUrl: widget.media.poster,
                width: 48,
                height: 68,
                radius: 8,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      widget.media.displayTitle,
                      size: 14,
                      variant: TextVariant.bold,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    AnymeXText(
                      widget.isAnime
                          ? context.l10n.finishedSeriesWantToRate
                          : context.l10n.finishedMangaWantToRate,
                      size: 12,
                      color: colorScheme.onSurfaceVariant,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildScoreSelector(context),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _markCompleted = !_markCompleted),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    _markCompleted
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: _markCompleted
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnymeXText(
                      context.l10n.markAsCompleted,
                      size: 13,
                      variant: TextVariant.semiBold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
