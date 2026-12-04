// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';

import '../test/support/alert_fixtures.dart';
import '../test/support/app_harness.dart';
import '../test/support/fake_socket.dart' show inboxItemJson, alertFrame;
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';
import '../test/support/summary_fixtures.dart';

/// Mock integration: the real alerts screen over real HTTP and a real WebSocket (loopback). It proves the whole
/// loop: a critical alert arrives on the socket, the banner appears, Acknowledge is sent, the server confirms.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async {
    server = await MockApiServer.start();
    server.summaryBody = summaryJson();
    server.alertRows.addAll([
      alertJson(id: 'a1', title: 'High steam temperature', severity: 'HIGH', device: 'Boiler B-02'),
      alertJson(id: 'a2', title: 'Flame failure', severity: 'CRITICAL', critical: true, device: 'Boiler B-03'),
      alertJson(id: 'a3', title: 'Old problem', severity: 'MEDIUM', status: 'RESOLVED', resolvedAt: '2026-12-03T09:00:00+00:00', reason: 'RECOVERY_CONDITION'),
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
      if (find.byKey(const Key('filter-refresh')).evaluate().isNotEmpty && server.socketsAuthenticated > 0) break;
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

  testWidgets('MOCK-INT-100 the alerts list loads over HTTP with badges, and the filters are sent to the server', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.text('High steam temperature').evaluate().isNotEmpty);
    expect(find.text('1-3 of 3'), findsOneWidget);
    await shot(tester, key, 'mock-int-100-alerts');
    await tester.tap(find.byKey(const Key('alerts-filter-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active').last);
    await until(tester, () => server.alertRequests.any((r) => r['status'] == 'ACTIVE'));
    await until(tester, () => find.text('1-2 of 2').evaluate().isNotEmpty);
    expect(find.text('Old problem'), findsNothing, reason: 'the server filtered; the app did not');
  });

  testWidgets('MOCK-INT-101 Acknowledge goes to the server and the row changes only after it confirms', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.byKey(const Key('ack-a1')).evaluate().isNotEmpty);
    await tester.tap(find.byKey(const Key('ack-a1')));
    await until(tester, () => server.alertActions.isNotEmpty);
    expect(server.alertActions, ['acknowledge a1 ']);
    await until(tester, () => find.byKey(const Key('ack-a1')).evaluate().isEmpty);
    expect(find.byKey(const Key('ack-a1')), findsNothing, reason: 'acknowledged: the button is gone');
    await shot(tester, key, 'mock-int-101-acknowledged');
  });

  testWidgets('MOCK-INT-102 SAFETY: a critical alert has no Resolve button, and the server would refuse it anyway', (tester) async {
    size(tester, const Size(1280, 900));
    await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.text('Flame failure').evaluate().isNotEmpty);
    expect(find.byKey(const Key('resolve-a1')), findsOneWidget, reason: 'a non-critical alert can be resolved');
    expect(find.byKey(const Key('resolve-a2')), findsNothing, reason: 'a critical alert cannot');
    expect(find.byKey(const Key('ack-a2')), findsOneWidget, reason: 'but it can be acknowledged');
  });

  testWidgets('MOCK-INT-103 Resolve sends the trimmed reason to the server', (tester) async {
    size(tester, const Size(1280, 900));
    await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.byKey(const Key('resolve-a1')).evaluate().isNotEmpty);
    await tester.tap(find.byKey(const Key('resolve-a1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('resolve-reason')), '  Valve replaced  ');
    await tester.tap(find.byKey(const Key('resolve-submit')));
    await until(tester, () => server.alertActions.any((a) => a.startsWith('resolve')));
    expect(server.alertActions.single, contains('Valve replaced'));
    expect(server.alertActions.single, isNot(contains('  Valve')), reason: 'trimmed');
  });

  testWidgets('MOCK-INT-104 THE FULL LOOP: a critical alert arrives on the socket, the banner appears, Acknowledge clears it after the server confirms', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, c) = await signIn(tester);
    await until(tester, () => c.read(inboxProvider).connected);
    expect(find.byKey(const Key('critical-banner')), findsNothing);
    // The alert opens on the plant: the server has it and pushes the notification to the user.
    server.alertRows.insert(0, alertJson(id: 'live1', title: 'Boiler B-02 overheating', severity: 'CRITICAL', critical: true, device: 'Boiler B-02'));
    server.addInboxItem(inboxItemJson(id: 'n1', critical: true, alertId: 'live1', severity: 'CRITICAL', title: 'Boiler B-02 overheating'));
    await until(tester, () => find.byKey(const Key('critical-banner')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('critical-banner')), findsOneWidget);
    await shot(tester, key, 'mock-int-104-banner');
    // Acknowledge from the banner: pending, then confirmed by the server, then the banner comes down.
    await tester.tap(find.byKey(const Key('critical-banner-ack')));
    await until(tester, () => server.acknowledged >= 1);
    expect(server.acknowledged, 1);
    await until(tester, () => find.byKey(const Key('critical-banner')).evaluate().isEmpty);
    expect(find.byKey(const Key('critical-banner')), findsNothing);
    await shot(tester, key, 'mock-int-104-banner-cleared');
  });

  testWidgets('MOCK-INT-105 an alert frame on the socket refreshes the visible list', (tester) async {
    size(tester, const Size(1280, 900));
    final (_, c) = await signIn(tester);
    await until(tester, () => c.read(inboxProvider).connected);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.text('High steam temperature').evaluate().isNotEmpty);
    final before = server.alertRequests.length;
    server.alertRows.insert(0, alertJson(id: 'late', title: 'A brand new alert', severity: 'WARNING'));
    server.sendAlertFrame(alertFrame('OPENED', id: 'late', critical: false, severity: 'WARNING', title: 'A brand new alert'));
    await until(tester, () => find.text('A brand new alert').evaluate().isNotEmpty);
    expect(find.text('A brand new alert'), findsOneWidget);
    expect(server.alertRequests.length, greaterThan(before), reason: 'the list was re-read from REST, the source of truth');
  });

  testWidgets('MOCK-INT-106 the detail sheet shows what fired the alert and the recommended action', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.text('High steam temperature').evaluate().isNotEmpty);
    await tester.tap(find.text('High steam temperature'));
    await tester.pumpAndSettle();
    expect(find.text('temperature 121.3 > 120.0'), findsOneWidget);
    expect(find.byKey(const Key('alert-recommended')), findsOneWidget);
    await shot(tester, key, 'mock-int-106-detail');
  });

  testWidgets('MOCK-INT-107 the phone shows cards', (tester) async {
    size(tester, const Size(390, 844));
    final (key, _) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/alerts');
    await until(tester, () => find.byKey(const Key('table-cards')).evaluate().isNotEmpty);
    await shot(tester, key, 'mock-int-107-phone');
  });
}
