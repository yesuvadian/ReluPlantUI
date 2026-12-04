// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/pagination/page.dart';
import '../../../core/utilities/date_range.dart';
import '../../../infrastructure/api/api_client.dart';
import '../domain/alert_models.dart';

/// List filters. They go to the server; the app never filters locally.
class AlertFilters {
  const AlertFilters({this.q, this.status, this.severity, this.acknowledged, this.critical, this.deviceId, this.range});
  final String? q, status, severity, deviceId;
  final bool? acknowledged, critical;
  final DateRange? range;

  AlertFilters copyWith({String? q, String? status, String? severity, bool? acknowledged, bool? critical, String? deviceId, DateRange? range, bool clearQ = false, bool clearStatus = false, bool clearSeverity = false, bool clearAcknowledged = false, bool clearCritical = false, bool clearRange = false}) => AlertFilters(
        q: clearQ ? null : (q ?? this.q),
        status: clearStatus ? null : (status ?? this.status),
        severity: clearSeverity ? null : (severity ?? this.severity),
        acknowledged: clearAcknowledged ? null : (acknowledged ?? this.acknowledged),
        critical: clearCritical ? null : (critical ?? this.critical),
        deviceId: deviceId ?? this.deviceId,
        range: clearRange ? null : (range ?? this.range),
      );

  /// The API calls the dates `opened_from` and `opened_to`, with a UTC offset.
  Map<String, dynamic> toQuery(Duration orgOffset) => {
        if (q != null && q!.trim().isNotEmpty) 'q': q!.trim(),
        if (status != null) 'status': status,
        if (severity != null) 'severity': severity,
        if (acknowledged != null) 'acknowledged': acknowledged,
        if (critical != null) 'critical': critical,
        if (deviceId != null) 'device_id': deviceId,
        if (range != null) 'opened_from': range!.toQuery(orgOffset)['from'],
        if (range != null) 'opened_to': range!.toQuery(orgOffset)['to'],
      };

  @override
  bool operator ==(Object other) => other is AlertFilters && other.q == q && other.status == status && other.severity == severity && other.acknowledged == acknowledged && other.critical == critical && other.deviceId == deviceId && other.range == range;

  @override
  int get hashCode => Object.hash(q, status, severity, acknowledged, critical, deviceId, range);
}

class AlertsRepository {
  AlertsRepository(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Future<PageResult<OrgAlert>> list(AlertFilters filters, {required int page, required int pageSize, Duration orgOffset = Duration.zero}) => _call(() async {
        final r = await _dio.get<dynamic>('/org/alerts', queryParameters: {...filters.toQuery(orgOffset), 'page': page, 'page_size': pageSize});
        return PageResult.parse(r.data, OrgAlert.fromJson);
      });

  /// Marks an active alert as seen. The API answers the updated alert; it refuses a second acknowledgement with
  /// ALERT_ALREADY_ACKNOWLEDGED and an ended alert with ALERT_NOT_ACTIVE.
  Future<OrgAlert> acknowledge(String id) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/org/alerts/$id/acknowledge');
        return OrgAlert.fromJson(r.data!);
      });

  /// Closes an active non-critical alert with a reason. A critical alert answers CRITICAL_DISPOSITION_APPROVAL_REQUIRED.
  Future<OrgAlert> resolve(String id, {required String reason}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/org/alerts/$id/resolve', data: {'reason': reason});
        return OrgAlert.fromJson(r.data!);
      });
}

final alertsRepositoryProvider = Provider<AlertsRepository>((ref) => AlertsRepository(ref.watch(dioProvider)));
