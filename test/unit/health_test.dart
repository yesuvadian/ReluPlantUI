// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/health/data/health_repository.dart';
import 'package:relu_plant/features/health/domain/health_models.dart';
import 'package:relu_plant/features/health/presentation/health_controller.dart';
import 'package:relu_plant/features/health/presentation/health_page.dart';

import '../support/app_harness.dart';
import '../support/fixtures.dart';
import '../support/health_fixtures.dart';
import '../support/rig.dart';
import '../support/scripted_adapter.dart';

Rig rig(Handler h) {
  final r = Rig(ScriptedAdapter(h))..signIn();
  r.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules, privileges: orgPrivileges);
  return r;
}

void main() {
  group('Health models (mock)', () {
    test('REAL shape: a device row maps health, reasons, since and last reading', () {
      final d = DeviceHealth.fromJson(healthRowJson());
      expect(d.name, 'Boiler 2');
      expect(d.health, 'OFFLINE');
      expect(d.reasons, ['OFFLINE']);
      expect(d.since, isNotNull);
      expect(d.lastRecordedAt, isNotNull);
    });

    test('a device that never reported has no last reading (null, not now)', () {
      expect(DeviceHealth.fromJson(healthRowJson(last: null)).lastRecordedAt, isNull);
    });

    test('REAL shape: a pending device carries several reasons', () {
      final d = DeviceHealth.fromJson(healthRowJson(health: 'PENDING', reasons: ['PENDING_UNVERIFIED', 'NO_VALID_TELEMETRY']));
      expect(d.reasons, hasLength(2));
    });

    test('an organization summary is organization wide and has a status', () {
      final s = HealthSummary.fromJson({'scope': 'ORGANIZATION', 'status': 'RED', 'active_devices': 5, 'healthy_devices': 0, 'unhealthy_devices': 5, 'uncertain_devices': 0});
      expect(s.isOrganizationWide, isTrue);
      expect(s.status, 'RED');
      expect(s.unhealthy, 5);
    });

    test('SECURITY: a YOUR_DEVICES summary is not organization wide and carries no organization status', () {
      final s = HealthSummary.fromJson({'scope': 'YOUR_DEVICES', 'active_devices': 2, 'healthy_devices': 2});
      expect(s.isOrganizationWide, isFalse);
      expect(s.status, isNull);
    });

    test('a log row maps a health transition into its two sides', () {
      final e = LogEntry.fromJson(logRowsJson()[0]);
      expect(e.isHealth, isTrue);
      expect(e.transition, ('HEALTHY', 'OFFLINE'));
      expect(e.kindLabel, 'Health changed');
    });

    test('a log row for an alert is not a transition and keeps its severity and alert id', () {
      final e = LogEntry.fromJson(logRowsJson()[2]);
      expect(e.isAlert, isTrue);
      expect(e.transition, isNull);
      expect(e.severity, 'CRITICAL');
      expect(e.alertId, 'a1');
      expect(e.kindLabel, 'Alert opened');
    });

    test('an unknown log kind is shown in words, not dropped', () {
      expect(LogEntry.fromJson({'id': 'x', 'kind': 'SOMETHING_NEW', 'summary': 's'}).kindLabel, 'Something New');
    });

    test('a summary without an arrow is not a transition', () {
      expect(LogEntry.fromJson({'id': 'x', 'kind': 'HEALTH', 'summary': 'just text'}).transition, isNull);
      expect(LogEntry.fromJson({'id': 'x', 'kind': 'HEALTH', 'summary': '-> OFFLINE'}).transition, isNull);
    });

    test('missing optional fields do not crash', () {
      final e = LogEntry.fromJson({'id': 'x'});
      expect(e.summary, '');
      expect(e.at, isNull);
    });
  });

  group('Wording (mock)', () {
    test('reasons and durations read as words', () {
      expect(HealthTestHook.reason('NO_VALID_TELEMETRY'), 'No Valid Telemetry');
      expect(HealthTestHook.reason('OFFLINE'), 'Offline');
      final now = DateTime(2026, 12, 4, 12);
      expect(HealthTestHook.since_(null, now), '-');
      expect(HealthTestHook.since_(now.subtract(const Duration(seconds: 10)), now), 'just now');
      expect(HealthTestHook.since_(now.subtract(const Duration(minutes: 7)), now), '7 min');
      expect(HealthTestHook.since_(now.subtract(const Duration(hours: 3)), now), '3 h');
      expect(HealthTestHook.since_(now.subtract(const Duration(days: 5)), now), '5 d');
    });
  });

  group('HealthRepository (mock)', () {
    test('devices always sends page and page_size, and filters', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, healthPageJson([healthRowJson()])));
      final r = await HealthRepository(dioWith(a)).devices(q: ' boiler ', status: 'OFFLINE', page: 2, pageSize: 20);
      final q = a.requests.single.queryParameters;
      expect(q, {'q': 'boiler', 'status': 'OFFLINE', 'page': 2, 'page_size': 20});
      expect(r.page.items, hasLength(1));
      expect(r.summary.isOrganizationWide, isTrue);
    });

    test('the summary of the answer is kept with the page', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, healthPageJson([healthRowJson(), healthRowJson(id: 'd2', health: 'HEALTHY')], status: 'RED')));
      final r = await HealthRepository(dioWith(a)).devices(page: 1, pageSize: 20);
      expect(r.summary.status, 'RED');
      expect(r.summary.healthy, 1);
      expect(r.summary.unhealthy, 1);
    });

    test('SECURITY: a limited-access answer keeps its YOUR_DEVICES scope', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, healthPageJson([healthRowJson()], scope: 'YOUR_DEVICES', status: null)));
      final r = await HealthRepository(dioWith(a)).devices(page: 1, pageSize: 20);
      expect(r.summary.isOrganizationWide, isFalse);
    });

    test('logs are read by cursor and a range goes as from and to with an offset', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, logPageJson(logRowsJson(), more: true, next: 'c2')));
      final range = DateRange(from: DateTime.utc(2026, 12, 1), to: DateTime.utc(2026, 12, 4));
      final p = await HealthRepository(dioWith(a)).logs(range: range, orgOffset: const Duration(hours: 5, minutes: 30), cursor: 'c1');
      final q = a.requests.single.queryParameters;
      expect(q['cursor'], 'c1');
      expect(q['from'], endsWith('+05:30'));
      expect(q['to'], endsWith('+05:30'));
      expect(p.nextCursor, 'c2');
      expect(p.items, hasLength(3));
    });

    test('errors are typed', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(403, envelope('PRIVILEGE_REQUIRED')));
      await expectLater(HealthRepository(dioWith(a)).devices(page: 1, pageSize: 20), throwsA(predicate((e) => e.toString().contains('PRIVILEGE_REQUIRED'))));
    });
  });

  group('HealthController (mock)', () {
    test('loads the first page with its summary, then the next', () async {
      final r = rig((o) {
        final p = o.queryParameters['page'] as int;
        return ScriptedReply(200, healthPageJson([for (var i = 0; i < 20; i++) healthRowJson(id: 'p${p}_$i')], total: 30, more: p < 2, page: p));
      });
      addTearDown(r.dispose);
      final c = r.container.read(healthProvider.notifier);
      await c.reload();
      expect(r.container.read(healthProvider).summary, isNotNull);
      await c.next();
      expect(r.container.read(healthProvider).paged.items, hasLength(40));
    });

    test('a filter goes to the server and starts from page 1', () async {
      final seen = <Map<String, dynamic>>[];
      final r = rig((o) {
        seen.add(Map.of(o.queryParameters));
        return ScriptedReply(200, healthPageJson([healthRowJson()]));
      });
      addTearDown(r.dispose);
      r.container.read(healthProvider.notifier).setFilters(status: 'OFFLINE');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(seen.last['status'], 'OFFLINE');
      expect(seen.last['page'], 1);
    });

    test('SAFETY: a slow answer from before a filter change cannot overwrite the new list', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, healthPageJson([healthRowJson(id: 'new', name: 'Filtered')]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(healthProvider.notifier);
      final first = c.reload();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c.setFilters(status: 'HEALTHY');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      slow.complete(ScriptedReply(200, healthPageJson([healthRowJson(id: 'old', name: 'Stale')])));
      await first;
      expect(r.container.read(healthProvider).paged.items.single.name, 'Filtered');
    });

    test('a failed reload keeps the rows and records the error', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, healthPageJson([healthRowJson()])));
      addTearDown(r.dispose);
      final c = r.container.read(healthProvider.notifier);
      await c.reload();
      down = true;
      await c.reload();
      expect(r.container.read(healthProvider).paged.items, hasLength(1));
      expect(r.container.read(healthProvider).paged.error?.status, 503);
    });

    test('SECURITY: sign-out clears health and the log', () async {
      final r = rig((o) => o.path == '/org/logs' ? ScriptedReply(200, logPageJson(logRowsJson())) : ScriptedReply(200, healthPageJson([healthRowJson()])));
      addTearDown(r.dispose);
      await r.container.read(healthProvider.notifier).reload();
      await r.container.read(logsProvider.notifier).reload();
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.container.read(healthProvider).paged.items, isEmpty);
      expect(r.container.read(logsProvider).items, isEmpty);
    });
  });

  group('LogsController (mock)', () {
    test('loads the first cursor page, then appends the next with the cursor', () async {
      final cursors = <Object?>[];
      final r = rig((o) {
        cursors.add(o.queryParameters['cursor']);
        return o.queryParameters['cursor'] == null ? ScriptedReply(200, logPageJson(logRowsJson(), more: true, next: 'c2')) : ScriptedReply(200, logPageJson([{'id': 'l9', 'kind': 'HEALTH', 'summary': 'A -> B'}]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(logsProvider.notifier);
      await c.reload();
      await c.more();
      final s = r.container.read(logsProvider);
      expect(s.items, hasLength(4));
      expect(s.hasMore, isFalse);
      expect(cursors, [null, 'c2']);
    });

    test('more with nothing more does not call the server', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, logPageJson(logRowsJson()));
      });
      addTearDown(r.dispose);
      final c = r.container.read(logsProvider.notifier);
      await c.reload();
      await c.more();
      expect(calls, 1);
    });

    test('choosing a range reloads from the start with from and to', () async {
      final seen = <Map<String, dynamic>>[];
      final r = rig((o) {
        seen.add(Map.of(o.queryParameters));
        return ScriptedReply(200, logPageJson(logRowsJson()));
      });
      addTearDown(r.dispose);
      r.container.read(logsProvider.notifier).setRange(DateRange.lastDays(7));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(seen.last['from'], isNotNull);
      expect(seen.last.containsKey('cursor'), isFalse);
    });

    test('SAFETY: an old slow answer cannot overwrite a newer one', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, logPageJson([{'id': 'new', 'kind': 'HEALTH', 'summary': 'A -> B'}]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(logsProvider.notifier);
      final first = c.reload();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await c.reload();
      slow.complete(ScriptedReply(200, logPageJson([{'id': 'old', 'kind': 'HEALTH', 'summary': 'X -> Y'}])));
      await first;
      expect(r.container.read(logsProvider).items.single.id, 'new');
    });

    test('a failure keeps the earlier entries', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, logPageJson(logRowsJson())));
      addTearDown(r.dispose);
      final c = r.container.read(logsProvider.notifier);
      await c.reload();
      down = true;
      await c.reload();
      expect(r.container.read(logsProvider).items, hasLength(3));
      expect(r.container.read(logsProvider).error?.status, 503);
    });
  });
}
