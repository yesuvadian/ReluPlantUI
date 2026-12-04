// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../data/dashboard_repository.dart';
import '../domain/org_summary.dart';

class DashboardState {
  const DashboardState({this.filters = const DashboardFilters(), this.summary, this.loading = false, this.error, this.lastUpdated});

  final DashboardFilters filters;
  final OrgSummary? summary;
  final bool loading;
  final ApiError? error;
  final DateTime? lastUpdated;

  DashboardState copyWith({DashboardFilters? filters, OrgSummary? summary, bool? loading, ApiError? error, bool clearError = false, DateTime? lastUpdated}) => DashboardState(
        filters: filters ?? this.filters,
        summary: summary ?? this.summary,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        lastUpdated: lastUpdated ?? this.lastUpdated,
      );
}

/// Loads the summary, refreshes it every minute while visible, and discards answers made stale by a filter change.
class DashboardController extends Notifier<DashboardState> {
  int _generation = 0;
  Timer? _poll;
  bool _visible = false;

  /// The dashboard summary refreshes every 60 s while the page is visible (section 9).
  static const pollEvery = Duration(seconds: 60);
  Duration pollInterval = pollEvery;

  @override
  DashboardState build() {
    ref.onDispose(() => _poll?.cancel());
    // A new user must never see the previous user's figures.
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _poll?.cancel();
        _generation++;
        state = const DashboardState();
      }
    });
    return const DashboardState();
  }

  /// The organization's UTC offset, so day buckets match what the user sees. The API reports the zone name; the
  /// offset it implies is applied by the repository caller.
  Duration orgOffset = Duration.zero;

  Future<void> load() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final s = await ref.read(dashboardRepositoryProvider).summary(state.filters, orgOffset: orgOffset);
      if (gen != _generation) return; // a newer request was started: this answer is stale
      state = state.copyWith(summary: s, loading: false, lastUpdated: DateTime.now());
    } on ApiError catch (e) {
      if (gen != _generation) return;
      // Keep the last figures; the page shows them as stale next to the error.
      state = state.copyWith(loading: false, error: e);
    }
  }

  void setFilters(DashboardFilters f) {
    if (f == state.filters) return;
    state = state.copyWith(filters: f);
    unawaited(load());
  }

  /// The page is on screen: load, and poll until it is hidden. Polling never overlaps a running load.
  void show() {
    _visible = true;
    unawaited(load());
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) {
      if (_visible && !state.loading) unawaited(load());
    });
  }

  /// The page left the screen or the app went to the background: stop polling.
  void hide() {
    _visible = false;
    _poll?.cancel();
    _poll = null;
  }
}

/// Whether the dashboard page starts loading and polling by itself. Tests that are not about the dashboard turn it
/// off, so landing on it leaves no request and no timer behind.
final dashboardAutoLoadProvider = Provider<bool>((ref) => true);

final dashboardProvider = NotifierProvider<DashboardController, DashboardState>(DashboardController.new);
