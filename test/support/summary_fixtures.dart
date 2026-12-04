// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// A summary shaped exactly like the real API's answer (captured from the running backend), with realistic numbers.
Map<String, Object?> summaryJson({
  int equipment = 20,
  int healthy = 16,
  int unhealthy = 3,
  int offline = 1,
  bool alerts = true,
  bool availability = true,
  bool runtime = true,
  bool maintenance = true,
  List<Map<String, Object?>>? recent,
  List<Map<String, Object?>>? byDay,
  List<Map<String, Object?>>? availabilityDays,
}) {
  final days = ['2026-12-01', '2026-12-02', '2026-12-03'];
  return {
    'from': '2026-11-26T10:47:41+00:00',
    'to': '2026-12-03T10:47:41+00:00',
    'timezone': 'Asia/Kolkata',
    'filters': {'site_id': null, 'device_id': null, 'device_type': null},
    'kpis': {
      'equipment': equipment,
      'healthy': healthy,
      'unhealthy': unhealthy,
      'offline': offline,
      'stale': 0,
      'unknown': equipment - healthy - unhealthy - offline,
      'pending': 0,
      'disabled': 0,
      'healthy_percent': equipment == 0 ? null : 80.0,
      'unhealthy_percent': equipment == 0 ? null : 15.0,
      'offline_percent': equipment == 0 ? null : 5.0,
      if (availability) 'connectivity_percent': 95.0,
      if (availability) 'availability_percent': 98.2,
      if (alerts) 'active_alerts': 7,
      if (alerts) 'alerts_in_period': 27,
      if (runtime) 'avg_runtime_hours_per_device_per_day': 16.7,
      if (maintenance) 'maintenance_active': 2,
    },
    'health_by_type': [
      {'device_type': 'BOILER', 'devices': 12, 'healthy': 10, 'unhealthy': 2, 'offline': 0, 'stale': 0, 'unknown': 0, 'pending': 0, 'disabled': 0},
      {'device_type': 'PUMP', 'devices': 8, 'healthy': 6, 'unhealthy': 1, 'offline': 1, 'stale': 0, 'unknown': 0, 'pending': 0, 'disabled': 0},
    ],
    'availability': availability
        ? {
            'connectivity_percent': 95.0,
            'availability_percent': 98.2,
            'offline_periods': 3,
            'by_day': availabilityDays ?? [
              {'date': days[0], 'online_percent': 95.0, 'healthy_percent': 94.0},
              {'date': days[1], 'online_percent': null, 'healthy_percent': null},
              {'date': days[2], 'online_percent': 100.0, 'healthy_percent': 99.0},
            ],
          }
        : null,
    'alerts': alerts
        ? {
            'totals': {'opened': 27, 'critical': 3, 'acknowledged': 20, 'resolved': 18, 'still_active': 7},
            'by_severity': [
              {'severity': 'CRITICAL', 'count': 3},
              {'severity': 'HIGH', 'count': 8}
            ],
            'by_day': byDay ??
                [
                  {'date': days[0], 'count': 4, 'by_severity': {'CRITICAL': 1, 'HIGH': 3}},
                  {'date': days[1], 'count': 0, 'by_severity': <String, Object?>{}},
                  {'date': days[2], 'count': 6, 'by_severity': {'CRITICAL': 2, 'WARNING': 4}},
                ],
            'frequent_faults': [
              {'name': 'High Steam Temperature', 'count': 7},
              {'name': 'Low Water Level', 'count': 5}
            ],
            'active_by_severity': {'CRITICAL': 1, 'HIGH': 6},
            'recent': recent ??
                [
                  {'alert_id': 'a1', 'device': 'Boiler B-02', 'severity': 'CRITICAL', 'status': 'ACTIVE', 'title': 'High Steam Temperature', 'opened_at': '2026-12-03T08:56:00+00:00', 'site': {'name': 'Main Plant'}, 'trigger': {'value': 123.6, 'threshold': 120}},
                  {'alert_id': 'a2', 'device': 'Boiler B-03', 'severity': 'HIGH', 'status': 'ACKNOWLEDGED', 'title': 'Low Water Level', 'opened_at': '2026-12-03T08:10:00+00:00', 'site': 'Utility Area', 'trigger': {'value': 18.2, 'threshold': 20}},
                ],
          }
        : null,
    'runtime': runtime
        ? {
            'avg_hours_per_device_per_day': 16.7,
            'by_device': [
              {'device_id': 'd1', 'name': 'Boiler B-01', 'hardware_id': 'B01', 'running_hours': 158.4, 'starts': 3},
              {'device_id': 'd2', 'name': 'Boiler B-02', 'hardware_id': 'B02', 'running_hours': 151.2, 'starts': 4},
            ],
            'by_type': [
              {'device_type': 'BOILER', 'devices': 2, 'running_hours': 309.6, 'avg_hours_per_device_per_day': 22.1, 'modes': {'field': 'mode', 'percent': {'AUTO': 88.5, 'MANUAL': 9.2}}},
            ],
          }
        : null,
    'maintenance': maintenance
        ? {
            'total': 20,
            'by_status': {'ACTIVE': 5, 'COMPLETED': 12, 'CANCELLED': 0, 'EXPIRED': 3},
            'active_now': 5,
            'completion_percent': 60.0,
          }
        : null,
  };
}

/// What the real API returned for the dev organization before any device reported: one unknown device, no data.
Map<String, Object?> emptyRealSummaryJson() => {
      'from': '2026-11-26T10:47:41+00:00',
      'to': '2026-12-03T10:47:41+00:00',
      'timezone': 'Asia/Kolkata',
      'filters': {},
      'kpis': {'equipment': 1, 'healthy': 0, 'unhealthy': 0, 'offline': 0, 'stale': 0, 'unknown': 1, 'pending': 0, 'disabled': 0, 'healthy_percent': 0.0, 'unhealthy_percent': 0.0, 'offline_percent': 0.0, 'connectivity_percent': 0.0, 'availability_percent': 0.0, 'active_alerts': 0, 'alerts_in_period': 0, 'avg_runtime_hours_per_device_per_day': null, 'maintenance_active': 0},
      'health_by_type': [
        {'device_type': 'BOILER', 'devices': 1, 'healthy': 0, 'unhealthy': 0, 'offline': 0, 'stale': 0, 'unknown': 1, 'pending': 0, 'disabled': 0}
      ],
      'availability': {
        'connectivity_percent': 0.0,
        'availability_percent': 0.0,
        'offline_periods': 0,
        'by_day': [
          {'date': '2026-12-02', 'online_percent': null, 'healthy_percent': null},
          {'date': '2026-12-03', 'online_percent': null, 'healthy_percent': null}
        ],
      },
      'alerts': {
        'totals': {'opened': 0, 'critical': 0, 'acknowledged': 0, 'resolved': 0, 'still_active': 0},
        'by_severity': <Object?>[],
        'by_day': [
          {'date': '2026-12-02', 'count': 0, 'by_severity': <String, Object?>{}}
        ],
        'frequent_faults': <Object?>[],
        'active_by_severity': <String, Object?>{},
        'recent': <Object?>[],
      },
      'runtime': {'avg_hours_per_device_per_day': null, 'by_device': <Object?>[], 'by_type': <Object?>[]},
      'maintenance': {'total': 0, 'by_status': {'ACTIVE': 0, 'COMPLETED': 0, 'CANCELLED': 0, 'EXPIRED': 0}, 'active_now': 0, 'completion_percent': null},
    };
