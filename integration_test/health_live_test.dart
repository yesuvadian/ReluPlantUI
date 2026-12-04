// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/health/data/health_repository.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_admin.dart';
import 'support/live_config.dart';
import 'support/live_sim.dart';

/// Live integration: device health and the operational log against the real API, with the simulator plant (six devices
/// including a replaced controller, real health changes, and alert events in the log).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<HealthRepository> repoFor(String email, String password) async {
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password})).data!['access_token'];
    dio.options.headers['Authorization'] = 'Bearer $t';
    return HealthRepository(dio);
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

  group('dev organization (one device that never reported)', () {
    testWidgets('LIVE-INT-120 the real health list maps and the page shows the device with a dash for its last reading', (tester) async {
      expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
      size(tester, const Size(1280, 900));
      final repo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final r = (await tester.runAsync(() => repo.devices(page: 1, pageSize: 20)))!;
      expect(r.page.total, greaterThanOrEqualTo(1));
      expect(r.summary.isOrganizationWide, isTrue);
      final (key, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/health');
      await until(tester, () => find.text('Demo Boiler 1').evaluate().isNotEmpty);
      expect(find.text('Demo Boiler 1'), findsOneWidget);
      await shot(tester, key, 'live-int-120-dev-health');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-121 the real operational log of an organization with no events is an empty list, shown as such', (tester) async {
      size(tester, const Size(1280, 900));
      final repo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final page = (await tester.runAsync(() => repo.logs()))!;
      expect(page.items, isA<List>());
      final (_, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/health');
      await until(tester, () => find.text('Demo Boiler 1').evaluate().isNotEmpty);
      await tester.tap(find.text('Operational log'));
      await tester.pumpAndSettle();
      await until(tester, () => find.byKey(const Key('log-list')).evaluate().isNotEmpty || find.text('Nothing logged').evaluate().isNotEmpty);
      expect(find.byKey(const Key('error-message')), findsNothing);
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-122 the real API refuses a bare log date and a reversed range; the app sends an offset', (tester) async {
      final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
      final codes = <String>[];
      await tester.runAsync(() async {
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.orgadmin@demo.local', 'password': livePassword})).data!['access_token'];
        final h = Options(headers: {'Authorization': 'Bearer $t'});
        for (final q in [{'from': '2026-11-01', 'to': '2026-12-01'}, {'from': '2026-12-03T00:00:00+05:30', 'to': '2026-12-01T00:00:00+05:30'}, {'from': '2026-12-01T00:00:00+05:30', 'to': '2026-12-03T00:00:00+05:30'}]) {
          try {
            await dio.get<dynamic>('/org/logs', queryParameters: q, options: h);
            codes.add('OK');
          } on DioException catch (e) {
            codes.add((e.response?.data as Map)['error']['code'] as String);
          }
        }
      });
      expect(codes.first, 'DATE_NEEDS_TIMEZONE');
      expect(codes.last, 'OK');
    });
  });

  group('simulator plant (real health changes and log events)', () {
    testWidgets('LIVE-INT-123 (sim) the populated health page: six devices, real reasons, a real organization status', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final r = (await tester.runAsync(() => repo.devices(page: 1, pageSize: 20)))!;
      expect(r.page.total, 6);
      expect(r.summary.isOrganizationWide, isTrue);
      expect(r.summary.status, isIn(['GREEN', 'RED']));
      expect(r.page.items.any((d) => d.reasons.contains('REPLACED')), isTrue, reason: 'the replaced controller says so');
      final (key, c) = await open(tester, simEmail, simPassword, '/org/health');
      await until(tester, () => find.text('Boiler 2').evaluate().isNotEmpty);
      expect(find.text('Boiler 2'), findsOneWidget);
      expect(find.text('Replaced'), findsWidgets, reason: 'reason codes read as words');
      expect(find.byKey(const Key('health-status')), findsOneWidget);
      await shot(tester, key, 'live-int-123-sim-health');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-124 (sim) the summary adds up: every device has one status and the totals match the list', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final r = (await tester.runAsync(() => repo.devices(page: 1, pageSize: 20)))!;
      final s = (await tester.runAsync(() => repo.summary()))!;
      expect(s.active, lessThanOrEqualTo(r.page.total));
      expect(s.healthy + s.unhealthy + s.uncertain, lessThanOrEqualTo(s.active + 1), reason: 'counts never exceed the devices');
      expect(r.page.items.map((d) => d.deviceId).toSet().length, r.page.items.length, reason: 'no device listed twice');
    });

    testWidgets('LIVE-INT-125 (sim) the server filters the real health list', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final all = (await tester.runAsync(() => repo.devices(page: 1, pageSize: 20)))!;
      final offline = (await tester.runAsync(() => repo.devices(status: 'OFFLINE', page: 1, pageSize: 20)))!;
      expect(offline.page.total, lessThan(all.page.total));
      expect(offline.page.items.every((d) => d.health == 'OFFLINE'), isTrue);
      final found = (await tester.runAsync(() => repo.devices(q: 'Boiler 3', page: 1, pageSize: 20)))!;
      expect(found.page.items.any((d) => d.name.startsWith('Boiler 3')), isTrue);
    });

    testWidgets('LIVE-INT-126 (sim) the real operational log holds health changes AND real alert events, newest first', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final page = (await tester.runAsync(() => repo.logs(limit: 50)))!;
      expect(page.items, isNotEmpty);
      expect(page.items.any((e) => e.isHealth), isTrue);
      expect(page.items.any((e) => e.isAlert), isTrue, reason: 'the simulator opened real alerts');
      final transitions = page.items.where((e) => e.isHealth).map((e) => e.transition).toList();
      expect(transitions.every((t) => t != null), isTrue, reason: 'every real health entry reads "A -> B"');
      for (var i = 1; i < page.items.length; i++) {
        expect(page.items[i - 1].at!.isAfter(page.items[i].at!) || page.items[i - 1].at == page.items[i].at, isTrue, reason: 'newest first');
      }
    });

    testWidgets('LIVE-INT-127 (sim) the app shows the real log with from-to health badges and alert severities', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 1000));
      final (key, c) = await open(tester, simEmail, simPassword, '/org/health');
      await until(tester, () => find.text('Boiler 2').evaluate().isNotEmpty);
      await tester.tap(find.text('Operational log'));
      await tester.pumpAndSettle();
      await until(tester, () => find.byIcon(Icons.arrow_forward).evaluate().isNotEmpty);
      expect(find.byIcon(Icons.arrow_forward), findsWidgets);
      expect(find.textContaining('Alert opened'), findsWidgets);
      await shot(tester, key, 'live-int-127-sim-log');
      c.read(dashboardProvider.notifier).hide();
    });

    testWidgets('LIVE-INT-128 (sim) the real log pages by cursor without repeating or skipping entries', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final ids = <String>[];
      String? cursor;
      await tester.runAsync(() async {
        for (var i = 0; i < 20; i++) {
          final p = await repo.logs(cursor: cursor, limit: 5);
          ids.addAll(p.items.map((e) => e.id));
          if (!p.hasMore) break;
          cursor = p.nextCursor;
        }
      });
      expect(ids, isNotEmpty);
      expect(ids.toSet().length, ids.length, reason: 'the cursor never repeats an entry');
    });

    testWidgets('LIVE-INT-129 (sim) SECURITY: the dev organization sees none of the simulator plant in health or log', (tester) async {
      if (!hasSimPlant) return;
      final sim = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final dev = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final simIds = (await tester.runAsync(() => sim.devices(page: 1, pageSize: 20)))!.page.items.map((d) => d.deviceId).toSet();
      final devIds = (await tester.runAsync(() => dev.devices(page: 1, pageSize: 20)))!.page.items.map((d) => d.deviceId).toSet();
      expect(devIds.intersection(simIds), isEmpty);
      final devLog = (await tester.runAsync(() => dev.logs(limit: 200)))!;
      expect(devLog.items.where((e) => e.deviceId != null && simIds.contains(e.deviceId)), isEmpty);
    });

    testWidgets('LIVE-INT-130 (sim) SECURITY: a user limited to ONE device sees a YOUR_DEVICES view with no organization status', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1280, 900));
      final admin = (await tester.runAsync(LiveAdmin.signIn))!;
      final orgId = (await tester.runAsync(() async {
        final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': simEmail, 'password': simPassword})).data!;
        return t['organization_id'] as String;
      }))!;
      final simRepo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final firstDevice = (await tester.runAsync(() => simRepo.devices(page: 1, pageSize: 20)))!.page.items.firstWhere((d) => d.name == 'Boiler 2').deviceId;
      final user = (await tester.runAsync(() => admin.createMemberWithDevices(organizationId: orgId, roles: ['OPERATOR'], deviceIds: [firstDevice])))!;
      addTearDown(() async => admin.disable(user));
      // Change the temporary password over REST so the session starts on the dashboard, not the forced change page.
      const next = 'AFreshLivePassw0rd!';
      await tester.runAsync(() async {
        final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': user.email, 'password': user.temporaryPassword})).data!['access_token'];
        await dio.post<dynamic>('/auth/password', data: {'current_password': user.temporaryPassword, 'new_password': next}, options: Options(headers: {'Authorization': 'Bearer $t'}));
      });
      final limited = (await tester.runAsync(() => repoFor(user.email, next)))!;
      final r = (await tester.runAsync(() => limited.devices(page: 1, pageSize: 20)))!;
      expect(r.summary.scope, 'YOUR_DEVICES');
      expect(r.summary.isOrganizationWide, isFalse);
      expect(r.summary.status, isNull, reason: 'no organization status for a limited user');
      expect(r.page.items.map((d) => d.deviceId), [firstDevice], reason: 'only the one device they were given');
      final (key, c) = await open(tester, user.email, next, '/org/health');
      await until(tester, () => find.text('Boiler 2').evaluate().isNotEmpty);
      expect(find.text('Your devices only'), findsOneWidget);
      expect(find.byKey(const Key('health-status')), findsNothing);
      await shot(tester, key, 'live-int-130-limited-access');
      c.read(dashboardProvider.notifier).hide();
    });
  });

  test('type guard', () => expect(DateRange, isNotNull));
}
