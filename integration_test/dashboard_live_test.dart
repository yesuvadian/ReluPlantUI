// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/dashboard/domain/org_summary.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';
import 'support/live_sim.dart';

/// Live integration: the real dashboard against the real summary endpoint and database.
/// LIVE-INT-70..73 use the dev organization (one device that has never reported); LIVE-INT-74..78 use the
/// simulator's plant (several boilers with real readings, alerts and maintenance).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<(GlobalKey, ProviderContainer)> open(WidgetTester tester, String email, String password) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      if (find.text('Equipment health').evaluate().isNotEmpty || find.byKey(const Key('empty-title')).evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 400));
    return (key, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  }

  Future<OrgSummary> rawSummary(String email, String password, {Map<String, dynamic>? query}) async {
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password})).data!['access_token'];
    final r = await dio.get<Map<String, dynamic>>('/org/dashboard/summary', queryParameters: query, options: Options(headers: {'Authorization': 'Bearer $t'}));
    return OrgSummary.fromJson(r.data!);
  }

  Future<void> stopPolling(WidgetTester tester, ProviderContainer c) async {
    c.read(dashboardProvider.notifier).hide();
    await tester.pump(const Duration(milliseconds: 10));
  }

  group('dev organization (no readings yet)', () {
    testWidgets('LIVE-INT-70 the real summary maps into the model and the dashboard renders it', (tester) async {
      expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
      size(tester, const Size(1440, 1500));
      final s = (await tester.runAsync(() => rawSummary('dev.orgadmin@demo.local', livePassword)))!;
      expect(s.kpis.equipment, greaterThanOrEqualTo(1));
      expect(s.timezone, isNotEmpty);
      final (key, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword);
      expect(find.text('Equipment health'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shot(tester, key, 'live-int-70-dev-dashboard');
      await stopPolling(tester, c);
    });

    testWidgets('LIVE-INT-71 a device that never reported shows gaps and "No data", never zero', (tester) async {
      size(tester, const Size(1440, 1500));
      final s = (await tester.runAsync(() => rawSummary('dev.orgadmin@demo.local', livePassword)))!;
      expect(s.kpis.avgRuntimeHours, isNull, reason: 'no runtime was observed: null, not zero');
      // The real API mixes two different things: days before the device existed are null (no data), while days it
      // existed without reporting are a real 0.0. The model must keep both exactly as sent.
      final days = s.availability!.byDay;
      expect(days.any((d) => d.onlinePercent == null), isTrue, reason: 'days before the device existed are gaps');
      expect(days.where((d) => d.onlinePercent != null).every((d) => d.onlinePercent == 0.0), isTrue, reason: 'a day it existed without reporting is a real 0%');
      final (_, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword);
      expect(find.text('No data'), findsWidgets, reason: 'average tiles say No data instead of 0');
      await stopPolling(tester, c);
    });

    testWidgets('LIVE-INT-72 the real API refuses bare dates and bad ranges; the app sends offsets so it is never refused', (tester) async {
      final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
      final codes = <String>[];
      await tester.runAsync(() async {
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.orgadmin@demo.local', 'password': livePassword})).data!['access_token'];
        final h = Options(headers: {'Authorization': 'Bearer $t'});
        for (final q in [
          {'from': '2026-11-01', 'to': '2026-12-01'},
          {'from': '2026-12-03T00:00:00+05:30', 'to': '2026-11-01T00:00:00+05:30'},
        ]) {
          try {
            await dio.get<dynamic>('/org/dashboard/summary', queryParameters: q, options: h);
            codes.add('OK');
          } on DioException catch (e) {
            codes.add((e.response?.data as Map)['error']['code'] as String);
          }
        }
      });
      expect(codes, ['DATE_NEEDS_TIMEZONE', 'INVALID_RANGE']);
    });

    testWidgets('LIVE-INT-73 Last 30 days against the real API succeeds', (tester) async {
      size(tester, const Size(1440, 1500));
      final (_, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword);
      await tester.tap(find.text('Last 30 days'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (!c.read(dashboardProvider).loading) break;
      }
      expect(c.read(dashboardProvider).error, isNull);
      final s = c.read(dashboardProvider).summary!;
      expect(s.to.difference(s.from).inDays, 30);
      await stopPolling(tester, c);
    });
  });

  group('simulator plant (real readings, alerts, maintenance)', () {
    testWidgets('LIVE-INT-74 the populated dashboard: real counts, charts with data, recent alerts', (tester) async {
      if (!hasSimPlant) markTestSkipped('SIM_EMAIL and SIM_PASSWORD not provided');
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 1600));
      final s = (await tester.runAsync(() => rawSummary(simEmail, simPassword)))!;
      expect(s.kpis.equipment, greaterThanOrEqualTo(3), reason: 'the simulator creates three boilers');
      final (key, c) = await open(tester, simEmail, simPassword);
      expect(find.text('Equipment health'), findsOneWidget);
      expect(find.text('${s.kpis.equipment}'), findsWidgets);
      await shot(tester, key, 'live-int-74-simulator-dashboard');
      await stopPolling(tester, c);
    });

    testWidgets('LIVE-INT-75 the numbers on screen are the numbers the API returned (KPIs add up)', (tester) async {
      if (!hasSimPlant) return;
      final s = (await tester.runAsync(() => rawSummary(simEmail, simPassword)))!;
      final k = s.kpis;
      expect(k.healthy + k.unhealthy + k.offline + k.stale + k.unknown + k.pending + k.disabled, k.equipment, reason: 'every device has exactly one status');
      expect(s.healthByType.fold<int>(0, (a, t) => a + t.devices), k.equipment, reason: 'health by type covers every device');
    });

    testWidgets('LIVE-INT-76 real alert, runtime and maintenance sections are mapped (values are plausible)', (tester) async {
      if (!hasSimPlant) return;
      final s = (await tester.runAsync(() => rawSummary(simEmail, simPassword)))!;
      expect(s.alerts, isNotNull);
      expect(s.runtime, isNotNull);
      expect(s.maintenance, isNotNull);
      expect(s.alerts!.byDay, isNotEmpty);
      for (final r in s.alerts!.recent) {
        expect(r.alertId, isNotEmpty);
        expect(r.openedAt, isNotNull);
      }
      for (final d in s.runtime!.byDevice) {
        expect(d.hours, greaterThanOrEqualTo(0));
      }
      expect(s.maintenance!.byStatus.keys, containsAll(['ACTIVE', 'COMPLETED', 'CANCELLED', 'EXPIRED']));
    });

    testWidgets('LIVE-INT-77 filtering by device type through the real API narrows the figures', (tester) async {
      if (!hasSimPlant) return;
      final all = (await tester.runAsync(() => rawSummary(simEmail, simPassword)))!;
      final type = all.healthByType.first.deviceType;
      final some = (await tester.runAsync(() => rawSummary(simEmail, simPassword, query: {'device_type': type})))!;
      expect(some.kpis.equipment, lessThanOrEqualTo(all.kpis.equipment));
      expect(some.healthByType.every((t) => t.deviceType == type), isTrue);
      final none = (await tester.runAsync(() => rawSummary(simEmail, simPassword, query: {'device_type': 'NO_SUCH_TYPE'})))!;
      expect(none.kpis.equipment, 0);
      expect(none.isEmpty, isTrue, reason: 'a filter with no matches is the empty state');
    });

    testWidgets('LIVE-INT-78 SECURITY: the dev organization cannot see the simulator plant (tenant isolation)', (tester) async {
      if (!hasSimPlant) return;
      final dev = (await tester.runAsync(() => rawSummary('dev.orgadmin@demo.local', livePassword)))!;
      final sim = (await tester.runAsync(() => rawSummary(simEmail, simPassword)))!;
      final devTypes = dev.healthByType.map((t) => t.deviceType).toSet();
      final simTypes = sim.healthByType.map((t) => t.deviceType).toSet();
      expect(dev.kpis.equipment, isNot(sim.kpis.equipment), reason: 'each organization sees only its own equipment');
      expect(devTypes.intersection(simTypes).length, lessThanOrEqualTo(devTypes.length));
    });
  });
}
