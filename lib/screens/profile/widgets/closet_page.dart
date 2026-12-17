import 'package:anymex/database/comments/model/user_customization.dart';
import 'package:anymex/l10n/app_localizations.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/commentum_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_decorated_avatar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/linked_accounts_badges.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class _ClosetItem {
  final String id;
  final String type; // decoration, nameplate, effect, banner
  final String title;
  final String category;
  final String previewUrl;
  final String equipUrl;
  final int pointsRequired;

  const _ClosetItem({
    required this.id,
    required this.type,
    required this.title,
    required this.category,
    required this.previewUrl,
    required this.equipUrl,
    required this.pointsRequired,
  });
}

class ClosetPage extends StatefulWidget {
  const ClosetPage({super.key});

  static void push(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ClosetPage()),
    );
  }

  @override
  State<ClosetPage> createState() => _ClosetPageState();
}

class _ClosetPageState extends State<ClosetPage> {
  final CommentumService _commentumService = Get.find<CommentumService>();

  bool _loading = true;
  List<_ClosetItem> _allItems = [];
  List<String> _categories = ['All'];

  int _mainTab = 0; // 0 = Whitelist, 1 = Shop
  String _typeFilter = 'all'; // all, decoration, nameplate, effect, banner
  String _categoryFilter = 'All';
  bool _isGrid = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _commentumService.fetchCurrentUserPoints();
    final results = await Future.wait([
      CustomizationRepository.loadDecorations(),
      CustomizationRepository.loadNameplates(),
      CustomizationRepository.loadEffects(),
      CustomizationRepository.loadBanners(),
    ]);

    final List<_ClosetItem> items = [];
    for (final d in results[0] as List<AvatarDecorationItem>) {
      items.add(_ClosetItem(
        id: d.id,
        type: 'decoration',
        title: d.title,
        category: d.category,
        previewUrl: d.url,
        equipUrl: d.url,
        pointsRequired: d.pointsRequired,
      ));
    }
    for (final n in results[1] as List<CustomizationItem>) {
      items.add(_ClosetItem(
        id: n.id,
        type: 'nameplate',
        title: n.title,
        category: n.category,
        previewUrl: n.staticUrl ?? n.url,
        equipUrl: n.url,
        pointsRequired: n.pointsRequired,
      ));
    }
    for (final e in results[2] as List<CustomizationItem>) {
      items.add(_ClosetItem(
        id: e.id,
        type: 'effect',
        title: e.title,
        category: e.category,
        previewUrl: e.thumbnailUrl ?? e.url,
        equipUrl: e.url,
        pointsRequired: e.pointsRequired,
      ));
    }
    for (final b in results[3] as List<AnimeBannerItem>) {
      items.add(_ClosetItem(
        id: b.id,
        type: 'banner',
        title: b.title,
        category: b.series,
        previewUrl: b.banner,
        equipUrl: b.banner,
        pointsRequired: b.pointsRequired,
      ));
    }

    final cats = items
        .map((e) => e.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (mounted) {
      setState(() {
        _allItems = items;
        _categories = ['All', ...cats];
        _loading = false;
      });
    }
  }

  bool _isUnlocked(_ClosetItem item) {
    if (item.pointsRequired <= 0) return true;
    final role = _commentumService.currentUserRole.value;
    if (['owner', 'app_owner', 'super_admin', 'admin', 'moderator']
        .contains(role)) {
      return true;
    }
    return _commentumService.unlockedCustomizations.contains(item.id);
  }

  bool _isWishlisted(String id) {
    return _commentumService.wishlistCustomizations.contains(id);
  }

  List<_ClosetItem> get _visibleItems {
    final wishlistIds = _commentumService.wishlistCustomizations.toSet();
    final ownedIds = _commentumService.unlockedCustomizations.toSet();
    final showWhitelist = _mainTab == 0;
    return _allItems.where((item) {
      if (showWhitelist) {
        final inWishlist = wishlistIds.contains(item.id);
        final inOwned = ownedIds.contains(item.id);
        if (!inWishlist && !inOwned) return false;
      }
      if (_typeFilter != 'all' && item.type != _typeFilter) return false;
      if (_categoryFilter != 'All' && item.category != _categoryFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colors;
    final l10n = context.l10n;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: l10n.closet,
      headerAction: _buildHeaderControls(colorScheme, l10n),
      body: _loading
          ? const Center(child: ExpressiveLoadingIndicator())
          : Obx(() {
              _commentumService.wishlistCustomizations.length;
              _commentumService.unlockedCustomizations.length;
              final items = _visibleItems;
              return Builder(
                builder: (ctx) {
                  final topPad = AnymeXHeaderScope.of(ctx);
                  return Padding(
                    padding: EdgeInsets.only(top: topPad),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: AnymeXTabBar(
                            selectTabs: [l10n.wishlist, l10n.shop],
                            selectedIndex: _mainTab,
                            height: 44,
                            activeColor: colorScheme.primary,
                            activeTextColor: colorScheme.onPrimary,
                            inactiveTextColor: colorScheme.onSurfaceVariant,
                            onTabSelected: (index) {
                              setState(() => _mainTab = index);
                            },
                          ),
                        ),
                        _buildTypeTabs(colorScheme, l10n),
                        const SizedBox(height: 8),
                        Expanded(
                          child: items.isEmpty
                              ? Center(
                                  child: AnymeXText(
                                    l10n.noDataAvailable,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                )
                              : _isGrid
                                  ? _buildItemsGrid(items, colorScheme)
                                  : _buildItemsList(items, colorScheme),
                        ),
                      ],
                    ),
                  );
                },
              );
            }),
    );
  }

  Widget _buildHeaderControls(ColorScheme colorScheme, AppLocalizations l10n) {
    final isFiltered = _categoryFilter != 'All';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: _categoryFilter == 'All' ? l10n.allCategories : _categoryFilter,
          onPressed: _openCategoryPicker,
          icon: Icon(
            Icons.filter_list_rounded,
            color: isFiltered ? colorScheme.primary : colorScheme.onSurface,
            size: 20,
          ),
        ),
        IconButton(
          tooltip: _isGrid ? l10n.listLayout : l10n.gridLayout,
          onPressed: () => setState(() => _isGrid = !_isGrid),
          icon: Icon(
            _isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
            color: colorScheme.onSurface,
            size: 20,
          ),
        ),
      ],
    );
  }

  void _openCategoryPicker() {
    final l10n = context.l10n;
    final colorScheme = context.colors;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.outlineVariant.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnymeXText(l10n.allCategories,
                      size: 16,
                      variant: TextVariant.bold,
                      color: colorScheme.onSurface),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _categories.length,
                      itemBuilder: (context, index) {
                        final cat = _categories[index];
                        final selected = cat == _categoryFilter;
                        final label = cat == 'All' ? l10n.allCategories : cat;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: AnymeXText(
                            label,
                            size: 14,
                            variant:
                                selected ? TextVariant.bold : TextVariant.regular,
                            color: selected
                                ? colorScheme.primary
                                : colorScheme.onSurface,
                          ),
                          trailing: selected
                              ? Icon(Icons.check_rounded,
                                  color: colorScheme.primary)
                              : null,
                          onTap: () {
                            setState(() => _categoryFilter = cat);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypeTabs(ColorScheme colorScheme, AppLocalizations l10n) {
    final types = <MapEntry<String, String>>[
      MapEntry('all', l10n.allTypes),
      MapEntry('decoration', l10n.decorations),
      MapEntry('nameplate', l10n.nameplates),
      MapEntry('effect', l10n.effects),
      MapEntry('banner', l10n.banners),
    ];
    final selectedIndex = types.indexWhere((t) => t.key == _typeFilter);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnymeXTabBar(
        selectTabs: types.map((t) => t.value).toList(),
        selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
        height: 40,
        activeColor: colorScheme.primary,
        activeTextColor: colorScheme.onPrimary,
        inactiveTextColor: colorScheme.onSurfaceVariant,
        onTabSelected: (index) {
          setState(() => _typeFilter = types[index].key);
        },
      ),
    );
  }

  Widget _buildItemsGrid(List<_ClosetItem> items, ColorScheme colorScheme) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.78,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _buildItemCard(item, colorScheme);
      },
    );
  }

  Widget _buildItemsList(List<_ClosetItem> items, ColorScheme colorScheme) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _buildItemRow(item, colorScheme);
      },
    );
  }

  Widget _buildItemCard(_ClosetItem item, ColorScheme colorScheme) {
    final unlocked = _isUnlocked(item);
    final wishlisted = _isWishlisted(item.id);
    return GestureDetector(
      onTap: () => _openItemPopup(item),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withOpacity(0.08),
            width: 1.0,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: item.previewUrl.isNotEmpty
                          ? AnymeXImage(
                              imageUrl: item.previewUrl,
                              fit: BoxFit.contain,
                              radius: 6,
                            )
                          : Icon(Icons.image_outlined,
                              size: 20, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _toggleWishlist(item),
                      child: Icon(
                        wishlisted ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 20,
                        color: wishlisted
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
              child: AnymeXText(
                item.title,
                size: 10.5,
                variant: TextVariant.regular,
                color: colorScheme.onSurface,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            if (!unlocked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: AnymeXText(
                  '★ ${item.pointsRequired}',
                  size: 9,
                  variant: TextVariant.bold,
                  color: colorScheme.primary,
                ),
              )
            else
              const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget _buildItemRow(_ClosetItem item, ColorScheme colorScheme) {
    final unlocked = _isUnlocked(item);
    final wishlisted = _isWishlisted(item.id);
    return GestureDetector(
      onTap: () => _openItemPopup(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outline.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 56,
                height: 56,
                child: item.previewUrl.isNotEmpty
                    ? AnymeXImage(
                        imageUrl: item.previewUrl,
                        fit: BoxFit.cover,
                        radius: 8,
                      )
                    : Icon(Icons.image_outlined,
                        size: 20, color: colorScheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnymeXText(
                    item.title,
                    size: 13,
                    variant: TextVariant.semiBold,
                    color: colorScheme.onSurface,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  AnymeXText(
                    item.category,
                    size: 11,
                    color: colorScheme.onSurfaceVariant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (!unlocked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: AnymeXText(
                  '★ ${item.pointsRequired}',
                  size: 10,
                  variant: TextVariant.bold,
                  color: colorScheme.primary,
                ),
              ),
            IconButton(
              onPressed: () => _toggleWishlist(item),
              icon: Icon(
                wishlisted ? Icons.star_rounded : Icons.star_border_rounded,
                color: wishlisted ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
              tooltip: wishlisted
                  ? context.l10n.removeFromWhitelist
                  : context.l10n.addToWhitelist,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleWishlist(_ClosetItem item) async {
    final ok = await _commentumService.toggleCustomizationInWishlist(item.id);
    if (!mounted) return;
    if (!ok) snackBar(context.l10n.error);
    setState(() {});
  }

  void _openItemPopup(_ClosetItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ClosetItemPopup(
        item: item,
        service: _commentumService,
        onChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }
}

class _ClosetItemPopup extends StatefulWidget {
  final _ClosetItem item;
  final CommentumService service;
  final VoidCallback onChanged;

  const _ClosetItemPopup({
    required this.item,
    required this.service,
    required this.onChanged,
  });

  @override
  State<_ClosetItemPopup> createState() => _ClosetItemPopupState();
}

class _ClosetItemPopupState extends State<_ClosetItemPopup> {
  bool _working = false;

  bool get _wishlisted =>
      widget.service.wishlistCustomizations.contains(widget.item.id);

  bool get _unlocked {
    if (widget.item.pointsRequired <= 0) return true;
    final role = widget.service.currentUserRole.value;
    if (['owner', 'app_owner', 'super_admin', 'admin', 'moderator']
        .contains(role)) {
      return true;
    }
    return widget.service.unlockedCustomizations.contains(widget.item.id);
  }

  String _resolveNameplateImageUrl(String url) {
    if (url.endsWith('.webm')) {
      return url
          .replaceAll('asset.webm', 'static.png')
          .replaceAll('.webm', '.png');
    }
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colors;
    final l10n = context.l10n;
    final points = widget.service.currentUserPoints.value;
    final balance = points?.totalPoints ?? 0;
    final isInfinite = points?.isInfinite ?? false;
    final canAfford = isInfinite || balance >= widget.item.pointsRequired;
    final unlocked = _unlocked;
    final wishlisted = _wishlisted;

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnymeXText(
                          widget.item.title,
                          size: 16,
                          variant: TextVariant.bold,
                          color: colorScheme.onSurface,
                        ),
                        AnymeXText(
                          widget.item.category,
                          size: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded,
                        color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildProfilePreview(colorScheme),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _working
                    ? null
                    : () async {
                        setState(() => _working = true);
                        final ok = await widget.service
                            .toggleCustomizationInWishlist(widget.item.id);
                        if (!mounted) return;
                        setState(() => _working = false);
                        if (!ok) snackBar(l10n.error);
                        widget.onChanged();
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        wishlisted ? Icons.star_rounded : Icons.star_border_rounded,
                        color: wishlisted
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      AnymeXText(
                        wishlisted ? l10n.removeFromWhitelist : l10n.addToWhitelist,
                        size: 13,
                        variant: TextVariant.semiBold,
                        color: colorScheme.onSurface,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AnymeXText(l10n.cost,
                      size: 13, color: colorScheme.onSurfaceVariant),
                  AnymeXText('★ ${widget.item.pointsRequired}',
                      size: 13,
                      variant: TextVariant.bold,
                      color: colorScheme.primary),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AnymeXText(l10n.yourBalance,
                      size: 13, color: colorScheme.onSurfaceVariant),
                  AnymeXText(
                    isInfinite ? '∞' : '★ $balance',
                    size: 13,
                    variant: TextVariant.bold,
                    color: (canAfford || unlocked)
                        ? colorScheme.onSurface
                        : colorScheme.error,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Opacity(
                opacity: (!unlocked && !canAfford) ? 0.5 : 1,
                child: AnymeXButton(
                  width: double.infinity,
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  backgroundColor: colorScheme.primary,
                  onTap: (!unlocked && !canAfford) || _working
                      ? () {}
                      : () => _onPrimary(unlocked),
                  child: _working
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : AnymeXText(
                          unlocked ? l10n.equip : l10n.buy,
                          size: 14,
                          variant: TextVariant.bold,
                          color: colorScheme.onPrimary,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfilePreview(ColorScheme colorScheme) {
    final svc = widget.service;
    final item = widget.item;
    final userName = svc.currentUsername ?? 'User';
    final userAvatar = svc.currentUserAvatar;

    String? decorationUrl = svc.currentUserDecoration.value.isNotEmpty
        ? svc.currentUserDecoration.value
        : null;
    String? bannerUrl = svc.currentUserBanner.value.isNotEmpty
        ? svc.currentUserBanner.value
        : null;
    String? nameplateUrl = svc.currentUserNameplateTheme.value.isNotEmpty
        ? svc.currentUserNameplateTheme.value
        : null;
    String? effectUrl = svc.currentUserProfileEffect.value.isNotEmpty
        ? svc.currentUserProfileEffect.value
        : null;

    if (item.type == 'decoration') decorationUrl = item.equipUrl;
    if (item.type == 'banner') bannerUrl = item.equipUrl;
    if (item.type == 'nameplate') nameplateUrl = item.equipUrl;
    if (item.type == 'effect') effectUrl = item.equipUrl;

    return Container(
      height: 150,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: colorScheme.surfaceContainerHigh,
        border: Border.all(color: colorScheme.outline.withOpacity(0.12)),
        image: bannerUrl != null && bannerUrl.isNotEmpty
            ? DecorationImage(
                image: CachedNetworkImageProvider(bannerUrl),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colorScheme.scrim.withOpacity(0.25),
                  colorScheme.scrim.withOpacity(0.72),
                ],
              ),
            ),
          ),
          if (effectUrl != null && effectUrl.isNotEmpty)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Opacity(
                  opacity: 0.5,
                  child: CachedNetworkImage(
                    imageUrl: effectUrl,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            bottom: 16,
            right: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnymeXDecoratedAvatar(
                  avatarUrl: userAvatar,
                  decorationUrl: decorationUrl,
                  size: 56,
                  decorationScale: 1.25,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildUsernameWithNameplate(
                          userName, nameplateUrl, colorScheme),
                      const SizedBox(height: 4),
                      Obx(() {
                        final linked = svc.currentUserLinkedAccounts.value;
                        return LinkedAccountsBadges(
                          linkedAccounts: linked,
                          fontSize: 10,
                          interactive: false,
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: AnymeXText(
                item.type.toUpperCase(),
                size: 9,
                variant: TextVariant.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsernameWithNameplate(
      String userName, String? nameplateUrl, ColorScheme colorScheme) {
    if (nameplateUrl != null && nameplateUrl.isNotEmpty) {
      final imgUrl = _resolveNameplateImageUrl(nameplateUrl);
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          image: DecorationImage(
            image: CachedNetworkImageProvider(imgUrl),
            fit: BoxFit.cover,
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          color: Colors.black.withOpacity(0.35),
          child: AnymeXText(
            userName,
            variant: TextVariant.bold,
            size: 15,
            color: Colors.white,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return AnymeXText(
      userName,
      variant: TextVariant.bold,
      size: 16,
      color: Colors.white,
      style: const TextStyle(
        shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Future<void> _onPrimary(bool unlocked) async {
    setState(() => _working = true);
    final item = widget.item;
    final svc = widget.service;

    if (!unlocked) {
      final res = await svc.unlockCustomization(item.id);
      if (mounted) {
        setState(() => _working = false);
        if (res['success'] != true) {
          snackBar(res['error']?.toString() ?? context.l10n.error);
        } else {
          snackBar(context.l10n.purchased);
          widget.onChanged();
        }
      }
      return;
    }

    bool ok = false;
    if (item.type == 'decoration') {
      ok = await svc.updateCustomizations(avatarDecoration: item.equipUrl);
    } else if (item.type == 'nameplate') {
      ok = await svc.updateCustomizations(nameplateTheme: item.equipUrl);
    } else if (item.type == 'effect') {
      ok = await svc.updateCustomizations(profileEffectUrl: item.equipUrl);
    } else if (item.type == 'banner') {
      ok = await svc.updateCustomizations(bannerUrl: item.equipUrl);
    }

    if (mounted) {
      setState(() => _working = false);
      if (ok) {
        snackBar(context.l10n.customizationsSavedAndApplied);
        Navigator.pop(context);
      } else {
        snackBar(context.l10n.failedToUpdateCustomizations);
      }
      widget.onChanged();
    }
  }
}
