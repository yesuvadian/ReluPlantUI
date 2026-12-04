// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import 'nav_module.dart';

/// The static map from module code to route and icon (Appendix B). Unknown codes are ignored so a new add-on
/// does not break an older app version.
class ModuleEntry {
  const ModuleEntry(this.route, this.icon);
  final String route;
  final IconData icon;
}

abstract final class ModuleCatalog {
  static const _orgDashboard = ModuleEntry('/org/dashboard', Icons.dashboard_outlined);

  static const Map<String, ModuleEntry> entries = {
    'SUPER_ADMIN_DASHBOARD': ModuleEntry('/admin/dashboard', Icons.dashboard_outlined),
    'ORGANIZATIONS': ModuleEntry('/admin/organizations', Icons.business_outlined),
    'USERS': ModuleEntry('/admin/users', Icons.people_outline),
    'DEVICE_CATALOG': ModuleEntry('/admin/device-types', Icons.category_outlined),
    'DEVICES': ModuleEntry('/admin/devices', Icons.memory_outlined),
    'RULES': ModuleEntry('/admin/rules', Icons.rule_outlined),
    'NOTIFICATION_SETUP': ModuleEntry('/admin/notifications', Icons.notifications_active_outlined),
    'PLATFORM_HEALTH': ModuleEntry('/admin/health', Icons.monitor_heart_outlined),
    'AUDIT': ModuleEntry('/admin/audit', Icons.fact_check_outlined),
    'ORG_ADMIN_DASHBOARD': _orgDashboard,
    'OPERATOR_DASHBOARD': _orgDashboard,
    'MAINTENANCE_DASHBOARD': _orgDashboard,
    'VIEWER_DASHBOARD': _orgDashboard,
    'ORG_DEVICES': ModuleEntry('/org/equipment', Icons.precision_manufacturing_outlined),
    'ORG_ALERTS': ModuleEntry('/org/alerts', Icons.warning_amber_outlined),
    'ORG_HEALTH': ModuleEntry('/org/health', Icons.favorite_border),
    'ORG_MAINTENANCE': ModuleEntry('/org/maintenance', Icons.build_outlined),
    'ORG_REPORTS': ModuleEntry('/org/reports', Icons.bar_chart_outlined),
    'ORG_USERS': ModuleEntry('/org/users', Icons.group_outlined),
    'INBOX': ModuleEntry('/inbox', Icons.notifications_outlined),
    'PROFILE': ModuleEntry('/profile', Icons.person_outline),
  };

  /// Distinct routes the app knows (the four organization dashboards share one).
  static Set<String> get routes => entries.values.map((e) => e.route).toSet();

  static ModuleEntry? of(String code) => entries[code];

  /// Menu items for the signed-in user: known modules only, in the order the backend sent them.
  static List<NavItem> menu(List<NavModule> modules) => [
        for (final m in modules)
          if (m.isMenu && entries[m.code] != null)
            NavItem(
              code: m.code,
              // Role dashboards are named after the role ("Org Admin Dashboard"); the menu says "Dashboard" as in the mock-ups.
              label: m.isDashboard ? 'Dashboard' : m.name,
              title: m.name,
              route: entries[m.code]!.route,
              icon: entries[m.code]!.icon,
            ),
      ];

  /// The module list as route paths the user may open (menu or not).
  static Set<String> allowedRoutes(List<NavModule> modules) => {
        for (final m in modules)
          if (entries[m.code] != null) entries[m.code]!.route,
      };
}

/// One entry of the sidebar, rail, bottom bar or drawer.
class NavItem {
  const NavItem({required this.code, required this.label, required this.title, required this.route, required this.icon});
  final String code;

  /// Short text for the menu.
  final String label;

  /// Full name for the page header.
  final String title;
  final String route;
  final IconData icon;
}
