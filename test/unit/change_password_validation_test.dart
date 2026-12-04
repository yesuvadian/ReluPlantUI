// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/features/authentication/presentation/change_password_page.dart';

String? v(String c, String n, String f) => ChangePasswordPage.validate(current: c, next: n, confirm: f);

void main() {
  group('Password change validation (mock)', () {
    test('accepts a valid change', () => expect(v('OldPassw0rd', 'NewPassw0rd!', 'NewPassw0rd!'), isNull));
    test('current password is required', () => expect(v('', 'NewPassw0rd!', 'NewPassw0rd!'), 'Enter your current password.'));
    test('minimum length is 10 like the API', () {
      expect(v('OldPassw0rd', '123456789', '123456789'), 'Use at least 10 characters.');
      expect(v('OldPassw0rd', '1234567890', '1234567890'), isNull);
    });
    test('new must differ from current', () => expect(v('SamePassw0rd', 'SamePassw0rd', 'SamePassw0rd'), 'Choose a password different from the current one.'));
    test('confirmation must match', () => expect(v('OldPassw0rd', 'NewPassw0rd!', 'NewPassw0rd?'), 'The new passwords do not match.'));
  });
}
