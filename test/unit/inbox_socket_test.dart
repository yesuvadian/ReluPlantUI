// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/features/notifications/domain/inbox_models.dart';
import 'package:relu_plant/infrastructure/realtime/inbox_socket.dart';

import '../support/fake_socket.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('Socket frames (mock)', () {
    test('ready carries the unread count and whether alert frames are available', () {
      final e = parseFrame('{"type":"ready","unread":3,"alert_events":true}') as SocketReady;
      expect(e.unread, 3);
      expect(e.alertEvents, isTrue);
      expect((parseFrame('{"type":"ready","unread":0}') as SocketReady).alertEvents, isFalse);
    });

    test('notifications carry inbox items with alert id and severity', () {
      const frame = '{"type":"notifications","unread":1,"items":[{"delivery_id":"d1","organization_id":"o","event_id":"ALERT_GENERATED:a1","title":"T","body":"B","critical":true,"selected_audience":"X","created_at":"2026-12-03T09:00:00+00:00","read_at":null,"acknowledged_at":null,"alert_id":"a1","severity":"CRITICAL"}]}';
      final e = parseFrame(frame) as SocketNotifications;
      expect(e.items.single.alertId, 'a1');
      expect(e.items.single.severity, 'CRITICAL');
      expect(e.items.single.critical, isTrue);
      expect(e.unread, 1);
    });

    test('alert frames are mapped to alert events', () {
      final e = (parseFrame('{"type":"alert","event":"ESCALATED","at":"2026-12-03T09:00:00+00:00","alert":{"id":"a1","device_name":"Boiler B-02","severity":"CRITICAL","critical":true,"status":"ACTIVE","title":"T"}}') as SocketAlert).event;
      expect(e.event, 'ESCALATED');
      expect(e.raisesBanner, isTrue);
      expect(e.deviceName, 'Boiler B-02');
    });

    test('only opened and escalated critical alerts raise the banner; acknowledged and resolved clear it', () {
      AlertEvent ev(String event, bool critical) => AlertEvent(event: event, alertId: 'a', deviceName: '', severity: '', critical: critical, status: '', title: '');
      expect(ev('OPENED', true).raisesBanner, isTrue);
      expect(ev('OPENED', false).raisesBanner, isFalse, reason: 'a non-critical alert is a list update, not a banner');
      expect(ev('UPDATED', true).raisesBanner, isFalse);
      expect(ev('ACKNOWLEDGED', true).clearsBanner, isTrue);
      expect(ev('RESOLVED', true).clearsBanner, isTrue);
    });

    test('pong, error and unknown frames are ignored, never fatal', () {
      expect(parseFrame('{"type":"pong"}'), isNull);
      expect(parseFrame('{"type":"error","code":"INVALID_MESSAGE"}'), isNull);
      expect(parseFrame('{"type":"something_new"}'), isNull);
    });

    test('garbage is ignored: not JSON, binary, a JSON list, an empty string', () {
      expect(parseFrame('not json'), isNull);
      expect(parseFrame(<int>[1, 2, 3]), isNull);
      expect(parseFrame('[1,2]'), isNull);
      expect(parseFrame(''), isNull);
      expect(parseFrame(null), isNull);
    });

    test('a malformed notifications item is dropped by the socket, which keeps working (it must not crash the stream)', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call);
      final events = <SocketEvent>[];
      s.events.listen(events.add);
      s.start();
      await settle();
      f.latest.server({'type': 'notifications', 'items': [{'nope': 1}], 'unread': 1});
      f.latest.server({'type': 'ready', 'unread': 4});
      await settle();
      expect(events.whereType<SocketNotifications>(), isEmpty);
      expect(events.whereType<SocketReady>().single.unread, 4, reason: 'later frames still arrive');
      await s.dispose();
    });
  });

  group('Backoff (mock)', () {
    test('doubles from one second and is capped', () {
      final r = Random(1);
      expect(backoffFor(0, random: r).inSeconds, inInclusiveRange(1, 2));
      expect(backoffFor(1, random: r).inSeconds, inInclusiveRange(2, 3));
      expect(backoffFor(3, random: r).inSeconds, inInclusiveRange(8, 10));
      expect(backoffFor(20, random: r).inSeconds, inInclusiveRange(60, 75), reason: 'capped at a minute plus jitter');
    });

    test('jitter spreads clients so they do not reconnect in step', () {
      final waits = {for (var i = 0; i < 40; i++) backoffFor(4).inMilliseconds};
      expect(waits.length, greaterThan(5));
    });
  });

  group('InboxSocket connection (mock)', () {
    test('authenticates with the token as the first frame', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/api/v1/inbox/ws'), tokenProvider: () => 'tok-1', connect: f.call);
      s.start();
      await settle();
      expect(f.latest.sent.first, {'type': 'auth', 'token': 'tok-1'});
      expect(f.urls.single.path, '/api/v1/inbox/ws');
      await s.dispose();
    });

    test('SECURITY: the token is read at each connect, never kept', () async {
      final f = FakeSocketFactory();
      var token = 'old';
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => token, connect: f.call, maxBackoff: const Duration(milliseconds: 10));
      s.start();
      await settle();
      token = 'new';
      s.reconnectNow();
      await settle();
      expect(f.sockets.length, 2);
      expect(f.sockets[1].sent.first['token'], 'new');
      await s.dispose();
    });

    test('server frames arrive as events', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call);
      final events = <SocketEvent>[];
      s.events.listen(events.add);
      s.start();
      await settle();
      f.latest.server({'type': 'ready', 'unread': 2, 'alert_events': true});
      f.latest.server(alertFrame('OPENED'));
      await settle();
      expect(events.whereType<SocketReady>().single.unread, 2);
      expect(events.whereType<SocketAlert>().single.event.event, 'OPENED');
      await s.dispose();
    });

    test('a bad frame is dropped and the connection keeps working', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call);
      final events = <SocketEvent>[];
      s.events.listen(events.add);
      s.start();
      await settle();
      f.latest.serverRaw('garbage');
      f.latest.server({'type': 'ready', 'unread': 1});
      await settle();
      expect(events.whereType<SocketReady>(), hasLength(1));
      await s.dispose();
    });

    test('ping keeps the connection alive', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call, pingEvery: const Duration(milliseconds: 30));
      s.start();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(f.latest.sentTypes, contains('ping'));
      await s.dispose();
    });

    test('a dropped connection reconnects with backoff and counts attempts; ready resets the count', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call, maxBackoff: const Duration(milliseconds: 20), random: Random(1));
      s.start();
      await settle();
      await f.latest.serverClose(1006);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(f.sockets.length, greaterThanOrEqualTo(2), reason: 'it reconnected');
      f.latest.server({'type': 'ready', 'unread': 0});
      await settle();
      expect(s.attempts, 0);
      await s.dispose();
    });

    test('4401 (token expired) asks for a fresh token instead of just failing', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call, maxBackoff: const Duration(milliseconds: 20));
      final events = <SocketEvent>[];
      s.events.listen(events.add);
      s.start();
      await settle();
      await f.latest.serverClose(4401, 'TOKEN_EXPIRED');
      await settle();
      expect(events.whereType<SocketNeedsFreshToken>(), hasLength(1));
      await s.dispose();
    });

    test('SECURITY: 4403 (password change required) stops reconnecting until told to', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call, maxBackoff: const Duration(milliseconds: 10));
      final events = <SocketEvent>[];
      s.events.listen(events.add);
      s.start();
      await settle();
      await f.latest.serverClose(4403);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(events.whereType<SocketBlocked>(), hasLength(1));
      expect(f.sockets.length, 1, reason: 'no reconnect storm against a server that keeps refusing');
      s.reconnectNow();
      await settle();
      expect(f.sockets.length, 2, reason: 'after the password change it can reconnect');
      await s.dispose();
    });

    test('with no token it does not connect, it waits and retries', () async {
      final f = FakeSocketFactory();
      String? token;
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => token, connect: f.call, maxBackoff: const Duration(milliseconds: 20));
      s.start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(f.sockets, isEmpty);
      token = 'now';
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(f.sockets, isNotEmpty);
      await s.dispose();
    });

    test('SECURITY: stop closes the socket and no retry or ping follows (logout)', () async {
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', connect: f.call, pingEvery: const Duration(milliseconds: 20), maxBackoff: const Duration(milliseconds: 10));
      s.start();
      await settle();
      final first = f.latest;
      await s.stop();
      expect(first.closedByClient, isTrue);
      final sentBefore = first.sent.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(f.sockets.length, 1, reason: 'no reconnect after stop');
      expect(first.sent.length, sentBefore, reason: 'no ping after stop');
      expect(s.isRunning, isFalse);
      await s.stop(); // twice is safe
      await s.dispose();
    });

    test('a connect that throws is treated as a dropped connection, not a crash', () async {
      var calls = 0;
      final f = FakeSocketFactory();
      final s = InboxSocket(url: Uri.parse('ws://x/ws'), tokenProvider: () => 't', maxBackoff: const Duration(milliseconds: 10), connect: (u) {
        calls++;
        if (calls == 1) throw StateError('no route');
        return f.call(u);
      });
      s.start();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(f.sockets, isNotEmpty, reason: 'the second attempt connected');
      await s.dispose();
    });
  });
}
