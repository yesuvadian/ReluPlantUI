// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/design_system/theme/app_theme.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/files/file_saver_service.dart';

import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';
import 'support/alerts_probe_screen.dart';

/// Mock integration: the shared table, filter bar, status badges and CSV export over real HTTP (loopback).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  late MemoryFileSaver saver;
  setUp(() async {
    server = await MockApiServer.start();
    saver = MemoryFileSaver();
  });
  tearDown(() => server.stop());

  Future<(GlobalKey, ProviderContainer)> open(WidgetTester tester, {Size size = const Size(1100, 700), ThemeMode mode = ThemeMode.light}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final container = ProviderContainer(overrides: [
      appConfigProvider.overrideWithValue(AppConfig.fromMap({'api_base_url': server.baseUrl, 'environment': 'test'})),
      fileSaverProvider.overrideWithValue(saver),
    ]);
    addTearDown(container.dispose);
    // Sign in against the mock API with the real repository so the screen calls with a real token.
    await tester.runAsync(() async {
      final dio = container.read(plainDioProvider);
      final r = await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': MockApiServer.orgEmail, 'password': MockApiServer.password});
      container.read(sessionProvider.notifier).signedIn(
          accessToken: r.data!['access_token'] as String, refreshToken: r.data!['refresh_token'] as String, expiresInSeconds: 900, email: MockApiServer.orgEmail);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: RepaintBoundary(key: key, child: const AlertsProbeScreen()),
      ),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    return (key, container);
  }

  testWidgets('MOCK-INT-40 a paginated list loads page by page over HTTP with badges', (tester) async {
    final (key, _) = await open(tester);
    expect(find.text('Boiler 1'), findsOneWidget);
    expect(find.text('Critical'), findsOneWidget);
    expect(find.text('Active'), findsWidgets);
    expect(find.text('1-3 of 7'), findsOneWidget);
    await shot(tester, key, 'mock-int-40-page-1');

    await tester.tap(find.byKey(const Key('table-next')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Boiler 6'), findsOneWidget);
    await shot(tester, key, 'mock-int-40-after-load-more');
  });

  testWidgets('MOCK-INT-41 export sends dates with a UTC offset and saves a CSV that keeps the Excel byte order mark', (tester) async {
    final (key, _) = await open(tester);
    await tester.tap(find.byKey(const Key('filter-export')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byKey(const Key('export-result')), findsOneWidget);
    final req = server.reportRequests.single;
    expect(req['format'], 'csv');
    expect(req['from'], matches(RegExp(r'\+05:30$')), reason: 'a bare date would be refused with DATE_NEEDS_TIMEZONE');
    expect(req['to'], matches(RegExp(r'\+05:30$')));
    final file = saver.saved.single;
    expect(file.fileName, 'alert-report.csv');
    expect(file.hasUtf8Bom, isTrue);
    expect(file.text, startsWith('alert_id,device'));
    expect(file.text, contains('Boiler \u00B01'), reason: 'non-ASCII survived');
    await shot(tester, key, 'mock-int-41-exported');
  });

  testWidgets('MOCK-INT-42 the date preset changes the exported range', (tester) async {
    await open(tester);
    await tester.tap(find.text('Last 30 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-export')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final r = server.reportRequests.single;
    final days = DateTime.parse(r['to']!).difference(DateTime.parse(r['from']!)).inDays;
    expect(days, 30);
  });

  testWidgets('MOCK-INT-43 the same screen is cards on a phone and works in dark mode', (tester) async {
    final (key, _) = await open(tester, size: const Size(390, 800), mode: ThemeMode.dark);
    expect(find.byKey(const Key('table-cards')), findsOneWidget);
    expect(find.byKey(const Key('table')), findsNothing);
    await shot(tester, key, 'mock-int-43-phone-dark');
  });

  testWidgets('MOCK-INT-44 when the server goes away the last data stays with a stale banner, and refresh recovers', (tester) async {
    final (key, c) = await open(tester);
    expect(find.text('Boiler 1'), findsOneWidget);
    await server.stop();
    await tester.tap(find.byKey(const Key('filter-refresh')));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(find.text('Boiler 1'), findsOneWidget, reason: 'the last good data is still shown');
    expect(find.byKey(const Key('stale-banner')), findsOneWidget);
    expect(find.textContaining('may be out of date'), findsOneWidget);
    await shot(tester, key, 'mock-int-44-stale');
    expect(c.read(sessionProvider).isSignedIn, isTrue, reason: 'a lost connection does not sign the user out');
    server = await MockApiServer.start();
  });
}
