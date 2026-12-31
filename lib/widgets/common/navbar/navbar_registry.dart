import 'package:flutter/material.dart';

class NavItem {
  final IconData selectedIcon;
  final IconData unselectedIcon;
  final String label;
  final double? iconSize;
  final Function(int n) onTap;
  final Widget? altIcon;
  final List<NavItem>? subItems;
  final bool isSelected;
  final Widget? subWidget;
  final bool collapsibleSubWidget;

  const NavItem({
    required this.selectedIcon,
    required this.unselectedIcon,
    required this.label,
    this.iconSize,
    this.altIcon,
    required this.onTap,
    this.subItems,
    this.isSelected = false,
    this.subWidget,
    this.collapsibleSubWidget = false,
  });
}

class NavBarCollapseController extends ChangeNotifier {
  bool _isCollapsed = false;

  bool get isCollapsed => _isCollapsed;

  void collapse() {
    if (_isCollapsed) return;
    _isCollapsed = true;
    notifyListeners();
  }

  void expand() {
    if (!_isCollapsed) return;
    _isCollapsed = false;
    notifyListeners();
  }

  void toggle() {
    _isCollapsed = !_isCollapsed;
    notifyListeners();
  }
}

class NavBarProps {
  final List<NavItem> items;
  final int currentIndex;
  final bool isDesktop;
  final EdgeInsets? margin;
  final BorderRadius? borderRadius;
  final NavBarCollapseController? collapseController;

  const NavBarProps({
    required this.items,
    required this.currentIndex,
    required this.isDesktop,
    this.margin,
    this.borderRadius,
    this.collapseController,
  });
}

abstract class NavBarStyleDef {
  String get id;
  String get displayName;
  String get description;

  Widget buildNavBar(BuildContext context, NavBarProps props);
}

class NavBarRegistry {
  static final List<NavBarStyleDef> _styles = [];

  static void register(NavBarStyleDef style) {
    if (!_styles.any((s) => s.id == style.id)) {
      _styles.add(style);
    }
  }

  static List<NavBarStyleDef> get all => List.unmodifiable(_styles);

  static NavBarStyleDef getById(String id) {
    return _styles.firstWhere(
      (s) => s.id == id,
      orElse: () => _styles.first,
    );
  }

  static NavBarStyleDef getByIndex(int index) {
    if (_styles.isEmpty) {
      throw StateError('No navbar styles registered in NavBarRegistry');
    }
    final safeIndex = index.clamp(0, _styles.length - 1);
    return _styles[safeIndex];
  }

  static Widget buildByIndex({
    required BuildContext context,
    required int index,
    required NavBarProps props,
  }) {
    return getByIndex(index).buildNavBar(context, props);
  }
}
