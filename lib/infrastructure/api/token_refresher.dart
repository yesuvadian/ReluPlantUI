// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';

import '../../app/navigation/nav_module.dart';
import '../../app/navigation/role_info.dart';
import '../../core/errors/api_error.dart';

/// What a successful `POST /auth/refresh` returns (same shape as sign-in).
class RefreshedTokens {
  const RefreshedTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.homeModule,
    this.modules,
    this.roles,
    this.privileges,
    this.passwordChangeRequired,
  });

  factory RefreshedTokens.fromJson(Map<String, dynamic> json) => RefreshedTokens(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        expiresIn: json['expires_in'] as int? ?? 900,
        homeModule: json['home_module'] as String?,
        modules: json['modules'] == null
            ? null
            : [for (final m in (json['modules'] as List)) NavModule.fromJson(m as Map<String, dynamic>)],
        roles: json['roles'] == null ? null : [for (final r in (json['roles'] as List)) RoleInfo.fromJson(r as Map<String, dynamic>)],
        privileges: json['privileges'] == null ? null : {for (final p in (json['privileges'] as List)) p as String},
        passwordChangeRequired: json['password_change_required'] as bool?,
      );

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final String? homeModule;
  final List<NavModule>? modules;
  final List<RoleInfo>? roles;
  final Set<String>? privileges;
  final bool? passwordChangeRequired;
}

/// Runs at most one refresh at a time (section 8). The first caller starts it, every other caller waits for the
/// same result. Refresh tokens are single use and reuse revokes the session, so two parallel refreshes would
/// sign the user out; this class is what prevents that.
class TokenRefresher {
  TokenRefresher({
    required Dio plainDio,
    required String? Function() readRefreshToken,
    required void Function(RefreshedTokens tokens) onRefreshed,
    required void Function() onSessionEnded,
  })  : _dio = plainDio,
        _readRefreshToken = readRefreshToken,
        _onRefreshed = onRefreshed,
        _onSessionEnded = onSessionEnded;

  final Dio _dio;
  final String? Function() _readRefreshToken;
  final void Function(RefreshedTokens) _onRefreshed;
  final void Function() _onSessionEnded;
  Future<bool>? _inFlight;

  /// Number of refresh calls actually sent (tests assert it stays 1 under parallel 401s).
  int callCount = 0;

  /// Resolves true when new tokens are in place. False means no usable session: either it ended (the user is
  /// signed out) or the server could not be reached (the session is kept and the caller sees the original error).
  Future<bool> refresh() => _inFlight ??= _run().whenComplete(() => _inFlight = null);

  Future<bool> _run() async {
    final token = _readRefreshToken();
    if (token == null) {
      _onSessionEnded();
      return false;
    }
    callCount++;
    try {
      final r = await _dio.post<Map<String, dynamic>>('/auth/refresh', data: {'refresh_token': token});
      _onRefreshed(RefreshedTokens.fromJson(r.data!));
      return true;
    } on DioException catch (e) {
      final error = ApiError.fromDio(e);
      if (error.sessionEnded || error.status == 401) _onSessionEnded();
      return false;
    }
  }
}
