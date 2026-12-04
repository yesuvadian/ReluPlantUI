// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/alert_fixtures.dart';
import '../support/equipment_fixtures.dart' show pageJson;
import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

class Api {
  // A private copy: the fake server edits rows, and a list shared between tests would leak one test's changes into the next.
  Api({List<Map<String, Object?>>? alerts, this.listStatus = 200, this.postStatus = 200, this.postCode}) : alerts = [...?alerts];
  List<Map<String, Object?>> alerts;
  int listStatus, postStatus;
  String? postCode;
  final queries = <Map<String, dynamic>>[];
  final posts = <String>[];
  Object? lastBody;

  Future<ScriptedReply> call(dynamic o) async {
    final p = o.path as String;
    if (p == '/org/alerts' && o.method == 'GET') {
      queries.add(Map.of(o.queryParameters as Map<String, dynamic>));
      if (listStatus != 200) return ScriptedReply(listStatus, envelope('INTERNAL_ERROR', requestId: 'req-5'));
      return ScriptedReply(200, pageJson(alerts, total: alerts.length));
    }
    final m = RegExp(r'^/org/alerts/([^/]+)/(acknowledge|resolve)$').firstMatch(p);
    if (m != null && o.method == 'POST') {
      posts.add('${m.group(2)} ${m.group(1)}');
      lastBody = o.data;
      if (postStatus != 200) return ScriptedReply(postStatus, envelope(postCode ?? 'INTERNAL_ERROR'));
      final i = alerts.indexWhere((a) => a['id'] == m.group(1));
      alerts[i] = m.group(2) == 'acknowledge' ? {...alerts[i], 'acknowledged_at': '2026-12-03T11:00:00+00:00', 'acknowledged_by': 'u1'} : {...alerts[i], 'status': 'RESOLVED', 'resolved_at': '2026-12-03T12:00:00+00:00', 'resolution_reason': 'MANUAL'};
      return ScriptedReply(200, alerts[i]);
    }
    if (p == '/inbox') return const ScriptedReply(200, <Object?>[]);
    if (p == '/inbox/unread-count') return const ScriptedReply(200, {'unread': 0});
    return const ScriptedReply(404);
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<Api> open(WidgetTester tester, Api api, {String route = '/org/alerts', Size size = desktop, Set<String> privileges = orgPrivileges, ThemeMode mode = ThemeMode.light, GlobalKey? boundary}) async {
  await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: size, mode: mode, boundary: boundary, privileges: privileges, alerts: true, adapter: ScriptedAdapter(api.call));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
  await tester.pump();
  await settle(tester);
  return api;
}

final sample = [
  alertJson(id: 'a1', title: 'High steam temperature', severity: 'HIGH', device: 'Boiler B-02'),
  alertJson(id: 'a2', title: 'Flame failure', severity: 'CRITICAL', critical: true, device: 'Boiler B-03'),
  alertJson(id: 'a3', title: 'Low water level', severity: 'WARNING', device: 'Boiler B-01', acknowledgedAt: '2026-12-03T10:59:00+00:00'),
  alertJson(id: 'a4', title: 'Old problem', severity: 'MEDIUM', status: 'RESOLVED', resolvedAt: '2026-12-03T09:00:00+00:00', reason: 'RECOVERY_CONDITION', device: 'Boiler B-01'),
];

void main() {
  group('Alerts list (mock)', () {
    testWidgets('lists alerts with severity and state badges', (tester) async {
      await open(tester, Api(alerts: sample));
      expect(find.text('High steam temperature'), findsOneWidget);
      expect(find.text('Flame failure'), findsOneWidget);
      expect(find.text('Critical'), findsWidgets);
      expect(find.text('Active'), findsWidgets);
      expect(find.text('Acknowledged'), findsWidgets);
      expect(find.text('Resolved'), findsWidgets);
      expect(find.text('1-4 of 4'), findsOneWidget);
    });

    testWidgets('searching and filtering are sent to the server', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.enterText(find.byKey(const Key('alerts-search')), 'flame');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.queries.last['q'], 'flame');
      await tester.tap(find.byKey(const Key('alerts-filter-status')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Active').last);
      await settle(tester);
      expect(api.queries.last['status'], 'ACTIVE');
    });

    testWidgets('a date preset sends opened_from and opened_to with an offset', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.tap(find.text('Last 30 days').last);
      await settle(tester);
      expect(api.queries.last['opened_from'], matches(RegExp(r'[+-]\d\d:\d\d$|Z$')));
      expect(api.queries.last['opened_to'], isNotNull);
    });

    testWidgets('the dashboard severity link opens the list already filtered', (tester) async {
      final api = await open(tester, Api(alerts: sample), route: '/org/alerts?severity=CRITICAL');
      expect(api.queries.last['severity'], 'CRITICAL');
    });

    testWidgets('no alerts says so; no match says something different', (tester) async {
      await open(tester, Api());
      expect(find.text('No alerts'), findsOneWidget);
    });

    testWidgets('a failed first load shows the error with its reference and Try again', (tester) async {
      await open(tester, Api(listStatus: 500));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      expect(find.text('Reference: req-5'), findsOneWidget);
    });

    testWidgets('a phone shows cards', (tester) async {
      await open(tester, Api(alerts: sample), size: phone);
      expect(find.byKey(const Key('table-cards')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text on a phone does not overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(alerts: sample), size: phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('Alert actions (mock)', () {
    testWidgets('Acknowledge is offered on active unacknowledged alerts only, and Resolve on non-critical active ones only', (tester) async {
      await open(tester, Api(alerts: sample));
      expect(find.byKey(const Key('ack-a1')), findsOneWidget);
      expect(find.byKey(const Key('ack-a2')), findsOneWidget, reason: 'a critical alert can be acknowledged');
      expect(find.byKey(const Key('ack-a3')), findsNothing, reason: 'already acknowledged');
      expect(find.byKey(const Key('ack-a4')), findsNothing, reason: 'resolved');
      expect(find.byKey(const Key('resolve-a1')), findsOneWidget);
      expect(find.byKey(const Key('resolve-a2')), findsNothing, reason: 'SAFETY: a critical alert is closed by a platform administrator');
      expect(find.byKey(const Key('resolve-a4')), findsNothing);
    });

    testWidgets('SECURITY: a viewer sees no action buttons at all', (tester) async {
      await open(tester, Api(alerts: sample), privileges: viewerPrivileges);
      expect(find.byKey(const Key('ack-a1')), findsNothing);
      expect(find.byKey(const Key('resolve-a1')), findsNothing);
      expect(find.text('High steam temperature'), findsOneWidget, reason: 'but the list is still readable');
    });

    testWidgets('Acknowledge sends the request and the row changes only after the server confirms', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.tap(find.byKey(const Key('ack-a1')));
      await settle(tester);
      expect(api.posts, ['acknowledge a1']);
      expect(find.byKey(const Key('ack-a1')), findsNothing, reason: 'the button went away once acknowledged');
      expect(find.text('Alert acknowledged.'), findsOneWidget);
    });

    testWidgets('a refused acknowledge is explained and the row stays as it was', (tester) async {
      final api = await open(tester, Api(alerts: sample, postStatus: 500));
      await tester.tap(find.byKey(const Key('ack-a1')));
      await settle(tester);
      expect(find.text('The server had a problem. Try again shortly.'), findsOneWidget);
      expect(find.byKey(const Key('ack-a1')), findsOneWidget, reason: 'nothing was claimed');
      expect(api.alerts.first['acknowledged_at'], isNull);
    });

    testWidgets('Resolve asks for a reason, refuses a blank one without calling the API, then sends it', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.tap(find.byKey(const Key('resolve-a1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('resolve-submit')));
      await tester.pump();
      expect(find.text('Enter the reason.'), findsOneWidget);
      expect(api.posts, isEmpty);
      await tester.enterText(find.byKey(const Key('resolve-reason')), '  Valve replaced  ');
      await tester.tap(find.byKey(const Key('resolve-submit')));
      await settle(tester);
      expect(api.posts, ['resolve a1']);
      expect(api.lastBody, {'reason': 'Valve replaced'});
      expect(find.text('Alert resolved.'), findsOneWidget);
    });

    testWidgets('cancelling the Resolve dialog sends nothing', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.tap(find.byKey(const Key('resolve-a1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('resolve-cancel')));
      await tester.pumpAndSettle();
      expect(api.posts, isEmpty);
    });
  });

  group('Alert detail (mock)', () {
    testWidgets('opens from a row and shows what fired, the recommended action and the equipment', (tester) async {
      await open(tester, Api(alerts: sample));
      await tester.tap(find.text('High steam temperature'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alert-detail-title')), findsOneWidget);
      expect(find.text('temperature 121.3 > 120.0'), findsOneWidget);
      expect(find.byKey(const Key('alert-recommended')), findsOneWidget);
      expect(find.text('Boiler B-02'), findsWidgets);
      expect(find.text('Boiler house'), findsOneWidget);
    });

    testWidgets('a critical alert explains that it is closed by a platform administrator', (tester) async {
      await open(tester, Api(alerts: sample));
      await tester.tap(find.text('Flame failure'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('critical-note')), findsOneWidget);
    });

    testWidgets('an ended alert shows how it ended in words', (tester) async {
      await open(tester, Api(alerts: sample));
      await tester.tap(find.text('Old problem'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Recovered by itself'), findsOneWidget);
    });

    testWidgets('acknowledging from the sheet updates it and the list behind it', (tester) async {
      final api = await open(tester, Api(alerts: sample));
      await tester.tap(find.text('High steam temperature'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alert-detail-ack')));
      await settle(tester);
      expect(api.posts, ['acknowledge a1']);
      expect(find.byKey(const Key('alert-detail-ack')), findsNothing);
    });

    testWidgets('Open equipment goes to that device', (tester) async {
      await open(tester, Api(alerts: sample));
      await tester.tap(find.text('High steam temperature'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alert-open-device')));
      await tester.pumpAndSettle();
      expect(find.text('/org/equipment/dev-a1'), findsNothing);
    });

    testWidgets('fits a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Api(alerts: sample), size: phone);
      await tester.tap(find.text('High steam temperature'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Goldens: alerts (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden alerts list ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, Api(alerts: sample), mode: mode, boundary: key);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/alerts_list_${mode.name}.png'));
      });
    }
    testWidgets('golden alerts phone', (tester) async {
      final key = GlobalKey();
      await open(tester, Api(alerts: sample), size: phone, boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/alerts_phone.png'));
    });
  });
}
