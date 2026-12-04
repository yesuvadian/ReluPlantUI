// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/storage/token_store.dart';

import '../test/support/app_harness.dart';
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';

/// Mock integration: real HTTP over loopback to a server that expires tokens and rotates refresh tokens like the API.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  late MemoryTokenStore store;
  setUp(() async {
    server = await MockApiServer.start();
    store = MemoryTokenStore();
  });
  tearDown(() => server.stop());

  Future<(GlobalKey, ProviderContainer)> signIn(WidgetTester tester, String email) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(
      boundary: key,
      apiBaseUrl: server.baseUrl,
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar'))));
    return (key, container);
  }

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('MOCK-INT-20 sign-in keeps the access token in memory and stores only the refresh token', (tester) async {
    desktop(tester);
    final (key, c) = await signIn(tester, MockApiServer.orgEmail);
    expect(c.read(sessionProvider).accessToken, 'access-1');
    expect(await store.readRefreshToken(), 'refresh-1');
    await shot(tester, key, 'mock-int-20-signed-in');
  });

  testWidgets('MOCK-INT-21 an expired access token is refreshed transparently and the request succeeds', (tester) async {
    desktop(tester);
    final (key, c) = await signIn(tester, MockApiServer.orgEmail);
    server.expireAccessTokens();
    final r = await tester.runAsync(() => c.read(dioProvider).get<dynamic>('/org/alerts'));
    expect(r!.statusCode, 200);
    expect(server.refreshes, 1);
    expect(c.read(sessionProvider).accessToken, 'access-2');
    expect(await store.readRefreshToken(), 'refresh-2');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sidebar')), findsOneWidget, reason: 'the user stays signed in');
    await shot(tester, key, 'mock-int-21-after-refresh');
  });

  testWidgets('MOCK-INT-22 five parallel requests with an expired token cause one refresh', (tester) async {
    desktop(tester);
    final (_, c) = await signIn(tester, MockApiServer.orgEmail);
    server.expireAccessTokens();
    final results = await tester.runAsync(
        () => Future.wait([for (var i = 0; i < 5; i++) c.read(dioProvider).get<dynamic>('/org/devices')]));
    expect(results!.every((r) => r.statusCode == 200), isTrue);
    expect(server.refreshes, 1, reason: 'the mock revokes the session if a rotated refresh token is reused');
    expect(c.read(sessionProvider).isSignedIn, isTrue);
  });

  testWidgets('MOCK-INT-23 a revoked session returns the user to the sign-in page and clears storage', (tester) async {
    desktop(tester);
    final (key, c) = await signIn(tester, MockApiServer.orgEmail);
    server.expireAccessTokens();
    server.revokeSession();
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).get<dynamic>('/org/alerts');
      } catch (_) {}
    });
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byKey(const Key('sidebar')), findsNothing);
    expect(await store.readRefreshToken(), isNull);
    await shot(tester, key, 'mock-int-23-session-ended');
  });

  testWidgets('MOCK-INT-24 sign-out calls the server, clears memory and storage', (tester) async {
    desktop(tester);
    final (key, c) = await signIn(tester, MockApiServer.orgEmail);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(c.read(sessionProvider).accessToken, isNull);
    expect(await store.readRefreshToken(), isNull);
    expect(server.loggedOut, 1, reason: 'the logout request carried the token, so the server revoked the session');
    await shot(tester, key, 'mock-int-24-signed-out');
  });
}
