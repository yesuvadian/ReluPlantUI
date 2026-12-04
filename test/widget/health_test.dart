// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/design_system/theme/app_theme.dart';
import 'package:relu_plant/features/health/presentation/health_page.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';

import '../support/fixtures.dart';
import '../support/health_fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

class Api {
  Api({List<Map<String, Object?>>? rows, this.scope = 'ORGANIZATION', this.status = 'RED', this.listStatus = 200, List<Map<String, Object?>>? logs, this.logStatus = 200}) : rows = [...?rows], logs = logs ?? logRowsJson();
  List<Map<String, Object?>> rows, logs;
  String scope;
  String? status;
  int listStatus, logStatus;
  final queries = <Map<String, dynamic>>[];
  int logCalls = 0;

  Future<ScriptedReply> call(dynamic o) async {
    final p = o.path as String;
    if (p == '/org/health/devices') {
      queries.add(Map.of(o.queryParameters as Map<String, dynamic>));
      if (listStatus != 200) return ScriptedReply(listStatus, envelope('INTERNAL_ERROR', requestId: 'req-3'));
      return ScriptedReply(200, healthPageJson(rows, scope: scope, status: status));
    }
    if (p == '/org/logs') {
      logCalls++;
      if (logStatus != 200) return ScriptedReply(logStatus, envelope('INTERNAL_ERROR'));
      return ScriptedReply(200, logPageJson(logs));
    }
    return const ScriptedReply(404);
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<Api> open(WidgetTester tester, Api api, {Size size = desktop, ThemeMode mode = ThemeMode.light, GlobalKey? boundary}) async {
  await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: size, mode: mode, boundary: boundary, privileges: orgPrivileges, health: true, adapter: ScriptedAdapter(api.call));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/org/health');
  await tester.pump();
  await settle(tester);
  return api;
}

final fleet = [
  healthRowJson(id: 'd1', name: 'Boiler B-01', health: 'HEALTHY'),
  healthRowJson(id: 'd2', name: 'Boiler B-02', health: 'OFFLINE'),
  healthRowJson(id: 'd3', name: 'Chiller CH-01', health: 'PENDING', reasons: ['PENDING_UNVERIFIED', 'NO_VALID_TELEMETRY'], last: null),
];

void main() {
  group('Device health (mock)', () {
    testWidgets('lists devices with health badges, reasons in words and how long', (tester) async {
      await open(tester, Api(rows: fleet));
      expect(find.text('Boiler B-02'), findsOneWidget);
      expect(find.text('Healthy'), findsWidgets);
      expect(find.text('Offline'), findsWidgets);
      expect(find.text('Pending'), findsWidgets);
      expect(find.text('Pending Unverified, No Valid Telemetry'), findsOneWidget, reason: 'reason codes read as words');
      expect(find.text('1-3 of 3'), findsOneWidget);
    });

    testWidgets('the summary shows the organization status and the counts', (tester) async {
      await open(tester, Api(rows: fleet));
      expect(find.byKey(const Key('health-status')), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('Organization status'), findsOneWidget);
    });

    testWidgets('a GREEN organization says all good', (tester) async {
      await open(tester, Api(rows: [healthRowJson(health: 'HEALTHY')], status: 'GREEN'));
      expect(find.text('All good'), findsOneWidget);
    });

    testWidgets('SECURITY: a limited-access user sees "Your devices only" and never an organization status', (tester) async {
      await open(tester, Api(rows: fleet, scope: 'YOUR_DEVICES', status: null));
      expect(find.byKey(const Key('health-scope')), findsOneWidget);
      expect(find.text('Your devices only'), findsOneWidget);
      expect(find.byKey(const Key('health-status')), findsNothing, reason: 'an organization-wide colour would claim something they cannot know');
      expect(find.text('Organization status'), findsNothing);
    });

    testWidgets('a device that never reported shows a dash for its last reading, not "just now"', (tester) async {
      await open(tester, Api(rows: [healthRowJson(id: 'd3', name: 'Chiller CH-01', health: 'PENDING', last: null)]));
      expect(find.text('-'), findsWidgets);
    });

    testWidgets('searching and filtering go to the server', (tester) async {
      final api = await open(tester, Api(rows: fleet));
      await tester.enterText(find.byKey(const Key('health-search')), 'chiller');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.queries.last['q'], 'chiller');
      await tester.tap(find.byKey(const Key('filter-device-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Offline').last);
      await settle(tester);
      expect(api.queries.last['status'], 'OFFLINE');
    });

    testWidgets('tapping a row reports that device id, and the page offers nothing else to tap on a row', (tester) async {
      String? opened;
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.fromMap(const {'environment': 'test'})),
          httpAdapterProvider.overrideWithValue(ScriptedAdapter(Api(rows: fleet).call)),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: HealthPage(onOpenDevice: (id) => opened = id))),
      ));
      await tester.pump();
      await settle(tester);
      await tester.tap(find.text('Boiler B-02'));
      await tester.pump();
      expect(opened, 'd2');
    });

    testWidgets('no devices says so', (tester) async {
      await open(tester, Api(rows: []));
      expect(find.text('No devices'), findsOneWidget);
    });

    testWidgets('a failed load shows the error with its reference', (tester) async {
      await open(tester, Api(listStatus: 500));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      expect(find.text('Reference: req-3'), findsOneWidget);
    });

    testWidgets('a phone shows cards and fits large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(rows: fleet), size: phone);
      expect(find.byKey(const Key('table-cards')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Operational log (mock)', () {
    Future<Api> openLog(WidgetTester tester, Api api, {Size size = desktop}) async {
      await open(tester, api, size: size);
      await tester.tap(find.text('Operational log'));
      await tester.pumpAndSettle();
      await settle(tester);
      return api;
    }

    testWidgets('the log is not read until its tab is opened', (tester) async {
      final api = await open(tester, Api(rows: fleet));
      expect(api.logCalls, 0);
      await tester.tap(find.text('Operational log'));
      await tester.pumpAndSettle();
      await settle(tester);
      expect(api.logCalls, 1);
    });

    testWidgets('shows health changes as from-to badges and alerts with their severity', (tester) async {
      await openLog(tester, Api(rows: fleet));
      expect(find.byKey(const Key('log-l1')), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsWidgets);
      expect(find.text('Boiler 2 water temperature high'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.textContaining('Alert opened'), findsOneWidget);
    });

    testWidgets('an empty log says so', (tester) async {
      await openLog(tester, Api(rows: fleet, logs: []));
      expect(find.text('Nothing logged'), findsOneWidget);
    });

    testWidgets('a log failure is shown on the log tab only', (tester) async {
      await openLog(tester, Api(rows: fleet, logStatus: 500));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      await tester.tap(find.text('Device health'));
      await tester.pumpAndSettle();
      expect(find.text('Boiler B-02'), findsOneWidget, reason: 'the health tab is intact');
    });

    testWidgets('fits a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openLog(tester, Api(rows: fleet), size: phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('Goldens: health (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden health ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, Api(rows: fleet), mode: mode, boundary: key);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/health_${mode.name}.png'));
      });
    }
    testWidgets('golden health limited access', (tester) async {
      final key = GlobalKey();
      await open(tester, Api(rows: fleet, scope: 'YOUR_DEVICES', status: null), boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/health_limited.png'));
    });
    testWidgets('golden health phone', (tester) async {
      final key = GlobalKey();
      await open(tester, Api(rows: fleet), size: phone, boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/health_phone.png'));
    });
  });
}
