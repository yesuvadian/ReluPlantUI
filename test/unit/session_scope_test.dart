// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/router/app_router.dart';
import 'package:relu_plant/app/session/session_controller.dart';

import '../support/fixtures.dart';

void main() {
  group('Session shell selection (mock)', () {
    SessionState sign(List modules, String home) {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signedIn(accessToken: 't', email: 'a@b.c', homeModule: home, modules: modulesOf(modules.cast()));
      return c.read(sessionProvider);
    }

    test('platform modules select the Super Admin shell and land on its dashboard', () {
      final s = sign(platformModulesJson, 'SUPER_ADMIN_DASHBOARD');
      expect(s.isPlatform, isTrue);
      expect(homeRouteFor(s), '/admin/dashboard');
    });

    test('organization modules select the organization shell and land on its dashboard', () {
      final s = sign(orgModulesJson, 'ORG_ADMIN_DASHBOARD');
      expect(s.isPlatform, isFalse);
      expect(homeRouteFor(s), '/org/dashboard');
    });

    test('an unknown home module falls back to the first menu item', () {
      final s = sign(orgModulesJson, 'SOMETHING_NEW');
      expect(homeRouteFor(s), '/org/dashboard');
    });

    test('sign out clears the modules', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signedIn(accessToken: 't', email: 'a', modules: platformModules);
      c.read(sessionProvider.notifier).signOut();
      expect(c.read(sessionProvider).modules, isEmpty);
    });
  });
}
