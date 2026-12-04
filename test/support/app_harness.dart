// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:relu_plant/app/app.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';

/// The whole app inside a RepaintBoundary (for screenshots) with the API pointed at [apiBaseUrl].
Widget appUnderTest({required GlobalKey boundary, required String apiBaseUrl, List<Override> overrides = const []}) {
  final config = AppConfig.fromMap({'api_base_url': apiBaseUrl, 'environment': 'test'});
  return ProviderScope(
    overrides: [appConfigProvider.overrideWithValue(config), ...overrides],
    child: RepaintBoundary(key: boundary, child: const ReluPlantApp()),
  );
}

/// A dio client for repository tests, answering from [adapter].
Dio dioWith(HttpClientAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

/// Re-exported so tests can read the error type without another import.
typedef Error = ApiError;
