// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../core/errors/api_error.dart';

/// A failed load: what happened in words, the request id for support, and a retry.
class ErrorPage extends StatelessWidget {
  const ErrorPage({super.key, required this.error, this.onRetry});

  final ApiError error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (error.isNetwork) return OfflinePage(onRetry: onRetry, detail: error.userMessage);
    if (error.isForbidden && !error.passwordChangeRequired) return const AccessDeniedBody();
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
          const SizedBox(height: 8),
          Text(error.userMessage, key: const Key('error-message'), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
          if (error.requestId != null) ...[
            const SizedBox(height: 8),
            SelectableText('Reference: ${error.requestId}', key: const Key('error-request-id'), style: theme.textTheme.bodySmall),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(key: const Key('error-retry'), onPressed: onRetry, child: const Text('Try again')),
          ],
        ]),
      ),
    );
  }
}

/// No connection. Never implies that stale data is current.
class OfflinePage extends StatelessWidget {
  const OfflinePage({super.key, this.onRetry, this.detail});

  final VoidCallback? onRetry;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_outlined, size: 40),
          const SizedBox(height: 8),
          Text('You are offline', key: const Key('offline-title'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(detail ?? 'Check your connection. Data shown earlier may be out of date.', textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(key: const Key('offline-retry'), onPressed: onRetry, child: const Text('Try again')),
          ],
        ]),
      ),
    );
  }
}

/// 403: the signed-in user lacks the privilege. The backend refuses it anyway; this explains it.
class AccessDeniedBody extends StatelessWidget {
  const AccessDeniedBody({super.key});

  @override
  Widget build(BuildContext context) => const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_outline, size: 40),
          SizedBox(height: 8),
          Text('You do not have access to this page.', key: Key('access-denied')),
        ]),
      );
}
