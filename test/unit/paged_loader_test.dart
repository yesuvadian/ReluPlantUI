// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';
import 'package:relu_plant/core/pagination/page.dart';
import 'package:relu_plant/core/pagination/paged_loader.dart';

PageResult<int> page(int n, {int size = 2, int total = 5}) {
  final start = (n - 1) * size;
  final items = [for (var i = start; i < start + size && i < total; i++) i];
  return PageResult(items: items, page: n, pageSize: size, total: total, hasMore: start + size < total);
}

void main() {
  group('PagedLoader (mock)', () {
    test('page-number pagination: first page, then more, until the end', () async {
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(pageFetcher: (p, s) async => page(p, size: s), pageSize: 2));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(provider.notifier).reload();
      expect(c.read(provider).items, [0, 1]);
      expect(c.read(provider).hasMore, isTrue);
      await c.read(provider.notifier).loadMore();
      await c.read(provider.notifier).loadMore();
      expect(c.read(provider).items, [0, 1, 2, 3, 4]);
      expect(c.read(provider).hasMore, isFalse);
      await c.read(provider.notifier).loadMore(); // nothing more: ignored
      expect(c.read(provider).items.length, 5);
    });

    test('cursor pagination passes the cursor from the previous page', () async {
      final seen = <String?>[];
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(cursorFetcher: (cur) async {
            seen.add(cur);
            return cur == null
                ? const CursorPage(items: [1, 2], hasMore: true, nextCursor: 'c2')
                : const CursorPage(items: [3], hasMore: false);
          }));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(provider.notifier).reload();
      await c.read(provider.notifier).loadMore();
      expect(seen, [null, 'c2']);
      expect(c.read(provider).items, [1, 2, 3]);
      expect(c.read(provider).hasMore, isFalse);
    });

    test('an empty first page is "empty", not "loading"', () async {
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(pageFetcher: (p, s) async => const PageResult(items: [], page: 1, pageSize: 20, total: 0, hasMore: false)));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(provider.notifier).reload();
      expect(c.read(provider).isEmpty, isTrue);
    });

    test('a failed reload keeps the items on screen and records the error (stale, not blank)', () async {
      var fail = false;
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(pageFetcher: (p, s) async {
            if (fail) throw const ApiError(status: 0, code: 'NETWORK_ERROR', message: '');
            return page(p, size: s);
          }, pageSize: 2));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(provider.notifier).reload();
      fail = true;
      await c.read(provider.notifier).reload();
      final s = c.read(provider);
      expect(s.items, [0, 1], reason: 'the last good data stays visible');
      expect(s.error?.isNetwork, isTrue);
      expect(s.lastUpdated, isNotNull, reason: 'so a banner can say how old it is');
      expect(s.loading, isFalse);
    });

    test('SAFETY: a slow answer from before a filter change cannot overwrite the new data', () async {
      final slow = Completer<PageResult<int>>();
      var call = 0;
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(pageFetcher: (p, s) {
            call++;
            return call == 1 ? slow.future : Future.value(const PageResult(items: [99], page: 1, pageSize: 20, total: 1, hasMore: false));
          }));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final first = c.read(provider.notifier).reload(); // old filters, slow
      await c.read(provider.notifier).reload(); // new filters, fast
      slow.complete(const PageResult(items: [1, 2, 3], page: 1, pageSize: 20, total: 3, hasMore: false));
      await first;
      expect(c.read(provider).items, [99], reason: 'the stale response was discarded');
    });

    test('loadMore while a load is running is ignored (no double load)', () async {
      var calls = 0;
      final gate = Completer<void>();
      final provider = NotifierProvider<PagedLoader<int>, PagedState<int>>(() => PagedLoader<int>(pageFetcher: (p, s) async {
            calls++;
            await gate.future;
            return page(p, size: s);
          }, pageSize: 2));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final a = c.read(provider.notifier).reload();
      await c.read(provider.notifier).loadMore();
      gate.complete();
      await a;
      expect(calls, 1);
    });
  });
}
