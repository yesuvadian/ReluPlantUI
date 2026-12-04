// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/equipment/data/equipment_repository.dart';
import 'package:relu_plant/features/equipment/domain/equipment_models.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';
import 'support/live_sim.dart';

/// Live integration: the real equipment list and detail against the real API.
/// Tests marked (sim) use the simulator's plant (six devices: three boilers and their spare controllers, with real
/// readings and a replaced controller); the others use the dev organization (one device that never reported).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<EquipmentRepository> repoFor(String email, String password) async {
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password})).data!['access_token'];
    dio.options.headers['Authorization'] = 'Bearer $t';
    return EquipmentRepository(dio);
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

  Future<void> until(WidgetTester tester, bool Function() done, {int ms = 8000}) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
  }

  void stop(ProviderContainer c, String id) {
    c.read(dashboardProvider.notifier).hide();
    c.read(equipmentDetailProvider(id).notifier).hide();
  }

  group('dev organization (one device that never reported)', () {
    testWidgets('LIVE-INT-80 the real list envelope maps and the page renders it', (tester) async {
      expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
      size(tester, const Size(1280, 900));
      final repo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final page = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      expect(page.total, greaterThanOrEqualTo(1));
      expect(page.items.first.id, isNotEmpty);
      final (key, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/equipment');
      await until(tester, () => find.byKey(const Key('table')).evaluate().isNotEmpty || find.byKey(const Key('table-cards')).evaluate().isNotEmpty);
      expect(find.text('Demo Boiler 1'), findsOneWidget);
      await shot(tester, key, 'live-int-80-dev-list');
      stop(c, 'x');
    });

    testWidgets('LIVE-INT-81 a device that never reported: no values, no invented zeros', (tester) async {
      size(tester, const Size(1280, 1100));
      final repo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      final page = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final row = page.items.firstWhere((r) => r.name == 'Demo Boiler 1');
      expect(row.runtimeTodaySeconds, isNull);
      final (key, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/equipment/${row.id}');
      await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
      expect(find.byKey(const Key('no-values')), findsOneWidget);
      expect(find.text('0.0 h'), findsNothing);
      await shot(tester, key, 'live-int-81-dev-detail-no-readings');
      stop(c, row.id);
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('LIVE-INT-82 SECURITY: a device id that does not exist answers 404 and the app says not available', (tester) async {
      size(tester, const Size(1280, 900));
      final (_, c) = await open(tester, 'dev.orgadmin@demo.local', livePassword, '/org/equipment/00000000-0000-0000-0000-000000000000');
      await until(tester, () => find.text('This equipment is not available to you').evaluate().isNotEmpty);
      expect(find.text('This equipment is not available to you'), findsOneWidget);
      stop(c, '00000000-0000-0000-0000-000000000000');
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('LIVE-INT-83 the real API answers the plain list without page parameters and the page envelope with them', (tester) async {
      final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
      final out = <String, Object?>{};
      await tester.runAsync(() async {
        final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.orgadmin@demo.local', 'password': livePassword})).data!['access_token'];
        final h = Options(headers: {'Authorization': 'Bearer $t'});
        out['plain'] = (await dio.get<dynamic>('/org/devices', options: h)).data is List;
        out['paged'] = (await dio.get<dynamic>('/org/devices', queryParameters: {'page': 1, 'page_size': 5}, options: h)).data is Map;
      });
      expect(out, {'plain': true, 'paged': true}, reason: 'the repository always sends page parameters for this reason');
    });
  });

  group('simulator plant (real readings)', () {
    testWidgets('LIVE-INT-84 (sim) the populated list: six devices with real health, mode and last reading', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1440, 900));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final page = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      expect(page.total, 6);
      final (key, c) = await open(tester, simEmail, simPassword, '/org/equipment');
      await until(tester, () => find.text('Boiler 2').evaluate().isNotEmpty);
      expect(find.text('Boiler 2'), findsOneWidget);
      expect(find.text('Offline'), findsWidgets);
      expect(find.text('Pending'), findsWidgets);
      await shot(tester, key, 'live-int-84-sim-list');
      stop(c, 'x');
    });

    testWidgets('LIVE-INT-85 (sim) the server filters: health and search narrow the real list', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final all = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final offline = (await tester.runAsync(() => repo.list(const EquipmentFilters(health: 'OFFLINE'), page: 1, pageSize: 20)))!;
      expect(offline.total, lessThan(all.total));
      expect(offline.items.every((r) => r.health == 'OFFLINE'), isTrue);
      final found = (await tester.runAsync(() => repo.list(const EquipmentFilters(q: 'Boiler 3'), page: 1, pageSize: 20)))!;
      expect(found.items.any((r) => r.name.startsWith('Boiler 3')), isTrue);
      final none = (await tester.runAsync(() => repo.list(const EquipmentFilters(q: 'zzz-no-such-device'), page: 1, pageSize: 20)))!;
      expect(none.total, 0);
    });

    testWidgets('LIVE-INT-86 (sim) paging with a small page size returns every device exactly once', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final ids = <String>[];
      var page = 1;
      await tester.runAsync(() async {
        while (true) {
          final p = await repo.list(const EquipmentFilters(), page: page, pageSize: 2);
          ids.addAll(p.items.map((r) => r.id));
          if (!p.hasMore) break;
          page++;
        }
      });
      expect(ids.length, 6);
      expect(ids.toSet().length, 6, reason: 'no device repeated or skipped between pages');
    });

    testWidgets('LIVE-INT-87 (sim) the real detail: latest values, parameters with units and precision, connectivity', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1280, 1200));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final boiler = list.items.firstWhere((r) => r.name == 'Boiler 2');
      final d = (await tester.runAsync(() => repo.detail(boiler.id)))!;
      expect(d.latestValues.keys, containsAll(['mode', 'temperature']));
      expect(d.parameters['temperature']!.precision, 1);
      expect(d.parameters['temperature']!.displayName, 'Water temperature');
      expect(d.operatingMode, isNotNull);
      expect(d.connectivity.lastContactAt, isNotNull);
      final (key, c) = await open(tester, simEmail, simPassword, '/org/equipment/${boiler.id}');
      await until(tester, () => find.text('Water temperature').evaluate().isNotEmpty);
      expect(find.text('Water temperature'), findsWidgets);
      expect(find.textContaining('\uFFFD'), findsNothing, reason: 'the real API sends the unit with a broken encoding; the app must not show it');
      await shot(tester, key, 'live-int-87-sim-detail');
      stop(c, boiler.id);
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('LIVE-INT-88 (sim) the real hourly trend for a device that reported: buckets with gaps', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final boiler = list.items.firstWhere((r) => r.name == 'Boiler 1 (spare controller)', orElse: () => list.items.firstWhere((r) => r.name == 'Boiler 2'));
      final t = (await tester.runAsync(() => repo.trend(boiler.id, DateRange.lastDays(1), orgOffset: const Duration(hours: 5, minutes: 30))))!;
      expect(t.fields, isNotEmpty);
      final f = t.fields.first;
      expect(f.buckets, isNotEmpty);
      expect(f.buckets.every((b) => b.count >= 0), isTrue);
      expect(f.buckets.where((b) => b.count == 0).every((b) => b.avg == null), isTrue, reason: 'an empty hour is a gap (null), never 0');
    });

    testWidgets('LIVE-INT-89 (sim) the real accepted-packet history is read by cursor and is newest first', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final boiler = list.items.firstWhere((r) => r.name == 'Boiler 2');
      final first = (await tester.runAsync(() => repo.history(boiler.id, limit: 5)))!;
      expect(first.items, isNotEmpty);
      for (var i = 1; i < first.items.length; i++) {
        expect(first.items[i - 1].receivedAt!.isAfter(first.items[i].receivedAt!) || first.items[i - 1].receivedAt == first.items[i].receivedAt, isTrue, reason: 'newest first');
      }
      if (first.hasMore) {
        final second = (await tester.runAsync(() => repo.history(boiler.id, cursor: first.nextCursor, limit: 5)))!;
        expect(second.items.map((e) => e.id).toSet().intersection(first.items.map((e) => e.id).toSet()), isEmpty, reason: 'the cursor does not repeat rows');
      }
    });

    testWidgets('LIVE-INT-90 (sim) SECURITY: the dev organization cannot open a simulator device (404)', (tester) async {
      if (!hasSimPlant) return;
      final simRepo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final simId = (await tester.runAsync(() => simRepo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!.items.first.id;
      final devRepo = (await tester.runAsync(() => repoFor('dev.orgadmin@demo.local', livePassword)))!;
      Object? error;
      await tester.runAsync(() async {
        try {
          await devRepo.detail(simId);
        } catch (e) {
          error = e;
        }
      });
      expect(error.toString(), contains('DEVICE_NOT_FOUND'), reason: 'another organization\'s device is never revealed');
    });

    testWidgets('LIVE-INT-91 (sim) a replaced controller shows as disabled with its reason in words', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1280, 1100));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final replaced = list.items.firstWhere((r) => r.status == 'REPLACED');
      expect(replaced.health, 'DISABLED');
      final (key, c) = await open(tester, simEmail, simPassword, '/org/equipment/${replaced.id}');
      await until(tester, () => find.byKey(const Key('equipment-reasons')).evaluate().isNotEmpty);
      expect(find.text('Why: Replaced'), findsOneWidget);
      await shot(tester, key, 'live-int-91-sim-replaced');
      stop(c, replaced.id);
      await tester.pump(const Duration(milliseconds: 10));
    });
  });

  group('simulator plant: history and health history', () {
    testWidgets('LIVE-INT-92 (sim) the real health history of a replaced controller ends in Disabled with the reason Replaced', (tester) async {
      if (!hasSimPlant) return;
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final replaced = list.items.firstWhere((r) => r.status == 'REPLACED');
      final page = (await tester.runAsync(() => repo.healthEvents(replaced.id)))!;
      expect(page.items, isNotEmpty);
      expect(page.items.first.to, 'DISABLED', reason: 'newest first: the replacement is the latest change');
      expect(page.items.first.reasons, contains('REPLACED'));
      expect(page.items.first.from, 'HEALTHY');
      for (var i = 1; i < page.items.length; i++) {
        expect(page.items[i - 1].at!.isAfter(page.items[i].at!) || page.items[i - 1].at == page.items[i].at, isTrue, reason: 'newest first');
      }
    });

    testWidgets('LIVE-INT-93 (sim) the app shows the real health history of the replaced controller', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1280, 1400));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final replaced = list.items.firstWhere((r) => r.status == 'REPLACED');
      final (key, c) = await open(tester, simEmail, simPassword, '/org/equipment/${replaced.id}');
      await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
      Finder scroll() => find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const Key('events-section')), 300, scrollable: scroll());
      await tester.tap(find.byKey(const Key('events-section')));
      await until(tester, () => find.byIcon(Icons.arrow_forward).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byIcon(Icons.arrow_forward).first, 300, scrollable: scroll());
      expect(find.byIcon(Icons.arrow_forward), findsWidgets);
      expect(find.textContaining('Replaced'), findsWidgets);
      await shot(tester, key, 'live-int-93-sim-health-history');
      stop(c, replaced.id);
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('LIVE-INT-94 (sim) the app shows real accepted packets with values and quality', (tester) async {
      if (!hasSimPlant) return;
      size(tester, const Size(1280, 1400));
      final repo = (await tester.runAsync(() => repoFor(simEmail, simPassword)))!;
      final list = (await tester.runAsync(() => repo.list(const EquipmentFilters(), page: 1, pageSize: 20)))!;
      final boiler = list.items.firstWhere((r) => r.name == 'Boiler 2');
      final (key, c) = await open(tester, simEmail, simPassword, '/org/equipment/${boiler.id}');
      await until(tester, () => find.byKey(const Key('equipment-name')).evaluate().isNotEmpty);
      Finder scroll() => find.descendant(of: find.byKey(const Key('equipment-detail-scroll')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const Key('history-section')), 300, scrollable: scroll());
      await tester.tap(find.byKey(const Key('history-section')));
      await until(tester, () => find.textContaining('temperature:').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.textContaining('temperature:').first, 300, scrollable: scroll());
      expect(find.textContaining('temperature:'), findsWidgets);
      expect(find.text('Good'), findsWidgets);
      await shot(tester, key, 'live-int-94-sim-history');
      stop(c, boiler.id);
      await tester.pump(const Duration(milliseconds: 10));
    });
  });

  test('type guard', () => expect(EquipmentRow, isNotNull));
}
