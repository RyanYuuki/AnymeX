import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:ui';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/services/navigation/app_nav_history.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:anymex/widgets/helper/platform_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class AnymeXHeader extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget? bottom;
  final bool disablePrefix;
  final bool enableSearch;
  final TextEditingController? searchController;
  final ValueChanged<String>? onSearchChanged;
  final ValueChanged<String>? onSearchSubmitted;
  final VoidCallback? onSearchClear;
  final String? searchHint;

  const AnymeXHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.bottom,
    this.disablePrefix = false,
    this.enableSearch = false,
    this.searchController,
    this.onSearchChanged,
    this.onSearchSubmitted,
    this.onSearchClear,
    this.searchHint,
  });

  @override
  State<AnymeXHeader> createState() => AnymeXHeaderState();
}

class AnymeXHeaderState extends State<AnymeXHeader> {
  bool _isSearching = false;

  bool get isSearching => _isSearching;

  bool onScrollNotification(ScrollNotification notification) {
    return false;
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        widget.searchController?.clear();
        widget.onSearchClear?.call();
      }
    });
  }

  Widget _buildPill(
    BuildContext context, {
    required Widget child,
    EdgeInsetsGeometry? padding,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(30.multiplyRadius());

    final pillContent = Container(
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer
            .withValues(alpha: isDark ? 0.55 : 0.80),
        borderRadius: radius,
        border: Border.all(
          color: theme.colorScheme.onSurface
              .withValues(alpha: isDark ? 0.08 : 0.12),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.08 : 0.05),
            blurRadius: 24,
            spreadRadius: 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );

    Widget content = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: pillContent,
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: content,
        ),
      );
    }

    return content;
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final h = isDesktop ? 24.0 : 16.0;

    final mainRow = AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child:
          _isSearching ? _buildSearchRow(context) : _buildSplitRow(context),
    );

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: h),
              child: mainRow,
            ),
            if (widget.bottom != null) ...[
              const SizedBox(height: 8),
              widget.bottom!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSplitRow(BuildContext context) {
    final theme = Theme.of(context);
    final canPop = !widget.disablePrefix &&
        (ModalRoute.of(context)?.canPop == true) &&
        !(ModalRoute.of(context)?.isFirst ?? true);

    final hasActions = widget.action != null || widget.enableSearch;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxHeaderWidth = screenWidth * 0.5;

    final textPainter = TextPainter(
      text: TextSpan(
        text: widget.title,
        style: const TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.bold,
          fontFamily: 'Linotte',
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();

    final isLongTitle = textPainter.size.width > maxHeaderWidth;

    final isDark = theme.brightness == Brightness.dark;
    final settings = Get.isRegistered<Settings>() ? Get.find<Settings>() : null;

    Widget buildLeadingAndTitle(bool backOutside) {
      final shapeKind = getTileIconShapeKind(settings?.tileIconShape ?? 23);

      Widget buildShapedBackButton({
        required double size,
        required Color color,
      }) {
        final icon = Icon(
          Icons.arrow_back_ios_rounded,
          color: theme.colorScheme.onSurface,
          size: 16,
        );
        return GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          behavior: HitTestBehavior.opaque,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: shapeKind != null
                ? M3EShapeContainer(
                    kind: shapeKind,
                    width: size,
                    height: size,
                    color: color,
                    child: Center(child: icon),
                  )
                : Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: Center(child: icon),
                  ),
          ),
        );
      }

      if (canPop && backOutside) {
        final backColor = theme.colorScheme.surfaceContainer
            .withValues(alpha: isDark ? 0.65 : 0.85);
        return Flexible(
          fit: FlexFit.loose,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              buildShapedBackButton(size: 48, color: backColor),
              ValueListenableBuilder<bool>(
                valueListenable: AppNavHistory.instance.canGoForward,
                builder: (context, canForward, _) {
                  if (!canForward) return const SizedBox.shrink();
                  final fwdIcon = Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: theme.colorScheme.onSurface,
                    size: 16,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: GestureDetector(
                      onTap: () => AppNavHistory.instance.goForward(),
                      behavior: HitTestBehavior.opaque,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: shapeKind != null
                            ? M3EShapeContainer(
                                kind: shapeKind,
                                width: 48,
                                height: 48,
                                color: backColor,
                                child: Center(child: fwdIcon),
                              )
                            : Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: backColor,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(child: fwdIcon),
                              ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Flexible(
                fit: FlexFit.loose,
                child: _buildPill(
                  context,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxHeaderWidth,
                        ),
                        child: AnymeXText(
                          widget.title,
                          variant: TextVariant.bold,
                          size: 16.0,
                          color: theme.colorScheme.onSurface,
                          maxLines: 1,
                          autoResize: true,
                          isMarquee: isLongTitle,
                        ),
                      ),
                      if (widget.subtitle != null &&
                          widget.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        AnymeXText(
                          widget.subtitle!,
                          variant: TextVariant.regular,
                          size: 11,
                          color: theme.colorScheme.onSurface.opaque(0.6),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Flexible(
        fit: FlexFit.loose,
        child: _buildPill(
          context,
          onTap: canPop ? () => Navigator.of(context).pop() : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (canPop) ...[
                buildShapedBackButton(
                  size: 40,
                  color: theme.colorScheme.surfaceContainerHighest
                      .opaque(0.3, iReallyMeanIt: true),
                ),
                SizedBox(
                    width: getResponsiveSize(context,
                        mobileSize: 4, desktopSize: 10)),
              ],
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: maxHeaderWidth,
                      ),
                      child: AnymeXText(
                        widget.title,
                        variant: TextVariant.bold,
                        size: 16.0,
                        color: theme.colorScheme.onSurface,
                        maxLines: 1,
                        autoResize: true,
                        isMarquee: isLongTitle,
                      ),
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      AnymeXText(widget.subtitle!,
                        variant: TextVariant.regular,
                        size: 11,
                        color: theme.colorScheme.onSurface.opaque(0.6),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              6.width()
            ],
          ),
        ),
      );
    }

    return Row(
      key: const ValueKey('split'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        settings != null
            ? Obx(() => buildLeadingAndTitle(settings.nestedHeaderBackOutside))
            : buildLeadingAndTitle(false),
        if (hasActions) ...[
          const SizedBox(width: 8),
          Flexible(
            fit: FlexFit.loose,
            child: _buildPill(
              context,
              padding: const EdgeInsets.all(4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.enableSearch)
                      IconButton(
                        onPressed: _toggleSearch,
                        icon: Icon(
                          IconlyLight.search,
                          color: theme.colorScheme.primary,
                          size: 20,
                        ),
                      ),
                    if (widget.action != null) widget.action!,
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSearchRow(BuildContext context) {
    final theme = Theme.of(context);

    return _buildPill(
      context,
      child: Row(
        key: const ValueKey('search'),
        children: [
          IconButton(
            onPressed: _toggleSearch,
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: theme.colorScheme.primary,
              size: 18,
            ),
            style: IconButton.styleFrom(
              backgroundColor: theme.colorScheme.surfaceContainerHighest
                  .opaque(0.4, iReallyMeanIt: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: widget.searchController,
              onChanged: widget.onSearchChanged,
              onSubmitted: widget.onSearchSubmitted,
              autofocus: true,
              style: TextStyle(
                fontSize: 14,
                fontFamily: 'Linotte',
                color: theme.colorScheme.onSurface,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.transparent,
                hintText: widget.searchHint ?? context.l10n.searchEllipsis,
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSurface.opaque(0.45),
                  fontSize: 13.5,
                  fontFamily: 'Linotte',
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          if (widget.searchController != null &&
              widget.searchController!.text.isNotEmpty)
            IconButton(
              onPressed: () {
                widget.searchController?.clear();
                widget.onSearchChanged?.call('');
              },
              icon: Icon(
                Icons.cancel_rounded,
                color: theme.colorScheme.onSurface.opaque(0.4),
                size: 18,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
        ],
      ),
    );
  }
}
