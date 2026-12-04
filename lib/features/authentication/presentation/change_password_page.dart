// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../app/session/sign_out.dart';
import '../../../infrastructure/api/api_client.dart';
import '../data/auth_repository.dart';

/// Shown before any shell while the API says a password change is required (new users and resets), and reachable
/// later from My settings. The API accepts only this call, `/auth/me` and logout until the password is changed.
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key, this.forced = true});

  /// True when the user cannot do anything else until the change succeeds.
  final bool forced;

  static const minLength = 10;

  /// First problem with a new password, or null. The backend checks the same rules and stays authoritative.
  static String? validate({required String current, required String next, required String confirm}) {
    if (current.isEmpty) return 'Enter your current password.';
    if (next.length < minLength) return 'Use at least $minLength characters.';
    if (next == current) return 'Choose a password different from the current one.';
    if (next != confirm) return 'The new passwords do not match.';
    return null;
  }

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final problem = ChangePasswordPage.validate(current: _current.text, next: _next.text, confirm: _confirm.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(authRepositoryProvider);
    try {
      await repo.changePassword(current: _current.text, next: _next.text);
      // Success is reported only after the backend confirmed (204). Reload the menu the server returns now.
      final session = ref.read(sessionProvider);
      final me = await repo.me(session.accessToken!);
      ref.read(sessionProvider.notifier).passwordChanged(
            homeModule: me.homeModule,
            modules: me.modules,
            roles: me.roles,
            privileges: me.privileges,
          );
    } on ApiError catch (e) {
      setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Change your password', key: const Key('change-password-title'), style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  widget.forced
                      ? 'Your administrator set a temporary password. Choose your own to continue.'
                      : 'Choose a new password.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                TextField(key: const Key('current-password'), controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
                const SizedBox(height: 12),
                TextField(key: const Key('new-password'), controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'New password', helperText: 'At least ${ChangePasswordPage.minLength} characters')),
                const SizedBox(height: 12),
                TextField(key: const Key('confirm-password'), controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm new password'), onSubmitted: (_) => _submit()),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, key: const Key('change-password-error'), style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 24),
                FilledButton(key: const Key('change-password-submit'), onPressed: _busy ? null : _submit, child: Text(_busy ? 'Saving...' : 'Change password')),
                if (widget.forced) ...[
                  const SizedBox(height: 8),
                  TextButton(key: const Key('change-password-signout'), onPressed: _busy ? null : () => ref.read(signOutProvider)(), child: const Text('Sign out')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
