// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/utilities/date_range.dart';
import '../data/equipment_repository.dart';
import '../domain/equipment_models.dart';

class EquipmentDetailState {
  const EquipmentDetailState({this.history = const CursorList<HistoryEntry>(), this.events = const CursorList<HealthEvent>(), this.detail, this.loading = false, this.error, this.lastUpdated, this.trend, this.trendError, this.trendLoading = false, this.trendRange});
  final CursorList<HistoryEntry> history;
  final CursorList<HealthEvent> events;
  final EquipmentDetail? detail;
  final bool loading;
  final ApiError? error;
  final DateTime? lastUpdated;
  final TelemetryTrend? trend;
  final ApiError? trendError;
  final bool trendLoading;
  final DateRange? trendRange;

  /// A 404 means the device is not available to this user (never revealed): not an error to retry.
  bool get notAvailable => error?.isNotAvailable == true && detail == null;

  EquipmentDetailState copyWith({CursorList<HistoryEntry>? history, CursorList<HealthEvent>? events, EquipmentDetail? detail, bool? loading, ApiError? error, bool clearError = false, DateTime? lastUpdated, TelemetryTrend? trend, ApiError? trendError, bool clearTrendError = false, bool? trendLoading, DateRange? trendRange}) => EquipmentDetailState(
        history: history ?? this.history,
        events: events ?? this.events,
        detail: detail ?? this.detail,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        lastUpdated: lastUpdated ?? this.lastUpdated,
        trend: trend ?? this.trend,
        trendError: clearTrendError ? null : (trendError ?? this.trendError),
        trendLoading: trendLoading ?? this.trendLoading,
        trendRange: trendRange ?? this.trendRange,
      );
}

/// A list read by cursor: the rows so far, whether more exist, and whether a read is running or failed.
class CursorList<T> {
  const CursorList({this.items = const [], this.cursor, this.hasMore = true, this.loading = false, this.error, this.loaded = false});
  final List<T> items;
  final String? cursor;
  final bool hasMore, loading, loaded;
  final ApiError? error;

  CursorList<T> copyWith({List<T>? items, String? cursor, bool? hasMore, bool? loading, ApiError? error, bool clearError = false, bool? loaded}) => CursorList<T>(
        items: items ?? this.items,
        cursor: cursor ?? this.cursor,
        hasMore: hasMore ?? this.hasMore,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        loaded: loaded ?? this.loaded,
      );
}

/// One device. Live values are polled while the page is visible (every 30 s by default, the device's reporting
/// interval); polling pauses when hidden, never overlaps, and stops on sign-out.
class EquipmentDetailController extends FamilyNotifier<EquipmentDetailState, String> {
  Timer? _poll;
  int _gen = 0, _trendGen = 0;
  bool _visible = false;
  Duration pollInterval = const Duration(seconds: 30);

  /// The organization's UTC offset for day and hour buckets.
  Duration orgOffset = Duration.zero;

  @override
  EquipmentDetailState build(String id) {
    ref.onDispose(() => _poll?.cancel());
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _poll?.cancel();
        _gen++;
        _trendGen++;
        _historyGen++;
        _eventsGen++;
        state = const EquipmentDetailState();
      }
    });
    return const EquipmentDetailState();
  }

  Future<void> load() async {
    final gen = ++_gen;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final d = await ref.read(equipmentRepositoryProvider).detail(arg);
      if (gen != _gen) return;
      state = state.copyWith(detail: d, loading: false, lastUpdated: DateTime.now());
    } on ApiError catch (e) {
      if (gen != _gen) return;
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> loadTrend(DateRange range) async {
    final gen = ++_trendGen;
    state = state.copyWith(trendLoading: true, clearTrendError: true, trendRange: range);
    try {
      // Hourly buckets are limited to 31 days by the API; longer periods use daily buckets.
      final bucket = range.length.inDays > ReportLimits.telemetryHourly ? 'day' : 'hour';
      final t = await ref.read(equipmentRepositoryProvider).trend(arg, range, orgOffset: orgOffset, bucket: bucket);
      if (gen != _trendGen) return;
      state = state.copyWith(trend: t, trendLoading: false);
    } on ApiError catch (e) {
      if (gen != _trendGen) return;
      state = state.copyWith(trendLoading: false, trendError: e);
    }
  }

  int _historyGen = 0, _eventsGen = 0;

  /// Accepted packets, newest first. [more] appends the next cursor page; otherwise it starts again.
  Future<void> loadHistory({bool more = false}) async {
    final cur = state.history;
    if (more && (cur.loading || !cur.hasMore)) return;
    final gen = more ? _historyGen : ++_historyGen;
    state = state.copyWith(history: (more ? cur : const CursorList<HistoryEntry>()).copyWith(loading: true, clearError: true));
    try {
      final page = await ref.read(equipmentRepositoryProvider).history(arg, cursor: more ? cur.cursor : null);
      if (gen != _historyGen) return;
      final base = more ? state.history.items : const <HistoryEntry>[];
      state = state.copyWith(history: CursorList<HistoryEntry>(items: [...base, ...page.items], cursor: page.nextCursor, hasMore: page.hasMore, loaded: true));
    } on ApiError catch (e) {
      if (gen != _historyGen) return;
      state = state.copyWith(history: state.history.copyWith(loading: false, error: e));
    }
  }

  /// Health transitions (for example Healthy to Offline), newest first.
  Future<void> loadEvents({bool more = false}) async {
    final cur = state.events;
    if (more && (cur.loading || !cur.hasMore)) return;
    final gen = more ? _eventsGen : ++_eventsGen;
    state = state.copyWith(events: (more ? cur : const CursorList<HealthEvent>()).copyWith(loading: true, clearError: true));
    try {
      final page = await ref.read(equipmentRepositoryProvider).healthEvents(arg, cursor: more ? cur.cursor : null);
      if (gen != _eventsGen) return;
      final base = more ? state.events.items : const <HealthEvent>[];
      state = state.copyWith(events: CursorList<HealthEvent>(items: [...base, ...page.items], cursor: page.nextCursor, hasMore: page.hasMore, loaded: true));
    } on ApiError catch (e) {
      if (gen != _eventsGen) return;
      state = state.copyWith(events: state.events.copyWith(loading: false, error: e));
    }
  }

  void show() {
    _visible = true;
    unawaited(load());
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) {
      if (_visible && !state.loading) unawaited(load());
    });
  }

  void hide() {
    _visible = false;
    _poll?.cancel();
    _poll = null;
  }
}

final equipmentDetailProvider = NotifierProvider.family<EquipmentDetailController, EquipmentDetailState, String>(EquipmentDetailController.new);

/// Whether pages load and poll by themselves. Tests that are not about equipment turn it off.
final equipmentAutoLoadProvider = Provider<bool>((ref) => true);
