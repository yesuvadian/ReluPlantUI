// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/date_range.dart';
import '../../../design_system/charts/chart_card.dart';
import '../../../design_system/charts/chart_models.dart';
import '../../../design_system/charts/charts.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../../design_system/tokens/industrial_colors.dart';
import '../domain/equipment_models.dart';
import 'equipment_detail_controller.dart';

/// One device: header with health, live values with freshness, and a telemetry trend. Live values come from the
/// polled detail call; a missing value is a dash, an out-of-range value is flagged but the backend decides alerts.
class EquipmentDetailPage extends ConsumerStatefulWidget {
  const EquipmentDetailPage({super.key, required this.deviceId, this.onBack});
  final String deviceId;
  final VoidCallback? onBack;

  @override
  ConsumerState<EquipmentDetailPage> createState() => _EquipmentDetailPageState();
}

class _EquipmentDetailPageState extends ConsumerState<EquipmentDetailPage> with WidgetsBindingObserver {
  DateRange? _range;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(equipmentAutoLoadProvider)) return;
      final c = ref.read(equipmentDetailProvider(widget.deviceId).notifier);
      c.show();
      _range = DateRange.lastDays(1);
      c.loadTrend(_range!);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void deactivate() {
    ref.read(equipmentDetailProvider(widget.deviceId).notifier).hide();
    super.deactivate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = ref.read(equipmentDetailProvider(widget.deviceId).notifier);
    s == AppLifecycleState.resumed ? c.show() : c.hide();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(equipmentDetailProvider(widget.deviceId));
    final ctl = ref.read(equipmentDetailProvider(widget.deviceId).notifier);
    final d = state.detail;
    if (state.notAvailable) {
      return Column(children: [
        if (widget.onBack != null) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: widget.onBack, icon: const Icon(Icons.arrow_back), label: const Text('Equipment'))),
        const Expanded(child: EmptyView(title: 'This equipment is not available to you', message: 'It may not exist, or you may not have access to it.', icon: Icons.lock_outline)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.error != null && d != null) StaleBanner(lastUpdated: state.lastUpdated, offline: state.error!.isNetwork, onRetry: ctl.load),
      Expanded(
        child: AsyncStateView<EquipmentDetail>(
          loading: state.loading && d == null,
          error: d == null ? state.error : null,
          data: d,
          idle: !state.loading && d == null && state.error == null,
          onRetry: ctl.load,
          builder: (context, detail) => _Body(deviceId: widget.deviceId, detail: detail, state: state, onBack: widget.onBack, range: _range ?? DateRange.lastDays(1), onRange: (r) {
            setState(() => _range = r);
            ctl.loadTrend(r);
          }),
        ),
      ),
    ]);
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.deviceId, required this.detail, required this.state, required this.range, required this.onRange, this.onBack});
  final String deviceId;
  final EquipmentDetail detail;
  final EquipmentDetailState state;
  final DateRange range;
  final ValueChanged<DateRange> onRange;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final age = detail.ageAt(DateTime.now());
    return SingleChildScrollView(
      key: const Key('equipment-detail-scroll'),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (onBack != null) Align(alignment: Alignment.centerLeft, child: TextButton.icon(key: const Key('equipment-back'), onPressed: onBack, icon: const Icon(Icons.arrow_back), label: const Text('Equipment'))),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(detail.name, key: const Key('equipment-name'), style: theme.textTheme.headlineSmall),
          StatusBadge.health(context, detail.health),
          if (detail.operatingMode != null) StatusBadge.mode(context, detail.operatingMode),
          if (detail.maintenance != null) StatusBadge(label: 'Maintenance', icon: Icons.build, color: Theme.of(context).colorScheme.tertiary),
        ]),
        const SizedBox(height: 4),
        Text([detail.deviceTypeName, detail.modelName, detail.hardwareId].whereType<String>().where((e) => e.isNotEmpty).join('  -  '), style: theme.textTheme.bodySmall),
        if (detail.healthReasons.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Why: ${detail.healthReasons.map(reasonText).join(', ')}', key: const Key('equipment-reasons'), style: theme.textTheme.bodySmall)),
        const SizedBox(height: 16),
        _liveValues(context, age),
        const SizedBox(height: 16),
        _trend(context),
        const SizedBox(height: 16),
        _connectivity(context),
        const SizedBox(height: 16),
        _HistorySection(deviceId: deviceId),
        const SizedBox(height: 16),
        _EventsSection(deviceId: deviceId),
      ]),
    );
  }

  /// Health reasons arrive as codes (`REPLACED`, `NO_RECENT_DATA`); show them as words.
  static String reasonText(String code) => code.split('_').where((w) => w.isNotEmpty).map((w) => w[0] + w.substring(1).toLowerCase()).join(' ');

  Widget _liveValues(BuildContext context, Duration? age) {
    final theme = Theme.of(context);
    final keys = detail.latestValues.keys.toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // A Wrap, not a Row: with large text the freshness badge moves under the title instead of overflowing.
          Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Live values', style: theme.textTheme.titleMedium),
            FreshnessIndicator(age: age, interval: const Duration(seconds: 30)),
          ]),
          const SizedBox(height: 12),
          if (keys.isEmpty)
            const Text('No readings received yet.', key: Key('no-values'))
          else
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final k in keys) _ValueTile(info: detail.parameters[k] ?? ParameterInfo(key: k, displayName: k), value: detail.latestValues[k]),
            ]),
        ]),
      ),
    );
  }

  Widget _trend(BuildContext context) {
    final t = state.trend;
    final fields = t?.fields.where((f) => f.hasData).toList() ?? const <TrendField>[];
    final colors = seriesPalette(Theme.of(context).brightness);
    return ChartCard(
      title: 'Telemetry trend',
      subtitle: range.length.inHours <= 24 ? 'Last 24 hours' : 'Last ${range.length.inDays} days',
      loading: state.trendLoading && t == null,
      isEmpty: t != null && fields.isEmpty,
      emptyMessage: 'No readings in this period.',
      height: 260,
      trailing: SegmentedButton<int>(
        key: const Key('trend-range'),
        showSelectedIcon: false,
        segments: const [ButtonSegment(value: 1, label: Text('24 h')), ButtonSegment(value: 7, label: Text('7 d'))],
        selected: {range.length.inHours <= 24 ? 1 : 7},
        onSelectionChanged: (s) => onRange(DateRange.lastDays(s.first)),
      ),
      semanticsSummary: summarize('Telemetry trend', [for (final f in fields) '${f.displayName} average ${_avg(f)}']),
      legend: ChartLegend(items: [for (var i = 0; i < fields.length; i++) LegendItem(fields[i].displayName, colors[i % colors.length])]),
      child: LineChartView(
        series: [
          for (final f in fields) LineSeriesData(name: f.displayName, points: [for (final b in f.buckets) ChartPoint(_label(b.label), b.avg)]),
        ],
      ),
    );
  }

  static String _avg(TrendField f) {
    final v = f.buckets.map((b) => b.avg).whereType<double>().toList();
    return v.isEmpty ? 'no data' : (v.reduce((a, b) => a + b) / v.length).toStringAsFixed(f.precision ?? 1);
  }

  /// `2026-12-02T17:00:00+05:30` -> `17:00`.
  static String _label(String iso) {
    final m = RegExp(r'T(\d\d:\d\d)').firstMatch(iso);
    return m?.group(1) ?? iso;
  }

  Widget _connectivity(BuildContext context) {
    final c = detail.connectivity;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connectivity', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _row('Last contact', c.lastContactAt == null ? 'Never' : _fmt(c.lastContactAt!)),
          _row('Last result', c.lastResult ?? '-'),
          if (c.consecutiveRejections > 0) _row('Refused in a row', '${c.consecutiveRejections}${c.lastRejectionCode == null ? '' : ' (${c.lastRejectionCode})'}'),
          if (c.clockStatus != null) _row('Device clock', c.clockStatus!),
          if (detail.site != null) _row('Site', detail.site!),
          if (detail.activeAlerts != null) _row('Active alerts', '${detail.activeAlerts}${(detail.criticalAlerts ?? 0) > 0 ? ' (${detail.criticalAlerts} critical)' : ''}'),
        ]),
      ),
    );
  }

  /// Label and value side by side; both wrap, so large text on a phone cannot overflow the row.
  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: Text(k)), const SizedBox(width: 8), Expanded(flex: 3, child: Text(v))]),
      );

  static String _fmt(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }
}

class _ValueTile extends StatelessWidget {
  const _ValueTile({required this.info, required this.value});
  final ParameterInfo info;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final out = info.outOfRange(value);
    final color = out ? theme.colorScheme.error : null;
    return Semantics(
      container: true,
      label: '${info.displayName}: ${info.format(value)}${out ? ', outside the configured range' : ''}',
      excludeSemantics: true,
      child: Container(
        key: Key('value-${info.key}'),
        width: 190,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: color ?? theme.colorScheme.outlineVariant), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(info.displayName, style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(info.format(value), style: theme.textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
          if (out)
            Row(children: [
              Icon(Icons.warning_amber, size: 14, color: color),
              const SizedBox(width: 4),
              Flexible(child: Text('Outside range', maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: color))),
            ]),
        ]),
      ),
    );
  }
}

/// Exposes helpers to tests.
abstract final class EquipmentDetailTestHook {
  static String reasonText(String code) => _Body.reasonText(code);
}

String _stamp(DateTime? t) {
  if (t == null) return '-';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

/// Accepted packets, loaded when the section is first opened (not on every poll) and read by cursor.
class _HistorySection extends ConsumerWidget {
  const _HistorySection({required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(equipmentDetailProvider(deviceId).select((s) => s.history));
    final ctl = ref.read(equipmentDetailProvider(deviceId).notifier);
    return Card(
      child: ExpansionTile(
        key: const Key('history-section'),
        title: const Text('Recent readings'),
        subtitle: const Text('Accepted packets, newest first'),
        onExpansionChanged: (open) {
          if (open && !h.loaded && !h.loading) ctl.loadHistory();
        },
        children: [
          if (h.loading && h.items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: LoadingView()),
          if (h.error != null && h.items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(h.error!.userMessage, key: const Key('history-error'))),
          if (h.loaded && h.items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No readings received yet.', key: Key('history-empty'))),
          for (final e in h.items)
            ListTile(
              key: Key('history-${e.id}'),
              dense: true,
              title: Text(e.data.entries.map((x) => '${x.key}: ${x.value}').join('   ')),
              subtitle: Text('Recorded ${_stamp(e.recordedAt)}'),
              trailing: StatusBadge(label: e.quality.isEmpty ? 'Unknown' : e.quality[0] + e.quality.substring(1).toLowerCase(), icon: e.quality == 'GOOD' ? Icons.check_circle : Icons.info_outline, color: e.quality == 'GOOD' ? Theme.of(context).extension<IndustrialColors>()!.healthy : Theme.of(context).extension<IndustrialColors>()!.warning, compact: true),
            ),
          if (h.hasMore && h.items.isNotEmpty) TextButton(key: const Key('history-more'), onPressed: h.loading ? null : () => ctl.loadHistory(more: true), child: Text(h.loading ? 'Loading...' : 'Load more')),
        ],
      ),
    );
  }
}

/// Health transitions with the reason in words.
class _EventsSection extends ConsumerWidget {
  const _EventsSection({required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(equipmentDetailProvider(deviceId).select((s) => s.events));
    final ctl = ref.read(equipmentDetailProvider(deviceId).notifier);
    return Card(
      child: ExpansionTile(
        key: const Key('events-section'),
        title: const Text('Health history'),
        subtitle: const Text('Changes in health, newest first'),
        onExpansionChanged: (open) {
          if (open && !h.loaded && !h.loading) ctl.loadEvents();
        },
        children: [
          if (h.loading && h.items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: LoadingView()),
          if (h.error != null && h.items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(h.error!.userMessage, key: const Key('events-error'))),
          if (h.loaded && h.items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No health changes recorded.', key: Key('events-empty'))),
          for (final e in h.items)
            ListTile(
              key: Key('event-${e.id}'),
              dense: true,
              title: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (e.from != null) StatusBadge.health(context, e.from, compact: true),
                const Icon(Icons.arrow_forward, size: 14),
                StatusBadge.health(context, e.to, compact: true),
              ]),
              subtitle: Text([_stamp(e.at), if (e.reasons.isNotEmpty) e.reasons.map(_Body.reasonText).join(', ')].join('  -  ')),
            ),
          if (h.hasMore && h.items.isNotEmpty) TextButton(key: const Key('events-more'), onPressed: h.loading ? null : () => ctl.loadEvents(more: true), child: Text(h.loading ? 'Loading...' : 'Load more')),
        ],
      ),
    );
  }
}
