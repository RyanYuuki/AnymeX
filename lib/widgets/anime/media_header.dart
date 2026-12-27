import 'dart:io';
import 'dart:ui';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/studio_details_page.dart';
import 'package:anymex/screens/settings/sub_settings/settings_ui_details.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anime/visuals/visuals_popup.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_titlebar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/baked_blur_image.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class MediaHeader extends StatelessWidget {
  const MediaHeader({
    super.key,
    required this.tag,
    required this.data,
    required this.posterUrl,
    this.onShare,
    this.userStatus,
    this.userProgress,
    this.extendBehindTitleBar = false,
    this.showTopControls = true,
    this.quickActions,
  });

  final Media? data;
  final String posterUrl;
  final String tag;
  final VoidCallback? onShare;
  final String? userStatus;
  final String? userProgress;
  final bool extendBehindTitleBar;
  final bool showTopControls;
  final Widget? quickActions;

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final colors = context.colors;
    final topPad = MediaQuery.paddingOf(context).top;
    final desktopTopPad =
        (AnymeXTitleBar.isSupported && extendBehindTitleBar && topPad == 0.0)
            ? 40.0
            : 0.0;
    final effectiveTopPad = topPad + desktopTopPad;
    final headerHeight = isDesktop
        ? (340.0 + effectiveTopPad)
        : (effectiveTopPad + (quickActions != null ? 340.0 : 290.0));

    final posterWidth = isDesktop ? 158.0 : 122.0;
    final posterHeight = isDesktop ? 236.0 : 182.0;
    final posterRadius =
        isDesktop ? 24.multiplyRoundness() : 18.multiplyRoundness();

    final status = data?.status ?? '';

    return SizedBox(
      height: headerHeight,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned.fill(
            child: Obx(() {
              if (settingsController.detailsOledMode) {
                return Container(color: Colors.black);
              }
              return const SizedBox.shrink();
            }),
          ),
          Positioned.fill(
            child: Obx(() {
              final isOled = settingsController.detailsOledMode;
              final blurScope = settingsController.detailsBlurScope;
              if (blurScope != 0 && !isOled) {
                return const SizedBox.shrink();
              }
              final usePoster = settingsController.usePosterForBlur;
              final effectiveCover =
                  (data?.cover?.isNotEmpty == true ? data!.cover! : posterUrl);
              final blurSourceUrl = isOled
                  ? effectiveCover
                  : (usePoster ? posterUrl : effectiveCover);
              final blurFallbackUrl =
                  isOled ? posterUrl : (usePoster ? effectiveCover : posterUrl);
              if (blurSourceUrl.isEmpty) {
                return const SizedBox.shrink();
              }
              final tintBlur = isOled ? false : settingsController.tintBlur;
              final blurColor = tintBlur ? colors.primary.opaque(0.4) : null;
              final isMesh = settingsController.detailsBlurStyle == 1;
              final isBaked = isMesh || settingsController.useComputedBlur;
              final blurAmount =
                  UISettingsKeys.detailsBlurAmount.get<double>(20.0);
              final brightness =
                  UISettingsKeys.detailsBackdropBrightness.get<double>(1.0);

              Widget content;
              if (blurAmount <= 0) {
                content = ShaderMask(
                  shaderCallback: (bounds) {
                    return const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.60, 1.0],
                      colors: [
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                    ).createShader(bounds);
                  },
                  blendMode: BlendMode.dstIn,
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
                      height: headerHeight,
                      width: double.infinity,
                      color: blurColor,
                      fit: BoxFit.cover,
                    ),
                  ),
                );
              } else {
                content = isBaked
                    ? BakedBlurImage(
                        url: blurSourceUrl,
                        fallback: blurFallbackUrl,
                        saturation: 1.0,
                        blurAmount: blurAmount,
                        brightness: brightness,
                        color: blurColor,
                        fit: BoxFit.cover,
                        height: headerHeight,
                        width: double.infinity,
                        fadeBottom: true,
                        isMesh: isMesh,
                      )
                    : ShaderMask(
                        shaderCallback: (bounds) {
                          return const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.60, 1.0],
                            colors: [
                              Colors.black,
                              Colors.black,
                              Colors.transparent,
                            ],
                          ).createShader(bounds);
                        },
                        blendMode: BlendMode.dstIn,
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
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                                sigmaX: blurAmount, sigmaY: blurAmount),
                            child: AnymeXImage(
                              imageUrl: blurSourceUrl,
                              errorImage: blurFallbackUrl,
                              radius: 0,
                              height: headerHeight,
                              width: double.infinity,
                              color: blurColor,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      );
              }

              return RepaintBoundary(
                child: content,
              );
            }),
          ),
          Positioned.fill(
            child: Obx(() {
              final isOled = settingsController.detailsOledMode;
              final blurScope = settingsController.detailsBlurScope;
              if (blurScope != 0 && !isOled) {
                return const SizedBox.shrink();
              }
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isOled
                        ? [
                            Colors.black.withValues(alpha: 0.50),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.70),
                            Colors.black,
                          ]
                        : [
                            colors.surface.opaque(0.60, iReallyMeanIt: true),
                            colors.surface.opaque(0.25, iReallyMeanIt: true),
                            colors.surface.opaque(0, iReallyMeanIt: true),
                          ],
                    stops: isOled
                        ? const [0.0, 0.35, 0.75, 1.0]
                        : const [0.0, 0.50, 1.0],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              );
            }),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, isDesktop ? 20 : 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () {
                        final isLocal = data != null &&
                            (LocalLibraryPaths.isLocalMediaId(data!.id) ||
                                data!.serviceType == ServicesType.offline);
                        Get.to(
                          () => VisualsPopup(
                            animeTitle:
                                data?.displayTitle ?? data?.title ?? 'Unknown',
                            malId: isLocal
                                ? null
                                : (data?.idMal.toString() ??
                                    data?.id.toString()),
                            originalCover: posterUrl,
                            isAnime:
                                data?.mediaType.name.toUpperCase() == 'ANIME',
                            isOffline: isLocal,
                          ),
                          transition: Transition.fadeIn,
                          duration: const Duration(milliseconds: 300),
                        );
                      },
                      child: Container(
                        width: posterWidth,
                        height: posterHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(posterRadius),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Hero(
                          tag: tag,
                          transitionOnUserGestures: true,
                          flightShuttleBuilder:
                              AnymeXImage.heroFlightShuttleBuilder,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(posterRadius),
                            child: AnymeXImage(
                              imageUrl: posterUrl,
                              radius: posterRadius,
                              width: posterWidth,
                              height: posterHeight,
                              fadeInDuration: Duration.zero,
                              fadeOutDuration: Duration.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Builder(
                            builder: (context) {
                              final isAnime = data?.mediaType == ItemType.anime;
                              String? creator;
                              if (isAnime) {
                                creator = (data?.studios != null &&
                                        data!.studios!.isNotEmpty)
                                    ? data!.studios!.first
                                    : null;
                              } else {
                                final authorStaff = data?.staff
                                    ?.firstWhereOrNull((s) =>
                                        s
                                                .role
                                                ?.toLowerCase()
                                                .contains('story') ==
                                            true ||
                                        s.role?.toLowerCase().contains('art') ==
                                            true ||
                                        s.role
                                                ?.toLowerCase()
                                                .contains('creator') ==
                                            true);
                                creator = authorStaff?.name;
                              }

                              final studioName = creator?.trim();
                              final hasStudio = studioName != null &&
                                  studioName.isNotEmpty &&
                                  studioName.toLowerCase() != 'unknown';
                              final canOpenStudio = isAnime && hasStudio;

                              final trimmedStatus = status.trim();
                              final hasStatus = trimmedStatus.isNotEmpty &&
                                  trimmedStatus.toLowerCase() != 'unknown';
                              final statusLower = trimmedStatus.toLowerCase();
                              final Color statusDotColor;
                              if (statusLower.contains('cancel') ||
                                  statusLower.contains('hiatus')) {
                                statusDotColor = colors.tertiary;
                              } else if (statusLower.contains('releas') ||
                                  statusLower.contains('ongoing')) {
                                statusDotColor = colors.primary;
                              } else {
                                statusDotColor = colors.secondary;
                              }
                              final statusLabel = hasStatus
                                  ? (trimmedStatus[0].toUpperCase() +
                                      trimmedStatus.substring(1).toLowerCase())
                                  : '';

                              final pills = <Widget>[
                                if (hasStudio)
                                  _buildMetaPill(
                                    context,
                                    studioName,
                                    icon: isAnime
                                        ? Icons.movie_creation_outlined
                                        : Icons.brush_outlined,
                                    onTap: canOpenStudio
                                        ? () async {
                                            final studioId = await AnilistData
                                                .fetchStudioIdByName(
                                                    studioName);
                                            if (studioId != null &&
                                                context.mounted) {
                                              showStudioDetailsSheet(
                                                context,
                                                studioId,
                                                studioName,
                                              );
                                            }
                                          }
                                        : null,
                                  ),
                                if (hasStatus)
                                  _buildMetaPill(
                                    context,
                                    statusLabel,
                                    dotColor: statusDotColor,
                                  ),
                              ];

                              if (isDesktop) {
                                return SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (int i = 0;
                                          i < pills.length;
                                          i++) ...[
                                        if (i > 0) const SizedBox(width: 6),
                                        pills[i],
                                      ],
                                    ],
                                  ),
                                );
                              }

                              return Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: pills,
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          _ExpandableTitle(
                            title: data?.displayTitle ?? data?.title ?? 'Loading...',
                            size: isDesktop ? 30 : 21,
                            onLongPress: () {
                              final title = data?.displayTitle ??
                                  data?.title ??
                                  'Loading...';
                              Clipboard.setData(ClipboardData(text: title));
                              snackBar(context.l10n.titleCopied);
                            },
                          ),
                          if (isDesktop && quickActions != null) ...[
                            const SizedBox(height: 10),
                            quickActions!,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (!isDesktop && quickActions != null) ...[
                  const SizedBox(height: 12),
                  quickActions!,
                ],
              ],
            ),
          ),
          if (showTopControls)
            Positioned(
              top: effectiveTopPad + 12,
              left: 16,
              right: 16,
              child: MediaHeaderTopBar(
                data: data,
                onShare: onShare,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMetaPill(
    BuildContext context,
    String val, {
    VoidCallback? onTap,
    IconData? icon,
    Color? dotColor,
    bool highlighted = false,
  }) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final height = isDesktop ? 36.0 : 32.0;
    final chip = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 13),
      decoration: BoxDecoration(
        color: highlighted
            ? colors.primary.opaque(0.2, iReallyMeanIt: true)
            : colors.onSurface.opaque(0.08, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(
              icon,
              size: isDesktop ? 16 : 14,
              color: colors.primary,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: AnymeXText(
              val,
              variant: TextVariant.semiBold,
              size: isDesktop ? 14 : 12.5,
              color: highlighted ? colors.primary : colors.onSurface,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return AnymexOnTap(
        onTap: onTap,
        margin: 0,
        child: chip,
      );
    }
    return chip;
  }
}

class _ExpandableTitle extends StatefulWidget {
  const _ExpandableTitle({
    required this.title,
    required this.size,
    this.onLongPress,
  });

  final String title;
  final double size;
  final VoidCallback? onLongPress;

  @override
  State<_ExpandableTitle> createState() => _ExpandableTitleState();
}

class _ExpandableTitleState extends State<_ExpandableTitle> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _ExpandableTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      onLongPress: widget.onLongPress,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topLeft,
        child: AnymeXText(
          widget.title,
          variant: TextVariant.bold,
          size: widget.size,
          maxLines: _expanded ? null : 2,
          overflow: _expanded ? TextOverflow.clip : TextOverflow.ellipsis,
          isMarquee: false,
        ),
      ),
    );
  }
}

class MediaHeaderTopBar extends StatelessWidget {
  final Media? data;
  final VoidCallback? onShare;
  final bool showTitle;

  const MediaHeaderTopBar({
    super.key,
    this.data,
    this.onShare,
    this.showTitle = false,
  });

  Widget _buildFrostedPill(
    BuildContext context, {
    required BorderRadius borderRadius,
    required Widget child,
    EdgeInsetsGeometry? padding,
    double? width,
    double? height,
  }) {
    final colors = context.colors;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest
                .opaque(0.45, iReallyMeanIt: true),
            borderRadius: borderRadius,
            border: AnymeXBorder.boxBorder(context),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final title = data?.displayTitle ?? data?.title ?? '';
    final navHistory = AppNavHistory.instance;
    final showInlineNavButtons =
        !(AnymeXTitleBar.isSupported && !Platform.isMacOS);

    Widget buildNavPill({
      required IconData icon,
      required String tooltip,
      required bool enabled,
      required VoidCallback onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: IgnorePointer(
          ignoring: !enabled,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 140),
            opacity: enabled ? 1.0 : 0.36,
            child: AnymexOnTap(
              onTap: onTap,
              margin: 0,
              child: _buildFrostedPill(
                context,
                width: 38,
                height: 38,
                borderRadius: BorderRadius.circular(50),
                child: Icon(
                  icon,
                  size: 17,
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget buildInlineNavButtons() {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: navHistory.canGoBack,
            builder: (context, canBack, _) => buildNavPill(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              enabled: canBack,
              onTap: () => navHistory.goBack(),
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder<bool>(
            valueListenable: navHistory.canGoForward,
            builder: (context, canForward, _) => buildNavPill(
              icon: Icons.arrow_forward_rounded,
              tooltip: 'Forward',
              enabled: canForward,
              onTap: () => navHistory.goForward(),
            ),
          ),
          const SizedBox(width: 6),
        ],
      );
    }

    return Row(
      children: [
        if (showInlineNavButtons)
          buildInlineNavButtons()
        else
          ValueListenableBuilder<bool>(
            valueListenable: AnymeXTitleBar.isFullScreen,
            builder: (context, isFullScreen, _) => isFullScreen
                ? buildInlineNavButtons()
                : const SizedBox.shrink(),
          ),
        Tooltip(
          message: 'Home',
          child: AnymexOnTap(
            onTap: () {
              Navigator.of(context, rootNavigator: true)
                  .popUntil((route) => route.isFirst);
            },
            margin: 0,
            child: _buildFrostedPill(
              context,
              width: 38,
              height: 38,
              borderRadius: BorderRadius.circular(50),
              child: Icon(
                Iconsax.home_2,
                size: 16,
                color: colors.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              alignment: Alignment.centerLeft,
              children: [
                ...previousChildren,
                if (currentChild != null) currentChild,
              ],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(-0.25, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: showTitle && title.isNotEmpty
                ? Align(
                    key: ValueKey(title),
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isDesktop ? 360 : double.infinity,
                      ),
                      child: _buildFrostedPill(
                        context,
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        borderRadius: BorderRadius.circular(50),
                        child: Center(
                          widthFactor: 1,
                          child: AnymeXText(
                            title,
                            variant: TextVariant.semiBold,
                            size: 13,
                            color: colors.onSurface,
                            maxLines: 1,
                            isMarquee: true,
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        const SizedBox(width: 10),
        _buildFrostedPill(
          context,
          borderRadius: BorderRadius.circular(30),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onShare != null)
                AnymexOnTap(
                  onTap: onShare,
                  margin: 0,
                  child: SizedBox(
                    width: 34,
                    height: 32,
                    child: Icon(
                      Icons.ios_share_rounded,
                      size: 17,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              AnymexOnTap(
                onTap: () => navigateWithAnimation(
                    () => SettingsUiDetails(media: data)),
                margin: 0,
                child: SizedBox(
                  width: 34,
                  height: 32,
                  child: Icon(
                    Iconsax.brush_4,
                    size: 16,
                    color: colors.onSurface,
                  ),
                ),
              ),
              AnymexOnTap(
                onTap: Get.back,
                margin: 0,
                child: SizedBox(
                  width: 34,
                  height: 32,
                  child: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
