import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// API endpoint and environment configuration. Never put secrets here.
///
/// Sources, highest first:
/// 1. `--dart-define` / `--dart-define-from-file` values (`.env` or `config/<env>.json`) given at build or run time;
/// 2. the runtime file `assets/config/app_config.json` (replace it on a web server to point one build at another API);
/// 3. the defaults below (local development).
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.apiPrefix,
    required this.wsBaseUrl,
    required this.connectTimeoutSeconds,
    required this.receiveTimeoutSeconds,
    required this.pollIntervalSeconds,
  });

  static const defaults = AppConfig(
    environment: 'development',
    apiBaseUrl: 'http://localhost:8000',
    apiPrefix: '/api/v1',
    wsBaseUrl: 'ws://localhost:8000',
    connectTimeoutSeconds: 10,
    receiveTimeoutSeconds: 30,
    pollIntervalSeconds: 10,
  );

  final String environment;
  final String apiBaseUrl;
  final String apiPrefix;
  final String wsBaseUrl;
  final int connectTimeoutSeconds;
  final int receiveTimeoutSeconds;
  final int pollIntervalSeconds;

  bool get isProduction => environment == 'production';

  /// Base URL for REST calls, e.g. https://api.example.com/api/v1
  String get apiUrl => '$apiBaseUrl$apiPrefix';

  /// Inbox socket (`/api/v1/inbox/ws`, Super Admin `/api/v1/admin/inbox/ws`).
  String socketUrl(String path) => '$wsBaseUrl$apiPrefix$path';

  // Build-time values (empty when not defined).
  static const _env = String.fromEnvironment('APP_ENV');
  static const _api = String.fromEnvironment('API_BASE_URL');
  static const _prefix = String.fromEnvironment('API_PREFIX');
  static const _ws = String.fromEnvironment('WS_BASE_URL');
  static const _connect = String.fromEnvironment('API_CONNECT_TIMEOUT_SECONDS');
  static const _receive = String.fromEnvironment('API_RECEIVE_TIMEOUT_SECONDS');
  static const _poll = String.fromEnvironment('POLL_INTERVAL_SECONDS');

  /// Reads the runtime file (if present), then applies the build-time values.
  static Future<AppConfig> load({AssetBundle? bundle}) async {
    Map<String, dynamic> file = const {};
    try {
      file = jsonDecode(await (bundle ?? rootBundle).loadString('assets/config/app_config.json')) as Map<String, dynamic>;
    } catch (_) {
      // No runtime file: defaults and build-time values apply.
    }
    return fromMap(file, overrides: {
      'environment': _env,
      'api_base_url': _api,
      'api_prefix': _prefix,
      'ws_base_url': _ws,
      'connect_timeout_seconds': _connect,
      'receive_timeout_seconds': _receive,
      'poll_interval_seconds': _poll,
    });
  }

  static AppConfig fromMap(Map<String, dynamic> map, {Map<String, String> overrides = const {}}) {
    String text(String key, String fallback) {
      final o = overrides[key];
      if (o != null && o.isNotEmpty) return o;
      final v = map[key];
      return v is String && v.isNotEmpty ? v : fallback;
    }

    int number(String key, int fallback) {
      final o = int.tryParse(overrides[key] ?? '');
      if (o != null) return o;
      final v = map[key];
      return v is int ? v : (v is String ? int.tryParse(v) ?? fallback : fallback);
    }

    final api = _trimSlash(text('api_base_url', defaults.apiBaseUrl));
    return AppConfig(
      environment: text('environment', defaults.environment),
      apiBaseUrl: api,
      apiPrefix: text('api_prefix', defaults.apiPrefix),
      wsBaseUrl: _trimSlash(text('ws_base_url', api.replaceFirst(RegExp('^http'), 'ws'))),
      connectTimeoutSeconds: number('connect_timeout_seconds', defaults.connectTimeoutSeconds),
      receiveTimeoutSeconds: number('receive_timeout_seconds', defaults.receiveTimeoutSeconds),
      pollIntervalSeconds: number('poll_interval_seconds', defaults.pollIntervalSeconds),
    );
  }

  static String _trimSlash(String url) => url.endsWith('/') ? url.substring(0, url.length - 1) : url;
}

/// Overridden in bootstrap with the loaded configuration; tests get the defaults.
final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.defaults);
