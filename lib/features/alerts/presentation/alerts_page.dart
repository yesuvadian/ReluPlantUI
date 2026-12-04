// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../../design_system/forms/filter_bar.dart';
import '../../../design_system/tables/data_table_view.dart';
import '../domain/alert_models.dart';
import 'alerts_controller.dart';

const alertStatusFilters = [FilterOption(null, 'All states'), FilterOption('ACTIVE', 'Active'), FilterOption('RESOLVED', 'Resolved')];
const alertSeverityFilters = [FilterOption(null, 'All severities'), FilterOption('CRITICAL', 'Critical'), FilterOption('ERROR', 'Error'), FilterOption('HIGH', 'High'), FilterOption('WARNING', 'Warning'), FilterOption('MEDIUM', 'Medium'), FilterOption('LOW', 'Low')];

String alertTime(DateTime? t) {
  if (t == null) return '-';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// The alerts list (`GET /org/alerts`): server-side search and filters, pages of 20, and the actions the user's
/// privileges allow. Acknowledge and resolve change a row only after the backend confirms.
class AlertsPage extends ConsumerStatefulWidget {
  const AlertsPage({super.key, this.initialSeverity, this.onOpenDevice});
  final String? initialSeverity;
  final void Function(String deviceId)? onOpenDevice;

  @override
  ConsumerState<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends ConsumerState<AlertsPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(alertsAutoLoadProvider)) return;
      final c = ref.read(alertsProvider.notifier);
      if (widget.initialSeverity != null) {
        c.setFilters(ref.read(alertsProvider).filters.copyWith(severity: widget.initialSeverity));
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

  void _toast(String text) => ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _acknowledge(OrgAlert a) async {
    final err = await ref.read(alertsProvider.notifier).acknowledge(a.id);
    if (!mounted) return;
    _toast(err == null ? 'Alert acknowledged.' : err.userMessage);
  }

  Future<void> _resolve(OrgAlert a) async {
    final reason = await showDialog<String>(context: context, builder: (_) => ResolveDialog(title: a.title));
    if (reason == null || !mounted) return;
    final err = await ref.read(alertsProvider.notifier).resolve(a.id, reason);
    if (!mounted) return;
    _toast(err == null ? 'Alert resolved.' : err.userMessage);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(alertsProvider);
    final session = ref.watch(sessionProvider);
    final p = state.paged;
    final ctl = ref.read(alertsProvider.notifier);
    final canAck = session.can('ORG_ALERTS.ACKNOWLEDGE');
    final canResolve = session.can('ORG_ALERTS.RESOLVE');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p.error != null && p.items.isNotEmpty) StaleBanner(lastUpdated: p.lastUpdated, offline: p.error!.isNetwork, onRetry: ctl.reload),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(
              key: const Key('alerts-search'),
              controller: _search,
              decoration: const InputDecoration(labelText: 'Search title or message', prefixIcon: Icon(Icons.search), isDense: true),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => ctl.setFilters(state.filters.copyWith(q: v, clearQ: v.trim().isEmpty)),
            ),
          ),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<String?>(
              key: const Key('alerts-filter-status'),
              initialValue: state.filters.status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'State', isDense: true),
              items: [for (final o in alertStatusFilters) DropdownMenuItem(value: o.value, child: Text(o.label))],
              onChanged: (v) => ctl.setFilters(state.filters.copyWith(status: v, clearStatus: v == null)),
            ),
          ),
          SizedBox(
            width: 190,
            child: DropdownButtonFormField<String?>(
              key: const Key('alerts-filter-severity'),
              initialValue: state.filters.severity,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Severity', isDense: true),
              items: [for (final o in alertSeverityFilters) DropdownMenuItem(value: o.value, child: Text(o.label))],
              onChanged: (v) => ctl.setFilters(state.filters.copyWith(severity: v, clearSeverity: v == null)),
            ),
          ),
          FilterBar(
            range: state.filters.range,
            rangePresets: const [7, 30],
            onRange: (r) => ctl.setFilters(state.filters.copyWith(range: r)),
            onRefresh: ctl.reload,
          ),
        ]),
      ),
      Expanded(
        child: AsyncStateView<List<OrgAlert>>(
          loading: p.loading && p.items.isEmpty,
          error: p.items.isEmpty ? p.error : null,
          data: p.lastUpdated == null ? null : p.items,
          idle: !p.loading && p.lastUpdated == null && p.error == null,
          isEmpty: (d) => d.isEmpty,
          emptyTitle: state.filters.toQuery(Duration.zero).isEmpty ? 'No alerts' : 'No alerts match',
          emptyMessage: state.filters.toQuery(Duration.zero).isEmpty ? 'Alerts on your equipment appear here when they open.' : 'Try clearing the search or the filters.',
          onRetry: ctl.reload,
          builder: (context, rows) => PagedTable<OrgAlert>(
            columns: [
              // Actions come first so they are never off-screen on a normal desktop width.
              if (canAck || canResolve)
                ColumnSpec(
                  label: 'Actions',
                  cell: (c, a) => _Actions(alert: a, pending: state.pending.contains(a.id), canAck: canAck, canResolve: canResolve, onAck: () => _acknowledge(a), onResolve: () => _resolve(a)),
                ),
              ColumnSpec(label: 'Opened', cell: (c, a) => Text(alertTime(a.openedAt))),
              ColumnSpec(label: 'Equipment', cell: (c, a) => Text(a.deviceName)),
              ColumnSpec(label: 'Alert', cell: (c, a) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(a.title, overflow: TextOverflow.ellipsis))),
              ColumnSpec(label: 'Severity', cell: (c, a) => StatusBadge.severity(c, a.severity)),
              ColumnSpec(label: 'State', cell: (c, a) => StatusBadge.alertState(c, a.lifecycle)),
            ],
            rows: rows,
            total: p.total,
            page: p.page,
            pageSize: AlertsController.pageSize,
            hasMore: p.hasMore,
            loading: p.loading,
            onNext: ctl.next,
            onRowTap: (a) => showAlertDetail(context, a, onOpenDevice: widget.onOpenDevice),
            mobileTitle: (c, a) => Text(a.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            mobileSubtitle: (c, a) => Text('${a.deviceName}  -  ${alertTime(a.openedAt)}'),
            mobileTrailing: (c, a) => StatusBadge.severity(c, a.severity, compact: true),
          ),
        ),
      ),
    ]);
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.alert, required this.pending, required this.canAck, required this.canResolve, required this.onAck, required this.onResolve});
  final OrgAlert alert;
  final bool pending, canAck, canResolve;
  final VoidCallback onAck, onResolve;

  @override
  Widget build(BuildContext context) {
    // A Row, not a Wrap: a wrapped second button falls outside its table row and cannot be tapped.
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (canAck && alert.canAcknowledge) TextButton(key: Key('ack-${alert.id}'), onPressed: pending ? null : onAck, child: Text(pending ? 'Working...' : 'Acknowledge')),
      if (canResolve && alert.canResolve) TextButton(key: Key('resolve-${alert.id}'), onPressed: pending ? null : onResolve, child: const Text('Resolve')),
    ]);
  }
}

/// Asks for the reason the alert is being closed. Returns it trimmed, or null when cancelled.
class ResolveDialog extends StatefulWidget {
  const ResolveDialog({super.key, required this.title});
  final String title;

  @override
  State<ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<ResolveDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Resolve alert'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title),
          const SizedBox(height: 12),
          TextField(key: const Key('resolve-reason'), controller: _reason, autofocus: true, maxLines: 3, decoration: InputDecoration(labelText: 'Reason', errorText: _error)),
        ]),
        actions: [
          TextButton(key: const Key('resolve-cancel'), onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(
            key: const Key('resolve-submit'),
            onPressed: () {
              final r = _reason.text.trim();
              if (r.isEmpty) {
                setState(() => _error = 'Enter the reason.');
                return;
              }
              Navigator.of(context).pop(r);
            },
            child: const Text('Resolve'),
          ),
        ],
      );
}

/// The full alert: what fired, the recommended action, who acknowledged and how it ended.
Future<void> showAlertDetail(BuildContext context, OrgAlert a, {void Function(String deviceId)? onOpenDevice}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => AlertDetailSheet(alert: a, onOpenDevice: onOpenDevice),
  );
}

class AlertDetailSheet extends ConsumerWidget {
  const AlertDetailSheet({super.key, required this.alert, this.onOpenDevice});
  final OrgAlert alert;
  final void Function(String deviceId)? onOpenDevice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Show the latest version of this alert: an acknowledge made from the sheet updates the list row behind it.
    final a = ref.watch(alertsProvider.select((s) => s.paged.items.where((x) => x.id == alert.id))).cast<OrgAlert>().firstOrNull ?? alert;
    final session = ref.watch(sessionProvider);
    final pending = ref.watch(alertsProvider.select((s) => s.pending.contains(a.id)));
    final theme = Theme.of(context);
    Widget row(String k, String? v) => v == null || v.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: Text(k, style: theme.textTheme.bodySmall)), const SizedBox(width: 8), Expanded(flex: 3, child: Text(v))]));
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('alert-detail'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(a.title, key: const Key('alert-detail-title'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [StatusBadge.severity(context, a.severity), StatusBadge.alertState(context, a.lifecycle)]),
          const SizedBox(height: 12),
          if (a.message != null) Text(a.message!),
          const SizedBox(height: 12),
          row('Equipment', a.deviceName),
          row('Site', a.site),
          row('Opened', a.openedAt == null ? null : alertTime(a.openedAt)),
          row('What fired it', a.trigger?.text),
          row('Acknowledged', a.acknowledgedAt == null ? null : alertTime(a.acknowledgedAt)),
          row('Ended', a.resolvedAt == null ? null : '${alertTime(a.resolvedAt)}${a.resolutionText == null ? '' : ' - ${a.resolutionText}'}'),
          if (a.recommendedAction != null) ...[
            const SizedBox(height: 12),
            Text('Recommended action', style: theme.textTheme.titleSmall),
            Text(a.recommendedAction!, key: const Key('alert-recommended')),
          ],
          if (a.isActive && a.critical) const Padding(padding: EdgeInsets.only(top: 12), child: Text('A critical alert is closed by a platform administrator, not from here.', key: Key('critical-note'))),
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            if (onOpenDevice != null) OutlinedButton(key: const Key('alert-open-device'), onPressed: () { Navigator.of(context).pop(); onOpenDevice!(a.deviceId); }, child: const Text('Open equipment')),
            if (session.can('ORG_ALERTS.ACKNOWLEDGE') && a.canAcknowledge)
              FilledButton(
                key: const Key('alert-detail-ack'),
                onPressed: pending ? null : () async {
                  final err = await ref.read(alertsProvider.notifier).acknowledge(a.id);
                  if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.userMessage)));
                },
                child: Text(pending ? 'Working...' : 'Acknowledge'),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Exposes the time wording to tests.
abstract final class AlertsTestHook {
  static String time(DateTime? t) => alertTime(t);
}
