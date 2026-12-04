// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/features/dashboard/data/dashboard_repository.dart';
import 'package:relu_plant/features/dashboard/domain/org_summary.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_page.dart';

import '../support/app_harness.dart';
import '../support/scripted_adapter.dart';
import '../support/summary_fixtures.dart';

void main() {
  group('OrgSummary mapping (mock)', () {
    test('every section of a full summary is mapped', () {
      final s = OrgSummary.fromJson(summaryJson());
      expect(s.kpis.equipment, 20);
      expect(s.kpis.healthy, 16);
      expect(s.kpis.healthyPercent, 80.0);
      expect(s.kpis.activeAlerts, 7);
      expect(s.kpis.avgRuntimeHours, 16.7);
      expect(s.timezone, 'Asia/Kolkata');
      expect(s.healthByType.map((t) => t.deviceType), ['BOILER', 'PUMP']);
      expect(s.healthByType.first.counts['HEALTHY'], 10);
      expect(s.availability!.byDay, hasLength(3));
      expect(s.alerts!.opened, 27);
      expect(s.alerts!.frequentFaults.first.name, 'High Steam Temperature');
      expect(s.alerts!.recent.first.value, 123.6);
      expect(s.alerts!.recent.first.threshold, 120);
      expect(s.alerts!.recent.first.site, 'Main Plant', reason: 'site arrives as an object with a name');
      expect(s.alerts!.recent.last.site, 'Utility Area', reason: 'or as plain text');
      expect(s.runtime!.byDevice.first.hours, 158.4);
      expect(s.runtime!.modes.single.percent['AUTO'], 88.5);
      expect(s.maintenance!.byStatus['COMPLETED'], 12);
      expect(s.maintenance!.completionPercent, 60.0);
    });

    test('SECURITY: a section the user may not see is null, and so are the KPIs that come from it', () {
      final s = OrgSummary.fromJson(summaryJson(alerts: false, availability: false, maintenance: false));
      expect(s.alerts, isNull);
      expect(s.availability, isNull);
      expect(s.maintenance, isNull);
      expect(s.kpis.activeAlerts, isNull, reason: 'a user without ORG_ALERTS.VIEW gets no alert count at all, not zero');
      expect(s.kpis.alertsInPeriod, isNull);
      expect(s.kpis.maintenanceActive, isNull);
      expect(s.kpis.connectivityPercent, isNull);
    });

    test('runtime is null beyond the runtime limit', () {
      expect(OrgSummary.fromJson(summaryJson(runtime: false)).runtime, isNull);
    });

    test('the REAL empty answer maps: unknown devices, null averages stay null, gaps stay gaps', () {
      final s = OrgSummary.fromJson(emptyRealSummaryJson());
      expect(s.kpis.equipment, 1);
      expect(s.kpis.unknown, 1);
      expect(s.kpis.avgRuntimeHours, isNull, reason: 'not zero');
      expect(s.maintenance!.completionPercent, isNull);
      expect(s.availability!.byDay.every((d) => d.onlinePercent == null), isTrue, reason: 'no readings: gaps, not 0%');
      expect(s.alerts!.recent, isEmpty);
      expect(s.isEmpty, isFalse, reason: 'there is one device, so the dashboard is not the "no equipment" state');
    });

    test('no equipment at all is the empty state', () {
      expect(OrgSummary.fromJson(summaryJson(equipment: 0, healthy: 0, unhealthy: 0, offline: 0)).isEmpty, isTrue);
    });

    test('a null percent is null, never 0', () {
      final s = OrgSummary.fromJson(summaryJson(equipment: 0, healthy: 0, unhealthy: 0, offline: 0));
      expect(s.kpis.healthyPercent, isNull);
    });

    test('missing optional fields do not crash', () {
      final s = OrgSummary.fromJson({'from': '2026-11-26T00:00:00+00:00', 'to': '2026-12-03T00:00:00+00:00', 'kpis': {}, 'health_by_type': []});
      expect(s.kpis.equipment, 0);
      expect(s.timezone, 'UTC');
      expect(s.alerts, isNull);
    });

    test('an unknown severity or status in the data is kept as given, not dropped', () {
      final s = OrgSummary.fromJson(summaryJson(recent: [{'alert_id': 'x', 'device': 'D', 'severity': 'BRAND_NEW', 'status': 'WEIRD', 'title': 'T'}]));
      expect(s.alerts!.recent.single.severity, 'BRAND_NEW');
    });

    test('integers sent as doubles and doubles sent as integers both work', () {
      final j = summaryJson();
      (j['kpis']! as Map)['equipment'] = 20.0;
      (j['kpis']! as Map)['healthy_percent'] = 80;
      final s = OrgSummary.fromJson(j);
      expect(s.kpis.equipment, 20);
      expect(s.kpis.healthyPercent, 80.0);
    });
  });

  group('DashboardRepository (mock)', () {
    test('filters are sent to the server and never applied locally', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, summaryJson()));
      final range = DateRange(from: DateTime.utc(2026, 11, 26), to: DateTime.utc(2026, 12, 3));
      await DashboardRepository(dioWith(a)).summary(DashboardFilters(siteId: 's1', deviceType: 'BOILER', deviceId: 'd1', range: range), orgOffset: const Duration(hours: 5, minutes: 30));
      final q = a.requests.single.queryParameters;
      expect(q['site_id'], 's1');
      expect(q['device_type'], 'BOILER');
      expect(q['device_id'], 'd1');
      expect(q['from'], endsWith('+05:30'), reason: 'the API refuses dates without an offset');
      expect(q['to'], endsWith('+05:30'));
    });

    test('with no filters nothing is sent, so the backend default (last 7 days) applies', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, summaryJson()));
      await DashboardRepository(dioWith(a)).summary(const DashboardFilters());
      expect(a.requests.single.queryParameters, isEmpty);
    });

    test('an error becomes a typed ApiError with the request id', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(403, envelope('PRIVILEGE_REQUIRED', requestId: 'r-1')));
      await expectLater(DashboardRepository(dioWith(a)).summary(const DashboardFilters()), throwsA(predicate((e) => e.toString().contains('PRIVILEGE_REQUIRED') && e.toString().contains('r-1'))));
    });

    test('a malformed answer is a clean INVALID_RESPONSE, not a crash', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(200, {'from': 'not a date', 'to': 'x', 'kpis': {}}));
      await expectLater(DashboardRepository(dioWith(a)).summary(const DashboardFilters()), throwsA(predicate((e) => e.toString().contains('INVALID_RESPONSE'))));
    });

    test('filters compare by value (a changed filter triggers a reload, an identical one does not)', () {
      expect(const DashboardFilters(siteId: 'a'), const DashboardFilters(siteId: 'a'));
      expect(const DashboardFilters(siteId: 'a'), isNot(const DashboardFilters(siteId: 'b')));
      expect(const DashboardFilters(siteId: 'a').copyWith(clearSite: true), const DashboardFilters());
    });
  });

  group('Readable names (mock)', () {
    test('alert type codes become words; text that already has spaces is left alone', () {
      expect(humanizeCode('HIGH_TEMPERATURE'), 'High Temperature');
      expect(humanizeCode('ZZSIM_12031048_MANUAL_TOO_LONG'), 'Zzsim 12031048 Manual Too Long');
      expect(humanizeCode('High Steam Temperature'), 'High Steam Temperature');
      expect(humanizeCode('SINGLE'), 'SINGLE');
      expect(humanizeCode(''), '');
    });

    test('the real API names fault types alert_type, not name', () {
      final j = summaryJson();
      ((j['alerts']! as Map)['frequent_faults'] as List)[0] = {'alert_type': 'ZZSIM_X_HIGH_TEMPERATURE', 'count': 1};
      expect(OrgSummary.fromJson(j).alerts!.frequentFaults.first.name, 'ZZSIM_X_HIGH_TEMPERATURE');
    });
  });

  group('Dates on the dashboard (mock)', () {
    test('short day labels', () {
      expect(DashboardPageTestHook.shortDate('2026-12-03'), 'Dec 3');
      expect(DashboardPageTestHook.shortDate('2026-01-09'), 'Jan 9');
    });

    test('a bad date label is shown as is, not a crash', () {
      expect(DashboardPageTestHook.shortDate('garbage'), 'garbage');
      expect(DashboardPageTestHook.shortDate('2026-13-01'), '2026-13-01');
    });
  });
}
