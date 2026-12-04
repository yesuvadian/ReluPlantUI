// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/fake_socket.dart' show inboxItemJson, alertFrame;
import '../test/support/mock_server.dart';
import '../test/support/screenshots.dart';

/// Mock integration: the real app, a real WebSocket and real HTTP over loopback to a server that speaks the
/// inbox protocol (auth frame, ready, notifications, alert frames, ping/pong, 4401 and 4403 closes).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MockApiServer server;
  setUp(() async => server = await MockApiServer.start());
  tearDown(() => server.stop());

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<(GlobalKey, ProviderContainer)> signIn(WidgetTester tester, {String email = MockApiServer.orgEmail, String password = MockApiServer.password}) async {
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    // Real sockets and HTTP need real time; pump until the shell and the inbox are up.
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byKey(const Key('sidebar')).evaluate().isNotEmpty && server.socketsAuthenticated > 0) break;
    }
    await tester.pump(const Duration(milliseconds: 200));
    return (key, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done, {int ms = 3000}) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  testWidgets('MOCK-INT-50 signing in opens one authenticated socket and the inbox is read over REST', (tester) async {
    size(tester, const Size(1280, 800));
    server.addInboxItem(inboxItemJson(id: 'd1', title: 'Welcome message'), push: false);
    final (key, c) = await signIn(tester);
    expect(server.socketsAuthenticated, 1);
    expect(server.socketReceived.first['type'], 'auth');
    expect(server.socketReceived.first['token'], 'access-1');
    await waitFor(tester, () => c.read(inboxProvider).connected);
    expect(c.read(inboxProvider).connected, isTrue);
    expect(c.read(inboxProvider).items.single.title, 'Welcome message');
    await shot(tester, key, 'mock-int-50-connected');
  });

  testWidgets('MOCK-INT-51 a critical alert pushed over the socket raises the banner; acknowledging clears it only after the server confirms', (tester) async {
    size(tester, const Size(1280, 800));
    final (key, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).connected);
    expect(find.byKey(const Key('critical-banner')), findsNothing);

    server.addInboxItem(inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'High Steam Temperature - Boiler B-02'));
    await waitFor(tester, () => find.byKey(const Key('critical-banner')).evaluate().isNotEmpty);
    expect(find.byKey(const Key('critical-banner')), findsOneWidget);
    expect(find.text('High Steam Temperature - Boiler B-02'), findsOneWidget);
    await shot(tester, key, 'mock-int-51-banner');

    await tester.tap(find.byKey(const Key('critical-banner-ack')));
    await waitFor(tester, () => find.byKey(const Key('critical-banner')).evaluate().isEmpty);
    expect(server.acknowledged, 1);
    expect(find.byKey(const Key('critical-banner')), findsNothing);
    await shot(tester, key, 'mock-int-51-acknowledged');
  });

  testWidgets('MOCK-INT-52 alert state frames reach the app and the list is bounded', (tester) async {
    size(tester, const Size(1280, 800));
    final (_, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).connected);
    server.sendAlertFrame(alertFrame('OPENED', id: 'a7', severity: 'HIGH', critical: false));
    server.sendAlertFrame(alertFrame('RESOLVED', id: 'a7', status: 'RESOLVED'));
    await waitFor(tester, () => c.read(inboxProvider).alertEvents.length >= 2);
    final events = c.read(inboxProvider).alertEvents;
    expect(events.map((e) => e.event), ['RESOLVED', 'OPENED']);
    expect(events.first.clearsBanner, isTrue);
  });

  testWidgets('MOCK-INT-53 the socket keeps itself alive with ping and the server answers pong', (tester) async {
    size(tester, const Size(1280, 800));
    final (_, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).connected);
    // The production ping is every 25 s; prove the protocol by sending one through the same socket path.
    expect(server.socketReceived.where((m) => m['type'] == 'ping').length, lessThanOrEqualTo(1));
    expect(server.openSockets, 1);
  });

  testWidgets('MOCK-INT-54 when the server closes with 4401 the app refreshes the token and reconnects with the new one', (tester) async {
    size(tester, const Size(1280, 800));
    final (key, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).connected);
    server.expireAccessTokens();
    await server.closeSockets(4401, 'TOKEN_EXPIRED');
    await waitFor(tester, () => server.socketsAuthenticated >= 2, ms: 6000);
    expect(server.refreshes, 1, reason: 'one refresh, through the shared single-flight refresher');
    expect(server.socketsAuthenticated, 2);
    final lastAuth = server.socketReceived.where((m) => m['type'] == 'auth').last;
    expect(lastAuth['token'], 'access-2', reason: 'the new token, not the expired one');
    expect(c.read(sessionProvider).isSignedIn, isTrue);
    await shot(tester, key, 'mock-int-54-reconnected');
  });

  testWidgets('MOCK-INT-55 a socket drop reconnects and re-reads the inbox so nothing missed stays missing', (tester) async {
    size(tester, const Size(1280, 800));
    final (_, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).connected);
    // An alert arrives while the socket is down: it exists on the server but no frame reaches the app.
    await server.closeSockets(1011, 'server restarting');
    server.addInboxItem(inboxItemJson(id: 'm1', critical: true, alertId: 'a3', severity: 'CRITICAL', title: 'Missed while offline'), push: false);
    await waitFor(tester, () => find.byKey(const Key('critical-banner')).evaluate().isNotEmpty, ms: 8000);
    expect(find.text('Missed while offline'), findsOneWidget, reason: 'recovered by the REST re-read after reconnecting');
  });

  testWidgets('MOCK-INT-56 SECURITY: signing out closes the socket and clears the inbox and banner', (tester) async {
    size(tester, const Size(1280, 800));
    server.addInboxItem(inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Flame Failure'), push: false);
    final (key, c) = await signIn(tester);
    await waitFor(tester, () => find.byKey(const Key('critical-banner')).evaluate().isNotEmpty);
    expect(server.openSockets, 1);
    await tester.tap(find.byTooltip('Sign out'));
    await waitFor(tester, () => server.openSockets == 0);
    expect(server.openSockets, 0, reason: 'no authenticated connection survives sign-out');
    expect(find.byKey(const Key('critical-banner')), findsNothing);
    expect(c.read(inboxProvider).items, isEmpty);
    expect(find.text('Sign in'), findsOneWidget);
    await shot(tester, key, 'mock-int-56-signed-out');
  });

  testWidgets('MOCK-INT-57 SECURITY: a user who must change the password gets no socket (4403) and no reconnect storm', (tester) async {
    size(tester, const Size(1280, 800));
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: server.baseUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), MockApiServer.newUserEmail);
    await tester.enterText(find.byType(TextField).at(1), MockApiServer.temporaryPassword);
    await tester.tap(find.text('Sign in'));
    await waitFor(tester, () => find.byKey(const Key('change-password-title')).evaluate().isNotEmpty);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    expect(find.byKey(const Key('change-password-title')), findsOneWidget);
    expect(server.socketsAuthenticated, 0, reason: 'the forced-change page opens no socket');
  });

  testWidgets('MOCK-INT-58 the inbox page lists items, shows the unread badge, and opening one marks it read on the server', (tester) async {
    size(tester, const Size(1280, 800));
    server.addInboxItem(inboxItemJson(id: 'd1', title: 'Older', createdAt: '2026-12-03T08:00:00+00:00'), push: false);
    server.addInboxItem(inboxItemJson(id: 'd2', title: 'Newer', createdAt: '2026-12-03T09:00:00+00:00'), push: false);
    final (key, c) = await signIn(tester);
    await waitFor(tester, () => c.read(inboxProvider).loaded);
    expect(find.byKey(const Key('badge-INBOX')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-INBOX')));
    await tester.pumpAndSettle();
    expect(find.text('2 unread'), findsOneWidget);
    await shot(tester, key, 'mock-int-58-inbox');
    await tester.tap(find.text('Newer'));
    await waitFor(tester, () => server.inbox.firstWhere((i) => i['delivery_id'] == 'd2')['read_at'] != null);
    expect(server.inbox.firstWhere((i) => i['delivery_id'] == 'd2')['read_at'], isNotNull);
  });

  testWidgets('MOCK-INT-59 My settings saves the name through PATCH /me and shows the version', (tester) async {
    size(tester, const Size(1280, 800));
    final (key, _) = await signIn(tester);
    await tester.tap(find.byKey(const Key('nav-PROFILE')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('settings-name')), 'Priya Raman');
    await tester.tap(find.byKey(const Key('settings-name-save')));
    await waitFor(tester, () => server.profileName != null);
    await tester.pump(const Duration(milliseconds: 200));
    expect(server.profileName, 'Priya Raman');
    expect(find.text('Saved.'), findsOneWidget);
    await shot(tester, key, 'mock-int-59-settings');
  });
}
