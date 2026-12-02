import 'package:flutter/material.dart';

/// Semantic colors for equipment and alert states (section 5.2). Use these, never raw colors, in feature code.
@immutable
class IndustrialColors extends ThemeExtension<IndustrialColors> {
  const IndustrialColors({
    required this.healthy,
    required this.warning,
    required this.critical,
    required this.offline,
    required this.stale,
    required this.maintenance,
  });

  final Color healthy;
  final Color warning;
  final Color critical;
  final Color offline;
  final Color stale;
  final Color maintenance;

  static const light = IndustrialColors(
    healthy: Color(0xFF1B873F),
    warning: Color(0xFFB26A00),
    critical: Color(0xFFC62828),
    offline: Color(0xFF5F6368),
    stale: Color(0xFF8D6E00),
    maintenance: Color(0xFF1565C0),
  );

  static const dark = IndustrialColors(
    healthy: Color(0xFF66BB6A),
    warning: Color(0xFFFFB74D),
    critical: Color(0xFFEF5350),
    offline: Color(0xFF9AA0A6),
    stale: Color(0xFFD4B106),
    maintenance: Color(0xFF64B5F6),
  );

  @override
  IndustrialColors copyWith({Color? healthy, Color? warning, Color? critical, Color? offline, Color? stale, Color? maintenance}) =>
      IndustrialColors(
        healthy: healthy ?? this.healthy,
        warning: warning ?? this.warning,
        critical: critical ?? this.critical,
        offline: offline ?? this.offline,
        stale: stale ?? this.stale,
        maintenance: maintenance ?? this.maintenance,
      );

  @override
  IndustrialColors lerp(ThemeExtension<IndustrialColors>? other, double t) {
    if (other is! IndustrialColors) return this;
    return IndustrialColors(
      healthy: Color.lerp(healthy, other.healthy, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      critical: Color.lerp(critical, other.critical, t)!,
      offline: Color.lerp(offline, other.offline, t)!,
      stale: Color.lerp(stale, other.stale, t)!,
      maintenance: Color.lerp(maintenance, other.maintenance, t)!,
    );
  }
}
