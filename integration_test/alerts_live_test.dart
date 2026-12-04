// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/features/alerts/data/alerts_repository.dart';
import 'package:relu_plant/features/alerts/domain/alert_models.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';
import 'support/live_sim.dart';

/// Live integration: the real alerts screen against the real API, with real alerts from the simulator plant.
///
/// LIVE-INT-100..105 read what the simulator already produced (two resolved alerts). LIVE-INT-106..109 need an ACTIVE
/// critical alert: run `tool/sim/open_alert.py` first (it plays a boiler controller sending readings above the rule's
/// limit); without one those tests are reported as skipped, never as passed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<AlertsRepository> repoFor(String email, String password) async {
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password})).data!['access_token'];
    dio.options.headers['Authorization'] = 'Bearer $t';
    return AlertsRepository(dio);
  }

  Future<(GlobalKey, ProviderContainer)> open(WidgetTester tester, String email, String password, String route) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      if (find.byKey(const Key('filter-refresh')).evaluate().isNotEmpty) break;
    }
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    c.read(dashboardProvider.notifier).hide();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
    await tester.pump();
    return (key, c);
  }

  Future<void> until(WidgetTester tester, bool Function() done, {int ms = 10000}) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
  }

  /// The simulator plant's current ACTIVE critical alert, if `open_alert.py` has opened one.
  Future<OrgAlert?> activeCritical(AlertsRepository repo) async {
    final page = await repo.list(const AlertFilters(status: 'ACTIVE', critical: true), page: 1, pageSize: 20);
    return page.items.isEmpty ? null : page.items.first;
  }

  group('dev organization (no alerts)', () {
    testWidgets('LIVE-INT-100 the real alerts endpoint answers an empty page and the app shows the empty state', (tester) async {
      expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
      size(tester, const Size(1280, 900));
      final repo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final page = (await tester.runAsync(() => repo.list(const AlertFilters(), page: 1, pageSize: 20)))!;
      expect(page.total, 0);
      final (key, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/alerts');
      await until(tester, () => find.text('No alerts').evaluate().isNotEmpty);
      expect(find.text('No alerts'), findsOneWidget);
      await shot(tester, key, 'live-int-100-dev-empty');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-101 the real API refuses bad dates for alerts (opened_from needs an offset)', (tester) async {
      final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
      final codes = <String>[];
      await tester.runAsync(() async {
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.orgadmin@demo.local', 'password': livePassword})).data!['access_token'];
        final h = Options(headers: {'Authorization': 'Bearer $t'});
        for (final q in [{'opened_from': '2026-11-01', 'page': 1}, {'opened_from': '2026-11-01T00:00:00+05:30', 'opened_to': '2026-12-01T00:00:00+05:30', 'page': 1}]) {
          try {
            await dio.get<dynamic>('/org/alerts', queryParameters: q, options: h);
            codes.add('OK');
          } on DioException catch (e) {
            codes.add((e.response?.data as Map)['error']['code'] as String);
          }
        }
      });
      expect(codes, ['DATE_NEEDS_TIMEZONE', 'OK'], reason: 'the app always sends an offset, so it is never refused');
    });
  });

  group('simulator plant: alerts that already happened', () {
    testWidgets('LIVE-INT-102 (sim) the populated list shows the two real resolved alerts with their severity', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final all = (await tester.runAsync(() => repo.list(const AlertFilters(), page: 1, pageSize: 20)))!;
      expect(all.items.length, greaterThanOrEqualTo(2));
      final (key, c) = await open(tester, simEmail, simPassword, '/org/alerts');
      await until(tester, () => find.text('Boiler 1 water temperature high').evaluate().isNotEmpty);
      expect(find.text('Boiler 1 water temperature high'), findsWidgets);
      expect(find.text('Boiler 1 left in manual'), findsWidgets);
      expect(find.text('Critical'), findsWidgets);
      expect(find.text('Resolved'), findsWidgets);
      await shot(tester, key, 'live-int-102-sim-alerts');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-103 (sim) the real detail of a resolved critical alert: what fired it, the recommended action, how it ended', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final all = (await tester.runAsync(() => repo.list(const AlertFilters(critical: true, status: 'RESOLVED'), page: 1, pageSize: 20)))!;
      final a = all.items.first;
      expect(a.trigger!.text, contains('temperature'));
      expect(a.trigger!.text, contains('>'));
      expect(a.recommendedAction, isNotNull);
      expect(a.resolutionText, 'Recovered by itself');
      final (key, c) = await open(tester, simEmail, simPassword, '/org/alerts');
      await until(tester, () => find.text(a.title).evaluate().isNotEmpty);
      await tester.tap(find.text(a.title).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alert-detail-title')), findsOneWidget);
      expect(find.textContaining('Recovered by itself'), findsOneWidget);
      expect(find.byKey(const Key('alert-recommended')), findsOneWidget);
      expect(find.textContaining('\uFFFD'), findsNothing, reason: 'the real message has a broken degree sign; the app must not show garbage');
      await shot(tester, key, 'live-int-103-sim-detail');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-104 (sim) SAFETY: the real API refuses to acknowledge a resolved alert and changes nothing', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final resolved = (await tester.runAsync(() => repo.list(const AlertFilters(status: 'RESOLVED'), page: 1, pageSize: 20)))!.items.first;
      Object? error;
      await tester.runAsync(() async {
        try {
          await repo.acknowledge(resolved.id);
        } catch (e) {
          error = e;
        }
      });
      expect(error.toString(), contains('ALERT_NOT_ACTIVE'));
      final after = (await tester.runAsync(() => repo.list(const AlertFilters(status: 'RESOLVED'), page: 1, pageSize: 20)))!.items.firstWhere((a) => a.id == resolved.id);
      expect(after.isAcknowledged, isFalse, reason: 'the refused request changed nothing');
    });

    testWidgets('LIVE-INT-105 (sim) SECURITY: the dev organization cannot see or touch the simulator alerts', (tester) async {
      if (!hasSimPlant) return;
      final simRepo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final simAlert = (await tester.runAsync(() => simRepo.list(const AlertFilters(), page: 1, pageSize: 20)))!.items.first;
      final devRepo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      Object? error;
      await tester.runAsync(() async {
        try {
          await devRepo.acknowledge(simAlert.id);
        } catch (e) {
          error = e;
        }
      });
      expect(error.toString(), contains('ALERT_NOT_FOUND'), reason: "another organization's alert is never revealed");
    });
  });

  group('simulator plant: a real ACTIVE critical alert (needs tool/sim/open_alert.py)', () {
    testWidgets('LIVE-INT-106 (sim) the real critical alert raises the critical banner in the real app', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final alert = await tester.runAsync(() => activeCritical(repo));
      if (alert == null) {
        markTestSkipped('no ACTIVE critical alert: run tool/sim/open_alert.py first');
        return;
      }
      final (key, c) = await open(tester, simEmail, simPassword, '/org/alerts');
      await until(tester, () => c.read(inboxProvider).connected && find.byKey(const Key('critical-banner')).evaluate().isNotEmpty);
      expect(find.byKey(const Key('critical-banner')), findsOneWidget, reason: 'a real critical alert from a real device reading');
      await shot(tester, key, 'live-int-106-real-critical-banner');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-107 (sim) SAFETY: the real critical alert has no Resolve button, and the real API refuses to resolve it', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final alert = await tester.runAsync(() => activeCritical(repo));
      if (alert == null) {
        markTestSkipped('no ACTIVE critical alert: run tool/sim/open_alert.py first');
        return;
      }
      expect(alert.canResolve, isFalse);
      Object? error;
      await tester.runAsync(() async {
        try {
          await repo.resolve(alert.id, reason: 'live test');
        } catch (e) {
          error = e;
        }
      });
      expect(error.toString(), contains('CRITICAL_DISPOSITION_APPROVAL_REQUIRED'), reason: 'the app hides Resolve for this alert because the API refuses it');
      final (_, c) = await open(tester, simEmail, simPassword, '/org/alerts');
      await until(tester, () => find.byKey(Key('ack-${alert.id}')).evaluate().isNotEmpty);
      expect(find.byKey(Key('resolve-${alert.id}')), findsNothing);
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-108 (sim) THE REAL LOOP: acknowledge the real critical alert from the banner; the real API confirms and the banner clears', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final alert = await tester.runAsync(() => activeCritical(repo));
      if (alert == null || alert.isAcknowledged) {
        markTestSkipped('no unacknowledged ACTIVE critical alert: run tool/sim/open_alert.py first');
        return;
      }
      final (key, c) = await open(tester, simEmail, simPassword, '/org/alerts');
      await until(tester, () => find.byKey(const Key('critical-banner-ack')).evaluate().isNotEmpty);
      expect(find.byKey(const Key('critical-banner-ack')), findsOneWidget);
      await tester.tap(find.byKey(const Key('critical-banner-ack')));
      await until(tester, () => find.byKey(const Key('critical-banner')).evaluate().isEmpty, ms: 15000);
      expect(find.byKey(const Key('critical-banner')), findsNothing, reason: 'the banner cleared only after the real server confirmed');
      final after = (await tester.runAsync(() => repo.list(const AlertFilters(critical: true), page: 1, pageSize: 20)))!.items.firstWhere((a) => a.id == alert.id);
      expect(after.isAcknowledged, isTrue, reason: 'the real alert is now acknowledged on the server');
      expect(after.acknowledgedBy, isNotNull);
      await shot(tester, key, 'live-int-108-real-acknowledged');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-109 (sim) a second acknowledge of the same real alert is refused with ALERT_ALREADY_ACKNOWLEDGED', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final alert = await tester.runAsync(() async {
        final p = await repo.list(const AlertFilters(status: 'ACTIVE', critical: true), page: 1, pageSize: 20);
        return p.items.where((a) => a.isAcknowledged).firstOrNull;
      });
      if (alert == null) {
        markTestSkipped('no acknowledged ACTIVE critical alert: run LIVE-INT-108 after open_alert.py first');
        return;
      }
      Object? error;
      await tester.runAsync(() async {
        try {
          await repo.acknowledge(alert.id);
        } catch (e) {
          error = e;
        }
      });
      expect(error.toString(), contains('ALERT_ALREADY_ACKNOWLEDGED'));
    });
  });

  test('type guard', () => expect(InboxController, isNotNull));
}
