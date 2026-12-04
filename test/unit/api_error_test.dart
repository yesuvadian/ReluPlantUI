// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';

import '../support/scripted_adapter.dart';

Response<dynamic> resp(int status, Object? body, {Map<String, List<String>>? headers}) => Response(
      requestOptions: RequestOptions(path: '/x'),
      statusCode: status,
      data: body,
      headers: Headers.fromMap(headers ?? {}),
    );

void main() {
  group('ApiError (mock)', () {
    test('reads code, message, details and request_id from the envelope', () {
      final e = ApiError.fromResponse(resp(403, {
        'success': false,
        'error': {'code': 'PRIVILEGE_REQUIRED', 'message': 'ORG_ALERTS.ACKNOWLEDGE', 'details': {'privilege': 'ORG_ALERTS.ACKNOWLEDGE'}, 'request_id': 'abc'},
      }));
      expect(e.status, 403);
      expect(e.code, 'PRIVILEGE_REQUIRED');
      expect(e.details, {'privilege': 'ORG_ALERTS.ACKNOWLEDGE'});
      expect(e.requestId, 'abc');
      expect(e.isForbidden, isTrue);
      expect(e.toString(), contains('abc'));
    });

    test('a response without an envelope still yields a typed error', () {
      final e = ApiError.fromResponse(resp(502, 'Bad gateway'));
      expect(e.code, 'HTTP_502');
      expect(e.status, 502);
    });

    test('no response means NETWORK_ERROR', () {
      expect(ApiError.fromResponse(null).code, 'NETWORK_ERROR');
      expect(ApiError.fromResponse(null).isNetwork, isTrue);
    });

    test('timeouts and connection failures map from DioException', () {
      final o = RequestOptions(path: '/x');
      expect(ApiError.fromDio(DioException(requestOptions: o, type: DioExceptionType.receiveTimeout)).code, 'TIMEOUT');
      expect(ApiError.fromDio(DioException(requestOptions: o, type: DioExceptionType.connectionTimeout)).isNetwork, isTrue);
      expect(ApiError.fromDio(DioException(requestOptions: o, type: DioExceptionType.connectionError)).code, 'NETWORK_ERROR');
    });

    test('Retry-After is read in seconds', () {
      final e = ApiError.fromResponse(resp(429, envelope('RATE_LIMITED'), headers: {'retry-after': ['7']}));
      expect(e.retryAfter, const Duration(seconds: 7));
      expect(e.userMessage, 'Too many requests. Try again in a moment.');
    });

    test('423 and ACCOUNT_LOCKED are the locked state', () {
      expect(ApiError.fromResponse(resp(423, envelope('ACCOUNT_LOCKED'))).isLocked, isTrue);
    });

    test('PASSWORD_CHANGE_REQUIRED and session-ending codes are recognised', () {
      expect(ApiError.fromResponse(resp(403, envelope('PASSWORD_CHANGE_REQUIRED'))).passwordChangeRequired, isTrue);
      expect(ApiError.fromResponse(resp(401, envelope('INVALID_REFRESH_TOKEN'))).sessionEnded, isTrue);
      expect(ApiError.fromResponse(resp(401, envelope('SESSION_REVOKED'))).sessionEnded, isTrue);
      expect(ApiError.fromResponse(resp(401, envelope('TOKEN_EXPIRED'))).sessionEnded, isFalse);
      expect(ApiError.fromResponse(resp(401, envelope('TOKEN_EXPIRED'))).isTokenExpired, isTrue);
    });

    test('404 is "not available to you", never a crash', () {
      final e = ApiError.fromResponse(resp(404, envelope('DEVICE_NOT_FOUND')));
      expect(e.isNotAvailable, isTrue);
      expect(e.userMessage, 'This is not available to you.');
    });

    test('user messages: the backend sends codes as messages, so known codes are translated', () {
      expect(ApiError.fromResponse(resp(401, envelope('INVALID_CREDENTIALS'))).userMessage, 'Invalid email or password.');
      expect(ApiError.fromResponse(resp(500, envelope('INTERNAL_ERROR'))).userMessage, 'The server had a problem. Try again shortly.');
      expect(ApiError.fromResponse(resp(400, envelope('X', message: 'Name must not be empty.'))).userMessage, 'Name must not be empty.');
    });
  });
}
