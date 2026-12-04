// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/api_error.dart';
import 'page.dart';

/// State of a list loaded page by page. Immutable.
class PagedState<T> {
  const PagedState({
    this.items = const [],
    this.page = 0,
    this.total,
    this.hasMore = true,
    this.loading = false,
    this.error,
    this.lastUpdated,
    this.cursor,
  });

  final List<T> items;
  final int page;
  final int? total;
  final bool hasMore;
  final bool loading;
  final ApiError? error;
  final DateTime? lastUpdated;
  final String? cursor;

  bool get isEmpty => items.isEmpty && !loading && error == null && lastUpdated != null;

  PagedState<T> copyWith({
    List<T>? items,
    int? page,
    int? total,
    bool? hasMore,
    bool? loading,
    ApiError? error,
    bool clearError = false,
    DateTime? lastUpdated,
    String? cursor,
  }) =>
      PagedState<T>(
        items: items ?? this.items,
        page: page ?? this.page,
        total: total ?? this.total,
        hasMore: hasMore ?? this.hasMore,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        lastUpdated: lastUpdated ?? this.lastUpdated,
        cursor: cursor ?? this.cursor,
      );
}

/// Fetches one page-number page. Throws ApiError.
typedef PageFetcher<T> = Future<PageResult<T>> Function(int page, int pageSize);

/// Fetches one cursor page. Throws ApiError.
typedef CursorFetcher<T> = Future<CursorPage<T>> Function(String? cursor);

/// Loads a list page by page for either pagination style. Filters live in the fetcher's closure: when they
/// change, create a new loader (or call [reload]); a response that arrives after that is discarded so a slow old
/// request can never overwrite newer data.
class PagedLoader<T> extends Notifier<PagedState<T>> {
  PagedLoader({this.pageFetcher, this.cursorFetcher, this.pageSize = 20}) : assert((pageFetcher == null) != (cursorFetcher == null));

  final PageFetcher<T>? pageFetcher;
  final CursorFetcher<T>? cursorFetcher;
  final int pageSize;
  int _generation = 0;

  @override
  PagedState<T> build() => PagedState<T>();

  /// Starts again from the first page. Shows the old items (marked stale on failure) until the new ones arrive.
  Future<void> reload() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    await _fetch(gen, first: true);
  }

  /// Appends the next page. Ignored while loading or when nothing more exists, so a fast scroll cannot double-load.
  Future<void> loadMore() async {
    if (state.loading || !state.hasMore) return;
    final gen = _generation;
    state = state.copyWith(loading: true, clearError: true);
    await _fetch(gen, first: false);
  }

  Future<void> _fetch(int gen, {required bool first}) async {
    try {
      final List<T> items;
      int? total;
      bool hasMore;
      int page = state.page;
      String? cursor;
      if (pageFetcher != null) {
        final next = first ? 1 : state.page + 1;
        final r = await pageFetcher!(next, pageSize);
        items = r.items;
        total = r.total;
        hasMore = r.hasMore;
        page = r.page;
      } else {
        final r = await cursorFetcher!(first ? null : state.cursor);
        items = r.items;
        hasMore = r.hasMore;
        cursor = r.nextCursor;
      }
      if (gen != _generation) return; // a newer reload started: drop this stale answer
      state = PagedState<T>(
        items: first ? items : [...state.items, ...items],
        page: page,
        total: total,
        hasMore: hasMore,
        loading: false,
        lastUpdated: DateTime.now(),
        cursor: cursor,
      );
    } on ApiError catch (e) {
      if (gen != _generation) return;
      // Keep what is on screen and let the view show it as stale next to the error.
      state = state.copyWith(loading: false, error: e);
    }
  }
}
