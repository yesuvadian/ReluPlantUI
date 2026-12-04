// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';

import 'live_config.dart';

/// A throwaway account for live tests. Records are never deleted (section 12): the account is created with a
/// `ZZTEST_` name and switched off afterwards by [LiveAdmin.disable].
class TestUser {
  TestUser({required this.id, required this.email, required this.temporaryPassword});
  final String id;
  final String email;
  final String temporaryPassword;
}

/// Calls the real API as the seeded Super Admin to prepare data the UI cannot create yet.
class LiveAdmin {
  LiveAdmin._(this._dio);

  final Dio _dio;

  static Future<LiveAdmin> signIn() async {
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1', headers: {'Accept': 'application/json'}));
    final r = await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.author@demo.local', 'password': livePassword});
    dio.options.headers['Authorization'] = 'Bearer ${r.data!['access_token']}';
    return LiveAdmin._(dio);
  }

  Future<String> demoOrganizationId() async {
    final r = await _dio.get<Map<String, dynamic>>('/admin/organizations', queryParameters: {'page': 1, 'page_size': 50});
    final items = (r.data!['items'] as List).cast<Map<String, dynamic>>();
    return items.firstWhere((o) => o['code'] == 'DEMO')['id'] as String;
  }

  /// Creates an organization member with a temporary password that must be changed at first sign-in.
  Future<TestUser> createMember({required List<String> roles}) async {
    final org = await demoOrganizationId();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final email = 'zztest.$stamp@demo.local';
    final temp = 'TempPass$stamp!';
    final r = await _dio.post<Map<String, dynamic>>('/admin/organizations/$org/members', data: {
      'email': email,
      'name': 'ZZTEST_$stamp',
      'password': temp,
      'roles': roles,
      'device_access': 'ALL',
    });
    final id = (r.data!['user_id'] ?? r.data!['id']) as String;
    return TestUser(id: id, email: email, temporaryPassword: temp);
  }

  /// Creates a member with SELECTED device access to just [deviceIds] in the given organization, for tests of the
  /// limited view. The account gets a temporary password and a ZZTEST_ name, and is switched off afterwards.
  Future<TestUser> createMemberWithDevices({required String organizationId, required List<String> roles, required List<String> deviceIds}) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final email = 'zztest.$stamp@demo.local';
    final temp = 'TempPass$stamp!';
    final r = await _dio.post<Map<String, dynamic>>('/admin/organizations/$organizationId/members', data: {
      'email': email,
      'name': 'ZZTEST_$stamp',
      'password': temp,
      'roles': roles,
      'device_access': 'SELECTED',
      'devices': deviceIds,
    });
    final id = (r.data!['user_id'] ?? r.data!['id']) as String;
    return TestUser(id: id, email: email, temporaryPassword: temp);
  }

  /// Switches the account off (records are never deleted).
  Future<void> disable(TestUser user) async {
    try {
      await _dio.patch<void>('/admin/users/${user.id}', data: {'status': 'DISABLED'});
    } on DioException catch (_) {}
  }
}
