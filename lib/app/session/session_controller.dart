import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Signed-in state. F04-F06 replace this with token storage, refresh and `/auth/me`.
class SessionState {
  const SessionState({this.accessToken, this.email});

  final String? accessToken;
  final String? email;

  bool get isSignedIn => accessToken != null;
}

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionState();

  void signedIn({required String accessToken, required String email}) =>
      state = SessionState(accessToken: accessToken, email: email);

  void signOut() => state = const SessionState();
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
