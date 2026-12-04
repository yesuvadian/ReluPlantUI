// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/charts/chart_models.dart';
import 'package:relu_plant/design_system/charts/charts.dart';

void main() {
  group('Chart data (mock)', () {
    test('a null value breaks the line into separate runs: no measurement is a gap, never zero', () {
      const s = LineSeriesData(name: 'Online', points: [
        ChartPoint('Mar 1', 95), ChartPoint('Mar 2', 96), ChartPoint('Mar 3', null), ChartPoint('Mar 4', 100), ChartPoint('Mar 5', null),
      ]);
      final runs = LineChartView.runs(s);
      expect(runs.length, 2);
      expect(runs[0].map((p) => p.y), [95, 96]);
      expect(runs[1].map((p) => p.y), [100]);
      expect(runs.expand((r) => r).any((p) => p.y == 0), isFalse, reason: 'no zero was invented');
    });

    test('x positions are kept, so a gap leaves a visible hole', () {
      const s = LineSeriesData(name: 'x', points: [ChartPoint('a', 1), ChartPoint('b', null), ChartPoint('c', 3)]);
      final runs = LineChartView.runs(s);
      expect(runs[0].single.x, 0);
      expect(runs[1].single.x, 2);
    });

    test('an all-null series has no data (the card shows an empty state)', () {
      expect(const LineSeriesData(name: 'x', points: [ChartPoint('a', null), ChartPoint('b', null)]).hasData, isFalse);
      expect(const LineSeriesData(name: 'x', points: []).hasData, isFalse);
      expect(const LineSeriesData(name: 'x', points: [ChartPoint('a', 0)]).hasData, isTrue, reason: 'a real zero is data');
    });

    test('stacked bar totals', () {
      expect(const StackedBar(label: 'Mar 1', parts: {'Critical': 1, 'High': 2, 'Medium': 3}).total, 6);
      expect(const StackedBar(label: 'Mar 2', parts: {}).total, 0);
    });

    test('summaries give screen readers the numbers the chart shows', () {
      expect(summarize('Equipment health', ['Healthy 16', 'Unhealthy 3']), 'Equipment health: Healthy 16, Unhealthy 3');
      expect(summarize('Equipment health', []), 'Equipment health: no data');
    });

    test('series palette differs between light and dark and has enough colours', () {
      expect(seriesPalette(Brightness.light).length, greaterThanOrEqualTo(5));
      expect(seriesPalette(Brightness.light), isNot(seriesPalette(Brightness.dark)));
    });
  });
}
