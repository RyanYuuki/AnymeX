import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'dart:async';

import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_auth.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/models/Anilist/anilist_media_user.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

class ListEditorModal extends StatefulWidget {
  final RxString animeStatus;
  final RxDouble animeScore;
  final RxInt animeProgress;
  final Rx<dynamic> currentAnime;
  final Media media;
  final FutureOr<void> Function(String id, double score, String status,
      int progress, int season, DateTime? startedAt, DateTime? completedAt,
      bool? isPrivate) onUpdate;
  final Function(String) onDelete;
  final bool isManga;

  const ListEditorModal({
    super.key,
    required this.animeStatus,
    required this.animeScore,
    required this.animeProgress,
    required this.currentAnime,
    required this.media,
    required this.onUpdate,
    required this.onDelete,
    required this.isManga,
  });

  @override
  State<ListEditorModal> createState() => _ListEditorModalState();
}

class _ListEditorModalState extends State<ListEditorModal> {
  late String _localStatus;
  late double _localScore;
  late int _localProgress;
  late int _localSeason;
  DateTime? _startedAt;
  DateTime? _completedAt;
  bool _userEditedStartedAt = false;
  bool _userEditedCompletedAt = false;
  bool _isPrivate = false;

  // Status/date to restore if progress drops back below the total after the
  // editor auto-marked the entry as completed.
  String? _statusBeforeAutoComplete;
  DateTime? _completedAtBeforeAutoComplete;

  Map<int, int> _simklSeasons = {};
  bool _isLoadingSeasons = false;
  bool _isSaving = false;

  late final TextEditingController _progressController;
  late final TextEditingController _seasonController;
  late final TextEditingController _tagsController;
  late final TextEditingController _customListController;
  late List<String> _initialTags;
  List<String> _localTags = [];
  late Set<String> _initialAnilistCustomLists;
  List<String> _availableAnilistCustomLists = [];
  List<String> _selectedAnilistCustomLists = [];
  final List<String> _createdAnilistCustomLists = [];

  static List<(String, String)> get _statuses => [
    ('PLANNING', 'Planning'),
    ('CURRENT', 'Watching'),
    ('COMPLETED', 'Completed'),
    ('REPEATING', Get.context!.l10n.statusRepeating),
    ('PAUSED', 'Paused'),
    ('DROPPED', 'Dropped'),
  ];

  bool get _isAnilist {
    final activeService = Get.find<ServiceHandler>().serviceType;
    return activeService.value == ServicesType.anilist ||
        widget.currentAnime.value?.servicesType == ServicesType.anilist;
  }

  bool get _isMal {
    final serviceHandler = Get.find<ServiceHandler>();
    final activeService = serviceHandler.serviceType;
    return (activeService.value == ServicesType.mal ||
            widget.media.serviceType == ServicesType.mal ||
            widget.currentAnime.value?.servicesType == ServicesType.mal) &&
        serviceHandler.malService.isLoggedIn.value;
  }

  String get _malMediaId {
    if (widget.media.serviceType == ServicesType.mal) {
      return widget.media.id;
    }
    if (widget.media.idMal.isNotEmpty && widget.media.idMal != '0') {
      return widget.media.idMal;
    }
    return widget.media.id;
  }

  bool get _isAnilistLogged =>
      _isAnilist && Get.find<AnilistAuth>().isLoggedIn.value;

  String get _anilistMediaId {
    if (widget.media.serviceType == ServicesType.anilist) {
      return widget.media.id;
    }
    final trackedId = widget.currentAnime.value?.id?.toString() ?? '';
    if (widget.currentAnime.value?.servicesType == ServicesType.anilist &&
        trackedId.isNotEmpty) {
      return trackedId;
    }
    return widget.media.id;
  }

  String get _scoreFormat {
    if (_isAnilist && Get.find<AnilistAuth>().isLoggedIn.value) {
      return Get.find<AnilistAuth>().cachedSettings?.scoreFormat ?? 'POINT_10';
    }
    return 'POINT_10_DECIMAL';
  }

  double get _minScore => _scoreFormat == 'POINT_3' ? 1.0 : 0.0;

  double get _maxScore {
    switch (_scoreFormat) {
      case 'POINT_100':
        return 100.0;
      case 'POINT_10_DECIMAL':
      case 'POINT_10':
        return 10.0;
      case 'POINT_5':
        return 5.0;
      case 'POINT_3':
        return 3.0;
      default:
        return 10.0;
    }
  }

  int get _divisions {
    switch (_scoreFormat) {
      case 'POINT_100':
        return 100;
      case 'POINT_10_DECIMAL':
        return 100;
      case 'POINT_10':
        return 10;
      case 'POINT_5':
        return 5;
      case 'POINT_3':
        return 2;
      default:
        return 100;
    }
  }

  String _getScoreDisplayLabel(double score) {
    switch (_scoreFormat) {
      case 'POINT_100':
        return '${score.round()} / 100';
      case 'POINT_10_DECIMAL':
        return '${score.toStringAsFixed(1)} / 10';
      case 'POINT_10':
        return '${score.round()} / 10';
      case 'POINT_5':
        return '${score.round()} / 5';
      case 'POINT_3':
        final val = score.round();
        if (val == 3) return ':)';
        if (val == 2) return ':|';
        return ':(';
      default:
        return '${score.toStringAsFixed(1)} / 10';
    }
  }

  double _getNormalizedScore(double formatScore) {
    switch (_scoreFormat) {
      case 'POINT_100':
        return formatScore;
      case 'POINT_10_DECIMAL':
      case 'POINT_10':
        return formatScore * 10.0;
      case 'POINT_5':
        return formatScore * 20.0;
      case 'POINT_3':
        if (formatScore == 3.0) return 100.0;
        if (formatScore == 2.0) return 50.0;
        return 10.0;
      default:
        return formatScore * 10.0;
    }
  }

  @override
  void initState() {
    super.initState();
    _localStatus =
        widget.animeStatus.value.isEmpty ? 'CURRENT' : widget.animeStatus.value;
    _localProgress = widget.animeProgress.value;
    _localSeason = 1;

    final scoreMin = _minScore;
    final scoreMax = _maxScore;
    
    final rawVal = widget.animeScore.value;
    double initialVal;
    if (_scoreFormat == 'POINT_3') {
      if (rawVal >= 75.0) {
        initialVal = 3.0;
      } else if (rawVal >= 35.0) {
        initialVal = 2.0;
      } else {
        initialVal = 1.0;
      }
    } else {
      initialVal = _isAnilist
          ? Get.find<AnilistAuth>().convertNormalizedToFormat(rawVal)
          : rawVal / 10.0;
    }

    _localScore = initialVal;
    if (_localScore < scoreMin) {
      _localScore = scoreMin;
    } else if (_localScore > scoreMax) {
      _localScore = scoreMax;
    }

    _progressController = TextEditingController(text: _localProgress.toString());
    _seasonController = TextEditingController(text: _localSeason.toString());
    _tagsController = TextEditingController();
    _customListController = TextEditingController();

    TrackedMedia? tracked = widget.currentAnime.value;
    if (tracked == null ||
        (tracked.id ?? '').isEmpty ||
        (tracked.startedAt == null && tracked.completedAt == null) ||
        tracked.listTags.isEmpty) {
      final serviceHandler = Get.find<ServiceHandler>();
      final list = widget.isManga
          ? serviceHandler.onlineService.mangaList
          : serviceHandler.onlineService.animeList;
      final found = list.firstWhereOrNull((e) =>
          e.id == widget.media.id ||
          (widget.media.idMal.isNotEmpty && e.idMal == widget.media.idMal) ||
          e.mediaListId == widget.media.id ||
          (tracked?.id != null && e.id == tracked!.id));
      if (found != null) {
        tracked = found;
      }
    }

    if (tracked != null) {
      _startedAt ??= tracked.startedAt;
      _completedAt ??= tracked.completedAt;
      _isPrivate = tracked.isPrivate ?? false;
      _localTags = List<String>.from(tracked.listTags);
    }
    _initialTags = List<String>.from(_localTags);
    _initAnilistCustomLists();

    final hadExistingStartDate = tracked?.startedAt != null;
    final hadExistingEndDate = tracked?.completedAt != null;

    if (_localStatus == 'CURRENT' && _startedAt == null) {
      _startedAt = DateTime.now();
    } else if (_localStatus == 'COMPLETED') {
      _completedAt ??= DateTime.now();
      _startedAt ??= DateTime.now();
    }

    if (_isAnilistLogged &&
        widget.animeStatus.value.isNotEmpty &&
        (!hadExistingStartDate || !hadExistingEndDate)) {
      _hydrateAnilistDates(
        hydrateStart: !hadExistingStartDate,
        hydrateEnd: !hadExistingEndDate,
      );
    }

    final activeService = Get.find<ServiceHandler>().serviceType;
    final isSimklMedia = widget.media.serviceType == ServicesType.simkl ||
        activeService.value == ServicesType.simkl ||
        widget.currentAnime.value?.servicesType == ServicesType.simkl;

    if (isSimklMedia && !widget.isManga) {
      _fetchSimklSeasons();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    _seasonController.dispose();
    _tagsController.dispose();
    _customListController.dispose();
    super.dispose();
  }

  Future<void> _hydrateAnilistDates({
    required bool hydrateStart,
    required bool hydrateEnd,
  }) async {
    final mediaId = int.tryParse(widget.media.id);
    if (mediaId == null || mediaId <= 0) return;
    final dates = await Get.find<AnilistAuth>().fetchMediaListEntryDates(mediaId);
    if (!mounted || dates == null) return;
    final nextStart =
        hydrateStart && !_userEditedStartedAt && dates.startedAt != null
            ? dates.startedAt
            : null;
    final nextEnd =
        hydrateEnd && !_userEditedCompletedAt && dates.completedAt != null
            ? dates.completedAt
            : null;
    if (nextStart == null && nextEnd == null) return;
    setState(() {
      if (nextStart != null) _startedAt = nextStart;
      if (nextEnd != null) _completedAt = nextEnd;
    });
    final tracked = widget.currentAnime.value;
    if (tracked != null) {
      if (nextStart != null) tracked.startedAt = nextStart;
      if (nextEnd != null) tracked.completedAt = nextEnd;
    }
  }

  void _initAnilistCustomLists() {
    if (!_isAnilistLogged) {
      _initialAnilistCustomLists = {};
      return;
    }
    final auth = Get.find<AnilistAuth>();
    final profileNames = widget.isManga
        ? auth.profileMangaCustomLists
        : auth.profileAnimeCustomLists;
    final listMap = widget.isManga
        ? auth.mangaCustomLists.value
        : auth.animeCustomLists.value;

    final available = <String>[];
    final sourceNames = auth.hasProfileCustomListsLoaded.value
        ? profileNames
        : [...profileNames, ...listMap.keys];
    for (final name in sourceNames) {
      final trimmed = name.trim();
      if (trimmed.isNotEmpty && !available.contains(trimmed)) {
        available.add(trimmed);
      }
    }

    final mediaId = _anilistMediaId;
    final malId = widget.media.idMal;
    final selected = <String>[];
    for (final entry in listMap.entries) {
      final containsMedia = entry.value.any((m) =>
          m.id == mediaId ||
          (malId.isNotEmpty && malId != '0' && m.idMal == malId));
      if (containsMedia && !selected.contains(entry.key)) {
        selected.add(entry.key);
      }
    }

    _availableAnilistCustomLists = available;
    _selectedAnilistCustomLists = selected;
    _initialAnilistCustomLists = selected.toSet();
  }

  Future<void> _fetchSimklSeasons() async {
    setState(() => _isLoadingSeasons = true);
    final service = Get.find<ServiceHandler>().simklService;
    var listId = widget.currentAnime.value?.id ?? widget.media.id;
    if (!listId.contains('*')) {
      listId = '$listId*SERIES';
    }
    final seasons = await service.getEpisodesBySeason(listId);
    if (mounted) {
      setState(() {
        _simklSeasons = seasons;
        _isLoadingSeasons = false;
        if (_simklSeasons.isNotEmpty && !_simklSeasons.containsKey(_localSeason)) {
          final validSeasons =
              _simklSeasons.keys.where((k) => k > 0).toList()..sort();
          if (validSeasons.isNotEmpty) {
            _localSeason = validSeasons.first;
            _seasonController.text = _localSeason.toString();
          }
        }
      });
    }
  }

  int? get _maxTotal {
    if (_simklSeasons.isNotEmpty && _simklSeasons.containsKey(_localSeason)) {
      return _simklSeasons[_localSeason];
    }
    final tracked = widget.currentAnime.value;
    final preferredRaw = widget.isManga
        ? widget.media.totalChapters
        : widget.media.totalEpisodes;
    final fallbackRaw = tracked?.totalEpisodes;
    final parsedPreferred = _parseKnownPositiveInt(preferredRaw);
    if (parsedPreferred != null) return parsedPreferred;
    return _parseKnownPositiveInt(fallbackRaw);
  }

  String get _displayTotal {
    if (_simklSeasons.isNotEmpty && _simklSeasons.containsKey(_localSeason)) {
      return _simklSeasons[_localSeason]?.toString() ?? '??';
    }
    final tracked = widget.currentAnime.value;
    final preferredRaw = widget.isManga
        ? widget.media.totalChapters
        : widget.media.totalEpisodes;
    final fallbackRaw = tracked?.totalEpisodes;
    final parsedPreferred = _parseKnownPositiveInt(preferredRaw);
    if (parsedPreferred != null) return parsedPreferred.toString();
    final parsedFallback = _parseKnownPositiveInt(fallbackRaw);
    if (parsedFallback != null) return parsedFallback.toString();
    return '??';
  }

  int? _parseKnownPositiveInt(String? raw) {
    if (raw == null) return null;
    final value = raw.trim();
    if (value.isEmpty || value == '?' || value == '??') return null;
    final parsed = int.tryParse(value);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  int? get _overallTotal {
    if (_simklSeasons.isNotEmpty) {
      return _simklSeasons.entries
          .where((e) => e.key > 0)
          .fold<int>(0, (sum, e) => sum + e.value);
    }
    final tracked = widget.currentAnime.value;
    final preferredRaw = widget.isManga
        ? widget.media.totalChapters
        : widget.media.totalEpisodes;
    final fallbackRaw = tracked?.totalEpisodes;
    return _parseKnownPositiveInt(preferredRaw) ??
        _parseKnownPositiveInt(fallbackRaw);
  }

  void _setProgress(int value, {bool updateController = true}) {
    if (_simklSeasons.isNotEmpty) {
      final validSeasons =
          _simklSeasons.keys.where((k) => k > 0).toList()..sort();
      final currentSeasonMax = _simklSeasons[_localSeason];

      if (currentSeasonMax != null) {
        if (value > currentSeasonMax) {
          final currentIdx = validSeasons.indexOf(_localSeason);
          if (currentIdx != -1 && currentIdx + 1 < validSeasons.length) {
            final nextSeason = validSeasons[currentIdx + 1];
            final remainder = value - currentSeasonMax;
            setState(() {
              _localSeason = nextSeason;
              _seasonController.text = _localSeason.toString();
            });
            _setProgress(remainder, updateController: updateController);
            return;
          }
        } else if (value < 0) {
          final currentIdx = validSeasons.indexOf(_localSeason);
          if (currentIdx > 0) {
            final prevSeason = validSeasons[currentIdx - 1];
            final prevMax = _simklSeasons[prevSeason] ?? 1;
            final remainder = prevMax + value + 1;
            setState(() {
              _localSeason = prevSeason;
              _seasonController.text = _localSeason.toString();
            });
            _setProgress(remainder.clamp(0, prevMax),
                updateController: updateController);
            return;
          }
        }
      }
    }

    final max = _maxTotal;
    setState(() {
      _localProgress =
          max != null ? value.clamp(0, max) : value.clamp(0, 99999);
      _syncCompletionWithProgress(max);
    });
    if (updateController) {
      _progressController.text = _localProgress.toString();
      _progressController.selection = TextSelection.collapsed(
          offset: _progressController.text.length);
    }
  }

  void _setSeason(int value, {bool updateController = true}) {
    if (_simklSeasons.isNotEmpty) {
      if (!_simklSeasons.containsKey(value)) return;
    }
    setState(() {
      _localSeason = value.clamp(1, 99999);
      if (_simklSeasons.isNotEmpty) {
        final newMax = _simklSeasons[_localSeason];
        if (newMax != null && _localProgress > newMax) {
          _localProgress = 0;
          _progressController.text = '0';
        }
      }
    });
    if (updateController) {
      _seasonController.text = _localSeason.toString();
      _seasonController.selection = TextSelection.collapsed(
          offset: _seasonController.text.length);
    }
  }

  void _applyStatusSideEffects(String newStatus) {
    if (newStatus == 'CURRENT' && _startedAt == null) {
      _startedAt = DateTime.now();
    }
    if (newStatus == 'COMPLETED') {
      _completedAt ??= DateTime.now();
      _startedAt ??= DateTime.now();
    }
  }

  /// Marks the entry as completed when progress reaches the final
  /// episode/chapter, and undoes that if progress is lowered again.
  /// Must be called inside setState.
  void _syncCompletionWithProgress(int? max) {
    if (!isAutoSwitchToCompleteEnabled()) return;
    final isLastSeason = _simklSeasons.isEmpty ||
        _simklSeasons.keys.where((k) => k > 0).every((k) => k <= _localSeason);
    final reachedEnd =
        max != null && max > 0 && _localProgress >= max && isLastSeason;

    if (reachedEnd && _localStatus != 'COMPLETED') {
      _statusBeforeAutoComplete = _localStatus;
      _completedAtBeforeAutoComplete = _completedAt;
      _localStatus = 'COMPLETED';
      _applyStatusSideEffects(_localStatus);
    } else if (!reachedEnd && _statusBeforeAutoComplete != null) {
      _localStatus = _statusBeforeAutoComplete!;
      _completedAt = _completedAtBeforeAutoComplete;
      _statusBeforeAutoComplete = null;
      _completedAtBeforeAutoComplete = null;
    }
  }

  void _showStatusSelectionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AnymeXDialog(
          title: context.l10n.selectStatus,
          showCancelButton: true,
          confirmText: context.l10n.done2,
          onConfirm: () {},
          contentWidget: AnymeXTileBuilder<(String, String)>(
            items: _statuses.map((s) {
              final label = s.$1 == 'CURRENT'
                  ? (widget.isManga ? 'Reading' : 'Watching')
                  : s.$2;
              return (s.$1, label);
            }).toList(),
            selectedItem: (_localStatus, _statuses.firstWhere((s) => s.$1 == _localStatus, orElse: () => _statuses.first).$2),
            isSelected: (item) => item.$1 == _localStatus,
            getTitle: (item) => item.$2,
            onItemPressed: (item) {
              setDialogState(() {
                _localStatus = item.$1;
                // A manual choice overrides any automatic completion.
                _statusBeforeAutoComplete = null;
                _completedAtBeforeAutoComplete = null;
                _applyStatusSideEffects(_localStatus);
              });
              setState(() {});
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = _statuses.firstWhere((s) => s.$1 == _localStatus, orElse: () => _statuses.first).$2;
    final displayStatus = _localStatus == 'CURRENT'
        ? (widget.isManga ? 'Reading' : 'Watching')
        : statusLabel;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),
        const SizedBox(height: 14),
        AnymeXSectionBuilder(
          margin: EdgeInsets.zero,
          children: [
            AnymeXTile(
              icon: Icons.info_outline_rounded,
              title: context.l10n.status,
              subtitle: displayStatus,
              onTap: () => _showStatusSelectionDialog(context),
            ),
            if (widget.media.serviceType == ServicesType.simkl &&
                !widget.isManga) ...[
              if (_isLoadingSeasons)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                _buildSeasonRow(context),
            ],
            _buildProgressRow(context),
            AnymeXTile.slider(
              icon: Icons.star_rounded,
              title: context.l10n.detailsScore,
              subtitle: _getScoreDisplayLabel(_localScore),
              value: _localScore,
              min: _minScore,
              max: _maxScore,
              divisions: _divisions,
              onChanged: (v) => setState(() => _localScore = v),
            ),
            AnymeXTile(
              icon: Icons.calendar_today_rounded,
              title: context.l10n.startDate,
              subtitle:
                  _startedAt != null ? _formatDate(_startedAt!) : context.l10n.notSet,
              onTap: () => _pickDate(context, isStart: true),
              trailing: _startedAt != null
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () => setState(() {
                        _startedAt = null;
                        _userEditedStartedAt = true;
                      }),
                    )
                  : null,
              showChevron: _startedAt == null,
            ),
            AnymeXTile(
              icon: Icons.event_available_rounded,
              title: context.l10n.finishDate,
              subtitle: _completedAt != null
                  ? _formatDate(_completedAt!)
                  : context.l10n.notSet,
              onTap: () => _pickDate(context, isStart: false),
              trailing: _completedAt != null
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () => setState(() {
                        _completedAt = null;
                        _userEditedCompletedAt = true;
                      }),
                    )
                  : null,
              showChevron: _completedAt == null,
            ),
            if (widget.media.serviceType.isAL)
              AnymeXTile.toggle(
                icon: Icons.lock_rounded,
                title: context.l10n.privateEntry,
                subtitle: context.l10n.hiddenFromYourPublicProfile,
                value: _isPrivate,
                onChanged: (val) => setState(() => _isPrivate = val),
              ),
            if (_isMal) _buildMalTagsTile(context),
            if (_isAnilistLogged) _buildAnilistCustomListsTile(context),
          ],
        ),
        const SizedBox(height: 16),
        _buildActionButtons(context),
      ],
    );
  }


  Widget _buildHeader(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXText(
                context.l10n.editMediaEntry,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
              ),
              const SizedBox(height: 2),
              AnymeXText(
                widget.media.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => Get.back(),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.surfaceContainerHighest,
            ),
            child: Icon(Icons.close_rounded,
                size: 16, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildSeasonRow(BuildContext context) {
    final colors = context.colors;

    final validSeasons =
        _simklSeasons.keys.where((k) => k > 0).toList();
    final maxSeason = validSeasons.isNotEmpty
        ? validSeasons.reduce((a, b) => a > b ? a : b)
        : null;

    return AnymeXTile(
      icon: Icons.layers_rounded,
      title: context.l10n.season,
      subtitle: maxSeason != null ? '$_localSeason / $maxSeason' : _localSeason.toString(),
      showChevron: false,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.primary.opaque(0.12, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnymeXText(
          '$_localSeason',
          size: 12,
          variant: TextVariant.semiBold,
          color: colors.primary,
        ),
      ),
      customContent: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            _buildStepButton(
              context,
              icon: Icons.remove_rounded,
              onTap:
                  _localSeason > 1 ? () => _setSeason(_localSeason - 1) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildSeasonInput(context),
            ),
            const SizedBox(width: 10),
            _buildStepButton(
              context,
              icon: Icons.add_rounded,
              onTap: (maxSeason == null || _localSeason < maxSeason)
                  ? () => _setSeason(_localSeason + 1)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeasonInput(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      height: 40,
      child: TextFormField(
        controller: _seasonController,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        style: Theme.of(context).textTheme.bodyMedium,
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: colors.surfaceContainerHighest,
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
          hintText: context.l10n.season,
          hintStyle: TextStyle(color: colors.onSurfaceVariant),
        ),
        onChanged: (v) {
          final n = int.tryParse(v);
          if (n != null && n >= 1) _setSeason(n, updateController: false);
        },
      ),
    );
  }

  Widget _buildProgressRow(BuildContext context) {
    final colors = context.colors;
    final max = _maxTotal;
    final pct = max != null ? (_localProgress / max).clamp(0.0, 1.0) : null;
    final overall = _overallTotal;

    final extraTotal = (overall != null && _simklSeasons.isNotEmpty)
        ? context.l10n.totalCountSuffix('$overall')
        : '';
    final subtitleText = '$_localProgress / $_displayTotal$extraTotal';

    return AnymeXTile(
      icon: widget.isManga
          ? Icons.menu_book_rounded
          : Icons.play_circle_outline_rounded,
      title: context.l10n.progress,
      subtitle: subtitleText,
      showChevron: false,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.primary.opaque(0.12, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnymeXText(
          '$_localProgress',
          size: 12,
          variant: TextVariant.semiBold,
          color: colors.primary,
        ),
      ),
      customContent: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          children: [
            Row(
              children: [
                _buildStepButton(
                  context,
                  icon: Icons.remove_rounded,
                  onTap: _localProgress > 0
                      ? () => _setProgress(_localProgress - 1)
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: pct != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 4,
                            backgroundColor: colors.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(colors.primary),
                          ),
                        )
                      : _buildProgressInput(context),
                ),
                const SizedBox(width: 10),
                _buildStepButton(
                  context,
                  icon: Icons.add_rounded,
                  onTap: (max == null || _localProgress < max)
                      ? () => _setProgress(_localProgress + 1)
                      : null,
                ),
              ],
            ),
            if (pct != null) ...[
              const SizedBox(height: 8),
              _buildProgressInput(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressInput(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      height: 40,
      child: TextFormField(
        controller: _progressController,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        style: Theme.of(context).textTheme.bodyMedium,
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: colors.surfaceContainerHighest,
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
          hintText: widget.isManga ? 'Chapters' : 'Episodes',
          hintStyle: TextStyle(color: colors.onSurfaceVariant),
        ),
        onChanged: (v) {
          final n = int.tryParse(v);
          if (n != null && n >= 0) _setProgress(n, updateController: false);
        },
      ),
    );
  }

  Widget _buildStepButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    final colors = context.colors;
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? colors.onSurface : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  void _addTagsFromRaw(String raw, {bool updateState = true}) {
    final parts = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    var added = false;
    for (final tag in parts) {
      if (!_localTags.contains(tag)) {
        _localTags.add(tag);
        added = true;
      }
    }
    if (added) {
      _tagsController.clear();
      if (updateState) setState(() {});
    }
  }

  Widget _buildTagOrCustomListInputRow(
    BuildContext context, {
    required TextEditingController controller,
    required String hintText,
    required ValueChanged<String> onSubmit,
    bool splitOnComma = false,
  }) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: controller,
              style: Theme.of(context).textTheme.bodyMedium,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                hintText: hintText,
                hintStyle: TextStyle(color: colors.onSurfaceVariant),
              ),
              onChanged: splitOnComma
                  ? (val) {
                      if (val.contains(',')) {
                        onSubmit(val);
                      }
                    }
                  : null,
              onSubmitted: onSubmit,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _buildStepButton(
          context,
          icon: Icons.add_rounded,
          onTap: () => onSubmit(controller.text),
        ),
      ],
    );
  }

  void _addCustomListFromRaw(String raw, {bool updateState = true}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    if (!_availableAnilistCustomLists.contains(trimmed)) {
      _availableAnilistCustomLists.add(trimmed);
      _createdAnilistCustomLists.add(trimmed);
    }
    if (!_selectedAnilistCustomLists.contains(trimmed)) {
      _selectedAnilistCustomLists.add(trimmed);
    }
    _customListController.clear();
    if (updateState) setState(() {});
  }

  Widget _buildAnilistCustomListsTile(BuildContext context) {
    final colors = context.colors;
    return AnymeXTile(
      icon: Icons.bookmarks_outlined,
      title: context.l10n.customLists,
      subtitle: _selectedAnilistCustomLists.isEmpty
          ? context.l10n.noCustomListsSelected
          : _selectedAnilistCustomLists.join(', '),
      showChevron: false,
      customContent: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_availableAnilistCustomLists.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _availableAnilistCustomLists.map((listName) {
                  final selected =
                      _selectedAnilistCustomLists.contains(listName);
                  return FilterChip(
                    label: AnymeXText(
                      listName,
                      size: 12,
                      variant: TextVariant.semiBold,
                    ),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          if (!_selectedAnilistCustomLists.contains(listName)) {
                            _selectedAnilistCustomLists.add(listName);
                          }
                        } else {
                          _selectedAnilistCustomLists.remove(listName);
                        }
                      });
                    },
                    selectedColor:
                        colors.primary.opaque(0.18, iReallyMeanIt: true),
                    backgroundColor: colors.surfaceContainerHighest,
                    side: BorderSide(
                      color: selected
                          ? colors.primary.opaque(0.4, iReallyMeanIt: true)
                          : Colors.transparent,
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
            ],
            _buildTagOrCustomListInputRow(
              context,
              controller: _customListController,
              hintText: context.l10n.addCustomListHint,
              onSubmit: _addCustomListFromRaw,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMalTagsTile(BuildContext context) {
    final colors = context.colors;
    final malService = Get.find<ServiceHandler>().malService;
    final existingMap = widget.isManga
        ? malService.mangaTagLists.value
        : malService.animeTagLists.value;
    final suggestions = existingMap.keys
        .where((t) => !_localTags.contains(t))
        .toList();

    return AnymeXTile(
      icon: Icons.label_outline_rounded,
      title: context.l10n.malTags,
      subtitle:
          _localTags.isEmpty ? context.l10n.noTagsAdded : _localTags.join(', '),
      showChevron: false,
      customContent: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_localTags.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _localTags
                    .map(
                      (tag) => InputChip(
                        label: AnymeXText(
                          tag,
                          size: 12,
                          variant: TextVariant.semiBold,
                        ),
                        deleteIcon: const Icon(Icons.close_rounded, size: 15),
                        onDeleted: () =>
                            setState(() => _localTags.remove(tag)),
                        backgroundColor:
                            colors.primary.opaque(0.14, iReallyMeanIt: true),
                        side: BorderSide(
                          color:
                              colors.primary.opaque(0.3, iReallyMeanIt: true),
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
            ],
            _buildTagOrCustomListInputRow(
              context,
              controller: _tagsController,
              hintText: context.l10n.addTagHint,
              splitOnComma: true,
              onSubmit: _addTagsFromRaw,
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: suggestions
                    .map(
                      (tag) => ActionChip(
                        label: AnymeXText('+ $tag', size: 11),
                        onPressed: () =>
                            setState(() => _localTags.add(tag)),
                        backgroundColor: colors.surfaceContainerHighest,
                        side: BorderSide.none,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    final colors = context.colors;
    final actionsDisabled = _isLoadingSeasons || _isSaving;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 46,
            child: AnymeXContainerButton(
              onTap: actionsDisabled ? null : () => _confirmDelete(context),
              color: colors.surfaceContainerHighest,
              border: BorderSide.none,
              borderRadius: BorderRadius.circular(14),
              child: AnymeXText(
                context.l10n.delete,
                style: TextStyle(
                  color: colors.error,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 46,
            child: AnymeXContainerButton(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                      if (actionsDisabled) return;
                      setState(() => _isSaving = true);
                      try {
                        final normalizedScore = _getNormalizedScore(_localScore);
                        if (_isMal && _tagsController.text.trim().isNotEmpty) {
                          _addTagsFromRaw(_tagsController.text,
                              updateState: false);
                        }
                        if (_isAnilistLogged &&
                            _customListController.text.trim().isNotEmpty) {
                          _addCustomListFromRaw(_customListController.text,
                              updateState: false);
                        }
                        await widget.onUpdate(
                          widget.media.id,
                          normalizedScore,
                          _localStatus,
                          _localProgress,
                          _localSeason,
                          _startedAt,
                          _completedAt,
                          widget.media.serviceType.isAL ? _isPrivate : null,
                        );
                        if (_isMal && !listEquals(_localTags, _initialTags)) {
                          await Get.find<ServiceHandler>()
                              .malService
                              .updateListEntry(UpdateListEntryParams(
                                listId: _malMediaId,
                                isAnime: !widget.isManga,
                                listTags: _localTags,
                                crossSync: false,
                              ));
                        }
                        if (_isAnilistLogged &&
                            !setEquals(_selectedAnilistCustomLists.toSet(),
                                _initialAnilistCustomLists)) {
                          final auth = Get.find<AnilistAuth>();
                          if (_createdAnilistCustomLists.isNotEmpty) {
                            await auth.ensureCustomListsExist(
                              _createdAnilistCustomLists,
                              isAnime: !widget.isManga,
                            );
                          }
                          await Get.find<ServiceHandler>()
                              .anilistService
                              .updateListEntry(UpdateListEntryParams(
                                listId: _anilistMediaId,
                                isAnime: !widget.isManga,
                                customLists: _selectedAnilistCustomLists,
                                crossSync: false,
                              ));
                        }
                        if (mounted) Get.back();
                      } catch (e) {
                        if (mounted) {
                          errorSnackBar(
                              Get.context!.l10n.failedToUpdateListEntry);
                        }
                      } finally {
                        if (mounted) {
                          setState(() => _isSaving = false);
                        }
                      }
                    },
              color: colors.primary,
              border: BorderSide.none,
              child: SizedBox(
                width: 102,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: _isSaving ? 0 : 1,
                      child: AnymeXText(
                        context.l10n.saveChanges,
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (_isSaving)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(colors.onPrimary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _confirmDelete(BuildContext context) {
    AnymeXDialog(
      title: context.l10n.delete,
      message: context.l10n.areYouSureYouWantToDeleteThisEntry,
      confirmText: context.l10n.delete,
      cancelText: context.l10n.cancel,
      onConfirm: () {
        if (!mounted) return;
        Navigator.pop(this.context);
        widget.onDelete(widget.media.id);
      },
    ).show(context);
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')} / '
      '${date.month.toString().padLeft(2, '0')} / '
      '${date.year}';

  Future<void> _pickDate(BuildContext context, {required bool isStart}) async {
    final initial = isStart
        ? (_startedAt ?? DateTime.now())
        : (_completedAt ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1990),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
          data: Theme.of(ctx).copyWith(colorScheme: context.colors),
          child: child!),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startedAt = picked;
        _userEditedStartedAt = true;
      } else {
        _completedAt = picked;
        _userEditedCompletedAt = true;
      }
    });
  }
}
