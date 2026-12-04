// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';

import '../support/rig.dart';
import '../support/scripted_adapter.dart';

void main() {
  group('Token refresh and interceptors (mock)', () {
    test('requests carry the bearer token; login and refresh never do', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(200, {'ok': true}));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await rig.dio.get<dynamic>('/org/devices');
      await rig.dio.post<dynamic>('/auth/login', data: {});
      expect(a.requests[0].headers['Authorization'], 'Bearer access-1');
      expect(a.requests[1].headers['Authorization'], isNull);
    });

    test('a TOKEN_EXPIRED 401 refreshes once, retries once, and stores the rotated refresh token', () async {
      final a = ScriptedAdapter((o) {
        if (o.path == '/auth/refresh') return ScriptedReply(200, tokenBody(access: 'access-2', refresh: 'refresh-2'));
        return o.headers['Authorization'] == 'Bearer access-2'
            ? const ScriptedReply(200, {'items': []})
            : ScriptedReply(401, envelope('TOKEN_EXPIRED'));
      });
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      final r = await rig.dio.get<dynamic>('/org/alerts');
      expect(r.statusCode, 200);
      expect(a.count('POST', '/auth/refresh'), 1);
      expect(a.count('GET', '/org/alerts'), 2);
      expect(rig.session.accessToken, 'access-2');
      expect(rig.session.refreshToken, 'refresh-2');
      expect(await rig.store.readRefreshToken(), 'refresh-2');
      expect(a.requests.firstWhere((x) => x.path == '/auth/refresh').data, {'refresh_token': 'refresh-1'});
    });

    test('SECURITY: ten parallel 401s cause exactly one refresh call (single flight)', () async {
      final gate = Completer<void>();
      final a = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') {
          await gate.future; // hold the refresh open so every request piles up behind it
          return ScriptedReply(200, tokenBody(access: 'access-2', refresh: 'refresh-2'));
        }
        return o.headers['Authorization'] == 'Bearer access-2'
            ? ScriptedReply(200, {'path': o.path})
            : ScriptedReply(401, envelope('TOKEN_EXPIRED'));
      });
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      final calls = [for (var i = 0; i < 10; i++) rig.dio.get<dynamic>('/org/devices/$i')];
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(a.count('POST', '/auth/refresh'), 1, reason: 'all ten are waiting on the same refresh');
      gate.complete();
      final results = await Future.wait(calls);
      expect(results.every((r) => r.statusCode == 200), isTrue);
      expect(a.count('POST', '/auth/refresh'), 1, reason: 'refresh tokens are single use; a second call would revoke the session');
      expect(rig.refresher.callCount, 1);
      for (var i = 0; i < 10; i++) {
        expect(a.count('GET', '/org/devices/$i'), 2, reason: 'each request is retried exactly once');
      }
    });

    test('a request that failed before another request refreshed is retried without a second refresh', () async {
      final a = ScriptedAdapter((o) {
        if (o.path == '/auth/refresh') return ScriptedReply(200, tokenBody(access: 'access-2', refresh: 'refresh-2'));
        return o.headers['Authorization'] == 'Bearer access-2' ? const ScriptedReply(200, {}) : ScriptedReply(401, envelope('TOKEN_EXPIRED'));
      });
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await rig.dio.get<dynamic>('/one');
      await rig.dio.get<dynamic>('/two');
      expect(a.count('POST', '/auth/refresh'), 1, reason: 'the second request already used the new token');
    });

    test('SECURITY: INVALID_REFRESH_TOKEN ends the session and clears stored tokens', () async {
      final a = ScriptedAdapter((o) =>
          o.path == '/auth/refresh' ? ScriptedReply(401, envelope('INVALID_REFRESH_TOKEN')) : ScriptedReply(401, envelope('TOKEN_EXPIRED')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/org/alerts'), throwsA(isA<DioException>()));
      await Future<void>.delayed(Duration.zero);
      expect(rig.session.isSignedIn, isFalse);
      expect(await rig.store.readRefreshToken(), isNull);
    });

    test('SECURITY: SESSION_REVOKED on refresh ends the session', () async {
      final a = ScriptedAdapter((o) =>
          o.path == '/auth/refresh' ? ScriptedReply(401, envelope('SESSION_REVOKED')) : ScriptedReply(401, envelope('TOKEN_EXPIRED')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      await Future<void>.delayed(Duration.zero);
      expect(rig.session.isSignedIn, isFalse);
    });

    test('a network failure during refresh keeps the session so the user is not signed out by a bad connection', () async {
      final a = ScriptedAdapter((o) {
        if (o.path == '/auth/refresh') throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
        return ScriptedReply(401, envelope('TOKEN_EXPIRED'));
      });
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      expect(rig.session.isSignedIn, isTrue);
      expect(rig.session.refreshToken, 'refresh-1');
    });

    test('a request is retried at most once: a second TOKEN_EXPIRED is returned, not looped', () async {
      final a = ScriptedAdapter((o) =>
          o.path == '/auth/refresh' ? ScriptedReply(200, tokenBody(access: 'access-2', refresh: 'refresh-2')) : ScriptedReply(401, envelope('TOKEN_EXPIRED')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      expect(a.count('GET', '/x'), 2);
      expect(a.count('POST', '/auth/refresh'), 1);
    });

    test('other 401 codes (INVALID_TOKEN, AUTHENTICATION_REQUIRED) do not trigger a refresh', () async {
      for (final code in ['INVALID_TOKEN', 'AUTHENTICATION_REQUIRED']) {
        final a = ScriptedAdapter((o) => ScriptedReply(401, envelope(code)));
        final rig = Rig(a)..signIn();
        addTearDown(rig.dispose);
        await expectLater(rig.dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
        expect(a.count('POST', '/auth/refresh'), 0, reason: code);
      }
    });

    test('403 PASSWORD_CHANGE_REQUIRED is passed through untouched', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(403, envelope('PASSWORD_CHANGE_REQUIRED')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      try {
        await rig.dio.get<dynamic>('/org/devices');
        fail('expected an error');
      } on DioException catch (e) {
        expect(ApiError.fromDio(e).passwordChangeRequired, isTrue);
      }
      expect(a.count('POST', '/auth/refresh'), 0);
    });

    test('refresh rebuilds the menu from the modules in the response', () async {
      final a = ScriptedAdapter((o) {
        if (o.path == '/auth/refresh') {
          return ScriptedReply(200, {
            ...tokenBody(access: 'access-2', refresh: 'refresh-2'),
            'modules': [
              {'code': 'ORG_ALERTS', 'name': 'Alerts', 'kind': 'SCREEN', 'scope': 'ORGANIZATION', 'module_class': 'CORE', 'is_menu': true}
            ],
          });
        }
        return o.headers['Authorization'] == 'Bearer access-2' ? const ScriptedReply(200, {}) : ScriptedReply(401, envelope('TOKEN_EXPIRED'));
      });
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await rig.dio.get<dynamic>('/x');
      expect(rig.session.modules.map((m) => m.code), ['ORG_ALERTS']);
    });

    test('expiry check: refresh before the token ends (for example on app resume)', () {
      final rig = Rig(ScriptedAdapter((o) => const ScriptedReply(200)))..signIn(expiresIn: 60);
      addTearDown(rig.dispose);
      expect(rig.session.expiresWithin(const Duration(minutes: 2)), isTrue);
      expect(rig.session.expiresWithin(const Duration(seconds: 10)), isFalse);
    });
  });

  group('Retries (mock)', () {
    test('a GET is retried after a 503 and honours Retry-After', () async {
      var calls = 0;
      final a = ScriptedAdapter((o) => ++calls == 1 ? ScriptedReply(503, envelope('UNAVAILABLE'), {'retry-after': ['0']}) : const ScriptedReply(200, {'ok': 1}));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      final r = await rig.dio.get<dynamic>('/org/devices');
      expect(r.statusCode, 200);
      expect(calls, 2);
    });

    test('SAFETY: a POST is never retried, even after a 503', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(503, envelope('UNAVAILABLE')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.post<dynamic>('/org/maintenance', data: {}), throwsA(isA<DioException>()));
      expect(a.count('POST', '/org/maintenance'), 1);
    });

    test('retries are bounded', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(503, envelope('UNAVAILABLE'), {'retry-after': ['0']}));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/org/devices'), throwsA(isA<DioException>()));
      expect(a.count('GET', '/org/devices'), 3, reason: 'one try plus two retries');
    });

    test('a 4xx other than 429 is not retried', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(404, envelope('DEVICE_NOT_FOUND')));
      final rig = Rig(a)..signIn();
      addTearDown(rig.dispose);
      await expectLater(rig.dio.get<dynamic>('/org/devices/x'), throwsA(isA<DioException>()));
      expect(a.count('GET', '/org/devices/x'), 1);
    });
  });
}
