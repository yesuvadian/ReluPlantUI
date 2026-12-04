// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/app_harness.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';

/// Mock integration test: the real app, real HTTP over loopback, against a local imitation of the API.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async => server = await MockApiServer.start());
  tearDown(() => server.stop());

  testWidgets('MOCK-INT-01 sign in succeeds and reaches home, then sign out', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await shot(tester, key, 'mock-int-01-login');

    await tester.enterText(find.byType(TextField).at(0), MockApiServer.email);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await shot(tester, key, 'mock-int-01-filled');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('header-user')), findsOneWidget);
    expect(find.text(MockApiServer.email), findsOneWidget);
    expect(server.log, contains('POST /api/v1/auth/login'));
    await shot(tester, key, 'mock-int-01-home');

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    await shot(tester, key, 'mock-int-01-signed-out');
  });

  testWidgets('MOCK-INT-02 wrong password shows the server message and stays on login', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), MockApiServer.email);
    await tester.enterText(find.byType(TextField).at(1), 'nope');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password.'), findsOneWidget);
    expect(find.byKey(const Key('header-user')), findsNothing);
    await shot(tester, key, 'mock-int-02-error');
  });
}
