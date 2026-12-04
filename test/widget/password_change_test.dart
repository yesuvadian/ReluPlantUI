// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';

import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

Future<void> fill(WidgetTester tester, {String current = 'TempPassw0rd', String next = 'MyNewPassw0rd!', String? confirm}) async {
  await tester.enterText(find.byKey(const Key('current-password')), current);
  await tester.enterText(find.byKey(const Key('new-password')), next);
  await tester.enterText(find.byKey(const Key('confirm-password')), confirm ?? next);
}

void main() {
  group('Forced password change (mock)', () {
    testWidgets('SECURITY: while a change is required the user sees only the password page, never the shell', (tester) async {
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop, passwordChangeRequired: true);
      expect(find.byKey(const Key('change-password-title')), findsOneWidget);
      expect(find.byKey(const Key('sidebar')), findsNothing);
      expect(find.byKey(const Key('nav-ORG_ALERTS')), findsNothing);
    });

    testWidgets('validation errors are shown without calling the API', (tester) async {
      final a = ScriptedAdapter((o) => const ScriptedReply(204));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester, next: 'short', confirm: 'short');
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Use at least 10 characters.'), findsOneWidget);
      expect(a.requests, isEmpty);
    });

    testWidgets('mismatched confirmation is rejected locally', (tester) async {
      final a = ScriptedAdapter((o) => const ScriptedReply(204));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester, confirm: 'DifferentPassw0rd!');
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(find.text('The new passwords do not match.'), findsOneWidget);
      expect(a.requests, isEmpty);
    });

    testWidgets('success: only after the backend confirms, the menu is reloaded and the user reaches the dashboard', (tester) async {
      final a = ScriptedAdapter((o) {
        if (o.method == 'POST' && o.path == '/auth/password') return const ScriptedReply(204);
        if (o.path == '/auth/me') {
          return ScriptedReply(200, {
            'home_module': 'ORG_ADMIN_DASHBOARD',
            'modules': orgModulesJson,
            'roles': orgRolesJson,
            'privileges': orgPrivileges.toList(),
            'password_change_required': false,
          });
        }
        return const ScriptedReply(404);
      });
      await pumpShell(tester, modules: const [], home: 'ORG_ADMIN_DASHBOARD', size: desktop, passwordChangeRequired: true, adapter: a);
      await fill(tester);
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(a.requests.first.data, {'current_password': 'TempPassw0rd', 'new_password': 'MyNewPassw0rd!'});
      expect(find.byKey(const Key('sidebar')), findsOneWidget);
      expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the dashboard');
      expect(containerOf(tester).read(sessionProvider).passwordChangeRequired, isFalse);
      expect(containerOf(tester).read(sessionProvider).can('ORG_ALERTS.ACKNOWLEDGE'), isTrue);
    });

    testWidgets('an empty answer from /auth/me after the change is a clean error, not a crash', (tester) async {
      final a = ScriptedAdapter((o) => o.path == '/auth/password' ? const ScriptedReply(204) : const ScriptedReply(204));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester);
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('change-password-error')), findsOneWidget);
    });

    testWidgets('a wrong current password stays on the page and shows the backend answer', (tester) async {
      final a = ScriptedAdapter((o) => ScriptedReply(401, envelope('INVALID_CREDENTIALS')));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester, current: 'WrongPassw0rd');
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(find.byKey(const Key('change-password-title')), findsOneWidget);
      expect(containerOf(tester).read(sessionProvider).passwordChangeRequired, isTrue, reason: 'no success claimed');
    });

    testWidgets('PASSWORD_NOT_CHANGED from the API is shown in its own words', (tester) async {
      final a = ScriptedAdapter((o) => ScriptedReply(422, envelope('PASSWORD_NOT_CHANGED', message: 'Choose a password different from the current and the default password.')));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester);
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('different from the current and the default'), findsOneWidget);
    });

    testWidgets('the button is disabled while saving, so a double tap sends one request', (tester) async {
      final gate = Completer<void>();
      final a = ScriptedAdapter((o) async {
        if (o.path == '/auth/password') {
          await gate.future;
          return const ScriptedReply(204);
        }
        return ScriptedReply(200, {'home_module': 'ORG_ADMIN_DASHBOARD', 'modules': orgModulesJson, 'roles': orgRolesJson, 'privileges': <String>[]});
      });
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await fill(tester);
      await tester.tap(find.byKey(const Key('change-password-submit')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('change-password-submit')), warnIfMissed: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 20)); // let dio's async interceptor chain reach the adapter
      }
      expect(a.count('POST', '/auth/password'), 1);
      expect(find.text('Saving...'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('the user can sign out instead of changing the password', (tester) async {
      final a = ScriptedAdapter((o) => const ScriptedReply(204));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true, adapter: a);
      await tester.tap(find.byKey(const Key('change-password-signout')));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
    });

    testWidgets('a 403 PASSWORD_CHANGE_REQUIRED from any request redirects a signed-in user to the page', (tester) async {
      final a = ScriptedAdapter((o) => ScriptedReply(403, envelope('PASSWORD_CHANGE_REQUIRED')));
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: desktop, adapter: a);
      expect(find.byKey(const Key('sidebar')), findsOneWidget);
      final c = containerOf(tester);
      await tester.runAsync(() async {
        try {
          await c.read(dioProvider).get<dynamic>('/org/devices');
        } catch (_) {}
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-password-title')), findsOneWidget);
      expect(find.byKey(const Key('sidebar')), findsNothing);
    });

    testWidgets('the password page works on a phone without overflow, with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpShell(tester, modules: orgModules, home: 'ORG_ADMIN_DASHBOARD', size: phone, passwordChangeRequired: true);
      expect(tester.takeException(), isNull);
    });
  });
}
