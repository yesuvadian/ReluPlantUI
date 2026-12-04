// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';

/// Mock integration: forced password change, role switcher and guards through the real UI and real HTTP (loopback).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async => server = await MockApiServer.start());
  tearDown(() => server.stop());

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<GlobalKey> signIn(WidgetTester tester, String email, {String password = MockApiServer.password}) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('MOCK-INT-30 a user with a temporary password must change it before seeing anything else', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, MockApiServer.newUserEmail, password: MockApiServer.temporaryPassword);
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);
    expect(find.byKey(const Key('sidebar')), findsNothing);
    await shot(tester, key, 'mock-int-30-forced-change');

    // Deep links cannot skip the page.
    GoRouter.of(tester.element(find.byKey(const Key('change-password-title')))).go('/org/alerts');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('current-password')), MockApiServer.temporaryPassword);
    await tester.enterText(find.byKey(const Key('new-password')), 'ABrandNewPassw0rd!');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'ABrandNewPassw0rd!');
    await shot(tester, key, 'mock-int-30-filled');
    await tester.tap(find.byKey(const Key('change-password-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    expect(find.byKey(const Key('filter-refresh')), findsOneWidget, reason: 'the organization dashboard is showing');
    expect(server.passwordChanges, 1);
    await shot(tester, key, 'mock-int-30-after-change');
  });

  testWidgets('MOCK-INT-31 the API answers 403 to everything else until the password is changed', (tester) async {
    size(tester, const Size(1280, 800));
    await signIn(tester, MockApiServer.newUserEmail, password: MockApiServer.temporaryPassword);
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);
    expect(server.count('GET', '/api/v1/org/devices'), 0, reason: 'the app made no other call while the change was pending');
  });

  testWidgets('MOCK-INT-32 a wrong current password is refused and the page stays', (tester) async {
    size(tester, const Size(390, 844));
    final key = await signIn(tester, MockApiServer.newUserEmail, password: MockApiServer.temporaryPassword);
    await tester.enterText(find.byKey(const Key('current-password')), 'NotTheTempPassw0rd');
    await tester.enterText(find.byKey(const Key('new-password')), 'ABrandNewPassw0rd!');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'ABrandNewPassw0rd!');
    await tester.tap(find.byKey(const Key('change-password-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password.'), findsOneWidget);
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);
    expect(server.passwordChanges, 0);
    await shot(tester, key, 'mock-int-32-wrong-current');
  });

  testWidgets('MOCK-INT-33 a two-role user switches role from the header', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, MockApiServer.twoRoleEmail);
    expect(find.byKey(const Key('role-switcher')), findsOneWidget);
    await tester.tap(find.byKey(const Key('role-switcher')));
    await tester.pumpAndSettle();
    await shot(tester, key, 'mock-int-33-role-menu');
    await tester.tap(find.byKey(const Key('role-MAINTENANCE_ENGINEER')));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
    expect(c.read(sessionProvider).activeRole, 'MAINTENANCE_ENGINEER');
    expect(c.read(sessionProvider).accessToken, 'access-1', reason: 'switching role does not touch the token');
    await shot(tester, key, 'mock-int-33-role-switched');
  });

  testWidgets('MOCK-INT-34 an organization user opening an admin URL sees access denied', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, MockApiServer.orgEmail);
    GoRouter.of(tester.element(find.byKey(const Key('sidebar')))).go('/admin/organizations');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('access-denied')), findsOneWidget);
    await shot(tester, key, 'mock-int-34-access-denied');
  });

  testWidgets('MOCK-INT-35 an unreachable server shows the offline message on sign-in', (tester) async {
    size(tester, const Size(1280, 800));
    final key = GlobalKey();
    final deadUrl = server.baseUrl; // read the port before the server goes away
    await server.stop();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: deadUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), MockApiServer.orgEmail);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.text('The server could not be reached. Check your connection.'), findsOneWidget);
    await shot(tester, key, 'mock-int-35-offline-signin');
    server = await MockApiServer.start(); // so tearDown has something to stop
  });
}
