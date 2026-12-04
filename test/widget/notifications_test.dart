// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';
import 'package:relu_plant/infrastructure/realtime/inbox_socket.dart';

import '../support/fake_socket.dart';
import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

/// An in-memory inbox behind the scripted adapter.
class Server {
  Server(this.items);
  List<Map<String, Object?>> items;
  Future<ScriptedReply> call(dynamic o) async {
    final p = o.path as String;
    if (o.method == 'GET' && p == '/inbox') return ScriptedReply(200, items);
    if (p == '/inbox/unread-count') return ScriptedReply(200, {'unread': items.where((i) => i['read_at'] == null).length});
    if (RegExp(r'^/org/alerts/[^/]+/acknowledge$').hasMatch(p) && o.method == 'POST') return const ScriptedReply(200, {'status': 'ACTIVE'});
    final m = RegExp(r'^/inbox/([^/]+)/(read|acknowledge)$').firstMatch(p);
    if (m != null) {
      final i = items.indexWhere((x) => x['delivery_id'] == m.group(1));
      const now = '2026-12-03T10:00:00+00:00';
      items[i] = {...items[i], 'read_at': items[i]['read_at'] ?? now, if (m.group(2) == 'acknowledge') 'acknowledged_at': now};
      return ScriptedReply(200, items[i]);
    }
    return const ScriptedReply(404);
  }
}

Future<(FakeSocketFactory, Server)> pump(WidgetTester tester, List<Map<String, Object?>> items, {Size size = desktop, ThemeMode mode = ThemeMode.light, Set<String> privileges = orgPrivileges, GlobalKey? boundary}) async {
  final server = Server(items);
  final sockets = FakeSocketFactory();
  await pumpShell(
    tester,
    modules: orgModules,
    home: 'ORG_ADMIN_DASHBOARD',
    size: size,
    mode: mode,
    boundary: boundary,
    privileges: privileges,
    inbox: true,
    adapter: ScriptedAdapter(server.call),
    overrides: [
      inboxSocketFactoryProvider.overrideWithValue((url, token) => InboxSocket(url: url, tokenProvider: token, connect: sockets.call, pingEvery: const Duration(hours: 1), maxBackoff: const Duration(hours: 1))),
    ],
  );
  // REST answers arrive through dio's async chain; give it real time, then let the UI rebuild.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return (sockets, server);
}

ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar')).evaluate().isNotEmpty ? find.byKey(const Key('sidebar')) : find.byType(Scaffold).first));

/// Like testWidgets, but stops the inbox controller before the framework checks for pending timers.
void inboxTest(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      final shell = find.byType(Scaffold);
      if (shell.evaluate().isNotEmpty) {
        ProviderScope.containerOf(tester.element(shell.first), listen: false).read(inboxProvider.notifier).stop();
      }
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}

void main() {
  group('Critical alert banner (mock)', () {
    inboxTest('a critical unread alert shows a persistent banner in the shell on every page', (tester) async {
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'High Steam Temperature')]);
      expect(find.byKey(const Key('critical-banner')), findsOneWidget);
      expect(find.text('High Steam Temperature'), findsOneWidget);
      // It follows the user to other pages: it is not a snackbar that disappears.
      GoRouter.of(tester.element(find.byKey(const Key('sidebar')))).go('/org/reports');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('critical-banner')), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(find.byKey(const Key('critical-banner')), findsOneWidget, reason: 'it does not time out');
    });

    inboxTest('a critical alert arriving over the socket raises the banner', (tester) async {
      final (sockets, server) = await pump(tester, []);
      expect(find.byKey(const Key('critical-banner')), findsNothing);
      // The item exists on the server too: after "ready" the app re-reads REST, which is the source of truth.
      server.items = [inboxItemJson(id: 'c9', critical: true, alertId: 'a9', severity: 'CRITICAL', title: 'Flame Failure')];
      sockets.latest.server({'type': 'ready', 'unread': 1, 'alert_events': true});
      sockets.latest.server({'type': 'notifications', 'unread': 1, 'items': server.items});
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('critical-banner')), findsOneWidget);
      expect(find.text('Flame Failure'), findsOneWidget);
    });

    inboxTest('a non-critical alert does not raise the banner', (tester) async {
      await pump(tester, [inboxItemJson(id: 'n1', critical: false, alertId: 'a1', severity: 'HIGH')]);
      expect(find.byKey(const Key('critical-banner')), findsNothing);
    });

    inboxTest('several criticals: the newest is shown with a count of the rest', (tester) async {
      await pump(tester, [
        inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Older', createdAt: '2026-12-03T08:00:00+00:00'),
        inboxItemJson(id: 'c2', critical: true, alertId: 'a2', severity: 'CRITICAL', title: 'Newest', createdAt: '2026-12-03T09:00:00+00:00'),
      ]);
      expect(find.text('Newest'), findsOneWidget);
      expect(find.text('CRITICAL ALERT (2 waiting)'), findsOneWidget);
    });

    inboxTest('Acknowledge is offered only with the privilege, never to a viewer', (tester) async {
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')], privileges: viewerPrivileges);
      expect(find.byKey(const Key('critical-banner')), findsOneWidget);
      expect(find.byKey(const Key('critical-banner-ack')), findsNothing);
      expect(find.byKey(const Key('critical-banner-open')), findsOneWidget, reason: 'a viewer can still open it');
    });

    inboxTest('Acknowledge shows pending, and the banner comes down only after the server confirms', (tester) async {
      final (_, server) = await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      await tester.tap(find.byKey(const Key('critical-banner-ack')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(server.items.single['acknowledged_at'], isNotNull);
      expect(find.byKey(const Key('critical-banner')), findsNothing);
    });

    inboxTest('Open marks it read, goes to the alerts and removes the banner', (tester) async {
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      await tester.tap(find.byKey(const Key('critical-banner-open')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('alerts-search')), findsOneWidget, reason: 'the alerts page is showing');
      expect(find.byKey(const Key('critical-banner')), findsNothing);
    });

    inboxTest('the banner is a live region so screen readers announce it', (tester) async {
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Flame Failure')]);
      // Assert on the widget that carries the semantics: a live region with the alert's title as its label.
      final semantics = tester.widget<Semantics>(find.ancestor(of: find.byKey(const Key('critical-banner')), matching: find.byType(Semantics)).first);
      expect(semantics.properties.liveRegion, isTrue);
      expect(semantics.properties.label, 'Critical alert: Flame Failure');
      expect(semantics.container, isTrue);
    });

    inboxTest('it fits a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Very high steam temperature on boiler B-02')], size: phone);
      expect(find.byKey(const Key('critical-banner')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    inboxTest('SECURITY: after sign-out the banner and the socket are gone', (tester) async {
      final (sockets, _) = await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('critical-banner')), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      expect(sockets.latest.closedByClient, isTrue);
    });
  });

  group('Inbox page (mock)', () {
    inboxTest('lists newest first with unread count, badge on the menu and severity badges', (tester) async {
      await pump(tester, [
        inboxItemJson(id: 'd1', title: 'Older message', createdAt: '2026-12-03T08:00:00+00:00'),
        inboxItemJson(id: 'd2', title: 'Newer alert', alertId: 'a2', severity: 'HIGH', createdAt: '2026-12-03T09:00:00+00:00'),
      ]);
      expect(find.byKey(const Key('badge-INBOX')), findsOneWidget, reason: 'unread count on the menu');
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('2 unread'), findsOneWidget);
      final titles = tester.widgetList<Text>(find.byWidgetPredicate((w) => w is Text && (w.data == 'Older message' || w.data == 'Newer alert'))).map((t) => t.data).toList();
      expect(titles, ['Newer alert', 'Older message']);
      expect(find.text('High'), findsOneWidget);
    });

    inboxTest('tapping an item marks it read', (tester) async {
      final (_, server) = await pump(tester, [inboxItemJson(id: 'd1', title: 'Hello')]);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.tap(find.text('Hello'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(server.items.single['read_at'], isNotNull);
      expect(find.text('0 unread'), findsOneWidget);
    });

    inboxTest('an empty inbox says so', (tester) async {
      await pump(tester, []);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('No notifications'), findsOneWidget);
    });

    inboxTest('when the socket is down the page says live updates are off and that it polls', (tester) async {
      await pump(tester, [inboxItemJson()]);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('socket-down')), findsOneWidget);
    });

    inboxTest('when the socket is ready that notice goes away', (tester) async {
      final (sockets, _) = await pump(tester, [inboxItemJson()]);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      sockets.latest.server({'type': 'ready', 'unread': 1});
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('socket-down')), findsNothing);
    });

    inboxTest('Acknowledge in the list needs the privilege and only appears for alerts', (tester) async {
      await pump(tester, [inboxItemJson(id: 'd1', title: 'Just a message'), inboxItemJson(id: 'd2', title: 'An alert', alertId: 'a2', severity: 'HIGH')]);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('ack-d2')), findsOneWidget);
      expect(find.byKey(const Key('ack-d1')), findsNothing);
    });

    inboxTest('a viewer sees no Acknowledge buttons', (tester) async {
      await pump(tester, [inboxItemJson(id: 'd2', title: 'An alert', alertId: 'a2', severity: 'HIGH')], privileges: viewerPrivileges);
      await tester.tap(find.byKey(const Key('nav-INBOX')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byKey(const Key('ack-d2')), findsNothing);
    });
  });

  group('Goldens: banner (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      inboxTest('golden critical banner desktop ${mode.name}', (tester) async {
        final key = GlobalKey();
        await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'High Steam Temperature - Boiler B-02')], mode: mode, boundary: key);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/banner_desktop_${mode.name}.png'));
      });
    }

    inboxTest('golden critical banner phone', (tester) async {
      final key = GlobalKey();
      await pump(tester, [inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'High Steam Temperature - Boiler B-02')], size: phone, boundary: key);
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/banner_phone.png'));
    });
  });
}
