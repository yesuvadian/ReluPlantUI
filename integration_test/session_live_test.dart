// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/app/session/sign_out.dart';
import 'package:relu_plant/features/authentication/data/auth_repository.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/storage/token_store.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';

/// Live integration: token handling against the real API. The real access token lasts 15 minutes, so natural expiry
/// is covered by the mock server; here the refresh rotation, reuse detection, logout and error envelope are real.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer container(MemoryTokenStore store) => ProviderContainer(overrides: [
        appConfigProvider.overrideWithValue(AppConfig.fromMap({'api_base_url': liveApi, 'environment': 'test'})),
        tokenStoreProvider.overrideWithValue(store),
      ]);

  Future<ProviderContainer> signedIn(MemoryTokenStore store, {String email = 'dev.orgadmin@demo.local'}) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final c = container(store);
    final result = await c.read(authRepositoryProvider).login(email, livePassword);
    c.read(sessionProvider.notifier).signedIn(
          accessToken: result.accessToken,
          refreshToken: result.refreshToken,
          expiresInSeconds: result.expiresIn,
          email: email,
          homeModule: result.homeModule,
          modules: result.modules,
        );
    return c;
  }

  testWidgets('LIVE-INT-20 the real sign-in returns tokens and the app stores only the refresh token', (tester) async {
    final store = MemoryTokenStore();
    final c = await tester.runAsync(() => signedIn(store));
    addTearDown(c!.dispose);
    final s = c.read(sessionProvider);
    expect(s.accessToken, isNotEmpty);
    expect(s.refreshToken, isNotEmpty);
    expect(s.expiresAt!.isAfter(DateTime.now().add(const Duration(minutes: 10))), isTrue, reason: 'expires_in is 900 s');
    expect(await store.readRefreshToken(), s.refreshToken);
    final r = await tester.runAsync(() => c.read(dioProvider).get<dynamic>('/auth/me'));
    expect(r!.statusCode, 200);
    expect((r.data as Map)['email'], 'dev.orgadmin@demo.local');
  });

  testWidgets('LIVE-INT-21 the real refresh rotates the refresh token and the new access token works', (tester) async {
    final store = MemoryTokenStore();
    final c = (await tester.runAsync(() => signedIn(store)))!;
    addTearDown(c.dispose);
    final before = c.read(sessionProvider);
    final ok = await tester.runAsync(() => c.read(tokenRefresherProvider).refresh());
    expect(ok, isTrue);
    final after = c.read(sessionProvider);
    // The access token is a JWT with one-second time claims, so a refresh within the same second may return an
    // identical one; what must change is the single-use refresh token.
    expect(after.accessToken, isNotEmpty);
    expect(after.refreshToken, isNot(before.refreshToken), reason: 'refresh tokens rotate');
    expect(await store.readRefreshToken(), after.refreshToken);
    expect(after.modules, isNotEmpty, reason: 'the menu is rebuilt from the refresh response');
    final r = await tester.runAsync(() => c.read(dioProvider).get<dynamic>('/auth/me'));
    expect(r!.statusCode, 200);
  });

  testWidgets('LIVE-INT-22 SECURITY: ten parallel refreshes send one request and do not revoke the session', (tester) async {
    final store = MemoryTokenStore();
    final c = (await tester.runAsync(() => signedIn(store)))!;
    addTearDown(c.dispose);
    final refresher = c.read(tokenRefresherProvider);
    final results = await tester.runAsync(() => Future.wait([for (var i = 0; i < 10; i++) refresher.refresh()]));
    expect(results!.every((x) => x), isTrue);
    expect(refresher.callCount, 1, reason: 'a second call with the same single-use token would revoke the session');
    final r = await tester.runAsync(() => c.read(dioProvider).get<dynamic>('/auth/me'));
    expect(r!.statusCode, 200, reason: 'the session is still valid');
  });

  testWidgets('LIVE-INT-23 SECURITY: the real API rejects a reused refresh token, and the app signs the user out', (tester) async {
    final store = MemoryTokenStore();
    final c = (await tester.runAsync(() => signedIn(store)))!;
    addTearDown(c.dispose);
    final stale = c.read(sessionProvider).refreshToken!;
    await tester.runAsync(() => c.read(tokenRefresherProvider).refresh());
    // Replay the old refresh token directly, as an attacker or a buggy client would.
    final raw = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await raw.post<dynamic>('/auth/refresh', data: {'refresh_token': stale});
      } on DioException catch (e) {
        error = ApiError.fromDio(e);
      }
    });
    expect(error?.code, 'INVALID_REFRESH_TOKEN');
    expect(error?.sessionEnded, isTrue);
    expect(error?.requestId, isNotEmpty, reason: 'request_id is shown to support');
    // The live session's current refresh token is now dead too (the API revokes the whole session on reuse).
    final ok = await tester.runAsync(() => c.read(tokenRefresherProvider).refresh());
    expect(ok, isFalse);
    expect(c.read(sessionProvider).isSignedIn, isFalse);
    expect(await store.readRefreshToken(), isNull);
  });

  testWidgets('LIVE-INT-24 an invalid access token is a 401 INVALID_TOKEN and does not start a refresh', (tester) async {
    final store = MemoryTokenStore();
    final c = (await tester.runAsync(() => signedIn(store)))!;
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signedIn(
        accessToken: 'garbage', refreshToken: c.read(sessionProvider).refreshToken, email: 'x', modules: c.read(sessionProvider).modules);
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(dioProvider).get<dynamic>('/auth/me');
      } on DioException catch (e) {
        error = ApiError.fromDio(e);
      }
    });
    expect(error?.code, 'INVALID_TOKEN');
    expect(c.read(tokenRefresherProvider).callCount, 0);
  });

  testWidgets('LIVE-INT-25 sign-out revokes the session on the server', (tester) async {
    final store = MemoryTokenStore();
    final c = (await tester.runAsync(() => signedIn(store)))!;
    addTearDown(c.dispose);
    final access = c.read(sessionProvider).accessToken!;
    final refresh = c.read(sessionProvider).refreshToken!;
    await tester.runAsync(() => c.read(signOutProvider)());
    expect(c.read(sessionProvider).isSignedIn, isFalse);
    expect(await store.readRefreshToken(), isNull);
    // The old tokens must no longer work.
    final raw = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
    final codes = <int?>[];
    await tester.runAsync(() async {
      for (final call in [
        () => raw.get<dynamic>('/auth/me', options: Options(headers: {'Authorization': 'Bearer $access'})),
        () => raw.post<dynamic>('/auth/refresh', data: {'refresh_token': refresh}),
      ]) {
        try {
          await call();
          codes.add(200);
        } on DioException catch (e) {
          codes.add(e.response?.statusCode);
        }
      }
    });
    expect(codes, [401, 401]);
  });

  testWidgets('LIVE-INT-26 the real app: wrong password shows the translated message', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'dev.author@demo.local');
    await tester.enterText(find.byType(TextField).at(1), 'definitely-wrong');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Invalid email or password.'), findsOneWidget);
    await shot(tester, key, 'live-int-26-invalid-credentials');
  });
}
