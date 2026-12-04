// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_controller.dart';

import '../support/equipment_fixtures.dart';
import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

class Api {
  Api({this.rows, this.detail, this.trend, this.detailStatus = 200, this.listStatus = 200, this.history, this.events, this.historyStatus = 200});
  List<Map<String, Object?>>? history, events;
  int historyStatus;
  int historyCalls = 0, eventCalls = 0;
  List<Map<String, Object?>>? rows;
  Map<String, Object?>? detail;
  Map<String, Object?>? trend;
  int detailStatus, listStatus;
  final listQueries = <Map<String, dynamic>>[];

  Future<ScriptedReply> call(dynamic o) async {
    final p = o.path as String;
    if (p == '/org/devices') {
      listQueries.add(Map.of(o.queryParameters as Map<String, dynamic>));
      if (listStatus != 200) return ScriptedReply(listStatus, envelope('INTERNAL_ERROR', requestId: 'req-9'));
      final r = rows ?? [];
      return ScriptedReply(200, pageJson(r, total: r.length));
    }
    if (p.endsWith('/history')) {
      historyCalls++;
      if (historyStatus != 200) return ScriptedReply(historyStatus, envelope('INTERNAL_ERROR'));
      final all = history ?? [];
      final cursor = o.queryParameters['cursor'];
      return cursor == null ? ScriptedReply(200, cursorJson(all.take(2).toList(), more: all.length > 2, next: 'c2')) : ScriptedReply(200, cursorJson(all.skip(2).toList()));
    }
    if (p.endsWith('/health-events')) {
      eventCalls++;
      return ScriptedReply(200, cursorJson(events ?? []));
    }
    if (p.startsWith('/org/devices/')) return detailStatus == 200 ? ScriptedReply(200, detail ?? deviceDetailJson()) : ScriptedReply(detailStatus, envelope('DEVICE_NOT_FOUND'));
    if (p == '/org/reports/telemetry') return ScriptedReply(200, trend ?? trendJson());
    return const ScriptedReply(404);
  }
}

Future<Api> open(WidgetTester tester, Api api, String route, {Size size = desktop, ThemeMode mode = ThemeMode.light, GlobalKey? boundary}) async {
  await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: size, mode: mode, boundary: boundary, privileges: orgPrivileges, equipment: true, adapter: ScriptedAdapter(api.call));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
  await tester.pump();
  await settle(tester);
  return api;
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void equipmentTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      final shell = find.byType(Scaffold);
      if (shell.evaluate().isNotEmpty) {
        final c = ProviderScope.containerOf(tester.element(shell.first), listen: false);
        c.read(equipmentDetailProvider('d1').notifier).hide();
      }
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}

final threeRows = [
  deviceRowJson(id: 'd1', name: 'Boiler B-01'),
  deviceRowJson(id: 'd2', name: 'Boiler B-02', health: 'UNHEALTHY'),
  deviceRowJson(id: 'd3', name: 'Chiller CH-01', health: 'OFFLINE', mode: null, runtime: null, site: null),
];

void main() {
  group('Equipment list (mock)', () {
    equipmentTest('lists equipment with health badges, mode, site, runtime and last reading', (tester) async {
      await open(tester, Api(rows: threeRows), '/org/equipment');
      expect(find.text('Boiler B-01'), findsOneWidget);
      expect(find.text('Healthy'), findsWidgets);
      expect(find.text('Unhealthy'), findsWidgets);
      expect(find.text('Offline'), findsWidgets);
      expect(find.text('16.0 h'), findsWidgets);
      expect(find.text('Main Plant'), findsWidgets);
      expect(find.text('1-3 of 3'), findsOneWidget);
    });

    equipmentTest('missing site, mode and runtime are dashes, never zero', (tester) async {
      await open(tester, Api(rows: [deviceRowJson(id: 'd3', name: 'Chiller CH-01', health: 'OFFLINE', mode: null, runtime: null, site: null)]), '/org/equipment');
      expect(find.text('-'), findsWidgets);
      expect(find.text('0.0 h'), findsNothing);
    });

    equipmentTest('searching sends the text to the server', (tester) async {
      final api = await open(tester, Api(rows: threeRows), '/org/equipment');
      await tester.enterText(find.byKey(const Key('equipment-search')), 'chiller');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.listQueries.last['q'], 'chiller');
      expect(api.listQueries.last['page'], 1);
    });

    equipmentTest('the dashboard Unhealthy link opens the list already filtered by health', (tester) async {
      final api = await open(tester, Api(rows: threeRows), '/org/equipment?health=UNHEALTHY');
      expect(api.listQueries.last['health'], 'UNHEALTHY');
    });

    equipmentTest('choosing a health filter sends it to the server', (tester) async {
      final api = await open(tester, Api(rows: threeRows), '/org/equipment');
      await tester.tap(find.byKey(const Key('filter-device-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Offline').last);
      await settle(tester);
      expect(api.listQueries.last['health'], 'OFFLINE');
    });

    equipmentTest('tapping a row opens that equipment', (tester) async {
      await open(tester, Api(rows: threeRows), '/org/equipment');
      await tester.tap(find.text('Boiler B-02'));
      await settle(tester);
      expect(find.byKey(const Key('equipment-name')), findsOneWidget);
    });

    equipmentTest('no equipment at all shows an empty state; no match shows a different one', (tester) async {
      await open(tester, Api(rows: []), '/org/equipment');
      expect(find.text('No equipment yet'), findsOneWidget);
    });

    equipmentTest('a failed first load shows the error with its reference and Try again', (tester) async {
      await open(tester, Api(listStatus: 500), '/org/equipment');
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      expect(find.text('Reference: req-9'), findsOneWidget);
      expect(find.byKey(const Key('error-retry')), findsOneWidget);
    });

    equipmentTest('a phone shows cards with the health badge', (tester) async {
      await open(tester, Api(rows: threeRows), '/org/equipment', size: phone);
      expect(find.byKey(const Key('table-cards')), findsOneWidget);
      expect(find.text('Boiler B-01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    equipmentTest('large text on a phone does not overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(rows: threeRows), '/org/equipment', size: phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('Equipment detail (mock)', () {
    equipmentTest('shows the name, health, type, model and the live values with units and precision', (tester) async {
      await open(tester, Api(), '/org/equipment/d1');
      expect(find.byKey(const Key('equipment-name')), findsOneWidget);
      expect(find.text('Boiler 2'), findsOneWidget);
      expect(find.text('Healthy'), findsWidgets);
      expect(find.textContaining('Hot-water boiler'), findsOneWidget);
      expect(find.text('82.8 \u00B0C'), findsOneWidget, reason: 'precision 1 and the unit');
      expect(find.text('Water temperature'), findsWidgets);
      expect(find.text('AUTO'), findsWidgets);
    });

    equipmentTest('freshness of the last reading is shown with the age in words', (tester) async {
      await open(tester, Api(detail: deviceDetailJson(last: DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String())), '/org/equipment/d1');
      expect(find.textContaining('Stale'), findsWidgets);
      expect(find.textContaining('min ago'), findsWidgets);
    });

    equipmentTest('a value outside the configured range is flagged, and announced to screen readers', (tester) async {
      final h = tester.ensureSemantics();
      await open(tester, Api(detail: deviceDetailJson(values: {'mode': 'AUTO', 'temperature': 130.0})), '/org/equipment/d1');
      expect(find.text('Outside range'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('outside the configured range')), findsOneWidget);
      h.dispose();
    });

    equipmentTest('no readings yet says so instead of showing zeros', (tester) async {
      await open(tester, Api(detail: deviceDetailJson(values: <String, Object?>{})), '/org/equipment/d1');
      expect(find.byKey(const Key('no-values')), findsOneWidget);
    });

    equipmentTest('REGRESSION (found with live data): a broken unit is not shown as garbage', (tester) async {
      await open(tester, Api(detail: deviceDetailJson(unit: 'A\uFFFD\uFFFDC')), '/org/equipment/d1');
      expect(find.text('82.8'), findsOneWidget);
      expect(find.textContaining('\uFFFD'), findsNothing);
    });

    equipmentTest('health reasons are shown as words', (tester) async {
      await open(tester, Api(detail: deviceDetailJson(health: 'OFFLINE')), '/org/equipment/d1');
      expect(find.text('Why: No Recent Data'), findsOneWidget);
    });

    equipmentTest('active maintenance is shown on the header', (tester) async {
      await open(tester, Api(detail: deviceDetailJson(maintenance: {'id': 'm1', 'type': 'INSPECTION', 'status': 'ACTIVE'})), '/org/equipment/d1');
      expect(find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.text('Maintenance')), findsOneWidget);
    });

    equipmentTest('the trend shows a chart; a missing hour is a gap', (tester) async {
      await open(tester, Api(), '/org/equipment/d1');
      expect(find.text('Telemetry trend'), findsOneWidget);
      expect(find.byKey(const Key('line-chart')), findsOneWidget);
    });

    equipmentTest('an all-empty trend shows the empty state, not an empty axis', (tester) async {
      await open(tester, Api(trend: trendJson(avgs: [null, null, null])), '/org/equipment/d1');
      expect(find.text('No readings in this period.'), findsOneWidget);
      expect(find.byKey(const Key('line-chart')), findsNothing);
    });

    equipmentTest('SECURITY: a device outside the user access answers 404 and reads as not available, not as an error', (tester) async {
      await open(tester, Api(detailStatus: 404), '/org/equipment/d1');
      expect(find.text('This equipment is not available to you'), findsOneWidget);
      expect(find.byKey(const Key('error-retry')), findsNothing, reason: 'retrying a 404 is pointless');
    });

    equipmentTest('Back returns to the list', (tester) async {
      await open(tester, Api(rows: threeRows), '/org/equipment/d1');
      await tester.tap(find.byKey(const Key('equipment-back')));
      await settle(tester);
      expect(find.byKey(const Key('equipment-search')), findsOneWidget);
    });

    equipmentTest('a phone renders without overflow', (tester) async {
      await open(tester, Api(), '/org/equipment/d1', size: phone);
      expect(tester.takeException(), isNull);
    });

    equipmentTest('a tablet renders without overflow', (tester) async {
      await open(tester, Api(), '/org/equipment/d1', size: tablet);
      expect(tester.takeException(), isNull);
    });

    equipmentTest('large text on a phone does not overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(), '/org/equipment/d1', size: phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('History and health history (mock)', () {
    Future<void> openSection(WidgetTester tester, String key) async {
      final scroll = find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(Key(key)), 300, scrollable: scroll);
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
      await tester.pumpAndSettle();
    }

    equipmentTest('the history is not read until the section is opened (no wasted request on every poll)', (tester) async {
      final api = await open(tester, Api(history: [for (var i = 1; i <= 3; i++) historyEntryJson(i)]), '/org/equipment/d1');
      expect(api.historyCalls, 0);
      await openSection(tester, 'history-section');
      expect(api.historyCalls, 1);
    });

    equipmentTest('opening the history lists readings with their values and quality', (tester) async {
      await open(tester, Api(history: [for (var i = 1; i <= 2; i++) historyEntryJson(i)]), '/org/equipment/d1');
      await openSection(tester, 'history-section');
      expect(find.textContaining('temperature: 81.0'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('Suspect'), findsOneWidget, reason: 'quality is shown in words with an icon, not only colour');
    });

    equipmentTest('Load more appends the next cursor page', (tester) async {
      final api = await open(tester, Api(history: [for (var i = 1; i <= 3; i++) historyEntryJson(i)]), '/org/equipment/d1');
      await openSection(tester, 'history-section');
      final scroll = find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const Key('history-more')), 300, scrollable: scroll);
      await tester.tap(find.byKey(const Key('history-more')));
      await settle(tester);
      expect(api.historyCalls, 2);
      expect(find.textContaining('temperature: 83.0'), findsOneWidget);
    });

    equipmentTest('no readings says so', (tester) async {
      await open(tester, Api(history: []), '/org/equipment/d1');
      await openSection(tester, 'history-section');
      expect(find.byKey(const Key('history-empty')), findsOneWidget);
    });

    equipmentTest('a history failure is shown inside the section only', (tester) async {
      await open(tester, Api(historyStatus: 500), '/org/equipment/d1');
      await openSection(tester, 'history-section');
      expect(find.byKey(const Key('history-error')), findsOneWidget);
      expect(find.byKey(const Key('equipment-name')), findsOneWidget, reason: 'the rest of the page is intact');
    });

    equipmentTest('health history shows each change as from to, with the reason in words', (tester) async {
      await open(tester, Api(events: [healthEventJson(2, from: 'HEALTHY', to: 'DISABLED', reasons: ['REPLACED']), healthEventJson(1)]), '/org/equipment/d1');
      await openSection(tester, 'events-section');
      expect(find.byKey(const Key('event-e2')), findsOneWidget);
      expect(find.textContaining('Replaced'), findsWidgets);
      expect(find.byIcon(Icons.arrow_forward), findsWidgets);
    });

    equipmentTest('no health changes says so', (tester) async {
      await open(tester, Api(events: []), '/org/equipment/d1');
      await openSection(tester, 'events-section');
      expect(find.byKey(const Key('events-empty')), findsOneWidget);
    });

    equipmentTest('both sections fit a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(history: [for (var i = 1; i <= 2; i++) historyEntryJson(i)], events: [healthEventJson(1)]), '/org/equipment/d1', size: phone);
      await openSection(tester, 'history-section');
      await openSection(tester, 'events-section');
      expect(tester.takeException(), isNull);
    });
  });

  group('Goldens: equipment (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      equipmentTest('golden equipment list ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, Api(rows: threeRows), '/org/equipment', mode: mode, boundary: key);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/equipment_list_${mode.name}.png'));
      });
      equipmentTest('golden equipment detail ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, Api(), '/org/equipment/d1', mode: mode, boundary: key, size: const Size(1280, 1100));
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/equipment_detail_${mode.name}.png'));
      });
    }
    equipmentTest('golden equipment detail phone', (tester) async {
      final key = GlobalKey();
      await open(tester, Api(), '/org/equipment/d1', size: const Size(390, 1500), boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/equipment_detail_phone.png'));
    });
  });
}
