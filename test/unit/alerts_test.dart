// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/alerts/data/alerts_repository.dart';
import 'package:relu_plant/features/alerts/domain/alert_models.dart';
import 'package:relu_plant/features/alerts/presentation/alerts_controller.dart';
import 'package:relu_plant/features/alerts/presentation/alerts_page.dart';

import '../support/alert_fixtures.dart';
import '../support/app_harness.dart';
import '../support/equipment_fixtures.dart' show pageJson;
import '../support/fixtures.dart';
import '../support/rig.dart';
import '../support/scripted_adapter.dart';

Rig rig(Handler h, {Set<String> privileges = orgPrivileges}) {
  final r = Rig(ScriptedAdapter(h))..signIn();
  r.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules, privileges: privileges);
  return r;
}

void main() {
  group('OrgAlert (mock)', () {
    test('REAL shape: maps title, severity, device, site, trigger and recommended action', () {
      final a = OrgAlert.fromJson(alertJson(critical: true, severity: 'CRITICAL'));
      expect(a.title, 'Boiler 1 water temperature high');
      expect(a.severity, 'CRITICAL');
      expect(a.critical, isTrue);
      expect(a.deviceName, 'Boiler 1');
      expect(a.site, 'Boiler house');
      expect(a.trigger!.text, 'temperature 121.3 > 120.0');
      expect(a.recommendedAction, contains('thermostat'));
    });

    test('lifecycle: active, acknowledged, resolved', () {
      expect(OrgAlert.fromJson(alertJson()).lifecycle, 'ACTIVE');
      expect(OrgAlert.fromJson(alertJson(acknowledgedAt: '2026-12-03T11:00:00+00:00')).lifecycle, 'ACKNOWLEDGED');
      expect(OrgAlert.fromJson(alertJson(status: 'RESOLVED', resolvedAt: '2026-12-03T12:00:00+00:00')).lifecycle, 'RESOLVED');
    });

    test('acknowledge is offered only to an active alert nobody has acknowledged', () {
      expect(OrgAlert.fromJson(alertJson()).canAcknowledge, isTrue);
      expect(OrgAlert.fromJson(alertJson(acknowledgedAt: '2026-12-03T11:00:00+00:00')).canAcknowledge, isFalse);
      expect(OrgAlert.fromJson(alertJson(status: 'RESOLVED')).canAcknowledge, isFalse);
    });

    test('SAFETY: a critical alert cannot be resolved by an organization user (the API refuses it)', () {
      expect(OrgAlert.fromJson(alertJson(critical: true, severity: 'CRITICAL')).canResolve, isFalse);
      expect(OrgAlert.fromJson(alertJson()).canResolve, isTrue);
      expect(OrgAlert.fromJson(alertJson(status: 'RESOLVED')).canResolve, isFalse);
    });

    test('resolution reasons read as words', () {
      expect(OrgAlert.fromJson(alertJson(status: 'RESOLVED', reason: 'RECOVERY_CONDITION')).resolutionText, 'Recovered by itself');
      expect(OrgAlert.fromJson(alertJson(status: 'RESOLVED', reason: 'MANUAL_FIX')).resolutionText, 'Manual Fix');
      expect(OrgAlert.fromJson(alertJson()).resolutionText, isNull);
    });

    test('trigger operators read as symbols; no trigger is null, never "null"', () {
      expect(const AlertTrigger(field: 't', value: 5, operator: 'LT', threshold: 10).text, 't 5 < 10');
      expect(const AlertTrigger(field: 't', value: 5, operator: 'GTE', threshold: 3).text, 't 5 >= 3');
      expect(const AlertTrigger().text, isNull);
      expect(OrgAlert.fromJson({...alertJson(), 'trigger': null}).trigger, isNull);
    });

    test('missing optional fields do not crash', () {
      final a = OrgAlert.fromJson({'id': 'x', 'status': 'ACTIVE'});
      expect(a.title, '');
      expect(a.severity, isNull);
      expect(a.critical, isFalse);
      expect(a.openedAt, isNull);
    });

    test('a missing device name falls back to the device id', () {
      expect(OrgAlert.fromJson({...alertJson(), 'device_name': null}).deviceName, 'dev-a1');
    });

    test('the time is shown or a dash', () {
      expect(AlertsTestHook.time(null), '-');
      expect(AlertsTestHook.time(DateTime(2026, 12, 3, 9, 5)), '2026-12-03 09:05');
    });
  });

  group('AlertsRepository (mock)', () {
    test('the list always sends page and page_size, and dates as opened_from and opened_to with an offset', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, pageJson([alertJson()])));
      final range = DateRange(from: DateTime.utc(2026, 11, 26), to: DateTime.utc(2026, 12, 3));
      await AlertsRepository(dioWith(a)).list(AlertFilters(q: ' temp ', status: 'ACTIVE', severity: 'CRITICAL', range: range), page: 2, pageSize: 20, orgOffset: const Duration(hours: 5, minutes: 30));
      final q = a.requests.single.queryParameters;
      expect(q['page'], 2);
      expect(q['page_size'], 20);
      expect(q['q'], 'temp');
      expect(q['status'], 'ACTIVE');
      expect(q['severity'], 'CRITICAL');
      expect(q['opened_from'], endsWith('+05:30'));
      expect(q['opened_to'], endsWith('+05:30'));
      expect(q.containsKey('from'), isFalse, reason: 'this endpoint names them opened_from / opened_to');
    });

    test('no filters sends only the page parameters', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, pageJson([])));
      await AlertsRepository(dioWith(a)).list(const AlertFilters(), page: 1, pageSize: 20);
      expect(a.requests.single.queryParameters, {'page': 1, 'page_size': 20});
    });

    test('acknowledge posts to the alert and returns the updated alert', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, alertJson(acknowledgedAt: '2026-12-03T11:00:00+00:00')));
      final r = await AlertsRepository(dioWith(a)).acknowledge('a1');
      expect(a.requests.single.method, 'POST');
      expect(a.requests.single.path, '/org/alerts/a1/acknowledge');
      expect(r.isAcknowledged, isTrue);
    });

    test('resolve sends the reason', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, alertJson(status: 'RESOLVED', resolvedAt: '2026-12-03T12:00:00+00:00')));
      await AlertsRepository(dioWith(a)).resolve('a1', reason: 'Valve replaced');
      expect(a.requests.single.data, {'reason': 'Valve replaced'});
    });

    test('the API refusals are typed', () async {
      for (final code in ['ALERT_ALREADY_ACKNOWLEDGED', 'ALERT_NOT_ACTIVE', 'CRITICAL_DISPOSITION_APPROVAL_REQUIRED', 'ALERT_NOT_FOUND']) {
        final a = ScriptedAdapter((o) => ScriptedReply(409, envelope(code)));
        await expectLater(AlertsRepository(dioWith(a)).acknowledge('a1'), throwsA(predicate((e) => e.toString().contains(code))), reason: code);
      }
    });

    test('filters compare by value', () {
      expect(const AlertFilters(status: 'ACTIVE'), const AlertFilters(status: 'ACTIVE'));
      expect(const AlertFilters(status: 'ACTIVE').copyWith(clearStatus: true), const AlertFilters());
    });
  });

  group('AlertsController (mock)', () {
    test('loads pages and appends the next', () async {
      final r = rig((o) {
        final p = o.queryParameters['page'] as int;
        return ScriptedReply(200, pageJson([for (var i = 0; i < 20; i++) alertJson(id: 'p${p}_$i')], page: p, total: 40, hasMore: p < 2));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      await c.next();
      expect(r.container.read(alertsProvider).paged.items, hasLength(40));
      expect(r.container.read(alertsProvider).paged.hasMore, isFalse);
    });

    test('changing a filter reloads from page 1 with the filter sent to the server', () async {
      final seen = <Map<String, dynamic>>[];
      final r = rig((o) {
        seen.add(Map.of(o.queryParameters));
        return ScriptedReply(200, pageJson([alertJson()]));
      });
      addTearDown(r.dispose);
      r.container.read(alertsProvider.notifier).setFilters(const AlertFilters(severity: 'CRITICAL'));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(seen.last['severity'], 'CRITICAL');
      expect(seen.last['page'], 1);
    });

    test('SAFETY: acknowledge shows a pending state and the row changes only after the server confirms', () async {
      final gate = Completer<void>();
      final r = rig((o) async {
        if (o.method == 'POST') {
          await gate.future;
          return ScriptedReply(200, alertJson(acknowledgedAt: '2026-12-03T11:00:00+00:00'));
        }
        return ScriptedReply(200, pageJson([alertJson()]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final pending = c.acknowledge('a1');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(r.container.read(alertsProvider).pending, {'a1'});
      expect(r.container.read(alertsProvider).paged.items.single.isAcknowledged, isFalse, reason: 'nothing claimed before the server answered');
      gate.complete();
      expect(await pending, isNull);
      expect(r.container.read(alertsProvider).paged.items.single.isAcknowledged, isTrue);
      expect(r.container.read(alertsProvider).pending, isEmpty);
    });

    test('SAFETY: a second acknowledge while one is running sends nothing', () async {
      final gate = Completer<void>();
      var posts = 0;
      final r = rig((o) async {
        if (o.method == 'POST') {
          posts++;
          await gate.future;
          return ScriptedReply(200, alertJson(acknowledgedAt: '2026-12-03T11:00:00+00:00'));
        }
        return ScriptedReply(200, pageJson([alertJson()]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final first = c.acknowledge('a1');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await c.acknowledge('a1');
      gate.complete();
      await first;
      expect(posts, 1);
    });

    test('SAFETY: a failed acknowledge changes nothing and returns the error', () async {
      final r = rig((o) => o.method == 'POST' ? ScriptedReply(500, envelope('INTERNAL_ERROR')) : ScriptedReply(200, pageJson([alertJson()])));
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final err = await c.acknowledge('a1');
      expect(err?.status, 500);
      expect(r.container.read(alertsProvider).paged.items.single.isAcknowledged, isFalse);
      expect(r.container.read(alertsProvider).pending, isEmpty, reason: 'the button works again');
    });

    test('someone else acknowledged first: the user is told and the list takes the server version', () async {
      var acked = false;
      final r = rig((o) {
        if (o.method == 'POST') {
          acked = true;
          return ScriptedReply(409, envelope('ALERT_ALREADY_ACKNOWLEDGED'));
        }
        return ScriptedReply(200, pageJson([alertJson(acknowledgedAt: acked ? '2026-12-03T10:59:00+00:00' : null)]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final err = await c.acknowledge('a1');
      expect(err?.code, 'ALERT_ALREADY_ACKNOWLEDGED');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(r.container.read(alertsProvider).paged.items.single.isAcknowledged, isTrue, reason: 'reloaded from the server');
    });

    test('resolve needs a reason; a blank one never reaches the server', () async {
      var posts = 0;
      final r = rig((o) {
        if (o.method == 'POST') posts++;
        return ScriptedReply(200, pageJson([alertJson()]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final err = await c.resolve('a1', '   ');
      expect(err?.code, 'REASON_REQUIRED');
      expect(posts, 0);
    });

    test('resolve sends the trimmed reason and updates the row after confirmation', () async {
      Object? body;
      final r = rig((o) {
        if (o.method == 'POST') {
          body = o.data;
          return ScriptedReply(200, alertJson(status: 'RESOLVED', resolvedAt: '2026-12-03T12:00:00+00:00', reason: 'MANUAL'));
        }
        return ScriptedReply(200, pageJson([alertJson()]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      expect(await c.resolve('a1', '  Valve replaced  '), isNull);
      expect(body, {'reason': 'Valve replaced'});
      expect(r.container.read(alertsProvider).paged.items.single.isActive, isFalse);
    });

    test('a critical alert that the API refuses to resolve reports CRITICAL_DISPOSITION_APPROVAL_REQUIRED', () async {
      final r = rig((o) => o.method == 'POST' ? ScriptedReply(409, envelope('CRITICAL_DISPOSITION_APPROVAL_REQUIRED')) : ScriptedReply(200, pageJson([alertJson(critical: true, severity: 'CRITICAL')])));
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      final err = await c.resolve('a1', 'because');
      expect(err?.code, 'CRITICAL_DISPOSITION_APPROVAL_REQUIRED');
      expect(r.container.read(alertsProvider).paged.items.single.isActive, isTrue);
    });

    test('SAFETY: a slow list answer from before a filter change cannot overwrite the new list', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, pageJson([alertJson(id: 'new', title: 'Filtered')]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      final first = c.reload();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c.setFilters(const AlertFilters(status: 'ACTIVE'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      slow.complete(ScriptedReply(200, pageJson([alertJson(id: 'old', title: 'Stale')])));
      await first;
      expect(r.container.read(alertsProvider).paged.items.single.title, 'Filtered');
    });

    test('a failed reload keeps the rows and records the error', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, pageJson([alertJson(), alertJson(id: 'a2')])));
      addTearDown(r.dispose);
      final c = r.container.read(alertsProvider.notifier);
      await c.reload();
      down = true;
      await c.reload();
      expect(r.container.read(alertsProvider).paged.items, hasLength(2));
      expect(r.container.read(alertsProvider).paged.error?.status, 503);
    });

    test('SECURITY: sign-out clears the alerts', () async {
      final r = rig((o) => ScriptedReply(200, pageJson([alertJson()])));
      addTearDown(r.dispose);
      await r.container.read(alertsProvider.notifier).reload();
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.container.read(alertsProvider).paged.items, isEmpty);
    });
  });
}
