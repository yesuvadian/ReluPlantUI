// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../core/errors/api_error.dart';
import '../../shared/pages/error_page.dart';
import '../tokens/industrial_colors.dart';

/// Loading, empty, error and stale states shared by every list and chart.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Loading'});
  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          label: label,
          child: const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(key: Key('loading'))),
        ),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.title, this.message, this.icon = Icons.inbox_outlined, this.action});

  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: theme.colorScheme.outline),
          const SizedBox(height: 8),
          Text(title, key: const Key('empty-title'), style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[const SizedBox(height: 4), Text(message!, textAlign: TextAlign.center)],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

/// Picks the view for an async result: loading, error (with retry), empty, or the data.
class AsyncStateView<T> extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.loading,
    required this.error,
    required this.data,
    required this.builder,
    this.isEmpty,
    this.emptyTitle = 'Nothing to show',
    this.emptyMessage,
    this.onRetry,
    this.idle = false,
  });

  /// Nothing was requested yet and nothing failed: render nothing instead of a spinner that would never end.
  final bool idle;
  final bool loading;
  final ApiError? error;
  final T? data;
  final Widget Function(BuildContext, T) builder;
  final bool Function(T)? isEmpty;
  final String emptyTitle;
  final String? emptyMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (idle && data == null && error == null) return const SizedBox.shrink();
    if (loading && data == null) return const LoadingView();
    if (error != null && data == null) return ErrorPage(error: error!, onRetry: onRetry);
    final d = data;
    if (d == null) return const LoadingView();
    if (isEmpty?.call(d) ?? false) return EmptyView(title: emptyTitle, message: emptyMessage);
    return builder(context, d);
  }
}

/// Banner above content that may be out of date: after a failed refresh, or while offline. Never hidden by
/// colour alone, and it never says the data is current.
class StaleBanner extends StatelessWidget {
  const StaleBanner({super.key, required this.lastUpdated, this.offline = false, this.onRetry});

  final DateTime? lastUpdated;
  final bool offline;
  final VoidCallback? onRetry;

  static String text({required DateTime? lastUpdated, required bool offline, DateTime? now}) {
    final lead = offline ? 'You are offline.' : 'Could not refresh.';
    if (lastUpdated == null) return '$lead Showing the last data received.';
    final age = (now ?? DateTime.now()).difference(lastUpdated);
    final when = age.inMinutes < 1 ? 'less than a minute ago' : age.inMinutes < 60 ? '${age.inMinutes} min ago' : '${age.inHours} h ago';
    return '$lead Data shown is from $when and may be out of date.';
  }

  @override
  Widget build(BuildContext context) {
    final amber = Theme.of(context).extension<IndustrialColors>()!.warning;
    final fg = Theme.of(context).colorScheme.onSurface;
    return Material(
      // Amber, as the design system defines stale data and warnings; text stays the normal foreground for contrast.
      color: amber.withValues(alpha: 0.18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Icon(offline ? Icons.cloud_off : Icons.schedule, size: 18, color: amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text(lastUpdated: lastUpdated, offline: offline), key: const Key('stale-banner'), style: TextStyle(color: fg)),
          ),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Refresh')),
        ]),
      ),
    );
  }
}
