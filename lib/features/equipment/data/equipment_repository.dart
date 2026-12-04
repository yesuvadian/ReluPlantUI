// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/pagination/page.dart';
import '../../../core/utilities/date_range.dart';
import '../../../infrastructure/api/api_client.dart';
import '../domain/equipment_models.dart';

/// List filters. They go to the server: the app never filters the list locally, because it only holds one page.
class EquipmentFilters {
  const EquipmentFilters({this.q, this.health, this.status, this.deviceType});
  final String? q, health, status, deviceType;

  EquipmentFilters copyWith({String? q, String? health, String? status, String? deviceType, bool clearQ = false, bool clearHealth = false, bool clearStatus = false, bool clearType = false}) => EquipmentFilters(
        q: clearQ ? null : (q ?? this.q),
        health: clearHealth ? null : (health ?? this.health),
        status: clearStatus ? null : (status ?? this.status),
        deviceType: clearType ? null : (deviceType ?? this.deviceType),
      );

  Map<String, dynamic> toQuery() => {
        if (q != null && q!.trim().isNotEmpty) 'q': q!.trim(),
        if (health != null) 'health': health,
        if (status != null) 'status': status,
        if (deviceType != null) 'device_type': deviceType,
      };

  @override
  bool operator ==(Object other) => other is EquipmentFilters && other.q == q && other.health == health && other.status == status && other.deviceType == deviceType;

  @override
  int get hashCode => Object.hash(q, health, status, deviceType);
}

class EquipmentRepository {
  EquipmentRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// Always sends page and page_size so the endpoint answers the page envelope (without them it answers a plain list).
  Future<PageResult<EquipmentRow>> list(EquipmentFilters filters, {required int page, required int pageSize}) => _call(() async {
        final r = await _dio.get<dynamic>('/org/devices', queryParameters: {...filters.toQuery(), 'page': page, 'page_size': pageSize});
        return PageResult.parse(r.data, EquipmentRow.fromJson);
      });

  Future<EquipmentDetail> detail(String id) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/devices/$id');
        return EquipmentDetail.fromJson(r.data!);
      });

  /// Min, average and max per bucket for every numeric field. [range] must be at most 31 days for hourly buckets.
  Future<TelemetryTrend> trend(String id, DateRange range, {required Duration orgOffset, String bucket = 'hour'}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/reports/telemetry', queryParameters: {'device_id': id, 'bucket': bucket, ...range.toQuery(orgOffset)});
        return TelemetryTrend.fromJson(r.data!);
      });

  /// Accepted packets, newest first, by cursor.
  Future<CursorPage<HistoryEntry>> history(String id, {String? cursor, int limit = 25}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/devices/$id/history', queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor});
        return CursorPage.parse(r.data!, HistoryEntry.fromJson);
      });

  Future<CursorPage<HealthEvent>> healthEvents(String id, {String? cursor, int limit = 25}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/org/devices/$id/health-events', queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor});
        return CursorPage.parse(r.data!, HealthEvent.fromJson);
      });
}

final equipmentRepositoryProvider = Provider<EquipmentRepository>((ref) => EquipmentRepository(ref.watch(dioProvider)));
