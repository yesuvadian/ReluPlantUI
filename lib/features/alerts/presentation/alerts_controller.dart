// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/pagination/paged_loader.dart';
import '../../notifications/domain/inbox_models.dart';
import '../../notifications/presentation/inbox_controller.dart';
import '../data/alerts_repository.dart';
import '../domain/alert_models.dart';

class AlertsState {
  const AlertsState({this.filters = const AlertFilters(), this.paged = const PagedState<OrgAlert>(), this.pending = const {}, this.orgOffset = Duration.zero});
  final AlertFilters filters;
  final PagedState<OrgAlert> paged;

  /// Alert ids with an acknowledge or resolve request running: their buttons show a pending state.
  final Set<String> pending;
  final Duration orgOffset;

  AlertsState copyWith({AlertFilters? filters, PagedState<OrgAlert>? paged, Set<String>? pending}) => AlertsState(filters: filters ?? this.filters, paged: paged ?? this.paged, pending: pending ?? this.pending, orgOffset: orgOffset);
}

/// The alerts list. REST is the source of truth: socket frames say when to look again (or update a visible row), and
/// a reconnect re-reads. Acknowledge and resolve show a pending state, cannot be sent twice, and change the row only
/// after the backend confirms.
class AlertsController extends Notifier<AlertsState> {
  int _gen = 0;
  static const pageSize = 20;
  StreamSubscription<dynamic>? _frames;

  @override
  AlertsState build() {
    ref.onDispose(() => _frames?.cancel());
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _gen++;
        state = const AlertsState();
      }
    });
    // Alert state frames from the inbox socket update the list without a full reload.
    ref.listen<List<AlertEvent>>(inboxProvider.select((s) => s.alertEvents), (prev, next) {
      final before = prev?.length ?? 0;
      if (next.length > before) _applyFrames(next.take(next.length - before).toList());
    });
    return const AlertsState();
  }

  Future<void> reload() => _load(first: true);
  Future<void> next() => _load(first: false);

  void setFilters(AlertFilters f) {
    if (f == state.filters) return;
    state = state.copyWith(filters: f);
    reload();
  }

  Future<void> _load({required bool first}) async {
    final p = state.paged;
    if (!first && (p.loading || !p.hasMore)) return;
    final gen = first ? ++_gen : _gen;
    state = state.copyWith(paged: p.copyWith(loading: true, clearError: true));
    try {
      final r = await ref.read(alertsRepositoryProvider).list(state.filters, page: first ? 1 : p.page + 1, pageSize: pageSize, orgOffset: state.orgOffset);
      if (gen != _gen) return;
      state = state.copyWith(paged: PagedState<OrgAlert>(items: first ? r.items : [...state.paged.items, ...r.items], page: r.page, total: r.total, hasMore: r.hasMore, lastUpdated: DateTime.now()));
    } on ApiError catch (e) {
      if (gen != _gen) return;
      state = state.copyWith(paged: state.paged.copyWith(loading: false, error: e));
    }
  }

  /// A socket frame for an alert the list shows updates that row; any other change re-reads the list, because the
  /// frame says what happened but REST decides what the list contains under the current filters.
  void _applyFrames(List<AlertEvent> frames) {
    var reload = false;
    for (final f in frames) {
      final known = state.paged.items.any((a) => a.id == f.alertId);
      if (!known) {
        if (f.event == 'OPENED' || f.event == 'ESCALATED') reload = true;
        continue;
      }
      reload = true; // a row the user is looking at changed: take the server's version
    }
    if (reload && state.paged.lastUpdated != null) unawaited(this.reload());
  }

  /// Acknowledges an alert. Returns the error, or null on success. The row changes only after the server confirms.
  Future<ApiError?> acknowledge(String id) => _act(id, () => ref.read(alertsRepositoryProvider).acknowledge(id));

  /// Resolves an alert with a reason (required, 1 or more characters after trimming).
  Future<ApiError?> resolve(String id, String reason) {
    final r = reason.trim();
    if (r.isEmpty) return Future.value(const ApiError(status: 422, code: 'REASON_REQUIRED', message: 'REASON_REQUIRED'));
    return _act(id, () => ref.read(alertsRepositoryProvider).resolve(id, reason: r));
  }

  Future<ApiError?> _act(String id, Future<OrgAlert> Function() call) async {
    if (state.pending.contains(id)) return null; // already running: never send twice
    state = state.copyWith(pending: {...state.pending, id});
    try {
      final updated = await call();
      final items = [for (final a in state.paged.items) a.id == id ? updated : a];
      state = state.copyWith(paged: state.paged.copyWith(items: items));
      // The inbox also tracks this alert's notifications; reading it again keeps the critical banner honest.
      unawaited(ref.read(inboxProvider.notifier).refresh());
      return null;
    } on ApiError catch (e) {
      // ALERT_ALREADY_ACKNOWLEDGED and ALERT_NOT_ACTIVE mean someone else got there first: take the server's version.
      if (e.code == 'ALERT_ALREADY_ACKNOWLEDGED' || e.code == 'ALERT_NOT_ACTIVE') unawaited(reload());
      return e;
    } finally {
      state = state.copyWith(pending: {...state.pending}..remove(id));
    }
  }
}

final alertsProvider = NotifierProvider<AlertsController, AlertsState>(AlertsController.new);

/// Whether the alerts page loads by itself. Tests that are not about alerts turn it off.
final alertsAutoLoadProvider = Provider<bool>((ref) => true);
