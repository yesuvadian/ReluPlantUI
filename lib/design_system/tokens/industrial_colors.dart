// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

/// Semantic colors for equipment and alert states (section 5.2). Use these, never raw colors, in feature code.
/// Every value is a text-safe foreground (contrast of at least 4.5 on the matching surface; checked by tests).
/// Health, connectivity, freshness and severity stay separate dimensions; colors never decide equipment state.
@immutable
class IndustrialColors extends ThemeExtension<IndustrialColors> {
  const IndustrialColors({
    required this.healthy,
    required this.unhealthy,
    required this.warning,
    required this.error,
    required this.critical,
    required this.offline,
    required this.stale,
    required this.maintenance,
    required this.automatic,
    required this.manual,
  });

  final Color healthy;
  final Color unhealthy;
  final Color warning;
  final Color error;
  final Color critical;
  final Color offline;
  final Color stale;
  final Color maintenance;
  final Color automatic;
  final Color manual;

  static const light = IndustrialColors(
    healthy: Color(0xFF16803C),
    unhealthy: Color(0xFFDC2626),
    warning: Color(0xFFB26A00),
    error: Color(0xFFC2410C),
    critical: Color(0xFFB91C1C),
    offline: Color(0xFF64748B),
    stale: Color(0xFF8D6E00),
    maintenance: Color(0xFF6D28D9),
    automatic: Color(0xFF0057B8),
    manual: Color(0xFFB45309),
  );

  static const dark = IndustrialColors(
    healthy: Color(0xFF66BB6A),
    unhealthy: Color(0xFFF87171),
    warning: Color(0xFFFFB74D),
    error: Color(0xFFFB923C),
    critical: Color(0xFFEF5350),
    offline: Color(0xFF9AA8BA),
    stale: Color(0xFFD4B106),
    maintenance: Color(0xFFB794F6),
    automatic: Color(0xFF64B5F6),
    manual: Color(0xFFFBBF77),
  );

  List<Color> get all => [healthy, unhealthy, warning, error, critical, offline, stale, maintenance, automatic, manual];

  @override
  IndustrialColors copyWith({
    Color? healthy,
    Color? unhealthy,
    Color? warning,
    Color? error,
    Color? critical,
    Color? offline,
    Color? stale,
    Color? maintenance,
    Color? automatic,
    Color? manual,
  }) =>
      IndustrialColors(
        healthy: healthy ?? this.healthy,
        unhealthy: unhealthy ?? this.unhealthy,
        warning: warning ?? this.warning,
        error: error ?? this.error,
        critical: critical ?? this.critical,
        offline: offline ?? this.offline,
        stale: stale ?? this.stale,
        maintenance: maintenance ?? this.maintenance,
        automatic: automatic ?? this.automatic,
        manual: manual ?? this.manual,
      );

  @override
  IndustrialColors lerp(ThemeExtension<IndustrialColors>? other, double t) {
    if (other is! IndustrialColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return IndustrialColors(
      healthy: mix(healthy, other.healthy),
      unhealthy: mix(unhealthy, other.unhealthy),
      warning: mix(warning, other.warning),
      error: mix(error, other.error),
      critical: mix(critical, other.critical),
      offline: mix(offline, other.offline),
      stale: mix(stale, other.stale),
      maintenance: mix(maintenance, other.maintenance),
      automatic: mix(automatic, other.automatic),
      manual: mix(manual, other.manual),
    );
  }
}
