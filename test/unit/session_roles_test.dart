// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/navigation/role_info.dart';
import 'package:relu_plant/app/session/session_controller.dart';

import '../support/fixtures.dart';

ProviderContainer signedIn({List<Map<String, Object?>> roles = const [], Set<String> privileges = const {}, String home = 'ORG_ADMIN_DASHBOARD'}) {
  final c = ProviderContainer();
  c.read(sessionProvider.notifier).signedIn(
        accessToken: 't',
        email: 'a@b.c',
        homeModule: home,
        modules: orgModules,
        roles: rolesOf(roles),
        privileges: privileges,
      );
  return c;
}

void main() {
  group('Roles, privileges and forced password change (mock)', () {
    test('RoleInfo labels are readable', () {
      expect(const RoleInfo(role: 'ORG_ADMIN', scope: 'ORGANIZATION', homeModule: 'X').label, 'Org Admin');
      expect(const RoleInfo(role: 'MAINTENANCE_ENGINEER', scope: 'ORGANIZATION', homeModule: 'X').label, 'Maintenance Engineer');
    });

    test('the active role follows the home module', () {
      final c = signedIn(roles: twoRolesJson);
      addTearDown(c.dispose);
      expect(c.read(sessionProvider).activeRole, 'ORG_ADMIN');
      expect(c.read(sessionProvider).hasSeveralRoles, isTrue);
    });

    test('switching role changes the home module and nothing else', () {
      final c = signedIn(roles: twoRolesJson, privileges: orgPrivileges);
      addTearDown(c.dispose);
      final before = c.read(sessionProvider);
      c.read(sessionProvider.notifier).switchRole('MAINTENANCE_ENGINEER');
      final after = c.read(sessionProvider);
      expect(after.activeRole, 'MAINTENANCE_ENGINEER');
      expect(after.homeModule, 'MAINTENANCE_DASHBOARD');
      expect(after.accessToken, before.accessToken, reason: 'switching never changes authorization');
      expect(after.privileges, before.privileges);
      expect(after.modules.length, before.modules.length);
    });

    test('switching to a role the user does not hold is ignored', () {
      final c = signedIn(roles: twoRolesJson);
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).switchRole('SUPER_ADMIN');
      expect(c.read(sessionProvider).activeRole, 'ORG_ADMIN');
    });

    test('privileges decide which actions are offered', () {
      final admin = signedIn(privileges: orgPrivileges);
      final viewer = signedIn(privileges: viewerPrivileges);
      addTearDown(admin.dispose);
      addTearDown(viewer.dispose);
      expect(admin.read(sessionProvider).can('ORG_ALERTS.ACKNOWLEDGE'), isTrue);
      expect(viewer.read(sessionProvider).can('ORG_ALERTS.ACKNOWLEDGE'), isFalse);
      expect(viewer.read(sessionProvider).can('ORG_ALERTS.VIEW'), isTrue);
    });

    test('requirePasswordChange sets the flag only while signed in', () {
      final out = ProviderContainer();
      addTearDown(out.dispose);
      out.read(sessionProvider.notifier).requirePasswordChange();
      expect(out.read(sessionProvider).passwordChangeRequired, isFalse);
      final c = signedIn();
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).requirePasswordChange();
      expect(c.read(sessionProvider).passwordChangeRequired, isTrue);
    });

    test('passwordChanged clears the flag and installs the server menu', () {
      final c = signedIn();
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).requirePasswordChange();
      c.read(sessionProvider.notifier).passwordChanged(homeModule: 'ORG_ADMIN_DASHBOARD', modules: orgModules.take(2).toList(), privileges: viewerPrivileges);
      final s = c.read(sessionProvider);
      expect(s.passwordChangeRequired, isFalse);
      expect(s.modules.length, 2);
      expect(s.can('ORG_ALERTS.ACKNOWLEDGE'), isFalse);
    });

    test('a token refresh rebuilds modules, roles and privileges', () {
      final c = signedIn(privileges: orgPrivileges);
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).tokensRefreshed(
            accessToken: 'n',
            refreshToken: 'r2',
            expiresInSeconds: 900,
            modules: orgModules.take(3).toList(),
            roles: rolesOf(twoRolesJson),
            privileges: viewerPrivileges,
          );
      final s = c.read(sessionProvider);
      expect(s.modules.length, 3);
      expect(s.roles.length, 2);
      expect(s.can('ORG_USERS.MANAGE'), isFalse, reason: 'a revoked privilege disappears at the next refresh');
    });

    test('sign out clears roles and privileges', () async {
      final c = signedIn(roles: twoRolesJson, privileges: orgPrivileges);
      addTearDown(c.dispose);
      await c.read(sessionProvider.notifier).signOut();
      final s = c.read(sessionProvider);
      expect(s.roles, isEmpty);
      expect(s.privileges, isEmpty);
    });
  });
}
