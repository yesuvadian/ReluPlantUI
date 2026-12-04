// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../tokens/status_kinds.dart';

/// A pill with an icon AND a label, so state is never carried by colour alone (section 5).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.icon, required this.color, this.compact = false});

  factory StatusBadge.severity(BuildContext context, String? code, {bool compact = false}) {
    final s = Severity.parse(code);
    return StatusBadge(label: s.label, icon: s.icon, color: s.color(context.industrial), compact: compact);
  }

  factory StatusBadge.health(BuildContext context, String? code, {bool compact = false}) {
    final h = HealthKind.parse(code);
    return StatusBadge(label: h.label, icon: h.icon, color: h.color(context.industrial), compact: compact);
  }

  factory StatusBadge.alertState(BuildContext context, String? code, {bool compact = false}) {
    final a = AlertState.parse(code);
    return StatusBadge(label: a.label, icon: a.icon, color: a.color(context.industrial), compact: compact);
  }

  factory StatusBadge.mode(BuildContext context, String? code, {bool compact = false}) {
    final m = OperatingMode.parse(code);
    return StatusBadge(label: m.label, icon: m.icon, color: m.color(context.industrial), compact: compact);
  }

  final String label;
  final IconData icon;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: compact ? 2 : 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: compact ? 12 : 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (compact ? theme.textTheme.labelSmall : theme.textTheme.labelMedium)?.copyWith(color: color, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

/// How old a reading is, with the time in words.
class FreshnessIndicator extends StatelessWidget {
  const FreshnessIndicator({super.key, required this.age, required this.interval});

  final Duration? age;
  final Duration interval;

  static String describe(Duration? age) {
    if (age == null) return 'No data';
    if (age.inSeconds < 60) return '${age.inSeconds.clamp(0, 59)} s ago';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    if (age.inHours < 48) return '${age.inHours} h ago';
    return '${age.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final f = Freshness.of(age, interval: interval);
    return StatusBadge(label: '${f.label} - ${describe(age)}', icon: f.icon, color: f.color(context.industrial), compact: true);
  }
}
