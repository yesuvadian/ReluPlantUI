// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';
import '../test/support/summary_fixtures.dart';

/// Mock integration: the real dashboard over real HTTP (loopback) to a server that returns the summary.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async {
    server = await MockApiServer.start();
    server.summaryBody = summaryJson();
  });
  tearDown(() => server.stop());

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<(GlobalKey, ProviderContainer)> open(WidgetTester tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), MockApiServer.orgEmail);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await tester.tap(find.text('Sign in'));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (server.summaryRequests.isNotEmpty && find.text('Equipment health').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 300));
    return (key, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  }

  Future<void> until(WidgetTester tester, bool Function() done, {int ms = 4000}) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  testWidgets('MOCK-INT-70 signing in lands on the dashboard and loads the summary over HTTP with the bearer token', (tester) async {
    size(tester, const Size(1440, 1500));
    final (key, c) = await open(tester);
    
    expect(find.text('Equipment health'), findsOneWidget);
    expect(find.text('80.0% of devices'), findsOneWidget);
    expect(server.summaryRequests.first, isEmpty, reason: 'no dates: the backend default applies');
    await shot(tester, key, 'mock-int-70-dashboard');
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-71 Last 30 days sends a UTC offset on both dates', (tester) async {
    size(tester, const Size(1440, 1500));
    final (_, c) = await open(tester);
    await tester.tap(find.text('Last 30 days'));
    await until(tester, () => server.summaryRequests.length >= 2);
    final q = server.summaryRequests.last;
    expect(q['from'], isNotNull);
    expect(q['from'], matches(RegExp(r'[+-]\d\d:\d\d$|Z$')));
    expect(q['to'], matches(RegExp(r'[+-]\d\d:\d\d$|Z$')));
    expect(DateTime.parse(q['to']!).difference(DateTime.parse(q['from']!)).inDays, 30);
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-72 the phone layout shows the essentials', (tester) async {
    size(tester, const Size(390, 1800));
    final (key, c) = await open(tester);
    expect(find.text('Equipment health'), findsOneWidget);
    expect(find.text('Connectivity (avg)'), findsNothing);
    await shot(tester, key, 'mock-int-72-phone');
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-73 when the server fails the figures stay with a stale banner, and Refresh recovers', (tester) async {
    size(tester, const Size(1440, 1500));
    final (key, c) = await open(tester);
    expect(find.text('Equipment health'), findsOneWidget);
    server.summaryStatus = 500;
    await tester.tap(find.byKey(const Key('filter-refresh')));
    await until(tester, () => find.byKey(const Key('stale-banner')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('stale-banner')), findsOneWidget);
    expect(find.text('Equipment health'), findsOneWidget, reason: 'the last good figures are still shown');
    await shot(tester, key, 'mock-int-73-stale');
    server.summaryStatus = 200;
    await tester.tap(find.byKey(const Key('filter-refresh')));
    await until(tester, () => find.byKey(const Key('stale-banner')).evaluate().isEmpty);
    expect(find.byKey(const Key('stale-banner')), findsNothing);
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-74 SECURITY: a user without alert access gets a dashboard with no alert sections', (tester) async {
    size(tester, const Size(1440, 1500));
    server.summaryBody = summaryJson(alerts: false);
    final (_, c) = await open(tester);
    expect(find.text('Equipment health'), findsOneWidget);
    expect(find.text('Active alerts'), findsNothing);
    expect(find.text('Alert trend by severity'), findsNothing);
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-75 signing out clears the figures; the next sign-in starts clean', (tester) async {
    size(tester, const Size(1440, 1500));
    final (_, c) = await open(tester);
    expect(c.read(dashboardProvider).summary, isNotNull);
    await tester.tap(find.byTooltip('Sign out'));
    await until(tester, () => find.text('Sign in').evaluate().isNotEmpty);
    expect(c.read(dashboardProvider).summary, isNull);
    expect(find.text('Equipment health'), findsNothing);
  });
}
