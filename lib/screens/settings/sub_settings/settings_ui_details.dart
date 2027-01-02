import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:ui';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/details/widgets/media_stats_section.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anime/media_header.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/baked_blur_image.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

class SettingsUiDetails extends StatefulWidget {
  final Media? media;

  const SettingsUiDetails({super.key, this.media});

  @override
  State<SettingsUiDetails> createState() => _SettingsUiDetailsState();
}

class _SettingsUiDetailsState extends State<SettingsUiDetails> {
  final settings = Get.find<Settings>();

  final blurAmount = UISettingsKeys.detailsBlurAmount.get<double>(20.0).obs;
  final appliedBlurAmount =
      UISettingsKeys.detailsBlurAmount.get<double>(20.0).obs;
  final backdropBrightness =
      UISettingsKeys.detailsBackdropBrightness.get<double>(1.0).obs;
  final appliedBackdropBrightness =
      UISettingsKeys.detailsBackdropBrightness.get<double>(1.0).obs;

  bool _isTransitionReady = UISettingsKeys.immediateBlur.get<bool>(false);
  Timer? _blurDebounceTimer;
  Timer? _brightnessDebounceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = ModalRoute.of(context);
      if (route != null && route.animation != null) {
        if (route.animation!.isCompleted) {
          if (mounted) setState(() => _isTransitionReady = true);
        } else {
          route.animation!.addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _isTransitionReady = true);
            }
          });
        }
      } else {
        if (mounted) setState(() => _isTransitionReady = true);
      }
    });
  }

  @override
  void dispose() {
    _blurDebounceTimer?.cancel();
    _brightnessDebounceTimer?.cancel();
    super.dispose();
  }

  static final Media _fallbackAttackOnTitan = Media(
    id: '16498',
    idMal: '16498',
    title: Get.context!.l10n.attackOnTitan,
    romajiTitle: 'Shingeki no Kyojin',
    englishTitle: 'Attack on Titan',
    nativeTitle: '進撃の巨人',
    color: '#f1a143',
    cover:
        'https://s4.anilist.co/file/anilistcdn/media/anime/banner/16498-8jpFCOcDmneX.jpg',
    poster:
        'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx16498-buvcRTBx4NSm.jpg',
    largePoster:
        'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx16498-buvcRTBx4NSm.jpg',
    description:
        'Several hundred years ago, humans were nearly exterminated by titans. Titans are typically several stories tall, seem to have no intelligence, devour human beings and, worst of all, seem to do it for the pleasure rather than as a food source. A small percentage of humanity survived by walling themselves in a city protected by extremely high walls, even taller than the biggest of titans.<br><br>\r\nFlash forward to the present and the city has not seen a titan in over 100 years. Teenage boy Eren and his foster sister Mikasa witness something horrific as the city walls are destroyed by a colossal titan that appears out of thin air. As the smaller titans flood the city, the two kids watch in horror as their mother is eaten alive. Eren vows that he will murder every single titan and take revenge for all of mankind.',
    totalEpisodes: '25',
    duration: '24m',
    status: 'FINISHED',
    season: 'SPRING',
    seasonYear: 2013,
    rating: '8.5',
    popularity: '1,076,213',
    format: 'TV',
    sourceMaterial: 'MANGA',
    genres: const ['Action', 'Drama', 'Fantasy', 'Mystery'],
    studios: const ['WIT STUDIO'],
    serviceType: ServicesType.anilist,
    mediaType: ItemType.anime,
  );

  Media get _sampleMedia {
    if (widget.media != null) {
      return widget.media!;
    }
    return _fallbackAttackOnTitan;
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.detailsPage,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding:
              EdgeInsets.fromLTRB(16.0, AnymeXHeaderScope.of(ctx), 16.0, 30.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPreviewHeader(context),
              const SizedBox(height: 10),
              _buildLivePreviewCard(context),
              const SizedBox(height: 24),
              AnymeXSectionBuilder(
                title: context.l10n.backdropScope,
                children: [
                  Obx(
                    () => AnymeXTile.pills<int>(
                      icon: Icons.blur_on_rounded,
                      title: context.l10n.blurStyle,
                      value: settings.detailsBlurStyle,
                      options: const [0, 1],
                      optionLabelTransformer: (val) =>
                          val == 1 ? context.l10n.fluidMesh : context.l10n.blurStyleGaussian,
                      optionDescriptionTransformer: (val) => val == 1
                          ? context.l10n.blurStyleFluidMeshDesc
                          : context.l10n.blurStyleGaussianDesc,
                      onChanged: (val) {
                        settings.detailsBlurStyle = val;
                      },
                    ),
                  ),
                  Obx(() {
                    final isMesh = settings.detailsBlurStyle == 1;
                    return AnymeXTile.pills<bool>(
                      icon: Icons.blur_linear_rounded,
                      title: context.l10n.blurMechanism,
                      value: isMesh ? true : settings.useComputedBlur,
                      options: const [false, true],
                      optionLabelTransformer: (val) =>
                          val ? context.l10n.bakedBlur : context.l10n.liveBlur,
                      optionDescriptionTransformer: (val) {
                        if (isMesh) {
                          return val
                              ? context.l10n.fluidMeshOffThreadDesc
                              : context.l10n.liveBlurUnavailableFluidMesh;
                        }
                        return val
                            ? context.l10n.gaussianOffThreadDesc
                            : context.l10n.liveBlurLagDesc;
                      },
                      onChanged: (val) {
                        if (isMesh) {
                          if (!val) {
                            snackBar(
                                context.l10n.liveBlurIsUnavailableWhenUsing);
                          }
                          return;
                        }
                        settings.useComputedBlur = val;
                      },
                    );
                  }),
                  Obx(
                    () => AnymeXTile.pills<int>(
                      icon: Icons.fullscreen_rounded,
                      title: context.l10n.posterBlurScope,
                      value: settings.detailsBlurScope,
                      options: const [0, 1, 2],
                      optionLabelTransformer: (val) {
                        switch (val) {
                          case 1:
                            return context.l10n.blurScopeFullScreen;
                          case 2:
                            return context.l10n.blurScopeGradient;
                          default:
                            return context.l10n.blurScopeHeaderOnly;
                        }
                      },
                      optionDescriptionTransformer: (val) {
                        switch (val) {
                          case 1:
                            return context.l10n.blurScopeFullScreenDesc;
                          case 2:
                            return context.l10n.blurScopeGradientDesc;
                          default:
                            return context.l10n.blurScopeHeaderOnlyDesc;
                        }
                      },
                      onChanged: (val) {
                        settings.detailsBlurScope = val;
                      },
                    ),
                  ),
                  Obx(
                    () => AnymeXTile.pills<bool>(
                      icon: Icons.photo_library_outlined,
                      title: context.l10n.backdropSource,
                      value: settings.usePosterForBlur,
                      options: const [false, true],
                      optionLabelTransformer: (val) => val ? context.l10n.backdropPoster : context.l10n.backdropCover,
                      optionDescriptionTransformer: (val) => val
                          ? context.l10n.backdropPosterDesc
                          : context.l10n.backdropCoverDesc,
                      onChanged: (val) {
                        settings.usePosterForBlur = val;
                      },
                    ),
                  ),
                  Obx(
                    () => AnymeXTile.pills<bool>(
                      icon: Icons.palette_outlined,
                      title: context.l10n.blurColorTint,
                      value: settings.tintBlur,
                      options: const [false, true],
                      optionLabelTransformer: (val) =>
                          val ? context.l10n.blurTintTinted : context.l10n.natural,
                      optionDescriptionTransformer: (val) => val
                          ? context.l10n.blurTintTintedDesc
                          : context.l10n.blurTintNaturalDesc,
                      onChanged: (val) {
                        settings.tintBlur = val;
                      },
                    ),
                  ),
                  Obx(
                    () => AnymeXTile.toggle(
                      icon: Icons.color_lens_outlined,
                      title: context.l10n.usePosterColor,
                      subtitle:
                          context.l10n.appliesAnimeMangaPosterColor,
                      value: settings.usePosterColor,
                      onChanged: (val) {
                        settings.usePosterColor = val;
                      },
                    ),
                  ),
                  Obx(
                    () => AnymeXTile.toggle(
                      icon: Icons.brightness_2_outlined,
                      title: context.l10n.oledMode2,
                      subtitle:
                          context.l10n.pureBlackBackgroundOnDetails,
                      value: settings.detailsOledMode,
                      onChanged: (val) {
                        settings.detailsOledMode = val;
                      },
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final enabledTabs = settings.enabledDetailsTabs;
                      final currentDefault =
                          enabledTabs.contains(settings.defaultDetailsTab)
                              ? settings.defaultDetailsTab
                              : enabledTabs.first;
                      return AnymeXTile.pills<String>(
                        icon: Icons.tab_rounded,
                        title: context.l10n.defaultDetailsTab,
                        value: currentDefault,
                        options: enabledTabs,
                        optionLabelTransformer: (id) =>
                            _detailsTabLabel(context, id),
                        onChanged: (val) {
                          setState(() {
                            settings.defaultDetailsTab = val;
                          });
                        },
                      );
                    },
                  ),
                  AnymeXTile(
                    icon: Icons.reorder_rounded,
                    title: context.l10n.customizeDetailsTabs,
                    subtitle: context.l10n.reorderOrHideDetailsTabs,
                    onTap: () async {
                      await _showDetailsTabsDialog(context);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AnymeXSectionBuilder(
                title: context.l10n.blurBackdropTuning,
                children: [
                  Obx(
                    () => AnymeXTile.slider(
                      icon: Icons.blur_linear_rounded,
                      title: context.l10n.blurAmount,
                      subtitle: context.l10n.adjustFrostedBlurIntensity,
                      value: blurAmount.value.clamp(0.0, 50.0),
                      min: 0.0,
                      max: 50.0,
                      divisions: 50,
                      valueTransformer: (val) =>
                          val <= 0 ? 'Off' : '${val.toInt()} px',
                      onChanged: (val) {
                        blurAmount.value = val;
                        _blurDebounceTimer?.cancel();
                        _blurDebounceTimer =
                            Timer(const Duration(seconds: 1), () {
                          appliedBlurAmount.value = val;
                          UISettingsKeys.detailsBlurAmount.set(val);
                          settings.uiSettings.refresh();
                        });
                      },
                    ),
                  ),
                  Obx(
                    () => AnymeXTile.slider(
                      icon: Icons.brightness_6_outlined,
                      title: context.l10n.backdropBrightness,
                      subtitle: context.l10n.adjustMediaBackdropExposure,
                      value: backdropBrightness.value,
                      min: 0.5,
                      max: 1.5,
                      divisions: 20,
                      valueTransformer: (val) => '${(val * 100).toInt()}%',
                      onChanged: (val) {
                        backdropBrightness.value = val;
                        _brightnessDebounceTimer?.cancel();
                        _brightnessDebounceTimer =
                            Timer(const Duration(seconds: 1), () {
                          appliedBackdropBrightness.value = val;
                          UISettingsKeys.detailsBackdropBrightness.set(val);
                          settings.uiSettings.refresh();
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _detailsTabLabel(BuildContext context, String id) {
    switch (id) {
      case 'content':
        return context.l10n.watchRead;
      case 'comments':
        return context.l10n.comments;
      case 'overview':
      default:
        return context.l10n.overview;
    }
  }

  IconData _detailsTabIcon(String id) {
    switch (id) {
      case 'content':
        return Icons.play_circle_outline_rounded;
      case 'comments':
        return Icons.comment_outlined;
      case 'overview':
      default:
        return Icons.info_outline_rounded;
    }
  }

  Future<void> _showDetailsTabsDialog(BuildContext context) {
    final items = List<CarouselItem>.from(settings.detailsTabsConfig);
    final theme = Theme.of(context);
    return showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final enabledCount = items.where((e) => e.enabled).length;
          return AnymeXDialog(
            title: context.l10n.customizeDetailsTabs,
            confirmText: context.l10n.save,
            onConfirm: () {
              settings.detailsTabsConfig = items;
            },
            contentWidget: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.45,
              ),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorder: (oldIndex, newIndex) {
                  setDialogState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final moved = items.removeAt(oldIndex);
                    items.insert(newIndex, moved);
                  });
                },
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Container(
                    key: ValueKey(item.id),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh
                          .opaque(0.5, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ListTile(
                      leading: ReorderableDragStartListener(
                        index: index,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      title: Row(
                        children: [
                          Icon(
                            _detailsTabIcon(item.id),
                            size: 18,
                            color: item.enabled
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          AnymeXText(
                            _detailsTabLabel(dialogContext, item.id),
                            variant: TextVariant.semiBold,
                            color: item.enabled
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          item.enabled
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          size: 20,
                        ),
                        color: item.enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        onPressed: () {
                          if (item.enabled && enabledCount <= 1) {
                            snackBar('At least one tab must remain visible');
                            return;
                          }
                          setDialogState(() {
                            items[index] =
                                (id: item.id, enabled: !item.enabled);
                          });
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPreviewHeader(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(
          Iconsax.eye,
          size: 13,
          color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
        ),
        const SizedBox(width: 6),
        AnymeXText(
          context.l10n.livePreview,
          size: 11,
          variant: TextVariant.bold,
          color: colors.onSurface.opaque(0.5, iReallyMeanIt: true),
        ),
      ],
    );
  }

  Widget _buildLivePreviewCard(BuildContext context) {
    final colors = context.colors;
    final media = _sampleMedia;
    final posterUrl = media.poster;
    final coverUrl =
        (media.cover?.isNotEmpty == true ? media.cover! : posterUrl);
    final isDesktop = MediaQuery.sizeOf(context).width > 700;
    final cardRadius = isDesktop ? 20.0 : 28.0;

    if (!_isTransitionReady) {
      return Container(
        width: double.infinity,
        height: 380,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(cardRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.opaque(0.4, iReallyMeanIt: true),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
      );
    }

    return Obx(() {
      final isOled = settings.detailsOledMode;
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: isOled ? Colors.black : colors.surface,
          borderRadius: BorderRadius.circular(cardRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.opaque(0.4, iReallyMeanIt: true),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Builder(builder: (context) {
          final blurScope = settings.detailsBlurScope;
        final isMesh = settings.detailsBlurStyle == 1;
        final isBaked = isMesh || settings.useComputedBlur;
        final usePoster = settings.usePosterForBlur;
        final tintBlur = settings.tintBlur;
        final blurColor = tintBlur ? colors.primary.opaque(0.4) : null;
        final currentBlur = appliedBlurAmount.value;
        final currentBrightness = appliedBackdropBrightness.value;

        final blurUrl = usePoster ? posterUrl : coverUrl;
        final blurFallback = usePoster ? coverUrl : posterUrl;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final sampleColor =
            AnymeXScaffold.parseColor(media.color) ?? colors.primary;
        final baseArtworkColor = tintBlur ? colors.primary : sampleColor;
        final gradientBgColor = Color.alphaBlend(
          baseArtworkColor.opaque(isDark ? 0.22 : 0.12, iReallyMeanIt: true),
          colors.surface,
        );

        Widget buildBlurredImage({double? height, bool fadeBottom = false}) {
          if (!_isTransitionReady) {
            return Container(
              color: gradientBgColor,
              width: double.infinity,
              height: height ?? double.infinity,
            );
          }
          final Widget blurWidget;
          if (currentBlur <= 0) {
            blurWidget = ColorFiltered(
              colorFilter: ColorFilter.matrix([
                currentBrightness,
                0,
                0,
                0,
                0,
                0,
                currentBrightness,
                0,
                0,
                0,
                0,
                0,
                currentBrightness,
                0,
                0,
                0,
                0,
                0,
                1,
                0,
              ]),
              child: AnymeXImage(
                imageUrl: blurUrl,
                errorImage: blurFallback,
                radius: 0,
                fit: BoxFit.cover,
                width: double.infinity,
                height: height ?? double.infinity,
                color: blurColor,
              ),
            );
          } else {
            blurWidget = isBaked
                ? BakedBlurImage(
                    url: blurUrl,
                    fallback: blurFallback,
                    saturation: 1.0,
                    blurAmount: currentBlur,
                    brightness: currentBrightness,
                    color: blurColor,
                    fit: BoxFit.cover,
                    height: height,
                    width: double.infinity,
                    fadeBottom: fadeBottom,
                    isMesh: isMesh,
                  )
                : ColorFiltered(
                    colorFilter: ColorFilter.matrix([
                      currentBrightness,
                      0,
                      0,
                      0,
                      0,
                      0,
                      currentBrightness,
                      0,
                      0,
                      0,
                      0,
                      0,
                      currentBrightness,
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
                          sigmaX: currentBlur, sigmaY: currentBlur),
                      child: AnymeXImage(
                        imageUrl: blurUrl,
                        errorImage: blurFallback,
                        radius: 0,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: height ?? double.infinity,
                        color: blurColor,
                      ),
                    ),
                  );
          }

          if (fadeBottom && (!isBaked || currentBlur <= 0)) {
            return ShaderMask(
              shaderCallback: (bounds) {
                return const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.70, 1.0],
                  colors: [
                    Colors.black,
                    Colors.black,
                    Colors.transparent,
                  ],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: blurWidget,
            );
          }
          return blurWidget;
        }

              final cleanDesc =
                  media.description.replaceAll(RegExp(r'<[^>]*>'), '').trim();

              final fullMockContent = MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MediaHeader(
                      tag: 'settings_preview_header',
                      data: media,
                      posterUrl: posterUrl,
                      userStatus: 'PLANNING',
                      userProgress: '3',
                      onShare: () {},
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 50,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colors.primary
                                    .opaque(0.12, iReallyMeanIt: true),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(16),
                                  right: Radius.circular(5),
                                ),
                                border: Border.all(
                                  color: colors.primary
                                      .opaque(0.25, iReallyMeanIt: true),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    size: 18,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: AnymeXText(
                                      context.l10n.addToList,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.primary,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 50,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest
                                    .opaque(0.4, iReallyMeanIt: true),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(5),
                                  right: Radius.circular(16),
                                ),
                                border: Border.all(
                                  color: colors.onSurface
                                      .opaque(0.08, iReallyMeanIt: true),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.bookmark_add_outlined,
                                    size: 18,
                                    color: colors.onSurface,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: AnymeXText(
                                      context.l10n.customList,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.onSurface,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (cleanDesc.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest
                                .opaque(0.3, iReallyMeanIt: true),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colors.onSurface
                                  .opaque(0.08, iReallyMeanIt: true),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnymeXText(context.l10n.detailsSynopsis,
                                size: 15,
                                variant: TextVariant.bold,
                                isMarquee: true,
                              ),
                              const SizedBox(height: 8),
                              AnymeXText(
                                cleanDesc,
                                size: 12,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                variant: TextVariant.regular,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: buildStatsGrid(context, media),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              );

        if (isOled || blurScope == 0) {
          return Container(
            color: isOled ? Colors.black : Colors.transparent,
            child: fullMockContent,
          );
        }

        final washHeight = isDesktop ? 460.0 : 380.0;

        return Stack(
          children: [
            if (blurScope == 1) ...[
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
                        colors.surface.opaque(0.35, iReallyMeanIt: true),
                        colors.surface.opaque(0.60, iReallyMeanIt: true),
                        colors.surface.opaque(0.88, iReallyMeanIt: true),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),
            ] else if (blurScope == 2) ...[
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
                  child: buildBlurredImage(
                      height: washHeight, fadeBottom: true),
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
                        gradientBgColor.opaque(isDark ? 0.30 : 0.10, iReallyMeanIt: true),
                        gradientBgColor.opaque(isDark ? 0.55 : 0.25, iReallyMeanIt: true),
                        gradientBgColor.opaque(isDark ? 0.85 : 0.65, iReallyMeanIt: true),
                        gradientBgColor,
                        gradientBgColor,
                      ],
                    ),
                  ),
                ),
              ),
            ],
            fullMockContent,
          ],
        );
      }),
    );
  });
}
}
