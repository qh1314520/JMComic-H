import 'package:material_ui/material_ui.dart';

class AppTabItem {
  const AppTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.showBadge = false,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool showBadge;
}

abstract final class AppTabBar {
  static const items = <AppTabItem>[
    AppTabItem(
      label: '首页',
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
    ),
    AppTabItem(
      label: '分类',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
    ),
    AppTabItem(
      label: '书架',
      icon: Icons.bookmark_outline_rounded,
      activeIcon: Icons.bookmark_rounded,
    ),
    AppTabItem(
      label: '我的',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];
}
