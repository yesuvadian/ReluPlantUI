// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// One device row of `GET /org/health/devices`: health with the reasons, since when, and when it last reported.
class DeviceHealth {
  const DeviceHealth({required this.deviceId, required this.name, required this.hardwareId, required this.health, this.reasons = const [], this.lifecycle, this.deviceType, this.since, this.lastRecordedAt, this.lastContactAt, this.color});

  factory DeviceHealth.fromJson(Map<String, dynamic> j) => DeviceHealth(
        deviceId: (j['device_id'] ?? j['id'] ?? '').toString(),
        name: (j['name'] as String?)?.isNotEmpty == true ? j['name'] as String : (j['hardware_id'] as String? ?? ''),
        hardwareId: j['hardware_id'] as String? ?? '',
        health: j['health'] as String?,
        reasons: [for (final r in (j['reasons'] as List? ?? const [])) r.toString()],
        lifecycle: j['lifecycle'] as String?,
        deviceType: j['device_type_code'] as String?,
        since: _t(j['since']),
        lastRecordedAt: _t(j['last_recorded_at']),
        lastContactAt: _t(j['last_contact_at']),
        color: j['color'] as String?,
      );

  final String deviceId, name, hardwareId;
  final String? health, lifecycle, deviceType, color;
  final List<String> reasons;
  final DateTime? since, lastRecordedAt, lastContactAt;
}

/// The organization's overall status. `scope` says whose view it is: a user with SELECTED device access gets
/// `YOUR_DEVICES` (counts for their devices only, no organization status), and that must never be shown as the
/// organization's.
class HealthSummary {
  const HealthSummary({required this.scope, this.status, this.active = 0, this.healthy = 0, this.unhealthy = 0, this.uncertain = 0});

  factory HealthSummary.fromJson(Map<String, dynamic> j) => HealthSummary(
        scope: j['scope'] as String? ?? 'ORGANIZATION',
        status: j['status'] as String?,
        active: (j['active_devices'] as num?)?.toInt() ?? 0,
        healthy: (j['healthy_devices'] as num?)?.toInt() ?? 0,
        unhealthy: (j['unhealthy_devices'] as num?)?.toInt() ?? 0,
        uncertain: (j['uncertain_devices'] as num?)?.toInt() ?? 0,
      );

  final String scope;

  /// GREEN, RED or null. Null (and a YOUR_DEVICES scope) means there is no organization-wide status to show.
  final String? status;
  final int active, healthy, unhealthy, uncertain;

  bool get isOrganizationWide => scope == 'ORGANIZATION';
}

/// One line of the operational log (`GET /org/logs`): a health change, or an alert opening or resolving.
class LogEntry {
  const LogEntry({required this.id, required this.kind, required this.summary, this.at, this.deviceId, this.severity, this.alertId, this.reasons = const [], this.resolutionReason});

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        id: j['id'].toString(),
        kind: j['kind'] as String? ?? '',
        summary: (j['summary'] ?? '').toString(),
        at: _t(j['at']),
        deviceId: j['device_id']?.toString(),
        severity: j['severity'] as String?,
        alertId: j['alert_id']?.toString(),
        reasons: [for (final r in (j['reasons'] as List? ?? const [])) r.toString()],
        resolutionReason: j['resolution_reason'] as String?,
      );

  final String id, kind, summary;
  final DateTime? at;
  final String? deviceId, severity, alertId, resolutionReason;
  final List<String> reasons;

  bool get isHealth => kind == 'HEALTH';
  bool get isAlert => kind.startsWith('ALERT');

  /// `HEALTHY -> OFFLINE` split into its two sides, or null when the summary is not a transition.
  (String, String)? get transition {
    final parts = summary.split('->').map((e) => e.trim()).toList();
    return parts.length == 2 && parts.every((p) => p.isNotEmpty) ? (parts[0], parts[1]) : null;
  }

  /// The log's own words for what happened.
  String get kindLabel => switch (kind) {
        'HEALTH' => 'Health changed',
        'ALERT_OPENED' => 'Alert opened',
        'ALERT_RESOLVED' => 'Alert resolved',
        'ALERT_ACKNOWLEDGED' => 'Alert acknowledged',
        final k => k.split('_').where((w) => w.isNotEmpty).map((w) => w[0] + w.substring(1).toLowerCase()).join(' '),
      };
}
