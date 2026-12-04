// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/metric_card.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../../design_system/forms/filter_bar.dart';
import '../../../design_system/tables/data_table_view.dart';
import '../../../design_system/theme/app_theme.dart';
import '../domain/health_models.dart';
import 'health_controller.dart';
import 'log_view.dart';

const healthStatusFilters = [
  FilterOption(null, 'All health'),
  FilterOption('HEALTHY', 'Healthy'),
  FilterOption('UNHEALTHY', 'Unhealthy'),
  FilterOption('OFFLINE', 'Offline'),
  FilterOption('STALE', 'Stale'),
  FilterOption('PENDING', 'Pending'),
  FilterOption('UNKNOWN', 'Unknown'),
];

/// Reason codes arrive as words in capitals (`NO_VALID_TELEMETRY`): show them as words.
String healthReason(String code) => code.split('_').where((w) => w.isNotEmpty).map((w) => w[0] + w.substring(1).toLowerCase()).join(' ');

String since(DateTime? t, {DateTime? now}) {
  if (t == null) return '-';
  final age = (now ?? DateTime.now()).difference(t);
  if (age.isNegative || age.inSeconds < 60) return 'just now';
  if (age.inMinutes < 60) return '${age.inMinutes} min';
  if (age.inHours < 48) return '${age.inHours} h';
  return '${age.inDays} d';
}

/// Health of the user's devices with the reasons, plus the operational log underneath (two tabs).
class HealthPage extends ConsumerStatefulWidget {
  const HealthPage({super.key, required this.onOpenDevice});
  final void Function(String deviceId) onOpenDevice;

  @override
  ConsumerState<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends ConsumerState<HealthPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(healthAutoLoadProvider)) ref.read(healthProvider.notifier).reload();
    });
    _tabs.addListener(() {
      if (_tabs.index == 1 && !_tabs.indexIsChanging && !ref.read(logsProvider).loaded && ref.read(healthAutoLoadProvider)) ref.read(logsProvider.notifier).reload();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      TabBar(key: const Key('health-tabs'), controller: _tabs, tabs: const [Tab(text: 'Device health'), Tab(text: 'Operational log')]),
      Expanded(child: TabBarView(controller: _tabs, children: [_devices(context), const LogView()])),
    ]);
  }

  Widget _devices(BuildContext context) {
    final state = ref.watch(healthProvider);
    final p = state.paged;
    final ctl = ref.read(healthProvider.notifier);
    final ind = context.industrial;
    final s = state.summary;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p.error != null && p.items.isNotEmpty) StaleBanner(lastUpdated: p.lastUpdated, offline: p.error!.isNetwork, onRetry: ctl.reload),
      // The summary and filters can be taller than a phone showing large text. They get at most 45% of the height and
      // scroll inside it, so the list below always keeps room.
      Flexible(
        flex: 0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
          child: SingleChildScrollView(
            key: const Key('health-header'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (s != null) _summary(context, s, ind),
              _filters(context, state, ctl),
            ]),
          ),
        ),
      ),
      Expanded(child: _list(context, state, ctl)),
    ]);
  }

  Widget _filters(BuildContext context, HealthState state, HealthController ctl) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(
              key: const Key('health-search'),
              controller: _search,
              decoration: const InputDecoration(labelText: 'Search name or hardware ID', prefixIcon: Icon(Icons.search), isDense: true),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => ctl.setFilters(q: v, clearQ: v.trim().isEmpty),
            ),
          ),
          FilterBar(deviceTypes: healthStatusFilters, deviceType: state.status, onDeviceType: (v) => ctl.setFilters(status: v, clearStatus: v == null), onRefresh: ctl.reload),
        ]),
      ),
    ]);
  }

  Widget _list(BuildContext context, HealthState state, HealthController ctl) {
    final p = state.paged;
    return Column(children: [
      Expanded(
        child: AsyncStateView<List<DeviceHealth>>(
          loading: p.loading && p.items.isEmpty,
          error: p.items.isEmpty ? p.error : null,
          data: p.lastUpdated == null ? null : p.items,
          idle: !p.loading && p.lastUpdated == null && p.error == null,
          isEmpty: (d) => d.isEmpty,
          emptyTitle: state.q == null && state.status == null ? 'No devices' : 'No devices match',
          onRetry: ctl.reload,
          builder: (context, rows) => PagedTable<DeviceHealth>(
            columns: [
              ColumnSpec(label: 'Equipment', cell: (c, d) => Text(d.name)),
              ColumnSpec(label: 'Health', cell: (c, d) => StatusBadge.health(c, d.health)),
              ColumnSpec(label: 'Why', cell: (c, d) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: Text(d.reasons.isEmpty ? '-' : d.reasons.map(healthReason).join(', '), overflow: TextOverflow.ellipsis))),
              ColumnSpec(label: 'For', cell: (c, d) => Text(since(d.since))),
              ColumnSpec(label: 'Last reading', cell: (c, d) => Text(since(d.lastRecordedAt))),
            ],
            rows: rows,
            total: p.total,
            page: p.page,
            pageSize: HealthController.pageSize,
            hasMore: p.hasMore,
            loading: p.loading,
            onNext: ctl.next,
            onRowTap: (d) => widget.onOpenDevice(d.deviceId),
            mobileTitle: (c, d) => Text(d.name),
            mobileSubtitle: (c, d) => Text(d.reasons.isEmpty ? 'For ${since(d.since)}' : d.reasons.map(healthReason).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
            mobileTrailing: (c, d) => StatusBadge.health(c, d.health, compact: true),
          ),
        ),
      ),
    ]);
  }

  /// A user with limited device access gets a YOUR_DEVICES view: their counts, labelled as theirs, and no
  /// organization status. Showing the organization's colour there would claim something they cannot know.
  Widget _summary(BuildContext context, HealthSummary s, dynamic ind) {
    final org = s.isOrganizationWide;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Wrap(spacing: 12, runSpacing: 12, children: [
        if (org && s.status != null)
          SizedBox(width: 220, child: MetricCard(key: const Key('health-status'), label: 'Organization status', value: null, icon: s.status == 'GREEN' ? Icons.check_circle_outline : Icons.error_outline, color: s.status == 'GREEN' ? ind.healthy : ind.unhealthy, caption: s.status == 'GREEN' ? 'All good' : 'Needs attention')),
        if (!org) const SizedBox(width: 220, child: MetricCard(key: Key('health-scope'), label: 'Showing', value: null, icon: Icons.person_outline, caption: 'Your devices only')),
        SizedBox(width: 180, child: MetricCard(label: 'Active', value: s.active, icon: Icons.memory)),
        SizedBox(width: 180, child: MetricCard(label: 'Healthy', value: s.healthy, icon: Icons.favorite_border, color: ind.healthy)),
        SizedBox(width: 180, child: MetricCard(label: 'Unhealthy', value: s.unhealthy, icon: Icons.warning_amber, color: ind.unhealthy)),
        if (s.uncertain > 0) SizedBox(width: 180, child: MetricCard(label: 'Uncertain', value: s.uncertain, icon: Icons.help_outline, color: ind.offline)),
      ]),
    );
  }
}

/// Exposes wording helpers to tests.
abstract final class HealthTestHook {
  static String reason(String c) => healthReason(c);
  static String since_(DateTime? t, DateTime now) => since(t, now: now);
}
