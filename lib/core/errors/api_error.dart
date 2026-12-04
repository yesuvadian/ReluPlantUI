// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';

/// The backend's error envelope as an exception the view models can show:
/// `{"success": false, "error": {"code", "message", "details", "request_id"}}`.
class ApiError implements Exception {
  const ApiError({
    required this.status,
    required this.code,
    required this.message,
    this.details,
    this.requestId,
    this.retryAfter,
  });

  factory ApiError.fromResponse(Response<dynamic>? response) {
    final body = response?.data;
    final error = body is Map<String, dynamic> && body['error'] is Map<String, dynamic>
        ? body['error'] as Map<String, dynamic>
        : null;
    final retry = int.tryParse(response?.headers.value('retry-after') ?? '');
    return ApiError(
      status: response?.statusCode ?? 0,
      code: error?['code'] as String? ?? (response == null ? 'NETWORK_ERROR' : 'HTTP_${response.statusCode}'),
      message: error?['message'] as String? ?? 'The server could not be reached.',
      details: error?['details'] is Map<String, dynamic> ? error!['details'] as Map<String, dynamic> : null,
      requestId: error?['request_id'] as String?,
      retryAfter: retry == null ? null : Duration(seconds: retry),
    );
  }

  /// Maps any dio failure: an answered request keeps its envelope, timeouts and connection failures get their own codes.
  factory ApiError.fromDio(DioException e) {
    if (e.response != null) return ApiError.fromResponse(e.response);
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ApiError(status: 0, code: 'TIMEOUT', message: 'The server took too long to respond.');
      default:
        return const ApiError(status: 0, code: 'NETWORK_ERROR', message: 'The server could not be reached.');
    }
  }

  final int status;
  final String code;
  final String message;
  final Map<String, dynamic>? details;

  /// Shown in error details so support can find the request in the backend log.
  final String? requestId;

  /// From the Retry-After header on 429 and 503.
  final Duration? retryAfter;

  bool get isNetwork => code == 'NETWORK_ERROR' || code == 'TIMEOUT';
  bool get isUnauthorized => status == 401;
  bool get isForbidden => status == 403;

  /// 404 means "not available to you" (records outside the user's access are never revealed).
  bool get isNotAvailable => status == 404;
  bool get isLocked => status == 423 || code == 'ACCOUNT_LOCKED';
  bool get passwordChangeRequired => code == 'PASSWORD_CHANGE_REQUIRED';
  bool get isTokenExpired => code == 'TOKEN_EXPIRED';

  /// The refresh token can no longer be used: the user must sign in again.
  bool get sessionEnded => const {'INVALID_REFRESH_TOKEN', 'SESSION_REVOKED'}.contains(code);

  static const _friendly = {
    'INVALID_CREDENTIALS': 'Invalid email or password.',
    'ACCOUNT_LOCKED': 'This account is locked. Try again later or contact your administrator.',
    'PASSWORD_CHANGE_REQUIRED': 'You must change your password before continuing.',
    'SUPER_ADMIN_REQUIRED': 'This page is for platform administrators only.',
    'PRIVILEGE_REQUIRED': 'You do not have permission to do this.',
    'TOKEN_EXPIRED': 'Your session expired. Please sign in again.',
    'INVALID_TOKEN': 'Your session is no longer valid. Please sign in again.',
    'AUTHENTICATION_REQUIRED': 'Please sign in to continue.',
    'SESSION_REVOKED': 'You were signed out. Please sign in again.',
    'INVALID_REFRESH_TOKEN': 'Your session ended. Please sign in again.',
    'PAYLOAD_TOO_LARGE': 'The file is too large.',
    'INVALID_RANGE': 'The date range is not valid.',
    'RANGE_TOO_LONG': 'The date range is too long. Choose a shorter period.',
    'NETWORK_ERROR': 'The server could not be reached. Check your connection.',
    'TIMEOUT': 'The server took too long to respond. Try again.',
    'INVALID_RESPONSE': 'The server sent an unexpected answer. Try again.',
  };

  /// Text for people. The backend often sends the code itself as `message`, so known codes are translated.
  String get userMessage {
    final known = _friendly[code];
    if (known != null) return known;
    if (message.contains(' ')) return message;
    if (status == 429) return 'Too many requests. Try again in a moment.';
    if (status == 404) return 'This is not available to you.';
    if (status >= 500) return 'The server had a problem. Try again shortly.';
    return 'Something went wrong.';
  }

  @override
  String toString() => 'ApiError($status $code${requestId == null ? '' : ' $requestId'})';
}
