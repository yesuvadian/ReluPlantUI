// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// What fired the alert: the reading, the operator and the limit (`123.6 > 120`).
class AlertTrigger {
  const AlertTrigger({this.field, this.value, this.operator, this.threshold});
  factory AlertTrigger.fromJson(Map<String, dynamic> j) => AlertTrigger(field: j['field'] as String?, value: j['value'], operator: j['operator'] as String?, threshold: j['threshold']);
  final String? field, operator;
  final Object? value, threshold;

  static const _symbols = {'GT': '>', 'GTE': '>=', 'LT': '<', 'LTE': '<=', 'EQ': '=', 'NEQ': '!='};

  /// `temperature 121.3 > 120.0`, or null when the API sent no trigger.
  String? get text {
    if (value == null && threshold == null) return null;
    final op = _symbols[operator] ?? operator ?? '';
    return [if (field != null) field!, '$value', op, '$threshold'].where((e) => e.isNotEmpty && e != 'null').join(' ');
  }
}

/// One alert from `GET /org/alerts`. `critical` and `severity` are separate: the API flags an alert critical by
/// its rule, and a critical alert cannot be resolved by an organization user (Super Admin disposition).
class OrgAlert {
  const OrgAlert({required this.id, required this.title, required this.status, required this.severity, required this.critical, required this.deviceId, required this.deviceName, this.message, this.alertType, this.site, this.openedAt, this.acknowledgedAt, this.acknowledgedBy, this.resolvedAt, this.resolutionReason, this.recommendedAction, this.trigger, this.stage = 1});

  factory OrgAlert.fromJson(Map<String, dynamic> j) => OrgAlert(
        id: j['id'].toString(),
        title: j['title'] as String? ?? '',
        message: j['message'] as String?,
        status: j['status'] as String? ?? '',
        severity: j['severity'] as String?,
        critical: j['critical'] == true,
        deviceId: (j['device_id'] ?? '').toString(),
        deviceName: (j['device_name'] as String?)?.isNotEmpty == true ? j['device_name'] as String : (j['device_id'] ?? '').toString(),
        alertType: j['alert_type'] as String?,
        site: j['site'] is Map ? (j['site'] as Map)['name'] as String? : j['site'] as String?,
        openedAt: _t(j['opened_at']),
        acknowledgedAt: _t(j['acknowledged_at']),
        acknowledgedBy: j['acknowledged_by']?.toString(),
        resolvedAt: _t(j['resolved_at']),
        resolutionReason: j['resolution_reason'] as String?,
        recommendedAction: j['recommended_action'] as String?,
        trigger: j['trigger'] is Map ? AlertTrigger.fromJson(_m(j['trigger'])) : null,
        stage: j['stage'] is num ? (j['stage'] as num).toInt() : 1,
      );

  final String id, title, status, deviceId, deviceName;
  final String? message, severity, alertType, site, acknowledgedBy, resolutionReason, recommendedAction;
  final bool critical;
  final DateTime? openedAt, acknowledgedAt, resolvedAt;
  final AlertTrigger? trigger;
  final int stage;

  bool get isActive => status == 'ACTIVE';
  bool get isAcknowledged => acknowledgedAt != null;

  /// Acknowledge is offered while the alert is active and nobody has acknowledged it yet.
  bool get canAcknowledge => isActive && !isAcknowledged;

  /// An organization user may resolve an active alert only if it is not critical (the API refuses otherwise with
  /// CRITICAL_DISPOSITION_APPROVAL_REQUIRED). Showing the button only when it can work avoids a pointless error.
  bool get canResolve => isActive && !critical;

  /// The lifecycle state in the app's words: Active, Acknowledged or Resolved.
  String get lifecycle => !isActive ? 'RESOLVED' : (isAcknowledged ? 'ACKNOWLEDGED' : 'ACTIVE');

  /// Why it ended, in words (`RECOVERY_CONDITION` becomes `Recovered`).
  String? get resolutionText => switch (resolutionReason) {
        null => null,
        'RECOVERY_CONDITION' => 'Recovered by itself',
        final r => r.split('_').where((w) => w.isNotEmpty).map((w) => w[0] + w.substring(1).toLowerCase()).join(' '),
      };

  OrgAlert copyWith({String? status, DateTime? acknowledgedAt, String? acknowledgedBy, DateTime? resolvedAt, String? resolutionReason}) => OrgAlert(
        id: id,
        title: title,
        message: message,
        status: status ?? this.status,
        severity: severity,
        critical: critical,
        deviceId: deviceId,
        deviceName: deviceName,
        alertType: alertType,
        site: site,
        openedAt: openedAt,
        acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
        acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
        resolvedAt: resolvedAt ?? this.resolvedAt,
        resolutionReason: resolutionReason ?? this.resolutionReason,
        recommendedAction: recommendedAction,
        trigger: trigger,
        stage: stage,
      );
}
