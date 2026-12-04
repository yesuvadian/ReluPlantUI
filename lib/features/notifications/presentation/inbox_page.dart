// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../design_system/components/status_badge.dart';
import '../../../design_system/feedback/state_views.dart';
import '../domain/inbox_models.dart';
import 'inbox_controller.dart';

/// The inbox: newest first, unread marked, with read and acknowledge. REST is the source of truth.
class InboxPage extends ConsumerStatefulWidget {
  const InboxPage({super.key, this.onOpenAlert});

  final void Function(String alertId)? onOpenAlert;

  @override
  ConsumerState<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends ConsumerState<InboxPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(inboxProvider.notifier).refresh());
  }

  static String when(DateTime t, {DateTime? now}) {
    final age = (now ?? DateTime.now()).difference(t);
    if (age.inMinutes < 1) return 'just now';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    if (age.inHours < 24) return '${age.inHours} h ago';
    return '${age.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inboxProvider);
    final session = ref.watch(sessionProvider);
    final canAck = session.can('ORG_ALERTS.ACKNOWLEDGE');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.error != null && state.items.isNotEmpty)
        StaleBanner(lastUpdated: state.lastUpdated, offline: state.error!.isNetwork, onRetry: () => ref.read(inboxProvider.notifier).refresh()),
      if (!state.connected && state.loaded)
        const Padding(padding: EdgeInsets.all(8), child: Text('Live updates are off. This list refreshes every 30 seconds.', key: Key('socket-down'))),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Text('${state.unread} unread', key: const Key('unread-count'), style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          OutlinedButton.icon(key: const Key('inbox-refresh'), onPressed: () => ref.read(inboxProvider.notifier).refresh(), icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        ]),
      ),
      Expanded(
        child: AsyncStateView<List<InboxItem>>(
          loading: !state.loaded && state.error == null,
          error: state.items.isEmpty ? state.error : null,
          data: state.loaded ? state.items : null,
          isEmpty: (d) => d.isEmpty,
          emptyTitle: 'No notifications',
          emptyMessage: 'New alerts and messages will appear here.',
          onRetry: () => ref.read(inboxProvider.notifier).refresh(),
          builder: (context, items) => ListView.separated(
            key: const Key('inbox-list'),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) => _Tile(item: items[i], canAcknowledge: canAck, onOpenAlert: widget.onOpenAlert),
          ),
        ),
      ),
    ]);
  }
}

class _Tile extends ConsumerWidget {
  const _Tile({required this.item, required this.canAcknowledge, this.onOpenAlert});

  final InboxItem item;
  final bool canAcknowledge;
  final void Function(String alertId)? onOpenAlert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(inboxProvider.select((s) => s.pendingAcknowledge.contains(item.deliveryId)));
    final theme = Theme.of(context);
    return ListTile(
      key: Key('inbox-${item.deliveryId}'),
      leading: Icon(item.isRead ? Icons.mark_email_read_outlined : Icons.mark_email_unread, semanticLabel: item.isRead ? 'Read' : 'Unread'),
      title: Text(item.title, style: TextStyle(fontWeight: item.isRead ? FontWeight.w400 : FontWeight.w700)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(item.body, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Wrap(spacing: 8, children: [
          if (item.severity != null) StatusBadge.severity(context, item.severity, compact: true),
          if (item.critical && item.severity == null) StatusBadge.severity(context, 'CRITICAL', compact: true),
          if (item.isAcknowledged) StatusBadge.alertState(context, 'ACKNOWLEDGED', compact: true),
          Text(_InboxPageState.when(item.createdAt), style: theme.textTheme.bodySmall),
        ]),
      ]),
      trailing: Wrap(spacing: 4, children: [
        if (canAcknowledge && item.isAlert && !item.isAcknowledged)
          TextButton(key: Key('ack-${item.deliveryId}'), onPressed: pending ? null : () => ref.read(inboxProvider.notifier).acknowledge(item.deliveryId), child: Text(pending ? 'Acknowledging...' : 'Acknowledge')),
      ]),
      onTap: () {
        if (!item.isRead) ref.read(inboxProvider.notifier).markRead(item.deliveryId);
        if (item.alertId != null) onOpenAlert?.call(item.alertId!);
      },
    );
  }
}

/// Exposes the wording helper to tests without making the private state class public.
abstract final class InboxPageTestHook {
  static String when(DateTime t, DateTime now) => _InboxPageState.when(t, now: now);
}
