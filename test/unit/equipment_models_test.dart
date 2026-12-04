// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/equipment/data/equipment_repository.dart';
import 'package:relu_plant/features/equipment/domain/equipment_models.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_page.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_list_page.dart';

import '../support/app_harness.dart';
import '../support/equipment_fixtures.dart';
import '../support/scripted_adapter.dart';

void main() {
  group('Equipment models (mock)', () {
    test('a list row maps health, mode, site and runtime', () {
      final r = EquipmentRow.fromJson(deviceRowJson());
      expect(r.name, 'Boiler 1');
      expect(r.health, 'HEALTHY');
      expect(r.operatingMode, 'AUTO');
      expect(r.site, 'Main Plant');
      expect(r.runtimeTodayHours, 16.0);
    });

    test('REAL shape: no site and no runtime are null, never zero', () {
      final r = EquipmentRow.fromJson(deviceRowJson(site: null, runtime: null));
      expect(r.site, isNull);
      expect(r.runtimeTodaySeconds, isNull);
      expect(r.runtimeTodayHours, isNull);
    });

    test('a device without a name falls back to its hardware id', () {
      expect(EquipmentRow.fromJson({...deviceRowJson(), 'name': ''}).name, 'HW-d1');
      expect(EquipmentRow.fromJson({...deviceRowJson(), 'name': null}).name, 'HW-d1');
    });

    test('a detail maps type, model, health reasons, latest values and parameters', () {
      final d = EquipmentDetail.fromJson(deviceDetailJson(health: 'OFFLINE'));
      expect(d.deviceTypeName, 'Hot-water boiler');
      expect(d.modelName, 'Boiler controller');
      expect(d.health, 'OFFLINE');
      expect(d.healthReasons, ['NO_RECENT_DATA']);
      expect(d.latestValues['temperature'], 82.84);
      expect(d.parameters['temperature']!.displayName, 'Water temperature');
      expect(d.operatingMode, 'AUTO', reason: 'the parameter flagged operating_mode');
      expect(d.activeAlerts, 1);
      expect(d.site, 'Main Plant');
    });

    test('SECURITY: without alert access the detail has no alert counts (null, not zero)', () {
      final d = EquipmentDetail.fromJson(deviceDetailJson(alerts: false));
      expect(d.activeAlerts, isNull);
      expect(d.criticalAlerts, isNull);
    });

    test('active maintenance is mapped', () {
      final d = EquipmentDetail.fromJson(deviceDetailJson(maintenance: {'id': 'm1', 'type': 'INSPECTION', 'status': 'ACTIVE', 'started_at': '2026-12-03T09:00:00+00:00', 'expected_end_at': '2026-12-03T11:00:00+00:00'}));
      expect(d.maintenance!.type, 'INSPECTION');
    });

    test('REGRESSION (found with live data): a broken unit (mojibake) is dropped, a good one kept', () {
      final broken = ParameterInfo.fromJson('t', {'display_name': 'T', 'unit': 'A\uFFFD\uFFFDC', 'precision': 1});
      expect(broken.unit, isNull);
      expect(ParameterInfo.fromJson('t', {'unit': '\u00B0C'}).unit, '\u00B0C');
      expect(broken.format(82.84), '82.8', reason: 'a missing unit is better than garbage');
    });

    test('values are formatted with the parameter precision and unit', () {
      const p = ParameterInfo(key: 't', displayName: 'T', unit: '\u00B0C', precision: 1);
      expect(p.format(82.84), '82.8 \u00B0C');
      expect(p.format(100), '100.0 \u00B0C');
      expect(p.format(null), '-', reason: 'no reading is a dash');
      expect(const ParameterInfo(key: 'm', displayName: 'Mode').format('AUTO'), 'AUTO');
      expect(const ParameterInfo(key: 'c', displayName: 'Count').format(3), '3');
    });

    test('out of range is only a hint for numbers outside min and max', () {
      const p = ParameterInfo(key: 't', displayName: 'T', min: -50, max: 120);
      expect(p.outOfRange(121), isTrue);
      expect(p.outOfRange(-51), isTrue);
      expect(p.outOfRange(120), isFalse);
      expect(p.outOfRange('AUTO'), isFalse);
      expect(p.outOfRange(null), isFalse);
      expect(const ParameterInfo(key: 'x', displayName: 'X').outOfRange(1e9), isFalse, reason: 'no limits configured');
    });

    test('freshness age of the last reading', () {
      final d = EquipmentDetail.fromJson(deviceDetailJson(last: '2026-12-03T10:00:00+00:00'));
      expect(d.ageAt(DateTime.utc(2026, 12, 3, 10, 5)), const Duration(minutes: 5));
      expect(EquipmentDetail.fromJson({...deviceDetailJson(), 'last_recorded_at': null}).ageAt(DateTime.now()), isNull);
    });

    test('a trend keeps null buckets as gaps and reports whether there is any data', () {
      final t = TelemetryTrend.fromJson(trendJson());
      final f = t.fields.single;
      expect(f.buckets.map((b) => b.avg), [80.0, 82.0, null, 85.0]);
      expect(f.hasData, isTrue);
      expect(TelemetryTrend.fromJson(trendJson(avgs: [null, null])).fields.single.hasData, isFalse);
    });

    test('a history entry maps the packet', () {
      final h = HistoryEntry.fromJson({'id': 'h1', 'received_at': '2026-12-03T16:27:40+05:30', 'recorded_at': '2026-12-03T10:57:40Z', 'quality': 'GOOD', 'ordering': 'IN_ORDER', 'data': {'mode': 'AUTO', 'temperature': 86.5}});
      expect(h.quality, 'GOOD');
      expect(h.data['temperature'], 86.5);
    });
  });

  group('Health events and history (mock)', () {
    test('REAL shape: a health event maps from, to and reasons', () {
      final e = HealthEvent.fromJson(healthEventJson(1, from: 'HEALTHY', to: 'DISABLED', reasons: ['REPLACED']));
      expect(e.from, 'HEALTHY');
      expect(e.to, 'DISABLED');
      expect(e.reasons, ['REPLACED']);
      expect(e.at, isNotNull);
    });

    test('a first event has no from status', () {
      expect(HealthEvent.fromJson({...healthEventJson(1), 'from_status': null}).from, isNull);
    });

    test('a history row with a bad timestamp keeps its data, with a null time', () {
      final h = HistoryEntry.fromJson({...historyEntryJson(1), 'recorded_at': 'garbage'});
      expect(h.recordedAt, isNull);
      expect(h.data['temperature'], 81.0);
    });
  });

  group('EquipmentRepository (mock)', () {
    test('the list always sends page and page_size so the endpoint answers the page envelope', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, pageJson([deviceRowJson()], total: 41, hasMore: true)));
      final r = await EquipmentRepository(dioWith(a)).list(const EquipmentFilters(), page: 2, pageSize: 20);
      expect(a.requests.single.queryParameters, {'page': 2, 'page_size': 20});
      expect(r.total, 41);
      expect(r.hasMore, isTrue);
    });

    test('filters and search go to the server, blank search is not sent', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, pageJson([])));
      await EquipmentRepository(dioWith(a)).list(const EquipmentFilters(q: '  boiler  ', health: 'UNHEALTHY', deviceType: 'BOILER'), page: 1, pageSize: 20);
      expect(a.requests.single.queryParameters['q'], 'boiler', reason: 'trimmed');
      expect(a.requests.single.queryParameters['health'], 'UNHEALTHY');
      expect(a.requests.single.queryParameters['device_type'], 'BOILER');
      await EquipmentRepository(dioWith(a)).list(const EquipmentFilters(q: '   '), page: 1, pageSize: 20); // blank search
      expect(a.requests.last.queryParameters.containsKey('q'), isFalse);
    });

    test('a plain list answer is still understood (the "oneOf" in the API contract)', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, [deviceRowJson()]));
      final r = await EquipmentRepository(dioWith(a)).list(const EquipmentFilters(), page: 1, pageSize: 20);
      expect(r.items, hasLength(1));
    });

    test('the trend uses hourly buckets and dates with a UTC offset', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, trendJson()));
      await EquipmentRepository(dioWith(a)).trend('d1', DateRange.lastDays(1), orgOffset: const Duration(hours: 5, minutes: 30));
      final q = a.requests.single.queryParameters;
      expect(q['device_id'], 'd1');
      expect(q['bucket'], 'hour');
      expect(q['from'], endsWith('+05:30'));
      expect(q['to'], endsWith('+05:30'));
    });

    test('history is read by cursor', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(200, {'items': [], 'has_more': true, 'next_cursor': 'c2'}));
      final r = await EquipmentRepository(dioWith(a)).history('d1', cursor: 'c1');
      expect(a.requests.single.queryParameters['cursor'], 'c1');
      expect(r.nextCursor, 'c2');
    });

    test('a 404 is typed as not available to you', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(404, envelope('DEVICE_NOT_FOUND')));
      try {
        await EquipmentRepository(dioWith(a)).detail('x');
        fail('expected an error');
      } catch (e) {
        expect(e.toString(), contains('DEVICE_NOT_FOUND'));
      }
    });

    test('filters compare by value', () {
      expect(const EquipmentFilters(health: 'A'), const EquipmentFilters(health: 'A'));
      expect(const EquipmentFilters(health: 'A'), isNot(const EquipmentFilters(health: 'B')));
      expect(const EquipmentFilters(health: 'A').copyWith(clearHealth: true), const EquipmentFilters());
    });

    test('DioException is mapped, not leaked', () async {
      final a = ScriptedAdapter((o) => throw DioException(requestOptions: o, type: DioExceptionType.connectionError));
      try {
        await EquipmentRepository(dioWith(a)).detail('x');
        fail('expected an error');
      } catch (e) {
        expect(e, isNot(isA<DioException>()));
      }
    });
  });

  group('Wording (mock)', () {
    test('runtime and last-reading text', () {
      expect(EquipmentListTestHook.runtime(16.04), '16.0 h');
      expect(EquipmentListTestHook.runtime(null), '-');
      final now = DateTime(2026, 12, 3, 12);
      expect(EquipmentListTestHook.ago(null, now), 'No data yet');
      expect(EquipmentListTestHook.ago(now.subtract(const Duration(seconds: 5)), now), 'just now');
      expect(EquipmentListTestHook.ago(now.subtract(const Duration(minutes: 9)), now), '9 min ago');
      expect(EquipmentListTestHook.ago(now.subtract(const Duration(hours: 5)), now), '5 h ago');
      expect(EquipmentListTestHook.ago(now.subtract(const Duration(days: 4)), now), '4 d ago');
    });

    test('health reason codes read as words', () {
      expect(EquipmentDetailTestHook.reasonText('NO_RECENT_DATA'), 'No Recent Data');
      expect(EquipmentDetailTestHook.reasonText('REPLACED'), 'Replaced');
    });
  });
}
