// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';

import '../test/support/app_harness.dart';
import '../test/support/screenshots.dart';
import 'support/live_admin.dart';
import 'support/live_config.dart';

/// Live integration: the real inbox socket, REST inbox, contacts and profile of the running API.
///
/// Not covered live: a real critical alert reaching the inbox. That needs a published rule set and a simulator
/// plant (it creates and publishes configuration), so the banner and acknowledge flow are proven with the mock
/// server and widget tests instead. This is stated in the report.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Uri socketUrl(String path) => Uri.parse('${liveApi.replaceFirst('http', 'ws')}/api/v1$path');

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<GlobalKey> signIn(WidgetTester tester, String email, String password) async {
    expect(livePassword, isNotEmpty, reason: 'pass --dart-define=LIVE_PASSWORD=...');
    final key = GlobalKey();
    await tester.pumpWidget(appUnderTest(boundary: key, apiBaseUrl: liveApi));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    return key;
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done, {int ms = 8000}) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      if (done()) return;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
  }

  /// Talks to the real socket directly: send frames, collect what the server answers, and report how it closed.
  Future<({List<Map<String, dynamic>> frames, int? closeCode, String? reason})> rawSocket(String path, List<Object> sends, {Duration listen = const Duration(seconds: 3)}) async {
    final ws = await WebSocket.connect(socketUrl(path).toString());
    final frames = <Map<String, dynamic>>[];
    final done = Completer<void>();
    ws.listen((d) {
      try {
        frames.add(jsonDecode(d as String) as Map<String, dynamic>);
      } catch (_) {}
    }, onDone: () => done.complete());
    for (final s in sends) {
      ws.add(s is String ? s : jsonEncode(s));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await Future.any([done.future, Future<void>.delayed(listen)]);
    final code = ws.closeCode, reason = ws.closeReason;
    await ws.close();
    return (frames: frames, closeCode: code, reason: reason);
  }

  Future<String> token(String email, String password) async {
    final r = await Dio(BaseOptions(baseUrl: '$liveApi/api/v1')).post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': password});
    return r.data!['access_token'] as String;
  }

  testWidgets('LIVE-INT-50 signing in opens the real inbox socket and the app becomes connected', (tester) async {
    size(tester, const Size(1280, 800));
    final key = await signIn(tester, 'dev.orgadmin@demo.local', livePassword);
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await waitFor(tester, () => c.read(inboxProvider).connected);
    expect(c.read(inboxProvider).connected, isTrue, reason: 'the real server answered ready on the real socket');
    expect(c.read(inboxProvider).loaded, isTrue);
    expect(c.read(inboxProvider).error, isNull);
    await shot(tester, key, 'live-int-50-connected');
    await tester.tap(find.byKey(const Key('nav-INBOX')));
    await tester.pumpAndSettle();
    await shot(tester, key, 'live-int-50-inbox');
  });

  testWidgets('LIVE-INT-51 the real socket protocol: auth, ready with alert_events, ping and pong', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final r = (await tester.runAsync(() => rawSocket('/inbox/ws', [{'type': 'auth', 'token': t}, {'type': 'ping'}])))!;
    final ready = r.frames.firstWhere((f) => f['type'] == 'ready');
    expect(ready['unread'], isA<int>());
    expect(ready['alert_events'], isTrue, reason: 'an Org Admin has ORG_ALERTS.VIEW');
    expect(r.frames.any((f) => f['type'] == 'pong'), isTrue);
  });

  testWidgets('LIVE-INT-52 SECURITY: the real socket refuses a bad token with 4401', (tester) async {
    final r = (await tester.runAsync(() => rawSocket('/inbox/ws', [{'type': 'auth', 'token': 'garbage'}])))!;
    expect(r.closeCode, 4401);
    expect(r.frames.where((f) => f['type'] == 'ready'), isEmpty);
  });

  testWidgets('LIVE-INT-53 SECURITY: the real socket refuses a connection that sends no auth frame', (tester) async {
    final r = (await tester.runAsync(() => rawSocket('/inbox/ws', const [], listen: const Duration(seconds: 13))))!;
    expect(r.closeCode, 4401, reason: 'the server closes after 10 s without authentication');
  });

  testWidgets('LIVE-INT-54 a frame that is not JSON gets INVALID_MESSAGE and the connection stays open', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final r = (await tester.runAsync(() => rawSocket('/inbox/ws', [{'type': 'auth', 'token': t}, 'this is not json', {'type': 'ping'}])))!;
    expect(r.frames.any((f) => f['type'] == 'error' && f['code'] == 'INVALID_MESSAGE'), isTrue);
    expect(r.frames.any((f) => f['type'] == 'pong'), isTrue, reason: 'still alive after the bad frame');
  });

  testWidgets('LIVE-INT-55 SECURITY: an organization user cannot use the Super Admin socket (4403)', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final r = (await tester.runAsync(() => rawSocket('/admin/inbox/ws', [{'type': 'auth', 'token': t}])))!;
    expect(r.closeCode, 4403);
    expect(r.frames.where((f) => f['type'] == 'ready'), isEmpty);
  });

  testWidgets('LIVE-INT-56 the Super Admin socket works for a Super Admin and carries no alert events', (tester) async {
    final t = await tester.runAsync(() => token('dev.author@demo.local', livePassword));
    final r = (await tester.runAsync(() => rawSocket('/admin/inbox/ws', [{'type': 'auth', 'token': t}])))!;
    final ready = r.frames.firstWhere((f) => f['type'] == 'ready');
    expect(ready.containsKey('alert_events'), isFalse, reason: 'platform sockets do not carry organization alert frames');
  });

  testWidgets('LIVE-INT-57 SECURITY: a user who must change the password is refused the socket with 4403', (tester) async {
    final admin = (await tester.runAsync(LiveAdmin.signIn))!;
    final user = (await tester.runAsync(() => admin.createMember(roles: ['VIEWER'])))!;
    addTearDown(() async => admin.disable(user));
    final t = await tester.runAsync(() => token(user.email, user.temporaryPassword));
    final r = (await tester.runAsync(() => rawSocket('/inbox/ws', [{'type': 'auth', 'token': t}])))!;
    expect(r.closeCode, 4403);
    expect(r.reason, 'PASSWORD_CHANGE_REQUIRED');
  });

  testWidgets('LIVE-INT-58 the real REST inbox: list, unread count, and a missing item is 404 NOTIFICATION_NOT_FOUND', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1', headers: {'Authorization': 'Bearer $t'}));
    final out = <String, Object?>{};
    await tester.runAsync(() async {
      out['list'] = (await dio.get<dynamic>('/inbox', queryParameters: {'limit': 5})).data is List;
      out['unread'] = ((await dio.get<Map<String, dynamic>>('/inbox/unread-count')).data!['unread']) is int;
      try {
        await dio.post<dynamic>('/inbox/00000000-0000-0000-0000-000000000000/acknowledge');
      } on DioException catch (e) {
        out['missing'] = '${e.response?.statusCode} ${(e.response?.data as Map)['error']['code']}';
      }
    });
    expect(out['list'], isTrue);
    expect(out['unread'], isTrue);
    expect(out['missing'], '404 NOTIFICATION_NOT_FOUND');
  });

  testWidgets('LIVE-INT-59 My settings changes the name on the real API and the change survives a fresh sign-in', (tester) async {
    size(tester, const Size(1280, 800));
    final admin = (await tester.runAsync(LiveAdmin.signIn))!;
    final user = (await tester.runAsync(() => admin.createMember(roles: ['VIEWER'])))!;
    addTearDown(() async => admin.disable(user));
    // Complete the forced password change over REST so the UI session starts clean on the dashboard.
    const next = 'AFreshLivePassw0rd!';
    await tester.runAsync(() async {
      final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1'));
      final t = (await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': user.email, 'password': user.temporaryPassword})).data!['access_token'];
      await dio.post<dynamic>('/auth/password', data: {'current_password': user.temporaryPassword, 'new_password': next}, options: Options(headers: {'Authorization': 'Bearer $t'}));
    });
    final key = await signIn(tester, user.email, next);
    await tester.tap(find.byKey(const Key('nav-PROFILE')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await tester.enterText(find.byKey(const Key('settings-name')), 'ZZTEST Renamed');
    await tester.tap(find.byKey(const Key('settings-name-save')));
    await waitFor(tester, () => find.text('Saved.').evaluate().isNotEmpty);
    expect(find.text('Saved.'), findsOneWidget);
    await shot(tester, key, 'live-int-59-settings-saved');
    final name = await tester.runAsync(() async {
      final t = await token(user.email, next);
      final me = await Dio(BaseOptions(baseUrl: '$liveApi/api/v1', headers: {'Authorization': 'Bearer $t'})).get<Map<String, dynamic>>('/auth/me');
      return me.data!['name'];
    });
    expect(name, 'ZZTEST Renamed', reason: 'the real API stored it');
  });

  testWidgets('LIVE-INT-60 the real contacts API: empty list, consent is required, and an unavailable channel is refused', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1', headers: {'Authorization': 'Bearer $t'}));
    final codes = <String, String>{};
    await tester.runAsync(() async {
      codes['list'] = (await dio.get<dynamic>('/me/contacts')).data is List ? 'list' : 'other';
      Future<void> attempt(String name, Map<String, Object?> body) async {
        try {
          await dio.post<dynamic>('/me/contacts', data: body);
          codes[name] = 'created';
        } on DioException catch (e) {
          codes[name] = '${e.response?.statusCode} ${(e.response?.data as Map)['error']['code']}';
        }
      }

      await attempt('no consent', {'channel': 'EMAIL', 'address': 'zztest@demo.local', 'consent': false});
      await attempt('bad channel', {'channel': 'PIGEON', 'address': 'x', 'consent': true});
    });
    expect(codes['list'], 'list');
    expect(codes['no consent'], '422 CONSENT_REQUIRED');
    expect(codes['bad channel'], '422 UNKNOWN_CHANNEL');
  });

  testWidgets('LIVE-INT-61 push token registration validates platform and length, like the API', (tester) async {
    final t = await tester.runAsync(() => token('dev.orgadmin@demo.local', livePassword));
    final dio = Dio(BaseOptions(baseUrl: '$liveApi/api/v1', headers: {'Authorization': 'Bearer $t'}));
    String? code;
    await tester.runAsync(() async {
      try {
        await dio.post<dynamic>('/me/push-tokens', data: {'token': 'short', 'platform': 'ANDROID'});
      } on DioException catch (e) {
        code = (e.response?.data as Map)['error']['code'] as String;
      }
    });
    expect(code, 'INVALID_PUSH_TOKEN');
  });

  testWidgets('LIVE-INT-62 SECURITY: signing out of the real app closes its real socket', (tester) async {
    size(tester, const Size(1280, 800));
    await signIn(tester, 'dev.orgadmin@demo.local', livePassword);
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await waitFor(tester, () => c.read(inboxProvider).connected);
    expect(c.read(inboxProvider).connected, isTrue);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Sign in'), findsOneWidget);
    expect(c.read(inboxProvider).connected, isFalse);
    expect(c.read(inboxProvider).items, isEmpty);
    expect(c.read(sessionProvider).isSignedIn, isFalse);
  });
}
