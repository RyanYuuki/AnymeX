import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/search/widgets/search_filter_kit.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_expansion_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SearchFilterConstants {
  static Map<String, int> animeStreamingServices = {};
  static Map<String, Map<String, List<int>>> mangaReadableOnServices = {};

  static void updateStreamingServices(List<Map<String, dynamic>> services) {
    final animeServices = <String, int>{};
    final mangaByLang = <String, Map<String, List<int>>>{};

    for (final s in services) {
      final id = s['id'] as int;
      final site = s['site'] as String;
      final lang = s['language'] as String?;

      animeServices[site] = id;

      final langKey = (lang ?? 'GLOBAL').toUpperCase();
      mangaByLang.putIfAbsent(langKey, () => {});
      mangaByLang[langKey]!.putIfAbsent(site, () => []);
      mangaByLang[langKey]![site]!.add(id);
    }

    animeStreamingServices = animeServices;
    mangaReadableOnServices = mangaByLang;
  }

  static String formatSort(String sortBy) {
    final l10n = Get.context!.l10n;
    switch (sortBy) {
      case 'SCORE_DESC':
        return l10n.scoreDesc;
      case 'SCORE':
        return l10n.scoreAsc;
      case 'POPULARITY_DESC':
        return l10n.popularityDesc;
      case 'POPULARITY':
        return l10n.popularityAsc;
      case 'TRENDING_DESC':
        return l10n.trendingDesc;
      case 'TRENDING':
        return l10n.trendingAsc;
      case 'START_DATE_DESC':
        return l10n.sortNewest;
      case 'START_DATE':
        return l10n.sortOldest;
      case 'TITLE_ROMAJI':
        return l10n.titleAZ;
      case 'TITLE_ROMAJI_DESC':
        return l10n.titleZA;
      default:
        return sortBy;
    }
  }

  static String formatStatus(String status, {bool isManga = false}) {
    final l10n = Get.context!.l10n;
    switch (status) {
      case 'FINISHED':
        return 'Finished';
      case 'RELEASING':
        return isManga ? 'Releasing' : 'Airing';
      case 'NOT_YET_RELEASED':
        return isManga ? l10n.notYetReleased : l10n.notYetAired;
      case 'HIATUS':
        return 'Hiatus';
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return status;
    }
  }

  static String formatFormat(String format, {bool isManga = false}) {
    if (isManga) {
      switch (format) {
        case 'MANGA':
          return 'Manga';
        case 'NOVEL':
          return 'Light Novel';
        case 'ONE_SHOT':
          return 'One Shot';
        default:
          return format;
      }
    }
    switch (format) {
      case 'TV':
        return Get.context!.l10n.tvShowLabel;
      case 'TV_SHORT':
        return 'TV Short';
      case 'MOVIE':
        return 'Movie';
      case 'SPECIAL':
        return 'Special';
      case 'OVA':
        return 'OVA';
      case 'ONA':
        return 'ONA';
      case 'MUSIC':
        return 'Music';
      default:
        return format;
    }
  }

  static String formatCountry(String country) {
    switch (country) {
      case 'JP':
        return 'Japan';
      case 'KR':
        return 'South Korea';
      case 'CN':
        return 'China';
      case 'TW':
        return 'Taiwan';
      default:
        return country;
    }
  }
}

enum ServiceType { anilist, mal }

class FilterConfig {
  const FilterConfig._({
    required this.serviceType,
    required this.isManga,
    this.supportsYear = true,
    this.supportsGenres = true,
    this.supportsTags = true,
    this.supportsSeason = true,
    this.supportsCountry = false,
    this.supportsSource = false,
    this.supportsStreaming = false,
    this.supportsRanges = false,
    this.supportsOnList = false,
    this.supportsAdult = false,
    this.supportsExclude = false,
  });

  final ServiceType serviceType;
  final bool isManga;
  final bool supportsYear;
  final bool supportsGenres;
  final bool supportsTags;
  final bool supportsSeason;
  final bool supportsCountry;
  final bool supportsSource;
  final bool supportsStreaming;
  final bool supportsRanges;
  final bool supportsOnList;
  final bool supportsAdult;
  final bool supportsExclude;

  static const anilistAnime = FilterConfig._(
    serviceType: ServiceType.anilist,
    isManga: false,
    supportsCountry: true,
    supportsSource: true,
    supportsStreaming: true,
    supportsRanges: true,
    supportsOnList: true,
    supportsAdult: true,
    supportsExclude: true,
  );

  static const anilistManga = FilterConfig._(
    serviceType: ServiceType.anilist,
    isManga: true,
    supportsSeason: false,
    supportsCountry: true,
    supportsSource: true,
    supportsStreaming: true,
    supportsRanges: true,
    supportsOnList: true,
    supportsAdult: true,
    supportsExclude: true,
  );

  static const malAnime = FilterConfig._(
    serviceType: ServiceType.mal,
    isManga: false,
  );

  static const malManga = FilterConfig._(
    serviceType: ServiceType.mal,
    isManga: true,
    supportsSeason: false,
  );
}

void prefetchFilterMeta({
  String mediaType = 'anime',
  FilterConfig? config,
}) {
  final resolved = config ??
      (mediaType == 'manga'
          ? FilterConfig.anilistManga
          : FilterConfig.anilistAnime);

  if (resolved.serviceType == ServiceType.anilist) {
    AnilistData.fetchFilterData(isManga: resolved.isManga);
  } else {
    AnilistData.fetchMalFilterData(isManga: resolved.isManga);
  }
}

void showFilterBottomSheet(
  BuildContext context,
  Function(dynamic args) onApplyFilter, {
  Map<String, dynamic>? currentFilters,
  String mediaType = 'anime',
  FilterConfig? config,
}) {
  final resolved = config ??
      (mediaType == 'manga'
          ? FilterConfig.anilistManga
          : FilterConfig.anilistAnime);

  prefetchFilterMeta(mediaType: mediaType, config: resolved);

  AnymeXSheet(
    showDragHandle: true,
    headerIcon: buildFilterHeroIcon(context),
    heroTitle: 'Filters',
    heroSubtitle: 'Refine your search results',
    customWidget: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.56,
      child: SearchFilterSheet(
        onApplyFilter: onApplyFilter,
        currentFilters: currentFilters,
        mediaType: mediaType,
        config: resolved,
        isInSheet: true,
        onClose: () => Navigator.pop(context),
      ),
    ),
  ).show(context);
}

class SearchFilterSheet extends StatefulWidget {
  const SearchFilterSheet({
    super.key,
    required this.onApplyFilter,
    this.currentFilters,
    this.mediaType = 'anime',
    required this.config,
    this.onClose,
    this.isInSheet = false,
  });

  final Function(dynamic args) onApplyFilter;
  final Map<String, dynamic>? currentFilters;
  final String mediaType;
  final FilterConfig config;
  final VoidCallback? onClose;
  final bool isInSheet;

  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  static const _sortAllowlist = {
    'TITLE_ROMAJI',
    'POPULARITY',
    'TRENDING',
    'SCORE',
    'START_DATE',
  };

  static const _sortLabelOverrides = {
    'TITLE_ROMAJI': 'Title',
    'POPULARITY': 'Popularity',
    'TRENDING': 'Trending',
    'SCORE': 'Score',
    'START_DATE': 'Start Date',
  };

  static const _sourceLabels = {
    'ORIGINAL': 'Original',
    'MANGA': 'Manga',
    'LIGHT_NOVEL': 'Light Novel',
    'VISUAL_NOVEL': 'Visual Novel',
    'VIDEO_GAME': 'Video Game',
    'NOVEL': 'Novel',
    'DOUJINSHI': 'Doujinshi',
    'ANIME': 'Anime',
    'WEB_NOVEL': 'Web Novel',
    'LIVE_ACTION': 'Live Action',
    'GAME': 'Game',
    'COMIC': 'Comic',
    'MULTIMEDIA_PROJECT': 'Multimedia Project',
    'PICTURE_BOOK': 'Picture Book',
    'OTHER': 'Other',
  };

  static const _countryLabels = {
    'JP': 'Japan',
    'KR': 'South Korea',
    'CN': 'China',
    'TW': 'Taiwan',
  };

  bool _isFilterDataLoaded = false;
  String _tagQuery = '';
  final TextEditingController _tagSearchController = TextEditingController();

  Map<String, Map<String, String>> sortOptions = {};
  List<String> seasons = [];
  List<String> statuses = [];
  List<String> formats = [];
  List<String> sources = [];
  List<String> countries = [];
  List<String> genres = [];
  List<String> allTags = [];

  String? selectedSortBy;
  String? selectedSortType;
  String? selectedSeason;
  String? selectedStatus;
  String? selectedFormat;
  List<String> selectedGenres = [];
  List<String> selectedTags = [];
  String? selectedCountry;
  List<int> selectedStreamingOn = [];
  int? selectedYear;
  RangeValues yearRange = const RangeValues(1940, 2027);
  bool useYearRange = false;
  RangeValues episodeRange = const RangeValues(0, 150);
  bool useEpisodeRange = false;
  RangeValues durationRange = const RangeValues(0, 170);
  bool useDurationRange = false;
  RangeValues chaptersRange = const RangeValues(0, 500);
  bool useChaptersRange = false;
  RangeValues volumesRange = const RangeValues(0, 50);
  bool useVolumesRange = false;
  String? selectedSource;
  bool onlyShowMine = false;
  bool hideMine = false;
  String? _pendingSortRestore;

  int _minYear = 1940;
  double _maxEpisodes = 150;
  double _maxDuration = 170;
  double _maxChapters = 500;
  double _maxVolumes = 50;

  bool get isManga => widget.mediaType == 'manga';
  FilterConfig get cfg => widget.config;

  @override
  void initState() {
    super.initState();
    _loadCurrentFilters();
    _fetchFilterData();
  }

  @override
  void didUpdateWidget(covariant SearchFilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentFilters != widget.currentFilters ||
        oldWidget.config != widget.config ||
        oldWidget.mediaType != widget.mediaType) {
      _loadCurrentFilters();
      if (oldWidget.config != widget.config ||
          oldWidget.mediaType != widget.mediaType) {
        _isFilterDataLoaded = false;
        _fetchFilterData();
      }
    }
  }

  @override
  void dispose() {
    _tagSearchController.dispose();
    super.dispose();
  }

  static Map<String, Map<String, String>> _buildSortOptions(
    List<String> rawSorts,
  ) {
    final pairs = <String, Map<String, String>>{};
    for (final base in _sortAllowlist) {
      final hasAsc = rawSorts.contains(base);
      final hasDesc = rawSorts.contains('${base}_DESC');
      if (!hasAsc && !hasDesc) continue;
      final desc = hasDesc ? '${base}_DESC' : base;
      final asc = hasAsc ? base : desc;
      final label = _sortLabelOverrides[base] ?? base;
      pairs[label] = {'desc': desc, 'asc': asc};
    }
    return pairs;
  }

  Future<void> _fetchFilterData() async {
    if (cfg.serviceType == ServiceType.anilist) {
      final data = await AnilistData.fetchFilterData(isManga: isManga);
      if (!mounted) return;
      setState(() {
        genres = (data['genres'] as List<String>?) ?? [];
        allTags = (data['tags'] as List<String>?) ?? [];

        final allFormats = (data['formats'] as List<String>?) ?? [];
        formats = isManga
            ? allFormats
                .where((f) => ['MANGA', 'NOVEL', 'ONE_SHOT'].contains(f))
                .toList()
            : allFormats
                .where((f) => !['MANGA', 'NOVEL', 'ONE_SHOT'].contains(f))
                .toList();

        final allStatuses = (data['statuses'] as List<String>?) ?? [];
        statuses = isManga
            ? allStatuses
            : allStatuses.where((s) => s != 'HIATUS').toList();

        final allSources = (data['sources'] as List<String>?) ?? [];
        final sourceSet = allSources.toSet();
        final orderedSources = [
          ..._sourceLabels.keys.where(sourceSet.contains),
          ...allSources.where((s) => !_sourceLabels.containsKey(s)),
        ];
        sources = isManga
            ? orderedSources.where((s) => s != 'ANIME').toList()
            : orderedSources;

        seasons = (data['seasons'] as List<String>?) ?? [];
        sortOptions =
            _buildSortOptions((data['sortOptions'] as List<String>?) ?? []);
        _restoreSortFromRawValue();
        countries = (data['countries'] as List<String>?) ?? [];

        _minYear = (data['minYear'] as int?) ?? 1940;
        _maxEpisodes = (data['maxEpisodes'] as double?) ?? 150;
        _maxDuration = (data['maxDuration'] as double?) ?? 170;
        _maxChapters = (data['maxChapters'] as double?) ?? 500;
        _maxVolumes = (data['maxVolumes'] as double?) ?? 50;

        if (!useYearRange && selectedYear == null) {
          yearRange =
              RangeValues(_minYear.toDouble(), DateTime.now().year + 1.0);
        }
        if (!useEpisodeRange) episodeRange = RangeValues(0, _maxEpisodes);
        if (!useDurationRange) durationRange = RangeValues(0, _maxDuration);
        if (!useChaptersRange) chaptersRange = RangeValues(0, _maxChapters);
        if (!useVolumesRange) volumesRange = RangeValues(0, _maxVolumes);

        final services =
            (data['streamingServices'] as List<Map<String, dynamic>>?) ?? [];
        SearchFilterConstants.updateStreamingServices(services);
        _isFilterDataLoaded = true;
      });
    } else {
      final data = await AnilistData.fetchMalFilterData(isManga: isManga);
      if (!mounted) return;
      setState(() {
        genres = (data['genres'] as List<String>?) ?? [];
        _isFilterDataLoaded = true;
      });
    }
  }

  void _loadCurrentFilters() {
    selectedSortBy = null;
    selectedSortType = null;
    selectedSeason = null;
    selectedStatus = null;
    selectedCountry = null;
    selectedYear = null;
    selectedFormat = null;
    selectedGenres = [];
    selectedTags = [];
    selectedStreamingOn = [];
    useYearRange = false;
    useEpisodeRange = false;
    useDurationRange = false;
    useChaptersRange = false;
    useVolumesRange = false;
    selectedSource = null;
    onlyShowMine = false;
    hideMine = false;

    final filters = widget.currentFilters;
    if (filters == null) return;

    String? currentSort;
    if (filters['sort'] is List && (filters['sort'] as List).isNotEmpty) {
      currentSort = (filters['sort'] as List).first.toString();
    } else if (filters['sort'] is String) {
      currentSort = filters['sort'];
    }
    if (currentSort != null) {
      _pendingSortRestore = currentSort;
      _restoreSortFromRawValue();
    }

    selectedSeason = filters['season'];
    selectedStatus = filters['status'];
    selectedCountry = filters['countryOfOrigin'];
    onlyShowMine = filters['onList'] ?? false;
    hideMine = filters['onList'] == false;
    if (filters['source'] is String) selectedSource = filters['source'];

    if (filters['format'] is List && (filters['format'] as List).isNotEmpty) {
      selectedFormat = (filters['format'] as List).first?.toString();
    } else if (filters['format'] is String) {
      selectedFormat = filters['format'];
    }
    if (filters['genres'] is List) {
      selectedGenres = List<String>.from(filters['genres']);
    }
    if (filters['tags'] is List) {
      selectedTags = List<String>.from(filters['tags']);
    }
    if (filters['licensedBy'] is List) {
      selectedStreamingOn = List<int>.from(filters['licensedBy']);
    }

    final yearVal = filters['year'];
    if (yearVal is String && yearVal.endsWith('%')) {
      selectedYear = int.tryParse(yearVal.replaceAll('%', ''));
    } else if (yearVal is int) {
      selectedYear = yearVal;
    }

    final yg = filters['yearGreater'];
    final yl = filters['yearLesser'];
    if (yg != null && yl != null) {
      yearRange = RangeValues(
        ((yg as int) ~/ 10000).toDouble(),
        (((yl as int) ~/ 10000) - 1).toDouble(),
      );
      useYearRange = true;
    }

    final eg = filters['episodeGreater'];
    final el = filters['episodeLesser'];
    if (eg != null && el != null) {
      episodeRange =
          RangeValues((eg as int).toDouble(), (el as int).toDouble());
      useEpisodeRange = true;
    }

    final dg = filters['durationGreater'];
    final dl = filters['durationLesser'];
    if (dg != null && dl != null) {
      durationRange =
          RangeValues((dg as int).toDouble(), (dl as int).toDouble());
      useDurationRange = true;
    }

    final cg = filters['chapterGreater'];
    final cl = filters['chapterLesser'];
    if (cg != null && cl != null) {
      chaptersRange =
          RangeValues((cg as int).toDouble(), (cl as int).toDouble());
      useChaptersRange = true;
    }

    final vg = filters['volumeGreater'];
    final vl = filters['volumeLesser'];
    if (vg != null && vl != null) {
      volumesRange =
          RangeValues((vg as int).toDouble(), (vl as int).toDouble());
      useVolumesRange = true;
    }
  }

  void _restoreSortFromRawValue() {
    if (_pendingSortRestore == null || sortOptions.isEmpty) return;
    for (final sortKey in sortOptions.keys) {
      if (sortOptions[sortKey]!['desc'] == _pendingSortRestore) {
        selectedSortBy = sortKey;
        selectedSortType = 'desc';
        _pendingSortRestore = null;
        return;
      }
      if (sortOptions[sortKey]!['asc'] == _pendingSortRestore) {
        selectedSortBy = sortKey;
        selectedSortType = 'asc';
        _pendingSortRestore = null;
        return;
      }
    }
  }

  int _getActiveFilterCount() {
    int count = 0;
    if (selectedSortBy != null) count++;
    if (selectedFormat != null) count++;
    if (selectedSeason != null) count++;
    if (selectedStatus != null) count++;
    if (selectedCountry != null) count++;
    if (selectedYear != null || useYearRange) count++;
    if (useEpisodeRange) count++;
    if (useDurationRange) count++;
    if (useChaptersRange) count++;
    if (useVolumesRange) count++;
    if (selectedSource != null) count++;
    if (onlyShowMine || hideMine) count++;
    count += selectedGenres.length;
    count += selectedTags.length;
    count += selectedStreamingOn.length;
    return count;
  }

  Map<String, dynamic> get _flatServiceMap {
    if (!isManga) return SearchFilterConstants.animeStreamingServices;
    final flat = <String, List<int>>{};
    for (final group in SearchFilterConstants.mangaReadableOnServices.values) {
      flat.addAll(group);
    }
    return flat;
  }

  void _resetFilters() {
    setState(() {
      selectedSortBy = null;
      selectedSortType = null;
      selectedSeason = null;
      selectedStatus = null;
      selectedCountry = null;
      selectedYear = null;
      selectedFormat = null;
      selectedGenres.clear();
      selectedTags.clear();
      selectedStreamingOn.clear();
      useYearRange = false;
      yearRange = RangeValues(_minYear.toDouble(), DateTime.now().year + 1.0);
      useEpisodeRange = false;
      episodeRange = RangeValues(0, _maxEpisodes);
      useDurationRange = false;
      durationRange = RangeValues(0, _maxDuration);
      useChaptersRange = false;
      chaptersRange = RangeValues(0, _maxChapters);
      useVolumesRange = false;
      volumesRange = RangeValues(0, _maxVolumes);
      selectedSource = null;
      onlyShowMine = false;
      hideMine = false;
    });
    _applyFilters(closeSheet: false);
  }

  void _applyFilters({bool closeSheet = true}) {
    List<String>? finalSort;
    if (selectedSortBy != null && selectedSortType != null) {
      final s = sortOptions[selectedSortBy!]?[selectedSortType!];
      if (s != null) finalSort = [s];
    }

    final result = <String, dynamic>{
      'season': isManga ? null : selectedSeason,
      'sort': finalSort,
      'format': selectedFormat,
      'genres': selectedGenres.isEmpty ? null : selectedGenres,
      'tags': selectedTags.isEmpty ? null : selectedTags,
      'status': selectedStatus,
      'countryOfOrigin': selectedCountry,
      'licensedBy':
          selectedStreamingOn.isEmpty ? null : selectedStreamingOn.toList(),
      'isLicensed': selectedStreamingOn.isNotEmpty ? true : null,
      'onList': onlyShowMine
          ? true
          : hideMine
              ? false
              : null,
      'source': selectedSource,
    };

    if (!useYearRange && selectedYear != null) {
      result['year'] = '$selectedYear%';
    }
    if (useYearRange) {
      result['yearGreater'] = yearRange.start.toInt() * 10000;
      if (yearRange.end < DateTime.now().year + 1) {
        result['yearLesser'] = (yearRange.end.toInt() + 1) * 10000;
      }
    }

    if (!isManga) {
      if (useEpisodeRange) {
        result['episodeGreater'] = episodeRange.start.toInt();
        if (episodeRange.end < _maxEpisodes) {
          result['episodeLesser'] = episodeRange.end.toInt();
        }
      }
      if (useDurationRange) {
        result['durationGreater'] = durationRange.start.toInt();
        if (durationRange.end < _maxDuration) {
          result['durationLesser'] = durationRange.end.toInt();
        }
      }
    } else {
      if (useChaptersRange) {
        result['chapterGreater'] = chaptersRange.start.toInt();
        if (chaptersRange.end < _maxChapters) {
          result['chapterLesser'] = chaptersRange.end.toInt();
        }
      }
      if (useVolumesRange) {
        result['volumeGreater'] = volumesRange.start.toInt();
        if (volumesRange.end < _maxVolumes) {
          result['volumeLesser'] = volumesRange.end.toInt();
        }
      }
    }

    widget.onApplyFilter(result);
    if (closeSheet) widget.onClose?.call();
  }

  @override
  Widget build(BuildContext context) {
    final horizontalPad = widget.isInSheet ? 0.0 : 16.0;
    final bottomPad = widget.isInSheet ? 72.0 : 88.0;

    return Stack(
      children: [
        Column(
          children: [
            if (!widget.isInSheet)
              buildFilterHeader(
                context,
                onClose: widget.onClose,
              ),
            Expanded(
              child: _isFilterDataLoaded
                  ? SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        2,
                        horizontalPad,
                        bottomPad,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (sortOptions.isNotEmpty) ...[
                            _buildSortSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsSeason && seasons.isNotEmpty) ...[
                            _buildSingleSelectPills(
                              title: context.l10n.season,
                              icon: Icons.calendar_today_rounded,
                              options: seasons,
                              selected: selectedSeason,
                              labelOf: (s) =>
                                  {
                                    'WINTER': context.l10n.seasonWinter,
                                    'SPRING': context.l10n.seasonSpring,
                                    'SUMMER': context.l10n.seasonSummer,
                                    'FALL': context.l10n.seasonFall,
                                  }[s] ??
                                  s,
                              onSelect: (v) =>
                                  setState(() => selectedSeason = v),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (statuses.isNotEmpty) ...[
                            _buildSingleSelectPills(
                              title: isManga
                                  ? context.l10n.publishingStatus
                                  : context.l10n.airingStatus,
                              icon: Icons.info_outline_rounded,
                              options: statuses,
                              selected: selectedStatus,
                              labelOf: (s) =>
                                  SearchFilterConstants.formatStatus(
                                s,
                                isManga: isManga,
                              ),
                              onSelect: (v) =>
                                  setState(() => selectedStatus = v),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (formats.isNotEmpty) ...[
                            _buildSingleSelectPills(
                              title: context.l10n.format,
                              icon: isManga
                                  ? Icons.menu_book_rounded
                                  : Icons.video_library_rounded,
                              options: formats,
                              selected: selectedFormat,
                              labelOf: (f) =>
                                  SearchFilterConstants.formatFormat(
                                f,
                                isManga: isManga,
                              ),
                              onSelect: (v) =>
                                  setState(() => selectedFormat = v),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsCountry && countries.isNotEmpty) ...[
                            _buildSingleSelectPills(
                              title: context.l10n.countryOfOrigin,
                              icon: Icons.flag_rounded,
                              options: countries,
                              selected: selectedCountry,
                              labelOf: (c) => _countryLabels[c] ?? c,
                              onSelect: (v) =>
                                  setState(() => selectedCountry = v),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsYear) ...[
                            _buildYearSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsGenres && genres.isNotEmpty) ...[
                            _buildGenresSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsSource && sources.isNotEmpty) ...[
                            _buildSourceSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsRanges) ...[
                            _buildRangesSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsTags && allTags.isNotEmpty) ...[
                            _buildTagsSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsStreaming &&
                              _flatServiceMap.isNotEmpty) ...[
                            _buildStreamingSection(),
                            const SizedBox(height: 10),
                          ],
                          if (cfg.supportsOnList) _buildOptionsSection(),
                        ],
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
        FilterFloatingActions(
          onApply: () => _applyFilters(),
          onReset: _resetFilters,
          activeCount: _getActiveFilterCount(),
          margin: widget.isInSheet
              ? EdgeInsets.zero
              : const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      ],
    );
  }

  Widget _buildSingleSelectPills({
    required String title,
    required IconData icon,
    required List<String> options,
    required String? selected,
    required String Function(String) labelOf,
    required ValueChanged<String?> onSelect,
  }) {
    return buildFilterSectionCard(
      context,
      title: title,
      icon: icon,
      child: AnymeXPills(
        style: PillStyle.expressive,
        wrap: true,
        items: options
            .map(
              (opt) => PillItem(
                label: labelOf(opt),
                isSelected: selected == opt,
                onTap: () => onSelect(selected == opt ? null : opt),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildSortSection() {
    return buildFilterSectionCard(
      context,
      title: 'Sort',
      icon: Icons.sort_rounded,
      trailing: selectedSortBy != null
          ? AnymeXPills(
              scrollable: false,
              scrollPadding: EdgeInsets.zero,
              gap: 3,
              outerRadius: 50,
              innerRadius: 6,
              items: [
                PillItem(
                  label: 'Desc',
                  icon: Icons.arrow_downward_rounded,
                  isSelected: selectedSortType == 'desc',
                  onTap: () => setState(() => selectedSortType = 'desc'),
                ),
                PillItem(
                  label: 'Asc',
                  icon: Icons.arrow_upward_rounded,
                  isSelected: selectedSortType == 'asc',
                  onTap: () => setState(() => selectedSortType = 'asc'),
                ),
              ],
            )
          : null,
      child: AnymeXPills(
        style: PillStyle.expressive,
        wrap: true,
        items: sortOptions.keys
            .map(
              (key) => PillItem(
                label: key,
                isSelected: selectedSortBy == key,
                onTap: () => setState(() {
                  if (selectedSortBy == key) {
                    selectedSortBy = null;
                    selectedSortType = null;
                  } else {
                    selectedSortBy = key;
                    selectedSortType ??= 'desc';
                  }
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildYearSection() {
    final maxYear = DateTime.now().year + 1;
    final years = List.generate(
      maxYear - _minYear + 1,
      (i) => maxYear - i,
    );

    return buildFilterSectionCard(
      context,
      title: context.l10n.year,
      icon: Icons.date_range_rounded,
      trailing: AnymeXPills(
        scrollable: false,
        scrollPadding: EdgeInsets.zero,
        gap: 3,
        outerRadius: 50,
        innerRadius: 6,
        items: [
          PillItem(
            label: 'Exact',
            isSelected: !useYearRange,
            onTap: () => setState(() => useYearRange = false),
          ),
          PillItem(
            label: 'Range',
            isSelected: useYearRange,
            onTap: () => setState(() {
              useYearRange = true;
              selectedYear = null;
            }),
          ),
        ],
      ),
      child: !useYearRange
          ? AnymeXPills(
              style: PillStyle.expressive,
              scrollable: true,
              scrollPadding: EdgeInsets.zero,
              items: years
                  .map(
                    (y) => PillItem(
                      label: '$y',
                      isSelected: selectedYear == y,
                      onTap: () => setState(
                        () => selectedYear = selectedYear == y ? null : y,
                      ),
                    ),
                  )
                  .toList(),
            )
          : _buildRangeSliderCard(
              label:
                  '${yearRange.start.toInt()} – ${yearRange.end.toInt() >= maxYear ? "$maxYear+" : yearRange.end.toInt()}',
              values: yearRange,
              min: _minYear.toDouble(),
              max: maxYear.toDouble(),
              divisions: maxYear - _minYear,
              onChanged: (v) => setState(() => yearRange = v),
            ),
    );
  }

  Widget _buildGenresSection() {
    return buildFilterSectionCard(
      context,
      title: 'Genres',
      icon: Icons.category_rounded,
      trailing: selectedGenres.isNotEmpty
          ? AnymeXText.semiBold(
              '${selectedGenres.length} selected',
              size: 11.5,
              color: Theme.of(context).colorScheme.primary,
            )
          : null,
      child: AnymeXPills(
        style: PillStyle.expressive,
        wrap: true,
        items: genres
            .map(
              (genre) => PillItem(
                label: genre,
                isSelected: selectedGenres.contains(genre),
                onTap: () => setState(() {
                  if (!selectedGenres.remove(genre)) {
                    selectedGenres.add(genre);
                  }
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildSourceSection() {
    return AnymeXExpansionTile(
      title: context.l10n.source,
      icon: Icons.source_rounded,
      initialExpanded: selectedSource != null,
      subtitle: selectedSource != null
          ? (_sourceLabels[selectedSource] ?? selectedSource)
          : null,
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: AnymeXPills(
          style: PillStyle.expressive,
          wrap: true,
          items: sources
              .map(
                (src) => PillItem(
                  label: _sourceLabels[src] ?? src,
                  isSelected: selectedSource == src,
                  onTap: () => setState(
                    () => selectedSource = selectedSource == src ? null : src,
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildRangesSection() {
    final hasActive = isManga
        ? (useChaptersRange || useVolumesRange)
        : (useEpisodeRange || useDurationRange);

    return AnymeXExpansionTile(
      title: isManga ? 'Chapters & Volumes' : 'Episodes & Duration',
      icon:
          isManga ? Icons.menu_book_rounded : Icons.play_circle_outline_rounded,
      initialExpanded: hasActive,
      content: Column(
        children: isManga
            ? [
                _buildRangeToggle(
                  label: context.l10n.filterByChapterCount,
                  enabled: useChaptersRange,
                  onToggle: (v) => setState(() => useChaptersRange = v),
                  rangeLabel: context.l10n.rangeChapters(
                    chaptersRange.start.toInt().toString(),
                    chaptersRange.end.toInt() >= _maxChapters.toInt()
                        ? '${_maxChapters.toInt()}+'
                        : '${chaptersRange.end.toInt()}',
                  ),
                  values: chaptersRange,
                  max: _maxChapters,
                  onChanged: (v) => setState(() => chaptersRange = v),
                ),
                const SizedBox(height: 8),
                _buildRangeToggle(
                  label: context.l10n.filterByVolumeCount,
                  enabled: useVolumesRange,
                  onToggle: (v) => setState(() => useVolumesRange = v),
                  rangeLabel: context.l10n.rangeVolumes(
                    volumesRange.start.toInt().toString(),
                    volumesRange.end.toInt() >= _maxVolumes.toInt()
                        ? '${_maxVolumes.toInt()}+'
                        : '${volumesRange.end.toInt()}',
                  ),
                  values: volumesRange,
                  max: _maxVolumes,
                  onChanged: (v) => setState(() => volumesRange = v),
                ),
              ]
            : [
                _buildRangeToggle(
                  label: context.l10n.filterByEpisodeCount,
                  enabled: useEpisodeRange,
                  onToggle: (v) => setState(() => useEpisodeRange = v),
                  rangeLabel: context.l10n.rangeEps(
                    episodeRange.start.toInt().toString(),
                    episodeRange.end.toInt() >= _maxEpisodes.toInt()
                        ? '${_maxEpisodes.toInt()}+'
                        : '${episodeRange.end.toInt()}',
                  ),
                  values: episodeRange,
                  max: _maxEpisodes,
                  onChanged: (v) => setState(() => episodeRange = v),
                ),
                const SizedBox(height: 8),
                _buildRangeToggle(
                  label: context.l10n.filterByDurationMin,
                  enabled: useDurationRange,
                  onToggle: (v) => setState(() => useDurationRange = v),
                  rangeLabel: context.l10n.rangeMin(
                    durationRange.start.toInt().toString(),
                    durationRange.end.toInt() >= _maxDuration.toInt()
                        ? '${_maxDuration.toInt()}+'
                        : '${durationRange.end.toInt()}',
                  ),
                  values: durationRange,
                  max: _maxDuration,
                  onChanged: (v) => setState(() => durationRange = v),
                ),
              ],
      ),
    );
  }

  Widget _buildRangeToggle({
    required String label,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required String rangeLabel,
    required RangeValues values,
    required double max,
    required ValueChanged<RangeValues> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: AnymeXText(label, size: 13)),
            Switch(
              value: enabled,
              activeColor: colors.primary,
              onChanged: onToggle,
            ),
          ],
        ),
        if (enabled)
          _buildRangeSliderCard(
            label: rangeLabel,
            values: values,
            min: 0,
            max: max,
            divisions: max.clamp(1, 200).toInt(),
            onChanged: onChanged,
          ),
      ],
    );
  }

  Widget _buildRangeSliderCard({
    required String label,
    required RangeValues values,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<RangeValues> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.opaque(0.28, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          AnymeXText.semiBold(label, size: 12.5, color: colors.primary),
          RangeSlider(
            values: values,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection() {
    final query = _tagQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? [
            ...selectedTags,
            ...allTags.where((t) => !selectedTags.contains(t)).take(35),
          ]
        : allTags
            .where((t) => t.toLowerCase().contains(query))
            .take(50)
            .toList();

    return AnymeXExpansionTile(
      title: 'Tags',
      icon: Icons.label_rounded,
      initialExpanded: selectedTags.isNotEmpty,
      subtitle:
          selectedTags.isNotEmpty ? '${selectedTags.length} selected' : null,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          TextField(
            controller: _tagSearchController,
            onChanged: (v) => setState(() => _tagQuery = v),
            decoration: InputDecoration(
              hintText: context.l10n.searchTags,
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .opaque(0.35, iReallyMeanIt: true),
            ),
          ),
          const SizedBox(height: 10),
          AnymeXPills(
            style: PillStyle.expressive,
            wrap: true,
            items: filtered
                .map(
                  (tag) => PillItem(
                    label: tag,
                    isSelected: selectedTags.contains(tag),
                    onTap: () => setState(() {
                      if (!selectedTags.remove(tag)) {
                        selectedTags.add(tag);
                      }
                    }),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStreamingSection() {
    final entries = _flatServiceMap.entries.toList();
    return AnymeXExpansionTile(
      title: isManga ? 'Readable On' : 'Streaming On',
      icon: Icons.live_tv_rounded,
      initialExpanded: selectedStreamingOn.isNotEmpty,
      subtitle: selectedStreamingOn.isNotEmpty
          ? '${selectedStreamingOn.length} selected'
          : null,
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: AnymeXPills(
          style: PillStyle.expressive,
          wrap: true,
          items: entries.map((e) {
            final ids = e.value is List
                ? (e.value as List).cast<int>()
                : [e.value as int];
            final isSelected = ids.any(selectedStreamingOn.contains);
            return PillItem(
              label: e.key,
              isSelected: isSelected,
              onTap: () => setState(() {
                if (isSelected) {
                  selectedStreamingOn.removeWhere(ids.contains);
                } else {
                  for (final id in ids) {
                    if (!selectedStreamingOn.contains(id)) {
                      selectedStreamingOn.add(id);
                    }
                  }
                }
              }),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildOptionsSection() {
    return buildFilterSectionCard(
      context,
      title: 'Options',
      icon: Icons.toggle_on_rounded,
      child: AnymeXPills(
        style: PillStyle.expressive,
        wrap: true,
        items: [
          PillItem(
            label: isManga
                ? context.l10n.myMangaOnlyEmoji
                : context.l10n.myAnimeOnlyEmoji,
            isSelected: onlyShowMine,
            onTap: () => setState(() {
              onlyShowMine = !onlyShowMine;
              if (onlyShowMine) hideMine = false;
            }),
          ),
          PillItem(
            label: isManga
                ? context.l10n.hideMyMangaEmoji
                : context.l10n.hideMyAnimeEmoji,
            isSelected: hideMine,
            onTap: () => setState(() {
              hideMine = !hideMine;
              if (hideMine) onlyShowMine = false;
            }),
          ),
        ],
      ),
    );
  }
}
