// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../app/navigation/module_catalog.dart';
import '../tokens/app_breakpoints.dart';
import '../tokens/app_dimensions.dart';
import 'components/app_header.dart';
import 'components/desktop_sidebar.dart';

/// Picks the navigation from the available width (section 4): bottom bar and drawer under 600, rail from 600,
/// sidebar from 1024, expanded workspace from 1440. Phones show at most five bottom-bar items; the rest go to the drawer.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.items,
    required this.selectedRoute,
    required this.onSelect,
    required this.title,
    required this.userLabel,
    required this.onSignOut,
    required this.body,
    this.contextLabel,
    this.headerActions = const [],
    this.unreadByRoute = const {},
    this.productLabel = 'Boiler Connect',
  });

  final List<NavItem> items;
  final String selectedRoute;
  final ValueChanged<NavItem> onSelect;
  final String title;
  final String userLabel;
  final String? contextLabel;
  final String productLabel;
  final List<Widget> headerActions;

  /// Count shown as a badge on a navigation item (the inbox).
  final Map<String, int> unreadByRoute;
  final VoidCallback onSignOut;
  final Widget body;

  static Widget _badged(Widget icon, int? count) => count == null || count <= 0
      ? icon
      : Badge(label: Text(count > 99 ? '99+' : '$count'), child: icon);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final screen = ScreenClass.of(constraints.maxWidth);
      final maxWidth = screen == ScreenClass.wide ? AppDimensions.wideContentMaxWidth : AppDimensions.contentMaxWidth;
      final content = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: body),
      );
      final selectedIndex = items.indexWhere((i) => i.route == selectedRoute);

      if (screen.usesSidebar) {
        return Scaffold(
          body: Row(children: [
            DesktopSidebar(items: items, selectedRoute: selectedRoute, onSelect: onSelect, title: productLabel, badges: unreadByRoute),
            Expanded(
              child: Column(children: [
                AppHeader(title: title, userLabel: userLabel, contextLabel: contextLabel, onSignOut: onSignOut, actions: headerActions),
                Expanded(child: content),
              ]),
            ),
          ]),
        );
      }

      if (screen.usesRail) {
        return Scaffold(
          body: Row(children: [
            if (items.length >= 2) ...[
            NavigationRail(
              key: const Key('rail'),
              extended: false,
              labelType: NavigationRailLabelType.all,
              selectedIndex: selectedIndex < 0 ? null : selectedIndex,
              onDestinationSelected: (i) => onSelect(items[i]),
              destinations: [
                for (final i in items) NavigationRailDestination(icon: _badged(Icon(i.icon), unreadByRoute[i.route]), label: Text(i.label)),
              ],
            ),
            const VerticalDivider(width: 1),
            ],
            Expanded(
              child: Column(children: [
                AppHeader(title: title, userLabel: userLabel, contextLabel: contextLabel, onSignOut: onSignOut, actions: headerActions),
                Expanded(child: content),
              ]),
            ),
          ]),
        );
      }

      // Mobile: home plus the next three modules in the bar, the rest under "More" (the drawer).
      final overflow = items.length > AppDimensions.bottomBarMax;
      final barItems = overflow ? items.take(AppDimensions.bottomBarMax - 1).toList() : items;
      final drawerItems = overflow ? items.skip(AppDimensions.bottomBarMax - 1).toList() : <NavItem>[];
      final barIndex = barItems.indexWhere((i) => i.route == selectedRoute);
      final scaffoldKey = GlobalKey<ScaffoldState>();
      return Scaffold(
        key: scaffoldKey,
        drawer: Drawer(
          key: const Key('drawer'),
          child: SafeArea(
            child: ListView(children: [
              for (final i in drawerItems)
                ListTile(
                  key: Key('drawer-${i.code}'),
                  leading: Icon(i.icon),
                  title: Text(i.label),
                  selected: i.route == selectedRoute,
                  onTap: () {
                    Navigator.of(context).pop();
                    onSelect(i);
                  },
                ),
            ]),
          ),
        ),
        body: SafeArea(
          child: Column(children: [
            AppHeader(title: title, userLabel: userLabel, contextLabel: contextLabel, onSignOut: onSignOut, actions: headerActions),
            Expanded(child: content),
          ]),
        ),
        // Flutter requires at least two destinations; a user with a single module gets no bar.
        bottomNavigationBar: (barItems.length + (overflow ? 1 : 0)) < 2
            ? null
            : NavigationBar(
          key: const Key('bottom-bar'),
          selectedIndex: barIndex < 0 ? 0 : barIndex,
          onDestinationSelected: (index) {
            if (index < barItems.length) {
              onSelect(barItems[index]);
            } else {
              scaffoldKey.currentState?.openDrawer();
            }
          },
          destinations: [
            for (final i in barItems) NavigationDestination(icon: _badged(Icon(i.icon), unreadByRoute[i.route]), label: i.label),
            if (overflow) const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
          ],
        ),
      );
    });
  }
}
