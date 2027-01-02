import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/models/custom_card_style.dart';
import 'package:anymex/models/models_convertor/carousel/carousel_data.dart';
import 'package:anymex/screens/settings/widgets/history_card_gate.dart';
import 'package:anymex/screens/settings/widgets/history_card_selector.dart';
import 'package:anymex/utils/fallback/fallback_anime.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/cards/card_gate.dart';
import 'package:anymex/widgets/common/cards/media_cards.dart';
import 'package:anymex/widgets/common/carousel/carousel_style_registry.dart';
import 'package:anymex/widgets/common/carousel/carousel_types.dart';
import 'package:anymex_extension_runtime_bridge/Models/Source.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex/l10n/l10n_extension.dart';

class CardCustomizerPage extends StatefulWidget {
  const CardCustomizerPage({super.key});

  @override
  State<CardCustomizerPage> createState() => _CardCustomizerPageState();
}

class _CardPreviewCase {
  final CarouselData data;
  final DataVariant variant;
  final ItemType type;

  const _CardPreviewCase({
    required this.data,
    required this.variant,
    required this.type,
  });
}

class _CardCustomizerPageState extends State<CardCustomizerPage> {
  final settings = Get.find<Settings>();
  late final List<_CardPreviewCase> _sampleCards;
  int _selectedTab = 0;

  List<Media> get _sampleHeroMedia => trendingAnimes.take(5).toList();

  static const _styleOptions = [
    'Default',
    'Frosted',
    'Notch',
    'Floating',
    'Segmented',
    'Ticket',
    'Legacy',
  ];

  @override
  void initState() {
    super.initState();
    registerBuiltInMediaCardStyles();

    final converted = convertData(trendingAnimes.take(4).toList());
    final rawSamples = converted.isNotEmpty
        ? converted
        : [
            CarouselData(
              id: '1',
              title: context.l10n.soloLevelingSeason2AriseFrom,
              poster:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx176496-zEa7w0t8V90a.jpg',
              cover:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/banner/176496-d4F3yN7N1iE8.jpg',
              extraData: '8 | 12',
              rating: '8.6',
              source: '12',
              releasing: true,
              servicesType: ServicesType.anilist,
            ),
            CarouselData(
              id: '2',
              title: context.l10n.frierenBeyondJourneySEnd,
              poster:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx154587-n2bJDnUhdwio.png',
              cover:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/banner/154587-iv9Q138Q9d3s.jpg',
              extraData: '24 | 28',
              rating: '9.3',
              source: '28',
              releasing: false,
              servicesType: ServicesType.anilist,
            ),
            CarouselData(
              id: '3',
              title: context.l10n.bleachThousandYearBloodWar,
              poster:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx114446-2t352pD3F95p.jpg',
              cover:
                  'https://s4.anilist.co/file/anilistcdn/media/anime/banner/114446-123123.jpg',
              extraData: '1050 | 1100',
              rating: '8.8',
              source: '14',
              releasing: true,
              servicesType: ServicesType.anilist,
            ),
          ];

    const sampleConfigs = [
      (
        variant: DataVariant.anilist,
        type: ItemType.anime,
        extra: '8 | 12',
        progress: 8,
        released: 12,
        total: 12,
        format: 'TV',
        userScore: '90',
        source: null as String?,
        releasing: false,
      ),
      (
        variant: DataVariant.anilist,
        type: ItemType.manga,
        extra: '84 | ?',
        progress: 84,
        released: 92,
        total: null as int?,
        format: 'MANGA',
        userScore: '85',
        source: null as String?,
        releasing: true,
      ),
      (
        variant: DataVariant.regular,
        type: ItemType.anime,
        extra: '8.6',
        progress: null as int?,
        released: null as int?,
        total: 12,
        format: 'TV',
        userScore: null as String?,
        source: null as String?,
        releasing: true,
      ),
      (
        variant: DataVariant.recommendation,
        type: ItemType.anime,
        extra: '8.4',
        progress: null as int?,
        released: null as int?,
        total: 24,
        format: 'TV',
        userScore: null as String?,
        source: null as String?,
        releasing: false,
      ),
      (
        variant: DataVariant.relation,
        type: ItemType.anime,
        extra: 'SEQUEL',
        progress: null as int?,
        released: null as int?,
        total: null as int?,
        format: 'TV',
        userScore: null as String?,
        source: null as String?,
        releasing: false,
      ),
      (
        variant: DataVariant.underrated,
        type: ItemType.anime,
        extra: '8.9',
        progress: null as int?,
        released: null as int?,
        total: 12,
        format: 'OVA',
        userScore: null as String?,
        source: null as String?,
        releasing: false,
      ),
      (
        variant: DataVariant.extension,
        type: ItemType.anime,
        extra: 'SUB',
        progress: null as int?,
        released: null as int?,
        total: null as int?,
        format: 'TV',
        userScore: null as String?,
        source: 'Gogoanime',
        releasing: true,
      ),
      (
        variant: DataVariant.offline,
        type: ItemType.anime,
        extra: '4 | 12',
        progress: 4,
        released: 12,
        total: 12,
        format: 'TV',
        userScore: null as String?,
        source: 'Local',
        releasing: false,
      ),
      (
        variant: DataVariant.library,
        type: ItemType.manga,
        extra: '12',
        progress: 12,
        released: null as int?,
        total: 24,
        format: 'MANGA',
        userScore: null as String?,
        source: '12',
        releasing: false,
      ),
    ];

    _sampleCards = List<_CardPreviewCase>.generate(sampleConfigs.length, (i) {
      final cfg = sampleConfigs[i];
      final item = rawSamples[i % rawSamples.length];
      return _CardPreviewCase(
        variant: cfg.variant,
        type: cfg.type,
        data: CarouselData(
          id: '${item.id}-$i',
          title: item.title,
          romajiTitle: item.romajiTitle,
          englishTitle: item.englishTitle,
          poster: item.poster,
          cover: item.cover,
          extraData: cfg.extra,
          userScore: cfg.userScore,
          rating: item.rating ?? '8.5',
          progress: cfg.progress,
          releasedCount: cfg.released,
          totalCount: cfg.total,
          mediaFormat: cfg.format,
          source: cfg.source ?? item.source,
          args: item.args,
          servicesType: item.servicesType,
          releasing: cfg.releasing,
        ),
      );
    });
  }

  int _indexFromStyleName(String name) => switch (name) {
        'Default' => 0,
        'Frosted' => 1,
        'Notch' => 2,
        'Floating' => 3,
        'Segmented' => 4,
        'Ticket' => 5,
        'Legacy' => 6,
        _ => 0,
      };

  String _styleNameFromIndex(int index) => switch (index) {
        0 => 'Default',
        1 => 'Frosted',
        2 => 'Notch',
        3 => 'Floating',
        4 => 'Segmented',
        5 => 'Ticket',
        6 => 'Legacy',
        _ => 'Default',
      };

  void _update(CardCustomization Function(CardCustomization) updater) {
    final updated = updater(settings.cardCustomization);
    settings.cardCustomization = updated;
  }

  void _reset() {
    settings.cardStyle = 0;
    settings.cardCustomization = const CardCustomization();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width > 600;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.cardCustomizer,
      headerAction: _selectedTab == 0
          ? IconButton(
              tooltip: context.l10n.resetToDefault2,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _reset,
            )
          : null,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding:
              EdgeInsets.fromLTRB(16.0, AnymeXHeaderScope.of(ctx), 16.0, 36.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnymeXTabBar(
                selectTabs: [
                  'Cards',
                  context.l10n.history,
                  context.l10n.carousel,
                ],
                icons: const [
                  Icons.style_rounded,
                  Icons.history_rounded,
                  Icons.view_carousel_rounded,
                ],
                selectedIndex: _selectedTab,
                onTabSelected: (idx) => setState(() => _selectedTab = idx),
                theme: AnymeXTabBarTheme.expandingCapsule,
                size: AnymeXTabBarSize.m,
              ),
              const SizedBox(height: 16),
              if (_selectedTab == 0) ...[
                _buildLivePreview(desktop),
                const SizedBox(height: 20),
                _buildStylesSection(),
                const SizedBox(height: 20),
                _buildDataSection(),
                const SizedBox(height: 20),
                _buildSizingSection(),
              ] else if (_selectedTab == 1)
                _buildHistoryTab(desktop)
              else
                _buildCarouselTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewShell({
    required String activeStyleName,
    required Widget child,
    EdgeInsetsGeometry padding =
        const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer.opaque(0.45, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.colors.outlineVariant.opaque(0.25, iReallyMeanIt: true),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                Icon(Icons.visibility_outlined,
                    size: 16, color: context.colors.primary),
                const SizedBox(width: 8),
                AnymeXText(
                  context.l10n.livePreview,
                  size: 13,
                  variant: TextVariant.bold,
                  color: context.colors.primary,
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.primary.opaque(0.15, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AnymeXText(
                    activeStyleName,
                    size: 11,
                    variant: TextVariant.bold,
                    color: context.colors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildHistoryTab(bool desktop) {
    final cardWidth = desktop ? 360.0 : 300.0;
    final sampleHistory = HistoryCardSelector.sampleDataList;

    return Obx(() {
      final activeIndex = settings.historyCardStyle
          .clamp(0, HistoryCardStyle.values.length - 1);
      final activeStyle = HistoryCardStyle.values[activeIndex];

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPreviewShell(
            activeStyleName: activeStyle.displayName,
            child: SizedBox(
              height: getHistoryCardHeight(activeStyle, context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(left: 4, right: 4),
                itemCount: sampleHistory.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, index) => SizedBox(
                  width: cardWidth,
                  child: HistoryCardGate(
                    data: sampleHistory[index],
                    cardStyle: activeStyle,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          AnymeXSectionBuilder(
            title: context.l10n.history,
            children: [
              AnymeXTile.pills<int>(
                icon: Iconsax.category,
                title: context.l10n.presetStyle,
                value: activeIndex,
                options: [
                  for (var i = 0; i < HistoryCardStyle.values.length; i++) i,
                ],
                optionLabelTransformer: (i) =>
                    HistoryCardStyle.values[i].displayName,
                onChanged: (i) => settings.historyCardStyle = i,
                expand: false,
                wrap: true,
                pillStyle: PillStyle.expressiveAlt,
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _buildCarouselTab() {
    return Obx(() {
      final activeIndex =
          CarouselStyleRegistry.normalizeIndex(settings.carouselStyle);
      final activeStyle = CarouselStyleRegistry.styles[activeIndex];

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPreviewShell(
            activeStyleName: activeStyle.name,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: CarouselStyleRegistry.build(
                selectedIndex: activeIndex,
                data: _sampleHeroMedia,
                carouselType: CarouselType.anime,
              ),
            ),
          ),
          const SizedBox(height: 20),
          AnymeXSectionBuilder(
            title: context.l10n.carousel,
            children: [
              AnymeXTile.pills<int>(
                icon: Iconsax.category,
                title: context.l10n.presetStyle,
                value: activeIndex,
                options: [
                  for (var i = 0; i < CarouselStyleRegistry.styles.length; i++)
                    i,
                ],
                optionLabelTransformer: (i) =>
                    CarouselStyleRegistry.styles[i].name,
                onChanged: (i) => settings.carouselStyle = i,
                expand: false,
                wrap: true,
                pillStyle: PillStyle.expressiveAlt,
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _buildLivePreview(bool desktop) {
    return Obx(() {
      final styleIdx = settings.cardStyle.clamp(0, 6);
      final config = settings.cardCustomization;
      final previewHeight = config.getCardHeight(styleIdx, desktop) + 15;
      final activeStyleName = _styleNameFromIndex(styleIdx);

      return _buildPreviewShell(
        activeStyleName: activeStyleName,
        child: SizedBox(
          height: previewHeight,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(left: 10, top: 5, bottom: 10),
            itemCount: _sampleCards.length,
            itemBuilder: (context, index) {
              final sample = _sampleCards[index];
              return MediaCardGate(
                cardStyleIndex: styleIdx,
                itemData: sample.data,
                tag: 'preview-card-$index',
                variant: sample.variant,
                type: sample.type,
              );
            },
          ),
        ),
      );
    });
  }

  Widget _buildStylesSection() {
    return Obx(() {
      final currentName = _styleNameFromIndex(settings.cardStyle);

      return AnymeXSectionBuilder(
        title: context.l10n.cardStyle,
        children: [
          AnymeXTile.pills<String>(
            icon: Iconsax.category,
            title: context.l10n.presetStyle,
            subtitle: context.l10n.chooseFrom5AuthenticBuiltIn,
            value: currentName,
            options: _styleOptions,
            onChanged: (selected) {
              settings.cardStyle = _indexFromStyleName(selected);
            },
            expand: false,
            wrap: true,
            pillStyle: PillStyle.expressiveAlt,
          ),
        ],
      );
    });
  }

  Widget _buildSizingSection() {
    return Obx(() {
      final config = settings.cardCustomization;

      return AnymeXSectionBuilder(
        title: context.l10n.sizingGeometry,
        children: [
          AnymeXTile.slider(
            icon: Iconsax.size,
            title: context.l10n.cardSize,
            subtitle: context.l10n.scaleCardsProportionallyWithoutDistortion,
            value: config.scale,
            min: 0.75,
            max: 1.35,
            divisions: 12,
            valueTransformer: (v) => '${(v * 100).toInt()}%',
            onChanged: (val) {
              _update((c) =>
                  c.copyWith(scale: double.parse(val.toStringAsFixed(2))));
            },
          ),
          AnymeXTile.toggle(
            icon: Iconsax.rotate_right,
            title: context.l10n.landscapeCards,
            subtitle: context.l10n.formatCardsIn169Widescreen,
            value: config.isLandscape,
            onChanged: (val) {
              _update((c) => c.copyWith(isLandscape: val));
            },
          ),
          if (!config.isLandscape)
            AnymeXTile.pills<String>(
              icon: Icons.aspect_ratio_rounded,
              title: context.l10n.aspectRatio,
              subtitle: context.l10n.selectPosterImageAspectRatio,
              value: config.aspectRatio,
              options: const ['2:3', '3:4', '1:1', '9:16'],
              onChanged: (val) {
                _update((c) => c.copyWith(aspectRatio: val));
              },
              expand: false,
              wrap: true,
              pillStyle: PillStyle.expressiveAlt,
            ),
        ],
      );
    });
  }

  Widget _buildDataSection() {
    return Obx(() {
      final config = settings.cardCustomization;
      final l10n = context.l10n;

      return AnymeXSectionBuilder(
        title: l10n.cardData,
        children: [
          AnymeXTile.pills<int>(
            icon: Iconsax.textalign_left,
            title: l10n.titleLines,
            subtitle: l10n.maximumNumberOfTitleLinesDisplayed,
            value: config.titleLines,
            options: const [1, 2, 3],
            optionLabelTransformer: (lines) => l10n.linesCount(lines),
            onChanged: (val) {
              _update((c) => c.copyWith(titleLines: val));
            },
            expand: false,
            wrap: true,
            pillStyle: PillStyle.expressiveAlt,
          ),
          AnymeXTile.pills<String>(
            icon: Iconsax.star,
            title: l10n.ratingPosition,
            subtitle: l10n.chooseWhereTheScoreBadgeAppearsOnCards,
            value: config.ratingPosition,
            options: const [
              'top_left',
              'top_right',
              'bottom_left',
              'bottom_right',
              'hidden',
            ],
            optionLabelTransformer: (pos) => switch (pos) {
              'top_left' => l10n.topLeft,
              'top_right' => l10n.topRight,
              'bottom_left' => l10n.bottomLeft,
              'bottom_right' => l10n.bottomRight,
              'hidden' => l10n.hidden,
              _ => pos,
            },
            onChanged: (val) {
              _update((c) => c.copyWith(ratingPosition: val));
            },
            expand: false,
            wrap: true,
            pillStyle: PillStyle.expressiveAlt,
          ),
        ],
      );
    });
  }
}
