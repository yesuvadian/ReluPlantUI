// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../tokens/industrial_colors.dart';

/// Alert severity as the API sends it. The mock-ups disagree among themselves (High/Medium/Low versus
/// Error/Warning), so every backend value is supported and unknown ones fall back to a neutral badge.
enum Severity {
  critical('Critical', Icons.report),
  error('Error', Icons.error),
  high('High', Icons.priority_high),
  warning('Warning', Icons.warning_amber),
  medium('Medium', Icons.warning_amber_outlined),
  low('Low', Icons.arrow_downward),
  info('Info', Icons.info_outline),
  unknown('Unknown', Icons.help_outline);

  const Severity(this.label, this.icon);
  final String label;
  final IconData icon;

  static Severity parse(String? code) => switch (code?.toUpperCase()) {
        'CRITICAL' => critical,
        'ERROR' => error,
        'HIGH' => high,
        'WARNING' => warning,
        'MEDIUM' => medium,
        'LOW' => low,
        'INFO' || 'INFORMATION' || 'SUCCESS' => info,
        _ => unknown,
      };

  Color color(IndustrialColors c) => switch (this) {
        critical => c.critical,
        error || high => c.error,
        warning || medium => c.warning,
        low => c.offline,
        info => c.automatic,
        unknown => c.offline,
      };
}

/// Device health and connectivity. Separate from severity and freshness: colour never decides equipment state.
enum HealthKind {
  healthy('Healthy', Icons.check_circle),
  unhealthy('Unhealthy', Icons.cancel),
  offline('Offline', Icons.cloud_off),
  stale('Stale', Icons.schedule),
  pending('Pending', Icons.hourglass_empty),
  disabled('Disabled', Icons.block),
  unknown('Unknown', Icons.help_outline);

  const HealthKind(this.label, this.icon);
  final String label;
  final IconData icon;

  static HealthKind parse(String? code) => switch (code?.toUpperCase()) {
        'HEALTHY' => healthy,
        'UNHEALTHY' => unhealthy,
        'OFFLINE' => offline,
        'STALE' => stale,
        'PENDING' => pending,
        'DISABLED' => disabled,
        _ => unknown,
      };

  Color color(IndustrialColors c) => switch (this) {
        healthy => c.healthy,
        unhealthy => c.unhealthy,
        stale => c.stale,
        offline || unknown || disabled || pending => c.offline,
      };
}

/// Alert lifecycle state.
enum AlertState {
  active('Active', Icons.notifications_active),
  acknowledged('Acknowledged', Icons.check),
  resolved('Resolved', Icons.done_all),
  unknown('Unknown', Icons.help_outline);

  const AlertState(this.label, this.icon);
  final String label;
  final IconData icon;

  static AlertState parse(String? code) => switch (code?.toUpperCase()) {
        'ACTIVE' || 'OPEN' || 'OPENED' => active,
        'ACKNOWLEDGED' => acknowledged,
        'RESOLVED' || 'CLEARED' => resolved,
        _ => unknown,
      };

  Color color(IndustrialColors c) => switch (this) {
        active => c.unhealthy,
        acknowledged => c.automatic,
        resolved => c.healthy,
        unknown => c.offline,
      };
}

/// Operating mode of equipment: automatic is blue, manual is orange (section 5.2).
enum OperatingMode {
  automatic('Automatic', Icons.autorenew),
  manual('Manual', Icons.back_hand_outlined),
  unknown('Unknown', Icons.help_outline);

  const OperatingMode(this.label, this.icon);
  final String label;
  final IconData icon;

  static OperatingMode parse(String? code) => switch (code?.toUpperCase()) {
        'AUTOMATIC' || 'AUTO' => automatic,
        'MANUAL' => manual,
        _ => unknown,
      };

  Color color(IndustrialColors c) => switch (this) {
        automatic => c.automatic,
        manual => c.manual,
        unknown => c.offline,
      };
}

/// How old a reading is. A different dimension from health: a healthy device can still show stale data.
enum Freshness {
  live('Live', Icons.sensors),
  recent('Recent', Icons.schedule),
  stale('Stale', Icons.history),
  unknown('No data', Icons.help_outline);

  const Freshness(this.label, this.icon);
  final String label;
  final IconData icon;

  /// [age] is how long ago the reading was taken; [interval] is the device's reporting interval.
  static Freshness of(Duration? age, {required Duration interval}) {
    if (age == null || age.isNegative) return unknown;
    if (age <= interval * 2) return live;
    if (age <= interval * 6) return recent;
    return stale;
  }

  Color color(IndustrialColors c) => switch (this) {
        live => c.healthy,
        recent => c.warning,
        stale => c.stale,
        unknown => c.offline,
      };
}
