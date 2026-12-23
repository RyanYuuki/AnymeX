import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/screens/search/search_view.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';

class SearchFloatingBar extends StatelessWidget {
  final ItemType itemType;
  final ServicesType serviceType;
  final ValueChanged<ServicesType> onServiceChanged;
  final ViewMode viewMode;
  final ValueChanged<ViewMode> onViewModeChanged;
  final bool showScrollToTop;
  final VoidCallback onScrollToTop;

  const SearchFloatingBar({
    super.key,
    required this.itemType,
    required this.serviceType,
    required this.onServiceChanged,
    required this.viewMode,
    required this.onViewModeChanged,
    required this.showScrollToTop,
    required this.onScrollToTop,
  });

  bool _isServiceAllowed(ServicesType type) {
    return switch (itemType) {
      ItemType.anime => type.supportsAnime,
      ItemType.manga => type.supportsManga,
      ItemType.novel => type.supportsNovel,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 14;

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomPadding,
      child: Row(
        children: [
          AnymeXPopupMenuButton<ServicesType>(
            tooltip: _serviceLabel(serviceType),
            title: 'Search Service',
            onSelected: (nextService) {
              if (nextService != null && nextService != serviceType) {
                onServiceChanged(nextService);
              }
            },
            items: [
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.anilist,
                title: 'AniList',
                enabled: _isServiceAllowed(ServicesType.anilist),
                leading: _buildServiceIcon(
                  ServicesType.anilist,
                  serviceType == ServicesType.anilist
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.anilist
                    ? Icons.check_rounded
                    : null,
                color:
                    serviceType == ServicesType.anilist ? colors.primary : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.mal,
                title: 'MyAnimeList',
                enabled: _isServiceAllowed(ServicesType.mal),
                leading: _buildServiceIcon(
                  ServicesType.mal,
                  serviceType == ServicesType.mal
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.mal
                    ? Icons.check_rounded
                    : null,
                color: serviceType == ServicesType.mal ? colors.primary : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.simkl,
                title: 'Simkl',
                enabled: _isServiceAllowed(ServicesType.simkl),
                leading: _buildServiceIcon(
                  ServicesType.simkl,
                  serviceType == ServicesType.simkl
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.simkl
                    ? Icons.check_rounded
                    : null,
                color:
                    serviceType == ServicesType.simkl ? colors.primary : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.trakt,
                title: 'Trakt',
                enabled: _isServiceAllowed(ServicesType.trakt),
                leading: _buildServiceIcon(
                  ServicesType.trakt,
                  serviceType == ServicesType.trakt
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.trakt
                    ? Icons.check_rounded
                    : null,
                color:
                    serviceType == ServicesType.trakt ? colors.primary : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.mangabaka,
                title: 'MangaBaka',
                enabled: _isServiceAllowed(ServicesType.mangabaka),
                leading: _buildServiceIcon(
                  ServicesType.mangabaka,
                  serviceType == ServicesType.mangabaka
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.mangabaka
                    ? Icons.check_rounded
                    : null,
                color: serviceType == ServicesType.mangabaka
                    ? colors.primary
                    : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.mangaupdates,
                title: 'MangaUpdates',
                enabled: _isServiceAllowed(ServicesType.mangaupdates),
                leading: _buildServiceIcon(
                  ServicesType.mangaupdates,
                  serviceType == ServicesType.mangaupdates
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.mangaupdates
                    ? Icons.check_rounded
                    : null,
                color: serviceType == ServicesType.mangaupdates
                    ? colors.primary
                    : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.kitsu,
                title: 'Kitsu',
                enabled: _isServiceAllowed(ServicesType.kitsu),
                leading: _buildServiceIcon(
                  ServicesType.kitsu,
                  serviceType == ServicesType.kitsu
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.kitsu
                    ? Icons.check_rounded
                    : null,
                color:
                    serviceType == ServicesType.kitsu ? colors.primary : null,
              ),
              AnymeXMenuItem<ServicesType>(
                value: ServicesType.extensions,
                title: 'Extensions',
                enabled: _isServiceAllowed(ServicesType.extensions),
                leading: _buildServiceIcon(
                  ServicesType.extensions,
                  serviceType == ServicesType.extensions
                      ? colors.primary
                      : colors.onSurface,
                  size: 16,
                ),
                trailingIcon: serviceType == ServicesType.extensions
                    ? Icons.check_rounded
                    : null,
                color: serviceType == ServicesType.extensions
                    ? colors.primary
                    : null,
              ),
            ],
            child: AnymeXBorder(
              radius: 50,
              child: Material(
                color: colors.primary,
                borderRadius: BorderRadius.circular(50),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: _buildServiceIcon(serviceType, colors.onPrimary),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnymeXTabBar(
              selectTabs: const ['Grid', 'List'],
              icons: const [Iconsax.grid_1, Iconsax.menu_1],
              selectedIndex: viewMode == ViewMode.grid ? 0 : 1,
              height: 48,
              onTabSelected: (index) => onViewModeChanged(
                index == 0 ? ViewMode.grid : ViewMode.list,
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: showScrollToTop
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 10),
                      Tooltip(
                        message: 'Scroll to top',
                        child: AnymeXBorder(
                          radius: 50,
                          child: Material(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(50),
                            child: InkWell(
                              onTap: onScrollToTop,
                              borderRadius: BorderRadius.circular(50),
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 20,
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  String _serviceLabel(ServicesType type) => type.displayName;

  Widget _buildServiceIcon(
    ServicesType type,
    Color color, {
    double size = 20,
  }) {
    final asset = type.iconAsset;
    if (asset == null) {
      return Icon(
        type == ServicesType.offline
            ? Icons.folder_copy_outlined
            : Icons.extension_rounded,
        size: size,
        color: color,
      );
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      color: type.tintIcon ? color : null,
    );
  }
}

Widget buildSearchCardSkeleton(BuildContext context, {bool isList = false}) {
  return _BlinkingSkeletonCard(isList: isList);
}

class _BlinkingSkeletonCard extends StatefulWidget {
  final bool isList;

  const _BlinkingSkeletonCard({required this.isList});

  @override
  State<_BlinkingSkeletonCard> createState() => _BlinkingSkeletonCardState();
}

class _BlinkingSkeletonCardState extends State<_BlinkingSkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blockColor = colors.surfaceContainerHighest
        .opaque(isDark ? 0.34 : 0.45, iReallyMeanIt: true);

    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 0.85).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.isList
          ? Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: blockColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    width: 72,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 28),
                          child: Container(
                            height: 12,
                            decoration: BoxDecoration(
                              color: blockColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 10,
                          width: 96,
                          decoration: BoxDecoration(
                            color: blockColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: blockColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class SourceSearchCarousel extends StatefulWidget {
  final Source source;
  final Future<List<dynamic>> future;
  final ItemType type;
  final Future<List<dynamic>> Function()? onRetry;
  final bool isInitiallyResolved;
  final List<dynamic>? initialData;
  final Object? initialError;
  final void Function(List<dynamic>? data, Object? error)? onResolved;
  final void Function(dynamic item)? onItemTap;

  const SourceSearchCarousel({
    super.key,
    required this.source,
    required this.future,
    required this.type,
    this.onRetry,
    this.isInitiallyResolved = false,
    this.initialData,
    this.initialError,
    this.onResolved,
    this.onItemTap,
  });

  @override
  State<SourceSearchCarousel> createState() => _SourceSearchCarouselState();
}

class _SourceSearchCarouselState extends State<SourceSearchCarousel> {
  late Future<List<dynamic>> _future;
  bool _resolved = false;
  List<dynamic>? _data;
  Object? _error;

  void _attachFuture(Future<List<dynamic>> future) {
    _future = future;
    future.then(
      (result) {
        if (!identical(_future, future)) return;
        _resolved = true;
        _data = result;
        _error = null;
        widget.onResolved?.call(result, null);
        if (mounted) setState(() {});
      },
      onError: (Object err) {
        if (!identical(_future, future)) return;
        _resolved = true;
        _data = null;
        _error = err;
        widget.onResolved?.call(null, err);
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.isInitiallyResolved) {
      _future = widget.future;
      _resolved = true;
      _data = widget.initialData;
      _error = widget.initialError;
    } else {
      _attachFuture(widget.future);
    }
  }

  @override
  void didUpdateWidget(covariant SourceSearchCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.future != widget.future ||
        oldWidget.isInitiallyResolved != widget.isInitiallyResolved ||
        oldWidget.initialData != widget.initialData ||
        oldWidget.initialError != widget.initialError) {
      if (widget.isInitiallyResolved) {
        _future = widget.future;
        _resolved = true;
        _data = widget.initialData;
        _error = widget.initialError;
      } else {
        _resolved = false;
        _data = null;
        _error = null;
        _attachFuture(widget.future);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isWaiting = !_resolved;
    final hasError = _resolved && _error != null;
    final data = _data ?? const [];

    return Builder(
      builder: (context) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: (widget.source.iconUrl?.isNotEmpty ?? false)
                            ? AnymeXImage(
                                imageUrl: widget.source.iconUrl!,
                                width: 26,
                                height: 26,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                width: 26,
                                height: 26,
                                color: colors.surfaceContainerHighest,
                                child: Icon(
                                  Icons.extension_rounded,
                                  size: 15,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                      ),
                      if (widget.source.managerIcon.isNotEmpty)
                        Positioned(
                          bottom: -3,
                          right: -3,
                          child: Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              shape: BoxShape.circle,
                            ),
                            child: ClipOval(
                              child: AnymeXImage(
                                imageUrl: widget.source.managerIcon,
                                width: 11,
                                height: 11,
                                radius: 5.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnymeXText.bold(
                      widget.source.name ?? 'Unknown',
                      size: 15.5,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (isWaiting)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 6),
                        AnymeXText.regular(
                          'Searching...',
                          size: 11.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    )
                  else if (hasError)
                    AnymeXText.semiBold(
                      'Failed',
                      size: 11.5,
                      color: colors.error,
                    )
                  else
                    AnymeXText.regular(
                      '${data.length} results',
                      size: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ),
            if (isWaiting)
              SizedBox(
                height: 188,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: 4,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, _) => SizedBox(
                    width: 112,
                    child: buildSearchCardSkeleton(context),
                  ),
                ),
              )
            else if (hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        colors.errorContainer.opaque(0.22, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.error.opaque(0.3, iReallyMeanIt: true),
                      width: 0.6,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: colors.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnymeXText.regular(
                          '$_error',
                          size: 12,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          color: colors.onSurface
                              .opaque(0.82, iReallyMeanIt: true),
                        ),
                      ),
                      if (widget.onRetry != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _resolved = false;
                              _data = null;
                              _error = null;
                              _attachFuture(widget.onRetry!());
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.error
                                  .opaque(0.16, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: AnymeXText.semiBold(
                              'Retry',
                              size: 11,
                              color: colors.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else if (data.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: AnymeXText.regular(
                  'No results found',
                  size: 12,
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              ReusableCarousel(
                data: data,
                title: '',
                type: widget.type,
                variant: DataVariant.extension,
                isLoading: false,
                source: widget.source,
                onItemTap: widget.onItemTap,
              ),
          ],
        );
      },
    );
  }
}
