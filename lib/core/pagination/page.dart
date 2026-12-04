// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Page-number pagination: `{items, page, page_size, total, has_more}`.
class PageResult<T> {
  const PageResult({required this.items, required this.page, required this.pageSize, required this.total, required this.hasMore});

  /// Several list endpoints answer a plain list unless `page` and `page_size` are sent (the document's "oneOf").
  /// Both shapes are accepted so a missing parameter cannot crash a screen.
  factory PageResult.parse(Object? json, T Function(Map<String, dynamic>) fromJson) {
    if (json is List) {
      final items = [for (final e in json) fromJson(e as Map<String, dynamic>)];
      return PageResult(items: items, page: 1, pageSize: items.length, total: items.length, hasMore: false);
    }
    final map = json as Map<String, dynamic>;
    final items = [for (final e in (map['items'] as List)) fromJson(e as Map<String, dynamic>)];
    return PageResult(
      items: items,
      page: map['page'] as int? ?? 1,
      pageSize: map['page_size'] as int? ?? items.length,
      total: map['total'] as int? ?? items.length,
      hasMore: map['has_more'] as bool? ?? false,
    );
  }

  final List<T> items;
  final int page;
  final int pageSize;
  final int total;
  final bool hasMore;
}

/// Cursor pagination (history, logs, health events): `{items, has_more, next_cursor}`.
class CursorPage<T> {
  const CursorPage({required this.items, required this.hasMore, this.nextCursor});

  factory CursorPage.parse(Map<String, dynamic> json, T Function(Map<String, dynamic>) fromJson) => CursorPage(
        items: [for (final e in (json['items'] as List)) fromJson(e as Map<String, dynamic>)],
        hasMore: json['has_more'] as bool? ?? false,
        nextCursor: json['next_cursor'] as String?,
      );

  final List<T> items;
  final bool hasMore;
  final String? nextCursor;
}
