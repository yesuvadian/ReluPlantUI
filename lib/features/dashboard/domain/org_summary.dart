// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

double? _d(Object? v) => v is num ? v.toDouble() : null;
int _i(Object? v) => v is num ? v.toInt() : 0;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _l(Object? v) => v is List ? [for (final e in v) _m(e)] : const [];

/// KPI tiles. A percent or average the backend could not compute is null and the tile shows a dash, never zero.
class Kpis {
  const Kpis({
    required this.equipment,
    required this.healthy,
    required this.unhealthy,
    required this.offline,
    required this.stale,
    required this.unknown,
    required this.pending,
    required this.disabled,
    this.healthyPercent,
    this.unhealthyPercent,
    this.offlinePercent,
    this.connectivityPercent,
    this.availabilityPercent,
    this.activeAlerts,
    this.alertsInPeriod,
    this.avgRuntimeHours,
    this.maintenanceActive,
  });

  factory Kpis.fromJson(Map<String, dynamic> j) => Kpis(
        equipment: _i(j['equipment']),
        healthy: _i(j['healthy']),
        unhealthy: _i(j['unhealthy']),
        offline: _i(j['offline']),
        stale: _i(j['stale']),
        unknown: _i(j['unknown']),
        pending: _i(j['pending']),
        disabled: _i(j['disabled']),
        healthyPercent: _d(j['healthy_percent']),
        unhealthyPercent: _d(j['unhealthy_percent']),
        offlinePercent: _d(j['offline_percent']),
        connectivityPercent: _d(j['connectivity_percent']),
        availabilityPercent: _d(j['availability_percent']),
        activeAlerts: j.containsKey('active_alerts') ? _i(j['active_alerts']) : null,
        alertsInPeriod: j.containsKey('alerts_in_period') ? _i(j['alerts_in_period']) : null,
        avgRuntimeHours: _d(j['avg_runtime_hours_per_device_per_day']),
        maintenanceActive: j.containsKey('maintenance_active') ? _i(j['maintenance_active']) : null,
      );

  final int equipment, healthy, unhealthy, offline, stale, unknown, pending, disabled;
  final double? healthyPercent, unhealthyPercent, offlinePercent, connectivityPercent, availabilityPercent, avgRuntimeHours;

  /// Null when the caller may not see alerts (ORG_ALERTS.VIEW), or maintenance (ORG_MAINTENANCE.VIEW).
  final int? activeAlerts, alertsInPeriod, maintenanceActive;
}

class HealthByType {
  const HealthByType({required this.deviceType, required this.devices, required this.counts});

  factory HealthByType.fromJson(Map<String, dynamic> j) => HealthByType(
        deviceType: j['device_type'] as String? ?? 'OTHER',
        devices: _i(j['devices']),
        counts: {for (final s in _statuses) s: _i(j[s.toLowerCase()])},
      );

  static const _statuses = ['HEALTHY', 'UNHEALTHY', 'OFFLINE', 'STALE', 'UNKNOWN', 'PENDING', 'DISABLED'];
  final String deviceType;
  final int devices;
  final Map<String, int> counts;
}

/// One day of connectivity and availability. Null means no data for that day (a gap in the chart).
class DayAvailability {
  const DayAvailability({required this.date, this.onlinePercent, this.healthyPercent});
  factory DayAvailability.fromJson(Map<String, dynamic> j) =>
      DayAvailability(date: j['date'] as String, onlinePercent: _d(j['online_percent']), healthyPercent: _d(j['healthy_percent']));
  final String date;
  final double? onlinePercent, healthyPercent;
}

class Availability {
  const Availability({this.connectivityPercent, this.availabilityPercent, required this.offlinePeriods, required this.byDay});
  factory Availability.fromJson(Map<String, dynamic> j) => Availability(
        connectivityPercent: _d(j['connectivity_percent']),
        availabilityPercent: _d(j['availability_percent']),
        offlinePeriods: _i(j['offline_periods']),
        byDay: [for (final d in _l(j['by_day'])) DayAvailability.fromJson(d)],
      );
  final double? connectivityPercent, availabilityPercent;
  final int offlinePeriods;
  final List<DayAvailability> byDay;
}

class AlertDay {
  const AlertDay({required this.date, required this.count, required this.bySeverity});
  factory AlertDay.fromJson(Map<String, dynamic> j) =>
      AlertDay(date: j['date'] as String, count: _i(j['count']), bySeverity: {for (final e in _m(j['by_severity']).entries) e.key: _i(e.value)});
  final String date;
  final int count;
  final Map<String, int> bySeverity;
}

class FaultCount {
  const FaultCount({required this.name, required this.count});
  factory FaultCount.fromJson(Map<String, dynamic> j) =>
      FaultCount(name: (j['name'] ?? j['title'] ?? j['alert_type'] ?? j['type'] ?? '').toString(), count: _i(j['count'] ?? j['opened']));
  final String name;
  final int count;
}

class RecentAlert {
  const RecentAlert({required this.alertId, required this.device, required this.severity, required this.status, required this.title, this.site, this.openedAt, this.value, this.threshold, this.critical = false});

  factory RecentAlert.fromJson(Map<String, dynamic> j) {
    final trigger = _m(j['trigger']);
    return RecentAlert(
      alertId: (j['alert_id'] ?? j['id'] ?? '').toString(),
      device: (j['device'] ?? j['device_name'] ?? '').toString(),
      severity: j['severity'] as String?,
      status: j['status'] as String?,
      title: (j['title'] ?? j['alert_type'] ?? '').toString(),
      site: j['site'] is Map ? (j['site'] as Map)['name'] as String? : j['site'] as String?,
      openedAt: j['opened_at'] is String ? DateTime.tryParse(j['opened_at'] as String) : null,
      value: trigger['value'] ?? j['value'],
      threshold: trigger['threshold'] ?? j['threshold'],
      critical: j['critical'] == true,
    );
  }

  final String alertId, device, title;
  final String? severity, status, site;
  final DateTime? openedAt;
  final Object? value, threshold;
  final bool critical;
}

class AlertSection {
  const AlertSection({required this.opened, required this.critical, required this.stillActive, required this.byDay, required this.frequentFaults, required this.activeBySeverity, required this.recent});
  factory AlertSection.fromJson(Map<String, dynamic> j) {
    final totals = _m(j['totals']);
    return AlertSection(
      opened: _i(totals['opened']),
      critical: _i(totals['critical']),
      stillActive: _i(totals['still_active']),
      byDay: [for (final d in _l(j['by_day'])) AlertDay.fromJson(d)],
      frequentFaults: [for (final f in _l(j['frequent_faults'])) FaultCount.fromJson(f)],
      activeBySeverity: {for (final e in _m(j['active_by_severity']).entries) e.key: _i(e.value)},
      recent: [for (final r in _l(j['recent'])) RecentAlert.fromJson(r)],
    );
  }
  final int opened, critical, stillActive;
  final List<AlertDay> byDay;
  final List<FaultCount> frequentFaults;
  final Map<String, int> activeBySeverity;
  final List<RecentAlert> recent;
}

class DeviceRuntime {
  const DeviceRuntime({required this.name, required this.hours, required this.starts});
  factory DeviceRuntime.fromJson(Map<String, dynamic> j) => DeviceRuntime(name: (j['name'] ?? j['hardware_id'] ?? '').toString(), hours: _d(j['running_hours']) ?? 0, starts: _i(j['starts']));
  final String name;
  final double hours;
  final int starts;
}

/// Operating-mode split for one device type: percent of known time per mode value.
class ModeSplit {
  const ModeSplit({required this.deviceType, required this.field, required this.percent});
  final String deviceType, field;
  final Map<String, double?> percent;
}

class RuntimeSection {
  const RuntimeSection({this.avgHoursPerDay, required this.byDevice, required this.modes});
  factory RuntimeSection.fromJson(Map<String, dynamic> j) {
    final modes = <ModeSplit>[];
    for (final t in _l(j['by_type'])) {
      final m = _m(t['modes']);
      if (m.isEmpty) continue;
      modes.add(ModeSplit(deviceType: (t['device_type'] ?? '').toString(), field: (m['field'] ?? '').toString(), percent: {for (final e in _m(m['percent']).entries) e.key: _d(e.value)}));
    }
    return RuntimeSection(avgHoursPerDay: _d(j['avg_hours_per_device_per_day']), byDevice: [for (final d in _l(j['by_device'])) DeviceRuntime.fromJson(d)], modes: modes);
  }
  final double? avgHoursPerDay;
  final List<DeviceRuntime> byDevice;
  final List<ModeSplit> modes;
}

class MaintenanceSection {
  const MaintenanceSection({required this.total, required this.byStatus, required this.activeNow, this.completionPercent});
  factory MaintenanceSection.fromJson(Map<String, dynamic> j) => MaintenanceSection(
        total: _i(j['total']),
        byStatus: {for (final e in _m(j['by_status']).entries) e.key: _i(e.value)},
        activeNow: _i(j['active_now']),
        completionPercent: _d(j['completion_percent']),
      );
  final int total, activeNow;
  final Map<String, int> byStatus;
  final double? completionPercent;
}

/// `GET /org/dashboard/summary`. A section the caller may not see is null (ORG_HEALTH.VIEW for availability,
/// ORG_ALERTS.VIEW for alerts, ORG_MAINTENANCE.VIEW for maintenance; runtime is null beyond the runtime limit).
/// The app shows nothing for a null section: it never fetches unauthorized data and hides it locally.
class OrgSummary {
  const OrgSummary({required this.from, required this.to, required this.timezone, required this.kpis, required this.healthByType, this.availability, this.alerts, this.runtime, this.maintenance});

  factory OrgSummary.fromJson(Map<String, dynamic> j) => OrgSummary(
        from: DateTime.parse(j['from'] as String),
        to: DateTime.parse(j['to'] as String),
        timezone: j['timezone'] as String? ?? 'UTC',
        kpis: Kpis.fromJson(_m(j['kpis'])),
        healthByType: [for (final t in _l(j['health_by_type'])) HealthByType.fromJson(t)],
        availability: j['availability'] is Map ? Availability.fromJson(_m(j['availability'])) : null,
        alerts: j['alerts'] is Map ? AlertSection.fromJson(_m(j['alerts'])) : null,
        runtime: j['runtime'] is Map ? RuntimeSection.fromJson(_m(j['runtime'])) : null,
        maintenance: j['maintenance'] is Map ? MaintenanceSection.fromJson(_m(j['maintenance'])) : null,
      );

  final DateTime from, to;
  final String timezone;
  final Kpis kpis;
  final List<HealthByType> healthByType;
  final Availability? availability;
  final AlertSection? alerts;
  final RuntimeSection? runtime;
  final MaintenanceSection? maintenance;

  /// True when there is no equipment at all: the dashboard shows one empty state, not rows of zero charts.
  bool get isEmpty => kpis.equipment == 0;
}
