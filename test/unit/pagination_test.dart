// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/pagination/page.dart';

Map<String, dynamic> row(int i) => {'id': i};

void main() {
  group('Pagination (mock)', () {
    test('page envelope', () {
      final p = PageResult.parse({'items': [row(1), row(2)], 'page': 2, 'page_size': 2, 'total': 5, 'has_more': true}, (m) => m['id'] as int);
      expect(p.items, [1, 2]);
      expect(p.page, 2);
      expect(p.total, 5);
      expect(p.hasMore, isTrue);
    });

    test('a plain list (page parameters missing) is accepted as one page', () {
      final p = PageResult.parse([row(1), row(2), row(3)], (m) => m['id'] as int);
      expect(p.items.length, 3);
      expect(p.total, 3);
      expect(p.hasMore, isFalse);
    });

    test('cursor envelope', () {
      final p = CursorPage.parse({'items': [row(7)], 'has_more': true, 'next_cursor': 'c2'}, (m) => m['id'] as int);
      expect(p.items, [7]);
      expect(p.nextCursor, 'c2');
      expect(p.hasMore, isTrue);
    });

    test('last cursor page has no cursor', () {
      final p = CursorPage.parse({'items': [], 'has_more': false, 'next_cursor': null}, (m) => m);
      expect(p.nextCursor, isNull);
    });
  });
}
