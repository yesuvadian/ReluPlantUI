// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/authentication/data/auth_repository.dart';
import 'session_controller.dart';

/// Signs out: asks the server to revoke the session (best effort, with the token still in place), then clears
/// memory and secure storage so the UI leaves the shell. Caches and subscriptions are cleared by the same step
/// as later features register with the session.
final signOutProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final repo = ref.read(authRepositoryProvider);
    final session = ref.read(sessionProvider);
    final token = session.accessToken;
    final serverCall = token == null ? Future<void>.value() : repo.logout(accessToken: token);
    // Leave the shell immediately; the revoke request carries the token it was given, not the session's.
    await ref.read(sessionProvider.notifier).signOut();
    await serverCall;
  };
});
