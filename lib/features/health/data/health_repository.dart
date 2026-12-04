// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/pagination/page.dart';
import '../../../core/utilities/date_range.dart';
import '../../../infrastructure/api/api_client.dart';
import '../domain/health_models.dart';

/// The health list answers a page envelope plus a summary of the same view; both are kept.
class HealthPage {
  const HealthPage({required this.page, required this.summary});
  final PageResult<DeviceHealth> page;
  final HealthSummary summary;
}

class HealthRepository {
  HealthRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// `GET /org/health/devices`. Always sends page and page_size; the answer carries the page envelope and a summary.
  Future<HealthPage> devices({String? q, String? status, required int page, required int pageSize}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/health/devices', queryParameters: {
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (status != null) 'status': status,
          'page': page,
          'page_size': pageSize,
        });
        final data = r.data!;
        return HealthPage(
          page: PageResult.parse(data, DeviceHealth.fromJson),
          summary: HealthSummary.fromJson({
            if (data['summary'] is Map) ...(data['summary'] as Map).cast<String, dynamic>(),
            // The scope is a top-level field of the response; a limited user's summary has no scope of its own.
            'scope': data['scope'] ?? (data['summary'] is Map ? (data['summary'] as Map)['scope'] : null) ?? 'ORGANIZATION',
          }),
        );
      });

  /// `GET /org/health/summary`: the organization status with a status per device.
  Future<HealthSummary> summary() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/health/summary');
        return HealthSummary.fromJson(r.data!);
      });

  /// `GET /org/logs` by cursor, newest first. [range] needs a UTC offset (the API refuses bare dates).
  Future<CursorPage<LogEntry>> logs({String? deviceId, DateRange? range, Duration orgOffset = Duration.zero, String? cursor, int limit = 50}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/logs', queryParameters: {
          'limit': limit,
          if (deviceId != null) 'device_id': deviceId,
          if (range != null) ...range.toQuery(orgOffset),
          if (cursor != null) 'cursor': cursor,
        });
        return CursorPage.parse(r.data!, LogEntry.fromJson);
      });
}

final healthRepositoryProvider = Provider<HealthRepository>((ref) => HealthRepository(ref.watch(dioProvider)));
