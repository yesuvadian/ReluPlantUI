import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../infrastructure/api/api_client.dart';

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  /// `POST /auth/login` -> access token. Refresh, forced password change and `/auth/me` follow in F04-F06.
  Future<String> login(String email, String password) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password});
      return r.data!['access_token'] as String;
    } on DioException catch (e) {
      throw ApiError.fromResponse(e.response);
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(dioProvider)));
