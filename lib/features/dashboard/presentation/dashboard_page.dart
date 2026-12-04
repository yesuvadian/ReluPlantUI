// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/date_range.dart';
import '../../../design_system/charts/chart_card.dart';
import '../../../design_system/charts/chart_models.dart';
import '../../../design_system/charts/charts.dart';
import '../../../design_system/components/metric_card.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../../design_system/forms/filter_bar.dart';
import '../../../design_system/theme/app_theme.dart';
import '../../../design_system/tokens/status_kinds.dart';
import '../domain/org_summary.dart';
import 'dashboard_controller.dart';

/// The organization dashboard (desktop, tablet and phone). One call feeds every section; a section the user may
/// not see arrives as null and is simply not shown. Never zero for "no data": charts show gaps and empty states.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, this.onOpenAlerts, this.onOpenEquipment});

  /// Every tile and chart links to its list or report (section 6.2).
  final void Function({String? severity})? onOpenAlerts;
  final void Function({String? health})? onOpenEquipment;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(dashboardAutoLoadProvider)) ref.read(dashboardProvider.notifier).show();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Polling pauses while the app is in the background and resumes with a fresh load.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = ref.read(dashboardProvider.notifier);
    if (s == AppLifecycleState.resumed) {
      c.show();
    } else {
      c.hide();
    }
  }

  static String shortDate(String iso) {
    final p = iso.split('-');
    if (p.length != 3) return iso;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = int.tryParse(p[1]);
    return m == null || m < 1 || m > 12 ? iso : '${months[m - 1]} ${int.parse(p[2])}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dashboardProvider);
    final s = state.summary;
    final ctl = ref.read(dashboardProvider.notifier);
    return LayoutBuilder(builder: (context, c) {
      final phone = c.maxWidth < 600;
      final wide = c.maxWidth >= 1100;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (state.error != null && s != null) StaleBanner(lastUpdated: state.lastUpdated, offline: state.error!.isNetwork, onRetry: ctl.load),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: FilterBar(
            range: state.filters.range ?? DateRange.lastDays(7),
            rangePresets: const [7, 30],
            onRange: (r) => ctl.setFilters(state.filters.copyWith(range: r)),
            onRefresh: ctl.load,
          ),
        ),
        if (state.loading && s != null) const LinearProgressIndicator(key: Key('dashboard-refreshing')),
        Expanded(
          child: AsyncStateView<OrgSummary>(
            // Spinner only while a request is really running: a page that has not been asked to load yet shows nothing.
            loading: state.loading && s == null,
            error: s == null ? state.error : null,
            data: s,
            onRetry: ctl.load,
            idle: !state.loading && s == null && state.error == null,
            builder: (context, summary) => summary.isEmpty
                ? const EmptyView(title: 'No equipment yet', message: 'Equipment appears here once devices are registered and assigned to your organization.', icon: Icons.precision_manufacturing_outlined)
                : _Body(summary: summary, phone: phone, wide: wide, onOpenAlerts: widget.onOpenAlerts, onOpenEquipment: widget.onOpenEquipment),
          ),
        ),
      ]);
    });
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.summary, required this.phone, required this.wide, this.onOpenAlerts, this.onOpenEquipment});

  final OrgSummary summary;
  final bool phone, wide;
  final void Function({String? severity})? onOpenAlerts;
  final void Function({String? health})? onOpenEquipment;

  @override
  Widget build(BuildContext context) {
    final k = summary.kpis;
    final ind = context.industrial;
    final cols = phone ? 2 : (wide ? 4 : 2);
    String? pct(double? v) => v == null ? null : '${v.toStringAsFixed(1)}% of devices';

    final tiles = <Widget>[
      MetricCard(label: 'Equipment', value: k.equipment, icon: Icons.precision_manufacturing_outlined, color: ind.automatic, onTap: onOpenEquipment == null ? null : () => onOpenEquipment!()),
      MetricCard(label: 'Healthy', value: k.healthy, icon: Icons.favorite_border, color: ind.healthy, caption: pct(k.healthyPercent), onTap: onOpenEquipment == null ? null : () => onOpenEquipment!(health: 'HEALTHY')),
      MetricCard(label: 'Unhealthy', value: k.unhealthy, icon: Icons.warning_amber, color: ind.unhealthy, caption: pct(k.unhealthyPercent), onTap: onOpenEquipment == null ? null : () => onOpenEquipment!(health: 'UNHEALTHY')),
      MetricCard(label: 'Offline', value: k.offline, icon: Icons.cloud_off, color: ind.offline, caption: pct(k.offlinePercent), onTap: onOpenEquipment == null ? null : () => onOpenEquipment!(health: 'OFFLINE')),
      if (k.activeAlerts != null) MetricCard(label: 'Active alerts', value: k.activeAlerts, icon: Icons.notifications_active_outlined, color: ind.error, onTap: onOpenAlerts == null ? null : () => onOpenAlerts!()),
      if (!phone) MetricCard(label: 'Connectivity (avg)', value: k.connectivityPercent, unit: '%', icon: Icons.sensors, color: ind.automatic, caption: k.connectivityPercent == null ? 'No data' : null),
      if (!phone) MetricCard(label: 'Availability (avg)', value: k.availabilityPercent, unit: '%', icon: Icons.check_circle_outline, color: ind.healthy, caption: k.availabilityPercent == null ? 'No data' : null),
      if (!phone) MetricCard(label: 'Avg runtime h/day', value: k.avgRuntimeHours, unit: ' h', icon: Icons.schedule, color: ind.automatic, caption: k.avgRuntimeHours == null ? 'No data' : null),
    ];

    final charts = <Widget>[
      _health(context, summary),
      if (summary.availability != null) _connectivity(context, summary.availability!),
      if (summary.alerts != null) _alertTrend(context, summary.alerts!),
      if (summary.runtime != null) _runtime(context, summary.runtime!),
      if (summary.runtime != null && summary.runtime!.modes.isNotEmpty) _modes(context, summary.runtime!),
      if (summary.alerts != null && summary.alerts!.frequentFaults.isNotEmpty) _faults(context, summary.alerts!),
      if (summary.maintenance != null) _maintenance(context, summary.maintenance!),
    ];

    return SingleChildScrollView(
      key: const Key('dashboard-scroll'),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _grid(tiles, cols, spacing: 12),
        const SizedBox(height: 16),
        // Phones show the connectivity trend, health and recent alerts first; the larger charts follow.
        _grid(charts, phone ? 1 : 2, spacing: 16),
        if (summary.alerts != null) ...[const SizedBox(height: 16), _recent(context, summary.alerts!, phone)],
      ]),
    );
  }

  /// A grid whose rows are as tall as their tallest card, so a short legend does not leave an uneven edge.
  static Widget _grid(List<Widget> children, int columns, {double spacing = 12}) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - spacing * (columns - 1)) / columns;
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += columns) {
        final slice = children.skip(i).take(columns).toList();
        rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = 0; j < columns; j++) ...[
              if (j > 0) SizedBox(width: spacing),
              SizedBox(width: w, child: j < slice.length ? slice[j] : const SizedBox.shrink()),
            ],
          ]),
        ));
        if (i + columns < children.length) rows.add(SizedBox(height: spacing));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }

  Widget _health(BuildContext context, OrgSummary s) {
    final ind = context.industrial;
    final k = s.kpis;
    final entries = <(String, int, Color)>[
      ('Healthy', k.healthy, ind.healthy),
      ('Unhealthy', k.unhealthy, ind.unhealthy),
      ('Offline', k.offline, ind.offline),
      ('Stale', k.stale, ind.stale),
      ('Unknown', k.unknown, ind.offline),
      ('Pending', k.pending, ind.maintenance),
      ('Disabled', k.disabled, ind.offline),
    ].where((e) => e.$2 > 0).toList();
    return ChartCard(
      title: 'Equipment health',
      semanticsSummary: summarize('Equipment health', [for (final e in entries) '${e.$1} ${e.$2}']),
      isEmpty: false,
      legend: ChartLegend(items: [for (final e in entries) LegendItem(e.$1, e.$3, value: '${e.$2}')]),
      child: DoughnutChartView(slices: [for (final e in entries) Slice(label: e.$1, value: e.$2.toDouble(), color: e.$3)], centerLabel: 'Devices', centerValue: '${k.equipment}'),
    );
  }

  Widget _connectivity(BuildContext context, Availability a) {
    final has = a.byDay.any((d) => d.onlinePercent != null || d.healthyPercent != null);
    return ChartCard(
      title: 'Connectivity and availability',
      subtitle: a.connectivityPercent == null ? null : 'Average ${a.connectivityPercent!.toStringAsFixed(1)}%',
      isEmpty: !has,
      emptyMessage: 'No readings in this period.',
      semanticsSummary: summarize('Connectivity trend', [for (final d in a.byDay) '${_DashboardPageState.shortDate(d.date)} ${d.onlinePercent?.toStringAsFixed(1) ?? 'no data'}']),
      legend: const ChartLegend(items: [LegendItem('Online', Color(0xFF0057B8)), LegendItem('Healthy', Color(0xFF16803C))]),
      child: LineChartView(unit: '%', minY: 0, maxY: 100, series: [
        LineSeriesData(name: 'Online', color: const Color(0xFF0057B8), points: [for (final d in a.byDay) ChartPoint(_DashboardPageState.shortDate(d.date), d.onlinePercent)]),
        LineSeriesData(name: 'Healthy', color: const Color(0xFF16803C), points: [for (final d in a.byDay) ChartPoint(_DashboardPageState.shortDate(d.date), d.healthyPercent)]),
      ]),
    );
  }

  static const _severityOrder = ['CRITICAL', 'ERROR', 'HIGH', 'WARNING', 'MEDIUM', 'LOW', 'INFO'];

  Widget _alertTrend(BuildContext context, AlertSection a) {
    final ind = context.industrial;
    final colors = {for (final sev in _severityOrder) Severity.parse(sev).label: Severity.parse(sev).color(ind)};
    final bars = [
      for (final d in a.byDay) StackedBar(label: _DashboardPageState.shortDate(d.date), parts: {for (final e in d.bySeverity.entries) Severity.parse(e.key).label: e.value.toDouble()}),
    ];
    final has = a.byDay.any((d) => d.count > 0);
    return ChartCard(
      title: 'Alert trend by severity',
      subtitle: 'Total ${a.opened}',
      isEmpty: !has,
      emptyMessage: 'No alerts in this period.',
      semanticsSummary: summarize('Alert trend', [for (final d in a.byDay) '${_DashboardPageState.shortDate(d.date)} ${d.count}']),
      legend: ChartLegend(items: [for (final e in colors.entries) LegendItem(e.key, e.value)]),
      child: StackedBarChartView(bars: bars, seriesColors: colors),
    );
  }

  Widget _runtime(BuildContext context, RuntimeSection r) => ChartCard(
        title: 'Equipment runtime',
        subtitle: r.avgHoursPerDay == null ? null : 'Average ${r.avgHoursPerDay!.toStringAsFixed(1)} h per device per day',
        isEmpty: r.byDevice.isEmpty,
        emptyMessage: 'No runtime observed in this period.',
        semanticsSummary: summarize('Runtime', [for (final d in r.byDevice) '${d.name} ${d.hours.toStringAsFixed(1)} h']),
        child: HorizontalBarsView(rows: [for (final d in r.byDevice) BarRow(label: d.name, value: d.hours, caption: '${d.hours.toStringAsFixed(1)} h')]),
      );

  Widget _modes(BuildContext context, RuntimeSection r) {
    final ind = context.industrial;
    final colors = {'Automatic': ind.automatic, 'Manual': ind.manual, 'Unknown': ind.offline};
    String label(String v) => OperatingMode.parse(v) == OperatingMode.unknown ? 'Unknown' : OperatingMode.parse(v).label;
    final bars = [for (final m in r.modes) StackedBar(label: m.deviceType, parts: {for (final e in m.percent.entries) if (e.value != null) label(e.key): e.value!})];
    return ChartCard(
      title: 'Manual versus automatic',
      isEmpty: bars.every((b) => b.total == 0),
      semanticsSummary: summarize('Operating mode', [for (final m in r.modes) '${m.deviceType} ${m.percent.entries.map((e) => '${label(e.key)} ${e.value?.toStringAsFixed(1) ?? 'no data'}%').join(' ')}']),
      legend: ChartLegend(items: [for (final e in colors.entries) LegendItem(e.key, e.value)]),
      child: StackedBarChartView(bars: bars, seriesColors: colors, maxY: 100),
    );
  }

  Widget _faults(BuildContext context, AlertSection a) => ChartCard(
        title: 'Frequent faults',
        semanticsSummary: summarize('Frequent faults', [for (final f in a.frequentFaults) '${f.name} ${f.count}']),
        child: HorizontalBarsView(rows: [for (final f in a.frequentFaults) BarRow(label: humanizeCode(f.name), value: f.count.toDouble(), caption: '${f.count}')], color: context.industrial.error, labelWidth: 170),
      );

  Widget _maintenance(BuildContext context, MaintenanceSection m) {
    final ind = context.industrial;
    final order = [('Active', 'ACTIVE', ind.maintenance), ('Completed', 'COMPLETED', ind.healthy), ('Cancelled', 'CANCELLED', ind.offline), ('Expired', 'EXPIRED', ind.error)];
    return ChartCard(
      title: 'Maintenance summary',
      subtitle: m.completionPercent == null ? 'Completion rate: no closed sessions' : 'Completion rate ${m.completionPercent!.toStringAsFixed(1)}%',
      isEmpty: m.total == 0,
      emptyMessage: 'No maintenance in this period.',
      semanticsSummary: summarize('Maintenance', [for (final o in order) '${o.$1} ${m.byStatus[o.$2] ?? 0}']),
      legend: ChartLegend(items: [for (final o in order) LegendItem(o.$1, o.$3, value: '${m.byStatus[o.$2] ?? 0}')]),
      child: StackedBarChartView(bars: [StackedBar(label: 'Sessions', parts: {for (final o in order) o.$1: (m.byStatus[o.$2] ?? 0).toDouble()})], seriesColors: {for (final o in order) o.$1: o.$3}),
    );
  }

  Widget _recent(BuildContext context, AlertSection a, bool phone) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Recent alerts', key: const Key('recent-alerts-title'), style: theme.textTheme.titleMedium)),
            if (onOpenAlerts != null) TextButton(key: const Key('view-all-alerts'), onPressed: () => onOpenAlerts!(), child: const Text('View all')),
          ]),
          if (a.recent.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('No alerts in this period.', key: Key('recent-alerts-empty')))
          else
            for (final r in a.recent)
              ListTile(
                key: Key('recent-${r.alertId}'),
                contentPadding: EdgeInsets.zero,
                dense: phone,
                title: Text(r.title.isEmpty ? r.device : '${r.device} - ${r.title}', maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text([if (r.site != null) r.site!, if (r.openedAt != null) _fmt(r.openedAt!), if (r.value != null && r.threshold != null) '${r.value} (limit ${r.threshold})'].join('  -  ')),
                trailing: Wrap(spacing: 6, children: [StatusBadge.severity(context, r.severity, compact: true), StatusBadge.alertState(context, r.status, compact: true)]),
                onTap: onOpenAlerts == null ? null : () => onOpenAlerts!(severity: r.severity),
              ),
        ]),
      ),
    );
  }

  static String _fmt(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }
}

/// Exposes the date wording to tests.
abstract final class DashboardPageTestHook {
  static String shortDate(String iso) => _DashboardPageState.shortDate(iso);
}

/// The API names alert types by code (`HIGH_TEMPERATURE`). Show them as words; text that already has spaces is left alone.
String humanizeCode(String code) {
  if (code.contains(' ') || !code.contains('_')) return code;
  return code.split('_').where((w) => w.isNotEmpty).map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
}
