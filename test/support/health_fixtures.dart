// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Shaped like the real API's `GET /org/health/devices` rows (captured from the simulator plant).
Map<String, Object?> healthRowJson({String id = 'd1', String name = 'Boiler 2', String health = 'OFFLINE', List<String>? reasons, String since = '2026-12-04T11:32:39+05:30', String? last = '2026-12-04T11:31:59+05:30'}) => {
      'device_id': id,
      'organization_id': 'org-1',
      'name': name,
      'hardware_id': 'HW-$id',
      'device_type_code': 'BOILER',
      'lifecycle': 'ACTIVE',
      'health': health,
      'color': health == 'HEALTHY' ? 'GREEN' : 'RED',
      'reasons': reasons ?? (health == 'HEALTHY' ? <String>[] : ['OFFLINE']),
      'checks': <Object?>[],
      'since': since,
      'last_recorded_at': last,
      'last_contact_at': last,
      'policy_version': 1,
    };

/// The real endpoint answers the page envelope AND a summary of the same view.
Map<String, Object?> healthPageJson(List<Map<String, Object?>> rows, {String scope = 'ORGANIZATION', String? status = 'RED', int? total, bool more = false, int page = 1}) => {
      'scope': scope,
      'summary': {'status': status, 'active_devices': rows.length, 'healthy_devices': rows.where((r) => r['health'] == 'HEALTHY').length, 'unhealthy_devices': rows.where((r) => r['health'] != 'HEALTHY').length, 'uncertain_devices': 0},
      'items': rows,
      'page': page,
      'page_size': 20,
      'total': total ?? rows.length,
      'has_more': more,
    };

/// Shaped like the real `GET /org/logs` answer: health changes and alert events in one list.
List<Map<String, Object?>> logRowsJson() => [
      {'id': 'l1', 'at': '2026-12-04T11:32:39+05:30', 'kind': 'HEALTH', 'device_id': 'd1', 'summary': 'HEALTHY -> OFFLINE', 'reasons': ['OFFLINE']},
      {'id': 'l2', 'at': '2026-12-04T11:31:56+05:30', 'kind': 'HEALTH', 'device_id': 'd1', 'summary': 'OFFLINE -> HEALTHY', 'reasons': <String>[]},
      {'id': 'l3:ALERT_OPENED', 'at': '2026-12-04T06:01:55+00:00', 'kind': 'ALERT_OPENED', 'device_id': 'd1', 'summary': 'Boiler 2 water temperature high', 'severity': 'CRITICAL', 'alert_id': 'a1', 'resolution_reason': null},
    ];

Map<String, Object?> logPageJson(List<Map<String, Object?>> items, {bool more = false, String? next}) => {'items': items, 'has_more': more, 'next_cursor': next};
