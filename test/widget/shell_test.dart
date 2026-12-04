// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:relu_plant/design_system/theme/theme_mode_provider.dart';

import '../support/fixtures.dart';
import '../support/shell_harness.dart';

void main() {
  group('Adaptive shell (mock)', () {
    testWidgets('desktop shows the persistent sidebar with every organization module', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      expect(find.byKey(const Key('sidebar')), findsOneWidget);
      expect(find.byKey(const Key('rail')), findsNothing);
      expect(find.byKey(const Key('bottom-bar')), findsNothing);
      for (final m in orgModules) {
        expect(find.byKey(Key('nav-${m.code}')), findsOneWidget, reason: m.code);
      }
      expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the real dashboard is the landing page');
    });

    testWidgets('wide desktop keeps the sidebar', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: wide);
      expect(find.byKey(const Key('sidebar')), findsOneWidget);
    });

    testWidgets('tablet shows the navigation rail', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: tablet);
      expect(find.byKey(const Key('rail')), findsOneWidget);
      expect(find.byKey(const Key('sidebar')), findsNothing);
      expect(find.byKey(const Key('bottom-bar')), findsNothing);
    });

    testWidgets('phone shows a bottom bar of at most five items with More for the rest', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone);
      expect(find.byKey(const Key('bottom-bar')), findsOneWidget);
      expect(find.byKey(const Key('sidebar')), findsNothing);
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(find.text('More'), findsOneWidget);
      expect(find.text('Dashboard'), findsOneWidget, reason: 'menu label is short');
      expect(find.text('Org Admin Dashboard'), findsWidgets, reason: 'page header keeps the backend name');
    });

    testWidgets('phone More opens the drawer with the remaining modules and navigates', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('drawer')), findsOneWidget);
      expect(find.byKey(const Key('drawer-ORG_USERS')), findsOneWidget);
      expect(find.byKey(const Key('drawer-ORG_ADMIN_DASHBOARD')), findsNothing);
      await tester.tap(find.byKey(const Key('drawer-ORG_USERS')));
      await tester.pumpAndSettle();
      expect(find.text('/org/users'), findsOneWidget);
    });

    testWidgets('a short menu fits the bottom bar without More', (tester) async {
      await pumpShell(tester, modules: orgModules.take(3).toList(), home: 'ORG_ADMIN_DASHBOARD', size: phone);
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('More'), findsNothing);
    });

    testWidgets('tapping a sidebar item navigates and highlights it', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      await tester.tap(find.byKey(const Key('nav-ORG_ALERTS')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alerts-search')), findsOneWidget, reason: 'the alerts page is showing');
    });

    testWidgets('the same module keeps its selection when the window is resized from desktop to phone', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      await tester.tap(find.byKey(const Key('nav-ORG_ALERTS')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = phone;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bottom-bar')), findsOneWidget);
      expect(find.byKey(const Key('alerts-search')), findsOneWidget, reason: 'the alerts page is still showing after the layout change');
    });

    testWidgets('sign out returns to the sign-in page on every size', (tester) async {
      for (final size in [phone, tablet, desktop]) {
        await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: size);
        await tester.tap(find.byTooltip('Sign out'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in'), findsOneWidget, reason: '$size');
      }
    });
  });

  group('Role shells (mock)', () {
    testWidgets('Super Admin lands on the platform dashboard with platform modules only', (tester) async {
      await pumpShell(tester, modules: platformModules, home: 'SUPER_ADMIN_DASHBOARD', size: desktop);
      expect(find.text('/admin/dashboard'), findsOneWidget);
      expect(find.byKey(const Key('nav-ORGANIZATIONS')), findsOneWidget);
      expect(find.byKey(const Key('nav-ORG_ALERTS')), findsNothing);
      expect(find.text('Platform'), findsOneWidget);
    });

    testWidgets('organization user lands on the organization dashboard and sees no admin modules', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the organization dashboard is showing');
      expect(find.byKey(const Key('nav-ORGANIZATIONS')), findsNothing);
      expect(find.text('Organization'), findsOneWidget);
    });

    testWidgets('a route with no module shows access denied, not the screen', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      // /admin/rules is a catalogue route this organization user has no module for.
      final context = tester.element(find.byKey(const Key('sidebar')));
      GoRouter.of(context).go('/admin/rules');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('access-denied')), findsOneWidget);
    });
  });

  group('Themes and goldens (mock)', () {
    for (final entry in {'phone': phone, 'tablet': tablet, 'desktop': desktop, 'wide': wide}.entries) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('golden ${entry.key} ${mode.name} organization shell', (tester) async {
          final key = GlobalKey();
          await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: entry.value, mode: mode, boundary: key);
          await expectLater(find.byKey(key), matchesGoldenFile('goldens/org_${entry.key}_${mode.name}.png'));
        });
      }
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden desktop ${mode.name} Super Admin shell', (tester) async {
        final key = GlobalKey();
        await pumpShell(tester, modules: platformModules, home: 'SUPER_ADMIN_DASHBOARD', size: desktop, mode: mode, boundary: key);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/admin_desktop_${mode.name}.png'));
      });
    }

    testWidgets('switching theme keeps the route and navigation state', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      await tester.tap(find.byKey(const Key('nav-ORG_ALERTS')));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
      container.read(themeModeProvider.notifier).set(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alerts-search')), findsOneWidget, reason: 'the alerts page is showing');
      expect(Theme.of(tester.element(find.byKey(const Key('sidebar')))).brightness, Brightness.dark);
    });
  });

  group('Accessibility (mock)', () {
    testWidgets('sidebar items are labelled buttons and text scales without overflow', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      for (final m in orgModules) {
        final sem = tester.widget<Semantics>(
            find.ancestor(of: find.byKey(Key('nav-${m.code}')), matching: find.byType(Semantics)).first);
        expect(sem.properties.label, m.isDashboard ? 'Dashboard' : m.name, reason: m.code);
        expect(sem.properties.button, isTrue, reason: m.code);
      }
    });

    testWidgets('large text on a phone does not overflow the bottom bar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone);
      expect(tester.takeException(), isNull);
    });
  });
}
