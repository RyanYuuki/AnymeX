import 'dart:convert';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/controllers/service_handler/params.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/screens/extensions/ExtensionSettings/ExtensionSettings.dart';
import 'package:anymex/screens/search/widgets/extension_filter_sheet.dart';
import 'package:anymex/screens/search/widgets/inline_search_history.dart';
import 'package:anymex/screens/search/widgets/search_filter_kit.dart';
import 'package:anymex/screens/search/widgets/search_view_kit.dart';
import 'package:anymex/screens/search/widgets/search_widgets.dart';
import 'package:anymex/services/shortcuts/shortcut_action.dart';
import 'package:anymex/services/shortcuts/shortcut_service.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/screens/settings/misc/sauce_finder_view.dart';
import 'package:anymex/utils/extension_utils.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/cloudflare_webview.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:anymex/widgets/media_items/media_item.dart';
import 'package:anymex/widgets/media_items/media_peek_popup.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

enum ViewMode { grid, list }

enum SearchState { initial, loading, success, error, empty }

enum _ExtensionBrowseMode { search, popular, latest }

class ExtensionSearchItem {
  final Source source;
  final Future<List<dynamic>> future;
  int status;
  String errorMessage;
  bool isResolved;
  List<dynamic>? cachedData;
  Object? cachedError;

  ExtensionSearchItem({
    required this.source,
    required this.future,
    this.status = 1,
    this.errorMessage = '',
    this.isResolved = false,
    this.cachedData,
    this.cachedError,
  });
}

class SearchPage extends StatefulWidget {
  final String searchTerm;
  final dynamic source;
  final bool isManga;
  final ItemType? type;
  final Map<String, dynamic>? initialFilters;
  final bool autoFocus;

  const SearchPage({
    super.key,
    required this.searchTerm,
    this.isManga = false,
    this.type,
    this.source,
    this.initialFilters,
    this.autoFocus = false,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with TickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final ServiceHandler _serviceHandler = Get.find<ServiceHandler>();
  final SourceController _sourceController = Get.find<SourceController>();
  final RxList<String> _searchedTerms = <String>[].obs;
  final ScrollController _resultsScrollController = ScrollController();

  Source? _selectedSource;
  List<ExtensionSearchItem> _extensionSearchItems = [];

  List<Media>? _searchResults;
  ViewMode _currentViewMode = ViewMode.grid;
  SearchState _searchState = SearchState.initial;
  String? _errorMessage;
  Map<String, dynamic> _activeFilters = {};
  bool isAdult = false;
  bool _isFilterPaneOpen = false;
  bool _isExtensionFilterPane = false;
  bool _isBestMatch = false;
  final ValueNotifier<bool> _showScrollToTop = ValueNotifier<bool>(false);
  ItemType? _selectedTypeOverride;
  late ServicesType _searchServiceType;
  ServicesType? _previousNonNovelService;
  int _currentPage = 1;
  bool _isLoadingMore = false;
  bool _hasMoreResults = false;
  String _lastSearchQuery = '';
  Map<String, dynamic> _lastApiFilters = {};

  _ExtensionBrowseMode _extensionBrowseMode = _ExtensionBrowseMode.search;
  List<dynamic> _extensionFilterList = [];
  List<dynamic> _extensionActiveFilters = [];
  bool _extensionFiltersLoaded = false;

  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _shortcutFocusNode = FocusNode(debugLabel: 'SearchShortcuts');
  VoidCallback? _unregisterShortcuts;

  final Map<String, List<ExtensionSearchItem>> _allSourcesCache = {};
  final Map<String, List<Media>> _singleSourceCache = {};
  final Map<String, ({List<Media> results, bool hasMore, int page})>
      _serviceSearchCache = {};

  ItemType get effectiveType {
    if (_searchServiceType == ServicesType.simkl ||
        _searchServiceType == ServicesType.trakt) {
      return ItemType.anime;
    }
    final resolved = _selectedTypeOverride ??
        widget.type ??
        (widget.isManga ? ItemType.manga : ItemType.anime);
    if (!_searchServiceType.supportsAnime && resolved == ItemType.anime) {
      return ItemType.manga;
    }
    return resolved;
  }

  bool get isManga => _searchServiceType == ServicesType.simkl
      ? false
      : (effectiveType == ItemType.manga ||
          (effectiveType == ItemType.novel && !isExtensionMode));

  bool get isExtensionMode =>
      _searchServiceType == ServicesType.extensions ||
      _selectedSource != null ||
      (effectiveType == ItemType.novel &&
          _searchServiceType != ServicesType.mangabaka &&
          _searchServiceType != ServicesType.mangaupdates &&
          _searchServiceType != ServicesType.anilist &&
          _searchServiceType != ServicesType.kitsu);

  bool get _canOpenServiceFilters =>
      !isExtensionMode &&
      (_searchServiceType == ServicesType.anilist ||
          _searchServiceType == ServicesType.mal);

  @override
  void initState() {
    super.initState();
    _unregisterShortcuts = ShortcutService.maybe?.registerHandlers({
      'search.cycleMediaType': _cycleSearchMediaType,
      'search.cycleService': _cycleSearchService,
      'search.openFilters': _openSearchFilters,
    });
    isAdult = General.hideAdultContent.get(true)
        ? false
        : General.searchIsAdult.get(false);
    _selectedSource = widget.source is Source ? widget.source as Source : null;
    final initialType =
        widget.type ?? (widget.isManga ? ItemType.manga : ItemType.anime);
    if (_selectedSource != null || initialType == ItemType.novel) {
      final activeService = _serviceHandler.serviceType.value;
      if (_selectedSource == null &&
          (activeService == ServicesType.mangabaka ||
              activeService == ServicesType.mangaupdates ||
              activeService == ServicesType.anilist ||
              activeService == ServicesType.kitsu)) {
        _searchServiceType = activeService;
      } else {
        if (activeService != ServicesType.extensions) {
          _previousNonNovelService = activeService;
        }
        _searchServiceType = ServicesType.extensions;
      }
    } else {
      _searchServiceType = _serviceHandler.serviceType.value;
      if (!_searchServiceType.supportsAnime &&
          initialType == ItemType.anime) {
        _selectedTypeOverride = ItemType.manga;
      }
    }
    _initializeAnimations();
    _initializeData();

    if (_selectedSource != null) {
      _loadExtensionFilters(_selectedSource!);
    }
  }

  void _initializeAnimations() {
    _resultsScrollController.addListener(_onResultsScroll);
  }

  void _initializeData() {
    _searchController.text = widget.searchTerm;
    _searchedTerms.value = DynamicKeys.searchHistory.get<List<String>>(
      '${effectiveType.name}_${_searchServiceType.name}',
      <String>[],
    );

    if (widget.initialFilters != null) {
      _activeFilters = Map<String, dynamic>.from(widget.initialFilters!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performSearch(filters: _activeFilters);
      });
    } else if (widget.searchTerm.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performSearch();
      });
    } else if (_selectedSource != null) {
      if (_selectedSource!.supportsPopular == true) {
        _extensionBrowseMode = _ExtensionBrowseMode.popular;
      } else if (_selectedSource!.supportsLatest == true) {
        _extensionBrowseMode = _ExtensionBrowseMode.latest;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performSearch();
      });
    } else if (widget.autoFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    }
  }

  FilterConfig _resolvedFilterConfig() {
    if (_searchServiceType == ServicesType.mal) {
      return isManga ? FilterConfig.malManga : FilterConfig.malAnime;
    }
    return isManga ? FilterConfig.anilistManga : FilterConfig.anilistAnime;
  }

  void _saveHistory() {
    if (Get.isRegistered<Settings>() &&
        Get.find<Settings>().isIncognito.value) {
      return;
    }
    DynamicKeys.searchHistory.set(
      '${effectiveType.name}_${_searchServiceType.name}',
      _searchedTerms.toList(),
    );
  }

  void _onResultsScroll() {
    if (!_resultsScrollController.hasClients) return;

    final shouldShowTop = _resultsScrollController.offset > 220;
    if (shouldShowTop != _showScrollToTop.value) {
      _showScrollToTop.value = shouldShowTop;
    }

    if (_searchState != SearchState.success ||
        _searchResults == null ||
        _searchResults!.isEmpty ||
        _isLoadingMore ||
        !_hasMoreResults) {
      return;
    }

    final position = _resultsScrollController.position;
    if (position.pixels >= position.maxScrollExtent - 250) {
      _loadMoreResults();
    }
  }

  List<Media> get _displayedSearchResults {
    final results = _searchResults;
    if (results == null || results.isEmpty) return const [];
    final query = (_lastSearchQuery.isNotEmpty
            ? _lastSearchQuery
            : _searchController.text)
        .trim()
        .toLowerCase();
    if (!_isBestMatch || query.isEmpty) return results;

    final indexed = results.asMap().entries.toList();
    indexed.sort((a, b) {
      final scoreCmp = _bestMatchScore(b.value, query)
          .compareTo(_bestMatchScore(a.value, query));
      return scoreCmp != 0 ? scoreCmp : a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  int _bestMatchScore(Media media, String query) {
    final candidates = [
      media.title,
      media.romajiTitle,
      media.englishTitle ?? '',
      media.nativeTitle ?? '',
    ].map((t) => t.trim().toLowerCase()).where((t) => t.isNotEmpty && t != '?');

    final tokens =
        query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    int best = 0;

    for (final title in candidates) {
      int score = 0;
      if (title == query) {
        score = 10000;
      } else if (title.startsWith(query)) {
        score = 7500 - (title.length - query.length).clamp(0, 500);
      } else if (title.contains(query)) {
        final idx = title.indexOf(query);
        score = 5000 - idx * 10 - (title.length - query.length).clamp(0, 300);
      } else if (tokens.isNotEmpty) {
        int matched = 0;
        for (final token in tokens) {
          if (title.contains(token)) matched++;
        }
        if (matched > 0) {
          score = (matched * 1000 ~/ tokens.length) -
              (title.length - query.length).abs().clamp(0, 200);
        }
      }
      if (score > best) best = score;
    }
    return best;
  }

  String _mediaKey(Media media) {
    final rawId = media.id.toString();
    return '${media.serviceType.name}|$rawId';
  }

  String _buildSearchCacheKey(
    String query,
    Map<String, dynamic> apiFilters,
  ) {
    final sortedFilters = Map.fromEntries(
      apiFilters.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    return '${_searchServiceType.name}|${effectiveType.name}|${query.trim().toLowerCase()}|$isAdult|${jsonEncode(sortedFilters)}';
  }

  Map<String, dynamic> _buildApiFilters(String searchQuery) {
    final apiFilters = Map<String, dynamic>.from(_activeFilters);
    if (apiFilters['sort'] == null && searchQuery.isEmpty) {
      apiFilters['sort'] = ['POPULARITY_DESC'];
    }
    return apiFilters;
  }

  Future<void> _performSearch({
    String? query,
    Map<String, dynamic>? filters,
  }) async {
    if (filters != null) {
      filters = Map<String, dynamic>.from(filters)
        ..removeWhere((key, value) => value == null);
    }

    final searchQuery = query ?? _searchController.text.trim();

    Map<String, dynamic> currentFilters = filters ?? _activeFilters;
    bool hasActiveContent = currentFilters.isNotEmpty;
    bool hasActiveExtFilters =
        isExtensionMode && _extensionActiveFilters.isNotEmpty;

    if ((searchQuery.isNotEmpty || hasActiveExtFilters) &&
        isExtensionMode &&
        _selectedSource != null) {
      _extensionBrowseMode = _ExtensionBrowseMode.search;
    }

    final isExtBrowse = isExtensionMode &&
        _selectedSource != null &&
        _extensionBrowseMode != _ExtensionBrowseMode.search;

    if (searchQuery.isEmpty &&
        !isAdult &&
        !hasActiveContent &&
        !isExtBrowse &&
        !hasActiveExtFilters) {
      setState(() {
        _searchState = SearchState.initial;
        _searchResults = null;
        _activeFilters = {};
        _errorMessage = null;
        _currentPage = 1;
        _isLoadingMore = false;
        _hasMoreResults = false;
        _lastSearchQuery = '';
        _lastApiFilters = {};
        _extensionSearchItems.clear();
        _allSourcesCache.clear();
        _singleSourceCache.clear();
      });
      return;
    }

    setState(() {
      _searchState = SearchState.loading;
      _errorMessage = null;
      _currentPage = 1;
      _isLoadingMore = false;
      _hasMoreResults = true;
      if (filters != null) {
        _activeFilters = Map<String, dynamic>.from(filters);
      }
    });

    if (searchQuery.isNotEmpty && !_searchedTerms.contains(searchQuery)) {
      _searchedTerms.add(searchQuery);
      _saveHistory();
    }

    if (isExtensionMode) {
      if (_selectedSource != null) {
        if (_extensionBrowseMode == _ExtensionBrowseMode.popular) {
          await _performPopularBrowse();
        } else if (_extensionBrowseMode == _ExtensionBrowseMode.latest) {
          await _performLatestBrowse();
        } else {
          await _performSingleSourceSearch(searchQuery);
        }
      } else {
        _performAllSourcesSearch(searchQuery);
      }
      return;
    }

    final apiFilters = _buildApiFilters(searchQuery);
    final cacheKey = _buildSearchCacheKey(searchQuery, apiFilters);
    final cached = _serviceSearchCache[cacheKey];
    if (cached != null) {
      setState(() {
        _searchResults = List<Media>.from(cached.results);
        _currentPage = cached.page;
        _hasMoreResults = cached.hasMore;
        _isLoadingMore = false;
        _lastSearchQuery = searchQuery;
        _lastApiFilters = Map<String, dynamic>.from(apiFilters);
        _searchState =
            cached.results.isEmpty ? SearchState.empty : SearchState.success;
      });
      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
      return;
    }

    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      final effectiveFilters = Map<String, dynamic>.from(apiFilters);
      if (effectiveType == ItemType.novel) {
        if (_searchServiceType == ServicesType.mangabaka) {
          effectiveFilters['type'] = const ['novel'];
        } else if (_searchServiceType == ServicesType.mangaupdates) {
          effectiveFilters['type'] = const ['Novel'];
        } else if (_searchServiceType == ServicesType.anilist) {
          effectiveFilters['format_in'] = const ['NOVEL'];
        } else if (_searchServiceType == ServicesType.kitsu) {
          effectiveFilters['subtype'] = 'novel';
        }
      }
      final results = (await _searchServiceType.service.search(SearchParams(
            query: searchQuery,
            isManga: isManga,
            filters: effectiveFilters.isNotEmpty ? effectiveFilters : null,
            args: isAdult,
            page: 1,
          ))) ??
          [];
      if (!mounted) return;

      final uniqueResults = <Media>[];
      final seen = <String>{};
      for (final item in results) {
        final key = _mediaKey(item);
        if (seen.add(key)) {
          uniqueResults.add(item);
        }
      }

      _serviceSearchCache[cacheKey] = (
        results: List<Media>.from(uniqueResults),
        hasMore: uniqueResults.isNotEmpty,
        page: 1,
      );

      setState(() {
        _searchResults = uniqueResults;
        _currentPage = 1;
        _hasMoreResults = uniqueResults.isNotEmpty;
        _lastSearchQuery = searchQuery;
        _lastApiFilters = Map<String, dynamic>.from(apiFilters);
        _searchState =
            uniqueResults.isEmpty ? SearchState.empty : SearchState.success;
      });

      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchState = SearchState.error;
        _errorMessage = _getErrorMessage(e);
        _isLoadingMore = false;
        _hasMoreResults = false;
      });
      Logger.i('Search failed: $e');
    }
  }

  Future<void> _performSingleSourceSearch(String searchQuery) async {
    final queryKey = searchQuery.toLowerCase().trim();
    final filterKey = _extensionActiveFilters.hashCode.toString();
    final cacheKey = '${_selectedSource!.id}|$queryKey|$filterKey';

    if (_singleSourceCache.containsKey(cacheKey)) {
      final cachedList = _singleSourceCache[cacheKey]!;
      setState(() {
        _searchResults = List<Media>.from(cachedList);
        _currentPage = 1;
        _hasMoreResults = cachedList.isNotEmpty;
        _lastSearchQuery = searchQuery;
        _searchState =
            cachedList.isEmpty ? SearchState.empty : SearchState.success;
      });
      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
      return;
    }

    if (_extensionActiveFilters.isEmpty &&
        _allSourcesCache.containsKey(queryKey)) {
      final allItems = _allSourcesCache[queryKey]!;
      final match =
          allItems.firstWhereOrNull((e) => e.source.id == _selectedSource!.id);
      if (match != null) {
        try {
          final rawList = await match.future;
          final mediaList = rawList
              .map((e) => Media.froXMedia(e, effectiveType)
                ..sourceId = _selectedSource!.id
                ..sourceName = _selectedSource!.name)
              .toList();
          _singleSourceCache[cacheKey] = mediaList;
          setState(() {
            _searchResults = List<Media>.from(mediaList);
            _currentPage = 1;
            _hasMoreResults = mediaList.isNotEmpty;
            _lastSearchQuery = searchQuery;
            _searchState =
                mediaList.isEmpty ? SearchState.empty : SearchState.success;
          });
          if (_resultsScrollController.hasClients) {
            _resultsScrollController.jumpTo(0);
          }
          return;
        } catch (_) {}
      }
    }

    try {
      final res = await _selectedSource!.methods
          .search(searchQuery, 1, _extensionActiveFilters);
      final rawList = res.list;
      if (!mounted) return;

      final mediaList = rawList
          .map((e) => Media.froXMedia(e, effectiveType)
            ..sourceId = _selectedSource!.id
            ..sourceName = _selectedSource!.name)
          .toList();
      _singleSourceCache[cacheKey] = mediaList;

      setState(() {
        _searchResults = mediaList;
        _currentPage = 1;
        _hasMoreResults = mediaList.isNotEmpty;
        _lastSearchQuery = searchQuery;
        _searchState =
            mediaList.isEmpty ? SearchState.empty : SearchState.success;
      });

      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchState = SearchState.error;
        _errorMessage = e.toString();
        _hasMoreResults = false;
      });
    }
  }

  Future<void> _performPopularBrowse() async {
    try {
      final pages = await _selectedSource!.methods.getPopular(1);
      if (!mounted) return;
      final mediaList = pages.list
          .map((e) => Media.froXMedia(e, effectiveType)
            ..sourceId = _selectedSource!.id
            ..sourceName = _selectedSource!.name)
          .toList();
      setState(() {
        _searchResults = mediaList;
        _currentPage = 1;
        _hasMoreResults = mediaList.isNotEmpty;
        _lastSearchQuery = '';
        _searchState =
            mediaList.isEmpty ? SearchState.empty : SearchState.success;
      });
      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchState = SearchState.error;
        _errorMessage = e.toString();
        _hasMoreResults = false;
      });
    }
  }

  Future<void> _performLatestBrowse() async {
    try {
      final pages = await _selectedSource!.methods.getLatestUpdates(1);
      if (!mounted) return;
      final mediaList = pages.list
          .map((e) => Media.froXMedia(e, effectiveType)
            ..sourceId = _selectedSource!.id
            ..sourceName = _selectedSource!.name)
          .toList();
      setState(() {
        _searchResults = mediaList;
        _currentPage = 1;
        _hasMoreResults = mediaList.isNotEmpty;
        _lastSearchQuery = '';
        _searchState =
            mediaList.isEmpty ? SearchState.empty : SearchState.success;
      });
      if (_resultsScrollController.hasClients) {
        _resultsScrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchState = SearchState.error;
        _errorMessage = e.toString();
        _hasMoreResults = false;
      });
    }
  }

  Future<void> _loadExtensionFilters(Source source) async {
    if (_extensionFiltersLoaded) return;
    try {
      final filters = await source.methods.getFilterList();
      if (!mounted) return;
      setState(() {
        _extensionFilterList = filters;
        _extensionFiltersLoaded = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _extensionFiltersLoaded = true);
      }
    }
  }

  void _showExtensionFilterSheet() {
    if (_extensionFilterList.isEmpty) return;
    if (isFilterDesktop(context)) {
      setState(() {
        _isExtensionFilterPane = true;
        _isFilterPaneOpen = true;
      });
      return;
    }
    AnymeXSheet(
      showDragHandle: true,
      headerIcon: buildFilterHeroIcon(context),
      heroTitle: 'Filters',
      heroSubtitle: 'Refine your search results',
      customWidget: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.56,
        child: ExtensionFilterSheet(
          filterList: _extensionFilterList,
          activeFilters: List.from(_extensionActiveFilters),
          onReset: _resetExtensionFilters,
          onApply: _applyExtensionFilters,
          isInSheet: true,
          onClose: () => Navigator.pop(context),
        ),
      ),
    ).show(context);
  }

  Future<List<dynamic>> _resetExtensionFilters() async {
    final fresh = await _selectedSource!.methods.getFilterList();
    if (mounted) {
      setState(() {
        _extensionFilterList = fresh;
      });
    }
    return fresh;
  }

  void _applyExtensionFilters(List<dynamic> applied) {
    setState(() {
      _extensionActiveFilters = applied;
      _singleSourceCache.clear();
      if (applied.isNotEmpty) {
        _extensionBrowseMode = _ExtensionBrowseMode.search;
      } else if (_searchController.text.trim().isEmpty &&
          _selectedSource != null) {
        if (_selectedSource!.supportsPopular == true) {
          _extensionBrowseMode = _ExtensionBrowseMode.popular;
        } else if (_selectedSource!.supportsLatest == true) {
          _extensionBrowseMode = _ExtensionBrowseMode.latest;
        }
      }
    });
    _performSearch();
  }

  void _performAllSourcesSearch(String searchQuery) {
    final key = '${effectiveType.name}|${searchQuery.toLowerCase().trim()}';

    if (_allSourcesCache.containsKey(key)) {
      setState(() {
        _extensionSearchItems =
            List<ExtensionSearchItem>.from(_allSourcesCache[key]!);
        _lastSearchQuery = searchQuery;
        _searchState = _allSourcesCache[key]!.isEmpty
            ? SearchState.empty
            : SearchState.success;
      });
      return;
    }

    final installed = effectiveType.extensions;
    final items = installed.map((s) {
      final Future<List<dynamic>> future =
          s.methods.search(searchQuery, 1, []).then<List<dynamic>>((res) {
        return res.list;
      });

      return ExtensionSearchItem(source: s, future: future);
    }).toList();

    _allSourcesCache[key] = items;
    setState(() {
      _extensionSearchItems = items;
      _lastSearchQuery = searchQuery;
      _searchState = items.isEmpty ? SearchState.empty : SearchState.success;
    });
  }

  Future<void> _loadMoreResults() async {
    if (_isLoadingMore ||
        !_hasMoreResults ||
        _searchResults == null ||
        _searchResults!.isEmpty) {
      return;
    }

    setState(() {
      _isLoadingMore = true;
    });

    final nextPage = _currentPage + 1;

    try {
      List<Media> results = [];
      if (_selectedSource != null) {
        if (_extensionBrowseMode == _ExtensionBrowseMode.popular) {
          final pages = await _selectedSource!.methods.getPopular(nextPage);
          results = pages.list
              .map((e) => Media.froXMedia(e, effectiveType)
                ..sourceId = _selectedSource!.id
                ..sourceName = _selectedSource!.name)
              .toList();
        } else if (_extensionBrowseMode == _ExtensionBrowseMode.latest) {
          final pages =
              await _selectedSource!.methods.getLatestUpdates(nextPage);
          results = pages.list
              .map((e) => Media.froXMedia(e, effectiveType)
                ..sourceId = _selectedSource!.id
                ..sourceName = _selectedSource!.name)
              .toList();
        } else {
          final res = await _selectedSource!.methods
              .search(_lastSearchQuery, nextPage, _extensionActiveFilters);
          results = res.list
              .map((e) => Media.froXMedia(e, effectiveType)
                ..sourceId = _selectedSource!.id
                ..sourceName = _selectedSource!.name)
              .toList();
        }
      } else {
        final effectiveFilters = Map<String, dynamic>.from(_lastApiFilters);
        if (effectiveType == ItemType.novel) {
          if (_searchServiceType == ServicesType.mangabaka) {
            effectiveFilters['type'] = const ['novel'];
          } else if (_searchServiceType == ServicesType.mangaupdates) {
            effectiveFilters['type'] = const ['Novel'];
          } else if (_searchServiceType == ServicesType.anilist) {
            effectiveFilters['format_in'] = const ['NOVEL'];
          } else if (_searchServiceType == ServicesType.kitsu) {
            effectiveFilters['subtype'] = 'novel';
          }
        }
        results = (await _searchServiceType.service.search(SearchParams(
              query: _lastSearchQuery,
              isManga: isManga,
              filters: effectiveFilters.isNotEmpty ? effectiveFilters : null,
              args: isAdult,
              page: nextPage,
            ))) ??
            [];
      }

      if (!mounted) return;

      if (results.isEmpty) {
        setState(() {
          _hasMoreResults = false;
        });
        return;
      }

      final existingKeys = _searchResults!.map(_mediaKey).toSet();
      final newItems = <Media>[];

      for (final item in results) {
        final key = _mediaKey(item);
        if (existingKeys.add(key)) {
          newItems.add(item);
        }
      }

      setState(() {
        if (newItems.isEmpty) {
          _hasMoreResults = false;
        } else {
          _searchResults!.addAll(newItems);
          _currentPage = nextPage;
        }
      });
      if (!isExtensionMode) {
        final cacheKey =
            _buildSearchCacheKey(_lastSearchQuery, _lastApiFilters);
        _serviceSearchCache[cacheKey] = (
          results: List<Media>.from(_searchResults!),
          hasMore: _hasMoreResults,
          page: _currentPage,
        );
      }
    } catch (e) {
      Logger.i('Failed to load more search results: $e');
      if (!mounted) return;
      setState(() {
        _hasMoreResults = false;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
        });
      }
    }
  }

  String _getErrorMessage(dynamic error) {
    if (error.toString().contains('network') ||
        error.toString().contains('connection')) {
      return 'Network error. Please check your connection.';
    } else if (error.toString().contains('timeout')) {
      return context.l10n.searchTimedOut;
    } else if (error.toString().contains('404')) {
      return context.l10n.serviceNotAvailable;
    } else {
      return context.l10n.somethingWentWrongTryAgain;
    }
  }

  @override
  void dispose() {
    _unregisterShortcuts?.call();
    _resultsScrollController
      ..removeListener(_onResultsScroll)
      ..dispose();
    _showScrollToTop.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _shortcutFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _shortcutFocusNode,
      autofocus: !widget.autoFocus,
      onKeyEvent: (_, event) =>
          ShortcutService.maybe?.handle(event, ShortcutScope.mediaSearch) ??
          KeyEventResult.ignored,
      child: AnymeXScaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Row(
                      children: [
                        Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(50),
                          child: InkWell(
                            onTap: () => Get.back(),
                            borderRadius: BorderRadius.circular(50),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: context.colors.surfaceContainerHighest
                                    .opaque(0.35, iReallyMeanIt: true),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: context.colors.onSurface
                                      .opaque(0.08, iReallyMeanIt: true),
                                  width: 0.5,
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 18,
                                color: context.colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: _buildModernSearchBar()),
                      ],
                    ),
                  ),
                  _buildControlsSection(),
                  const SizedBox(height: 6),
                  Expanded(child: _buildMainContent()),
                ],
              ),
            ),
            if (!_isFilterPaneOpen)
              ValueListenableBuilder<bool>(
                valueListenable: _showScrollToTop,
                builder: (context, showTop, _) => SearchFloatingBar(
                  itemType: effectiveType,
                  serviceType: _searchServiceType,
                  onServiceChanged: _switchSearchService,
                  viewMode: _currentViewMode,
                  onViewModeChanged: (mode) =>
                      setState(() => _currentViewMode = mode),
                  showScrollToTop: showTop,
                  onScrollToTop: () {
                    if (_resultsScrollController.hasClients) {
                      _resultsScrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                ),
              ),
            FilterSidePane(
              isOpen: _isFilterPaneOpen,
              onClose: () => setState(() => _isFilterPaneOpen = false),
              child: _buildFilterPaneContent(),
            ),
          ],
        )));
  }

  Widget _buildFilterPaneContent() {
    if (!_isFilterPaneOpen) return const SizedBox.shrink();
    if (_isExtensionFilterPane && _extensionFilterList.isNotEmpty) {
      return ExtensionFilterSheet(
        filterList: _extensionFilterList,
        activeFilters: List.from(_extensionActiveFilters),
        onReset: _resetExtensionFilters,
        onApply: _applyExtensionFilters,
        onClose: () => setState(() => _isFilterPaneOpen = false),
      );
    }
    return SearchFilterSheet(
      onApplyFilter: (filters) => _performSearch(filters: filters),
      currentFilters: _activeFilters,
      mediaType: isManga ? 'manga' : 'anime',
      config: _resolvedFilterConfig(),
      onClose: () => setState(() => _isFilterPaneOpen = false),
    );
  }

  int _countActiveFilters() {
    int count = 0;
    _activeFilters.forEach((key, value) {
      if (key == 'isLicensed' || value == null) return;
      if (value is List) {
        if (value.isNotEmpty) count += value.length;
      } else {
        count++;
      }
    });
    return count;
  }

  void _switchMediaType(ItemType nextType) {
    if (effectiveType == nextType) return;
    setState(() {
      _selectedTypeOverride = nextType;
      if (nextType == ItemType.novel) {
        if (_searchServiceType != ServicesType.mangabaka &&
            _searchServiceType != ServicesType.mangaupdates &&
            _searchServiceType != ServicesType.anilist &&
            _searchServiceType != ServicesType.kitsu) {
          if (_searchServiceType != ServicesType.extensions) {
            _previousNonNovelService = _searchServiceType;
          }
          _searchServiceType = ServicesType.extensions;
        }
      } else if (_previousNonNovelService != null) {
        _searchServiceType = _previousNonNovelService!;
        _previousNonNovelService = null;
      }
      if (nextType == ItemType.manga &&
          _searchServiceType == ServicesType.simkl) {
        _searchServiceType = ServicesType.anilist;
      }
      _selectedSource = null;
      _searchResults = null;
      _extensionSearchItems.clear();
      _searchState = SearchState.initial;
      _currentPage = 1;
      _hasMoreResults = false;
      _isLoadingMore = false;
      _activeFilters.clear();
      _extensionActiveFilters.clear();
      _extensionFilterList.clear();
      _extensionFiltersLoaded = false;
      _showScrollToTop.value = false;
      _searchedTerms.value = DynamicKeys.searchHistory.get<List<String>>(
        '${nextType.name}_${_searchServiceType.name}',
        <String>[],
      );
    });
    if (_searchController.text.trim().isNotEmpty) {
      _performSearch(query: _searchController.text.trim());
    }
  }

  void _switchSearchService(ServicesType nextService) {
    if (_searchServiceType == nextService) return;
    setState(() {
      _searchServiceType = nextService;
      if (nextService != ServicesType.extensions &&
          nextService != ServicesType.mangabaka &&
          nextService != ServicesType.mangaupdates &&
          nextService != ServicesType.anilist &&
          nextService != ServicesType.kitsu) {
        _previousNonNovelService = null;
        if (effectiveType == ItemType.novel) {
          _selectedTypeOverride = ItemType.anime;
        }
      }
      if (nextService == ServicesType.simkl ||
          nextService == ServicesType.trakt) {
        _selectedTypeOverride = ItemType.anime;
      } else if (!nextService.supportsAnime &&
          effectiveType == ItemType.anime) {
        _selectedTypeOverride = ItemType.manga;
      }
      _selectedSource = null;
      _searchResults = null;
      _extensionSearchItems.clear();
      _searchState = SearchState.initial;
      _currentPage = 1;
      _hasMoreResults = false;
      _isLoadingMore = false;
      _activeFilters.clear();
      _extensionActiveFilters.clear();
      _extensionFilterList.clear();
      _extensionFiltersLoaded = false;
      _showScrollToTop.value = false;
      _searchedTerms.value = DynamicKeys.searchHistory.get<List<String>>(
        '${effectiveType.name}_${_searchServiceType.name}',
        <String>[],
      );
    });
    if (_searchController.text.trim().isNotEmpty) {
      _performSearch(query: _searchController.text.trim());
    }
  }

  void _cycleSearchMediaType() {
    final types = !_searchServiceType.supportsAnime
        ? const [ItemType.manga, ItemType.novel]
        : (!_searchServiceType.supportsManga
            ? const [ItemType.anime]
            : ItemType.values);
    final index = types.indexOf(effectiveType);
    if (index == -1 || types.length < 2) return;
    _switchMediaType(types[(index + 1) % types.length]);
  }

  void _cycleSearchService() {
    final availableServices = ServicesType.values.where((service) {
      return switch (effectiveType) {
        ItemType.anime => service.supportsAnime,
        ItemType.manga => service.supportsManga,
        ItemType.novel => service.supportsNovel,
      };
    }).toList();
    if (availableServices.length < 2) return;
    final index = availableServices.indexOf(_searchServiceType);
    final nextIndex = index < 0 ? 0 : (index + 1) % availableServices.length;
    _switchSearchService(availableServices[nextIndex]);
  }

  void _openSearchFilters() {
    if (isExtensionMode) {
      if (_extensionFilterList.isNotEmpty) _showExtensionFilterSheet();
    } else if (_canOpenServiceFilters) {
      _showFilterBottomSheet();
    }
  }

  Widget _buildModernSearchBar() {
    final hintText = _selectedSource != null
        ? context.l10n.searchTargetEllipsis(_selectedSource!.name ?? '')
        : context.l10n
            .searchTargetEllipsis(effectiveType.name.capitalizeFirst ?? '');

    final colors = Theme.of(context).colorScheme;
    final canFilterService = _canOpenServiceFilters;
    final activeFilterCount = _countActiveFilters();

    return AnymeXSearchBar(
      controller: _searchController,
      focusNode: _searchFocusNode,
      hintText: hintText,
      onSubmitted: (query) => _performSearch(query: query),
      onClear: () {
        setState(() {
          _searchState = SearchState.initial;
          _searchResults = null;
          _currentPage = 1;
          _isLoadingMore = false;
          _hasMoreResults = false;
          _showScrollToTop.value = false;
          _lastSearchQuery = '';
          _lastApiFilters = {};
          _extensionSearchItems.clear();
        });
      },
      trailing: [
        if (!isExtensionMode &&
            !isManga &&
            _searchServiceType == ServicesType.anilist)
          IconButton(
            onPressed: () => navigate(() => const SauceFinderView()),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.image_search_rounded,
              size: 18,
              color: colors.onSurface.opaque(0.7, iReallyMeanIt: true),
            ),
          ),
        if (canFilterService)
          IconButton(
            onPressed: _showFilterBottomSheet,
            visualDensity: VisualDensity.compact,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: activeFilterCount > 0
                      ? colors.primary
                      : colors.onSurface.opaque(0.7, iReallyMeanIt: true),
                ),
                if (activeFilterCount > 0)
                  Positioned(
                    top: -5,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: AnymeXText.bold(
                        '$activeFilterCount',
                        size: 9,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildControlsSection() {
    final installedSources = effectiveType.extensions;

    if (isExtensionMode && _selectedSource != null) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: _buildExtensionSingleSourceControls(),
      );
    }

    final types = !_searchServiceType.supportsAnime
        ? const [ItemType.manga, ItemType.novel]
        : (!_searchServiceType.supportsManga
            ? const [ItemType.anime]
            : ItemType.values);

    final tabIcons = types
        .map((t) => switch (t) {
              ItemType.anime => Icons.movie_creation_outlined,
              ItemType.manga => Icons.menu_book_outlined,
              ItemType.novel => Icons.auto_stories_outlined,
            })
        .toList();
    final selectedIndex =
        types.indexOf(effectiveType).clamp(0, types.length - 1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.source == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: AnymeXTabBar(
              selectTabs: types
                  .map((t) => (t == ItemType.anime &&
                          (_searchServiceType == ServicesType.simkl ||
                              _searchServiceType == ServicesType.trakt))
                      ? context.l10n.moviesAndSeries
                      : (t.name.capitalizeFirst ?? t.name))
                  .toList(),
              icons: tabIcons,
              selectedIndex: selectedIndex,
              onTabSelected: (index) => _switchMediaType(types[index]),
            ),
          ),
        if (isExtensionMode && installedSources.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView.separated(
              key: ValueKey('sources_${effectiveType.name}'),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
              itemCount: installedSources.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return AnymeXPills(
                    scrollable: false,
                    scrollPadding: EdgeInsets.zero,
                    items: [
                      PillItem(
                        label: context.l10n.allSources,
                        isSelected: _selectedSource == null,
                        onTap: () {
                          setState(() => _selectedSource = null);
                          _performSearch();
                        },
                      ),
                    ],
                  );
                }
                final src = installedSources[index - 1];
                return AnymeXPills(
                  scrollable: false,
                  scrollPadding: EdgeInsets.zero,
                  items: [
                    PillItem(
                      label:
                          '${src.name ?? context.l10n.srcLabel} (${src.lang?.toUpperCase() ?? "ALL"})',
                      iconUrl: src.iconUrl,
                      badgeIconUrl: src.managerIcon,
                      isSelected: _selectedSource?.id == src.id,
                      onTap: () {
                        setState(() {
                          _selectedSource = src;
                          _sourceController.setActiveSource(src);
                          if (_searchController.text.trim().isEmpty) {
                            if (src.supportsPopular == true) {
                              _extensionBrowseMode =
                                  _ExtensionBrowseMode.popular;
                            } else if (src.supportsLatest == true) {
                              _extensionBrowseMode =
                                  _ExtensionBrowseMode.latest;
                            } else {
                              _extensionBrowseMode =
                                  _ExtensionBrowseMode.search;
                            }
                          } else {
                            _extensionBrowseMode = _ExtensionBrowseMode.search;
                          }
                          _extensionActiveFilters = [];
                          _extensionFiltersLoaded = false;
                          _extensionFilterList = [];
                        });
                        _loadExtensionFilters(src);
                        _performSearch();
                      },
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildExtensionSingleSourceControls() {
    final src = _selectedSource!;
    final hasLatest = src.supportsLatest == true;
    final hasPopular = src.supportsPopular == true;
    final hasFilters = _extensionFilterList.isNotEmpty;
    final hasActiveFilters = _extensionActiveFilters.isNotEmpty;

    final pills = <PillItem>[
      if (widget.source == null)
        PillItem(
          label: context.l10n.all2,
          isSelected: false,
          onTap: () {
            setState(() {
              _selectedSource = null;
              _extensionBrowseMode = _ExtensionBrowseMode.search;
              _extensionActiveFilters = [];
              _extensionFilterList = [];
              _extensionFiltersLoaded = false;
              _searchResults = null;
              _searchState = SearchState.initial;
            });
          },
        ),
      if (hasPopular)
        PillItem(
          label: context.l10n.popular,
          isSelected: _extensionBrowseMode == _ExtensionBrowseMode.popular,
          onTap: () {
            _searchController.clear();
            setState(() {
              _extensionBrowseMode = _ExtensionBrowseMode.popular;
              _extensionActiveFilters = [];
            });
            _performSearch();
          },
        ),
      if (hasLatest)
        PillItem(
          label: context.l10n.latest,
          isSelected: _extensionBrowseMode == _ExtensionBrowseMode.latest,
          onTap: () {
            _searchController.clear();
            setState(() {
              _extensionBrowseMode = _ExtensionBrowseMode.latest;
              _extensionActiveFilters = [];
            });
            _performSearch();
          },
        ),
      if (hasFilters)
        PillItem(
          label: context.l10n.filter,
          icon: Icons.tune_rounded,
          isSelected: hasActiveFilters,
          onTap: _showExtensionFilterSheet,
        ),
      PillItem(
        isSelected: false,
        onTap: () {},
        child: _MoreOptionsPillContent(
            src: src,
            onTap: (action) {
              if (action == 'settings') {
                navigate(() => SourcePreferenceScreen(source: src));
              } else if (action == 'webview') {
                if (src.baseUrl != null && src.baseUrl!.isNotEmpty) {
                  navigate(() => CloudflareBypassWebView(url: src.baseUrl!));
                } else {
                  snackBar(context.l10n.baseUrlNotAvailableForThis);
                }
              }
            }),
      ),
    ];

    return AnymeXPills(items: pills);
  }

  List<Widget> _buildFilterChips() {
    List<Widget> chips = [];

    final Map<dynamic, String> currentServiceMap = {};
    if (isManga) {
      SearchFilterConstants.mangaReadableOnServices.forEach((lang, services) {
        services.forEach((name, idList) {
          for (var id in idList) {
            currentServiceMap[id] = name;
          }
        });
      });
    } else {
      SearchFilterConstants.animeStreamingServices.forEach((name, id) {
        currentServiceMap[id] = name;
      });
    }

    final Set<String> skipKeys = {'isLicensed'};

    void addRangeChip(String baseKey, String label) {
      if (_activeFilters.containsKey('${baseKey}Greater') ||
          _activeFilters.containsKey('${baseKey}Lesser')) {
        skipKeys.add('${baseKey}Greater');
        skipKeys.add('${baseKey}Lesser');

        final greater = _activeFilters['${baseKey}Greater'] ?? 0;
        final lesser =
            _activeFilters['${baseKey}Lesser'] ?? context.l10n.anyLabel;

        String display;
        if (baseKey == 'year') {
          display =
              '$label: ${greater ~/ 10000} - ${lesser is int ? (lesser ~/ 10000) - 1 : lesser}';
        } else {
          display = '$label: $greater - $lesser';
        }

        chips.add(_buildFilterChip(display, () {
          setState(() {
            _activeFilters.remove('${baseKey}Greater');
            _activeFilters.remove('${baseKey}Lesser');
          });
          _performSearch(filters: _activeFilters);
        }));
      }
    }

    addRangeChip('year', 'Year');
    if (isManga) {
      addRangeChip('chapter', 'Chapters');
      addRangeChip('volume', 'Volumes');
    } else {
      addRangeChip('episode', 'Episodes');
      addRangeChip('duration', context.l10n.durationMins);
    }

    _activeFilters.forEach((key, value) {
      if (skipKeys.contains(key)) return;
      if ((key == 'genres' || key == 'tags' || key == 'licensedBy') &&
          value is List &&
          value.isNotEmpty) {
        if (key == 'licensedBy') {
          final Map<String, List<int>> groupedPlatforms = {};
          for (var item in value) {
            String name =
                currentServiceMap[item] ?? context.l10n.unknownService;
            groupedPlatforms.putIfAbsent(name, () => []).add(item as int);
          }
          groupedPlatforms.forEach((name, ids) {
            chips.add(_buildFilterChip(name, () {
              for (var id in ids) {
                _removeFilter(key, id);
              }
            }));
          });
        } else {
          for (var item in value) {
            chips.add(_buildFilterChip(
                item.toString(), () => _removeFilter(key, item)));
          }
        }
      } else if (value != null && value.toString().isNotEmpty) {
        String displayText = _formatFilterValue(key, value);
        chips.add(
            _buildFilterChip(displayText, () => _removeFilter(key, value)));
      }
    });

    return chips;
  }

  Widget _buildFilterChip(String text, VoidCallback onRemove) {
    return GestureDetector(
      onTap: onRemove,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: context.colors.primary.opaque(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: context.colors.primary.opaque(0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnymeXText(
              text,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.close,
              size: 16,
              color: context.colors.primary.opaque(0.7),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    if (isExtensionMode && _selectedSource == null) {
      return _buildAllSourcesContent();
    }

    switch (_searchState) {
      case SearchState.initial:
        return _buildInitialState();
      case SearchState.loading:
        return _buildLoadingState();
      case SearchState.success:
        return _buildSuccessState();
      case SearchState.error:
        return _buildErrorState();
      case SearchState.empty:
        return _buildEmptyState();
    }
  }

  Widget _buildAllSourcesContent() {
    if (_extensionSearchItems.isEmpty) {
      return _buildInitialState();
    }

    final bottomPadding = MediaQuery.paddingOf(context).bottom + 84.0;

    return ListView.builder(
      controller: _resultsScrollController,
      physics: const BouncingScrollPhysics(),
      cacheExtent: 600,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(0, 4, 0, bottomPadding),
      itemCount: _extensionSearchItems.length,
      itemBuilder: (context, index) {
        final item = _extensionSearchItems[index];
        return SourceSearchCarousel(
          key: ObjectKey(item),
          source: item.source,
          future: item.future,
          type: effectiveType,
          isInitiallyResolved: item.isResolved,
          initialData: item.cachedData,
          initialError: item.cachedError,
          onResolved: (data, error) {
            item.isResolved = true;
            item.cachedData = data;
            item.cachedError = error;
          },
          onRetry: () {
            item.isResolved = false;
            item.cachedData = null;
            item.cachedError = null;
            return item.source.methods
                .search(_lastSearchQuery, 1, [])
                .then<List<dynamic>>((res) => res.list);
          },
        );
      },
    );
  }

  Widget _buildInitialState() {
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 84.0;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InlineSearchHistory(
            searchTerms: _searchedTerms,
            isManga: isManga,
            serviceType: _searchServiceType,
            onTermSelected: (term) {
              _searchController.text = term;
              _performSearch(query: term);
            },
            onTermFill: (term) {
              _searchController.text = term;
              _searchController.selection = TextSelection.collapsed(
                offset: term.length,
              );
              _searchFocusNode.requestFocus();
            },
            onHistoryUpdated: (updatedTerms) {
              setState(() {
                _searchedTerms.value = updatedTerms;
              });
              _saveHistory();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    final isList = _currentViewMode == ViewMode.list;
    final crossAxisCount = getResponsiveValue(
      context,
      mobileValue: 3,
      desktopValue: getResponsiveCrossAxisVal(
        MediaQuery.sizeOf(context).width,
        itemWidth: 160,
      ),
    );
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 84.0;

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: isList
          ? const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 1,
              mainAxisExtent: 120,
              mainAxisSpacing: 0,
            )
          : SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 10.0,
              mainAxisSpacing: 12.0,
              childAspectRatio: getGridCardAspectRatio(
                context: context,
                crossAxisCount: crossAxisCount,
                spacing: 10.0,
                padding: 32.0,
              ),
            ),
      itemCount: isList ? 6 : crossAxisCount * 3,
      itemBuilder: (context, index) =>
          buildSearchCardSkeleton(context, isList: isList),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.colors.error.opaque(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Iconsax.warning_2,
              size: 48,
              color: context.colors.error,
            ),
          ),
          const SizedBox(height: 24),
          AnymeXText.bold(
            context.l10n.oopsSomethingWentWrong,
            size: 18,
          ),
          const SizedBox(height: 8),
          AnymeXText.regular(
            _errorMessage ?? context.l10n.pleaseTryAgainLater,
            textAlign: TextAlign.center,
            size: 14,
            color: Theme.of(context).colorScheme.onSurface.opaque(0.7),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _performSearch(),
            icon: Icon(Iconsax.refresh, color: context.colors.onPrimary),
            label: const AnymeXText.semiBold('Try Again', size: 14),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant.opaque(0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Iconsax.search_normal,
              size: 48,
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          const AnymeXText.bold(
            'No results found',
            size: 18,
          ),
          const SizedBox(height: 8),
          AnymeXText.regular(
            context.l10n.tryAdjustingSearchFilters,
            textAlign: TextAlign.center,
            size: 14,
            color: Theme.of(context).colorScheme.onSurface.opaque(0.7),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessState() {
    return _buildSearchResults();
  }

  Widget _buildSearchResults() {
    final results = _displayedSearchResults;
    if (results.isEmpty) {
      return const SizedBox.shrink();
    }

    final isList = _currentViewMode == ViewMode.list;
    final crossAxisCount = getResponsiveValue(context,
        mobileValue: 3,
        desktopValue: getResponsiveCrossAxisVal(
            MediaQuery.sizeOf(context).width,
            itemWidth: 160));
    final loadingSkeletonCount =
        _isLoadingMore ? (isList ? 1 : crossAxisCount) : 0;
    final itemCount = results.length + loadingSkeletonCount;

    final bottomPadding = MediaQuery.paddingOf(context).bottom + 84.0;
    final colors = Theme.of(context).colorScheme;
    final displayQuery = (_lastSearchQuery.isNotEmpty
            ? _lastSearchQuery
            : _searchController.text)
        .trim();

    return CustomScrollView(
      controller: _resultsScrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AnymeXText.bold(
                        displayQuery.isNotEmpty ? displayQuery : 'Explore',
                        size: 26,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.opaque(0.18, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: AnymeXText.semiBold(
                        '${results.length} results',
                        size: 12,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _buildSortChip(colors),
                      ..._buildFilterChips(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
          sliver: SliverGrid(
            gridDelegate: isList
                ? const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 1,
                    mainAxisExtent: 120,
                    mainAxisSpacing: 2,
                  )
                : SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 10.0,
                    mainAxisSpacing: 12.0,
                    childAspectRatio: getGridCardAspectRatio(
                      context: context,
                      crossAxisCount: crossAxisCount,
                      spacing: 10.0,
                      padding: 32.0,
                    ),
                  ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                if (index >= results.length) {
                  return buildSearchCardSkeleton(context, isList: isList);
                }

                final media = results[index];
                return AnimationConfiguration.staggeredGrid(
                  position: index,
                  columnCount: isList ? 1 : 3,
                  child: ScaleAnimation(
                    duration: const Duration(milliseconds: 100),
                    child: isList
                        ? _buildListItem(
                            media,
                            index == 0,
                            index == results.length - 1,
                          )
                        : GridAnimeCard(
                            data: media,
                            isManga: isManga,
                            type: effectiveType,
                            variant: CardVariant.search,
                          ),
                  ),
                );
              },
              childCount: itemCount.toInt(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSortChip(ColorScheme colors) {
    return AnymeXPopupMenuButton<bool>(
      tooltip: _isBestMatch ? 'Best Match' : 'Relevance',
      title: 'Sort Results',
      onSelected: (value) {
        if (value != null && value != _isBestMatch) {
          setState(() => _isBestMatch = value);
        }
      },
      items: [
        AnymeXMenuItem<bool>(
          value: false,
          title: 'Relevance',
          subtitle: 'Default search order',
          leadingIcon: Icons.swap_vert_rounded,
          trailingIcon: !_isBestMatch ? Icons.check_rounded : null,
          color: !_isBestMatch ? colors.primary : null,
        ),
        AnymeXMenuItem<bool>(
          value: true,
          title: 'Best Match',
          subtitle: 'Local match with search term',
          leadingIcon: Icons.auto_awesome_rounded,
          trailingIcon: _isBestMatch ? Icons.check_rounded : null,
          color: _isBestMatch ? colors.primary : null,
        ),
      ],
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: colors.primary.opaque(0.18, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isBestMatch
                  ? Icons.auto_awesome_rounded
                  : Icons.swap_vert_rounded,
              size: 14,
              color: colors.primary,
            ),
            const SizedBox(width: 5),
            AnymeXText.semiBold(
              _isBestMatch ? 'Best Match' : 'Relevance',
              size: 12,
              color: colors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListItem(Media media, bool isFirst, bool isLast) {
    final heroTag = '${media.id}-search-list';
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(30) : const Radius.circular(5),
      bottom: isLast ? const Radius.circular(30) : const Radius.circular(5),
    );
    return GestureDetector(
      onTap: () => _navigateToDetails(media, heroTag),
      onLongPress: () {
        if (media.userStatus == null || media.userStatus!.isEmpty) {
          MediaPeekPopup.show(context, media, effectiveType, heroTag);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 1),
        decoration: BoxDecoration(
          borderRadius: radius,
          color:
              Theme.of(context).colorScheme.surfaceContainerHighest.opaque(0.3),
          border: Border.all(
            color: context.colors.outline.opaque(0.1, iReallyMeanIt: true),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Hero(
                tag: heroTag,
                transitionOnUserGestures: true,
                flightShuttleBuilder: AnymeXImage.heroFlightShuttleBuilder,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AnymeXImage(
                    width: 60,
                    height: 88,
                    imageUrl: media.poster,
                    radius: 0,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    sourceId: media.sourceId,
                    isAnime: media.mediaType == ItemType.anime,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnymeXText(
                      media.title,
                      maxLines: 2,
                      size: 16,
                      variant: TextVariant.semiBold,
                      isMarquee: true,
                    ),
                    if (media.rating != "??") ...[
                      const SizedBox(height: 8),
                      _buildRatingChip(media.rating),
                    ],
                  ],
                ),
              ),
              Icon(
                Iconsax.arrow_right_3,
                color:
                    context.colors.onSurface.opaque(0.5, iReallyMeanIt: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRatingChip(String rating) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.primary.opaque(0.1, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: context.colors.primary.opaque(0.3, iReallyMeanIt: true),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Iconsax.star5,
            size: 14,
            color: context.colors.primary,
          ),
          const SizedBox(width: 4),
          AnymeXText(
            rating,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.colors.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  void _navigateToDetails(Media media, String heroTag) {
    if (effectiveType == ItemType.novel) {
      final novSource = _selectedSource ??
          (media.serviceType == ServicesType.extensions
              ? (_sourceController.activeNovelSource.value ??
                  _sourceController.installedNovelExtensions.firstOrNull)
              : null);
      navigateWithAnimation(() => NovelDetailsPage(
            media: media,
            tag: heroTag,
            source: novSource,
          ));
    } else if (effectiveType == ItemType.manga) {
      final mangaSource = _selectedSource ??
          (media.serviceType == ServicesType.extensions
              ? (_sourceController.activeMangaSource.value ??
                  _sourceController.installedMangaExtensions.firstOrNull)
              : null);
      navigateWithAnimation(() => MangaDetailsPage(
            media: media,
            tag: heroTag,
            source: mangaSource,
          ));
    } else {
      final animeSource = _selectedSource ??
          (media.serviceType == ServicesType.extensions
              ? (_sourceController.activeSource.value ??
                  _sourceController.installedExtensions.firstOrNull)
              : null);
      navigateWithAnimation(() => AnimeDetailsPage(
            media: media,
            tag: heroTag,
            source: animeSource,
          ));
    }
  }

  void _showFilterBottomSheet() {
    if (isFilterDesktop(context)) {
      setState(() {
        _isExtensionFilterPane = false;
        _isFilterPaneOpen = true;
      });
      return;
    }
    showFilterBottomSheet(context, (filters) {
      _performSearch(filters: filters);
    },
        currentFilters: _activeFilters,
        mediaType: isManga ? 'manga' : 'anime',
        config: _resolvedFilterConfig());
  }

  void _removeFilter(String key, dynamic value) {
    if (_activeFilters.containsKey(key)) {
      setState(() {
        if ((key == 'genres' || key == 'tags' || key == 'licensedBy') &&
            _activeFilters[key] is List) {
          List<dynamic> items = List<dynamic>.from(_activeFilters[key]);
          items.remove(value);
          if (items.isEmpty) {
            _activeFilters.remove(key);
            if (key == 'licensedBy') {
              _activeFilters.remove('isLicensed');
            }
          } else {
            _activeFilters[key] = items;
          }
        } else {
          _activeFilters.remove(key);
        }
      });
      _performSearch(filters: _activeFilters);
    }
  }

  String _formatFilterValue(String key, dynamic value) {
    switch (key) {
      case 'onList':
        if (isManga) {
          return value == true
              ? context.l10n.myMangaOnly
              : context.l10n.hideMyManga;
        }
        return value == true
            ? context.l10n.myAnimeOnly
            : context.l10n.hideMyAnime;

      case 'status':
        return value.toString();

      case 'format':
        return value.toString();

      case 'season':
        return value.toString();

      case 'sort':
        if (value is List && value.isNotEmpty) {
          return SearchFilterConstants.formatSort(value.first.toString());
        }
        return SearchFilterConstants.formatSort(value.toString());

      case 'year':
        return "Year: $value";

      case 'episodeGreater':
        return context.l10n.minEpValue(value.toString());
      case 'episodeLesser':
        return context.l10n.maxEpValue(value.toString());
      case 'chapterGreater':
        return context.l10n.minChapValue(value.toString());
      case 'chapterLesser':
        return context.l10n.maxChapValue(value.toString());

      default:
        return value.toString();
    }
  }
}

class _MoreOptionsPillContent extends StatelessWidget {
  final Source src;
  final void Function(String action) onTap;

  const _MoreOptionsPillContent({
    required this.src,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return GestureDetector(
      onTapDown: (details) {
        final position = details.globalPosition;
        showAnymeXPopupMenu<String>(
          context: context,
          position: position,
          width: 190.0,
          items: [
            AnymeXMenuItem<String>(
              value: 'settings',
              title: context.l10n.extensionSettings,
              leadingIcon: Icons.settings_outlined,
              onTap: () => onTap('settings'),
            ),
            AnymeXMenuItem<String>(
              value: 'webview',
              title: context.l10n.openWebview,
              leadingIcon: Icons.public_rounded,
              onTap: () => onTap('webview'),
            ),
          ],
        );
      },
      child: Icon(
        Icons.more_vert_rounded,
        size: 16,
        color: colors.onSurface,
      ),
    );
  }
}
