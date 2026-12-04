// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../tokens/app_dimensions.dart';

/// A KPI tile (Equipment 20, Healthy 16 ...). A missing value shows a dash, never zero: unknown is not none.
class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
    this.caption,
    this.onTap,
    this.unit,
  });

  final String label;

  /// Null means "not available" and renders a dash.
  final num? value;
  final IconData icon;
  final Color? color;

  /// Second line, for example "80.0% of devices".
  final String? caption;

  /// Appended to the value, for example `%`.
  final String? unit;

  /// Every tile links to its list or report (for example Unhealthy opens the equipment list filtered by health).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.primary;
    final shown = value == null ? '-' : (unit == '%' ? '${value!.toStringAsFixed(1)}%' : '${_format(value!)}${unit ?? ''}');
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$label: ${value == null ? 'not available' : shown}${caption == null ? '' : ', $caption'}',
      excludeSemantics: true,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimensions.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.spacing),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
                  Text(shown, key: const Key('metric-value'), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
                  if (caption != null) Text(caption!, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                ]),
              ),
              if (onTap != null) const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      ),
    );
  }

  static String _format(num v) => v is int || v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}
