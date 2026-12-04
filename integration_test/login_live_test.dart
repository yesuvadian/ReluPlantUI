// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_config.dart';

/// Live integration test: the real app on Windows against the running ReluPlantAPI and its database.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('LIVE-INT-01 sign in with a seeded account and sign out', (tester) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await shot(tester, key, 'live-int-01-login');

    await tester.enterText(find.byType(TextField).at(0), liveEmail);
    await tester.enterText(find.byType(TextField).at(1), livePassword);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(find.byKey(const Key('header-user')), findsOneWidget);
    expect(find.text(liveEmail), findsOneWidget);
    await shot(tester, key, 'live-int-01-home');

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    await shot(tester, key, 'live-int-01-signed-out');
  });

  testWidgets('LIVE-INT-02 wrong password is rejected by the real API', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), liveEmail);
    await tester.enterText(find.byType(TextField).at(1), 'definitely-wrong');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byKey(const Key('header-user')), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    await shot(tester, key, 'live-int-02-rejected');
  });
}
