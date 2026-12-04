// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_admin.dart';
import 'support/live_config.dart';

/// Live integration: forced password change, guards and error handling against the real API and database.
/// The forced-change user is a ZZTEST_ account created for the run and disabled afterwards (never deleted).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<GlobalKey> signIn(WidgetTester tester, String email, String password) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    return key;
  }

  testWidgets('LIVE-INT-30 a new member must change the temporary password, then reaches the dashboard', (tester) async {
    size(tester, const Size(1280, 800));
    final admin = (await tester.runAsync(LiveAdmin.signIn))!;
    final user = (await tester.runAsync(() => admin.createMember(roles: ['VIEWER'])))!;
    addTearDown(() async => admin.disable(user));

    final key = await signIn(tester, user.email, user.temporaryPassword);
    expect(find.byKey(const Key('change-password-title')), findsOneWidget, reason: 'the real API flagged password_change_required');
    expect(find.byKey(const Key('sidebar')), findsNothing);
    await shot(tester, key, 'live-int-30-forced-change');

    // The real API refuses everything else until the change: prove it with the app's own client.
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('change-password-title'))));
    ApiError? blocked;
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).get<dynamic>('/org/devices');
      } on DioException catch (e) {
        blocked = ApiError.fromDio(e);
      }
    });
    expect(blocked?.code, 'PASSWORD_CHANGE_REQUIRED');
    expect(blocked?.status, 403);

    GoRouter.of(tester.element(find.byKey(const Key('change-password-title')))).go('/org/alerts');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('change-password-title')), findsOneWidget, reason: 'a deep link cannot skip the change');

    const next = 'AFreshLivePassw0rd!';
    await tester.enterText(find.byKey(const Key('current-password')), user.temporaryPassword);
    await tester.enterText(find.byKey(const Key('new-password')), next);
    await tester.enterText(find.byKey(const Key('confirm-password')), next);
    await tester.tap(find.byKey(const Key('change-password-submit')));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the organization dashboard is showing');
    expect(c.read(sessionProvider).passwordChangeRequired, isFalse);
    // Viewer: read-only privileges came from the real API.
    expect(c.read(sessionProvider).can('ORG_ALERTS.ACKNOWLEDGE'), isFalse);
    expect(find.byKey(const Key('nav-ORG_USERS')), findsNothing, reason: 'a viewer has no Users module');
    await shot(tester, key, 'live-int-30-after-change');

    // The new password works for a fresh sign-in; the temporary one no longer does.
    final raw = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final codes = <int?>[];
    await tester.runAsync(() async {
      for (final pw in [next, user.temporaryPassword]) {
        try {
          await raw.post<dynamic>('/auth/login', data: {'email': user.email, 'password': pw});
          codes.add(200);
        } on DioException catch (e) {
          codes.add(e.response?.statusCode);
        }
      }
    });
    expect(codes, [200, 401]);
  });

  testWidgets('LIVE-INT-31 the real API rejects a wrong current password on the password page', (tester) async {
    size(tester, const Size(390, 844));
    final admin = (await tester.runAsync(LiveAdmin.signIn))!;
    final user = (await tester.runAsync(() => admin.createMember(roles: ['VIEWER'])))!;
    addTearDown(() async => admin.disable(user));
    final key = await signIn(tester, user.email, user.temporaryPassword);
    await tester.enterText(find.byKey(const Key('current-password')), 'NotTheTempPassw0rd');
    await tester.enterText(find.byKey(const Key('new-password')), 'AFreshLivePassw0rd!');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'AFreshLivePassw0rd!');
    await tester.tap(find.byKey(const Key('change-password-submit')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Invalid email or password.'), findsOneWidget);
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);
    await shot(tester, key, 'live-int-31-wrong-current');
  });

  testWidgets('LIVE-INT-32 reusing the temporary password as the new one is refused by the real API', (tester) async {
    size(tester, const Size(1280, 800));
    final admin = (await tester.runAsync(LiveAdmin.signIn))!;
    final user = (await tester.runAsync(() => admin.createMember(roles: ['VIEWER'])))!;
    addTearDown(() async => admin.disable(user));
    await signIn(tester, user.email, user.temporaryPassword);
    // The page rejects an unchanged password locally; bypass it to prove the server enforces it too.
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('change-password-title'))));
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).post<dynamic>('/auth/password',
            data: {'current_password': user.temporaryPassword, 'new_password': user.temporaryPassword});
      } on DioException catch (e) {
        error = ApiError.fromDio(e);
      }
    });
    expect(error?.code, 'PASSWORD_NOT_CHANGED');
    expect(c.read(sessionProvider).passwordChangeRequired, isTrue);
  });

  testWidgets('LIVE-INT-33 Org Admin: the real privileges show the Users module and alert actions', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, 'dev.orgadmin@demo.local', livePassword);
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
    final s = c.read(sessionProvider);
    expect(s.can('ORG_ALERTS.ACKNOWLEDGE'), isTrue);
    expect(s.can('ORG_ALERTS.RESOLVE'), isTrue);
    expect(s.activeRole, 'ORG_ADMIN');
    expect(find.byKey(const Key('nav-ORG_USERS')), findsOneWidget);
    expect(find.byKey(const Key('role-switcher')), findsNothing, reason: 'one role, no switcher');
    await shot(tester, key, 'live-int-33-org-admin');
  });

  testWidgets('LIVE-INT-34 SECURITY: the real API refuses an admin endpoint to an organization user (403 SUPER_ADMIN_REQUIRED)', (tester) async {
    size(tester, const Size(1280, 800));
    await signIn(tester, 'dev.orgadmin@demo.local', livePassword);
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).get<dynamic>('/admin/organizations');
      } on DioException catch (e) {
        error = ApiError.fromDio(e);
      }
    });
    expect(error?.status, 403);
    expect(error?.code, 'SUPER_ADMIN_REQUIRED');
    expect(error?.userMessage, 'This page is for platform administrators only.');
    expect(error?.requestId, isNotEmpty);
    // And the app's own guard already hides the route.
    GoRouter.of(tester.element(find.byKey(const Key('sidebar')))).go('/admin/organizations');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('access-denied')), findsOneWidget);
  });

  testWidgets('LIVE-INT-35 a record outside the user access answers 404 and reads as "not available"', (tester) async {
    size(tester, const Size(1280, 800));
    await signIn(tester, 'dev.orgadmin@demo.local', livePassword);
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).get<dynamic>('/org/devices/00000000-0000-0000-0000-000000000000');
      } on DioException catch (e) {
        error = ApiError.fromDio(e);
      }
    });
    expect(error?.isNotAvailable, isTrue);
    expect(error?.userMessage, 'This is not available to you.');
  });
}
