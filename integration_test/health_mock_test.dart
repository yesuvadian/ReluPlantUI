// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/health_fixtures.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';
import '../test/support/summary_fixtures.dart';

/// Mock integration: the real health and operational log pages over real HTTP (loopback).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async {
    server = await MockApiServer.start();
    server.summaryBody = summaryJson();
    server.healthRows.addAll([
      healthRowJson(id: 'd1', name: 'Boiler B-01', health: 'HEALTHY'),
      healthRowJson(id: 'd2', name: 'Boiler B-02', health: 'OFFLINE'),
      healthRowJson(id: 'd3', name: 'Chiller CH-01', health: 'PENDING', reasons: ['PENDING_UNVERIFIED', 'NO_VALID_TELEMETRY'], last: null),
    ]);
    server.logRows.addAll([
      ...logRowsJson(),
      {'id': 'l4', 'at': '2026-12-04T05:00:00+05:30', 'kind': 'HEALTH', 'device_id': 'd2', 'summary': 'UNKNOWN -> HEALTHY', 'reasons': <String>[]},
    ]);
  });
  tearDown(() => server.stop());

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<(GlobalKey, ProviderContainer)> signIn(WidgetTester tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), MockApiServer.orgEmail);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await tester.tap(find.text('Sign in'));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byKey(const Key('filter-refresh')).evaluate().isNotEmpty) break;
    }
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    c.read(dashboardProvider.notifier).hide();
    return (key, c);
  }

  Future<void> until(WidgetTester tester, bool Function() done, {int ms = 4000}) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  testWidgets('MOCK-INT-110 the health page loads over HTTP with the summary, badges and reasons in words', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
    await until(tester, () => find.text('Boiler B-02').evaluate().isNotEmpty && find.byKey(const Key('health-status')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('health-status')), findsOneWidget);
    expect(find.text('Pending Unverified, No Valid Telemetry'), findsOneWidget);
    expect(find.text('1-3 of 3'), findsOneWidget);
    await shot(tester, key, 'mock-int-110-health');
  });

  testWidgets('MOCK-INT-111 the status filter is sent to the server, which filters', (tester) async {
    size(tester, const Size(1280, 900));
    await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
    await until(tester, () => find.text('Boiler B-02').evaluate().isNotEmpty && find.byKey(const Key('health-status')).evaluate().isNotEmpty);
    await tester.tap(find.byKey(const Key('filter-device-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Offline').last);
    await until(tester, () => server.healthRequests.any((r) => r['status'] == 'OFFLINE'));
    await until(tester, () => find.text('1-1 of 1').evaluate().isNotEmpty);
    expect(find.text('Boiler B-01'), findsNothing, reason: 'the server filtered; the app did not');
  });

  testWidgets('MOCK-INT-112 the log is read over HTTP only when its tab opens, then by cursor', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
    await until(tester, () => find.text('Boiler B-02').evaluate().isNotEmpty && find.byKey(const Key('health-status')).evaluate().isNotEmpty);
    expect(server.logRequests, isEmpty, reason: 'not read until the tab is opened');
    await tester.tap(find.text('Operational log'));
    await until(tester, () => server.logRequests.isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('log-l1')), findsOneWidget);
    await shot(tester, key, 'mock-int-112-log');
    await tester.scrollUntilVisible(find.byKey(const Key('log-more')), 200, scrollable: find.descendant(of: find.byKey(const Key('log-list')), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(const Key('log-more')));
    await until(tester, () => server.logRequests.length >= 2);
    expect(server.logRequests.last['cursor'], 'c2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('log-l4')), 200, scrollable: find.descendant(of: find.byKey(const Key('log-list')), matching: find.byType(Scrollable)).first);
    expect(find.byKey(const Key('log-l4')), findsOneWidget);
  });

  testWidgets('MOCK-INT-113 a log range is sent with a UTC offset', (tester) async {
    size(tester, const Size(1280, 900));
    await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
    await until(tester, () => find.text('Boiler B-02').evaluate().isNotEmpty && find.byKey(const Key('health-status')).evaluate().isNotEmpty);
    await tester.tap(find.text('Operational log'));
    await until(tester, () => server.logRequests.isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7 days'));
    await until(tester, () => server.logRequests.any((r) => r.containsKey('from')));
    final q = server.logRequests.lastWhere((r) => r.containsKey('from'));
    expect(q['from'], matches(RegExp(r'[+-]\d\d:\d\d$|Z$')));
    expect(q['to'], isNotNull);
  });

  testWidgets('MOCK-INT-114 the phone shows cards', (tester) async {
    size(tester, const Size(390, 844));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
    await until(tester, () => find.byKey(const Key('table-cards')).evaluate().isNotEmpty);
    await shot(tester, key, 'mock-int-114-phone');
  });
}
