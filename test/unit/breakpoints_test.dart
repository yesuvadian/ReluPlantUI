// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/tokens/app_breakpoints.dart';

void main() {
  group('ScreenClass (mock)', () {
    test('width boundaries from section 4', () {
      expect(ScreenClass.of(0), ScreenClass.mobile);
      expect(ScreenClass.of(599.9), ScreenClass.mobile);
      expect(ScreenClass.of(600), ScreenClass.tablet);
      expect(ScreenClass.of(1023.9), ScreenClass.tablet);
      expect(ScreenClass.of(1024), ScreenClass.desktop);
      expect(ScreenClass.of(1439.9), ScreenClass.desktop);
      expect(ScreenClass.of(1440), ScreenClass.wide);
    });

    test('exactly one navigation style per class', () {
      for (final c in ScreenClass.values) {
        expect([c.usesBottomBar, c.usesRail, c.usesSidebar].where((x) => x).length, 1, reason: c.name);
      }
    });
  });
}
