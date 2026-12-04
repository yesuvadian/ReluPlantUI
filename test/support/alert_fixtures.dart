// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Shaped like the real API's `GET /org/alerts` rows (captured from the simulator plant).
Map<String, Object?> alertJson({
  String id = 'a1',
  String title = 'Boiler 1 water temperature high',
  String status = 'ACTIVE',
  String severity = 'HIGH',
  bool critical = false,
  String device = 'Boiler 1',
  String? acknowledgedAt,
  String? resolvedAt,
  String? reason,
  String opened = '2026-12-03T10:52:43+00:00',
}) =>
    {
      'id': id,
      'title': title,
      'message': 'Boiler water temperature above 120.0 on $device',
      'status': status,
      'severity': severity,
      'critical': critical,
      'device_id': 'dev-$id',
      'device_name': device,
      'alert_type': 'HIGH_TEMPERATURE',
      'stage': 1,
      'site': {'id': 's1', 'code': 'PLANT', 'name': 'Boiler house'},
      'opened_at': opened,
      'acknowledged_at': acknowledgedAt,
      'acknowledged_by': acknowledgedAt == null ? null : 'user-1',
      'resolved_at': resolvedAt,
      'resolution_reason': reason,
      'recommended_action': 'Check the thermostat and the plant demand.',
      'trigger': {'path': r'$.telemetry.data.temperature', 'field': 'temperature', 'value': 121.3, 'operator': 'GT', 'threshold': 120.0},
    };
