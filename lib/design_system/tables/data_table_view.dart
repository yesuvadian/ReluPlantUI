// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

/// One column. [numeric] right-aligns; [sortKey] is the API field to sort by (sorting is done by the server, never
/// locally, because the client only holds one page).
class ColumnSpec<T> {
  const ColumnSpec({required this.label, required this.cell, this.numeric = false, this.sortKey, this.width});

  final String label;
  final Widget Function(BuildContext, T) cell;
  final bool numeric;
  final String? sortKey;
  final double? width;
}

/// A table for wide screens that becomes a list of cards on a phone. Page controls come from the loader.
class PagedTable<T> extends StatelessWidget {
  const PagedTable({
    super.key,
    required this.columns,
    required this.rows,
    this.total,
    this.page = 1,
    this.pageSize = 20,
    this.hasMore = false,
    this.loading = false,
    this.onPrevious,
    this.onNext,
    this.onRowTap,
    this.sortKey,
    this.sortAscending = true,
    this.onSort,
    this.mobileTitle,
    this.mobileSubtitle,
    this.mobileTrailing,
  });

  final List<ColumnSpec<T>> columns;
  final List<T> rows;
  final int? total;
  final int page;
  final int pageSize;
  final bool hasMore;
  final bool loading;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final void Function(T row)? onRowTap;
  final String? sortKey;
  final bool sortAscending;
  final void Function(String key, bool ascending)? onSort;

  /// Phone layout: a title and subtitle per row instead of columns.
  final Widget Function(BuildContext, T)? mobileTitle;
  final Widget Function(BuildContext, T)? mobileSubtitle;
  final Widget Function(BuildContext, T)? mobileTrailing;

  String get rangeText {
    if (rows.isEmpty) return '0 of ${total ?? 0}';
    final from = (page - 1) * pageSize + 1;
    final to = from + rows.length - 1;
    return total == null ? '$from-$to' : '$from-$to of $total';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final compact = c.maxWidth < 600 && mobileTitle != null;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (loading) const LinearProgressIndicator(key: Key('table-loading')),
        Expanded(child: compact ? _cards(context) : _table(context)),
        _footer(context),
      ]);
    });
  }

  Widget _cards(BuildContext context) => ListView.separated(
        key: const Key('table-cards'),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) => ListTile(
          key: Key('row-$i'),
          title: mobileTitle!(context, rows[i]),
          subtitle: mobileSubtitle?.call(context, rows[i]),
          trailing: mobileTrailing?.call(context, rows[i]),
          onTap: onRowTap == null ? null : () => onRowTap!(rows[i]),
        ),
      );

  Widget _table(BuildContext context) {
    final sortIndex = columns.indexWhere((col) => col.sortKey != null && col.sortKey == sortKey);
    return SingleChildScrollView(
      child: LayoutBuilder(builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // At least as wide as the page, so a short table does not hug the left edge.
        child: ConstrainedBox(constraints: BoxConstraints(minWidth: c.maxWidth), child: DataTable(
          key: const Key('table'),
          showCheckboxColumn: false,
          sortColumnIndex: sortIndex < 0 ? null : sortIndex,
          sortAscending: sortAscending,
          columns: [
            for (final col in columns)
              DataColumn(
                label: Text(col.label),
                numeric: col.numeric,
                onSort: col.sortKey == null || onSort == null
                    ? null
                    : (_, asc) => onSort!(col.sortKey!, asc),
              ),
          ],
          rows: [
            for (var i = 0; i < rows.length; i++)
              DataRow(
                key: ValueKey('row-$i'),
                onSelectChanged: onRowTap == null ? null : (_) => onRowTap!(rows[i]),
                cells: [for (final col in columns) DataCell(col.cell(context, rows[i]))],
              ),
          ],
        )),
      )),
    );
  }

  Widget _footer(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text(rangeText, key: const Key('table-range')),
          IconButton(key: const Key('table-prev'), tooltip: 'Previous page', onPressed: page > 1 && !loading ? onPrevious : null, icon: const Icon(Icons.chevron_left)),
          IconButton(key: const Key('table-next'), tooltip: 'Next page', onPressed: hasMore && !loading ? onNext : null, icon: const Icon(Icons.chevron_right)),
        ]),
      );
}
