// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

/// Chart inputs that know nothing about fl_chart, so screens and tests do not depend on the plotting package.

/// One point of a line series. A null [y] is a GAP (no measurement), never zero (section 6.1).
class ChartPoint {
  const ChartPoint(this.label, this.y);
  final String label;
  final double? y;
}

class LineSeriesData {
  const LineSeriesData({required this.name, required this.points, this.color});
  final String name;
  final List<ChartPoint> points;
  final Color? color;

  bool get hasData => points.any((p) => p.y != null);
}

/// A slice of a doughnut: a labelled count.
class Slice {
  const Slice({required this.label, required this.value, required this.color, this.icon});
  final String label;
  final double value;
  final Color color;
  final IconData? icon;
}

/// One stacked bar: a label and the parts that add up to its height.
class StackedBar {
  const StackedBar({required this.label, required this.parts});
  final String label;

  /// Series name -> value.
  final Map<String, double> parts;
  double get total => parts.values.fold(0, (a, b) => a + b);
}

/// A horizontal bar: one value per row (equipment runtime, frequent faults).
class BarRow {
  const BarRow({required this.label, required this.value, this.caption});
  final String label;
  final double value;
  final String? caption;
}

/// Text alternative announced to screen readers: a chart is never the only carrier of its numbers.
String summarize(String title, Iterable<String> facts) => facts.isEmpty ? '$title: no data' : '$title: ${facts.join(', ')}';
