// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';
import 'package:relu_plant/infrastructure/realtime/inbox_socket.dart';

import '../support/fake_socket.dart';
import '../support/fixtures.dart';
import '../support/rig.dart';
import '../support/scripted_adapter.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

/// An inbox server in memory: GET /inbox, unread-count, read and acknowledge.
class InboxServer {
  InboxServer(List<Map<String, Object?>> items) : items = [...items];
  List<Map<String, Object?>> items;
  int lists = 0;
  Completer<void>? holdAck;
  bool failAck = false;

  /// Alert ids the platform has recorded as acknowledged (what `POST /org/alerts/{id}/acknowledge` does).
  final List<String> alertAcks = [];
  String? alertAckError;

  Future<ScriptedReply> handle(RequestOptions o) async {
    final p = o.path;
    if (o.method == 'GET' && p == '/inbox') {
      lists++;
      return ScriptedReply(200, items);
    }
    if (p == '/inbox/unread-count') return ScriptedReply(200, {'unread': items.where((i) => i['read_at'] == null).length});
    final alert = RegExp(r'^/org/alerts/([^/]+)/acknowledge$').firstMatch(p);
    if (alert != null && o.method == 'POST') {
      await holdAck?.future;
      if (failAck) return ScriptedReply(500, envelope('INTERNAL_ERROR'));
      if (alertAckError != null) return ScriptedReply(409, envelope(alertAckError!));
      alertAcks.add(alert.group(1)!);
      return ScriptedReply(200, {'id': alert.group(1), 'status': 'ACTIVE'});
    }
    final m = RegExp(r'^/inbox/([^/]+)/(read|acknowledge)$').firstMatch(p);
    if (m != null && o.method == 'POST') {
      if (m.group(2) == 'acknowledge') {
        await holdAck?.future;
        if (failAck) return ScriptedReply(500, envelope('INTERNAL_ERROR'));
      }
      final i = items.indexWhere((x) => x['delivery_id'] == m.group(1));
      if (i < 0) return ScriptedReply(404, envelope('NOTIFICATION_NOT_FOUND'));
      const now = '2026-12-03T10:00:00+00:00';
      items[i] = {...items[i], 'read_at': items[i]['read_at'] ?? now, if (m.group(2) == 'acknowledge') 'acknowledged_at': now};
      return ScriptedReply(200, items[i]);
    }
    return const ScriptedReply(404);
  }
}

class Harness {
  Harness(List<Map<String, Object?>> items, {bool platform = false}) : server = InboxServer(items) {
    adapter = ScriptedAdapter(server.handle);
    rig = Rig(adapter)..signIn();
    rig.container.read(sessionProvider.notifier).signedIn(
          accessToken: 'access-1', refreshToken: 'refresh-1', expiresInSeconds: 900, email: 'a@b.c',
          modules: platform ? platformModules : orgModules, privileges: orgPrivileges);
    sockets = FakeSocketFactory();
    socket = InboxSocket(url: Uri.parse('ws://x/api/v1/inbox/ws'), tokenProvider: () => rig.session.accessToken, connect: sockets.call, maxBackoff: const Duration(milliseconds: 10));
  }

  final InboxServer server;
  late final ScriptedAdapter adapter;
  late final Rig rig;
  late final FakeSocketFactory sockets;
  late final InboxSocket socket;

  InboxController get ctl => rig.container.read(inboxProvider.notifier);
  InboxState get state => rig.container.read(inboxProvider);

  Future<void> start() async {
    await ctl.start(socket: socket);
    await settle();
  }

  void dispose() => rig.dispose();
}

void main() {
  group('InboxController (mock)', () {
    test('start reads the inbox over REST and opens the socket', () async {
      final h = Harness([inboxItemJson(id: 'd1'), inboxItemJson(id: 'd2', createdAt: '2026-12-03T08:00:00+00:00')]);
      addTearDown(h.dispose);
      await h.start();
      expect(h.state.items.map((i) => i.deliveryId), ['d1', 'd2']);
      expect(h.state.unread, 2);
      expect(h.state.loaded, isTrue);
      expect(h.sockets.sockets, hasLength(1));
      expect(h.sockets.latest.sent.first['type'], 'auth');
    });

    test('ready marks the socket connected and triggers a REST re-read (REST is the source of truth)', () async {
      final h = Harness([inboxItemJson()]);
      addTearDown(h.dispose);
      await h.start();
      final before = h.server.lists;
      h.sockets.latest.server({'type': 'ready', 'unread': 1, 'alert_events': true});
      await settle();
      expect(h.state.connected, isTrue);
      expect(h.server.lists, before + 1, reason: 'frames missed while disconnected are recovered');
    });

    test('a new notification from the socket appears at the top without duplicates', () async {
      final h = Harness([inboxItemJson(id: 'd1', createdAt: '2026-12-03T08:00:00+00:00')]);
      addTearDown(h.dispose);
      await h.start();
      final frame = {'type': 'notifications', 'unread': 2, 'items': [inboxItemJson(id: 'd9', title: 'New one', createdAt: '2026-12-03T09:30:00+00:00'), inboxItemJson(id: 'd1')]};
      h.sockets.latest.server(frame);
      await settle();
      expect(h.state.items.map((i) => i.deliveryId), ['d9', 'd1'], reason: 'd1 was already there');
      expect(h.state.unread, 2);
    });

    test('a critical unacknowledged alert keeps the banner up until it is acknowledged', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'High Steam Temperature')]);
      addTearDown(h.dispose);
      await h.start();
      expect(h.state.critical.single.title, 'High Steam Temperature');
      final err = await h.ctl.acknowledge('c1');
      expect(err, isNull);
      expect(h.state.critical, isEmpty, reason: 'acknowledged: the banner comes down');
    });

    test('REGRESSION (found with live data): once an alert recovered, neither its recovery nor its opening raises the banner', () async {
      // Exactly what the real API returned for the simulator plant: the opening and the recovery are both critical.
      final h = Harness([
        {...inboxItemJson(id: 'opened', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Boiler 1 water temperature high', createdAt: '2026-12-03T09:00:00+00:00')},
        {...inboxItemJson(id: 'recovered', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Recovered: Boiler 1 water temperature high', createdAt: '2026-12-03T09:01:00+00:00'), 'event_id': 'ALERT_RECOVERED:a1'},
      ]);
      addTearDown(h.dispose);
      await h.start();
      expect(h.state.critical, isEmpty, reason: 'the problem is over; a red banner with an Acknowledge button would be wrong');
    });

    test('a different alert that is still open keeps the banner even if another one recovered', () async {
      final h = Harness([
        inboxItemJson(id: 'open2', critical: true, alertId: 'a2', severity: 'CRITICAL', title: 'Still burning', createdAt: '2026-12-03T09:05:00+00:00'),
        {...inboxItemJson(id: 'rec1', critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Recovered: other', createdAt: '2026-12-03T09:01:00+00:00'), 'event_id': 'ALERT_RECOVERED:a1'},
      ]);
      addTearDown(h.dispose);
      await h.start();
      expect(h.state.critical.single.title, 'Still burning');
    });

    test('REGRESSION (found with a real alert): acknowledging a critical notification acknowledges the ALERT on the platform, not only the inbox item', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'alert-77', severity: 'CRITICAL', title: 'Boiler 2 water temperature high')]);
      addTearDown(h.dispose);
      await h.start();
      expect(await h.ctl.acknowledge('c1'), isNull);
      expect(h.server.alertAcks, ['alert-77'], reason: 'the real platform only counts the alert as handled once the alert itself is acknowledged');
      expect(h.adapter.count('POST', '/inbox/c1/acknowledge'), 1, reason: 'and the notification is marked handled too');
      expect(h.state.critical, isEmpty);
    });

    test('REGRESSION: if the alert acknowledge fails, the notification is NOT acknowledged and the banner stays', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'alert-77', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      h.server.failAck = true;
      await h.start();
      final err = await h.ctl.acknowledge('c1');
      expect(err?.status, 500);
      expect(h.adapter.count('POST', '/inbox/c1/acknowledge'), 0, reason: 'never mark it handled when the alert was not');
      expect(h.state.critical, isNotEmpty);
    });

    test('someone else already acknowledged the alert: the user is told and the banner comes down', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'alert-77', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      h.server.alertAckError = 'ALERT_ALREADY_ACKNOWLEDGED';
      await h.start();
      final err = await h.ctl.acknowledge('c1');
      expect(err?.code, 'ALERT_ALREADY_ACKNOWLEDGED');
      expect(h.state.critical, isEmpty, reason: 'it is handled, by someone else');
    });

    test('a notification that is not about an alert is acknowledged in the inbox only', () async {
      final h = Harness([inboxItemJson(id: 'm1', critical: true, title: 'Plain message')]);
      addTearDown(h.dispose);
      await h.start();
      await h.ctl.acknowledge('m1');
      expect(h.server.alertAcks, isEmpty);
      expect(h.adapter.count('POST', '/inbox/m1/acknowledge'), 1);
    });

    test('RACE (found by the mock integration test): a slow REST read that started before a socket notification must not erase it', () async {
      // The inbox is read when the socket says "ready". That read is answered with a snapshot taken BEFORE the alert
      // existed, and the answer arrives AFTER the socket already delivered the alert. The old snapshot must not win.
      final gate = Completer<void>();
      var snapshot = <Map<String, Object?>>[];
      final server = InboxServer([]);
      final adapter = ScriptedAdapter((o) async {
        if (o.method == 'GET' && o.path == '/inbox') {
          final taken = [...snapshot];
          await gate.future; // the response is held up on the way back
          return ScriptedReply(200, taken);
        }
        return server.handle(o);
      });
      final rig = Rig(adapter)..signIn();
      rig.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules);
      addTearDown(rig.dispose);
      final sockets = FakeSocketFactory();
      final socket = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: sockets.call);
      final started = rig.container.read(inboxProvider.notifier).start(socket: socket);
      await settle();
      // The alert is created and pushed while the REST read is still in flight.
      final item = inboxItemJson(id: 'late', critical: true, alertId: 'a9', severity: 'CRITICAL', title: 'Arrived on the socket');
      snapshot = [item];
      sockets.latest.server({'type': 'notifications', 'unread': 1, 'items': [item]});
      await settle();
      expect(rig.container.read(inboxProvider).critical, hasLength(1), reason: 'the socket delivered it');
      snapshot = [];
      gate.complete();
      await started;
      await settle();
      expect(rig.container.read(inboxProvider).critical, hasLength(1), reason: 'an older REST snapshot must not wipe out what the socket delivered');
    });

    test('the banner is for critical items only', () async {
      final h = Harness([inboxItemJson(id: 'n1', critical: false, alertId: 'a1', severity: 'HIGH')]);
      addTearDown(h.dispose);
      await h.start();
      expect(h.state.critical, isEmpty);
    });

    test('opening a critical item (mark read) also takes the banner down', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      await h.start();
      await h.ctl.markRead('c1');
      expect(h.state.critical, isEmpty);
      expect(h.state.unread, 0);
    });

    test('SAFETY: acknowledge reports success only after the backend confirms, and shows a pending state meanwhile', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      h.server.holdAck = Completer<void>();
      await h.start();
      final pending = h.ctl.acknowledge('c1');
      await settle();
      expect(h.state.pendingAcknowledge, {'c1'});
      expect(h.state.items.single.isAcknowledged, isFalse, reason: 'nothing claimed before the server answered');
      expect(h.state.critical, isNotEmpty, reason: 'the banner stays until it is real');
      h.server.holdAck!.complete();
      await pending;
      expect(h.state.pendingAcknowledge, isEmpty);
      expect(h.state.items.single.isAcknowledged, isTrue);
    });

    test('SAFETY: a second acknowledge while one is running sends nothing', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      h.server.holdAck = Completer<void>();
      await h.start();
      final a = h.ctl.acknowledge('c1');
      await settle();
      await h.ctl.acknowledge('c1');
      await settle();
      // The first request is still held at the platform; the second must have sent nothing at all.
      expect(h.adapter.count('POST', '/org/alerts/a1/acknowledge'), 1, reason: 'one alert acknowledge, not two');
      h.server.holdAck!.complete();
      await a;
      expect(h.adapter.count('POST', '/org/alerts/a1/acknowledge'), 1);
      expect(h.adapter.count('POST', '/inbox/c1/acknowledge'), 1);
    });

    test('SAFETY: a failed acknowledge is returned as an error, the banner stays, nothing is claimed', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      h.server.failAck = true;
      await h.start();
      final err = await h.ctl.acknowledge('c1');
      expect(err?.status, 500);
      expect(h.state.items.single.isAcknowledged, isFalse);
      expect(h.state.critical, isNotEmpty);
      expect(h.state.pendingAcknowledge, isEmpty, reason: 'the button is usable again');
    });

    test('alert frames are kept (newest first) and bounded', () async {
      final h = Harness([]);
      addTearDown(h.dispose);
      await h.start();
      for (var i = 0; i < InboxController.maxAlertEvents + 25; i++) {
        h.sockets.latest.server(alertFrame('UPDATED', id: 'a$i'));
      }
      await settle();
      expect(h.state.alertEvents, hasLength(InboxController.maxAlertEvents), reason: 'a long-running screen cannot grow without limit');
      expect(h.state.alertEvents.first.alertId, 'a${InboxController.maxAlertEvents + 24}');
    });

    test('a dropped socket flips to disconnected; polling then refreshes over REST', () async {
      final h = Harness([inboxItemJson()]);
      addTearDown(h.dispose);
      h.ctl.pollEvery = const Duration(milliseconds: 40);
      await h.start();
      h.sockets.latest.server({'type': 'ready', 'unread': 1});
      await settle();
      expect(h.state.connected, isTrue);
      await h.sockets.latest.serverClose(1006);
      await settle();
      expect(h.state.connected, isFalse);
      final before = h.server.lists;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(h.server.lists, greaterThan(before), reason: 'the fallback poll runs only while the socket is down');
    });

    test('polling does not run while the socket is up', () async {
      final h = Harness([inboxItemJson()]);
      addTearDown(h.dispose);
      h.ctl.pollEvery = const Duration(milliseconds: 40);
      await h.start();
      h.sockets.latest.server({'type': 'ready', 'unread': 1});
      await settle();
      final before = h.server.lists;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(h.server.lists, before);
    });

    test('4401 refreshes the token once and reconnects with the new one', () async {
      final h = Harness([inboxItemJson()]);
      addTearDown(h.dispose);
      var refreshed = false;
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') {
          refreshed = true;
          return ScriptedReply(200, tokenBody(access: 'access-2', refresh: 'refresh-2'));
        }
        return h.server.handle(o);
      });
      final rig = Rig(adapter)..signIn();
      rig.container.read(sessionProvider.notifier).signedIn(accessToken: 'access-1', refreshToken: 'refresh-1', expiresInSeconds: 900, email: 'a', modules: orgModules);
      final sockets = FakeSocketFactory();
      final socket = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => rig.session.accessToken, connect: sockets.call, maxBackoff: const Duration(milliseconds: 500));
      await rig.container.read(inboxProvider.notifier).start(socket: socket);
      await settle();
      await sockets.latest.serverClose(4401, 'TOKEN_EXPIRED');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(refreshed, isTrue);
      expect(sockets.sockets.length, greaterThanOrEqualTo(2));
      expect(sockets.latest.sent.first['token'], 'access-2', reason: 'the new token, not the expired one');
      rig.dispose();
    });

    test('SECURITY: sign-out stops the socket and clears the inbox (no data of the previous user remains)', () async {
      final h = Harness([inboxItemJson(id: 'c1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      addTearDown(h.dispose);
      await h.start();
      final first = h.sockets.latest;
      expect(h.state.items, isNotEmpty);
      await h.rig.container.read(sessionProvider.notifier).signOut();
      await settle();
      expect(first.closedByClient, isTrue);
      expect(h.state.items, isEmpty);
      expect(h.state.critical, isEmpty);
      expect(h.state.unread, 0);
      expect(h.state.loaded, isFalse);
    });

    test('a REST failure keeps the last items and records the error (stale, not blank)', () async {
      var down = false;
      final server = InboxServer([inboxItemJson(id: 'd1', critical: true, alertId: 'a1', severity: 'CRITICAL')]);
      final adapter = ScriptedAdapter((o) => down ? Future.value(ScriptedReply(503, envelope('UNAVAILABLE'))) : server.handle(o));
      final rig = Rig(adapter);
      addTearDown(rig.dispose);
      rig.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules);
      final f = FakeSocketFactory();
      final ctl = rig.container.read(inboxProvider.notifier);
      await ctl.start(socket: InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call));
      await settle();
      down = true;
      await ctl.refresh();
      final s = rig.container.read(inboxProvider);
      expect(s.items, hasLength(1), reason: 'the last good inbox stays on screen');
      expect(s.error?.status, 503);
      expect(s.critical, isNotEmpty, reason: 'a failed refresh must not hide a critical alert');
      expect(s.lastUpdated, isNotNull, reason: 'so the view can say how old it is');
    });

    test('two refreshes at once make one request (never two reads for the same screen)', () async {
      final server = InboxServer([inboxItemJson()]);
      final adapter = ScriptedAdapter((o) async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return server.handle(o);
      });
      final rig = Rig(adapter);
      addTearDown(rig.dispose);
      rig.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: orgModules);
      final ctl = rig.container.read(inboxProvider.notifier);
      await Future.wait([ctl.refresh(), ctl.refresh(), ctl.refresh()]);
      expect(server.lists, 1);
    });

    test('Super Admins use the admin inbox endpoints and socket', () async {
      final paths = <String>[];
      final adapter = ScriptedAdapter((o) {
        paths.add(o.path);
        return o.path.endsWith('unread-count') ? const ScriptedReply(200, {'unread': 0}) : const ScriptedReply(200, <Object?>[]);
      });
      final rig = Rig(adapter);
      addTearDown(rig.dispose);
      rig.container.read(sessionProvider.notifier).signedIn(accessToken: 't', refreshToken: 'r', email: 'a', modules: platformModules);
      final f = FakeSocketFactory();
      final controller = rig.container.read(inboxProvider.notifier);
      final socket = InboxSocket(url: Uri.parse('ws://x/api/v1/admin/inbox/ws'), tokenProvider: () => 't', connect: f.call);
      await controller.start(socket: socket);
      await settle();
      expect(paths, containsAll(['/admin/inbox', '/admin/inbox/unread-count']));
      expect(f.urls.single.path, '/api/v1/admin/inbox/ws');
    });
  });
}
