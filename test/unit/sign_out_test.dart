// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/sign_out.dart';

import '../support/rig.dart';
import '../support/scripted_adapter.dart';

void main() {
  group('Sign out (mock)', () {
    test('REGRESSION: the logout request carries the access token even though the session is cleared at once', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(204));
      final rig = Rig(a)..signIn(access: 'access-9');
      addTearDown(rig.dispose);
      await rig.container.read(signOutProvider)();
      final logout = a.requests.singleWhere((r) => r.path == '/auth/logout');
      expect(logout.headers['Authorization'], 'Bearer access-9');
      expect(rig.session.isSignedIn, isFalse);
      expect(await rig.store.readRefreshToken(), isNull);
    });

    test('a failing logout request still signs the user out locally', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(500, envelope('INTERNAL_ERROR')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await rig.container.read(signOutProvider)();
      expect(rig.session.isSignedIn, isFalse);
    });

    test('signing out while already signed out sends nothing', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(204));
      final rig = Rig(a);
      addTearDown(rig.dispose);
      await rig.container.read(signOutProvider)();
      expect(a.requests, isEmpty);
    });
  });
}
