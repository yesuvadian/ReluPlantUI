// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../infrastructure/api/api_client.dart';
import '../domain/inbox_models.dart';

/// The inbox over REST. REST is the source of truth: the socket only says when to look again.
/// Super Admins use `/admin/inbox`, organization users `/inbox` (same shapes).
class InboxRepository {
  InboxRepository(this._dio, {required this.platform});

  final Dio _dio;
  final bool platform;

  String get _base => platform ? '/admin/inbox' : '/inbox';

  Future<List<InboxItem>> list({bool unreadOnly = false, int limit = 50}) async {
    try {
      final r = await _dio.get<dynamic>(_base, queryParameters: {'unread_only': unreadOnly, 'limit': limit});
      final data = r.data;
      final items = data is List ? data : (data as Map)['items'] as List;
      return [for (final e in items) InboxItem.fromJson(e as Map<String, dynamic>)];
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Future<int> unreadCount() async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('$_base/unread-count');
      return (r.data?['unread'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Future<InboxItem> markRead(String deliveryId) => _mark(deliveryId, 'read');

  /// Succeeds only after the backend confirms; the returned item carries the server's timestamps.
  Future<InboxItem> acknowledge(String deliveryId) => _mark(deliveryId, 'acknowledge');

  Future<InboxItem> _mark(String id, String action) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('$_base/$id/$action');
      return InboxItem.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}

final inboxRepositoryProvider = Provider<InboxRepository>((ref) {
  final platform = ref.watch(sessionProvider.select((s) => s.isPlatform));
  return InboxRepository(ref.watch(dioProvider), platform: platform);
});
