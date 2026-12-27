import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:ui';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/utils/media_share.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/controller/media_details_controller.dart';
import 'package:iconsax/iconsax.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:anymex/screens/anime/details/widgets/media_stats_section.dart';
import 'package:anymex/screens/anime/details/widgets/media_characters_section.dart';
import 'package:anymex/screens/anime/details/widgets/media_quick_actions.dart';
import 'package:anymex/screens/anime/widgets/comments/comments_section.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comment_preloader.dart';
import 'package:anymex/screens/anime/widgets/comments/controller/comments_controller.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/comment_input_bar.dart';
import 'package:anymex/screens/anime/widgets/comments/widgets/leaderboard_sheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_popup_menu.dart';
import 'package:anymex/widgets/common/policy_sheet.dart';
import 'package:anymex/screens/anime/widgets/episode_section.dart';
import 'package:anymex/screens/manga/widgets/chapter_section.dart';
import 'package:anymex/utils/string_extensions.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/utils/function.dart' hide StringExtensions;
import 'package:anymex/utils/ui_extensions/sizing.dart';
import 'package:shimmer/shimmer.dart';
import 'package:anymex/screens/anime/widgets/episode_jump_controls.dart';
import 'package:anymex/screens/anime/widgets/episode_list_builder.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/services/player/mini_player_service.dart';
import 'package:anymex/screens/manga/reading_page.dart';
import 'package:anymex/screens/novel/reader/novel_reader.dart';
import 'package:anymex/screens/manga/widgets/track_dialog.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/color_extractor.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/widgets/anime/media_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/baked_blur_image.dart';
import 'package:anymex/widgets/common/reusable_carousel.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/common/navbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/common/home_continue_button.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:anymex/widgets/common/sliver_slide_fade_transition.dart';
import 'package:anymex/l10n/ui_labels.dart';

class MediaDetailsPage extends StatefulWidget {
  final Media media;
  final String tag;
  final Source? source;
  final int? initialTabIndex;
  final String? scrollToCommentId;
  final bool isLibraryEntry;

  const MediaDetailsPage({
    super.key,
    required this.media,
    required this.tag,
    this.source,
    this.initialTabIndex,
    this.scrollToCommentId,
    this.isLibraryEntry = false,
  });

  @override
  State<MediaDetailsPage> createState() => _MediaDetailsPageState();
}

class _MediaDetailsPageState extends State<MediaDetailsPage>
    with TickerProviderStateMixin {
  late final MediaDetailsController controller;
  late final RxString _posterColor;
  late final Set<int> _visitedTabs;
  bool _isRouteAnimating = true;
  late final AnimationController _tabTransitionController;
  late final Tween<Offset> _slideOffsetTween;
  late final Animation<Offset> _tabPositionAnimation;
  late final Animation<double> _tabOpacityAnimation;
  double _dragDistanceX = 0.0;
  int _lastTrackpadScrollTime = 0;
  final ScrollController _scrollController = ScrollController();
  final EpisodeJumpController _episodeJumpController = EpisodeJumpController();
  final NavBarCollapseController _navCollapseController =
      NavBarCollapseController();
  double _lastScrollOffset = 0.0;
  final ValueNotifier<bool> _showScrolledTitle = ValueNotifier(false);
  final ValueNotifier<bool> _canScrollTop = ValueNotifier(false);
  final ValueNotifier<bool> _canScrollBottom = ValueNotifier(false);
  final ValueNotifier<bool> _isScrollable = ValueNotifier(false);
  int _scrollActionGen = 0;

  static final Map<String, ColorScheme> _posterSchemeCache = {};
  static ColorScheme? _getPosterScheme(Color? seed, Brightness brightness) {
    if (seed == null) return null;
    final key = '${seed.value}_${brightness.name}';
    return _posterSchemeCache.putIfAbsent(
      key,
      () => ColorScheme.fromSeed(brightness: brightness, seedColor: seed),
    );
  }

  CommentSectionController get _commentController {
    final media = widget.media;
    final progress = controller.currentContentProgress.value;
    final existing = _findCommentController();
    if (existing != null) {
      _syncCommentProgress(existing, progress);
      return existing;
    }
    return Get.put(
      CommentSectionController(
        media: media,
        initialProgress: progress,
      ),
      tag: media.uniqueId,
    );
  }

  CommentSectionController? _findCommentController() {
    final tag = widget.media.uniqueId;
    if (Get.isRegistered<CommentSectionController>(tag: tag)) {
      return Get.find<CommentSectionController>(tag: tag);
    }
    return CommentPreloader.to.getPreloadedController(tag);
  }

  /// Applies the current chapter/episode to the comment tag after the frame,
  /// so the reactive update never runs during a build.
  void _syncCommentProgress(CommentSectionController ctrl, int progress) {
    if (ctrl.initialProgress == progress) return;
    if (_pendingCommentProgress == progress) return;
    _pendingCommentProgress = progress;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingCommentProgress = null;
      if (!mounted) return;
      ctrl.updateProgress(progress);
    });
  }

  String? _lastExtractedUrl;
  Worker? _mediaColorWorker;
  Worker? _commentProgressWorker;
  int? _pendingCommentProgress;

  void _resolveDynamicColor(Media media, {bool allowExtract = false}) {
    final usePoster = settingsController.usePosterForBlur;
    final effectiveCover =
        (media.cover?.isNotEmpty == true ? media.cover! : media.poster);
    final targetUrl = usePoster ? media.poster : effectiveCover;

    if (_posterColor.value.isEmpty && media.color.isNotEmpty) {
      _posterColor.value = media.color;
    }

    if (targetUrl.isEmpty) {
      if (!usePoster && _posterColor.value.isNotEmpty) {
        _posterColor.value = '';
      }
      return;
    }

    final cached = ImageColorExtractor.getCachedColor(targetUrl);
    if (cached != null) {
      final hex = '#${cached.value.toRadixString(16).padLeft(8, '0')}';
      if (_posterColor.value != hex) {
        _posterColor.value = hex;
      }
      _lastExtractedUrl = targetUrl;
      return;
    }

    if (!allowExtract || _isRouteAnimating || _lastExtractedUrl == targetUrl) {
      return;
    }

    _lastExtractedUrl = targetUrl;
    ImageColorExtractor.extractColor(targetUrl).then((c) {
      if (c != null && mounted) {
        final hex = '#${c.value.toRadixString(16).padLeft(8, '0')}';
        if (_isRouteAnimating) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_isRouteAnimating) {
              _posterColor.value = hex;
            }
          });
        } else {
          _posterColor.value = hex;
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _tabTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..value = 1.0;

    final curve = CurvedAnimation(
      parent: _tabTransitionController,
      curve: Curves.easeOutCubic,
    );
    _tabOpacityAnimation = curve;
    _slideOffsetTween = Tween<Offset>(
      begin: Offset.zero,
      end: Offset.zero,
    );
    _tabPositionAnimation = _slideOffsetTween.animate(curve);

    final usePoster = settingsController.usePosterForBlur;
    _posterColor =
        (usePoster && widget.media.color.isNotEmpty ? widget.media.color : '')
            .obs;
    _resolveDynamicColor(widget.media, allowExtract: false);
    final tabs = _visibleTabs;
    int initialPage;
    if (widget.scrollToCommentId != null) {
      final commentIdx = tabs.indexOf('comments');
      initialPage = commentIdx >= 0 ? commentIdx : 0;
    } else if (widget.initialTabIndex != null) {
      initialPage = widget.initialTabIndex!.clamp(0, tabs.length - 1);
    } else {
      final defIdx = tabs.indexOf(settingsController.defaultDetailsTab);
      initialPage = defIdx >= 0 ? defIdx : 0;
    }
    _visitedTabs = {initialPage};
    controller = Get.put(
      MediaDetailsController(
        initialMedia: widget.media,
        tag: widget.tag,
        initialSource: widget.source,
        initialTabIndex: initialPage,
        isLibraryEntry: widget.isLibraryEntry,
      ),
      tag: widget.tag,
    );
    _mediaColorWorker = ever(controller.media, (m) {
      if (!_isRouteAnimating) {
        _resolveDynamicColor(m, allowExtract: true);
      }
    });
    // Keep the comment tag in sync with the current episode/chapter.
    // Listening to the reactive progress (instead of offlineMedia) also
    // picks up progress edits made on the info tab and episode/chapter
    // selections in the lists, which don't touch the offline record.
    _commentProgressWorker =
        ever(controller.currentContentProgress, (progress) {
      final commentCtrl = _findCommentController();
      if (commentCtrl != null) {
        _syncCommentProgress(commentCtrl, progress);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = ModalRoute.of(context);
      if (route != null && route.animation != null) {
        if (route.animation!.isCompleted) {
          _isRouteAnimating = false;
          _resolveDynamicColor(controller.media.value, allowExtract: true);
          if (mounted) setState(() {});
        } else {
          route.animation!.addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _isRouteAnimating = false);
              _resolveDynamicColor(controller.media.value, allowExtract: true);
            }
          });
        }
      } else {
        _isRouteAnimating = false;
        _resolveDynamicColor(controller.media.value, allowExtract: true);
        if (mounted) setState(() {});
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final threshold = MediaQuery.sizeOf(context).width > 700 ? 250.0 : 210.0;
    final shouldShow = offset > threshold;
    if (_showScrolledTitle.value != shouldShow) {
      _showScrolledTitle.value = shouldShow;
    }
    _syncScrollBounds();
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    if (!settingsController.navBarCollapseAnimation) {
      _navCollapseController.expand();
    } else if (delta > 6 && offset > 24) {
      _navCollapseController.collapse();
    } else if (delta < -8 || offset <= 4) {
      _navCollapseController.expand();
    }
  }

  void _syncScrollBounds() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    final maxExtent = position.maxScrollExtent;
    final pixels = position.pixels;
    final scrollable = maxExtent > 16.0;
    final canTop = pixels > 24.0;
    final canBottom = pixels < maxExtent - 24.0;
    if (_isScrollable.value != scrollable) {
      _isScrollable.value = scrollable;
    }
    if (_canScrollTop.value != canTop) {
      _canScrollTop.value = canTop;
    }
    if (_canScrollBottom.value != canBottom) {
      _canScrollBottom.value = canBottom;
    }
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    _scrollActionGen++;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(0.0);
      return;
    }
    await _scrollController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _scrollToBottom() async {
    if (!_scrollController.hasClients) return;
    final gen = ++_scrollActionGen;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final initialMax = _scrollController.position.maxScrollExtent;
    if (reduceMotion) {
      _scrollController.jumpTo(initialMax);
    } else {
      await _scrollController.animateTo(
        initialMax,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
    for (int i = 0; i < 3; i++) {
      if (!mounted || gen != _scrollActionGen || !_scrollController.hasClients) {
        return;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || gen != _scrollActionGen || !_scrollController.hasClients) {
        return;
      }
      final pos = _scrollController.position;
      if (pos.pixels >= pos.maxScrollExtent - 8.0) break;
      pos.jumpTo(pos.maxScrollExtent);
    }
    _syncScrollBounds();
  }

  @override
  void dispose() {
    _scrollActionGen++;
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _episodeJumpController.dispose();
    _navCollapseController.dispose();
    _showScrolledTitle.dispose();
    _canScrollTop.dispose();
    _canScrollBottom.dispose();
    _isScrollable.dispose();
    _tabTransitionController.dispose();
    _mediaColorWorker?.dispose();
    _commentProgressWorker?.dispose();
    Get.delete<MediaDetailsController>(tag: widget.tag);
    final isPreloaded = CommentPreloader.to.isPreloaded(widget.media.uniqueId);
    if (!isPreloaded &&
        Get.isRegistered<CommentSectionController>(
            tag: widget.media.uniqueId)) {
      Get.delete<CommentSectionController>(tag: widget.media.uniqueId);
    }
    super.dispose();
  }

  List<String> get _visibleTabs {
    final enabled = List<String>.from(settingsController.enabledDetailsTabs);
    if (widget.scrollToCommentId != null && !enabled.contains('comments')) {
      enabled.add('comments');
    }
    return enabled.isEmpty ? ['overview'] : enabled;
  }

  Widget _buildTabSliverById(String id, BuildContext context) {
    switch (id) {
      case 'content':
        return _buildContentTab(context);
      case 'comments':
        return _buildCommentsTab(context);
      case 'overview':
      default:
        return _buildOverviewTab(context);
    }
  }

  void _onTabSelected(int index) {
    _visitedTabs.add(index);
    if (controller.selectedPage.value == index) return;
    final direction = index > controller.selectedPage.value ? 1.0 : -1.0;
    _slideOffsetTween.begin = Offset(0.06 * direction, 0.0);
    controller.selectedPage.value = index;
    _tabTransitionController.forward(from: 0.0);
  }

  void _nextTab() {
    final current = controller.selectedPage.value;
    if (current < _visibleTabs.length - 1) {
      _onTabSelected(current + 1);
    }
  }

  void _previousTab() {
    final current = controller.selectedPage.value;
    if (current > 0) {
      _onTabSelected(current - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final currentMedia = controller.media.value;
      if (!_isRouteAnimating && _lastExtractedUrl == null) {
        _resolveDynamicColor(currentMedia, allowExtract: true);
      }

      final activeColor = _posterColor.value.isNotEmpty
          ? _posterColor.value
          : (settingsController.usePosterForBlur ? currentMedia.color : '');
      final isDetailsOled = settingsController.detailsOledMode;
      final posterSeed =
          (activeColor.isNotEmpty && settingsController.usePosterColor)
              ? AnymeXScaffold.parseColor(activeColor)
              : null;
      final basePosterScheme = posterSeed != null
          ? _getPosterScheme(posterSeed, Theme.of(context).brightness)
          : null;
      final posterScheme = (basePosterScheme != null && isDetailsOled)
          ? basePosterScheme.copyWith(
              surface: Colors.black,
              surfaceDim: Colors.black,
              surfaceBright: Colors.black,
              surfaceContainerLowest: Colors.black,
            )
          : basePosterScheme;

      Widget buildScaffold(BuildContext themedContext) {
        return AnymeXScaffold(
          disabled: true,
          extendBehindTitleBar: true,
          color: isDetailsOled ? '' : _posterColor.value,
          isOled: isDetailsOled,
          extendBody: true,
          resizeToAvoidBottomInset: false,
          bottomNavigationBar: buildBottomNavBar(themedContext),
          body: Obx(() {
            final isDetailsOled = settingsController.detailsOledMode;
            final blurScope = settingsController.detailsBlurScope;
            final isMesh = settingsController.detailsBlurStyle == 1;
            final isBaked = isMesh || settingsController.useComputedBlur;
            final blurAmount =
                UISettingsKeys.detailsBlurAmount.get<double>(20.0);
            final brightness =
                UISettingsKeys.detailsBackdropBrightness.get<double>(1.0);
            final media = controller.media.value;
            final posterUrl = media.poster;
            final effectiveCover =
                (media.cover?.isNotEmpty == true ? media.cover! : posterUrl);
            final usePoster = settingsController.usePosterForBlur;
            final blurSourceUrl = usePoster ? posterUrl : effectiveCover;
            final blurFallbackUrl = usePoster ? effectiveCover : posterUrl;
            final tintBlur = settingsController.tintBlur;
            final colors = themedContext.colors;
            final blurColor = tintBlur ? colors.primary.opaque(0.4) : null;
            final isDark =
                Theme.of(themedContext).brightness == Brightness.dark;
            final baseArtworkColor = tintBlur
                ? colors.primary
                : (AnymeXScaffold.parseColor(_posterColor.value) ??
                    colors.primary);
            final gradientBgColor = Color.alphaBlend(
              baseArtworkColor.withValues(alpha: isDark ? 0.20 : 0.12),
              colors.surface,
            );

            final scrollView = ScrollConfiguration(
              behavior: ScrollConfiguration.of(themedContext)
                  .copyWith(scrollbars: false),
              child: Align(
                alignment: Alignment.topCenter,
                child: Listener(
                  onPointerSignal: (signal) {
                    if (signal is PointerScrollEvent) {
                      final dx = signal.scrollDelta.dx;
                      final dy = signal.scrollDelta.dy;
                      if (dx.abs() > 30 && dx.abs() > dy.abs()) {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        if (now - _lastTrackpadScrollTime > 350) {
                          _lastTrackpadScrollTime = now;
                          if (dx > 30) {
                            _nextTab();
                          } else if (dx < -30) {
                            _previousTab();
                          }
                        }
                      }
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (_) {
                      _dragDistanceX = 0.0;
                    },
                    onHorizontalDragUpdate: (details) {
                      _dragDistanceX += details.primaryDelta ?? 0.0;
                    },
                    onHorizontalDragEnd: (details) {
                      final velocity = details.primaryVelocity ?? 0.0;
                      if (velocity < -200 || _dragDistanceX < -50) {
                        _nextTab();
                      } else if (velocity > 200 || _dragDistanceX > 50) {
                        _previousTab();
                      }
                      _dragDistanceX = 0.0;
                    },
                    onHorizontalDragCancel: () {
                      _dragDistanceX = 0.0;
                    },
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollMetricsNotification) {
                          _syncScrollBounds();
                        } else if (notification is UserScrollNotification) {
                          _scrollActionGen++;
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Obx(() => MediaHeader(
                                tag: widget.tag,
                                data: controller.media.value,
                                posterUrl: controller.media.value.poster,
                                userStatus: controller.mediaStatus.value,
                                userProgress:
                                    '${controller.mediaProgress.value}',
                                extendBehindTitleBar:
                                    AnymeXTitleBar.isSupported,
                                showTopControls: false,
                                quickActions: buildMediaQuickActions(
                                  themedContext,
                                  controller,
                                  padding: EdgeInsets.zero,
                                  height: 40,
                                ),
                                onShare: () => MediaShare.showOptions(
                                  context: themedContext,
                                  baseMedia: controller.media.value,
                                  hydratedMedia: controller.media.value,
                                  isManga:
                                      controller.isManga || controller.isNovel,
                                ),
                              )),
                        ),
                        Obx(() {
                          final tabs = _visibleTabs;
                          final selected = controller.selectedPage.value
                              .clamp(0, tabs.length - 1);
                          return SliverSlideFadeTransition(
                            opacity: _tabOpacityAnimation,
                            position: _tabPositionAnimation,
                            sliver: SliverMainAxisGroup(
                              slivers: [
                                for (int i = 0; i < tabs.length; i++)
                                  _visitedTabs.contains(i)
                                      ? SliverVisibility(
                                          visible: selected == i,
                                          maintainState: true,
                                          sliver: _buildTabSliverById(
                                              tabs[i], themedContext),
                                        )
                                      : const SliverToBoxAdapter(
                                          child: SizedBox.shrink()),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
            );

            Widget buildBlurredImage({double? height}) {
              final immediateBlur =
                  UISettingsKeys.immediateBlur.get<bool>(false);
              Widget child;
              if (blurSourceUrl.isEmpty ||
                  (!immediateBlur && _isRouteAnimating)) {
                child = Container(
                  key: const ValueKey('blur_placeholder'),
                  height: height ?? double.infinity,
                  width: double.infinity,
                  color: gradientBgColor,
                );
              } else if (blurAmount <= 0) {
                child = KeyedSubtree(
                  key: const ValueKey('blur_none'),
                  child: ColorFiltered(
                    colorFilter: ColorFilter.matrix([
                      brightness,
                      0,
                      0,
                      0,
                      0,
                      0,
                      brightness,
                      0,
                      0,
                      0,
                      0,
                      0,
                      brightness,
                      0,
                      0,
                      0,
                      0,
                      0,
                      1,
                      0,
                    ]),
                    child: AnymeXImage(
                      imageUrl: blurSourceUrl,
                      errorImage: blurFallbackUrl,
                      radius: 0,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: height ?? double.infinity,
                      color: blurColor,
                    ),
                  ),
                );
              } else {
                child = KeyedSubtree(
                  key: const ValueKey('blur_actual'),
                  child: isBaked
                      ? BakedBlurImage(
                          url: blurSourceUrl,
                          fallback: blurFallbackUrl,
                          saturation: 1.0,
                          blurAmount: blurAmount,
                          brightness: brightness,
                          color: blurColor,
                          fit: BoxFit.cover,
                          height: height,
                          width: double.infinity,
                          fadeBottom: true,
                          isMesh: isMesh,
                        )
                      : ColorFiltered(
                          colorFilter: ColorFilter.matrix([
                            brightness,
                            0,
                            0,
                            0,
                            0,
                            0,
                            brightness,
                            0,
                            0,
                            0,
                            0,
                            0,
                            brightness,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1,
                            0,
                          ]),
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                                sigmaX: blurAmount, sigmaY: blurAmount),
                            child: AnymeXImage(
                              imageUrl: blurSourceUrl,
                              errorImage: blurFallbackUrl,
                              radius: 0,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: height ?? double.infinity,
                              color: blurColor,
                              memCacheWidth: 80,
                            ),
                          ),
                        ),
                );
              }
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: child,
              );
            }

            final topBar = Positioned(
              top: MediaQuery.paddingOf(themedContext).top + 12,
              left: 16,
              right: 16,
              child: ValueListenableBuilder<bool>(
                valueListenable: _showScrolledTitle,
                builder: (_, showTitle, __) => Obx(
                  () => MediaHeaderTopBar(
                    data: controller.media.value,
                    showTitle: showTitle,
                    onShare: () => MediaShare.showOptions(
                      context: themedContext,
                      baseMedia: controller.media.value,
                      hydratedMedia: controller.media.value,
                      isManga: controller.isManga || controller.isNovel,
                    ),
                  ),
                ),
              ),
            );

            final quickNavDock = Obx(() {
              final tabs = _visibleTabs;
              final selected =
                  controller.selectedPage.value.clamp(0, tabs.length - 1);
              final isContentTab = tabs[selected] == 'content';
              if (!isContentTab ||
                  !controller.isAnime ||
                  controller.isLoading.value ||
                  controller.episodeList.length <= 1) {
                return const SizedBox.shrink();
              }

              final isDesktop = getResponsiveValue(
                themedContext,
                mobileValue: false,
                desktopValue: true,
              );
              final hasDownloadIndicator = isDesktop &&
                  Get.isRegistered<YtDlpDownloaderService>() &&
                  Get.find<YtDlpDownloaderService>().tasks.isNotEmpty;
              final miniService = isDesktop &&
                      Get.isRegistered<MiniPlayerService>()
                  ? Get.find<MiniPlayerService>()
                  : null;
              final hasMiniPlayer = miniService?.isMinimized.value ?? false;
              final miniPlayerLarge = miniService?.isLargeSize.value ?? false;
              final bottomOffset = computeEpisodeQuickNavBottomOffset(
                isDesktop: isDesktop,
                bottomPadding: MediaQuery.paddingOf(themedContext).bottom,
                hasMiniPlayer: hasMiniPlayer,
                miniPlayerLarge: miniPlayerLarge,
                hasDownloadIndicator: hasDownloadIndicator,
              );

              return Positioned(
                right: 18,
                bottom: bottomOffset,
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _isScrollable,
                    _canScrollTop,
                    _canScrollBottom,
                    _episodeJumpController.canJump,
                  ]),
                  builder: (_, __) {
                    if (!_isScrollable.value &&
                        controller.episodeList.length <= 5) {
                      return const SizedBox.shrink();
                    }
                    return EpisodeQuickNavDock(
                      canGoTop: _canScrollTop.value,
                      canGoBottom: _canScrollBottom.value,
                      canJumpToEpisode: _episodeJumpController.canJump.value,
                      onGoTop: _scrollToTop,
                      onGoToEpisode: _episodeJumpController.openGoToDialog,
                      onGoBottom: _scrollToBottom,
                    );
                  },
                ),
              );
            });

            if (isDetailsOled || blurScope == 0) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  scrollView,
                  topBar,
                  quickNavDock,
                ],
              );
            }

            if (blurScope == 2) {
              final washHeight =
                  (MediaQuery.sizeOf(themedContext).height * 0.48)
                      .clamp(320.0, 520.0);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Container(
                      color: gradientBgColor,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: washHeight,
                    child: RepaintBoundary(
                      child: buildBlurredImage(height: washHeight),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: washHeight + 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.30, 0.60, 0.85, 1.0],
                          colors: [
                            gradientBgColor.withValues(
                                alpha: isDark ? 0.30 : 0.10),
                            gradientBgColor.withValues(
                                alpha: isDark ? 0.55 : 0.25),
                            gradientBgColor.withValues(
                                alpha: isDark ? 0.85 : 0.65),
                            gradientBgColor,
                            gradientBgColor,
                          ],
                        ),
                      ),
                    ),
                  ),
                  scrollView,
                  topBar,
                  quickNavDock,
                ],
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: buildBlurredImage(),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colors.surface.withValues(alpha: 0.40),
                          colors.surface.withValues(alpha: 0.65),
                          colors.surface.withValues(alpha: 0.90),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
                scrollView,
                topBar,
                quickNavDock,
              ],
            );
          }),
        );
      }

      final baseTheme = Theme.of(context);
      final effectiveTheme = posterScheme != null
          ? baseTheme.copyWith(colorScheme: posterScheme)
          : baseTheme;

      return Theme(
        data: effectiveTheme,
        child: Builder(builder: (ctx) => buildScaffold(ctx)),
      );
    });
  }

  Widget buildBottomNavBar(BuildContext context) {
    final isAnime = controller.isAnime;

    return Obx(() {
      final tabs = _visibleTabs;
      final selected = controller.selectedPage.value.clamp(0, tabs.length - 1);
      final continueWidget = _buildContinueWidget(context);
      final isDesktop =
          getResponsiveValue(context, mobileValue: false, desktopValue: true);

      NavItem navItemFor(String id) {
        switch (id) {
          case 'content':
            return NavItem(
              selectedIcon: isAnime ? Iconsax.play5 : Icons.menu_book_rounded,
              unselectedIcon: isAnime ? Iconsax.play : Icons.menu_book_outlined,
              label: isAnime ? context.l10n.watch : context.l10n.read,
              onTap: (index) => _onTabSelected(index),
              subWidget: continueWidget,
              collapsibleSubWidget: continueWidget != null,
            );
          case 'comments':
            return NavItem(
              selectedIcon: HugeIcons.strokeRoundedComment01,
              unselectedIcon: HugeIcons.strokeRoundedComment02,
              label: context.l10n.comments,
              onTap: (index) => _onTabSelected(index),
            );
          case 'overview':
          default:
            return NavItem(
              selectedIcon: Iconsax.info_circle5,
              unselectedIcon: Iconsax.info_circle,
              label: context.l10n.info,
              onTap: (index) => _onTabSelected(index),
            );
        }
      }

      final navItems = tabs.map(navItemFor).toList();

      final Widget child;
      if (navItems.length > 1) {
        child = SafeArea(
          child: ResponsiveNavBar(
            isDesktop: false,
            currentIndex: selected,
            collapseController: _navCollapseController,
            margin: EdgeInsets.fromLTRB(
                32, 0, 32, settingsController.bottomNavBarMargin),
            items: navItems,
          ),
        );
      } else if (continueWidget != null) {
        child = SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                32, 0, 32, settingsController.bottomNavBarMargin),
            child: continueWidget,
          ),
        );
      } else {
        child = const SizedBox.shrink();
      }

      if (isDesktop) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: child,
          ),
        );
      }
      return child;
    });
  }

  Widget _buildShimmerCarousel(BuildContext context) {
    final colors = context.colors;
    return Shimmer.fromColors(
      baseColor:
          colors.surfaceContainerHighest.opaque(0.2, iReallyMeanIt: true),
      highlightColor:
          colors.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: 120,
                height: 16,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              width: double.infinity,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: 5,
                padding: const EdgeInsets.symmetric(horizontal: 15),
                itemBuilder: (context, index) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Container(
                      width: 110,
                      height: 160,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsShimmer(BuildContext context) {
    final colors = context.colors;
    return Shimmer.fromColors(
      baseColor:
          colors.surfaceContainerHighest.opaque(0.2, iReallyMeanIt: true),
      highlightColor:
          colors.surfaceContainerHighest.opaque(0.4, iReallyMeanIt: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
            ).bottomSpacing(12),
            Container(
              width: double.infinity,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
            ).bottomSpacing(12),
            Container(
              width: double.infinity,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context) {
    return Obx(() {
      final mediaData = controller.media.value;

      final rels = (mediaData.relations ?? []);

      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                if (controller.isAnilistLoading.value || _isRouteAnimating) {
                  return _buildStatsShimmer(context).bottomSpacing(16);
                }
                return KeyedSubtree(
                  key: const ValueKey('media_stats'),
                  child: buildMediaStatsSection(context, controller)
                      .bottomSpacing(16)
                      .animate()
                      .fadeIn(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                );
              }),
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                if (controller.isAnilistLoading.value) {
                  return _buildShimmerCarousel(context);
                }
                return KeyedSubtree(
                  key: const ValueKey('media_characters'),
                  child: buildCharactersSection(context, mediaData),
                );
              }),
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                if (controller.isSecondaryLoading.value) {
                  return _buildShimmerCarousel(context);
                }
                if (mediaData.staff == null || mediaData.staff!.isEmpty) {
                  return const SizedBox.shrink();
                }
                return KeyedSubtree(
                  key: const ValueKey('media_staff'),
                  child: buildStaffSection(context, mediaData),
                );
              }),
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                if (controller.isAnilistLoading.value) {
                  return _buildShimmerCarousel(context);
                }
                if (rels.isEmpty) return const SizedBox.shrink();
                return KeyedSubtree(
                  key: const ValueKey('media_relations'),
                  child: ReusableCarousel(
                    data: rels,
                    title: context.l10n.relations,
                    variant: DataVariant.relation,
                  ).bottomSpacing(16),
                );
              }),
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                if (controller.isAnilistLoading.value) {
                  return _buildShimmerCarousel(context);
                }
                final recs = mediaData.recommendations;
                if (recs.isEmpty) return const SizedBox.shrink();
                return KeyedSubtree(
                  key: const ValueKey('media_recommendations'),
                  child: ReusableCarousel(
                    data: recs,
                    title: controller.isNovel
                        ? uiLabel(Get.context!.l10n, 'Recommended Novels')
                        : (controller.isAnime
                            ? uiLabel(Get.context!.l10n, 'Recommended Anime')
                            : uiLabel(Get.context!.l10n, 'Recommended Manga')),
                    variant: DataVariant.recommendation,
                    type: controller.isNovel
                        ? ItemType.novel
                        : (controller.isAnime
                            ? ItemType.anime
                            : ItemType.manga),
                  ),
                );
              }),
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Obx(() {
                final related = controller.media.value.relatedMedia;
                if (related == null || related.isEmpty) {
                  return const SizedBox.shrink();
                }
                return KeyedSubtree(
                  key: const ValueKey('media_extension_related'),
                  child: ReusableCarousel(
                    data: related,
                    title: context.l10n.relations,
                    variant: DataVariant.regular,
                    type: controller.isNovel
                        ? ItemType.novel
                        : (controller.isAnime
                            ? ItemType.anime
                            : ItemType.manga),
                  ).bottomSpacing(16),
                );
              }),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 250)),
        ],
      );
    });
  }

  Widget _buildContentTab(BuildContext context) {
    if (controller.isAnime) {
      return SliverMainAxisGroup(
        slivers: [
          EpisodeSection(
            searchedTitle: controller.searchedTitle,
            anilistData: controller.media.value,
            episodeList: controller.episodeList,
            episodeError: controller.episodeError,
            isAnify: controller.isAnify,
            showAnify: controller.showAnify,
            disableAnifyForCurrentSource:
                controller.disableAnifyForCurrentSource,
            isSliverMode: true,
            mapToAnilist: () async {},
            getDetailsFromSource: (m) =>
                controller.fetchSourceDetailsFromMedia(m),
            tag: widget.tag,
            jumpController: _episodeJumpController,
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 250)),
        ],
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        ChapterSection(
          searchedTitle: controller.searchedTitle,
          anilistData: controller.media.value,
          chapterList: controller.chapterList,
          chapterError: controller.episodeError,
          tag: widget.tag,
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 250)),
      ],
    );
  }

  Widget _buildCommentsTab(BuildContext context) {
    final commentCtrl = _commentController;
    final colorScheme = Theme.of(context).colorScheme;
    final media = controller.media.value;

    final formatName = StringExtensions(media.mediaType.name).capitalize();

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest
                    .opaque(0.25, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: colorScheme.onSurface
                      .opaque(0.08, iReallyMeanIt: true),
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (media.poster.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: AnymeXImage(
                            imageUrl: media.poster,
                            width: 40,
                            height: 54,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        AnymeXContainer(
                          width: 40,
                          height: 54,
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          child: Icon(
                            Icons.forum_outlined,
                            size: 20,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnymeXText(
                              media.displayTitle.isNotEmpty
                                  ? media.displayTitle
                                  : context.l10n.comments,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              size: 15,
                              variant: TextVariant.bold,
                              color: colorScheme.onSurface,
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                AnymeXContainer(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  color: colorScheme.primary
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                  child: AnymeXText(
                                    formatName,
                                    size: 10.5,
                                    variant: TextVariant.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Obx(() {
                                  final count = commentCtrl.commentCount.value;
                                  return AnymeXText(
                                    '$count ${count == 1 ? 'comment' : 'comments'}',
                                    size: 12,
                                    variant: TextVariant.semiBold,
                                    color: colorScheme.onSurfaceVariant,
                                  );
                                }),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Obx(() {
                        final sortOptions = [
                          ('top', context.l10n.topComments),
                          ('newest', context.l10n.newestFirst),
                          ('oldest', context.l10n.oldestFirst),
                        ];
                        final currentSort = commentCtrl.currentSort.value;
                        final currentLabel = sortOptions
                            .firstWhere(
                              (s) => s.$1 == currentSort,
                              orElse: () => sortOptions.first,
                            )
                            .$2;
                        return AnymeXPopupMenuButton<String>(
                          title: context.l10n.sortComments,
                          items: [
                            for (final s in sortOptions)
                              AnymeXMenuItem<String>(
                                value: s.$1,
                                title: s.$2,
                                leadingIcon: currentSort == s.$1
                                    ? Icons.check_rounded
                                    : Icons.sort_rounded,
                                color: currentSort == s.$1
                                    ? colorScheme.primary
                                    : null,
                              ),
                          ],
                          onSelected: (sort) {
                            if (sort != null) commentCtrl.setSort(sort);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer
                                  .opaque(0.4, iReallyMeanIt: true),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.sort_rounded,
                                  size: 16,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                                const SizedBox(width: 5),
                                AnymeXText(
                                  currentLabel,
                                  color: colorScheme.onPrimaryContainer,
                                  size: 12,
                                  variant: TextVariant.semiBold,
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      Material(
                        color: colorScheme.surfaceContainerHighest
                            .opaque(0.35, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(999),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => LeaderboardSheet.show(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.emoji_events_outlined,
                                  color: colorScheme.primary,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                AnymeXText(
                                  context.l10n.leaderboard,
                                  size: 12,
                                  variant: TextVariant.semiBold,
                                  color: colorScheme.onSurface,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Material(
                        color: colorScheme.surfaceContainerHighest
                            .opaque(0.35, iReallyMeanIt: true),
                        borderRadius: BorderRadius.circular(999),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () =>
                              showPolicySheet(context, PolicyType.commentRules),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.assignment_outlined,
                                  color: colorScheme.primary,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                AnymeXText(
                                  context.l10n.commentRules,
                                  size: 12,
                                  variant: TextVariant.semiBold,
                                  color: colorScheme.onSurface,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Obx(() => Material(
                            color: colorScheme.surfaceContainerHighest
                                .opaque(0.35, iReallyMeanIt: true),
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: commentCtrl.isRefreshing.value
                                  ? null
                                  : () => commentCtrl.forceRefresh(),
                              child: SizedBox(
                                width: 34,
                                height: 34,
                                child: Center(
                                  child: commentCtrl.isRefreshing.value
                                      ? SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                              colorScheme.primary,
                                            ),
                                          ),
                                        )
                                      : Icon(
                                          Icons.refresh_rounded,
                                          size: 17,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                ),
                              ),
                            ),
                          )),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Obx(() {
            if (!serviceHandler.isLoggedIn.value) {
              return _buildLoginToCommentCard(context);
            }
            return CommentInputBar(
              controller: commentCtrl,
              focusNode: commentCtrl.commentFocusNode,
            );
          }),
        ),
        SliverToBoxAdapter(
          child: CommentSection(
            media: media,
            scrollToCommentId: widget.scrollToCommentId,
            showInlineInput: false,
            showHeader: false,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  Widget _buildLoginToCommentCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AnymeXContainer(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      color:
          colorScheme.surfaceContainerHighest.opaque(0.25, iReallyMeanIt: true),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: colorScheme.onSurface.opaque(0.08, iReallyMeanIt: true),
        width: 1,
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 22,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnymeXText(
              context.l10n.logInToJoinTheConversation,
              size: 13,
              color: colorScheme.onSurfaceVariant,
              maxLines: 2,
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () => serviceHandler.login(context),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: AnymeXText(
                context.l10n.logIn,
                size: 13,
                variant: TextVariant.semiBold,
                color: colorScheme.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildContinueWidget(BuildContext context) {
    final tabs = _visibleTabs;
    final selectedPage =
        controller.selectedPage.value.clamp(0, tabs.length - 1);
    final isLoading = controller.isLoading.value;
    final isAnime = controller.isAnime;
    final count =
        isAnime ? controller.episodeList.length : controller.chapterList.length;

    final bool hasContent = count > 0 && !isLoading;
    final bool showButton = tabs[selectedPage] == 'content' && hasContent;

    if (!showButton) return null;

    String titleText = '';
    String imageUrl = '';
    double progressVal = 0.0;
    bool isLocalMedia =
        LocalLibraryPaths.isLocalMediaId(controller.media.value.id);
    VoidCallback? onTap;

    if (isAnime) {
      final ep = controller.getContinueEpisode();
      if (ep == null) return null;
      final matchedEp = controller.episodeList.firstWhereOrNull((e) =>
          (e.link != null && e.link!.isNotEmpty && e.link == ep.link) ||
          e.isSameEpisode(ep));
      final episodeNumber = formatEpisodeNumberLabel(ep.number, title: ep.title);
      final rawEpTitle = (matchedEp?.title?.trim().isNotEmpty == true)
          ? matchedEp!.title!.trim()
          : (ep.title?.trim() ?? '');
      final hasSpecificTitle = rawEpTitle.isNotEmpty &&
          !rawEpTitle.toLowerCase().startsWith('episode');
      titleText = hasSpecificTitle
          ? context.l10n.epShortWithTitle(episodeNumber.toString(), rawEpTitle)
          : 'Episode $episodeNumber';
      imageUrl = ep.thumbnail?.isNotEmpty == true
          ? ep.thumbnail!
          : controller.media.value.poster;
      progressVal = controller.getEpisodeProgress(ep);
      onTap = () async {
        HapticFeedback.lightImpact();
        controller.bumpCurrentContentProgress(
            (double.tryParse(ep.number) ?? 0).toInt());
        await EpisodeListBuilder.showServerSheet(
          context,
          episode: ep,
          episodeList: controller.episodeList,
          anilistData: controller.media.value,
        );
        controller.refreshProgress();
      };
    } else {
      final ch = controller.getContinueChapter();
      if (ch == null) return null;
      isLocalMedia = isLocalMedia || ch.sourceName == 'local';
      final matchedCh = controller.chapterList.firstWhereOrNull((c) =>
          (c.link != null && c.link!.isNotEmpty && c.link == ch.link) ||
          (c.number != null && c.number == ch.number));
      final rawChTitle = (matchedCh?.title?.trim().isNotEmpty == true)
          ? matchedCh!.title!.trim()
          : (ch.title?.trim() ?? '');
      final hasSpecificTitle = rawChTitle.isNotEmpty &&
          !rawChTitle.toLowerCase().startsWith('chapter');
      titleText = hasSpecificTitle
          ? context.l10n.chShortWithTitle(ch.number.toString(), rawChTitle)
          : 'Chapter ${ch.number}';
      imageUrl = controller.media.value.poster;
      progressVal = controller.getChapterProgress(ch);
      onTap = () async {
        HapticFeedback.lightImpact();
        controller.bumpCurrentContentProgress(ch.number?.toInt() ?? 0);
        final activeSource = controller.activeSource.value;
        final isLocal =
            LocalLibraryPaths.isLocalMediaId(controller.media.value.id) ||
                ch.sourceName == 'local';
        if (controller.isNovel) {
          if (!isLocal && activeSource == null) return;
          await navigate(() => NovelReader(
                chapter: ch,
                media: controller.media.value,
                chapters: controller.chapterList,
                source: activeSource,
              ));
          controller.refreshProgress();
        } else {
          if (!isLocal && activeSource == null) return;
          final mediaData = controller.media.value;
          final shouldTrackValue =
              await TrackBindingController.resolveShouldTrack(
            media: mediaData,
            context: context,
            askDialog: (ctx, id) => showTrackingDialog(ctx, dbId: id),
          );

          final filteredChapters = controller.currentScanlatorChapters;

          await navigate(() => ReadingPage(
                anilistData: mediaData,
                chapterList: filteredChapters,
                currentChapter: ch,
                shouldTrack: shouldTrackValue ?? false,
              ));
          controller.refreshProgress();
        }
      };
    }

    final clampedProgress = progressVal.clamp(0.0, 1.0);
    return ContinueMediaPillCard(
      title: controller.media.value.title,
      subtitle: titleText,
      imageUrl: imageUrl,
      progress: clampedProgress,
      itemType: controller.media.value.mediaType,
      isLocal: isLocalMedia,
      onTap: onTap,
    );
  }
}
