// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/pagination/paged_loader.dart';
import '../../../core/utilities/date_range.dart';
import '../data/health_repository.dart';
import '../domain/health_models.dart';

class HealthState {
  const HealthState({this.q, this.status, this.paged = const PagedState<DeviceHealth>(), this.summary});
  final String? q, status;
  final PagedState<DeviceHealth> paged;
  final HealthSummary? summary;

  HealthState copyWith({String? q, String? status, bool clearQ = false, bool clearStatus = false, PagedState<DeviceHealth>? paged, HealthSummary? summary}) => HealthState(
        q: clearQ ? null : (q ?? this.q),
        status: clearStatus ? null : (status ?? this.status),
        paged: paged ?? this.paged,
        summary: summary ?? this.summary,
      );
}

/// Device health, by page, with the summary of the same view. Filters go to the server.
class HealthController extends Notifier<HealthState> {
  int _gen = 0;
  static const pageSize = 20;

  @override
  HealthState build() {
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _gen++;
        state = const HealthState();
      }
    });
    return const HealthState();
  }

  Future<void> reload() => _load(first: true);
  Future<void> next() => _load(first: false);

  void setFilters({String? q, String? status, bool clearQ = false, bool clearStatus = false}) {
    final n = state.copyWith(q: q, status: status, clearQ: clearQ, clearStatus: clearStatus);
    if (n.q == state.q && n.status == state.status) return;
    state = n;
    reload();
  }

  Future<void> _load({required bool first}) async {
    final p = state.paged;
    if (!first && (p.loading || !p.hasMore)) return;
    final gen = first ? ++_gen : _gen;
    state = state.copyWith(paged: p.copyWith(loading: true, clearError: true));
    try {
      final r = await ref.read(healthRepositoryProvider).devices(q: state.q, status: state.status, page: first ? 1 : p.page + 1, pageSize: pageSize);
      if (gen != _gen) return;
      state = state.copyWith(
        summary: r.summary,
        paged: PagedState<DeviceHealth>(items: first ? r.page.items : [...state.paged.items, ...r.page.items], page: r.page.page, total: r.page.total, hasMore: r.page.hasMore, lastUpdated: DateTime.now()),
      );
    } on ApiError catch (e) {
      if (gen != _gen) return;
      state = state.copyWith(paged: state.paged.copyWith(loading: false, error: e));
    }
  }
}

final healthProvider = NotifierProvider<HealthController, HealthState>(HealthController.new);

class LogsState {
  const LogsState({this.items = const [], this.cursor, this.hasMore = true, this.loading = false, this.error, this.loaded = false, this.range, this.lastUpdated});
  final List<LogEntry> items;
  final String? cursor;
  final bool hasMore, loading, loaded;
  final ApiError? error;
  final DateRange? range;
  final DateTime? lastUpdated;

  LogsState copyWith({List<LogEntry>? items, String? cursor, bool? hasMore, bool? loading, ApiError? error, bool clearError = false, bool? loaded, DateRange? range, bool clearRange = false, DateTime? lastUpdated}) => LogsState(
        items: items ?? this.items,
        cursor: cursor ?? this.cursor,
        hasMore: hasMore ?? this.hasMore,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        loaded: loaded ?? this.loaded,
        range: clearRange ? null : (range ?? this.range),
        lastUpdated: lastUpdated ?? this.lastUpdated,
      );
}

/// The operational log, newest first, read by cursor.
class LogsController extends Notifier<LogsState> {
  int _gen = 0;
  Duration orgOffset = Duration.zero;

  @override
  LogsState build() {
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _gen++;
        state = const LogsState();
      }
    });
    return const LogsState();
  }

  Future<void> reload() => _load(more: false);
  Future<void> more() => _load(more: true);

  void setRange(DateRange? r) {
    state = r == null ? state.copyWith(clearRange: true) : state.copyWith(range: r);
    reload();
  }

  Future<void> _load({required bool more}) async {
    final cur = state;
    if (more && (cur.loading || !cur.hasMore)) return;
    final gen = more ? _gen : ++_gen;
    state = cur.copyWith(loading: true, clearError: true);
    try {
      final page = await ref.read(healthRepositoryProvider).logs(range: state.range, orgOffset: orgOffset, cursor: more ? cur.cursor : null);
      if (gen != _gen) return;
      state = state.copyWith(items: more ? [...state.items, ...page.items] : page.items, cursor: page.nextCursor, hasMore: page.hasMore, loading: false, loaded: true, lastUpdated: DateTime.now());
    } on ApiError catch (e) {
      if (gen != _gen) return;
      state = state.copyWith(loading: false, error: e);
    }
  }
}

final logsProvider = NotifierProvider<LogsController, LogsState>(LogsController.new);

/// Whether the health and log pages load by themselves. Tests that are not about them turn it off.
final healthAutoLoadProvider = Provider<bool>((ref) => true);
