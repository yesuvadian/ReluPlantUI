// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/theme/app_theme.dart';
import 'package:relu_plant/design_system/tokens/app_colors.dart';
import 'package:relu_plant/design_system/tokens/industrial_colors.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('Theme (mock)', () {
    test('light and dark both carry the industrial extension', () {
      expect(AppTheme.light().extension<IndustrialColors>(), isNotNull);
      expect(AppTheme.dark().extension<IndustrialColors>(), isNotNull);
      expect(AppTheme.light().brightness, Brightness.light);
      expect(AppTheme.dark().brightness, Brightness.dark);
    });

    test('status colors have at least 3:1 contrast on their card (non-text indicators)', () {
      for (final c in IndustrialColors.light.all) {
        expect(contrast(c, AppColors.lightCard), greaterThanOrEqualTo(3.0), reason: '$c on light card');
      }
      for (final c in IndustrialColors.dark.all) {
        expect(contrast(c, AppColors.darkCard), greaterThanOrEqualTo(3.0), reason: '$c on dark card');
      }
    });

    test('body text has at least 4.5:1 contrast in both themes', () {
      expect(contrast(AppColors.lightText, AppColors.lightBackground), greaterThanOrEqualTo(4.5));
      expect(contrast(AppColors.darkText, AppColors.darkBackground), greaterThanOrEqualTo(4.5));
    });

    test('sidebar text is readable on the navigation navy', () {
      expect(contrast(AppColors.onNavigation, AppColors.navigation), greaterThanOrEqualTo(7.0));
      expect(contrast(AppColors.onNavigation, AppColors.primary), greaterThanOrEqualTo(4.5));
    });

    test('copyWith and lerp keep every field', () {
      const a = IndustrialColors.light, b = IndustrialColors.dark;
      expect(a.copyWith(healthy: Colors.black).healthy, Colors.black);
      expect(a.copyWith().critical, a.critical);
      expect(a.lerp(b, 0).manual, a.manual);
      expect(a.lerp(b, 1).manual, b.manual);
      expect(a.lerp(null, 0.5), a);
    });

    test('light and dark status colors differ so each is tuned for its background', () {
      expect(IndustrialColors.light.healthy, isNot(IndustrialColors.dark.healthy));
    });
  });
}
