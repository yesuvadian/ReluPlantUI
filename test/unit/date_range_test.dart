// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/utilities/date_range.dart';

void main() {
  group('DateRange (mock)', () {
    const ist = Duration(hours: 5, minutes: 30);

    test('timestamps carry the UTC offset, because the API answers 422 DATE_NEEDS_TIMEZONE to bare dates', () {
      final t = DateTime.utc(2026, 12, 3, 8, 30, 0);
      expect(formatWithOffset(t, ist), '2026-12-03T14:00:00+05:30');
      expect(formatWithOffset(t, Duration.zero), '2026-12-03T08:30:00+00:00');
      expect(formatWithOffset(t, const Duration(hours: -5)), '2026-12-03T03:30:00-05:00');
    });

    test('the same instant moves across midnight with the offset', () {
      expect(formatWithOffset(DateTime.utc(2026, 12, 3, 20, 0), ist), '2026-12-04T01:30:00+05:30');
    });

    test('query parameters are named from and to', () {
      final r = DateRange(from: DateTime.utc(2026, 11, 26), to: DateTime.utc(2026, 12, 3));
      expect(r.toQuery(ist).keys, ['from', 'to']);
      expect(r.toQuery(ist)['from'], endsWith('+05:30'));
    });

    test('lastDays ends now and spans the days asked for', () {
      final now = DateTime.utc(2026, 12, 3, 12);
      final r = DateRange.lastDays(7, now: now);
      expect(r.to, now);
      expect(r.length, const Duration(days: 7));
    });

    test('reversed or empty ranges are refused before the request (API: INVALID_RANGE)', () {
      final a = DateTime.utc(2026, 12, 3);
      expect(DateRange(from: a, to: a).validate(), isNotNull);
      expect(DateRange(from: a, to: a.subtract(const Duration(days: 1))).validate(), isNotNull);
      expect(DateRange(from: a, to: a.add(const Duration(days: 1))).validate(), isNull);
    });

    test('a range longer than the report allows is refused (API: RANGE_TOO_LONG)', () {
      final a = DateTime.utc(2026, 1, 1);
      final r = DateRange(from: a, to: a.add(const Duration(days: 40)));
      expect(r.validate(maxDays: ReportLimits.runtime), 'Choose a period of at most 31 days.');
      expect(r.validate(maxDays: ReportLimits.alerts), isNull);
    });

    test('limits match the backend (reports.py)', () {
      expect(ReportLimits.alerts, 366);
      expect(ReportLimits.availability, 92);
      expect(ReportLimits.telemetryHourly, 31);
    });

    test('equality', () {
      final a = DateTime.utc(2026, 12, 1), b = DateTime.utc(2026, 12, 2);
      expect(DateRange(from: a, to: b), DateRange(from: a, to: b));
    });
  });
}
