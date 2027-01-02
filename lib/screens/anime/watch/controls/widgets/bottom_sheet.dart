import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/player/base_player.dart';
import 'package:anymex/screens/anime/widgets/episode/episode_style_registry.dart';
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class DynamicBottomSheet extends StatefulWidget {
  final String title;
  final List<BottomSheetItem> items;
  final int? selectedIndex;
  final Function(int)? onItemSelected;
  final Widget? customContent;
  final double? maxHeight;

  const DynamicBottomSheet({
    super.key,
    required this.title,
    this.items = const [],
    this.selectedIndex,
    this.onItemSelected,
    this.customContent,
    this.maxHeight,
  });

  @override
  State<DynamicBottomSheet> createState() => _DynamicBottomSheetState();
}

class _DynamicBottomSheetState extends State<DynamicBottomSheet> {
  void _closeBottomSheet() {
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: AnymeXText(
                widget.title,
                size: 18,
                variant: TextVariant.bold,
                color: colors.onSurface,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Material(
              color:
                  colors.surfaceContainerHighest.opaque(0.6, iReallyMeanIt: true),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _closeBottomSheet,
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
        Flexible(
          child: widget.customContent ?? _buildItemsList(colors),
        ),
      ],
    );

    if (widget.maxHeight != null) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight!),
        child: content,
      );
    }
    return content;
  }

  Widget _buildItemsList(ColorScheme colors) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: widget.items.length,
      itemBuilder: (context, index) {
        final item = widget.items[index];
        final isSelected = widget.selectedIndex == index;
        final isFirst = index == 0;
        final isLast = index == widget.items.length - 1;
        final radius = isSelected
            ? BorderRadius.circular(28)
            : BorderRadius.vertical(
                top: Radius.circular(isFirst ? 18 : 4),
                bottom: Radius.circular(isLast ? 18 : 4),
              );
        final fgColor = isSelected ? colors.onPrimaryContainer : colors.onSurface;

        return Padding(
          padding: EdgeInsets.only(
            top: isSelected && !isFirst ? 4 : 0,
            bottom: isLast ? 0 : (isSelected ? 6 : 2),
          ),
          child: AnymeXTile(
            style: TileStyle.modern,
            borderRadius: radius,
            backgroundColor: isSelected
                ? colors.primaryContainer
                : colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
            leading: item.icon != null
                ? Icon(
                    item.icon,
                    size: 20,
                    color: isSelected
                        ? colors.onPrimaryContainer
                        : colors.onSurface.opaque(0.75, iReallyMeanIt: true),
                  )
                : null,
            title: item.title,
            subtitle: item.subtitle,
            titleStyle: TextStyle(
              color: fgColor,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
            subtitleStyle: TextStyle(
              color: fgColor.opaque(0.7, iReallyMeanIt: true),
            ),
            showChevron: false,
            trailing: item.trailing ??
                (isSelected
                    ? Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.primary.opaque(0.18, iReallyMeanIt: true),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: fgColor,
                        ),
                      )
                    : null),
            onTap: () {
              widget.onItemSelected?.call(index);
              if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
                _closeBottomSheet();
              }
            },
          ),
        );
      },
    );
  }
}

class BottomSheetItem {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final dynamic value;

  const BottomSheetItem({
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.value,
  });
}

class PlayerBottomSheets {
  static double _computeSheetMaxHeight(BuildContext context) {
    final titleBarHeight =
        (Platform.isWindows && !AnymeXTitleBar.isFullScreen.value) ? 40.0 : 0.0;
    final topInset = MediaQuery.paddingOf(context).top + titleBarHeight;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final sheetCap = screenHeight *
            (Theme.of(context).platform == TargetPlatform.iOS ? 0.90 : 0.88) -
        58.0;
    final windowCap = screenHeight - topInset - 78.0;
    return math.min(sheetCap, windowCap).clamp(120.0, screenHeight);
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    List<BottomSheetItem> items = const [],
    int? selectedIndex,
    Function(int)? onItemSelected,
    Widget? customContent,
    bool showSearch = false,
    String? searchHint,
    bool isDismissible = true,
    bool isExpanded = false,
  }) {
    return Get.find<PlayerController>().showSheetWithPause(
      () => AnymeXSheet(
        showDragHandle: true,
        customWidget: Builder(
          builder: (sheetContext) {
            final maxHeight = _computeSheetMaxHeight(sheetContext);
            final sheet = DynamicBottomSheet(
              title: title,
              items: items,
              selectedIndex: selectedIndex,
              onItemSelected: onItemSelected,
              customContent: customContent,
              maxHeight: maxHeight,
            );
            return !isExpanded
                ? sheet
                : SizedBox(height: maxHeight, child: sheet);
          },
        ),
      ).show<T>(
        context,
        isDismissible: isDismissible,
      ),
    );
  }

  static Future<int?> showAudioTracks(
      BuildContext context, PlayerController controller) {
    final tracks = controller.embeddedAudioTracks.value;
    final filteredTracks =
        tracks.where((e) => e.title != null && e.language != null).toList();
    final currentIndex = filteredTracks
            .indexOf(controller.selectedAudioTrack.value ?? tracks.first) +
        1;

    return show<int>(
      context: context,
      title: context.l10n.audioTracks,
      showSearch: filteredTracks.length > 5,
      searchHint: context.l10n.searchAudioTracksHint,
      items: [
        BottomSheetItem(
            title: context.l10n.auto,
            subtitle: context.l10n.audioTrack,
            icon: Icons.audiotrack),
        ...tracks.where((e) => e.title != null).map((entry) {
          return BottomSheetItem(
            title: completeLanguageName(entry.language ?? '').toUpperCase(),
            subtitle: context.l10n.audioTrack,
            icon: Icons.audiotrack,
          );
        })
      ],
      selectedIndex: currentIndex < 0 ? 0 : currentIndex,
      onItemSelected: (index) {
        if (index == 0) {
          controller.setAudioTrack(AudioTrack.auto());
          controller.selectedAudioTrack.value = AudioTrack.auto();
        } else {
          final selectedTrack = filteredTracks[index - 1];
          controller.setAudioTrack(selectedTrack);
          controller.selectedAudioTrack.value = selectedTrack;
        }
        Get.back(result: index);
      },
    );
  }

  static Future<T?> showCustom<T>({
    required BuildContext context,
    required String title,
    required Widget content,
    bool isExpanded = false,
    double expandedHeightFactor = 0.8,
  }) {
    return Get.find<PlayerController>().showSheetWithPause(
      () => AnymeXSheet(
        showDragHandle: true,
        customWidget: Builder(
          builder: (sheetContext) {
            final maxHeight = _computeSheetMaxHeight(sheetContext);
            final expandedHeight =
                (maxHeight * expandedHeightFactor).clamp(120.0, maxHeight);
            final sheet = DynamicBottomSheet(
              title: title,
              customContent: content,
              maxHeight: isExpanded ? expandedHeight : maxHeight,
            );
            return isExpanded
                ? SizedBox(height: expandedHeight, child: sheet)
                : sheet;
          },
        ),
      ).show<T>(context),
    );
  }

  static Future<String?> showVideoServers(
      BuildContext context, PlayerController controller) {
    final qualities = controller.episodeTracks;
    final selectedQuality = controller.selectedVideo.value;
    return show<String>(
      context: context,
      title: context.l10n.videoServers,
      items: qualities.map((quality) {
        return BottomSheetItem(
          title: quality.quality ?? context.l10n.auto,
          subtitle: context.l10n.server,
          icon: Icons.high_quality,
        );
      }).toList(),
      selectedIndex:
          selectedQuality != null ? qualities.indexOf(selectedQuality) : 0,
      onItemSelected: (index) {
        final selectedQuality = qualities[index];
        controller.setServerTrack(selectedQuality);
      },
    );
  }

  static Future<String?> showVideoQuality(
      BuildContext context, PlayerController controller) {
    final qualities = controller.embeddedQuality.value
        .where((e) => e.height != null && e.width != null)
        .toList();
    final selectedQuality = controller.selectedQualityTrack.value;
    return show<String>(
      context: context,
      title: context.l10n.videoQuality,
      items: qualities.map((quality) {
        return BottomSheetItem(
          title: quality.height == 0
              ? context.l10n.auto
              : '${quality.width}x${quality.height}',
          subtitle: context.l10n.qualitySetting,
          icon: Icons.high_quality,
        );
      }).toList(),
      selectedIndex:
          selectedQuality != null ? qualities.indexOf(selectedQuality) : 0,
      onItemSelected: (index) {
        final selectedQuality = qualities[index];
        controller.setVideoTrack(selectedQuality);
      },
    );
  }

  static Future<double?> showPlaylist(
      BuildContext context, PlayerController controller) {
    final episodes = controller.episodeList;
    final selectedEpisode = controller.currentEpisode;
    final watchedEpisodes = controller.offlineStorage
        .getAnimeById(controller.anilistData.id)
        ?.watchedEpisodes;

    return showCustom<double>(
      context: context,
      title: context.l10n.episodes,
      isExpanded: true,
      content: ScrollablePositionedList.separated(
        initialScrollIndex: selectedEpisode.value.number.toInt() - 1,
        separatorBuilder: (context, i) => const SizedBox(height: 8),
        itemCount: episodes.length,
        itemBuilder: (context, index) {
          final episode = episodes[index];
          final isSelected = episode.isSameEpisode(selectedEpisode.value);
          final isWatched =
              (watchedEpisodes ?? []).any((e) => e.isSameEpisode(episode));

          double progress = 0.0;
          if (watchedEpisodes != null) {
            final matching = watchedEpisodes
                .firstWhereOrNull((e) => e.isSameEpisode(episode));
            if (matching != null &&
                matching.durationInMilliseconds != null &&
                matching.durationInMilliseconds! > 0) {
              progress = (matching.timeStampInMilliseconds ?? 0) /
                  matching.durationInMilliseconds!;
            }
          }

          return EpisodeStyleRegistry.activeStyle.builder(
            context,
            episode,
            isSelected,
            isWatched,
            progress,
            controller.anilistData,
            () => controller.changeEpisode(episode),
            null,
          );
        },
      ),
    );
  }

  static void showLoader({
    RxString? statusText,
    RxBool? canSkip,
    VoidCallback? onSkip,
  }) {
    Get.bottomSheet(
      Builder(
        builder: (context) {
          final colors = context.colors;
          return SafeArea(
            top: false,
            child: PopScope(
              canPop: false,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.opaque(0.25, iReallyMeanIt: true),
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                      spreadRadius: -2,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AnymeXProgressIndicator(),
                    if (statusText != null) ...[
                      const SizedBox(height: 16),
                      Obx(() {
                        final text = statusText.value;
                        if (text.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: AnymeXText(
                            text,
                            textAlign: TextAlign.center,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                        );
                      }),
                    ],
                    if (canSkip != null && onSkip != null)
                      Obx(() {
                        if (!canSkip.value) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: AnymeXButton(
                            onTap: onSkip,
                            height: 44,
                            elevation: 0,
                            backgroundColor: colors.surfaceContainerHighest
                                .opaque(0.6, iReallyMeanIt: true),
                            foregroundColor: colors.onSurface,
                            borderRadius: BorderRadius.circular(22),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.skip_next_rounded,
                                  size: 18,
                                  color: colors.onSurface,
                                ),
                                const SizedBox(width: 6),
                                AnymeXText(
                                  'Skip loading',
                                  size: 13,
                                  variant: TextVariant.semiBold,
                                  color: colors.onSurface,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    const _LoaderContent(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
    );
  }

  static hideLoader() {
    if (Get.isBottomSheetOpen ?? false) {
      Get.back();
    }
  }
}

class _LoaderContent extends StatefulWidget {
  const _LoaderContent();

  @override
  State<_LoaderContent> createState() => _LoaderContentState();
}

class _LoaderContentState extends State<_LoaderContent> {
  bool _showWarning = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted) setState(() => _showWarning = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: _showWarning
          ? Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnymeXText(
                    context.l10n.takingLongerThanExpected,
                    size: 13,
                    color: colors.onSurfaceVariant,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  AnymeXButton(
                    onTap: () => Get.back(),
                    height: 44,
                    elevation: 0,
                    backgroundColor: colors.surfaceContainerHighest
                        .opaque(0.6, iReallyMeanIt: true),
                    foregroundColor: colors.onSurface,
                    borderRadius: BorderRadius.circular(22),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_back_rounded,
                          size: 18,
                          color: colors.onSurface,
                        ),
                        const SizedBox(width: 6),
                        AnymeXText(
                          context.l10n.goBack,
                          size: 13,
                          variant: TextVariant.semiBold,
                          color: colors.onSurface,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
