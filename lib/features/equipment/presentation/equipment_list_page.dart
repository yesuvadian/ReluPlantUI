// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../../design_system/forms/filter_bar.dart';
import '../../../design_system/tables/data_table_view.dart';
import '../domain/equipment_models.dart';
import 'equipment_detail_controller.dart' show equipmentAutoLoadProvider;
import 'equipment_list_controller.dart';

/// Health values the list can be filtered by (the backend's device health lookup).
const equipmentHealthFilters = [
  FilterOption(null, 'All health'),
  FilterOption('HEALTHY', 'Healthy'),
  FilterOption('UNHEALTHY', 'Unhealthy'),
  FilterOption('OFFLINE', 'Offline'),
  FilterOption('STALE', 'Stale'),
  FilterOption('UNKNOWN', 'Unknown'),
  FilterOption('PENDING', 'Pending'),
];

class EquipmentListPage extends ConsumerStatefulWidget {
  const EquipmentListPage({super.key, this.initialHealth, required this.onOpen});

  /// The dashboard's Unhealthy tile opens this list already filtered.
  final String? initialHealth;
  final void Function(EquipmentRow row) onOpen;

  @override
  ConsumerState<EquipmentListPage> createState() => _EquipmentListPageState();
}

class _EquipmentListPageState extends ConsumerState<EquipmentListPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(equipmentAutoLoadProvider)) return;
      final c = ref.read(equipmentListProvider.notifier);
      if (widget.initialHealth != null) {
        c.setFilters(ref.read(equipmentListProvider).filters.copyWith(health: widget.initialHealth));
      } else {
        c.reload();
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String runtime(double? hours) => hours == null ? '-' : '${hours.toStringAsFixed(1)} h';

  static String ago(DateTime? t, {DateTime? now}) {
    if (t == null) return 'No data yet';
    final age = (now ?? DateTime.now()).difference(t);
    if (age.isNegative || age.inSeconds < 60) return 'just now';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    if (age.inHours < 48) return '${age.inHours} h ago';
    return '${age.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(equipmentListProvider);
    final p = state.paged;
    final ctl = ref.read(equipmentListProvider.notifier);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p.error != null && p.items.isNotEmpty) StaleBanner(lastUpdated: p.lastUpdated, offline: p.error!.isNetwork, onRetry: ctl.reload),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(
              key: const Key('equipment-search'),
              controller: _search,
              decoration: const InputDecoration(labelText: 'Search name or hardware ID', prefixIcon: Icon(Icons.search), isDense: true),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => ctl.setFilters(state.filters.copyWith(q: v, clearQ: v.trim().isEmpty)),
            ),
          ),
          FilterBar(
            deviceTypes: equipmentHealthFilters,
            deviceType: state.filters.health,
            onDeviceType: (v) => ctl.setFilters(state.filters.copyWith(health: v, clearHealth: v == null)),
            onRefresh: ctl.reload,
          ),
        ]),
      ),
      Expanded(
        child: AsyncStateView<List<EquipmentRow>>(
          loading: p.loading && p.items.isEmpty,
          error: p.items.isEmpty ? p.error : null,
          data: p.lastUpdated == null ? null : p.items,
          idle: !p.loading && p.lastUpdated == null && p.error == null,
          isEmpty: (d) => d.isEmpty,
          emptyTitle: state.filters.toQuery().isEmpty ? 'No equipment yet' : 'No equipment matches',
          emptyMessage: state.filters.toQuery().isEmpty ? 'Equipment appears here once devices are assigned to your organization.' : 'Try clearing the search or the filter.',
          onRetry: ctl.reload,
          builder: (context, rows) => PagedTable<EquipmentRow>(
            columns: [
              ColumnSpec(label: 'Equipment', cell: (c, r) => Text(r.name)),
              ColumnSpec(label: 'Type', cell: (c, r) => Text(r.deviceType ?? '-')),
              ColumnSpec(label: 'Site', cell: (c, r) => Text(r.site ?? '-')),
              ColumnSpec(label: 'Health', cell: (c, r) => StatusBadge.health(c, r.health)),
              ColumnSpec(label: 'Mode', cell: (c, r) => r.operatingMode == null ? const Text('-') : StatusBadge.mode(c, r.operatingMode)),
              ColumnSpec(label: 'Runtime today', numeric: true, cell: (c, r) => Text(runtime(r.runtimeTodayHours))),
              ColumnSpec(label: 'Last reading', cell: (c, r) => Text(ago(r.lastRecordedAt))),
            ],
            rows: rows,
            total: p.total,
            page: p.page,
            pageSize: EquipmentListController.pageSize,
            hasMore: p.hasMore,
            loading: p.loading,
            onNext: ctl.next,
            onRowTap: widget.onOpen,
            mobileTitle: (c, r) => Text(r.name),
            mobileSubtitle: (c, r) => Text('${r.deviceType ?? ''}  ${r.site ?? ''}  -  ${ago(r.lastRecordedAt)}'.trim()),
            mobileTrailing: (c, r) => StatusBadge.health(c, r.health, compact: true),
          ),
        ),
      ),
    ]);
  }
}

/// Exposes wording helpers to tests.
abstract final class EquipmentListTestHook {
  static String runtime(double? h) => _EquipmentListPageState.runtime(h);
  static String ago(DateTime? t, DateTime now) => _EquipmentListPageState.ago(t, now: now);
}
