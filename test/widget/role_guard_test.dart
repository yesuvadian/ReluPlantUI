// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:relu_plant/app/navigation/role_info.dart';
import 'package:relu_plant/app/session/session_controller.dart';

import '../support/fixtures.dart';
import '../support/shell_harness.dart';

void main() {
  group('Role switcher and guards (mock)', () {
    testWidgets('a single-role user has no role switcher', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop, roles: rolesOf(orgRolesJson.cast()));
      expect(find.byKey(const Key('role-switcher')), findsNothing);
    });

    testWidgets('a two-role user sees the switcher listing both roles with the active one checked', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop, roles: rolesOf(twoRolesJson.cast()));
      await tester.tap(find.byKey(const Key('role-switcher')));
      await tester.pumpAndSettle();
      expect(find.text('Org Admin'), findsOneWidget);
      expect(find.text('Maintenance Engineer'), findsOneWidget);
      final checked = tester.widgetList<CheckedPopupMenuItem<RoleInfo>>(find.byType(CheckedPopupMenuItem<RoleInfo>)).where((i) => i.checked);
      expect(checked.length, 1);
    });

    testWidgets('choosing another role moves to that role\'s dashboard without changing privileges', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop, roles: rolesOf(twoRolesJson.cast()), privileges: orgPrivileges);
      await tester.tap(find.byKey(const Key('role-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('role-MAINTENANCE_ENGINEER')));
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
      expect(c.read(sessionProvider).activeRole, 'MAINTENANCE_ENGINEER');
      expect(c.read(sessionProvider).privileges, orgPrivileges);
      // MAINTENANCE_DASHBOARD shares the organization dashboard route.
      expect(find.byKey(const Key('filter-refresh')), findsOneWidget);
    });

    testWidgets('the role switcher is available on a phone too', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, roles: rolesOf(twoRolesJson.cast()));
      expect(find.byKey(const Key('role-switcher')), findsOneWidget);
    });

    testWidgets('SECURITY: a deep link to a module the user does not have shows access denied', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      GoRouter.of(tester.element(find.byKey(const Key('sidebar')))).go('/admin/rules');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('access-denied')), findsOneWidget);
      expect(find.text('/admin/rules'), findsNothing);
    });

    testWidgets('an unknown route shows the not-found page', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      GoRouter.of(tester.element(find.byKey(const Key('sidebar')))).go('/no/such/page');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sidebar')), findsNothing);
    });

    testWidgets('SECURITY: signing out while on a deep link returns to sign-in and a deep link cannot bypass it', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      final router = GoRouter.of(tester.element(find.byKey(const Key('sidebar'))));
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      router.go('/org/alerts');
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget, reason: 'signed out users cannot open a module by URL');
      expect(find.byKey(const Key('sidebar')), findsNothing);
    });

    testWidgets('a refresh that removes a module takes it out of the menu', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop);
      expect(find.byKey(const Key('nav-ORG_USERS')), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
      c.read(sessionProvider.notifier).tokensRefreshed(
          accessToken: 'n', refreshToken: 'r2', expiresInSeconds: 900, modules: orgModules.where((m) => m.code != 'ORG_USERS').toList());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nav-ORG_USERS')), findsNothing);
      expect(find.byKey(const Key('nav-ORG_ALERTS')), findsOneWidget);
    });
  });
}
