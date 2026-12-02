import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../../app/session/session_controller.dart';

/// Shared dio instance for ReluPlantAPI. F04-F06 add the generated client, token refresh (single flight) and the
/// error-envelope mapping (`{"success": false, "error": {"code", "message", "details"}}`).
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(BaseOptions(
    baseUrl: config.apiUrl,
    connectTimeout: Duration(seconds: config.connectTimeoutSeconds),
    receiveTimeout: Duration(seconds: config.receiveTimeoutSeconds),
    headers: {'Accept': 'application/json'},
  ));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    final token = ref.read(sessionProvider).accessToken;
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }));
  return dio;
});

/// The backend's error envelope as an exception the view models can show.
class ApiError implements Exception {
  const ApiError({required this.status, required this.code, required this.message, this.details});

  factory ApiError.fromResponse(Response<dynamic>? response) {
    final body = response?.data;
    final error = body is Map<String, dynamic> ? body['error'] as Map<String, dynamic>? : null;
    return ApiError(
      status: response?.statusCode ?? 0,
      code: error?['code'] as String? ?? 'NETWORK_ERROR',
      message: error?['message'] as String? ?? 'The server could not be reached.',
      details: error?['details'] as Map<String, dynamic>?,
    );
  }

  final int status;
  final String code;
  final String message;
  final Map<String, dynamic>? details;

  @override
  String toString() => 'ApiError($status $code)';
}
