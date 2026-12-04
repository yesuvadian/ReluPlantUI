// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

double? _d(Object? v) => v is num ? v.toDouble() : null;
int _i(Object? v) => v is num ? v.toInt() : 0;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// One row of `GET /org/devices`. A missing runtime is null, never zero.
class EquipmentRow {
  const EquipmentRow({required this.id, required this.hardwareId, required this.name, required this.status, required this.health, this.deviceType, this.healthReasons = const [], this.lastRecordedAt, this.site, this.operatingMode, this.runtimeTodaySeconds});

  factory EquipmentRow.fromJson(Map<String, dynamic> j) => EquipmentRow(
        id: j['id'] as String,
        hardwareId: j['hardware_id'] as String? ?? '',
        name: (j['name'] as String?)?.isNotEmpty == true ? j['name'] as String : (j['hardware_id'] as String? ?? ''),
        status: j['status'] as String? ?? '',
        health: j['health'] as String?,
        deviceType: j['device_type_code'] as String?,
        healthReasons: [for (final r in (j['health_reasons'] as List? ?? const [])) r.toString()],
        lastRecordedAt: _t(j['last_recorded_at']),
        site: j['site'] is Map ? (j['site'] as Map)['name'] as String? ?? (j['site'] as Map)['code'] as String? : j['site'] as String?,
        operatingMode: j['operating_mode'] as String?,
        runtimeTodaySeconds: _d(j['runtime_today_seconds']),
      );

  final String id, hardwareId, name, status;
  final String? health, deviceType, site, operatingMode;
  final List<String> healthReasons;
  final DateTime? lastRecordedAt;
  final double? runtimeTodaySeconds;

  double? get runtimeTodayHours => runtimeTodaySeconds == null ? null : runtimeTodaySeconds! / 3600;
}

/// Display metadata for one reading from the device type's parameters.
class ParameterInfo {
  const ParameterInfo({required this.key, required this.displayName, this.unit, this.precision, this.min, this.max, this.operatingMode = false});

  factory ParameterInfo.fromJson(String key, Map<String, dynamic> j) => ParameterInfo(
        key: key,
        displayName: (j['display_name'] as String?)?.isNotEmpty == true ? j['display_name'] as String : key,
        unit: _cleanUnit(j['unit'] as String?),
        precision: j['precision'] is num ? (j['precision'] as num).toInt() : null,
        min: _d(j['min']),
        max: _d(j['max']),
        operatingMode: j['operating_mode'] == true,
      );

  final String key, displayName;
  final String? unit;
  final int? precision;
  final double? min, max;
  final bool operatingMode;

  /// `125.04` with precision 1 becomes `125.0 °C`. Non-numbers are shown as given.
  String format(Object? value) {
    if (value == null) return '-';
    final shown = value is num ? (precision != null ? value.toStringAsFixed(precision!) : (value == value.roundToDouble() ? value.toInt().toString() : value.toString())) : value.toString();
    return unit == null ? shown : '$shown $unit';
  }

  /// A reading outside the configured limits is shown as out of range (a hint only: the backend decides alerts).
  bool outOfRange(Object? value) => value is num && ((min != null && value < min!) || (max != null && value > max!));
}

/// A unit that came through broken (mojibake from a bad encoding) is dropped rather than shown as garbage.
String? _cleanUnit(String? u) {
  if (u == null || u.isEmpty) return null;
  if (u.contains('\uFFFD')) return null;
  return u;
}

class Connectivity {
  const Connectivity({this.lastContactAt, this.lastResult, this.consecutiveRejections = 0, this.lastRejectionCode, this.clockStatus, this.clockOffsetSeconds, this.clockNote});
  factory Connectivity.fromJson(Map<String, dynamic> j) => Connectivity(
        lastContactAt: _t(j['last_contact_at']),
        lastResult: j['last_result'] as String?,
        consecutiveRejections: _i(j['consecutive_rejections']),
        lastRejectionCode: j['last_rejection_code'] as String?,
        clockStatus: j['clock_status'] as String?,
        clockOffsetSeconds: _d(j['clock_offset_seconds']),
        clockNote: j['clock_note'] as String?,
      );
  final DateTime? lastContactAt;
  final String? lastResult, lastRejectionCode, clockStatus, clockNote;
  final int consecutiveRejections;
  final double? clockOffsetSeconds;
}

class ActiveMaintenance {
  const ActiveMaintenance({required this.id, required this.type, required this.status, this.startedAt, this.expectedEndAt});
  factory ActiveMaintenance.fromJson(Map<String, dynamic> j) => ActiveMaintenance(id: j['id'].toString(), type: j['type'] as String? ?? '', status: j['status'] as String? ?? '', startedAt: _t(j['started_at']), expectedEndAt: _t(j['expected_end_at']));
  final String id, type, status;
  final DateTime? startedAt, expectedEndAt;
}

/// `GET /org/devices/{id}`.
class EquipmentDetail {
  const EquipmentDetail({required this.id, required this.name, required this.hardwareId, required this.status, required this.health, required this.healthReasons, required this.latestValues, required this.parameters, required this.connectivity, this.deviceTypeName, this.deviceTypeCode, this.modelName, this.lastRecordedAt, this.activeAlerts, this.criticalAlerts, this.site, this.asset, this.maintenance});

  factory EquipmentDetail.fromJson(Map<String, dynamic> j) {
    final type = _m(j['device_type']);
    final model = _m(j['hardware_model']);
    final health = _m(j['health']);
    final alerts = j['alerts'] is Map ? _m(j['alerts']) : null;
    final loc = _m(j['location']);
    return EquipmentDetail(
      id: j['id'] as String,
      name: (j['name'] as String?)?.isNotEmpty == true ? j['name'] as String : (j['hardware_id'] as String? ?? ''),
      hardwareId: j['hardware_id'] as String? ?? '',
      status: j['status'] as String? ?? '',
      health: health['status'] as String?,
      healthReasons: [for (final r in (health['reasons'] as List? ?? const [])) r.toString()],
      latestValues: _m(j['latest_values']),
      parameters: {for (final e in _m(j['parameters']).entries) e.key: ParameterInfo.fromJson(e.key, _m(e.value))},
      connectivity: Connectivity.fromJson(_m(j['connectivity'])),
      deviceTypeName: type['name'] as String?,
      deviceTypeCode: type['code'] as String?,
      modelName: model['name'] as String?,
      lastRecordedAt: _t(j['last_recorded_at']),
      activeAlerts: alerts == null ? null : _i(alerts['active']),
      criticalAlerts: alerts == null ? null : _i(alerts['critical']),
      site: (loc['site'] is Map ? (loc['site'] as Map)['name'] : loc['site'])?.toString(),
      asset: (loc['asset'] is Map ? (loc['asset'] as Map)['name'] : loc['asset'])?.toString(),
      maintenance: j['maintenance'] is Map ? ActiveMaintenance.fromJson(_m(j['maintenance'])) : null,
    );
  }

  final String id, name, hardwareId, status;
  final String? health, deviceTypeName, deviceTypeCode, modelName, site, asset;
  final List<String> healthReasons;
  final Map<String, dynamic> latestValues;
  final Map<String, ParameterInfo> parameters;
  final Connectivity connectivity;
  final DateTime? lastRecordedAt;

  /// Null when the caller may not see alerts.
  final int? activeAlerts, criticalAlerts;
  final ActiveMaintenance? maintenance;

  /// The operating-mode reading (the parameter flagged operating_mode), if the device type has one.
  String? get operatingMode {
    for (final p in parameters.values) {
      if (p.operatingMode) return latestValues[p.key]?.toString();
    }
    return null;
  }

  /// How long ago the device last recorded a reading.
  Duration? ageAt(DateTime now) => lastRecordedAt == null ? null : now.difference(lastRecordedAt!);
}

/// One bucket of a telemetry trend. Null min, average and max mean no readings: a gap, never zero.
class TrendBucket {
  const TrendBucket({required this.label, required this.count, this.min, this.avg, this.max});
  factory TrendBucket.fromJson(Map<String, dynamic> j) => TrendBucket(label: j['label'] as String? ?? '', count: _i(j['count']), min: _d(j['min']), avg: _d(j['avg']), max: _d(j['max']));
  final String label;
  final int count;
  final double? min, avg, max;
}

class TrendField {
  const TrendField({required this.key, required this.displayName, required this.buckets, this.unit, this.precision});
  final String key, displayName;
  final String? unit;
  final int? precision;
  final List<TrendBucket> buckets;
  bool get hasData => buckets.any((b) => b.avg != null);
}

class TelemetryTrend {
  const TelemetryTrend({required this.bucket, required this.timezone, required this.fields});
  factory TelemetryTrend.fromJson(Map<String, dynamic> j) {
    final fields = <TrendField>[];
    for (final e in _m(j['fields']).entries) {
      final f = _m(e.value);
      fields.add(TrendField(
        key: e.key,
        displayName: (f['display_name'] as String?)?.isNotEmpty == true ? f['display_name'] as String : e.key,
        unit: _cleanUnit(f['unit'] as String?),
        precision: f['precision'] is num ? (f['precision'] as num).toInt() : null,
        buckets: [for (final b in (f['buckets'] as List? ?? const [])) TrendBucket.fromJson(_m(b))],
      ));
    }
    return TelemetryTrend(bucket: j['bucket'] as String? ?? 'hour', timezone: j['timezone'] as String? ?? 'UTC', fields: fields);
  }
  final String bucket, timezone;
  final List<TrendField> fields;
}

/// One accepted packet from `GET /org/devices/{id}/history` (cursor pages).
class HistoryEntry {
  const HistoryEntry({required this.id, required this.recordedAt, required this.receivedAt, required this.quality, required this.data, this.ordering});
  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'].toString(),
        recordedAt: _t(j['recorded_at']),
        receivedAt: _t(j['received_at']),
        quality: j['quality'] as String? ?? '',
        ordering: j['ordering'] as String?,
        data: _m(j['data']),
      );
  final String id, quality;
  final String? ordering;
  final DateTime? recordedAt, receivedAt;
  final Map<String, dynamic> data;
}

class HealthEvent {
  const HealthEvent({required this.id, required this.at, required this.from, required this.to, this.reasons = const []});
  factory HealthEvent.fromJson(Map<String, dynamic> j) => HealthEvent(
        id: (j['id'] ?? '').toString(),
        at: _t(j['at'] ?? j['occurred_at'] ?? j['created_at']),
        from: (j['from_status'] ?? j['from'])?.toString(),
        to: (j['to_status'] ?? j['to'] ?? j['status'])?.toString(),
        reasons: [for (final r in (j['reasons'] as List? ?? const [])) r.toString()],
      );
  final String id;
  final DateTime? at;
  final String? from, to;
  final List<String> reasons;
}
