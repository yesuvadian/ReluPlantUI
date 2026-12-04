// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/app_harness.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';

/// Mock integration: sign in through the real UI, then check the shell at phone, tablet and desktop widths.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async => server = await MockApiServer.start());
  tearDown(() => server.stop());

  Future<GlobalKey> signIn(WidgetTester tester, String email) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    return key;
  }

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('MOCK-INT-10 organization admin sees the sidebar on desktop and the organization dashboard', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, MockApiServer.orgEmail);
    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the organization dashboard is showing');
    expect(find.byKey(const Key('nav-ORGANIZATIONS')), findsNothing);
    await shot(tester, key, 'mock-int-10-org-desktop');

    await tester.tap(find.byKey(const Key('nav-ORG_ALERTS')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alerts-search')), findsOneWidget, reason: 'the alerts page is showing');
    await shot(tester, key, 'mock-int-10-org-desktop-alerts');
  });

  testWidgets('MOCK-INT-11 organization admin sees the rail on a tablet', (tester) async {
    size(tester, const Size(800, 1000));
    final key = await signIn(tester, MockApiServer.orgEmail);
    expect(find.byKey(const Key('rail')), findsOneWidget);
    await shot(tester, key, 'mock-int-11-org-tablet');
  });

  testWidgets('MOCK-INT-12 organization admin sees the bottom bar and More drawer on a phone', (tester) async {
    size(tester, const Size(390, 844));
    final key = await signIn(tester, MockApiServer.orgEmail);
    expect(find.byKey(const Key('bottom-bar')), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await shot(tester, key, 'mock-int-12-org-phone');

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer-ORG_USERS')), findsOneWidget);
    await shot(tester, key, 'mock-int-12-org-phone-more');
  });

  testWidgets('MOCK-INT-13 Super Admin sees platform modules and lands on the platform dashboard', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, MockApiServer.email);
    expect(find.text('/admin/dashboard'), findsOneWidget);
    expect(find.byKey(const Key('nav-ORGANIZATIONS')), findsOneWidget);
    expect(find.byKey(const Key('nav-ORG_ALERTS')), findsNothing);
    await shot(tester, key, 'mock-int-13-admin-desktop');
  });
}
