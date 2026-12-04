// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/infrastructure/storage/token_store.dart';

void main() {
  group('Token storage (mock)', () {
    test('only the refresh token is stored; sign-in writes it, sign-out clears it', () async {
      final store = MemoryTokenStore();
      final c = ProviderContainer(overrides: [tokenStoreProvider.overrideWithValue(store)]);
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signedIn(accessToken: 'a', refreshToken: 'r', email: 'e', expiresInSeconds: 900);
      expect(await store.readRefreshToken(), 'r');
      await c.read(sessionProvider.notifier).signOut();
      expect(await store.readRefreshToken(), isNull);
      expect(c.read(sessionProvider).accessToken, isNull);
      expect(c.read(sessionProvider).refreshToken, isNull);
    });

    test('sign-out empties the session immediately, before storage is cleared', () async {
      final c = ProviderContainer(overrides: [tokenStoreProvider.overrideWithValue(MemoryTokenStore())]);
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signedIn(accessToken: 'a', refreshToken: 'r', email: 'e');
      final done = c.read(sessionProvider.notifier).signOut();
      expect(c.read(sessionProvider).isSignedIn, isFalse);
      await done;
    });
  });
}
