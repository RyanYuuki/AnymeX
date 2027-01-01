import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:convert';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_chip.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class GifPickerSheet extends StatefulWidget {
  final Function(String gifUrl) onGifSelected;

  const GifPickerSheet({
    super.key,
    required this.onGifSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required Function(String gifUrl) onGifSelected,
  }) {
    return AnymeXSheet.custom(
      GifPickerSheet(onGifSelected: onGifSelected),
      context,
    );
  }

  @override
  State<GifPickerSheet> createState() => _GifPickerSheetState();
}

class _GifPickerSheetState extends State<GifPickerSheet> {
  static const String _defaultKlipyApiKey =
      'S3eJXjTQNah5hZ1lltk12pgldrbUHY7vGW7mSyAuRnXHjcGGHMrTyW55BmYYB4KX';

  static String get _klipyApiKey =>
      dotenv.env['KLIPY_API_KEY']?.isNotEmpty == true
          ? dotenv.env['KLIPY_API_KEY']!
          : _defaultKlipyApiKey;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasNext = false;
  int _page = 1;
  String _currentQuery = '';
  String? _error;
  List<Map<String, String>> _gifs = [];
  List<Map<String, String>> _categories = [];
  String _selectedQuery = '';
  bool _showUrlTab = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetchTrending();
    _fetchCategories();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _debounce?.cancel();
    _searchController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (_isLoading || _isLoadingMore || !_hasNext) return;
    if (position.maxScrollExtent <= position.viewportDimension) return;
    if (position.extentAfter < 300) {
      _loadNextPage();
    }
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final trimmed = query.trim();
      setState(() => _selectedQuery = trimmed);
      if (trimmed.isEmpty) {
        _fetchTrending();
      } else {
        _searchGifs(trimmed);
      }
    });
  }

  Future<void> _fetchCategories() async {
    final locale = Localizations.localeOf(context).toString();
    try {
      final url = Uri.parse(
        'https://api.klipy.com/api/v1/$_klipyApiKey/gifs/categories?locale=$locale',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 || !mounted) return;
      final decoded = json.decode(response.body);
      final raw = decoded['data'];
      final list = raw is Map ? raw['categories'] : null;
      if (list is! List) return;
      final parsed = <Map<String, String>>[];
      for (final item in list) {
        if (item is! Map) continue;
        final category = item['category']?.toString().trim() ?? '';
        final query = item['query']?.toString().trim() ?? category;
        if (category.isEmpty || query.isEmpty) continue;
        parsed.add({
          'category': category,
          'query': query,
          'preview': item['preview_url']?.toString() ?? '',
        });
      }
      if (mounted) setState(() => _categories = parsed);
    } catch (_) {}
  }

  Future<void> _fetchTrending() async {
    _currentQuery = '';
    await _loadPage(search: false, page: 1, append: false);
  }

  Future<void> _searchGifs(String query) async {
    _currentQuery = query.trim();
    await _loadPage(search: true, page: 1, query: _currentQuery, append: false);
  }

  Future<void> _loadNextPage() async {
    if (_currentQuery.isEmpty) {
      await _loadPage(search: false, page: _page + 1, append: true);
    } else {
      await _loadPage(
        search: true,
        page: _page + 1,
        query: _currentQuery,
        append: true,
      );
    }
  }

  Future<void> _loadPage({
    required bool search,
    required int page,
    String? query,
    required bool append,
  }) async {
    final l10n = context.l10n;
    if (_klipyApiKey.isEmpty) {
      if (mounted) {
        setState(() {
          _gifs = [];
          _isLoading = false;
          _isLoadingMore = false;
          _hasNext = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        if (append) {
          _isLoadingMore = true;
        } else {
          _isLoading = true;
          _error = null;
        }
      });
    }

    try {
      final path = search
          ? 'search?q=${Uri.encodeComponent(query ?? '')}'
          : 'trending';
      final url = Uri.parse(
        'https://api.klipy.com/api/v1/$_klipyApiKey/gifs/$path?page=$page&per_page=24',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        if (mounted) {
          setState(() {
            _error = search
                ? l10n.gifSearchFailed('${response.statusCode}')
                : l10n.failedToLoadGifs('${response.statusCode}');
            _isLoading = false;
            _isLoadingMore = false;
            _hasNext = false;
          });
        }
        return;
      }

      final decoded = json.decode(response.body);
      final rawData = decoded['data'];
      final List<dynamic> data = (rawData is Map
          ? rawData['data']
          : (rawData is List ? rawData : [])) ?? [];
      final parsed = <Map<String, String>>[];

      for (final item in data) {
        if (item is! Map) continue;
        final file = item['file'];
        final images = item['images'] ?? item['media'];
        String gifUrl = '';
        String previewUrl = '';

        if (file is Map) {
          gifUrl = file['hd']?['gif']?['url'] ??
              file['md']?['gif']?['url'] ??
              file['sm']?['gif']?['url'] ??
              '';
          previewUrl = file['sm']?['gif']?['url'] ??
              file['sm']?['webp']?['url'] ??
              file['xs']?['gif']?['url'] ??
              gifUrl;
        } else if (images is Map) {
          gifUrl = images['original']?['url'] ??
              images['fixed_height']?['url'] ??
              images['url'] ??
              '';
          previewUrl = images['preview']?['url'] ??
              images['fixed_height_small']?['url'] ??
              gifUrl;
        }

        if (gifUrl.isNotEmpty) {
          parsed.add({'url': gifUrl, 'preview': previewUrl});
        }
      }

      if (!mounted) return;
      setState(() {
        if (append) {
          final seen = _gifs.map((e) => e['url']).toSet();
          _gifs = [
            ..._gifs,
            ...parsed.where((e) => !seen.contains(e['url'])),
          ];
        } else {
          _gifs = parsed;
          if (_scrollController.hasClients) _scrollController.jumpTo(0);
        }
        _hasNext = rawData is Map && rawData['has_next'] == true;
        _page = page;
        _isLoading = false;
        _isLoadingMore = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = l10n.errorConnectingGifService;
          _isLoading = false;
          _isLoadingMore = false;
          _hasNext = false;
        });
      }
    }
  }

  void _selectCategory(String query) {
    setState(() {
      _selectedQuery = query;
      _searchController.text = query;
    });
    if (query.isEmpty) {
      _fetchTrending();
    } else {
      _searchGifs(query);
    }
  }

  void _selectGif(String url) {
    HapticFeedback.lightImpact();
    widget.onGifSelected(url);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colors;
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;

    return AnymeXContainer(
      height: MediaQuery.of(context).size.height * 0.72 + keyboardHeight,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Center(
              child: AnymeXContainer(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 38,
                height: 4,
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  AnymeXText(
                    context.l10n.gifSearch,
                    size: 16,
                    variant: TextVariant.bold,
                    color: colorScheme.onSurface,
                    maxLines: null,
                  ),
                  const Spacer(),
                  AnymexOnTap(
                    margin: 0,
                    onTap: () {
                      setState(() => _showUrlTab = !_showUrlTab);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showUrlTab
                                ? Icons.grid_view_rounded
                                : Icons.link_rounded,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          AnymeXText(
                            _showUrlTab
                                ? context.l10n.browseGifs
                                : context.l10n.pasteLink,
                            size: 12,
                            variant: TextVariant.semiBold,
                            color: colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!_showUrlTab)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: AnymeXContainer(
                  height: 42,
                  color: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    style: TextStyle(
                      fontSize: 14,
                      color: colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: context.l10n.searchKlipy,
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _selectCategory('');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
              ),
            if (!_showUrlTab && _categories.isNotEmpty)
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _categories.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return AnymeXChip(
                        label: context.l10n.all,
                        isSelected: _selectedQuery.isEmpty,
                        showCheck: false,
                        onSelected: (_) => _selectCategory(''),
                      );
                    }
                    final category = _categories[index - 1];
                    return AnymeXChip(
                      label: category['category'] ?? '',
                      isSelected: _selectedQuery == category['query'],
                      showCheck: false,
                      onSelected: (_) =>
                          _selectCategory(category['query'] ?? ''),
                      avatar: category['preview']?.isNotEmpty == true
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: AnymeXImage(
                                imageUrl: category['preview']!,
                                width: 20,
                                height: 20,
                                fit: BoxFit.cover,
                                radius: 12,
                              ),
                            )
                          : null,
                    );
                  },
                ),
              ),
            if (_showUrlTab)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: AnymeXContainer(
                        height: 42,
                        color: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colorScheme.outlineVariant
                              .withValues(alpha: 0.3),
                        ),
                        child: TextField(
                          controller: _urlController,
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: context.l10n.pasteDirectGifOrImageUrl,
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnymeXButton(
                      onTap: () {
                        final val = _urlController.text.trim();
                        if (val.isNotEmpty) _selectGif(val);
                      },
                      height: 42,
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      elevation: 0,
                      child: AnymeXText(
                        context.l10n.insert,
                        variant: TextVariant.semiBold,
                        color: colorScheme.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Expanded(
              child: _isLoading
                  ? Center(
                      child: AnymeXProgressIndicator(
                        strokeWidth: 2.5,
                        color: colorScheme.primary,
                      ),
                    )
                  : _error != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.sentiment_dissatisfied_rounded,
                                size: 40,
                                color: colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 8),
                              AnymeXText(
                                _error!,
                                size: 13,
                                color: colorScheme.onSurfaceVariant,
                                maxLines: null,
                              ),
                              const SizedBox(height: 12),
                              AnymeXButton(
                                onTap: _fetchTrending,
                                variant: ButtonVariant.outline,
                                borderRadius: BorderRadius.circular(12),
                                borderColor: colorScheme.outlineVariant,
                                child: AnymeXText(
                                  context.l10n.actionRetry,
                                  color: colorScheme.primary,
                                  variant: TextVariant.semiBold,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _gifs.isEmpty
                          ? Center(
                              child: AnymeXText(
                                context.l10n.noGifsFound,
                                size: 13,
                                color: colorScheme.onSurfaceVariant,
                                maxLines: null,
                              ),
                            )
                          : GridView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              physics: const BouncingScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 1.35,
                              ),
                              itemCount:
                                  _gifs.length + (_isLoadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= _gifs.length) {
                                  return const Center(
                                    child: AnymeXProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  );
                                }
                                final gif = _gifs[index];
                                final url = gif['url'] ?? '';
                                final preview = gif['preview'] ?? url;

                                return GestureDetector(
                                  onTap: () => _selectGif(url),
                                  child: AnymeXImage(
                                    imageUrl: preview,
                                    fit: BoxFit.cover,
                                    radius: 10,
                                  ),
                                );
                              },
                            ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Center(
                child: AnymeXText(
                  context.l10n.poweredByKlipy,
                  size: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
