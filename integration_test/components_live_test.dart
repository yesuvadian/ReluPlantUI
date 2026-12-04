// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/core/utilities/date_range.dart';
import 'package:relu_plant/design_system/theme/app_theme.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/files/csv_export.dart';
import 'package:relu_plant/infrastructure/files/file_saver_service.dart';

import '../test/support/screenshots.dart';
import 'support/alerts_probe_screen.dart';
import 'support/live_config.dart';

/// Live integration: the shared components against the real API and database.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> signedIn(WidgetTester tester, MemoryFileSaver saver) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final c = ProviderContainer(overrides: [
      appConfigProvider.overrideWithValue(AppConfig.fromMap({'api_base_url': liveApi, 'environment': 'test'})),
      fileSaverProvider.overrideWithValue(saver),
    ]);
    addTearDown(c.dispose);
    await tester.runAsync(() async {
      final r = await c.read(plainDioProvider).post<Map<String, dynamic>>('/auth/login', data: {'email': 'dev.orgadmin@demo.local', 'password': livePassword});
      c.read(sessionProvider.notifier).signedIn(
          accessToken: r.data!['access_token'] as String, refreshToken: r.data!['refresh_token'] as String, expiresInSeconds: 900, email: 'dev.orgadmin@demo.local');
    });
    return c;
  }

  const ist = Duration(hours: 5, minutes: 30);

  testWidgets('LIVE-INT-40 the shared list loads the real alerts page envelope (empty state when there are none)', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final c = await signedIn(tester, MemoryFileSaver());
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: AppTheme.light(), home: RepaintBoundary(key: key, child: const AlertsProbeScreen())),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    // The live database may or may not have alerts: either a table or the empty state is correct, an error is not.
    final hasTable = find.byKey(const Key('table')).evaluate().isNotEmpty;
    final empty = find.byKey(const Key('empty-title')).evaluate().isNotEmpty;
    expect(hasTable || empty, isTrue, reason: 'neither a list nor an empty state: the real response was not understood');
    expect(find.byKey(const Key('error-message')), findsNothing);
    await shot(tester, key, 'live-int-40-alerts-list');
  });

  testWidgets('LIVE-INT-41 the real CSV export: dates with offset accepted, BOM present, header row, file name', (tester) async {
    final saver = MemoryFileSaver();
    final c = await signedIn(tester, saver);
    final range = DateRange.lastDays(30);
    final file = await tester.runAsync(() => c.read(exportServiceProvider).downloadCsv('/org/reports/alerts', query: range.toQuery(ist)));
    expect(file!.hasUtf8Bom, isTrue, reason: 'the real API starts CSVs with a byte order mark');
    expect(file.fileName, 'alert-report.csv');
    expect(file.contentType, contains('text/csv'));
    final header = file.text.split('\n').first.trim();
    expect(header, startsWith('alert_id,device,device_id,alert_type,severity'));
    await tester.runAsync(() => c.read(fileSaverProvider).save(file));
    expect(saver.saved.single.bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
  });

  testWidgets('LIVE-INT-42 the real API rejects a bare date, a reversed range and a too long range, and the app explains each', (tester) async {
    final c = await signedIn(tester, MemoryFileSaver());
    final svc = c.read(exportServiceProvider);
    final now = DateTime.now();
    final results = <String, String>{};
    await tester.runAsync(() async {
      Future<void> attempt(String name, Map<String, dynamic> query) async {
        try {
          await svc.downloadCsv('/org/reports/alerts', query: query);
          results[name] = 'OK';
        } on ApiError catch (e) {
          results[name] = '${e.code}|${e.userMessage}|${e.requestId != null}';
        }
      }

      await attempt('bare date', {'from': '2026-11-01', 'to': '2026-12-01'});
      await attempt('reversed', DateRange(from: now, to: now.subtract(const Duration(days: 2))).toQuery(ist));
      await attempt('too long', DateRange(from: now.subtract(const Duration(days: 800)), to: now).toQuery(ist));
    });
    expect(results['bare date'], startsWith('DATE_NEEDS_TIMEZONE|'));
    expect(results['reversed'], 'INVALID_RANGE|The date range is not valid.|true');
    expect(results['too long'], 'RANGE_TOO_LONG|The date range is too long. Choose a shorter period.|true');
  });

  testWidgets('LIVE-INT-43 the local range check agrees with the real API limit for alert reports (366 days)', (tester) async {
    final c = await signedIn(tester, MemoryFileSaver());
    final now = DateTime.now();
    final ok = DateRange(from: now.subtract(const Duration(days: 365)), to: now);
    final bad = DateRange(from: now.subtract(const Duration(days: 370)), to: now);
    expect(ok.validate(maxDays: ReportLimits.alerts), isNull);
    expect(bad.validate(maxDays: ReportLimits.alerts), isNotNull);
    final codes = <String>[];
    await tester.runAsync(() async {
      for (final r in [ok, bad]) {
        try {
          await c.read(exportServiceProvider).downloadCsv('/org/reports/alerts', query: r.toQuery(ist));
          codes.add('OK');
        } on ApiError catch (e) {
          codes.add(e.code);
        }
      }
    });
    expect(codes, ['OK', 'RANGE_TOO_LONG'], reason: 'the app and the API draw the line in the same place');
  });

  testWidgets('LIVE-INT-44 the real list endpoint answers both pagination styles the parsers support', (tester) async {
    final c = await signedIn(tester, MemoryFileSaver());
    final dio = c.read(dioProvider);
    final out = <String, Object?>{};
    await tester.runAsync(() async {
      final paged = await dio.get<dynamic>('/org/devices', queryParameters: {'page': 1, 'page_size': 5});
      out['paged'] = (paged.data as Map).keys.toList();
      final plain = await dio.get<dynamic>('/org/devices');
      out['plain'] = plain.data is List;
      final cursor = await dio.get<dynamic>('/org/logs', queryParameters: {'limit': 5});
      out['cursor'] = (cursor.data as Map).keys.toList();
    });
    expect(out['paged'], containsAll(['items', 'page', 'page_size', 'total', 'has_more']));
    expect(out['plain'], isTrue, reason: 'without page parameters this endpoint answers a plain list');
    expect(out['cursor'], containsAll(['items', 'has_more', 'next_cursor']));
  });

  testWidgets('LIVE-INT-45 an organization user is refused the Super Admin export with the translated message', (tester) async {
    final c = await signedIn(tester, MemoryFileSaver());
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(exportServiceProvider).downloadCsv('/admin/organizations');
      } on ApiError catch (e) {
        error = e;
      }
    });
    expect(error?.status, 403);
    expect(error?.userMessage, 'This page is for platform administrators only.');
    expect(error?.requestId, isNotEmpty);
    expect(c.read(sessionProvider).isSignedIn, isTrue, reason: 'a 403 does not end the session');
  });

  testWidgets('LIVE-INT-46 a bad download target answers the real 404 envelope, decoded from bytes', (tester) async {
    final c = await signedIn(tester, MemoryFileSaver());
    DioException? raw;
    ApiError? error;
    await tester.runAsync(() async {
      try {
        await c.read(exportServiceProvider).downloadCsv('/org/reports/no-such-report');
      } on ApiError catch (e) {
        error = e;
      } on DioException catch (e) {
        raw = e;
      }
    });
    expect(raw, isNull);
    expect(error?.status, 404);
  });
}
