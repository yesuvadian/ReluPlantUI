// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/date_range.dart';
import '../../../infrastructure/api/api_client.dart';
import '../domain/org_summary.dart';

/// The dashboard filters. Null means "no filter".
class DashboardFilters {
  const DashboardFilters({this.siteId, this.deviceType, this.deviceId, this.range});

  final String? siteId;
  final String? deviceType;
  final String? deviceId;

  /// Null means the backend default: the last 7 days.
  final DateRange? range;

  DashboardFilters copyWith({String? siteId, String? deviceType, String? deviceId, DateRange? range, bool clearSite = false, bool clearType = false, bool clearDevice = false}) => DashboardFilters(
        siteId: clearSite ? null : (siteId ?? this.siteId),
        deviceType: clearType ? null : (deviceType ?? this.deviceType),
        deviceId: clearDevice ? null : (deviceId ?? this.deviceId),
        range: range ?? this.range,
      );

  /// Query parameters. Filters are always sent to the server: the app never filters locally.
  Map<String, dynamic> toQuery(Duration orgOffset) => {
        if (siteId != null) 'site_id': siteId,
        if (deviceType != null) 'device_type': deviceType,
        if (deviceId != null) 'device_id': deviceId,
        if (range != null) ...range!.toQuery(orgOffset),
      };

  @override
  bool operator ==(Object other) => other is DashboardFilters && other.siteId == siteId && other.deviceType == deviceType && other.deviceId == deviceId && other.range == range;

  @override
  int get hashCode => Object.hash(siteId, deviceType, deviceId, range);
}

class DashboardRepository {
  DashboardRepository(this._dio);

  final Dio _dio;

  /// `GET /org/dashboard/summary`: everything the dashboard shows, in one call.
  Future<OrgSummary> summary(DashboardFilters filters, {Duration orgOffset = Duration.zero}) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('/org/dashboard/summary', queryParameters: filters.toQuery(orgOffset));
      final data = r.data;
      if (data == null) throw const ApiError(status: 502, code: 'INVALID_RESPONSE', message: 'The server sent an unexpected answer.');
      try {
        return OrgSummary.fromJson(data);
      } on ApiError {
        rethrow;
      } catch (_) {
        throw const ApiError(status: 502, code: 'INVALID_RESPONSE', message: 'The server sent an unexpected answer.');
      }
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) => DashboardRepository(ref.watch(dioProvider)));
