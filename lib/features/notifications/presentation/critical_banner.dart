// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/theme/app_theme.dart';
import '../domain/inbox_models.dart';
import 'inbox_controller.dart';

/// A persistent banner for critical alerts (not a snackbar): it stays until the user opens the alert or
/// acknowledges it. It shows the most recent one and how many more are waiting.
class CriticalAlertBanner extends ConsumerWidget {
  const CriticalAlertBanner({super.key, required this.onOpen, this.canAcknowledge = false});

  /// Opens the alert (or the inbox item when it has no alert id).
  final void Function(InboxItem item) onOpen;

  /// From `session.can('ORG_ALERTS.ACKNOWLEDGE')`.
  final bool canAcknowledge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(inboxProvider);
    final critical = state.critical;
    if (critical.isEmpty) return const SizedBox.shrink();
    final item = critical.first;
    final colors = context.industrial;
    final pending = state.pendingAcknowledge.contains(item.deliveryId);
    return Semantics(
      liveRegion: true,
      container: true,
      label: 'Critical alert: ${item.title}',
      child: Material(
        key: const Key('critical-banner'),
        color: colors.critical,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            // Title on top, actions underneath: the buttons never compete with the text for width, so large
            // text or a narrow phone cannot overflow the row.
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                const Icon(Icons.report, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(critical.length > 1 ? 'CRITICAL ALERT (${critical.length} waiting)' : 'CRITICAL ALERT',
                        key: const Key('critical-banner-heading'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                    Text(item.title, key: const Key('critical-banner-title'), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
                  ]),
                ),
              ]),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                TextButton(key: const Key('critical-banner-open'), onPressed: () => onOpen(item), style: TextButton.styleFrom(foregroundColor: Colors.white), child: const Text('Open')),
                if (canAcknowledge && item.isAlert)
                  FilledButton(
                    key: const Key('critical-banner-ack'),
                    onPressed: pending ? null : () => ref.read(inboxProvider.notifier).acknowledge(item.deliveryId),
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: colors.critical),
                    child: Text(pending ? 'Acknowledging...' : 'Acknowledge'),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
