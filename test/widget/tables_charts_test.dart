// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/charts/chart_card.dart';
import 'package:relu_plant/design_system/charts/chart_models.dart';
import 'package:relu_plant/design_system/charts/charts.dart';
import 'package:relu_plant/design_system/components/metric_card.dart';
import 'package:relu_plant/design_system/components/status_badge.dart';
import 'package:relu_plant/design_system/tables/data_table_view.dart';
import 'package:relu_plant/design_system/tokens/industrial_colors.dart';

import '../support/component_harness.dart';

class Row1 {
  const Row1(this.time, this.device, this.severity, this.state);
  final String time, device, severity, state;
}

const rows = [
  Row1('Mar 7, 14:26', 'Boiler B-02', 'CRITICAL', 'ACTIVE'),
  Row1('Mar 7, 13:40', 'Boiler B-03', 'HIGH', 'ACTIVE'),
  Row1('Mar 7, 11:17', 'Compressor C-01', 'HIGH', 'ACKNOWLEDGED'),
  Row1('Mar 7, 10:03', 'Boiler B-01', 'MEDIUM', 'RESOLVED'),
];

PagedTable<Row1> table({int page = 1, bool hasMore = true, bool loading = false, VoidCallback? next, VoidCallback? prev, void Function(Row1)? tap, void Function(String, bool)? sort, String? sortKey}) => PagedTable<Row1>(
      columns: [
        ColumnSpec(label: 'Time', cell: (c, r) => Text(r.time), sortKey: 'opened_at'),
        ColumnSpec(label: 'Equipment', cell: (c, r) => Text(r.device)),
        ColumnSpec(label: 'Severity', cell: (c, r) => StatusBadge.severity(c, r.severity), sortKey: 'severity'),
        ColumnSpec(label: 'Status', cell: (c, r) => StatusBadge.alertState(c, r.state)),
      ],
      rows: rows,
      total: 24,
      page: page,
      pageSize: 4,
      hasMore: hasMore,
      loading: loading,
      onNext: next,
      onPrevious: prev,
      onRowTap: tap,
      sortKey: sortKey,
      onSort: sort,
      mobileTitle: (c, r) => Text(r.device),
      mobileSubtitle: (c, r) => Text(r.time),
      mobileTrailing: (c, r) => StatusBadge.severity(c, r.severity, compact: true),
    );

Widget _timeCell(BuildContext c, Row1 r) => Text(r.time);

void main() {
  group('Paginated table (mock)', () {
    testWidgets('a wide screen shows a table with one row per record and the range text', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 500, child: table())));
      expect(find.byKey(const Key('table')), findsOneWidget);
      expect(find.text('Boiler B-02'), findsOneWidget);
      expect(find.byKey(const Key('table-range')), findsOneWidget);
      expect(find.text('1-4 of 24'), findsOneWidget);
    });

    testWidgets('page two reads 5-8 of 24', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 500, child: table(page: 2))));
      expect(find.text('5-8 of 24'), findsOneWidget);
    });

    testWidgets('previous is disabled on the first page and next on the last', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 500, child: table(next: () {}, prev: () {}))));
      expect(tester.widget<IconButton>(find.byKey(const Key('table-prev'))).onPressed, isNull);
      expect(tester.widget<IconButton>(find.byKey(const Key('table-next'))).onPressed, isNotNull);
      await pumpAt(tester, host(SizedBox(height: 500, child: table(page: 6, hasMore: false, next: () {}, prev: () {}))));
      expect(tester.widget<IconButton>(find.byKey(const Key('table-next'))).onPressed, isNull);
      expect(tester.widget<IconButton>(find.byKey(const Key('table-prev'))).onPressed, isNotNull);
    });

    testWidgets('paging buttons are disabled while loading, so pages cannot be requested twice', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 500, child: table(page: 2, loading: true, next: () {}, prev: () {}))), animated: true);
      expect(find.byKey(const Key('table-loading')), findsOneWidget);
      expect(tester.widget<IconButton>(find.byKey(const Key('table-next'))).onPressed, isNull);
      expect(tester.widget<IconButton>(find.byKey(const Key('table-prev'))).onPressed, isNull);
    });

    testWidgets('tapping next and previous calls back', (tester) async {
      var next = 0, prev = 0;
      await pumpAt(tester, host(SizedBox(height: 500, child: table(page: 2, next: () => next++, prev: () => prev++))));
      await tester.tap(find.byKey(const Key('table-next')));
      await tester.tap(find.byKey(const Key('table-prev')));
      expect((next, prev), (1, 1));
    });

    testWidgets('sorting asks the server by field key; the table never reorders rows itself', (tester) async {
      String? key;
      bool? asc;
      await pumpAt(tester, host(SizedBox(height: 500, child: table(sort: (k, a) {
        key = k;
        asc = a;
      }))));
      await tester.tap(find.text('Severity'));
      await tester.pumpAndSettle();
      expect(key, 'severity');
      expect(asc, isNotNull);
      expect(find.text('Boiler B-02'), findsOneWidget);
      final order = tester.widgetList<Text>(find.textContaining('Boiler B-0')).map((t) => t.data).toList();
      expect(order, ['Boiler B-02', 'Boiler B-03', 'Boiler B-01'], reason: 'rows keep the order the server sent');
    });

    testWidgets('a column without a sort key is not sortable', (tester) async {
      String? key;
      await pumpAt(tester, host(SizedBox(height: 500, child: table(sort: (k, a) => key = k))));
      await tester.tap(find.text('Equipment'));
      await tester.pumpAndSettle();
      expect(key, isNull);
    });

    testWidgets('tapping a row opens it', (tester) async {
      Row1? tapped;
      await pumpAt(tester, host(SizedBox(height: 500, child: table(tap: (r) => tapped = r))));
      await tester.tap(find.text('Compressor C-01'));
      await tester.pumpAndSettle();
      expect(tapped?.device, 'Compressor C-01');
    });

    testWidgets('a phone shows cards, not a table, with the severity badge', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 600, child: table())), size: const Size(390, 800));
      expect(find.byKey(const Key('table')), findsNothing);
      expect(find.byKey(const Key('table-cards')), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('Mar 7, 14:26'), findsOneWidget);
    });

    testWidgets('an empty page reads 0 of N', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 300, child: PagedTable<Row1>(columns: [ColumnSpec(label: 'Time', cell: _timeCell)], rows: [], total: 0))));
      expect(find.text('0 of 0'), findsOneWidget);
    });
  });

  group('Charts (mock)', () {
    testWidgets('a chart card with no data shows the empty state, not an empty axis', (tester) async {
      await pumpAt(tester, host(const ChartCard(title: 'Connectivity Trend', isEmpty: true, child: SizedBox())));
      expect(find.byKey(const Key('empty-title')), findsOneWidget);
      expect(find.text('No data for this period.'), findsOneWidget);
    });

    testWidgets('a loading chart card shows a spinner', (tester) async {
      await pumpAt(tester, host(const ChartCard(title: 'x', loading: true, child: SizedBox())), animated: true);
      expect(find.byKey(const Key('loading')), findsOneWidget);
    });

    testWidgets('screen readers get the numbers as text', (tester) async {
      final h = tester.ensureSemantics();
      await pumpAt(tester, host(ChartCard(title: 'Equipment Health', semanticsSummary: summarize('Equipment Health', ['Healthy 16', 'Unhealthy 3']), child: const SizedBox(height: 50))));
      expect(find.bySemanticsLabel('Equipment Health: Healthy 16, Unhealthy 3'), findsOneWidget);
      h.dispose();
    });

    testWidgets('the legend names every series with text, not only colour', (tester) async {
      await pumpAt(tester, host(const ChartLegend(items: [LegendItem('Healthy', Colors.green, value: '16'), LegendItem('Unhealthy', Colors.red, value: '3')])));
      expect(find.text('Healthy (16)'), findsOneWidget);
      expect(find.text('Unhealthy (3)'), findsOneWidget);
    });

    testWidgets('a line chart with a gap renders without error', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 240, child: LineChartView(series: [
        LineSeriesData(name: 'Online', points: [ChartPoint('Mar 1', 95), ChartPoint('Mar 2', null), ChartPoint('Mar 3', 98), ChartPoint('Mar 4', 100)]),
      ]))));
      expect(find.byKey(const Key('line-chart')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an all-null line chart does not crash', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 240, child: LineChartView(series: [LineSeriesData(name: 'x', points: [ChartPoint('a', null), ChartPoint('b', null)])]))));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the doughnut shows the total in the middle', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 240, child: DoughnutChartView(slices: [
        Slice(label: 'Healthy', value: 16, color: Colors.green), Slice(label: 'Unhealthy', value: 3, color: Colors.red), Slice(label: 'Offline', value: 0, color: Colors.grey),
      ], centerLabel: 'Devices', centerValue: '19'))));
      expect(find.byKey(const Key('doughnut-center')), findsOneWidget);
      expect(find.text('19'), findsOneWidget);
    });

    testWidgets('a doughnut of all zeros does not crash', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 240, child: DoughnutChartView(slices: [Slice(label: 'x', value: 0, color: Colors.grey)], centerLabel: 'Devices', centerValue: '0'))));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stacked bars and horizontal bars render', (tester) async {
      await pumpAt(tester, host(const Column(children: [
        SizedBox(height: 200, child: StackedBarChartView(bars: [StackedBar(label: 'Mar 1', parts: {'Critical': 1, 'High': 2}), StackedBar(label: 'Mar 2', parts: {})], seriesColors: {'Critical': Colors.red, 'High': Colors.orange})),
        SizedBox(height: 200, child: HorizontalBarsView(rows: [BarRow(label: 'Boiler B-01', value: 158.4, caption: '158.4 h'), BarRow(label: 'Boiler B-02', value: 0)])),
      ])), size: const Size(800, 600));
      expect(find.byKey(const Key('stacked-bar-chart')), findsOneWidget);
      expect(find.text('158.4 h'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('horizontal bars of all zeros do not divide by zero', (tester) async {
      await pumpAt(tester, host(const SizedBox(height: 120, child: HorizontalBarsView(rows: [BarRow(label: 'a', value: 0), BarRow(label: 'b', value: 0)]))));
      expect(tester.takeException(), isNull);
    });
  });

  group('Goldens: components in light and dark (mock)', () {
    Widget gallery(BuildContext c) {
      final ind = Theme.of(c).extension<IndustrialColors>()!;
      return SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            StatusBadge.severity(c, 'CRITICAL'), StatusBadge.severity(c, 'ERROR'), StatusBadge.severity(c, 'HIGH'), StatusBadge.severity(c, 'WARNING'), StatusBadge.severity(c, 'MEDIUM'),
            StatusBadge.health(c, 'HEALTHY'), StatusBadge.health(c, 'UNHEALTHY'), StatusBadge.health(c, 'OFFLINE'), StatusBadge.health(c, 'STALE'),
            StatusBadge.alertState(c, 'ACTIVE'), StatusBadge.alertState(c, 'ACKNOWLEDGED'), StatusBadge.alertState(c, 'RESOLVED'),
            StatusBadge.mode(c, 'AUTOMATIC'), StatusBadge.mode(c, 'MANUAL'),
            const FreshnessIndicator(age: Duration(seconds: 20), interval: Duration(seconds: 30)),
            const FreshnessIndicator(age: Duration(minutes: 9), interval: Duration(seconds: 30)),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            SizedBox(width: 220, child: MetricCard(label: 'Equipment', value: 20, icon: Icons.precision_manufacturing, color: ind.automatic)),
            SizedBox(width: 220, child: MetricCard(label: 'Healthy', value: 16, icon: Icons.favorite, color: ind.healthy, caption: '80.0% of devices')),
            SizedBox(width: 220, child: MetricCard(label: 'Unhealthy', value: 3, icon: Icons.warning, color: ind.unhealthy, caption: '15.0% of devices')),
            SizedBox(width: 220, child: MetricCard(label: 'Avg runtime', value: null, icon: Icons.schedule, color: ind.offline)),
          ]),
          const SizedBox(height: 16),
          SizedBox(height: 260, child: Row(children: [
            Expanded(child: ChartCard(title: 'Equipment Health', height: 190, child: DoughnutChartView(slices: [Slice(label: 'Healthy', value: 16, color: ind.healthy), Slice(label: 'Unhealthy', value: 3, color: ind.unhealthy), Slice(label: 'Offline', value: 1, color: ind.offline)], centerLabel: 'Devices', centerValue: '20'))),
            const SizedBox(width: 12),
            const Expanded(child: ChartCard(title: 'Connectivity Trend', height: 190, child: LineChartView(unit: '%', minY: 90, maxY: 100, series: [LineSeriesData(name: 'Online', points: [ChartPoint('Mar 1', 95), ChartPoint('Mar 2', 95), ChartPoint('Mar 3', 96), ChartPoint('Mar 4', null), ChartPoint('Mar 5', 100), ChartPoint('Mar 6', 100), ChartPoint('Mar 7', 95)])]))),
          ])),
        ]),
      );
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden component gallery ${mode.name}', (tester) async {
        final key = GlobalKey();
        await pumpAt(tester, host(Builder(builder: gallery), mode: mode, boundary: key), size: const Size(1000, 640));
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/components_${mode.name}.png'));
      });
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden paginated table ${mode.name}', (tester) async {
        final key = GlobalKey();
        await pumpAt(tester, host(SizedBox(height: 320, child: table()), mode: mode, boundary: key), size: const Size(900, 360));
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/table_${mode.name}.png'));
      });
    }

    testWidgets('golden component gallery on a phone', (tester) async {
      final key = GlobalKey();
      await pumpAt(tester, host(Builder(builder: (c) {
        final ind = Theme.of(c).extension<IndustrialColors>()!;
        return SingleChildScrollView(child: Column(children: [
          Row(children: [Expanded(child: MetricCard(label: 'Equipment', value: 20, icon: Icons.memory, color: ind.automatic)), const SizedBox(width: 8), Expanded(child: MetricCard(label: 'Healthy', value: 16, icon: Icons.favorite, color: ind.healthy))]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [StatusBadge.severity(c, 'CRITICAL'), StatusBadge.health(c, 'HEALTHY'), StatusBadge.mode(c, 'MANUAL')]),
        ]));
      }), boundary: key), size: const Size(390, 300));
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/components_phone.png'));
    });
  });
}
