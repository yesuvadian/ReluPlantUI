// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Shaped exactly like the real API's answers (captured from the running backend with simulator data).
Map<String, Object?> deviceRowJson({String id = 'd1', String name = 'Boiler 1', String health = 'HEALTHY', String status = 'ACTIVE', String? site = 'Main Plant', String? mode = 'AUTO', double? runtime = 57600, String last = '2026-12-03T10:56:00+00:00', String type = 'BOILER'}) => {
      'id': id,
      'hardware_id': 'HW-$id',
      'name': name,
      'status': status,
      'device_type_code': type,
      'health': health,
      'health_reasons': health == 'HEALTHY' ? <String>[] : ['NO_RECENT_DATA'],
      'last_recorded_at': last,
      'site': site == null ? null : {'code': 'MAIN', 'name': site},
      'operating_mode': mode,
      'runtime_today_seconds': runtime,
    };

Map<String, Object?> pageJson(List<Map<String, Object?>> items, {int page = 1, int pageSize = 20, int? total, bool? hasMore}) => {
      'items': items,
      'page': page,
      'page_size': pageSize,
      'total': total ?? items.length,
      'has_more': hasMore ?? false,
    };

Map<String, Object?> deviceDetailJson({String id = 'd1', String name = 'Boiler 2', String health = 'HEALTHY', Map<String, Object?>? values, bool alerts = true, Map<String, Object?>? maintenance, String? last, String unit = '\u00B0C'}) => {
      'id': id,
      'organization_id': 'org-1',
      'hardware_id': 'HW-$id',
      'name': name,
      'status': 'ACTIVE',
      'device_type': {'id': 't1', 'code': 'BOILER', 'name': 'Hot-water boiler'},
      'hardware_model': {'id': 'm1', 'code': 'CTRL', 'name': 'Boiler controller'},
      'health': {'status': health, 'color': null, 'reasons': health == 'HEALTHY' ? <String>[] : ['NO_RECENT_DATA']},
      'last_recorded_at': last ?? DateTime.now().toUtc().subtract(const Duration(seconds: 10)).toIso8601String(),
      'last_contact_at': DateTime.now().toUtc().toIso8601String(),
      'connectivity': {'last_contact_at': DateTime.now().toUtc().toIso8601String(), 'last_result': 'ACCEPTED', 'consecutive_rejections': 0, 'last_rejection_code': null, 'clock_status': 'OK', 'clock_offset_seconds': 0.016},
      'latest_values': values ?? {'mode': 'AUTO', 'temperature': 82.84},
      'parameters': {
        'mode': {'display_name': 'Mode', 'unit': null, 'precision': null, 'min': null, 'max': null, 'operating_mode': true},
        'temperature': {'display_name': 'Water temperature', 'unit': unit, 'precision': 1, 'min': -50, 'max': 120, 'operating_mode': false},
      },
      if (alerts) 'alerts': {'active': 1, 'critical': 1},
      'location': {'site': {'name': 'Main Plant'}},
      'maintenance': maintenance,
    };

Map<String, Object?> trendJson({List<double?>? avgs}) {
  final values = avgs ?? [80.0, 82.0, null, 85.0];
  return {
    'device_id': 'd1',
    'name': 'Boiler 2',
    'bucket': 'hour',
    'timezone': 'Asia/Kolkata',
    'fields': {
      'temperature': {
        'display_name': 'Water temperature',
        'unit': '\u00B0C',
        'precision': 1,
        'buckets': [
          for (var i = 0; i < values.length; i++)
            {'start': '2026-12-03T0$i:00:00+00:00', 'end': '2026-12-03T0${i + 1}:00:00+00:00', 'label': '2026-12-03T1$i:00:00+05:30', 'count': values[i] == null ? 0 : 6, 'min': values[i] == null ? null : values[i]! - 1, 'avg': values[i], 'max': values[i] == null ? null : values[i]! + 1},
        ],
      },
    },
  };
}

Map<String, Object?> historyEntryJson(int i) => {
      'id': 'h$i',
      'received_at': '2026-12-03T16:27:${(10 + i).toString().padLeft(2, '0')}+05:30',
      'recorded_at': '2026-12-03T10:57:${(10 + i).toString().padLeft(2, '0')}Z',
      'message_id': 'm$i',
      'quality': i == 2 ? 'SUSPECT' : 'GOOD',
      'ordering': 'IN_ORDER',
      'data': {'mode': 'AUTO', 'temperature': 80.0 + i},
    };

Map<String, Object?> cursorJson(List<Map<String, Object?>> items, {bool more = false, String? next}) => {'items': items, 'has_more': more, 'next_cursor': next};

/// Shaped like the real API's health-events answer.
Map<String, Object?> healthEventJson(int i, {String from = 'OFFLINE', String to = 'HEALTHY', List<String> reasons = const []}) => {
      'id': 'e$i',
      'organization_id': 'org-1',
      'device_id': 'd1',
      'at': '2026-12-03T16:2$i:02+05:30',
      'from_status': from,
      'to_status': to,
      'reasons': reasons,
    };
