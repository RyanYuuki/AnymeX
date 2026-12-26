import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/utils/language.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/source_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

import 'ExtensionItem.dart';

String normalizeExtensionRepoUrl(String? raw) {
  if (raw == null) return '';
  return raw.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
}

String? resolveSourceRepoUrl(
  Source source,
  Map<String, ({String norm, String raw})> repoLookup,
) {
  final direct = source.repo?.trim() ?? '';
  if (direct.isNotEmpty) return direct;
  final id = source.id?.trim() ?? '';
  if (id.isNotEmpty) {
    final byId = repoLookup['id:$id'];
    if (byId != null) return byId.raw;
  }
  final sig =
      'sig:${(source.name ?? '').toLowerCase()}_${(source.lang ?? '').toLowerCase()}_${(source.managerId ?? '').toLowerCase()}';
  return repoLookup[sig]?.raw;
}

String formatExtensionRepoCreator(String repoUrl) {
  final trimmed = repoUrl.trim();
  if (trimmed.isEmpty) return '';
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return trimmed;
  final host = uri.host.toLowerCase();
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if ((host == 'raw.githubusercontent.com' ||
          host == 'github.com' ||
          host == 'gitlab.com' ||
          host == 'codeberg.org' ||
          host == 'gitea.com') &&
      segments.isNotEmpty) {
    return '@${segments.first}';
  }
  if (host == 'cdn.jsdelivr.net' &&
      segments.length >= 2 &&
      segments.first == 'gh') {
    return '@${segments[1]}';
  }
  if (host.endsWith('.github.io')) {
    return '@${host.split('.').first}';
  }
  return host.replaceFirst(RegExp(r'^www\.'), '');
}

class ExtensionList extends StatefulWidget {
  final bool installed;
  final ItemType itemType;
  final String query;
  final String selectedLanguage;
  final String selectedSourceType;
  final String selectedRepo;
  final bool showRecommended;
  final bool isTabScreen;

  const ExtensionList({
    required this.installed,
    required this.query,
    required this.itemType,
    required this.selectedLanguage,
    required this.selectedSourceType,
    this.selectedRepo = 'all',
    this.showRecommended = true,
    this.isTabScreen = false,
    super.key,
  });

  @override
  State<ExtensionList> createState() => _ExtensionListState();
}

class _ExtensionListState extends State<ExtensionList>
    with AutomaticKeepAliveClientMixin {
  final _controller = ScrollController();
  Worker? _installedSyncWorker;
  List<String> _localOrderIds = const <String>[];
  List<String>? _pendingCommitOrderIds;
  bool _commitScheduled = false;

  @override
  bool get wantKeepAlive => true;

  RxList<Source> _getInstalledList() {
    return switch (widget.itemType) {
      ItemType.manga => sourceController.installedMangaExtensions,
      ItemType.anime => sourceController.installedExtensions,
      ItemType.novel => sourceController.installedNovelExtensions,
    };
  }

  RxList<Source> _getAvailableList() {
    return switch (widget.itemType) {
      ItemType.manga => sourceController.availableMangaExtensions,
      ItemType.anime => sourceController.availableExtensions,
      ItemType.novel => sourceController.availableNovelExtensions,
    };
  }

  @override
  void initState() {
    super.initState();

    _localOrderIds = sourceController.getExtensionOrder(widget.itemType);

    _installedSyncWorker = ever(_getInstalledList(), (_) {
      _syncLocalOrderAfterFrame();
    });
  }

  @override
  void dispose() {
    _installedSyncWorker?.dispose();
    _controller.dispose();
    super.dispose();
  }

  List<Source> _computeRecommended(
    List<Source> available,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    const extens = ['anymex'];
    const preferredLangs = {'en', 'all', 'multi'};

    final recommended = available.where((element) {
      final name = element.name?.toLowerCase() ?? '';
      final lang = element.lang?.toLowerCase() ?? '';
      return extens.any((ext) => name.contains(ext)) &&
          preferredLangs.contains(lang);
    }).toList();

    return _filterData(recommended, repoLookup: repoLookup);
  }

  Future<void> _refreshData() async {
    await sourceController.fetchRepos();
  }

  List<Source> _buildNotInstalledEntries(
    List<Source> installed,
    List<Source> available,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    final installedIds =
        installed.map((e) => '${e.name}_${e.lang}_${e.extensionType}').toSet();

    final notInstalled = available.where((source) {
      final key = '${source.name}_${source.lang}_${source.extensionType}';
      return !installedIds.contains(key);
    }).toList(growable: false);

    return _filterData(notInstalled, repoLookup: repoLookup);
  }

  Map<String, ({String norm, String raw})> _buildAvailableRepoLookup(
      List<Source> available) {
    final lookup = <String, ({String norm, String raw})>{};
    for (final s in available) {
      final raw = s.repo?.trim() ?? '';
      final norm = normalizeExtensionRepoUrl(raw);
      if (norm.isEmpty) continue;
      final entry = (norm: norm, raw: raw);
      final id = s.id?.trim() ?? '';
      if (id.isNotEmpty) {
        lookup.putIfAbsent('id:$id', () => entry);
      }
      final sig =
          'sig:${(s.name ?? '').toLowerCase()}_${(s.lang ?? '').toLowerCase()}_${(s.managerId ?? '').toLowerCase()}';
      lookup.putIfAbsent(sig, () => entry);
    }
    return lookup;
  }

  bool _matchesRepo(
    Source source,
    String normalizedSelectedRepo,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    final resolved = resolveSourceRepoUrl(source, repoLookup);
    if (resolved == null || resolved.isEmpty) return false;
    return normalizeExtensionRepoUrl(resolved) == normalizedSelectedRepo;
  }

  List<Source> _filterData(
    List<Source> data, {
    Map<String, ({String norm, String raw})> repoLookup = const {},
  }) {
    if (data.isEmpty) return data;

    final lang = widget.selectedLanguage;
    final sourceType = widget.selectedSourceType;
    final selectedRepoNorm = widget.selectedRepo == 'all'
        ? ''
        : normalizeExtensionRepoUrl(widget.selectedRepo);
    final query = widget.query.toLowerCase();
    final hasLangFilter = lang != 'all';
    final hasSourceFilter = sourceType != 'all';
    final hasRepoFilter = selectedRepoNorm.isNotEmpty;
    final hasQuery = query.isNotEmpty;

    if (!hasLangFilter && !hasQuery && !hasSourceFilter && !hasRepoFilter) {
      return data;
    }

    final targetLang = hasLangFilter ? completeLanguageCode(lang) : '';

    return data.where((element) {
      if (hasLangFilter) {
        final rawLang = element.lang?.trim().toLowerCase() ?? '';
        final codeFromName = completeLanguageCode(rawLang).toLowerCase();
        final matchesAsCode = rawLang == targetLang;
        final matchesAsName = codeFromName == targetLang;
        if (!matchesAsCode && !matchesAsName) {
          return false;
        }
      }
      if (hasSourceFilter && !_matchesSourceType(element, sourceType)) {
        return false;
      }
      if (hasRepoFilter &&
          !_matchesRepo(element, selectedRepoNorm, repoLookup)) {
        return false;
      }
      if (hasQuery && !(element.name?.toLowerCase() ?? '').contains(query)) {
        return false;
      }
      return true;
    }).toList();
  }

  bool _matchesSourceType(Source source, String type) {
    if (type == 'all') return true;
    final lower = type.toLowerCase();
    if (source.managerId != null && source.managerId!.isNotEmpty) {
      final sMid = source.managerId!.toLowerCase();
      if (sMid == lower || sMid.contains(lower) || lower.contains(sMid)) {
        return true;
      }
    }
    final name = sourceTypeName(source).toLowerCase();
    if (name == lower || name.contains(lower) || lower.contains(name)) {
      return true;
    }
    return source.runtimeType.toString().toLowerCase().contains(lower);
  }

  String _idFor(Source source) => source.id?.toString() ?? '';

  List<Source> _applyOrder(List<Source> sources) {
    if (sources.isEmpty) return sources;
    final order = _localOrderIds;
    if (order.isEmpty) return sources;

    final orderIndex = <String, int>{};
    for (var i = 0; i < order.length; i++) {
      orderIndex[order[i]] = i;
    }

    final sorted = List<Source>.from(sources);
    sorted.sort((a, b) {
      final aIdx = orderIndex[_idFor(a)] ?? order.length;
      final bIdx = orderIndex[_idFor(b)] ?? order.length;
      return aIdx.compareTo(bIdx);
    });
    return sorted;
  }

  void _syncLocalOrderAfterFrame() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final installed = _getInstalledList().toList(growable: false);
      final installedIds = installed.map(_idFor).where((e) => e.isNotEmpty);
      final installedIdSet = installedIds.toSet();

      final currentLocal = _localOrderIds;
      if (currentLocal.isEmpty) {
        setState(() {
          _localOrderIds = installed
              .map(_idFor)
              .where((e) => e.isNotEmpty)
              .toList(growable: false);
        });
        return;
      }

      final reconciled = <String>[];
      for (final id in currentLocal) {
        if (id.isNotEmpty && installedIdSet.contains(id)) {
          reconciled.add(id);
        }
      }
      for (final id in installedIds) {
        if (!reconciled.contains(id)) {
          reconciled.add(id);
        }
      }

      if (reconciled.length == currentLocal.length &&
          _listEquals(reconciled, currentLocal)) {
        return;
      }

      setState(() {
        _localOrderIds = List.unmodifiable(reconciled);
      });
    });
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _scheduleCommitOrder(List<String> orderIds) {
    _pendingCommitOrderIds = List.unmodifiable(orderIds);
    if (_commitScheduled) return;
    _commitScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _commitScheduled = false;
      if (!mounted) return;

      final ids = _pendingCommitOrderIds;
      _pendingCommitOrderIds = null;
      if (ids == null) return;

      // Avoid mutating reactive lists during the reorder/layout phase.
      // Commit the order after the current frame settles.
      if (SchedulerBinding.instance.schedulerPhase ==
              SchedulerPhase.persistentCallbacks ||
          SchedulerBinding.instance.schedulerPhase ==
              SchedulerPhase.midFrameMicrotasks) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          sourceController.saveExtensionOrder(widget.itemType, ids);
        });
        return;
      }

      sourceController.saveExtensionOrder(widget.itemType, ids);
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    final allInstalled = _getInstalledList().toList(growable: false);
    final availableSources = _getAvailableList().toList(growable: false);
    final repoLookup = _buildAvailableRepoLookup(availableSources);
    final visible =
        _applyOrder(_filterData(allInstalled, repoLookup: repoLookup));

    if (oldIndex < 0 || oldIndex >= visible.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex > visible.length) return;

    final reorderedVisible = List<Source>.from(visible);
    final item = reorderedVisible.removeAt(oldIndex);
    reorderedVisible.insert(newIndex, item);

    final visibleIds =
        reorderedVisible.map(_idFor).where((e) => e.isNotEmpty).toList();

    final allIds = allInstalled.map(_idFor).where((e) => e.isNotEmpty).toSet();
    final prior =
        _localOrderIds.isNotEmpty ? _localOrderIds : allInstalled.map(_idFor);

    final merged = <String>[];
    for (final id in visibleIds) {
      if (allIds.contains(id) && !merged.contains(id)) merged.add(id);
    }
    for (final id in prior) {
      if (allIds.contains(id) && !merged.contains(id)) merged.add(id);
    }
    for (final id in allInstalled.map(_idFor)) {
      if (allIds.contains(id) && !merged.contains(id)) merged.add(id);
    }

    setState(() {
      _localOrderIds = List.unmodifiable(merged);
    });
    _scheduleCommitOrder(merged);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final bottomScrollPadding = (isDesktop || !widget.isTabScreen)
        ? 60.0
        : (MediaQuery.paddingOf(context).bottom + 105.0);

    return RefreshIndicator(
      onRefresh: _refreshData,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Obx(() {
          final installedSources = _getInstalledList().toList(growable: false);
          final availableSources = _getAvailableList().toList(growable: false);
          final repoLookup = _buildAvailableRepoLookup(availableSources);

          final installed = widget.installed
              ? _applyOrder(
                  _filterData(installedSources, repoLookup: repoLookup))
              : const <Source>[];
          final updates = widget.installed
              ? _filterData(
                  installedSources
                      .where((source) =>
                          sourceController.extensionHasUpdate(source))
                      .toList(growable: false),
                  repoLookup: repoLookup,
                )
              : const <Source>[];
          final notInstalled = widget.installed
              ? const <Source>[]
              : _buildNotInstalledEntries(
                  installedSources, availableSources, repoLookup);
          final recommended = !widget.installed && widget.showRecommended
              ? _computeRecommended(availableSources, repoLookup)
              : const <Source>[];

          final isEmpty = widget.installed
              ? installed.isEmpty && updates.isEmpty
              : notInstalled.isEmpty &&
                  (!widget.showRecommended || recommended.isEmpty);

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: widget.installed
                ? _buildInstalledView(installed, updates, repoLookup)
                : CustomScrollView(
                    controller: _controller,
                    slivers: [
                      if (widget.showRecommended && recommended.isNotEmpty)
                        _buildSection('Recommended', recommended, repoLookup),
                      if (!widget.installed && notInstalled.isNotEmpty)
                        _buildGroupedSection(notInstalled, repoLookup),
                      if (isEmpty)
                        SliverToBoxAdapter(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20.0),
                              child: AnymeXText(
                                context.l10n.noExtensionsFound,
                                style:
                                    const TextStyle(fontSize: 16, color: Colors.grey),
                              ),
                            ),
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: SizedBox(height: bottomScrollPadding),
                      ),
                    ],
                  ),
          );
        }),
      ),
    );
  }

  Widget _buildInstalledView(
    List<Source> installed,
    List<Source> updates,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final bottomScrollPadding = (isDesktop || !widget.isTabScreen)
        ? 60.0
        : (MediaQuery.paddingOf(context).bottom + 105.0);
    final hasUpdates = updates.isNotEmpty;
    final hasInstalled = installed.isNotEmpty;

    if (!hasUpdates && !hasInstalled) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: AnymeXText(
            context.l10n.noExtensionsFound,
            style: const TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ),
      );
    }

    return CustomScrollView(
      controller: _controller,
      slivers: [
        if (hasUpdates) _buildUpdateSection(updates, repoLookup),
        if (hasInstalled) ...[
          SliverToBoxAdapter(child: _buildInstalledHeader()),
          SliverReorderableList(
            itemCount: installed.length,
            onReorder: _onReorder,
            proxyDecorator: _proxyDecorator,
            itemBuilder: (context, index) {
              final source = installed[index];
              return _buildDraggableExtensionTile(
                key: ValueKey(source.uniqueId),
                index: index,
                source: source,
                repoLookup: repoLookup,
                isFirst: index == 0,
                isLast: index == installed.length - 1,
              );
            },
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: bottomScrollPadding),
        ),
      ],
    );
  }

  Widget _buildInstalledHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: AnymeXText(
        context.l10n.holdAndDragAnyItemTo,
        style: TextStyle(
          fontSize: 11,
          color: Colors.grey.withValues(alpha: 0.55),
          fontStyle: FontStyle.italic,
          fontFamily: 'Linotte',
        ),
      ),
    );
  }

  Widget _buildDraggableExtensionTile({
    required Key key,
    required int index,
    required Source source,
    required Map<String, ({String norm, String raw})> repoLookup,
    required bool isFirst,
    required bool isLast,
  }) {
    return _CustomReorderableDelayedDragStartListener(
      key: key,
      index: index,
      delay: const Duration(milliseconds: 300),
      child: ExtensionListTileWidget(
        source: source,
        mediaType: widget.itemType,
        resolvedRepoUrl: resolveSourceRepoUrl(source, repoLookup),
        isFirst: isFirst,
        isLast: isLast,
      ),
    );
  }

  Widget _proxyDecorator(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final scale = 1.02 + animation.value * 0.01;
        return Transform.scale(
          scale: scale,
          child: Material(
            elevation: 8 * animation.value,
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  Widget _buildSection(
    String? title,
    List<Source> entries,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0 && title != null) {
            return _buildSectionHeader(title);
          }
          final itemIndex = title != null ? index - 1 : index;
          if (itemIndex < 0 || itemIndex >= entries.length) {
            return const SizedBox.shrink();
          }
          final source = entries[itemIndex];
          return ExtensionListTileWidget(
            key: ValueKey('recommended_${source.uniqueId}'),
            source: source,
            mediaType: widget.itemType,
            resolvedRepoUrl: resolveSourceRepoUrl(source, repoLookup),
            isFirst: itemIndex == 0,
            isLast: itemIndex == entries.length - 1,
          );
        },
        childCount: entries.length + (title != null ? 1 : 0),
      ),
    );
  }

  Widget _buildUpdateSection(
    List<Source> updates,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0) {
            return _buildSectionHeader(
              'Updates Pending',
              trailing: InkWell(
                onTap: () => _updateAllExtensions(updates),
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: context.colors.tertiary,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: AnymeXText(context.l10n.updateAll,
                      size: 12,
                      variant: TextVariant.semiBold,
                      color: context.colors.onTertiary,
                    )),
              ),
            );
          }
          final itemIndex = index - 1;
          final source = updates[itemIndex];
          return ExtensionListTileWidget(
            key: ValueKey('update_${source.uniqueId}'),
            source: source,
            mediaType: widget.itemType,
            resolvedRepoUrl: resolveSourceRepoUrl(source, repoLookup),
            isFirst: itemIndex == 0,
            isLast: itemIndex == updates.length - 1,
          );
        },
        childCount: updates.length + 1,
      ),
    );
  }

  Widget _buildGroupedSection(
    List<Source> entries,
    Map<String, ({String norm, String raw})> repoLookup,
  ) {
    final grouped = <String, List<Source>>{};
    for (final source in entries) {
      final lang = completeLanguageName(source.lang?.toLowerCase() ?? '');
      grouped.putIfAbsent(lang, () => []).add(source);
    }

    final sortedKeys = grouped.keys.toList()..sort();

    final items = <_ListItem>[];
    for (final key in sortedKeys) {
      items.add(_ListItem.header(key));
      final sources = grouped[key]!
        ..sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
      for (int i = 0; i < sources.length; i++) {
        items.add(_ListItem.source(
          sources[i],
          isFirst: i == 0,
          isLast: i == sources.length - 1,
        ));
      }
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final item = items[index];
          if (item.isHeader) {
            return _buildSectionHeader(item.headerTitle!);
          }
          return ExtensionListTileWidget(
            key: ValueKey(item.source!.uniqueId),
            source: item.source!,
            mediaType: widget.itemType,
            resolvedRepoUrl: resolveSourceRepoUrl(item.source!, repoLookup),
            isFirst: item.isFirst,
            isLast: item.isLast,
          );
        },
        childCount: items.length,
      ),
    );
  }

  Widget _buildSectionHeader(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AnymeXText(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Future<void> _updateAllExtensions(List<Source> updateEntries) async {
    if (updateEntries.isEmpty) return;
    try {
      final futures = updateEntries.map((source) async {
        final id = source.id?.toString();
        if (id != null) {
          sourceController.updatingSourceIds.add(id);
        }
        try {
          final manager = getSourceManager(source);
          await manager.updateSource(source);
          await sourceController.refreshSourceState(source);
        } catch (e) {
          debugPrint('Error updating extension ${source.name}: $e');
        } finally {
          if (id != null) {
            sourceController.updatingSourceIds.remove(id);
          }
        }
      });
      await Future.wait(futures);
    } catch (e) {
      debugPrint('Error updating extensions: $e');
    }
  }
}

class _CustomReorderableDelayedDragStartListener
    extends ReorderableDragStartListener {
  final Duration delay;

  const _CustomReorderableDelayedDragStartListener({
    super.key,
    required super.child,
    required super.index,
    required this.delay,
  });

  @override
  MultiDragGestureRecognizer createRecognizer() {
    return DelayedMultiDragGestureRecognizer(
      delay: delay,
      debugOwner: this,
    );
  }
}

class _ListItem {
  final bool isHeader;
  final String? headerTitle;
  final Source? source;
  final bool isFirst;
  final bool isLast;

  _ListItem.header(this.headerTitle)
      : isHeader = true,
        source = null,
        isFirst = false,
        isLast = false;
  _ListItem.source(
    this.source, {
    this.isFirst = true,
    this.isLast = true,
  })  : isHeader = false,
        headerTitle = null;
}
