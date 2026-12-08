import 'package:anymex/controllers/source/source_controller.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_border.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_search_bar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_pills.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'extension_test_controller.dart';

class ExtensionTestPage extends StatefulWidget {
  const ExtensionTestPage({super.key});

  @override
  State<ExtensionTestPage> createState() => _ExtensionTestPageState();
}

class _ExtensionTestPageState extends State<ExtensionTestPage> {
  late final ExtensionTestController controller;
  late final TextEditingController searchController;

  @override
  void initState() {
    super.initState();
    controller = Get.put(ExtensionTestController());
    searchController =
        TextEditingController(text: controller.searchQuery.value);
  }

  @override
  void dispose() {
    searchController.dispose();
    Get.delete<ExtensionTestController>();
    super.dispose();
  }

  List<Source> _installedExtensions(SourceController sourceController) {
    return switch (controller.extensionType.value) {
      ItemType.anime => sourceController.installedExtensions,
      ItemType.manga => sourceController.installedMangaExtensions,
      ItemType.novel => sourceController.installedNovelExtensions,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sourceController = Get.find<SourceController>();
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 88;

    return AnymeXScaffold(
      body: Stack(
        children: [
          Column(
            children: [
              NestedHeader(title: context.l10n.extensionTesting),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildExtensionTypeSection(),
                      const SizedBox(height: 14),
                      _buildTestTypeSection(colors),
                      const SizedBox(height: 16),
                      _buildSearchQuerySection(),
                      const SizedBox(height: 18),
                      _buildExtensionsSection(colors, sourceController),
                      const SizedBox(height: 20),
                      _buildTestResults(colors),
                    ],
                  ),
                ),
              ),
            ],
          ),
          _buildFloatingStartButton(colors),
        ],
      ),
    );
  }

  Widget _buildExtensionTypeSection() {
    const types = [ItemType.anime, ItemType.manga, ItemType.novel];
    const icons = [
      Icons.movie_creation_outlined,
      Icons.menu_book_outlined,
      Icons.auto_stories_outlined,
    ];
    final labels = [
      context.l10n.anime,
      context.l10n.manga,
      context.l10n.novel,
    ];

    return Obx(() {
      final selectedIndex =
          types.indexOf(controller.extensionType.value).clamp(0, 2);
      return AnymeXTabBar(
        selectTabs: labels,
        icons: icons,
        selectedIndex: selectedIndex,
        onTabSelected: (index) {
          controller.extensionType.value = types[index];
          controller.selectedExtensions.clear();
        },
      );
    });
  }

  Widget _buildTestTypeSection(ColorScheme colors) {
    final testModes = [
      (
        id: 'ping',
        label: context.l10n.pingLabel,
        icon: Icons.network_ping_rounded
      ),
      (id: 'basic', label: context.l10n.basicLabel, icon: Icons.speed_rounded),
      (id: 'full', label: 'Full', icon: Icons.fact_check_outlined),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnymeXText.semiBold(
          context.l10n.testType,
          size: 13,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        Obx(
          () => AnymeXPills(
            expandEqually: true,
            scrollPadding: EdgeInsets.zero,
            items: testModes
                .map(
                  (mode) => PillItem(
                    label: mode.label,
                    icon: mode.icon,
                    isSelected: controller.testType.value == mode.id,
                    onTap: () => controller.testType.value = mode.id,
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchQuerySection() {
    return AnymeXSearchBar(
      controller: searchController,
      hintText: context.l10n.enterSearchQuery,
      onChanged: (value) => controller.searchQuery.value = value,
      onClear: () => controller.searchQuery.value = '',
    );
  }

  Widget _buildExtensionsSection(
    ColorScheme colors,
    SourceController sourceController,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AnymeXText.bold(
              context.l10n.selectExtensions,
              size: 15,
              color: colors.onSurface,
            ),
            const Spacer(),
            Obx(() {
              final extensions = _installedExtensions(sourceController);
              if (extensions.isEmpty) return const SizedBox.shrink();
              final names =
                  extensions.map((s) => s.name).whereType<String>().toList();
              final allSelected =
                  names.length == controller.selectedExtensions.length &&
                      names.every(
                        (n) => controller.selectedExtensions.contains(n),
                      );
              return GestureDetector(
                onTap: () => controller.toggleSelectAll(names),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: colors.primary.opaque(0.16, iReallyMeanIt: true),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: AnymeXText.semiBold(
                    allSelected ? 'Deselect all' : 'Select all',
                    size: 12,
                    color: colors.primary,
                  ),
                ),
              );
            }),
          ],
        ),
        const SizedBox(height: 10),
        Obx(() {
          final extensions = _installedExtensions(sourceController);
          if (extensions.isEmpty) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color:
                    colors.surfaceContainer.opaque(0.42, iReallyMeanIt: true),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: AnymeXText.regular(
                  context.l10n.noExtensionsInstalled,
                  size: 13.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            );
          }

          return Column(
            children: [
              for (int i = 0; i < extensions.length; i++) ...[
                _buildExtensionTile(
                  extensions[i],
                  colors,
                  isFirst: i == 0,
                  isLast: i == extensions.length - 1,
                ),
                if (i < extensions.length - 1) const SizedBox(height: 2),
              ],
            ],
          );
        }),
      ],
    );
  }

  Widget _buildExtensionTile(
    Source source,
    ColorScheme colors, {
    required bool isFirst,
    required bool isLast,
  }) {
    return Obx(() {
      final isSelected = controller.selectedExtensions.contains(source.name);
      final radius = BorderRadius.vertical(
        top: Radius.circular(isFirst ? 18 : 4),
        bottom: Radius.circular(isLast ? 18 : 4),
      );

      return AnymeXTile(
        style: TileStyle.modern,
        borderRadius: radius,
        backgroundColor: isSelected
            ? colors.primary.opaque(0.14, iReallyMeanIt: true)
            : colors.surfaceContainer.opaque(0.5, iReallyMeanIt: true),
        leading: _buildExtensionIcon(source, colors),
        title: source.name ?? 'Unknown',
        subtitle: source.lang?.toUpperCase(),
        showChevron: false,
        onTap: () => controller.toggleExtension(source.name ?? '', !isSelected),
        trailing: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected
                ? colors.primary
                : colors.surfaceContainerHighest
                    .opaque(0.5, iReallyMeanIt: true),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : colors.outline.opaque(0.3, iReallyMeanIt: true),
              width: 1.5,
            ),
          ),
          child: isSelected
              ? Icon(Icons.check_rounded, size: 14, color: colors.onPrimary)
              : null,
        ),
      );
    });
  }

  Widget _buildExtensionIcon(Source source, ColorScheme colors) {
    if (source.iconUrl == null || source.iconUrl!.isEmpty) {
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: colors.primary.opaque(0.16, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.extension_rounded, color: colors.primary, size: 20),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: AnymeXImage(
        imageUrl: source.iconUrl!,
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        radius: 0,
      ),
    );
  }

  Widget _buildFloatingStartButton(ColorScheme colors) {
    final bottomInset = MediaQuery.paddingOf(context).bottom + 14;
    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomInset,
      child: Obx(() {
        final count = controller.selectedExtensions.length;
        final enabled = count > 0;
        final label = enabled
            ? '${context.l10n.startTest} ($count)'
            : context.l10n.startTest;

        return AnymeXBorder(
          radius: 50,
          child: Material(
            color: enabled ? colors.primary : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(50),
            child: InkWell(
              onTap: enabled ? () => controller.startTests() : null,
              borderRadius: BorderRadius.circular(50),
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      size: 20,
                      color:
                          enabled ? colors.onPrimary : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    AnymeXText.semiBold(
                      label,
                      size: 14,
                      color:
                          enabled ? colors.onPrimary : colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildTestResults(ColorScheme colors) {
    return Obx(() {
      if (controller.testResults.isEmpty) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          decoration: BoxDecoration(
            color: colors.surfaceContainer.opaque(0.42, iReallyMeanIt: true),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Icon(
                Icons.science_outlined,
                size: 40,
                color: colors.onSurfaceVariant.opaque(0.5, iReallyMeanIt: true),
              ),
              const SizedBox(height: 12),
              AnymeXText(
                context.l10n.noTestsRunning,
                size: 14,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXText.bold(
            context.l10n.testResults,
            size: 15,
            color: colors.onSurface,
          ),
          const SizedBox(height: 10),
          for (final result in controller.testResults)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: result,
            ),
        ],
      );
    });
  }
}
