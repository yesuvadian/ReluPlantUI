// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/pagination/paged_loader.dart';
import '../data/equipment_repository.dart';
import '../domain/equipment_models.dart';

/// The equipment list: server-side filters and pages (20 per page). Changing a filter starts again from page 1.
class EquipmentListState {
  const EquipmentListState({this.filters = const EquipmentFilters(), this.paged = const PagedState<EquipmentRow>()});
  final EquipmentFilters filters;
  final PagedState<EquipmentRow> paged;
  EquipmentListState copyWith({EquipmentFilters? filters, PagedState<EquipmentRow>? paged}) => EquipmentListState(filters: filters ?? this.filters, paged: paged ?? this.paged);
}

class EquipmentListController extends Notifier<EquipmentListState> {
  int _gen = 0;
  static const pageSize = 20;

  @override
  EquipmentListState build() {
    // A new user must never see the previous user's equipment.
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, now) {
      if (!now) {
        _gen++;
        state = const EquipmentListState();
      }
    });
    return const EquipmentListState();
  }

  Future<void> reload() => _load(first: true);
  Future<void> next() => _load(first: false);

  void setFilters(EquipmentFilters f) {
    if (f == state.filters) return;
    state = EquipmentListState(filters: f, paged: state.paged);
    reload();
  }

  Future<void> _load({required bool first}) async {
    final p = state.paged;
    if (!first && (p.loading || !p.hasMore)) return;
    final gen = first ? ++_gen : _gen;
    state = state.copyWith(paged: p.copyWith(loading: true, clearError: true));
    try {
      final page = first ? 1 : p.page + 1;
      final r = await ref.read(equipmentRepositoryProvider).list(state.filters, page: page, pageSize: pageSize);
      if (gen != _gen) return; // filters changed meanwhile: this answer is stale
      state = state.copyWith(
        paged: PagedState<EquipmentRow>(
          items: first ? r.items : [...state.paged.items, ...r.items],
          page: r.page,
          total: r.total,
          hasMore: r.hasMore,
          lastUpdated: DateTime.now(),
        ),
      );
    } on ApiError catch (e) {
      if (gen != _gen) return;
      // Keep the rows on screen; the page marks them stale next to the error.
      state = state.copyWith(paged: state.paged.copyWith(loading: false, error: e));
    }
  }
}

final equipmentListProvider = NotifierProvider<EquipmentListController, EquipmentListState>(EquipmentListController.new);
