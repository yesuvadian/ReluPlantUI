// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/date_range.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../alerts/presentation/alerts_page.dart' show alertTime;
import '../domain/health_models.dart';
import 'health_controller.dart';

/// The operational log: health changes and alerts opening or resolving, newest first, by cursor.
class LogView extends ConsumerWidget {
  const LogView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(logsProvider);
    final ctl = ref.read(logsProvider.notifier);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s.error != null && s.items.isNotEmpty) StaleBanner(lastUpdated: s.lastUpdated, offline: s.error!.isNetwork, onRetry: ctl.reload),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 12, runSpacing: 8, children: [
          SegmentedButton<int>(
            key: const Key('log-range'),
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: const [ButtonSegment(value: 1, label: Text('24 h')), ButtonSegment(value: 7, label: Text('7 days')), ButtonSegment(value: 30, label: Text('30 days'))],
            selected: {if (s.range != null) s.range!.length.inDays == 0 ? 1 : s.range!.length.inDays},
            onSelectionChanged: (v) => ctl.setRange(v.isEmpty ? null : DateRange.lastDays(v.first)),
          ),
          OutlinedButton.icon(key: const Key('log-refresh'), onPressed: ctl.reload, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        ]),
      ),
      Expanded(
        child: AsyncStateView<List<LogEntry>>(
          loading: s.loading && s.items.isEmpty,
          error: s.items.isEmpty ? s.error : null,
          data: s.loaded ? s.items : null,
          idle: !s.loading && !s.loaded && s.error == null,
          isEmpty: (d) => d.isEmpty,
          emptyTitle: 'Nothing logged',
          emptyMessage: 'Health changes and alerts for your equipment appear here.',
          onRetry: ctl.reload,
          builder: (context, items) => ListView.separated(
            key: const Key('log-list'),
            itemCount: items.length + (s.hasMore ? 1 : 0),
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              if (i == items.length) {
                return Padding(padding: const EdgeInsets.all(8), child: TextButton(key: const Key('log-more'), onPressed: s.loading ? null : ctl.more, child: Text(s.loading ? 'Loading...' : 'Load more')));
              }
              return _Row(entry: items[i]);
            },
          ),
        ),
      ),
    ]);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry});
  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = entry.transition;
    return ListTile(
      key: Key('log-${entry.id}'),
      dense: true,
      leading: Icon(entry.isAlert ? Icons.notifications_active_outlined : Icons.monitor_heart_outlined),
      title: t != null
          ? Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [StatusBadge.health(context, t.$1, compact: true), const Icon(Icons.arrow_forward, size: 14), StatusBadge.health(context, t.$2, compact: true)])
          : Text(entry.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([alertTime(entry.at), entry.kindLabel, if (entry.reasons.isNotEmpty) entry.reasons.map(_word).join(', ')].join('  -  ')),
      trailing: entry.severity == null ? null : StatusBadge.severity(context, entry.severity, compact: true),
    );
  }

  static String _word(String c) => c.split('_').where((w) => w.isNotEmpty).map((w) => w[0] + w.substring(1).toLowerCase()).join(' ');
}
