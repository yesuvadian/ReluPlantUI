// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';

/// Live integration: the menu and landing page come from the real API's sign-in response, not from fixtures.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<GlobalKey> signIn(WidgetTester tester, String email) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), livePassword);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    return key;
  }

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('LIVE-INT-10 Super Admin: platform shell built from the live sign-in response', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, 'dev.author@demo.local');
    expect(find.text('/admin/dashboard'), findsOneWidget);
    for (final code in ['ORGANIZATIONS', 'USERS', 'DEVICES', 'RULES', 'PLATFORM_HEALTH', 'AUDIT']) {
      expect(find.byKey(Key('nav-$code')), findsOneWidget, reason: code);
    }
    expect(find.byKey(const Key('nav-ORG_ALERTS')), findsNothing);
    await shot(tester, key, 'live-int-10-admin-desktop');

    await tester.tap(find.byKey(const Key('nav-ORGANIZATIONS')));
    await tester.pumpAndSettle();
    expect(find.text('/admin/organizations'), findsOneWidget);
    await shot(tester, key, 'live-int-10-admin-organizations');
  });

  testWidgets('LIVE-INT-11 Org Admin: organization shell built from the live sign-in response', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, 'dev.orgadmin@demo.local');
    expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the organization dashboard is showing');
    for (final code in ['ORG_DEVICES', 'ORG_ALERTS', 'ORG_MAINTENANCE', 'ORG_REPORTS', 'ORG_USERS']) {
      expect(find.byKey(Key('nav-$code')), findsOneWidget, reason: code);
    }
    expect(find.byKey(const Key('nav-ORGANIZATIONS')), findsNothing);
    await shot(tester, key, 'live-int-11-org-desktop');
  });

  testWidgets('LIVE-INT-12 Org Admin on a phone: bottom bar and More drawer', (tester) async {
    size(tester, const Size(390, 844));
    final key = await signIn(tester, 'dev.orgadmin@demo.local');
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await shot(tester, key, 'live-int-12-org-phone');
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer-ORG_USERS')), findsOneWidget);
    await shot(tester, key, 'live-int-12-org-phone-more');
  });

  testWidgets('LIVE-INT-13 Org Admin on a tablet: navigation rail', (tester) async {
    size(tester, const Size(800, 1000));
    final key = await signIn(tester, 'dev.orgadmin@demo.local');
    expect(find.byKey(const Key('rail')), findsOneWidget);
    await shot(tester, key, 'live-int-13-org-tablet');
  });

  testWidgets('LIVE-INT-14 sign out from the shell returns to sign-in', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, 'dev.orgadmin@demo.local');
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byKey(const Key('sidebar')), findsNothing);
    await shot(tester, key, 'live-int-14-signed-out');
  });
}
