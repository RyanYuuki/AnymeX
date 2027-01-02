import 'dart:ui';

import 'package:anymex/controllers/media_mode_controller.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/library/widgets/history_model.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/cards/card_components.dart';
import 'package:anymex/widgets/common/navbar/morphing_navbar_shell.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

class ContinueMediaPillCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String imageUrl;
  final double progress;
  final ItemType itemType;
  final bool isLocal;
  final VoidCallback? onTap;
  final double collapseProgress;

  const ContinueMediaPillCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.progress,
    required this.itemType,
    this.isLocal = false,
    this.onTap,
    this.collapseProgress = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = (NavBarCollapseScope.maybeProgress(context) ?? collapseProgress)
        .clamp(0.0, 1.0);
    final thumbSize = lerpDouble(38, 36, t)!;
    final horizontalPad = lerpDouble(8, 8, t)!;
    final radius = lerpDouble(24.multiplyRadius(), 28, t)!;
    final gap = lerpDouble(10, 8, t)!;
    final buttonSize = lerpDouble(38, 36, t)!;
    final cloverSize = lerpDouble(30, 28, t)!;
    final isTranslucent =
        Get.isRegistered<Settings>() && Get.find<Settings>().transculentBar;
    final shouldBlur = t > 0.01 || isTranslucent;
    final showLocalLogo = isLocal || imageUrl.trim().isEmpty;

    final pillBgColor = Color.lerp(
      theme.colorScheme.surfaceContainer,
      theme.colorScheme.secondaryContainer,
      0.28,
    )!
        .opaque(isTranslucent ? 0.42 : 0.88, iReallyMeanIt: true);

    final innerContent = Container(
      height: 54,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: 6),
      decoration: BoxDecoration(
        color: pillBgColor,
        borderRadius: BorderRadius.circular(radius),
        border: AnymeXBorder.boxBorder(context),
      ),
      child: Row(
        children: [
          M3EShapeContainer(
            kind: getAppAccentShapeKind(),
            width: thumbSize,
            height: thumbSize,
            color: showLocalLogo
                ? theme.colorScheme.primaryContainer
                    .opaque(0.45, iReallyMeanIt: true)
                : Colors.transparent,
            child: showLocalLogo
                ? Padding(
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(
                      'assets/images/logo_transparent.webp',
                      fit: BoxFit.contain,
                      color: theme.colorScheme.primary,
                    ),
                  )
                : AnymeXImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    width: thumbSize,
                    height: thumbSize,
                    memCacheWidth: 160,
                    memCacheHeight: 240,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    radius: 0,
                  ),
          ),
          SizedBox(width: gap),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnymeXText(
                  title,
                  size: lerpDouble(12, 11.5, t)!,
                  variant: TextVariant.semiBold,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  isMarquee: true,
                ),
                const SizedBox(height: 1),
                AnymeXText(
                  subtitle,
                  size: lerpDouble(10.5, 10.0, t)!,
                  variant: TextVariant.regular,
                  color: theme.colorScheme.onSurface
                      .opaque(0.7, iReallyMeanIt: true),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          SizedBox(width: gap),
          GestureDetector(
            onTap: onTap,
            child: CloverProgressPlayButton(
              size: buttonSize,
              cloverSize: cloverSize,
              strokeWidth: 2.5,
              iconSize: lerpDouble(16, 15, t)!,
              progress: progress,
              showRing: true,
              type: itemType,
              cloverColor: theme.colorScheme.tertiary,
              iconColor: theme.colorScheme.onTertiary,
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.opaque(0.12, iReallyMeanIt: true),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: shouldBlur
              ? BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: innerContent,
                )
              : innerContent,
        ),
      ),
    );
  }
}

class HomeContinueWatchingBar extends StatefulWidget {
  final ItemType? scope;
  final double collapseProgress;

  const HomeContinueWatchingBar({
    super.key,
    this.scope,
    this.collapseProgress = 0.0,
  });

  @override
  State<HomeContinueWatchingBar> createState() =>
      _HomeContinueWatchingBarState();
}

class _HomeContinueWatchingBarState extends State<HomeContinueWatchingBar> {
  static final Map<String, int> _savedPages = {};
  late final PageController _pageController;
  double? _lastWidth;

  String get _scopeKey => widget.scope?.name ?? 'all';

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _savedPages[_scopeKey] ?? 0,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleContinue(OfflineMedia item, ItemType itemType) {
    HapticFeedback.lightImpact();
    HistoryModel.fromOfflineMedia(item, itemType).onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final mediaModeController = Get.isRegistered<MediaModeController>()
        ? Get.find<MediaModeController>()
        : Get.put(MediaModeController());
    final theme = Theme.of(context);

    return Obx(() {
      final validItems = mediaModeController
          .continueItemsFor(widget.scope)
          .take(10)
          .toList();

      if (validItems.isEmpty) return const SizedBox.shrink();

      if (_pageController.hasClients &&
          _pageController.page != null &&
          _pageController.page!.round() >= validItems.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pageController.hasClients &&
              _pageController.page != null &&
              _pageController.page!.round() >= validItems.length) {
            _pageController.jumpToPage(0);
          }
        });
      }

      final pageView = LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (_lastWidth != null &&
              (width - _lastWidth!).abs() > 0.5 &&
              _pageController.hasClients) {
            final targetPage =
                (_savedPages[_scopeKey] ?? 0).clamp(0, validItems.length - 1);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _pageController.hasClients) {
                _pageController.jumpToPage(targetPage);
              }
            });
          }
          _lastWidth = width;
          return PageView.builder(
            controller: _pageController,
            itemCount: validItems.length,
            onPageChanged: (index) {
              final progress = NavBarCollapseScope.peekProgress(context);
              if (progress <= 0.01 || progress >= 0.99) {
                _savedPages[_scopeKey] = index;
              }
            },
            itemBuilder: (context, index) {
              final entry = validItems[index];
              return _buildEntryCard(
                context,
                entry.media,
                entry.type,
                widget.collapseProgress,
              );
            },
          );
        },
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (context) {
              final t = (NavBarCollapseScope.maybeProgress(context) ??
                      widget.collapseProgress)
                  .clamp(0.0, 1.0);
              return SizedBox(
                height: lerpDouble(56, 54, t)!,
                child: pageView,
              );
            },
          ),
          if (validItems.length > 1)
            Builder(
              builder: (context) {
                final t = (NavBarCollapseScope.maybeProgress(context) ??
                        widget.collapseProgress)
                    .clamp(0.0, 1.0);
                final indicatorOpacity = (1.0 - t * 2.5).clamp(0.0, 1.0);
                if (indicatorOpacity <= 0.01) return const SizedBox.shrink();
                return ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: indicatorOpacity,
                    child: Opacity(
                      opacity: indicatorOpacity,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SmoothPageIndicator(
                          controller: _pageController,
                          count: validItems.length,
                          onDotClicked: (index) {
                            _pageController.animateToPage(
                              index,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          },
                          effect: ExpandingDotsEffect(
                            dotHeight: 4,
                            dotWidth: 4,
                            expansionFactor: 3,
                            spacing: 4,
                            activeDotColor: theme.colorScheme.primary,
                            dotColor: theme.colorScheme.onSurface
                                .opaque(0.2, iReallyMeanIt: true),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      );
    });
  }

  Widget _buildEntryCard(
    BuildContext context,
    OfflineMedia item,
    ItemType itemType,
    double t,
  ) {
    final mediaName = item.name ?? '';
    late final String thumbnail;
    late final String titleText;
    late final String subtitleText;
    late final double progress;

    if (itemType == ItemType.anime) {
      final episode = item.currentEpisode!;
      thumbnail = episode.thumbnail ?? item.cover ?? item.poster ?? '';
      final episodeNumber = episode.number;
      final episodeTitle = episode.title ?? '';
      titleText = mediaName.isNotEmpty
          ? mediaName
          : (episodeTitle.isNotEmpty ? episodeTitle : 'Episode $episodeNumber');
      subtitleText = episodeTitle.isNotEmpty &&
              episodeTitle != 'Episode $episodeNumber' &&
              mediaName.isNotEmpty
          ? 'Ep $episodeNumber • $episodeTitle'
          : context.l10n.episodeNumber(episodeNumber.toString());
      final current = episode.timeStampInMilliseconds ?? 0;
      final total = episode.durationInMilliseconds ?? 0;
      progress = total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;
    } else {
      final chapter = item.currentChapter!;
      thumbnail = chapter.thumbnail ?? item.cover ?? item.poster ?? '';
      final chNum = chapter.number != null
          ? (chapter.number! % 1 == 0
              ? chapter.number!.toInt().toString()
              : chapter.number.toString())
          : '?';
      final chTitle = chapter.title ?? '';
      titleText = mediaName.isNotEmpty
          ? mediaName
          : (chTitle.isNotEmpty ? chTitle : 'Chapter $chNum');
      subtitleText = chTitle.isNotEmpty &&
              chTitle != 'Chapter $chNum' &&
              mediaName.isNotEmpty
          ? 'Ch $chNum • $chTitle'
          : 'Chapter $chNum';
      final totalPages = chapter.totalPages ?? 0;
      final pageNumber = chapter.pageNumber ?? 0;
      final maxOffset = chapter.maxOffset ?? 0;
      final currentOffset = chapter.currentOffset ?? 0;
      if (totalPages > 0 && pageNumber > 0) {
        progress = (pageNumber / totalPages).clamp(0.0, 1.0);
      } else if (maxOffset > 0 && currentOffset > 0) {
        progress = (currentOffset / maxOffset).clamp(0.0, 1.0);
      } else {
        progress = 0.0;
      }
    }

    final sourceName =
        itemType == ItemType.anime ? null : item.currentChapter?.sourceName;
    final isLocal =
        LocalLibraryPaths.isLocalMediaId(item.mediaId) || sourceName == 'local';

    return ContinueMediaPillCard(
      title: titleText,
      subtitle: subtitleText,
      imageUrl: thumbnail,
      progress: progress,
      itemType: itemType,
      isLocal: isLocal,
      collapseProgress: t,
      onTap: () => _handleContinue(item, itemType),
    );
  }
}
