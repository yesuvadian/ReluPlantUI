// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';

import '../../core/errors/api_error.dart';

/// Bounded retries for safe requests only (GET). Writes are never retried here: a repeated POST could repeat a
/// physical command or a publication. Honours Retry-After on 429 and 503.
class RetryInterceptor extends Interceptor {
  RetryInterceptor({required this.dio, this.maxRetries = 2, this.baseDelay = const Duration(milliseconds: 400)});

  final Dio dio;
  final int maxRetries;
  final Duration baseDelay;

  static const _count = 'retry_count';

  bool _retryable(DioException e) {
    if (e.requestOptions.method != 'GET') return false;
    final status = e.response?.statusCode;
    if (status != null) return status == 429 || status == 502 || status == 503 || status == 504;
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError;
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final tried = (options.extra[_count] as int?) ?? 0;
    if (!_retryable(err) || tried >= maxRetries) return handler.next(err);
    final wait = ApiError.fromResponse(err.response).retryAfter ?? baseDelay * (1 << tried);
    await Future<void>.delayed(wait);
    options.extra[_count] = tried + 1;
    try {
      handler.resolve(await dio.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
