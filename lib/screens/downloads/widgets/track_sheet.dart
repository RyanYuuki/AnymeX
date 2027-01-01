import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/track/track_binding.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/controllers/services/simkl/simkl_service.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/widgets/list_editor.dart';
import 'package:anymex/screens/downloads/model/download_models.dart';
import 'package:anymex/screens/settings/sub_settings/settings_accounts.dart';
import 'package:anymex/screens/downloads/controller/download_controller.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_chip.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

Future<void> showTrackSheet(
  BuildContext context, {
  required DownloadedMediaSummary summary,
}) {
  return showTrackSheetForMedia(
    context,
    mediaId: summary.folderName,
    title: summary.title,
    poster: summary.poster,
    isManga: summary.mediaType == 'Manga',
  );
}

Future<void> showTrackSheetForMedia(
  BuildContext context, {
  required String mediaId,
  required String title,
  String? poster,
  bool isManga = false,
  Media? originMedia,
}) {
  return AnymeXSheet.custom(
    _TrackSheet(
      mediaId: mediaId,
      title: title,
      poster: poster,
      isManga: isManga,
      originMedia: originMedia,
    ),
    context,
    showDragHandle: true,
  );
}

class _TrackSheet extends StatefulWidget {
  final String mediaId;
  final String title;
  final String? poster;
  final bool isManga;
  final Media? originMedia;
  const _TrackSheet({
    required this.mediaId,
    required this.title,
    this.poster,
    required this.isManga,
    this.originMedia,
  });

  @override
  State<_TrackSheet> createState() => _TrackSheetState();
}

class _TrackSheetState extends State<_TrackSheet> {
  final TrackBindingController _ctrl = Get.find<TrackBindingController>();
  final TextEditingController _searchCtrl = TextEditingController();

  Tracker? _searchingTracker;
  List<Media> _searchResults = [];
  bool _searching = false;

  bool _showAdult = false;

  SimklSearchCategory _simklCategory = SimklSearchCategory.anime;

  bool get _isManga => widget.isManga;

  String get _mediaId => widget.mediaId;

  Map<Tracker, String> _knownRemoteIds = const {};

  @override
  void initState() {
    super.initState();
    final origin = widget.originMedia;
    if (origin != null) {
      _knownRemoteIds = _ctrl.knownRemoteIdsForMedia(origin);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ctrl.seedOriginBindings(origin);
      });
    }
  }

  Future<void> _bindDirectFromOrigin(Tracker t, String remoteId) async {
    final origin = widget.originMedia;
    final synthetic = Media(
      id: remoteId,
      idMal: origin?.idMal ?? '0',
      title: origin?.title ?? widget.title,
      poster: origin?.poster ?? widget.poster ?? '',
      totalEpisodes: origin?.totalEpisodes ?? '?',
      mediaType: origin?.mediaType ??
          (_isManga ? ItemType.manga : ItemType.anime),
      serviceType: t.servicesType,
    );
    final binding =
        _ctrl.bindingFromSearchResult(t, synthetic, isAnime: !_isManga);
    await _ctrl.bind(_mediaId, binding);
    if (mounted) setState(() {});
  }

  Future<void> _runSearch(Tracker t, String query) async {
    if (query.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _searching = true);
    try {
      List<Media> results;
      if (t == Tracker.simkl) {
        results = await _ctrl.searchOnSimkl(query, category: _simklCategory);
      } else {
        results = await _ctrl.searchOn(
          t,
          SearchParams(query: query, isManga: _isManga, args: _showAdult),
        );
      }
      if (mounted) setState(() => _searchResults = results);
    } catch (e) {
      if (mounted) {
        errorSnackBar(context.l10n.searchFailed2(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _toggleAdult(Tracker t) {
    setState(() => _showAdult = !_showAdult);
    if (_searchCtrl.text.trim().isNotEmpty) {
      _runSearch(t, _searchCtrl.text);
    }
  }

  Future<void> _pickResult(Tracker t, Media result) async {
    final binding =
        _ctrl.bindingFromSearchResult(t, result, isAnime: !_isManga);
    await _ctrl.bind(_mediaId, binding);

    try {
      final newPoster = (result.poster.isNotEmpty && result.poster != '?')
          ? result.poster
          : ((result.largePoster.isNotEmpty && result.largePoster != '?')
              ? result.largePoster
              : (result.cover ?? ''));

      if (Get.isRegistered<DownloadController>()) {
        final downloadCtrl = Get.find<DownloadController>();
        await downloadCtrl.updateDownloadedMediaMetadata(
          _mediaId,
          newTitle: result.title,
          newPoster: newPoster,
        );
      }
    } catch (e) {
      debugPrint('Error updating downloaded media metadata after tracking: $e');
    }

    if (mounted) {
      setState(() {
        _searchingTracker = null;
        _searchResults = [];
        _searchCtrl.clear();
      });
    }
  }

  Future<void> _unbind(TrackBinding b) async {
    await _ctrl.unbind(_mediaId, b.trackerId);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final loggedTrackers = _ctrl.loggedInTrackers();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (_searchingTracker != null)
                Material(
                  color: colors.surfaceContainerHighest
                      .opaque(0.6, iReallyMeanIt: true),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() {
                      _searchingTracker = null;
                      _searchResults = [];
                      _searchCtrl.clear();
                    }),
                    child: Tooltip(
                      message: context.l10n.back,
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 19,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer
                        .opaque(0.45, iReallyMeanIt: true),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.track_changes_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXText(
                      _searchingTracker != null
                          ? context.l10n
                              .searchOnTracker(_searchingTracker!.label)
                          : context.l10n.trackThisMedia,
                      size: 17,
                      variant: TextVariant.bold,
                      color: colors.onSurface,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    AnymeXText(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      size: 12,
                      color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: colors.surfaceContainerHighest
                    .opaque(0.6, iReallyMeanIt: true),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (loggedTrackers.isEmpty)
            _buildNoTrackersState(colors)
          else if (_searchingTracker != null)
            _buildSearchView(context, _searchingTracker!)
          else
            _buildHomeView(context, loggedTrackers),
        ],
      ),
    );
  }

  Widget _buildHomeView(BuildContext context, List<Tracker> trackers) {
    final colors = context.colors;
    return Obx(() {
      _ctrl.bindingsVersion.value;
      final bindings = _ctrl.getBindingsFor(_mediaId);

      return Flexible(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          children: [
            AnymeXText(
              context.l10n.loggedInTrackingServices,
              size: 11,
              variant: TextVariant.bold,
              color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
              style: const TextStyle(letterSpacing: 0.4),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < trackers.length; i++)
              _buildTrackerCard(
                context,
                colors,
                tracker: trackers[i],
                binding: bindings.cast<TrackBinding?>().firstWhere(
                      (b) => b?.trackerId == trackers[i].index,
                      orElse: () => null,
                    ),
                isFirst: i == 0,
                isLast: i == trackers.length - 1,
              ),
            const SizedBox(height: 14),
            AnymeXText(
              'A single media can be tracked on all logged-in services at once. '
              '${context.l10n.progressPushedParallel}',
              size: 11,
              color: colors.onSurface.opaque(0.45, iReallyMeanIt: true),
              style: const TextStyle(height: 1.4),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildTrackerCard(
    BuildContext context,
    ColorScheme colors, {
    required Tracker tracker,
    required TrackBinding? binding,
    required bool isFirst,
    required bool isLast,
  }) {
    final b = binding;
    final bound = b != null;
    final radius = bound
        ? BorderRadius.circular(24)
        : BorderRadius.vertical(
            top: Radius.circular(isFirst ? 18 : 4),
            bottom: Radius.circular(isLast ? 18 : 4),
          );
    return Padding(
      padding: EdgeInsets.only(
        top: bound && !isFirst ? 4 : 0,
        bottom: isLast ? 0 : (bound ? 6 : 2),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bound
              ? Color(tracker.color).opaque(0.14, iReallyMeanIt: true)
              : colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          borderRadius: radius,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                tracker.iconAsset,
                width: 34,
                height: 34,
                errorBuilder: (_, __, ___) => Container(
                  width: 34,
                  height: 34,
                  color: Color(tracker.color),
                  child: Center(
                    child: AnymeXText(
                      tracker.label.substring(0, 1),
                      color: colors.onPrimary,
                      variant: TextVariant.bold,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: bound
                  ? GestureDetector(
                      onTap: () => _showEditDialog(context, colors, tracker, b),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AnymeXText(
                                tracker.label,
                                size: 14,
                                variant: TextVariant.bold,
                                color: colors.onSurface,
                              ),
                              const SizedBox(width: 6),
                              Icon(Icons.edit_rounded,
                                  size: 11,
                                  color: colors.onSurface
                                      .opaque(0.35, iReallyMeanIt: true)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          AnymeXText(
                            _formatBindingSummary(b),
                            size: 11,
                            color: colors.onSurface
                                .opaque(0.6, iReallyMeanIt: true),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          tracker.label,
                          size: 14,
                          variant: TextVariant.bold,
                          color: colors.onSurface,
                        ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          context.l10n.notTracked,
                          size: 11,
                          color:
                              colors.onSurface.opaque(0.45, iReallyMeanIt: true),
                        ),
                      ],
                    ),
            ),
            if (bound)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: context.l10n.edit,
                    icon: Icon(Icons.edit_rounded,
                        size: 18,
                        color: colors.primary.opaque(0.85, iReallyMeanIt: true)),
                    onPressed: () =>
                        _showEditDialog(context, colors, tracker, b),
                  ),
                  IconButton(
                    tooltip: context.l10n.unbind,
                    icon: Icon(Icons.link_off_rounded,
                        size: 18,
                        color: colors.error.opaque(0.75, iReallyMeanIt: true)),
                    onPressed: () => _unbind(b),
                  ),
                ],
              )
            else if (_knownRemoteIds.containsKey(tracker))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnymeXContainerButton(
                    onTap: () => _bindDirectFromOrigin(
                        tracker, _knownRemoteIds[tracker]!),
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    border: BorderSide.none,
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
                    decoration: BoxDecoration(
                      color: colors.primary.opaque(0.14, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_link_rounded,
                            size: 15, color: colors.primary),
                        const SizedBox(width: 5),
                        AnymeXText(
                          context.l10n.track,
                          size: 12,
                          variant: TextVariant.semiBold,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.search,
                    icon: Icon(Icons.search_rounded,
                        size: 18,
                        color:
                            colors.onSurface.opaque(0.6, iReallyMeanIt: true)),
                    onPressed: () {
                      setState(() {
                        _searchingTracker = tracker;
                        _searchResults = [];
                        _simklCategory = SimklSearchCategory.anime;
                      });
                      _runSearch(tracker, widget.title);
                    },
                  ),
                ],
              )
            else
              AnymeXContainerButton(
                onTap: () {
                  setState(() {
                    _searchingTracker = tracker;
                    _searchResults = [];
                    _simklCategory = SimklSearchCategory.anime;
                  });
                  _runSearch(tracker, widget.title);
                },
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                border: BorderSide.none,
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(17),
                decoration: BoxDecoration(
                  color: colors.primary.opaque(0.14, iReallyMeanIt: true),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_link_rounded,
                        size: 15, color: colors.primary),
                    const SizedBox(width: 5),
                    AnymeXText(
                      context.l10n.track,
                      size: 12,
                      variant: TextVariant.semiBold,
                      color: colors.primary,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(
    BuildContext context,
    ColorScheme theme,
    Tracker tracker,
    TrackBinding b,
  ) {
    final handler = Get.find<ServiceHandler>();
    final previousServiceType = handler.serviceType.value;
    final targetServiceType = tracker.servicesType;
    handler.changeService(targetServiceType);

    final media = Media(
      id: b.remoteId,
      title: b.title,
      poster: b.poster ?? '',
      totalEpisodes: b.totalEpisodes ?? '?',
      mediaType: b.isAnime ? ItemType.anime : ItemType.manga,
      serviceType: targetServiceType,
    );

    final tracked = TrackedMedia(
      id: b.remoteId,
      mediaListId: b.remoteId,
      title: b.title,
      poster: b.poster,
      totalEpisodes: b.totalEpisodes,
      episodeCount: b.progress.toString(),
      watchingStatus: b.status,
      score: b.score?.toString(),
      isPrivate: b.private,
      servicesType: targetServiceType,
    );

    final onlineService = targetServiceType.onlineService;
    onlineService.currentMedia.value = tracked;

    final animeStatus = b.status.obs;
    final animeScore = (b.score ?? 0.0).obs;
    final animeProgress = b.progress.obs;
    final currentAnime = tracked.obs;

    AnymeXSheet.custom(
      ListEditorModal(
        animeStatus: animeStatus,
        isManga: !b.isAnime,
        animeScore: animeScore,
        animeProgress: animeProgress,
        currentAnime: currentAnime,
        media: media,
        onUpdate: (id, score, status, progress, season, startedAt,
            completedAt, isPrivate) async {
          await _ctrl.updateBindingFields(
            _mediaId,
            b,
            progress: progress,
            status: status,
            score: score,
            isPrivate: isPrivate,
          );
          animeStatus.value = status;
          animeScore.value = score;
          animeProgress.value = progress;
        },
        onDelete: (s) async {
          await _ctrl.unbind(_mediaId, b.trackerId);
        },
      ),
      context,
    ).then((_) {
      handler.changeService(previousServiceType);
      if (mounted) setState(() {});
    });
  }


  Widget _buildSimklCategoryTabs(
    BuildContext context,
    ColorScheme colors,
    Tracker tracker,
  ) {
    final categories = [
      (SimklSearchCategory.anime, 'Anime', Icons.play_circle_rounded),
      (SimklSearchCategory.movie, 'Movies', Icons.movie_rounded),
      (SimklSearchCategory.show, 'Shows', Icons.tv_rounded),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: categories.map((c) {
            final cat = c.$1;
            final label = c.$2;
            final icon = c.$3;
            final selected = cat == _simklCategory;
            return Expanded(
              child: Material(
                color: selected
                    ? Color(tracker.color).opaque(0.18, iReallyMeanIt: true)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    setState(() => _simklCategory = cat);
                    if (_searchCtrl.text.trim().isNotEmpty) {
                      _runSearch(tracker, _searchCtrl.text);
                    }
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 13,
                          color: selected
                              ? Color(tracker.color)
                              : colors.onSurface
                                  .opaque(0.55, iReallyMeanIt: true),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: AnymeXText(
                            label,
                            size: 11.5,
                            variant: selected
                                ? TextVariant.bold
                                : TextVariant.semiBold,
                            color: selected
                                ? Color(tracker.color)
                                : colors.onSurface
                                    .opaque(0.65, iReallyMeanIt: true),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildSearchView(BuildContext context, Tracker tracker) {
    final colors = context.colors;
    final isSimkl = tracker == Tracker.simkl;
    final supportsAdultFilter = !isSimkl;
    return Flexible(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AnymeXSearchBar(
              controller: _searchCtrl,
              autoFocus: true,
              hintText: context.l10n.searchFor(
                  tracker.label.toString(), widget.title.toString()),
              onSubmitted: (q) => _runSearch(tracker, q),
              borderRadius: 14,
            ),
          ),
          if (isSimkl) _buildSimklCategoryTabs(context, colors, tracker),
          if (supportsAdultFilter)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  AnymeXChip(
                    label: '18+',
                    isSelected: _showAdult,
                    showCheck: false,
                    avatar: Icon(
                      _showAdult
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: 13,
                      color: _showAdult
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                    ),
                    onSelected: (_) => _toggleAdult(tracker),
                  ),
                  const SizedBox(width: 8),
                  AnymeXText(
                    _showAdult
                        ? context.l10n.showingAllTitles18Plus
                        : context.l10n.hiding18PlusContent,
                    size: 11,
                    color: colors.onSurface.opaque(0.45, iReallyMeanIt: true),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _searching
                ? const Center(
                    child: AnymeXProgressIndicator(strokeWidth: 2),
                  )
                : _searchResults.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: AnymeXText(
                            context.l10n.noResultsTrySearchingByTitle,
                            textAlign: TextAlign.center,
                            size: 12,
                            color: colors.onSurface
                                .opaque(0.45, iReallyMeanIt: true),
                          ),
                        ),
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: _searchResults.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 2),
                        itemBuilder: (_, i) {
                          final r = _searchResults[i];
                          return _buildSearchResultTile(
                            context,
                            colors,
                            tracker,
                            r,
                            isFirst: i == 0,
                            isLast: i == _searchResults.length - 1,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  String _formatBindingSummary(TrackBinding b) {
    final parts = <String>[];
    final total = b.totalEpisodes;
    final hasTotal = total != null &&
        total.isNotEmpty &&
        total != '?' &&
        total != '0' &&
        total != '1';
    parts.add(hasTotal
        ? Get.context!.l10n.epProgressOfTotal('${b.progress}', total)
        : 'Ep ${b.progress}');
    parts.add(b.status);
    if (b.score != null && b.score! > 0) {
      parts.add('★ ${b.score}');
    }
    return parts.join(' · ');
  }

  String _formatSearchResultSubtitle(Media r, Tracker tracker) {
    final parts = <String>[];
    final total = r.totalEpisodes;
    final hasTotal = total.isNotEmpty &&
        total != '?' &&
        total != '0' &&
        total != '1';
    if (hasTotal) parts.add('$total eps');
    final status = r.status;
    if (status.isNotEmpty &&
        status != '?' &&
        status != 'UNKNOWN' &&
        status != 'N/A') {
      parts.add(status);
    }
    if (r.seasonYear != null) parts.add('${r.seasonYear}');
    parts.add(tracker.label);
    return parts.join(' · ');
  }

  Widget _buildSearchResultTile(
    BuildContext context,
    ColorScheme colors,
    Tracker tracker,
    Media r, {
    required bool isFirst,
    required bool isLast,
  }) {
    final radius = BorderRadius.vertical(
      top: Radius.circular(isFirst ? 18 : 4),
      bottom: Radius.circular(isLast ? 18 : 4),
    );
    return AnymeXTile(
      style: TileStyle.modern,
      borderRadius: radius,
      backgroundColor: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      showChevron: false,
      maxLines: 2,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: (r.poster.isNotEmpty && r.poster != '?')
            ? AnymeXImage(
                imageUrl: r.poster,
                width: 44,
                height: 62,
                fit: BoxFit.cover,
                radius: 8,
              )
            : Container(
                width: 44,
                height: 62,
                color: colors.surfaceContainerHighest
                    .opaque(0.5, iReallyMeanIt: true),
                child: Icon(Icons.movie_outlined,
                    size: 20,
                    color: colors.onSurface.opaque(0.35, iReallyMeanIt: true)),
              ),
      ),
      title: r.title,
      titleStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      subtitle: _formatSearchResultSubtitle(r, tracker),
      subtitleStyle: TextStyle(
          color: colors.onSurface.opaque(0.55, iReallyMeanIt: true),
          fontSize: 11),
      trailing: AnymeXContainerButton(
        onTap: () => _pickResult(tracker, r),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        border: BorderSide.none,
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(17),
        decoration: BoxDecoration(
          color: Color(tracker.color).opaque(0.16, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(17),
        ),
        child: AnymeXText(
          context.l10n.track,
          size: 12,
          variant: TextVariant.semiBold,
          color: Color(tracker.color),
        ),
      ),
    );
  }

  Widget _buildNoTrackersState(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.login_rounded,
                size: 26,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          AnymeXText(
            context.l10n.noTrackingServiceConnected,
            size: 16,
            variant: TextVariant.bold,
            color: colors.onSurface,
          ),
          const SizedBox(height: 6),
          AnymeXText(
            context.l10n.loginTrackersHint,
            textAlign: TextAlign.center,
            size: 12.5,
            color: colors.onSurface.opaque(0.6, iReallyMeanIt: true),
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 20),
          AnymeXButton(
            onTap: () {
              Navigator.of(context).pop();
              navigate(() => const SettingsAccounts());
            },
            height: 48,
            elevation: 0,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            borderRadius: BorderRadius.circular(24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.settings_rounded, size: 18, color: colors.onPrimary),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.openSettings,
                  size: 14,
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
}
