// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';

import '../../core/errors/api_error.dart';
import 'token_refresher.dart';

/// Adds the bearer token, and on a 401 TOKEN_EXPIRED waits for the shared refresh and retries the request once.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.dio, required this.accessToken, required this.refresher, this.onPasswordChangeRequired});

  /// The client the failed request came from; used for the single retry.
  final Dio dio;
  final String? Function() accessToken;
  final TokenRefresher refresher;

  /// Called on 403 PASSWORD_CHANGE_REQUIRED so the app can show the password change page.
  final void Function()? onPasswordChangeRequired;

  static const _retried = 'auth_retried';
  static const _skip = {'/auth/login', '/auth/refresh'};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = accessToken();
    if (token != null && !_skip.contains(options.path)) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final error = ApiError.fromResponse(err.response);
    if (error.passwordChangeRequired) onPasswordChangeRequired?.call();
    if (!error.isTokenExpired || _skip.contains(options.path) || options.extra[_retried] == true) {
      return handler.next(err);
    }
    // Another request may already have refreshed while this one was in flight: retry with the current token.
    final sentWith = options.headers['Authorization'];
    final current = accessToken();
    final alreadyNew = current != null && sentWith != 'Bearer $current';
    final ok = alreadyNew || await refresher.refresh();
    if (!ok) return handler.next(err);
    final fresh = accessToken();
    if (fresh == null) return handler.next(err);
    options.headers['Authorization'] = 'Bearer $fresh';
    options.extra[_retried] = true;
    try {
      handler.resolve(await dio.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
