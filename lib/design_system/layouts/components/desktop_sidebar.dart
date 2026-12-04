// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../../app/navigation/module_catalog.dart';
import '../../tokens/app_colors.dart';
import '../../tokens/app_dimensions.dart';

/// Persistent navy sidebar for widths of 1024 and above (mock-ups: Dashboard, Equipment, Alerts ...).
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.items,
    required this.selectedRoute,
    required this.onSelect,
    required this.title,
    this.collapsed = false,
    this.badges = const {},
  });

  final List<NavItem> items;
  final String selectedRoute;
  final ValueChanged<NavItem> onSelect;
  final String title;
  final bool collapsed;

  /// Route -> count, shown as a small badge.
  final Map<String, int> badges;

  @override
  Widget build(BuildContext context) {
    final width = collapsed ? AppDimensions.sidebarCollapsed : AppDimensions.sidebarExpanded;
    return Container(
      key: const Key('sidebar'),
      width: width,
      color: AppColors.navigation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: AppDimensions.headerHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: collapsed
                ? const Icon(Icons.factory_outlined, color: AppColors.onNavigation)
                : Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.onNavigation, fontWeight: FontWeight.w600, fontSize: 16)),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final item in items)
                  _SidebarTile(
                    item: item,
                    selected: item.route == selectedRoute,
                    collapsed: collapsed,
                    badge: badges[item.route],
                    onTap: () => onSelect(item),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({required this.item, required this.selected, required this.collapsed, required this.onTap, this.badge});

  final NavItem item;
  final bool selected;
  final bool collapsed;
  final int? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.onNavigation : AppColors.onNavigation.withValues(alpha: 0.82);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Semantics(
        button: true,
        selected: selected,
        // The label is explicit so the collapsed (icon only) sidebar is still announced.
        label: item.label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppDimensions.radius - 2),
          child: InkWell(
            key: Key('nav-${item.code}'),
            borderRadius: BorderRadius.circular(AppDimensions.radius - 2),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  badge == null || badge! <= 0 ? Icon(item.icon, color: color, size: 22) : Badge(key: Key('badge-${item.code}'), label: Text(badge! > 99 ? '99+' : '$badge'), child: Icon(item.icon, color: color, size: 22)),
                  if (!collapsed) ...[
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: color, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
