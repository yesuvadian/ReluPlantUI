// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/equipment_fixtures.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';
import '../test/support/summary_fixtures.dart';

/// Mock integration: the real equipment list and detail over real HTTP (loopback).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async {
    server = await MockApiServer.start();
    server.summaryBody = summaryJson();
    server.trendBody = trendJson();
    for (var i = 1; i <= 5; i++) {
      server.history.add(historyEntryJson(i));
    }
    server.healthEvents.addAll([healthEventJson(2, from: 'HEALTHY', to: 'DISABLED', reasons: ['REPLACED']), healthEventJson(1)]);
    for (var i = 1; i <= 25; i++) {
      final id = 'd$i';
      server.devices.add(deviceRowJson(id: id, name: 'Boiler ${i.toString().padLeft(2, '0')}', health: i % 5 == 0 ? 'UNHEALTHY' : 'HEALTHY'));
      server.deviceDetails[id] = deviceDetailJson(id: id, name: 'Boiler ${i.toString().padLeft(2, '0')}');
    }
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
    return (key, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  }

  Future<void> until(WidgetTester tester, bool Function() done, {int ms = 4000}) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  void stop(WidgetTester tester, ProviderContainer c, [String id = 'd1']) {
    c.read(dashboardProvider.notifier).hide();
    c.read(equipmentDetailProvider(id).notifier).hide();
  }

  testWidgets('MOCK-INT-80 the list loads over HTTP in pages of 20 and loads the next page', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, c) = await signIn(tester);
    await tester.tap(find.byKey(const Key('nav-ORG_DEVICES')));
    await until(tester, () => find.text('Boiler 01').evaluate().isNotEmpty);
    expect(find.text('1-20 of 25'), findsOneWidget);
    expect(server.deviceRequests.first['page_size'], '20');
    await shot(tester, key, 'mock-int-80-list');
    await tester.tap(find.byKey(const Key('table-next')));
    await until(tester, () => server.deviceRequests.length >= 2);
    expect(server.deviceRequests.last['page'], '2');
    stop(tester, c);
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-81 searching and the health filter are sent to the server, which filters', (tester) async {
    size(tester, const Size(1280, 900));
    final (_, c) = await signIn(tester);
    await tester.tap(find.byKey(const Key('nav-ORG_DEVICES')));
    await until(tester, () => find.text('Boiler 01').evaluate().isNotEmpty);
    await tester.enterText(find.byKey(const Key('equipment-search')), 'boiler 07');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await until(tester, () => server.deviceRequests.any((r) => r['q'] == 'boiler 07'));
    await until(tester, () => find.text('1-1 of 1').evaluate().isNotEmpty);
    expect(find.text('Boiler 07'), findsOneWidget);
    expect(find.text('Boiler 01'), findsNothing, reason: 'the server filtered; the app did not');
    stop(tester, c);
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-82 the dashboard Unhealthy tile opens the list already filtered by health', (tester) async {
    size(tester, const Size(1440, 1500));
    final (key, c) = await signIn(tester);
    await until(tester, () => find.text('Equipment health').evaluate().isNotEmpty);
    await tester.tap(find.text('Unhealthy').first);
    await until(tester, () => server.deviceRequests.any((r) => r['health'] == 'UNHEALTHY'));
    expect(server.deviceRequests.last['health'], 'UNHEALTHY');
    await until(tester, () => find.text('1-5 of 5').evaluate().isNotEmpty);
    expect(find.text('1-5 of 5'), findsOneWidget);
    await shot(tester, key, 'mock-int-82-unhealthy-filter');
    stop(tester, c);
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-83 opening a row shows the detail with live values and a trend, and Back returns', (tester) async {
    size(tester, const Size(1280, 1100));
    final (key, c) = await signIn(tester);
    await tester.tap(find.byKey(const Key('nav-ORG_DEVICES')));
    await until(tester, () => find.text('Boiler 03').evaluate().isNotEmpty);
    await tester.tap(find.text('Boiler 03'));
    await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
    expect(find.text('Boiler 03'), findsWidgets);
    expect(find.text('82.8 \u00B0C'), findsOneWidget);
    await until(tester, () => find.byKey(const Key('line-chart')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('line-chart')), findsOneWidget);
    await shot(tester, key, 'mock-int-83-detail');
    stop(tester, c, 'd3');
    await tester.tap(find.byKey(const Key('equipment-back')));
    await until(tester, () => find.byKey(const Key('equipment-search')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('equipment-search')), findsOneWidget);
    stop(tester, c, 'd3');
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-86 the history is read over HTTP only when opened, by cursor, and Load more appends', (tester) async {
    size(tester, const Size(1280, 1300));
    final (key, c) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/equipment/d1');
    await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
    expect(server.historyRequests, isEmpty, reason: 'not read until the section is opened');
    Finder scroll() => find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('history-section')), 300, scrollable: scroll());
    await tester.tap(find.byKey(const Key('history-section')));
    await until(tester, () => server.historyRequests.isNotEmpty);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('history-h1')), 300, scrollable: scroll());
    expect(find.textContaining('temperature: 81.0'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('history-more')), 300, scrollable: scroll());
    await tester.tap(find.byKey(const Key('history-more')));
    await until(tester, () => server.historyRequests.length >= 2);
    expect(server.historyRequests.last['cursor'], 'c2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('history-h5')), 300, scrollable: scroll());
    expect(find.textContaining('temperature: 85.0'), findsOneWidget);
    await shot(tester, key, 'mock-int-86-history');
    stop(tester, c, 'd1');
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-87 the health history shows a change with its reason in words', (tester) async {
    size(tester, const Size(1280, 1300));
    final (key, c) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/equipment/d1');
    await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
    Finder scroll() => find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('events-section')), 300, scrollable: scroll());
    await tester.tap(find.byKey(const Key('events-section')));
    await until(tester, () => find.byKey(const Key('event-e2')).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('event-e2')), 300, scrollable: scroll());
    expect(find.byKey(const Key('event-e2')), findsOneWidget);
    expect(find.textContaining('Replaced'), findsWidgets);
    await shot(tester, key, 'mock-int-87-health-history');
    stop(tester, c, 'd1');
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-84 SECURITY: a device the user cannot access is not available, not an error', (tester) async {
    size(tester, const Size(1280, 900));
    final (key, c) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/equipment/not-mine');
    await until(tester, () => find.text('This equipment is not available to you').evaluate().isNotEmpty);
    expect(find.text('This equipment is not available to you'), findsOneWidget);
    await shot(tester, key, 'mock-int-84-not-available');
    stop(tester, c, 'not-mine');
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('MOCK-INT-85 the phone shows cards', (tester) async {
    size(tester, const Size(390, 844));
    final (key, c) = await signIn(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/equipment');
    await until(tester, () => find.byKey(const Key('table-cards')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('table-cards')), findsOneWidget);
    await shot(tester, key, 'mock-int-85-phone-list');
    stop(tester, c);
    await tester.pump(const Duration(milliseconds: 10));
  });
}
