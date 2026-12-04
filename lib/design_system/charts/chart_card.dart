// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../feedback/state_views.dart';
import '../tokens/app_dimensions.dart';

/// The frame around every chart: title, optional subtitle and trailing control, loading/empty states, and a text
/// summary for screen readers. Charts show an empty state when there is nothing to plot, never an empty axis.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.loading = false,
    this.isEmpty = false,
    this.emptyMessage = 'No data for this period.',
    this.semanticsSummary,
    this.height = 240,
    this.legend,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final bool loading;
  final bool isEmpty;
  final String emptyMessage;
  final String? semanticsSummary;
  final double height;
  final Widget? legend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget body;
    if (loading) {
      body = const LoadingView();
    } else if (isEmpty) {
      body = EmptyView(title: emptyMessage, icon: Icons.show_chart);
    } else {
      body = Semantics(container: true, label: semanticsSummary, child: ExcludeSemantics(excluding: semanticsSummary != null, child: child));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacing),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.max, children: [
          Row(children: [
            Expanded(child: Text(title, key: const Key('chart-title'), style: theme.textTheme.titleMedium)),
            if (trailing != null) trailing!,
          ]),
          if (subtitle != null) Text(subtitle!, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          SizedBox(height: height, child: body),
          if (legend != null && !loading && !isEmpty) ...[const SizedBox(height: 8), legend!],
        ]),
      ),
    );
  }
}

/// A legend entry: a swatch AND text, so series are not told apart by colour alone.
class LegendItem {
  const LegendItem(this.label, this.color, {this.value});
  final String label;
  final Color color;
  final String? value;
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.items});
  final List<LegendItem> items;

  /// No LayoutBuilder here: legends sit inside IntrinsicHeight rows on the dashboard, which cannot measure one.
  /// A Wrap lets entries flow to the next line, and each entry's text is Flexible inside a width-bounded box, so a
  /// long name with large text wraps instead of overflowing.
  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width;
    return Wrap(spacing: 16, runSpacing: 4, children: [
      for (final i in items)
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth * 0.7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: i.color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Flexible(child: Text(i.value == null ? i.label : '${i.label} (${i.value})', style: Theme.of(context).textTheme.bodySmall)),
          ]),
        ),
    ]);
  }
}
