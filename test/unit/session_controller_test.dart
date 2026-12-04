// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';

void main() {
  group('SessionController (mock)', () {
    test('starts signed out, signs in, signs out', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(sessionProvider).isSignedIn, isFalse);
      c.read(sessionProvider.notifier).signedIn(accessToken: 't', email: 'a@b.c');
      expect(c.read(sessionProvider).isSignedIn, isTrue);
      expect(c.read(sessionProvider).email, 'a@b.c');
      c.read(sessionProvider.notifier).signOut();
      expect(c.read(sessionProvider).accessToken, isNull);
    });
  });
}
