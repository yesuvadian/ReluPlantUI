// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/features/dashboard/data/dashboard_repository.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';

import '../support/fixtures.dart';
import '../support/rig.dart';
import '../support/scripted_adapter.dart';
import '../support/summary_fixtures.dart';

Rig rig(Handler h) {
  final r = Rig(ScriptedAdapter(h))..signIn();
  r.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules);
  return r;
}

void main() {
  group('DashboardController (mock)', () {
    test('load fetches the summary once and records when', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, summaryJson());
      });
      addTearDown(r.dispose);
      await r.container.read(dashboardProvider.notifier).load();
      final s = r.container.read(dashboardProvider);
      expect(calls, 1);
      expect(s.summary!.kpis.equipment, 20);
      expect(s.loading, isFalse);
      expect(s.lastUpdated, isNotNull);
    });

    test('changing a filter reloads with it; setting the same filter does nothing', () async {
      final queries = <Map<String, dynamic>>[];
      final r = rig((o) {
        queries.add(Map.of(o.queryParameters));
        return ScriptedReply(200, summaryJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier);
      c.setFilters(const DashboardFilters(deviceType: 'BOILER'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      c.setFilters(const DashboardFilters(deviceType: 'BOILER'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(queries, hasLength(1));
      expect(queries.single['device_type'], 'BOILER');
    });

    test('SAFETY: a slow answer from before a filter change cannot overwrite the new figures', () async {
      final slow = Completer<ScriptedReply>();
      var n = 0;
      final r = rig((o) {
        n++;
        return n == 1 ? slow.future : ScriptedReply(200, summaryJson(equipment: 5, healthy: 5, unhealthy: 0, offline: 0));
      });
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier);
      final first = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c.setFilters(const DashboardFilters(siteId: 's2'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      slow.complete(ScriptedReply(200, summaryJson(equipment: 99)));
      await first;
      expect(r.container.read(dashboardProvider).summary!.kpis.equipment, 5, reason: 'the stale 99 was discarded');
    });

    test('a failed refresh keeps the last figures and records the error (stale, not blank)', () async {
      var down = false;
      final r = rig((o) => down ? ScriptedReply(503, envelope('UNAVAILABLE')) : ScriptedReply(200, summaryJson()));
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier);
      await c.load();
      down = true;
      await c.load();
      final s = r.container.read(dashboardProvider);
      expect(s.summary!.kpis.equipment, 20, reason: 'last good figures remain');
      expect(s.error?.status, 503);
      expect(s.lastUpdated, isNotNull);
    });

    test('a first load that fails has no figures and an error (the page shows retry)', () async {
      final r = rig((o) => ScriptedReply(500, envelope('INTERNAL_ERROR')));
      addTearDown(r.dispose);
      await r.container.read(dashboardProvider.notifier).load();
      final s = r.container.read(dashboardProvider);
      expect(s.summary, isNull);
      expect(s.error, isNotNull);
    });

    test('polling refreshes while visible and stops when hidden', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, summaryJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier)..pollInterval = const Duration(milliseconds: 40);
      c.show();
      // Wait for the condition, not for a fixed time: a loaded machine must not make this test flaky.
      for (var i = 0; i < 200 && calls < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(calls, greaterThanOrEqualTo(3), reason: 'it keeps polling while the page is shown');
      c.hide();
      await Future<void>.delayed(const Duration(milliseconds: 100)); // let a request already in flight finish
      final at = calls;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(calls, at, reason: 'no polling once hidden or backgrounded');
    });

    test('polling never overlaps a running request', () async {
      var concurrent = 0, peak = 0;
      final r = rig((o) async {
        concurrent++;
        if (concurrent > peak) peak = concurrent;
        await Future<void>.delayed(const Duration(milliseconds: 90));
        concurrent--;
        return ScriptedReply(200, summaryJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier)..pollInterval = const Duration(milliseconds: 20);
      c.show();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      c.hide();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(peak, 1, reason: 'never two requests for the same screen at once');
    });

    test('SECURITY: sign-out clears the figures and stops polling (the next user never sees them)', () async {
      var calls = 0;
      final r = rig((o) {
        calls++;
        return ScriptedReply(200, summaryJson());
      });
      addTearDown(r.dispose);
      final c = r.container.read(dashboardProvider.notifier)..pollInterval = const Duration(milliseconds: 30);
      c.show();
      for (var i = 0; i < 200 && r.container.read(dashboardProvider).summary == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(r.container.read(dashboardProvider).summary, isNotNull);
      await r.container.read(sessionProvider.notifier).signOut();
      await Future<void>.delayed(const Duration(milliseconds: 100)); // let a request already in flight finish
      expect(r.container.read(dashboardProvider).summary, isNull);
      final at = calls;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(calls, at, reason: 'polling stopped on sign-out');
    });
  });
}
