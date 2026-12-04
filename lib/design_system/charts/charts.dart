// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'chart_models.dart';

/// Colours for series, in order, when a series has none of its own. Distinguishable in light and dark.
List<Color> seriesPalette(Brightness b) => b == Brightness.light
    ? const [Color(0xFF0057B8), Color(0xFF16803C), Color(0xFF7C3AED), Color(0xFFB45309), Color(0xFF0E7490)]
    : const [Color(0xFF64B5F6), Color(0xFF66BB6A), Color(0xFFB794F6), Color(0xFFFBBF77), Color(0xFF67E8F9)];

TextStyle _axis(BuildContext c) => (Theme.of(c).textTheme.labelSmall ?? const TextStyle(fontSize: 10)).copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant);

FlGridData _grid(BuildContext c) => FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(color: Theme.of(c).colorScheme.outlineVariant, strokeWidth: 0.6),
    );

/// A line chart. A null point BREAKS the line: no data is shown as a gap, never as zero.
class LineChartView extends StatelessWidget {
  const LineChartView({super.key, required this.series, this.minY, this.maxY, this.unit = ''});

  final List<LineSeriesData> series;
  final double? minY;
  final double? maxY;
  final String unit;

  /// Splits a series into runs of consecutive real values; each run is drawn as its own line segment.
  static List<List<FlSpot>> runs(LineSeriesData s) {
    final out = <List<FlSpot>>[];
    var current = <FlSpot>[];
    for (var i = 0; i < s.points.length; i++) {
      final y = s.points[i].y;
      if (y == null) {
        if (current.isNotEmpty) out.add(current);
        current = <FlSpot>[];
      } else {
        current.add(FlSpot(i.toDouble(), y));
      }
    }
    if (current.isNotEmpty) out.add(current);
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final palette = seriesPalette(Theme.of(context).brightness);
    final labels = series.isEmpty ? <String>[] : [for (final p in series.first.points) p.label];
    final bars = <LineChartBarData>[];
    for (var s = 0; s < series.length; s++) {
      final color = series[s].color ?? palette[s % palette.length];
      for (final run in runs(series[s])) {
        bars.add(LineChartBarData(
          spots: run,
          isCurved: false,
          color: color,
          barWidth: 2.5,
          dotData: FlDotData(show: run.length < 3 || labels.length <= 12),
          // Distinct dash patterns so series differ by more than colour.
          dashArray: s.isEven ? null : [6, 4],
        ));
      }
    }
    final ys = [for (final s in series) for (final p in s.points) if (p.y != null) p.y!];
    return LineChart(
      key: const Key('line-chart'),
      LineChartData(
        minY: minY ?? (ys.isEmpty ? 0 : null),
        maxY: maxY,
        gridData: _grid(context),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 48, getTitlesWidget: (v, m) => Text('${_fmt(v)}$unit', style: _axis(context)))),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: labels.length > 8 ? (labels.length / 6).ceilToDouble() : 1,
              getTitlesWidget: (v, m) {
                final i = v.toInt();
                if (v != i.toDouble() || i < 0 || i >= labels.length) return const SizedBox.shrink();
                return Padding(padding: const EdgeInsets.only(top: 4), child: Text(labels[i], style: _axis(context)));
              },
            ),
          ),
        ),
        lineBarsData: bars,
      ),
    );
  }

  static String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

/// A doughnut with the total in the middle.
class DoughnutChartView extends StatelessWidget {
  const DoughnutChartView({super.key, required this.slices, required this.centerLabel, required this.centerValue});

  final List<Slice> slices;
  final String centerLabel;
  final String centerValue;

  @override
  Widget build(BuildContext context) {
    final shown = slices.where((s) => s.value > 0).toList();
    final theme = Theme.of(context);
    return Stack(alignment: Alignment.center, children: [
      PieChart(
        key: const Key('doughnut-chart'),
        PieChartData(
          centerSpaceRadius: 60,
          sectionsSpace: 2,
          sections: [for (final s in shown) PieChartSectionData(value: s.value, color: s.color, radius: 22, showTitle: false)],
        ),
      ),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(centerValue, key: const Key('doughnut-center'), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
        Text(centerLabel, style: theme.textTheme.bodySmall),
      ]),
    ]);
  }
}

/// Vertical stacked bars (alerts by severity per day, manual versus automatic mode).
class StackedBarChartView extends StatelessWidget {
  const StackedBarChartView({super.key, required this.bars, required this.seriesColors, this.maxY});

  final List<StackedBar> bars;

  /// Series name -> colour, in stacking order (bottom first).
  final Map<String, Color> seriesColors;
  final double? maxY;

  @override
  Widget build(BuildContext context) {
    final order = seriesColors.keys.toList();
    return BarChart(
      key: const Key('stacked-bar-chart'),
      BarChartData(
        maxY: maxY,
        gridData: _grid(context),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 32, getTitlesWidget: (v, m) => Text(LineChartView._fmt(v), style: _axis(context)))),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, m) {
                final i = v.toInt();
                if (i < 0 || i >= bars.length) return const SizedBox.shrink();
                return Padding(padding: const EdgeInsets.only(top: 4), child: Text(bars[i].label, style: _axis(context)));
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < bars.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: bars[i].total,
                width: 18,
                borderRadius: BorderRadius.zero,
                rodStackItems: _stack(bars[i], order),
                color: Colors.transparent,
              ),
            ]),
        ],
      ),
    );
  }

  List<BarChartRodStackItem> _stack(StackedBar bar, List<String> order) {
    final items = <BarChartRodStackItem>[];
    var from = 0.0;
    for (final name in order) {
      final v = bar.parts[name] ?? 0;
      if (v <= 0) continue;
      items.add(BarChartRodStackItem(from, from + v, seriesColors[name]!));
      from += v;
    }
    return items;
  }
}

/// Horizontal bars with the value written next to each (equipment runtime, frequent faults).
class HorizontalBarsView extends StatelessWidget {
  const HorizontalBarsView({super.key, required this.rows, this.color, this.max, this.labelWidth = 110});

  final List<BarRow> rows;
  final Color? color;
  final double? max;

  /// Width reserved for the row labels.
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peak = max ?? rows.fold<double>(0, (m, r) => r.value > m ? r.value : m);
    final bar = color ?? theme.colorScheme.primary;
    return ListView(
      key: const Key('horizontal-bars'),
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: labelWidth, child: Tooltip(message: r.label, child: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall))),
              Expanded(
                child: LayoutBuilder(builder: (context, c) {
                  final w = peak <= 0 ? 0.0 : c.maxWidth * (r.value / peak).clamp(0.0, 1.0);
                  return Container(
                    alignment: Alignment.centerLeft,
                    height: 16,
                    decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(4)),
                    child: Container(width: w, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(4))),
                  );
                }),
              ),
              const SizedBox(width: 8),
              Text(r.caption ?? LineChartView._fmt(r.value), style: theme.textTheme.labelMedium),
            ]),
          ),
      ],
    );
  }
}
