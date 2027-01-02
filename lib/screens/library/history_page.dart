import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/screens/library/editor/list_editor.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_spring_transition.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:iconsax/iconsax.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:anymex/widgets/common/scroll_aware_app_bar.dart';
import 'package:anymex/widgets/header/header.dart';
import 'package:anymex/screens/library/widgets/history_model.dart';
import 'package:anymex/screens/settings/widgets/history_card_gate.dart';
import 'package:anymex/screens/settings/widgets/history_card_selector.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/controllers/media_mode_controller.dart';
import 'package:anymex/utils/function.dart';

enum HistoryDateFilter {
  all,
  today,
  week,
  month,
  older;

  String get label => switch (this) {
        HistoryDateFilter.all => 'All',
        HistoryDateFilter.today => 'Today',
        HistoryDateFilter.week => '7 days ago',
        HistoryDateFilter.month => '30 days ago',
        HistoryDateFilter.older => 'Older',
      };

  IconData get icon => switch (this) {
        HistoryDateFilter.all => Icons.all_inclusive_rounded,
        HistoryDateFilter.today => Icons.today_rounded,
        HistoryDateFilter.week => Icons.date_range_rounded,
        HistoryDateFilter.month => Icons.calendar_month_rounded,
        HistoryDateFilter.older => Icons.history_rounded,
      };
}

class HistorySearchController extends GetxController {
  final isSearchActive = false.obs;
  final searchQuery = ''.obs;
  final dateFilter = HistoryDateFilter.all.obs;
  final searchController = TextEditingController();

  void toggleSearch() {
    isSearchActive.value = !isSearchActive.value;
    if (!isSearchActive.value) {
      searchQuery.value = '';
      searchController.clear();
    }
  }

  void search(String val) {
    searchQuery.value = val;
  }

  void setDateFilter(HistoryDateFilter filter) {
    dateFilter.value = filter;
  }

  @override
  void onClose() {
    searchController.dispose();
    super.onClose();
  }
}

class AnymeXHistoryPage extends StatefulWidget {
  const AnymeXHistoryPage({super.key});

  @override
  State<AnymeXHistoryPage> createState() => _AnymeXHistoryPageState();
}

class _AnymeXHistoryPageState extends State<AnymeXHistoryPage> {
  final _storage = Get.find<OfflineStorageController>();
  final _scrollController = ScrollController();
  final _isAppBarVisibleExternally = ValueNotifier<bool>(true);
  late final MediaModeController _mediaModeController;
  late final HistorySearchController _searchController;
  late Worker _mediaModeWorker;

  @override
  void initState() {
    super.initState();
    _mediaModeController = Get.put(MediaModeController());
    _searchController = Get.put(HistorySearchController());

    _mediaModeWorker = ever(_mediaModeController.rxMode, (_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  @override
  void dispose() {
    _mediaModeWorker.dispose();
    _scrollController.dispose();
    _isAppBarVisibleExternally.dispose();
    super.dispose();
  }

  void _deleteItem(OfflineMedia item, ItemType type) {
    AnymeXDialog(
      title: context.l10n.removeFromHistory,
      contentWidget: AnymeXText(
        context.l10n.confirmRemoveFromHistory(item.name ?? ''),
        size: 14,
      ),
      onConfirm: () async {
        await _storage.clearMediaHistory(
          item.mediaId ?? '',
          mediaType: type,
        );
      },
    ).show(context);
  }

  bool _matchesDateFilter(
    OfflineMedia item,
    ItemType type,
    HistoryDateFilter filter,
  ) {
    if (filter == HistoryDateFilter.all) return true;
    final ts = (type == ItemType.manga || type == ItemType.novel)
        ? (item.currentChapter?.lastReadTime ?? 0)
        : (item.currentEpisode?.lastWatchedTime ?? 0);
    if (ts <= 0) return filter == HistoryDateFilter.older;

    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final diffDays = now.difference(dt).inDays;

    return switch (filter) {
      HistoryDateFilter.all => true,
      HistoryDateFilter.today => !dt.isBefore(startOfToday),
      HistoryDateFilter.week => diffDays < 7,
      HistoryDateFilter.month => diffDays < 30,
      HistoryDateFilter.older => diffDays >= 30,
    };
  }

  Widget _buildSettingsButton(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: () => navigate(
        () => CustomListsEditor(type: _mediaModeController.mode),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color:
              colors.surfaceContainerHighest.opaque(0.3, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colors.onSurface.opaque(0.08, iReallyMeanIt: true),
            width: 0.5,
          ),
        ),
        child: Icon(
          Iconsax.setting,
          size: 16,
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildFilterPills(BuildContext context) {
    final active = _searchController.dateFilter.value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 6),
      child: Row(
        children: [
          _buildSettingsButton(context),
          const SizedBox(width: 8),
          Expanded(
            child: AnymeXPills(
              scrollPadding: EdgeInsets.zero,
              items: HistoryDateFilter.values
                  .map(
                    (filter) => PillItem(
                      icon: filter.icon,
                      label: filter.label,
                      isSelected: active == filter,
                      onTap: () => _searchController.setDateFilter(filter),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    const appBarHeight = kToolbarHeight + 20;
    final topOffset = statusBarHeight + appBarHeight + (isDesktop ? 62.0 : 58.0);
    final double bottomPadding =
        isDesktop ? 20.0 : (MediaQuery.paddingOf(context).bottom + 120.0);
    final settingsController = Get.find<Settings>();

    return AnymeXScaffold(
      body: Stack(
        children: [
          Obx(() {
            final items = _mediaModeController.currentHistory;
            final currentType = _mediaModeController.mode;
            final query = _searchController.searchQuery.value;
            final activeFilter = _searchController.dateFilter.value;
            final filtered = items.where((e) {
              final name = e.name?.toLowerCase() ?? '';
              return name.contains(query.toLowerCase()) &&
                  _matchesDateFilter(e, currentType, activeFilter);
            }).toList();

            if (filtered.isEmpty) {
              return CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(height: topOffset),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            IconlyLight.activity,
                            size: 64,
                            color: theme.colorScheme.onSurface.opaque(0.2, iReallyMeanIt: true),
                          ),
                          const SizedBox(height: 16),
                          AnymeXText(
                            query.isNotEmpty
                                ? 'No search results'
                                : context.l10n.noHistoryFound,
                            size: 16,
                            variant: TextVariant.semiBold,
                            color: theme.colorScheme.onSurface.opaque(0.4, iReallyMeanIt: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }

            return CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(height: topOffset),
                ),
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: isDesktop
                          ? getResponsiveCrossAxisVal(
                              MediaQuery.sizeOf(context).width - 120,
                              itemWidth: 400,
                            )
                          : 1,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      mainAxisExtent: getHistoryCardHeight(
                        HistoryCardStyle.values[settingsController
                            .historyCardStyle
                            .clamp(0, HistoryCardStyle.values.length - 1)],
                        context,
                      ),
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = filtered[index];
                        return AnymeXSpringTransition(
                          enabled: index < 8,
                          duration: Duration(milliseconds: 350 + (index * 50).clamp(0, 250)),
                          child: GestureDetector(
                            onLongPress: () => _deleteItem(item, currentType),
                            child: HistoryCardGate(
                              data: HistoryModel.fromOfflineMedia(item, currentType),
                              cardStyle: HistoryCardStyle.values[
                                  settingsController.historyCardStyle.clamp(
                                      0, HistoryCardStyle.values.length - 1)],
                            ),
                          ),
                        );
                      },
                      childCount: filtered.length,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomPadding + 60),
                ),
              ],
            );
          }),
          CustomAnimatedAppBar(
            isVisible: _isAppBarVisibleExternally,
            scrollController: _scrollController,
            headerContent: Obx(
              () => Header(
                title: context.l10n.history,
                subtitle: context.l10n.yourWatchReadHistory,
                isSearchActive: _searchController.isSearchActive.value,
                searchBar: HeaderSearchBar(
                  controller: _searchController.searchController,
                  onChanged: _searchController.search,
                  onClose: _searchController.toggleSearch,
                  hintText: context.l10n.searchInHistory,
                ),
                actions: [
                  HeaderActionButton(
                    icon: IconlyLight.search,
                    onTap: _searchController.toggleSearch,
                  ),
                ],
                bottom: _buildFilterPills(context),
              ),
            ),
            visibleStatusBarStyle: SystemUiOverlayStyle(
              statusBarIconBrightness:
                  Theme.of(context).brightness == Brightness.light
                      ? Brightness.dark
                      : Brightness.light,
              statusBarBrightness: Theme.of(context).brightness,
              statusBarColor: Colors.transparent,
            ),
            hiddenStatusBarStyle: SystemUiOverlayStyle(
              statusBarIconBrightness:
                  Theme.of(context).brightness == Brightness.light
                      ? Brightness.dark
                      : Brightness.light,
              statusBarBrightness: Theme.of(context).brightness,
              statusBarColor: Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}
