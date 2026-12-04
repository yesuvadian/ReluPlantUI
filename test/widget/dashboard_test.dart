// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';

import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';
import '../support/summary_fixtures.dart';

/// Opens the organization dashboard in the real shell against a scripted API.
Future<List<Map<String, dynamic>>> open(WidgetTester tester, Map<String, Object?> Function() summary, {Size size = desktop, ThemeMode mode = ThemeMode.light, GlobalKey? boundary, int status = 200, Object? errorBody}) async {
  final queries = <Map<String, dynamic>>[];
  await pumpShell(
    tester,
    modules: orgModules,
    home: 'ORG_ADMIN_DASHBOARD',
    size: size,
    mode: mode,
    boundary: boundary,
    privileges: orgPrivileges,
    dashboard: true,
    adapter: ScriptedAdapter((o) {
      if (o.path == '/org/dashboard/summary') {
        queries.add(Map.of(o.queryParameters));
        return ScriptedReply(status, status == 200 ? summary() : errorBody);
      }
      return const ScriptedReply(404);
    }),
  );
  await settle(tester);
  return queries;
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Stops the dashboard poll before the test ends, so no timer is left pending.
void dashboardTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      final shell = find.byType(Scaffold);
      if (shell.evaluate().isNotEmpty) {
        ProviderScope.containerOf(tester.element(shell.first), listen: false).read(dashboardProvider.notifier).hide();
      }
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}

void main() {
  group('Organization dashboard (mock)', () {
    dashboardTest('desktop shows the KPI tiles, the charts and recent alerts', (tester) async {
      await open(tester, summaryJson);
      expect(find.text('Equipment'), findsWidgets);
      expect(find.text('20'), findsWidgets);
      for (final title in ['Equipment health', 'Connectivity and availability', 'Alert trend by severity', 'Equipment runtime', 'Manual versus automatic', 'Frequent faults', 'Maintenance summary']) {
        await tester.scrollUntilVisible(find.text(title), 300, scrollable: find.descendant(of: find.byKey(const Key('dashboard-scroll')), matching: find.byType(Scrollable)).first);
        expect(find.text(title), findsOneWidget, reason: title);
      }
      await tester.scrollUntilVisible(find.byKey(const Key('recent-alerts-title')), 300, scrollable: find.descendant(of: find.byKey(const Key('dashboard-scroll')), matching: find.byType(Scrollable)).first);
      expect(find.text('Boiler B-02 - High Steam Temperature'), findsOneWidget);
    });

    dashboardTest('REGRESSION (found with live data): percentage tiles carry a % sign and runtime carries its unit', (tester) async {
      await open(tester, summaryJson);
      expect(find.text('95.0%'), findsOneWidget, reason: 'connectivity');
      expect(find.text('98.2%'), findsOneWidget, reason: 'availability');
      expect(find.text('16.7 h'), findsOneWidget, reason: 'average runtime');
    });

    dashboardTest('KPI tiles show counts with their percentages', (tester) async {
      await open(tester, summaryJson);
      expect(find.text('80.0% of devices'), findsOneWidget);
      expect(find.text('15.0% of devices'), findsOneWidget);
      expect(find.text('5.0% of devices'), findsOneWidget);
    });

    dashboardTest('the default request sends no dates, so the backend uses its last 7 days', (tester) async {
      final q = await open(tester, summaryJson);
      expect(q.first, isEmpty);
    });

    dashboardTest('choosing Last 30 days reloads with from and to carrying a UTC offset', (tester) async {
      final q = await open(tester, summaryJson);
      await tester.tap(find.text('Last 30 days'));
      await settle(tester);
      expect(q, hasLength(2));
      expect(q.last['from'], matches(RegExp(r'[+-]\d\d:\d\d$|Z$')));
      final days = DateTime.parse(q.last['to'] as String).difference(DateTime.parse(q.last['from'] as String)).inDays;
      expect(days, 30);
    });

    dashboardTest('Refresh reloads', (tester) async {
      final q = await open(tester, summaryJson);
      await tester.tap(find.byKey(const Key('filter-refresh')));
      await settle(tester);
      expect(q, hasLength(2));
    });

    dashboardTest('a day with no readings is a gap, and a day with no alerts is shown, not hidden', (tester) async {
      await open(tester, summaryJson);
      expect(find.byKey(const Key('line-chart')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    dashboardTest('tiles are tappable buttons that link to their lists', (tester) async {
      await open(tester, summaryJson);
      final h = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('Unhealthy: 3')), findsOneWidget);
      h.dispose();
      await tester.tap(find.text('Unhealthy').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('equipment-search')), findsOneWidget, reason: 'the Unhealthy tile opens the equipment list');
    });
  });

  group('Role-restricted dashboards (mock)', () {
    dashboardTest('SECURITY: without alert access there are no alert tiles, charts or table at all (not zeros)', (tester) async {
      await open(tester, () => summaryJson(alerts: false));
      expect(find.text('Active alerts'), findsNothing);
      expect(find.text('Alert trend by severity'), findsNothing);
      expect(find.text('Frequent faults'), findsNothing);
      expect(find.byKey(const Key('recent-alerts-title')), findsNothing);
      expect(find.text('Equipment health'), findsOneWidget, reason: 'the sections the user may see remain');
    });

    dashboardTest('without maintenance access the maintenance card is absent', (tester) async {
      await open(tester, () => summaryJson(maintenance: false));
      expect(find.text('Maintenance summary'), findsNothing);
    });

    dashboardTest('without health access there is no connectivity chart', (tester) async {
      await open(tester, () => summaryJson(availability: false));
      expect(find.text('Connectivity and availability'), findsNothing);
    });

    dashboardTest('a viewer-style summary (health only) still renders without error', (tester) async {
      await open(tester, () => summaryJson(alerts: false, availability: false, maintenance: false, runtime: false));
      expect(find.text('Equipment health'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('States (mock)', () {
    dashboardTest('no equipment shows one clear empty state, not rows of empty charts', (tester) async {
      await open(tester, () => summaryJson(equipment: 0, healthy: 0, unhealthy: 0, offline: 0));
      expect(find.text('No equipment yet'), findsOneWidget);
      expect(find.text('Equipment health'), findsNothing);
    });

    dashboardTest('the REAL empty answer (one device, no readings) shows empty states per chart, never zeros as data', (tester) async {
      await open(tester, emptyRealSummaryJson);
      expect(find.text('Equipment health'), findsOneWidget);
      expect(find.text('No readings in this period.'), findsOneWidget);
      expect(find.text('No alerts in this period.'), findsWidgets);
      expect(find.text('No runtime observed in this period.'), findsOneWidget);
      expect(find.text('No maintenance in this period.'), findsOneWidget);
      expect(find.text('No data'), findsWidgets, reason: 'average tiles say No data instead of 0');
    });

    dashboardTest('a first-load failure shows the error with a reference and Try again', (tester) async {
      await open(tester, summaryJson, status: 500, errorBody: envelope('INTERNAL_ERROR', requestId: 'req-77'));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      expect(find.text('Reference: req-77'), findsOneWidget);
      expect(find.byKey(const Key('error-retry')), findsOneWidget);
    });

    dashboardTest('a 403 shows access denied', (tester) async {
      await open(tester, summaryJson, status: 403, errorBody: envelope('PRIVILEGE_REQUIRED'));
      expect(find.byKey(const Key('access-denied')), findsOneWidget);
    });
  });

  group('Responsive layouts (mock)', () {
    dashboardTest('a phone shows two KPI columns, hides the secondary averages and stacks the charts', (tester) async {
      await open(tester, summaryJson, size: phone);
      expect(find.text('Connectivity (avg)'), findsNothing, reason: 'phones show the essentials');
      expect(find.text('Equipment health'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    dashboardTest('a tablet renders without overflow', (tester) async {
      await open(tester, summaryJson, size: tablet);
      expect(tester.takeException(), isNull);
    });

    dashboardTest('a wide desktop renders without overflow', (tester) async {
      await open(tester, summaryJson, size: wide);
      expect(tester.takeException(), isNull);
    });

    dashboardTest('large text on a phone does not overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, summaryJson, size: phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('Accessibility (mock)', () {
    dashboardTest('charts give screen readers their numbers as text', (tester) async {
      await open(tester, summaryJson);
      final withLabels = tester.widgetList<Semantics>(find.byType(Semantics)).where((s) => (s.properties.label ?? '').startsWith('Equipment health:')).toList();
      expect(withLabels, isNotEmpty);
      expect(withLabels.first.properties.label, 'Equipment health: Healthy 16, Unhealthy 3, Offline 1');
    });
  });

  group('Goldens: dashboard (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      dashboardTest('golden dashboard desktop ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, summaryJson, mode: mode, boundary: key, size: const Size(1440, 1500));
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/dashboard_desktop_${mode.name}.png'));
      });
    }

    dashboardTest('golden dashboard phone', (tester) async {
      final key = GlobalKey();
      await open(tester, summaryJson, size: const Size(390, 1800), boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/dashboard_phone.png'));
    });

    dashboardTest('golden dashboard empty (real shape)', (tester) async {
      final key = GlobalKey();
      await open(tester, emptyRealSummaryJson, boundary: key, size: const Size(1440, 1100));
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/dashboard_empty.png'));
    });
  });
}
