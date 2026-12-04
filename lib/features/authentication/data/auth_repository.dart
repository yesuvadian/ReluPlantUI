// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation/nav_module.dart';
import '../../../app/navigation/role_info.dart';
import '../../../infrastructure/api/api_client.dart';

/// What the sign-in response carries: the token and the backend-driven navigation (section 4.1).
List<RoleInfo> parseRoles(Object? json) =>
    [for (final r in (json as List? ?? const [])) RoleInfo.fromJson(r as Map<String, dynamic>)];

Set<String> parsePrivileges(Object? json) => {for (final p in (json as List? ?? const [])) p as String};

class LoginResult {
  const LoginResult({
    required this.accessToken,
    required this.homeModule,
    required this.modules,
    this.refreshToken,
    this.expiresIn,
    this.name,
    this.roles = const [],
    this.privileges = const {},
    this.passwordChangeRequired = false,
  });

  factory LoginResult.fromJson(Map<String, dynamic> json) => LoginResult(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String?,
        expiresIn: json['expires_in'] as int?,
        name: json['name'] as String?,
        passwordChangeRequired: json['password_change_required'] as bool? ?? false,
        roles: parseRoles(json['roles']),
        privileges: parsePrivileges(json['privileges']),
        homeModule: json['home_module'] as String?,
        modules: [
          for (final m in (json['modules'] as List? ?? const [])) NavModule.fromJson(m as Map<String, dynamic>),
        ],
      );

  final String accessToken;
  final String? refreshToken;
  final int? expiresIn;
  final String? name;
  final bool passwordChangeRequired;
  final List<RoleInfo> roles;
  final Set<String> privileges;
  final String? homeModule;
  final List<NavModule> modules;
}

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  /// `POST /auth/login`. Refresh, forced password change and `/auth/me` follow in F04-F06.
  Future<LoginResult> login(String email, String password) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password});
      final data = r.data;
      if (data == null) throw const ApiError(status: 502, code: 'INVALID_RESPONSE', message: 'The server sent an unexpected answer.');
      return LoginResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// `POST /auth/password`. The API answers 204 and revokes the user's other sessions but keeps this one.
  Future<void> changePassword({required String current, required String next}) async {
    try {
      await _dio.post<void>('/auth/password', data: {'current_password': current, 'new_password': next});
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// `GET /auth/me`: the same modules, roles and privileges as sign-in (used after a password change).
  Future<LoginResult> me(String accessToken) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('/auth/me');
      final data = r.data;
      if (data == null) throw const ApiError(status: 502, code: 'INVALID_RESPONSE', message: 'The server sent an unexpected answer.');
      return LoginResult.fromJson({...data, 'access_token': accessToken});
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// `POST /auth/logout`. Best effort: the caller clears the local session whatever this returns.
  ///
  /// [accessToken] is passed explicitly: the caller clears the session right after starting this call, and the
  /// interceptor reads the session only when the request is sent, which would be too late.
  Future<void> logout({required String accessToken, bool everywhere = false}) async {
    try {
      await _dio.post<void>(
        '/auth/logout',
        data: {'everywhere': everywhere},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
    } on DioException catch (_) {
      // The session is cleared locally regardless; an expired token here is not an error for the user.
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(dioProvider)));
