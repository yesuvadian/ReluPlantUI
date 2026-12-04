// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/tokens/industrial_colors.dart';
import 'package:relu_plant/design_system/tokens/status_kinds.dart';

void main() {
  group('Status kinds (mock)', () {
    test('every severity the backend can send is recognised', () {
      for (final code in ['CRITICAL', 'ERROR', 'HIGH', 'WARNING', 'MEDIUM', 'LOW', 'INFO', 'INFORMATION', 'SUCCESS']) {
        expect(Severity.parse(code), isNot(Severity.unknown), reason: code);
      }
    });

    test('case is ignored and unknown or missing values are neutral, never a crash', () {
      expect(Severity.parse('critical'), Severity.critical);
      expect(Severity.parse('SOMETHING_NEW'), Severity.unknown);
      expect(Severity.parse(null), Severity.unknown);
      expect(HealthKind.parse(null), HealthKind.unknown);
    });

    test('health values from the backend lookup are recognised', () {
      for (final code in ['HEALTHY', 'UNHEALTHY', 'OFFLINE', 'STALE', 'UNKNOWN', 'PENDING', 'DISABLED']) {
        expect(HealthKind.parse(code).label.toUpperCase(), code, reason: code);
      }
    });

    test('alert states', () {
      expect(AlertState.parse('OPEN'), AlertState.active);
      expect(AlertState.parse('CLEARED'), AlertState.resolved);
      expect(AlertState.parse('ACKNOWLEDGED'), AlertState.acknowledged);
    });

    test('automatic is blue and manual is orange (section 5.2)', () {
      expect(OperatingMode.automatic.color(IndustrialColors.light), IndustrialColors.light.automatic);
      expect(OperatingMode.manual.color(IndustrialColors.light), IndustrialColors.light.manual);
      expect(OperatingMode.parse('AUTO'), OperatingMode.automatic);
    });

    test('health, severity and freshness stay separate dimensions', () {
      // A healthy device can have stale data and a critical alert at once; the three never share a type.
      expect(HealthKind.healthy.color(IndustrialColors.light), isNot(Freshness.stale.color(IndustrialColors.light)));
      expect(Severity.critical.color(IndustrialColors.light), IndustrialColors.light.critical);
    });

    test('every kind carries a label and an icon, so colour is never the only signal', () {
      for (final s in Severity.values) {
        expect(s.label, isNotEmpty);
        expect(s.icon, isNotNull);
      }
      for (final h in HealthKind.values) {
        expect(h.label, isNotEmpty);
      }
    });

    test('freshness is measured against the reporting interval', () {
      const i = Duration(seconds: 30);
      expect(Freshness.of(const Duration(seconds: 20), interval: i), Freshness.live);
      expect(Freshness.of(const Duration(seconds: 120), interval: i), Freshness.recent);
      expect(Freshness.of(const Duration(minutes: 10), interval: i), Freshness.stale);
      expect(Freshness.of(null, interval: i), Freshness.unknown);
      expect(Freshness.of(const Duration(seconds: -5), interval: i), Freshness.unknown, reason: 'a clock skew is not "live"');
    });
  });
}
