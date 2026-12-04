// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:relu_plant/core/pagination/page.dart';
import 'package:relu_plant/core/pagination/paged_loader.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/design_system/components/status_badge.dart';
import 'package:relu_plant/design_system/feedback/state_views.dart';
import 'package:relu_plant/design_system/forms/filter_bar.dart';
import 'package:relu_plant/design_system/tables/data_table_view.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/files/csv_export.dart';
import 'package:relu_plant/infrastructure/files/file_saver_service.dart';

/// A test-only screen: the shared components wired to the real alerts list and CSV export. It exists so C04 can
/// be proven end to end before F11 builds the real Alerts screen.
class AlertRow {
  const AlertRow(this.id, this.device, this.severity, this.state);
  final String id, device, severity, state;
  static AlertRow fromJson(Map<String, dynamic> j) => AlertRow(
        '${j['id'] ?? j['alert_id']}',
        '${j['device'] ?? j['device_name'] ?? ''}',
        '${j['severity'] ?? ''}',
        '${j['status'] ?? j['state'] ?? ''}',
      );
}

class AlertsProbeScreen extends ConsumerStatefulWidget {
  const AlertsProbeScreen({super.key, this.pageSize = 3});
  final int pageSize;

  @override
  ConsumerState<AlertsProbeScreen> createState() => _State();
}

class _State extends ConsumerState<AlertsProbeScreen> {
  DateRange range = DateRange.lastDays(7);
  String? lastExport;
  ApiError? exportError;
  bool exporting = false;
  late final NotifierProvider<PagedLoader<AlertRow>, PagedState<AlertRow>> provider;

  @override
  void initState() {
    super.initState();
    provider = NotifierProvider<PagedLoader<AlertRow>, PagedState<AlertRow>>(() => PagedLoader<AlertRow>(
          pageSize: widget.pageSize,
          pageFetcher: (page, size) async {
            try {
              final r = await ref.read(dioProvider).get<dynamic>('/org/alerts', queryParameters: {'page': page, 'page_size': size});
              return PageResult.parse(r.data, AlertRow.fromJson);
            } on DioException catch (e) {
              throw ApiError.fromDio(e); // the loader works with typed errors only
            }
          },
        ));
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(provider.notifier).reload());
  }

  Future<void> _export() async {
    setState(() {
      exporting = true;
      exportError = null;
    });
    try {
      final file = await ref.read(exportServiceProvider).downloadCsv('/org/reports/alerts', query: range.toQuery(const Duration(hours: 5, minutes: 30)));
      lastExport = await ref.read(fileSaverProvider).save(file);
    } on ApiError catch (e) {
      exportError = e;
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(provider);
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilterBar(
            range: range,
            onRange: (r) => setState(() => range = r),
            onRefresh: () => ref.read(provider.notifier).reload(),
            onExport: _export,
            exporting: exporting,
          ),
          const SizedBox(height: 8),
          if (s.error != null && s.items.isNotEmpty) StaleBanner(lastUpdated: s.lastUpdated, offline: s.error!.isNetwork, onRetry: () => ref.read(provider.notifier).reload()),
          if (lastExport != null) Text('Saved: $lastExport', key: const Key('export-result')),
          if (exportError != null) Text(exportError!.userMessage, key: const Key('export-error')),
          Expanded(
            child: AsyncStateView<List<AlertRow>>(
              loading: s.loading && s.items.isEmpty,
              error: s.items.isEmpty ? s.error : null,
              data: s.lastUpdated == null ? null : s.items,
              isEmpty: (d) => d.isEmpty,
              emptyTitle: 'No alerts',
              onRetry: () => ref.read(provider.notifier).reload(),
              builder: (context, rows) => PagedTable<AlertRow>(
                columns: [
                  ColumnSpec(label: 'Equipment', cell: (c, r) => Text(r.device)),
                  ColumnSpec(label: 'Severity', cell: (c, r) => StatusBadge.severity(c, r.severity)),
                  ColumnSpec(label: 'Status', cell: (c, r) => StatusBadge.alertState(c, r.state)),
                ],
                rows: rows,
                total: s.total,
                page: s.page,
                pageSize: widget.pageSize,
                hasMore: s.hasMore,
                loading: s.loading,
                onNext: () => ref.read(provider.notifier).loadMore(),
                mobileTitle: (c, r) => Text(r.device),
                mobileTrailing: (c, r) => StatusBadge.severity(c, r.severity, compact: true),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
