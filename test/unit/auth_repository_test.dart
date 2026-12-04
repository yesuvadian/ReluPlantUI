// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/features/authentication/data/auth_repository.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fixtures.dart';

void main() {
  group('AuthRepository (mock)', () {
    test('login returns the access token and posts the credentials', () async {
      final adapter = FakeAdapter({
        'POST /auth/login': FakeReply(200, {
          'access_token': 'tok-1',
          'home_module': 'SUPER_ADMIN_DASHBOARD',
          'modules': platformModulesJson,
        })
      });
      final repo = AuthRepository(dioWith(adapter));
      final result = await repo.login('a@b.c', 'pw');
      expect(result.accessToken, 'tok-1');
      expect(result.homeModule, 'SUPER_ADMIN_DASHBOARD');
      expect(result.modules, hasLength(11));
      expect(adapter.requests.single.data, {'email': 'a@b.c', 'password': 'pw'});
    });

    test('a 401 envelope becomes an ApiError with code and message', () async {
      final adapter = FakeAdapter({
        'POST /auth/login': FakeReply(401, errorEnvelope('INVALID_CREDENTIALS', 'Invalid email or password.')),
      });
      final repo = AuthRepository(dioWith(adapter));
      await expectLater(
        repo.login('a@b.c', 'bad'),
        throwsA(isA<ApiError>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.code, 'code', 'INVALID_CREDENTIALS')
            .having((e) => e.message, 'message', 'Invalid email or password.')),
      );
    });

    test('an unreachable server maps to NETWORK_ERROR', () {
      final e = ApiError.fromResponse(null);
      expect(e.code, 'NETWORK_ERROR');
      expect(e.status, 0);
    });
  });
}
