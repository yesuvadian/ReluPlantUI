// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/router/app_router.dart';
import 'package:relu_plant/app/router/guards.dart';
import 'package:relu_plant/app/session/session_controller.dart';

import '../support/fixtures.dart';

SessionState signedIn({bool mustChange = false, List? modules, String home = 'ORG_ADMIN_DASHBOARD'}) => SessionState(
      accessToken: 't',
      modules: modulesOf((modules ?? orgModulesJson).cast()),
      homeModule: home,
      passwordChangeRequired: mustChange,
    );

String? go(SessionState s, String location) => redirectFor(session: s, location: location, homeRoute: homeRouteFor);

void main() {
  group('Route guards (mock)', () {
    test('signed out: everything goes to sign-in, sign-in itself is allowed', () {
      const out = SessionState();
      expect(go(out, '/org/alerts'), Routes.login);
      expect(go(out, '/'), Routes.login);
      expect(go(out, Routes.changePassword), Routes.login);
      expect(go(out, Routes.login), isNull);
    });

    test('signed in: sign-in, root and change-password lead to the home dashboard', () {
      final s = signedIn();
      expect(go(s, Routes.login), '/org/dashboard');
      expect(go(s, '/'), '/org/dashboard');
      expect(go(s, Routes.changePassword), '/org/dashboard');
      expect(go(s, '/org/alerts'), isNull);
    });

    test('SECURITY: a pending forced password change blocks every other route', () {
      final s = signedIn(mustChange: true);
      for (final route in ['/', '/org/dashboard', '/org/alerts', '/admin/rules', Routes.login]) {
        expect(go(s, route), Routes.changePassword, reason: route);
      }
      expect(go(s, Routes.changePassword), isNull);
    });

    test('the Super Admin lands on the platform dashboard', () {
      final s = signedIn(modules: platformModulesJson, home: 'SUPER_ADMIN_DASHBOARD');
      expect(go(s, '/'), '/admin/dashboard');
    });

    test('after the password change the user goes to the home dashboard', () {
      expect(go(signedIn(), Routes.changePassword), '/org/dashboard');
    });
  });
}
