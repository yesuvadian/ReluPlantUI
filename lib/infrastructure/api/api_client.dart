// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../../app/session/session_controller.dart';
import 'auth_interceptor.dart';
import 'retry_interceptor.dart';
import 'token_refresher.dart';

export '../../core/errors/api_error.dart';

BaseOptions _options(AppConfig config) => BaseOptions(
      baseUrl: config.apiUrl,
      connectTimeout: Duration(seconds: config.connectTimeoutSeconds),
      receiveTimeout: Duration(seconds: config.receiveTimeoutSeconds),
      headers: {'Accept': 'application/json'},
    );

/// Test seam: a different network adapter for the clients below. Null in production (dio's default adapter).
final httpAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// A client with no interceptors: used for `/auth/refresh` (so a refresh can never trigger a refresh).
final plainDioProvider = Provider<Dio>((ref) {
  final dio = Dio(_options(ref.watch(appConfigProvider)));
  final adapter = ref.watch(httpAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  return dio;
});

/// The one refresher of the session. Nothing else may call `/auth/refresh`.
final tokenRefresherProvider = Provider<TokenRefresher>((ref) {
  return TokenRefresher(
    plainDio: ref.watch(plainDioProvider),
    readRefreshToken: () => ref.read(sessionProvider).refreshToken,
    onRefreshed: (t) => ref.read(sessionProvider.notifier).tokensRefreshed(
          accessToken: t.accessToken,
          refreshToken: t.refreshToken,
          expiresInSeconds: t.expiresIn,
          homeModule: t.homeModule,
          modules: t.modules,
          roles: t.roles,
          privileges: t.privileges,
          passwordChangeRequired: t.passwordChangeRequired,
        ),
    onSessionEnded: () => ref.read(sessionProvider.notifier).signOut(),
  );
});

/// Shared dio instance for ReluPlantAPI: bearer token, single-flight refresh, bounded GET retries.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_options(ref.watch(appConfigProvider)));
  final adapter = ref.watch(httpAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.addAll([
    AuthInterceptor(dio: dio, accessToken: () => ref.read(sessionProvider).accessToken, refresher: ref.watch(tokenRefresherProvider),
        onPasswordChangeRequired: () => ref.read(sessionProvider.notifier).requirePasswordChange()),
    RetryInterceptor(dio: dio),
  ]);
  return dio;
});
