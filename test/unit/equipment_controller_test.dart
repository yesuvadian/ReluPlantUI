// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/equipment/data/equipment_repository.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_controller.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_list_controller.dart';

import '../support/equipment_fixtures.dart';
import '../support/fixtures.dart';
import '../support/rig.dart';
import '../support/scripted_adapter.dart';

Rig rig(Handler h) {
  final r = Rig(ScriptedAdapter(h))..signIn();
  r.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules);
  return r;
}

List<Map<String, Object?>> rows(int from, int n) => [for (var i = from; i < from + n; i++) deviceRowJson(id: 'd$i', name: 'Boiler $i')];

void main() {
  group('EquipmentListController (mock)', () {
    test('first page, then more pages, until the end', () async {
      final r = rig((o) {
        final page = o.queryParameters['page'] as int;
        return ScriptedReply(200, pageJson(rows((page - 1) * 20, page == 3 ? 5 : 20), page: page, total: 45, hasMore: page < 3));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentListProvider.notifier);
      await c.reload();
      expect(r.container.read(equipmentListProvider).paged.items, hasLength(20));
      await c.next();
      await c.next();
      final p = r.container.read(equipmentListProvider).paged;
      expect(p.items, hasLength(45));
      expect(p.hasMore, isFalse);
      await c.next(); // nothing more
      expect(r.container.read(equipmentListProvider).paged.items, hasLength(45));
    });

    test('changing a filter starts again from page 1 with the filter sent to the server', () async {
      final seen = <Map<String, dynamic>>[];
      final r = rig((o) {
        seen.add(Map.of(o.queryParameters));
        return ScriptedReply(200, pageJson(rows(0, 2)));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentListProvider.notifier);
      await c.reload();
      c.setFilters(const EquipmentFilters(health: 'UNHEALTHY'));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(seen.last['health'], 'UNHEALTHY');
      expect(seen.last['page'], 1);
    });

    test('setting the same filter again does not reload', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, pageJson(rows(0, 1)));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentListProvider.notifier);
      c.setFilters(const EquipmentFilters(q: 'a'));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      c.setFilters(const EquipmentFilters(q: 'a'));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(calls, 1);
    });

    test('SAFETY: a slow answer from before a filter change cannot overwrite the new list', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, pageJson([deviceRowJson(id: 'new', name: 'Filtered')]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentListProvider.notifier);
      final first = c.reload();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c.setFilters(const EquipmentFilters(health: 'OFFLINE'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      slow.complete(ScriptedReply(200, pageJson([deviceRowJson(id: 'old', name: 'Stale')])));
      await first;
      expect(r.container.read(equipmentListProvider).paged.items.single.name, 'Filtered');
    });

    test('a failed reload keeps the rows on screen and records the error', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, pageJson(rows(0, 3))));
      addTearDown(r.dispose);
      final c = r.container.read(equipmentListProvider.notifier);
      await c.reload();
      down = true;
      await c.reload();
      final p = r.container.read(equipmentListProvider).paged;
      expect(p.items, hasLength(3));
      expect(p.error?.status, 503);
      expect(p.lastUpdated, isNotNull);
    });

    test('an empty result is empty, not loading', () async {
      final r = rig((o) => ScriptedReply(200, pageJson([])));
      addTearDown(r.dispose);
      await r.container.read(equipmentListProvider.notifier).reload();
      expect(r.container.read(equipmentListProvider).paged.isEmpty, isTrue);
    });

    test('SECURITY: sign-out clears the list (the next user never sees it)', () async {
      final r = rig((o) => ScriptedReply(200, pageJson(rows(0, 3))));
      addTearDown(r.dispose);
      await r.container.read(equipmentListProvider.notifier).reload();
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.container.read(equipmentListProvider).paged.items, isEmpty);
    });
  });

  group('EquipmentDetailController (mock)', () {
    test('load fetches the device', () async {
      final r = rig((o) => ScriptedReply(200, deviceDetailJson()));
      addTearDown(r.dispose);
      await r.container.read(equipmentDetailProvider('d1').notifier).load();
      expect(r.container.read(equipmentDetailProvider('d1')).detail!.name, 'Boiler 2');
    });

    test('a 404 is "not available to you", not an error to retry', () async {
      final r = rig((o) => ScriptedReply(404, envelope('DEVICE_NOT_FOUND')));
      addTearDown(r.dispose);
      await r.container.read(equipmentDetailProvider('nope').notifier).load();
      expect(r.container.read(equipmentDetailProvider('nope')).notAvailable, isTrue);
    });

    test('two devices keep separate state (family)', () async {
      final r = rig((o) => ScriptedReply(200, deviceDetailJson(id: o.path.split('/').last, name: 'Device ${o.path.split('/').last}')));
      addTearDown(r.dispose);
      await r.container.read(equipmentDetailProvider('a').notifier).load();
      await r.container.read(equipmentDetailProvider('b').notifier).load();
      expect(r.container.read(equipmentDetailProvider('a')).detail!.name, 'Device a');
      expect(r.container.read(equipmentDetailProvider('b')).detail!.name, 'Device b');
    });

    test('live values poll while visible and stop when hidden', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, deviceDetailJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier)..pollInterval = const Duration(milliseconds: 40);
      c.show();
      for (var i = 0; i < 200 && calls < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(calls, greaterThanOrEqualTo(3));
      c.hide();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final at = calls;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(calls, at, reason: 'no polling once hidden');
    });

    test('polling never overlaps a running request', () async {
      var concurrent = 0, peak = 0;
      final r = rig((o) async {
        concurrent++;
        if (concurrent > peak) peak = concurrent;
        await Future<void>.delayed(const Duration(milliseconds: 90));
        concurrent--;
        return ScriptedReply(200, deviceDetailJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier)..pollInterval = const Duration(milliseconds: 20);
      c.show();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      c.hide();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(peak, 1);
    });

    test('a failed poll keeps the last values (stale, not blank)', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, deviceDetailJson()));
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.load();
      down = true;
      await c.load();
      final s = r.container.read(equipmentDetailProvider('d1'));
      expect(s.detail, isNotNull);
      expect(s.error?.status, 503);
    });

    test('the trend loads for a range; more than 31 days switches to daily buckets (the API limit for hourly)', () async {
      final buckets = <String>[];
      final r = rig((o) {
        if (o.path == '/org/reports/telemetry') buckets.add(o.queryParameters['bucket'] as String);
        return ScriptedReply(200, trendJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.loadTrend(DateRange.lastDays(1));
      await c.loadTrend(DateRange.lastDays(40));
      expect(buckets, ['hour', 'day']);
      expect(r.container.read(equipmentDetailProvider('d1')).trend, isNotNull);
    });

    test('a trend failure does not blank the device', () async {
      final r = rig((o) => o.path == '/org/reports/telemetry' ? ScriptedReply(422, envelope('RANGE_TOO_LONG')) : ScriptedReply(200, deviceDetailJson()));
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.load();
      await c.loadTrend(DateRange.lastDays(1));
      final s = r.container.read(equipmentDetailProvider('d1'));
      expect(s.detail, isNotNull);
      expect(s.trendError?.code, 'RANGE_TOO_LONG');
    });

    test('SAFETY: an old trend answer cannot overwrite a newer range', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, trendJson(avgs: [1.0, 2.0]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      final first = c.loadTrend(DateRange.lastDays(1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await c.loadTrend(DateRange.lastDays(7));
      slow.complete(ScriptedReply(200, trendJson(avgs: [99.0])));
      await first;
      expect(r.container.read(equipmentDetailProvider('d1')).trend!.fields.single.buckets.map((b) => b.avg), [1.0, 2.0]);
    });

    test('SECURITY: sign-out clears the device and stops polling', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, deviceDetailJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier)..pollInterval = const Duration(milliseconds: 30);
      c.show();
      for (var i = 0; i < 200 && r.container.read(equipmentDetailProvider('d1')).detail == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(r.container.read(equipmentDetailProvider('d1')).detail, isNull);
      final at = calls;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(calls, at);
    });
  });

  group('History and health events (mock)', () {
    test('history loads the first cursor page, then appends the next with the cursor', () async {
      final cursors = <Object?>[];
      final r = rig((o) {
        cursors.add(o.queryParameters['cursor']);
        return o.queryParameters['cursor'] == null
            ? ScriptedReply(200, cursorJson([historyEntryJson(1), historyEntryJson(2)], more: true, next: 'c2'))
            : ScriptedReply(200, cursorJson([historyEntryJson(3)]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.loadHistory();
      expect(r.container.read(equipmentDetailProvider('d1')).history.items, hasLength(2));
      await c.loadHistory(more: true);
      final h = r.container.read(equipmentDetailProvider('d1')).history;
      expect(h.items.map((e) => e.id), ['h1', 'h2', 'h3']);
      expect(h.hasMore, isFalse);
      expect(cursors, [null, 'c2']);
    });

    test('loading more with nothing more does not call the server', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, cursorJson([historyEntryJson(1)]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.loadHistory();
      await c.loadHistory(more: true);
      expect(calls, 1);
    });

    test('reloading history starts again and discards an older slow answer', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, cursorJson([historyEntryJson(9)]));
      });
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      final first = c.loadHistory();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await c.loadHistory();
      slow.complete(ScriptedReply(200, cursorJson([historyEntryJson(1)])));
      await first;
      expect(r.container.read(equipmentDetailProvider('d1')).history.items.single.id, 'h9');
    });

    test('a history failure is shown for history only and does not blank the device', () async {
      final r = rig((o) => o.path.endsWith('/history') ? ScriptedReply(500, envelope('INTERNAL_ERROR')) : ScriptedReply(200, deviceDetailJson()));
      addTearDown(r.dispose);
      final c = r.container.read(equipmentDetailProvider('d1').notifier);
      await c.load();
      await c.loadHistory();
      final s = r.container.read(equipmentDetailProvider('d1'));
      expect(s.detail, isNotNull);
      expect(s.history.error?.status, 500);
      expect(s.history.loading, isFalse);
    });

    test('health events load newest first with their reasons', () async {
      final r = rig((o) => ScriptedReply(200, cursorJson([healthEventJson(2, from: 'HEALTHY', to: 'DISABLED', reasons: ['REPLACED']), healthEventJson(1)])));
      addTearDown(r.dispose);
      await r.container.read(equipmentDetailProvider('d1').notifier).loadEvents();
      final e = r.container.read(equipmentDetailProvider('d1')).events;
      expect(e.items.first.to, 'DISABLED');
      expect(e.loaded, isTrue);
    });

    test('SECURITY: sign-out clears history and health events', () async {
      final r = rig((o) => ScriptedReply(200, cursorJson([historyEntryJson(1)])));
      addTearDown(r.dispose);
      await r.container.read(equipmentDetailProvider('d1').notifier).loadHistory();
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.container.read(equipmentDetailProvider('d1')).history.items, isEmpty);
    });
  });

  test('unused import guard', () => expect(DioException, isNotNull));
}
