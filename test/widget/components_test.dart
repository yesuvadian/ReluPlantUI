// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/design_system/components/metric_card.dart';
import 'package:relu_plant/design_system/components/status_badge.dart';
import 'package:relu_plant/design_system/feedback/state_views.dart';
import 'package:relu_plant/design_system/forms/filter_bar.dart';

import '../support/component_harness.dart';

void main() {
  group('Badges and metric cards (mock)', () {
    testWidgets('every badge shows an icon AND text, so colour is not the only signal', (tester) async {
      await pumpAt(tester, host(Builder(builder: (c) => Wrap(children: [
            StatusBadge.severity(c, 'CRITICAL'),
            StatusBadge.severity(c, 'HIGH'),
            StatusBadge.health(c, 'HEALTHY'),
            StatusBadge.alertState(c, 'ACKNOWLEDGED'),
            StatusBadge.mode(c, 'MANUAL'),
          ]))));
      for (final t in ['Critical', 'High', 'Healthy', 'Acknowledged', 'Manual']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byType(Icon), findsNWidgets(5));
    });

    testWidgets('an unknown severity renders a neutral badge, never throws', (tester) async {
      await pumpAt(tester, host(Builder(builder: (c) => StatusBadge.severity(c, 'BRAND_NEW'))));
      expect(find.text('Unknown'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a badge announces only its label to screen readers', (tester) async {
      final h = tester.ensureSemantics();
      await pumpAt(tester, host(Builder(builder: (c) => StatusBadge.health(c, 'UNHEALTHY'))));
      expect(find.bySemanticsLabel('Unhealthy'), findsOneWidget);
      h.dispose();
    });

    testWidgets('freshness shows the age in words', (tester) async {
      await pumpAt(tester, host(const FreshnessIndicator(age: Duration(minutes: 5), interval: Duration(seconds: 30))));
      expect(find.textContaining('5 min ago'), findsOneWidget);
      expect(find.textContaining('Stale'), findsOneWidget);
    });

    test('freshness wording', () {
      expect(FreshnessIndicator.describe(const Duration(seconds: 12)), '12 s ago');
      expect(FreshnessIndicator.describe(const Duration(hours: 3)), '3 h ago');
      expect(FreshnessIndicator.describe(const Duration(days: 4)), '4 d ago');
      expect(FreshnessIndicator.describe(null), 'No data');
    });

    testWidgets('a metric card shows its value and caption', (tester) async {
      await pumpAt(tester, host(const MetricCard(label: 'Healthy', value: 16, icon: Icons.favorite, caption: '80.0% of devices'), width: 280));
      expect(find.text('16'), findsOneWidget);
      expect(find.text('80.0% of devices'), findsOneWidget);
    });

    testWidgets('REGRESSION RISK: a missing value is a dash, never zero (unknown is not none)', (tester) async {
      await pumpAt(tester, host(const MetricCard(label: 'Avg runtime', value: null, icon: Icons.schedule), width: 280));
      expect(find.text('-'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('a real zero is shown as zero', (tester) async {
      await pumpAt(tester, host(const MetricCard(label: 'Active alerts', value: 0, icon: Icons.notifications), width: 280));
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('decimals are shown to one place, whole numbers without a point', (tester) async {
      await pumpAt(tester, host(const Column(children: [MetricCard(label: 'a', value: 95.04, icon: Icons.sensors), MetricCard(label: 'b', value: 20.0, icon: Icons.sensors)]), width: 280));
      expect(find.text('95.0'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
    });

    testWidgets('a tappable card opens its list and says it is a button', (tester) async {
      var taps = 0;
      final h = tester.ensureSemantics();
      await pumpAt(tester, host(MetricCard(label: 'Unhealthy', value: 3, icon: Icons.warning, onTap: () => taps++), width: 280));
      await tester.tap(find.byType(MetricCard));
      expect(taps, 1);
      expect(find.bySemanticsLabel(RegExp('Unhealthy: 3')), findsOneWidget);
      h.dispose();
    });

    testWidgets('the card does not overflow with large text on a narrow tile', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAt(tester, host(const MetricCard(label: 'Equipment connected', value: 1234, icon: Icons.memory, caption: 'a long caption here'), width: 200));
      expect(tester.takeException(), isNull);
    });
  });

  group('State views (mock)', () {
    testWidgets('loading, empty and error each have their own view', (tester) async {
      Widget view({bool loading = false, ApiError? error, List<int>? data}) => host(SizedBox(
            height: 300,
            child: AsyncStateView<List<int>>(loading: loading, error: error, data: data, isEmpty: (d) => d.isEmpty, builder: (c, d) => Text('rows: ${d.length}'), onRetry: () {}),
          ));
      await pumpAt(tester, view(loading: true), animated: true);
      expect(find.byKey(const Key('loading')), findsOneWidget);
      await pumpAt(tester, view(error: const ApiError(status: 500, code: 'X', message: 'X')));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      await pumpAt(tester, view(data: const []));
      expect(find.byKey(const Key('empty-title')), findsOneWidget);
      await pumpAt(tester, view(data: const [1, 2]));
      expect(find.text('rows: 2'), findsOneWidget);
    });

    testWidgets('existing data stays visible while reloading or after a failed reload', (tester) async {
      await pumpAt(tester, host(SizedBox(height: 200, child: AsyncStateView<List<int>>(loading: true, error: null, data: const [1], builder: (c, d) => const Text('kept'), onRetry: () {}))), animated: true);
      expect(find.text('kept'), findsOneWidget);
    });

    test('the stale banner never claims data is current', () {
      final now = DateTime(2026, 12, 3, 12);
      expect(StaleBanner.text(lastUpdated: now.subtract(const Duration(minutes: 5)), offline: true, now: now), 'You are offline. Data shown is from 5 min ago and may be out of date.');
      expect(StaleBanner.text(lastUpdated: now.subtract(const Duration(hours: 2)), offline: false, now: now), contains('2 h ago'));
      expect(StaleBanner.text(lastUpdated: null, offline: true), contains('last data received'));
      expect(StaleBanner.text(lastUpdated: now, offline: false, now: now), contains('less than a minute ago'));
    });

    testWidgets('the stale banner has a working refresh', (tester) async {
      var n = 0;
      await pumpAt(tester, host(StaleBanner(lastUpdated: DateTime.now(), onRetry: () => n++)));
      await tester.tap(find.text('Refresh'));
      expect(n, 1);
    });
  });

  group('Filter bar (mock)', () {
    FilterBar bar({String? site, DateRange? range, ValueChanged<String?>? onSite, ValueChanged<DateRange>? onRange, VoidCallback? onExport, bool exporting = false, bool withSites = true}) => FilterBar(
          sites: withSites ? const [FilterOption(null, 'All sites'), FilterOption('s1', 'Plant A'), FilterOption('s2', 'Plant B')] : null,
          deviceTypes: const [FilterOption(null, 'All device types'), FilterOption('BOILER', 'Boiler')],
          site: site,
          range: range,
          onSite: onSite,
          onRange: onRange,
          onRefresh: () {},
          onExport: onExport,
          exporting: exporting,
        );

    testWidgets('shows only the filters whose options the backend provided', (tester) async {
      await pumpAt(tester, host(bar(withSites: false)));
      expect(find.byKey(const Key('filter-site')), findsNothing);
      expect(find.byKey(const Key('filter-device-type')), findsOneWidget);
    });

    testWidgets('choosing a site reports its API value', (tester) async {
      String? picked = 'unset';
      await pumpAt(tester, host(bar(onSite: (v) => picked = v)));
      await tester.tap(find.byKey(const Key('filter-site')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plant B').last);
      await tester.pumpAndSettle();
      expect(picked, 's2');
    });

    testWidgets('choosing "All sites" reports null, which means no site filter', (tester) async {
      String? picked = 'unset';
      await pumpAt(tester, host(bar(site: 's1', onSite: (v) => picked = v)));
      await tester.tap(find.byKey(const Key('filter-site')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All sites').last);
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });

    testWidgets('a date preset reports a range ending now', (tester) async {
      DateRange? got;
      await pumpAt(tester, host(bar(onRange: (r) => got = r)));
      await tester.tap(find.text('Last 30 days'));
      await tester.pumpAndSettle();
      expect(got!.length, const Duration(days: 30));
      expect(DateTime.now().difference(got!.to).inSeconds.abs(), lessThan(5));
    });

    testWidgets('Export is disabled and says so while exporting, so it cannot be double-tapped', (tester) async {
      var n = 0;
      await pumpAt(tester, host(bar(onExport: () => n++, exporting: true)));
      expect(find.text('Exporting...'), findsOneWidget);
      await tester.tap(find.byKey(const Key('filter-export')), warnIfMissed: false);
      expect(n, 0);
    });

    testWidgets('wraps on a phone without overflow', (tester) async {
      await pumpAt(tester, host(bar(onSite: (_) {}, onRange: (_) {}, onExport: () {})), size: const Size(360, 700));
      expect(tester.takeException(), isNull);
    });
  });
}
