// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:relu_plant/app/appearance/theme_preference.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fixtures.dart';
import '../support/scripted_adapter.dart';
import '../support/shell_harness.dart';

/// A server for My settings: /me, /me/contacts and friends.
class Me {
  Me({List<Map<String, Object?>>? contacts}) : contacts = contacts ?? [];
  String? name;
  List<Map<String, Object?>> contacts;
  String? wrongCode;
  bool refuseNameChange = false;

  Future<ScriptedReply> call(dynamic o) async {
    final p = o.path as String;
    final m = o.method as String;
    if (m == 'PATCH' && p == '/me') {
      if (refuseNameChange) return ScriptedReply(422, envelope('NAME_REQUIRED'));
      name = (o.data as Map)['name'] as String;
      return ScriptedReply(200, {'name': name});
    }
    if (m == 'GET' && p == '/me/contacts') return ScriptedReply(200, contacts);
    if (m == 'POST' && p == '/me/contacts') {
      final d = o.data as Map;
      final c = {'id': 'c-${d['channel']}', 'channel': d['channel'], 'address': 'x***@demo.local', 'verified': false, 'opted_out': false, 'consent_at': '2026-12-03T09:00:00+00:00'};
      contacts = [...contacts.where((e) => e['channel'] != d['channel']), c];
      return ScriptedReply(201, c);
    }
    final verify = RegExp(r'^/me/contacts/([^/]+)/verify$').firstMatch(p);
    if (verify != null) {
      if ((o.data as Map)['code'] != '123456') return ScriptedReply(422, envelope('WRONG_CODE'));
      contacts = [for (final c in contacts) c['id'] == verify.group(1) ? {...c, 'verified': true} : c];
      return ScriptedReply(200, contacts.firstWhere((c) => c['id'] == verify.group(1)));
    }
    final opt = RegExp(r'^/me/contacts/([^/]+)/opt-out$').firstMatch(p);
    if (opt != null) {
      contacts = [for (final c in contacts) c['id'] == opt.group(1) ? {...c, 'opted_out': (o.data as Map)['opted_out']} : c];
      return ScriptedReply(200, contacts.firstWhere((c) => c['id'] == opt.group(1)));
    }
    if (m == 'DELETE' && p.startsWith('/me/contacts/')) {
      contacts = [for (final c in contacts) if (c['id'] != p.split('/').last) c];
      return const ScriptedReply(204);
    }
    return const ScriptedReply(404);
  }
}

Future<(Me, ProviderContainer)> open(WidgetTester tester, {Me? me, Size size = desktop, bool platform = false, GlobalKey? boundary, ThemeMode mode = ThemeMode.light}) async {
  SharedPreferences.setMockInitialValues({});
  me ??= Me();
  await pumpShell(tester, modules: platform ? platformModules : orgModules, home: platform ? 'SUPER_ADMIN_DASHBOARD' : 'ORG_ADMIN_DASHBOARD', size: size, mode: mode, boundary: boundary, privileges: orgPrivileges, adapter: ScriptedAdapter(me.call), email: 'dev.orgadmin@demo.local');
  final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('sidebar')).evaluate().isNotEmpty ? find.byKey(const Key('sidebar')) : find.byType(Scaffold).first));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/profile');
  await tester.pumpAndSettle();
  return (me, c);
}

Future<void> settleRest(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('My settings (mock)', () {
    testWidgets('shows the email (read only), the name, password, appearance, contacts and the app version', (tester) async {
      await open(tester);
      await settleRest(tester);
      expect(find.byKey(const Key('settings-email')), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('settings-email'))).enabled, isFalse);
      expect(find.text('Managed by your administrator'), findsOneWidget);
      expect(find.byKey(const Key('settings-name')), findsOneWidget);
      expect(find.byKey(const Key('settings-change-password')), findsOneWidget);
      expect(find.byKey(const Key('settings-theme')), findsOneWidget);
      expect(find.text('Notification contacts'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('settings-version')), 200, scrollable: find.descendant(of: find.byKey(const Key('settings-list')), matching: find.byType(Scrollable)).first);
      expect(find.byKey(const Key('settings-version')), findsOneWidget);
      expect(find.textContaining('Version'), findsOneWidget);
    });

    testWidgets('there is no organization Settings or technical configuration on this page (section 4.2)', (tester) async {
      await open(tester);
      await settleRest(tester);
      for (final forbidden in ['Theme editor', 'Branding', 'Threshold', 'Rule', 'Organization settings']) {
        expect(find.textContaining(forbidden), findsNothing, reason: forbidden);
      }
    });

    testWidgets('a Super Admin has no notification contacts section', (tester) async {
      await open(tester, platform: true);
      await settleRest(tester);
      expect(find.text('Notification contacts'), findsNothing);
      expect(find.byKey(const Key('settings-name')), findsOneWidget);
    });

    testWidgets('saving the name sends it trimmed and shows Saved only after the backend confirms', (tester) async {
      final (me, c) = await open(tester);
      await settleRest(tester);
      await tester.enterText(find.byKey(const Key('settings-name')), '  Priya Raman  ');
      await tester.tap(find.byKey(const Key('settings-name-save')));
      await settleRest(tester);
      expect(me.name, 'Priya Raman');
      expect(find.text('Saved.'), findsOneWidget);
      expect(c.read(sessionProvider).name, 'Priya Raman');
    });

    testWidgets('an empty name is refused locally without calling the API', (tester) async {
      final (me, _) = await open(tester);
      await settleRest(tester);
      await tester.enterText(find.byKey(const Key('settings-name')), '   ');
      await tester.tap(find.byKey(const Key('settings-name-save')));
      await tester.pump();
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(me.name, isNull);
    });

    testWidgets('a name the server refuses shows its message and is not claimed as saved', (tester) async {
      final me = Me()..refuseNameChange = true;
      final (_, c) = await open(tester, me: me);
      await settleRest(tester);
      await tester.enterText(find.byKey(const Key('settings-name')), 'Someone');
      await tester.tap(find.byKey(const Key('settings-name-save')));
      await settleRest(tester);
      expect(find.text('Saved.'), findsNothing);
      expect(c.read(sessionProvider).name, isNull);
    });

    testWidgets('Change password opens the page without the forced wording and returns', (tester) async {
      await open(tester);
      await settleRest(tester);
      await tester.ensureVisible(find.byKey(const Key('settings-change-password')));
      await tester.tap(find.byKey(const Key('settings-change-password')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-password-title')), findsOneWidget);
      expect(find.text('Choose a new password.'), findsOneWidget);
      expect(find.byKey(const Key('change-password-signout')), findsNothing, reason: 'a voluntary change has no sign-out shortcut');
    });
  });

  group('Appearance (mock)', () {
    testWidgets('choosing Dark switches the theme at once without leaving the page, and saves it', (tester) async {
      final (_, c) = await open(tester);
      await settleRest(tester);
      await tester.ensureVisible(find.byKey(const Key('settings-theme')));
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(c.read(themeModeProvider), ThemeMode.dark);
      expect(Theme.of(tester.element(find.byKey(const Key('settings-list')))).brightness, Brightness.dark);
      expect(find.byKey(const Key('settings-list')), findsOneWidget, reason: 'still on the same page');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ThemePreference.key), 'dark');
    });

    testWidgets('switching theme keeps what the user typed', (tester) async {
      await open(tester);
      await settleRest(tester);
      await tester.enterText(find.byKey(const Key('settings-name')), 'Half typed');
      await tester.ensureVisible(find.byKey(const Key('settings-theme')));
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(find.text('Half typed'), findsOneWidget);
    });
  });

  group('Contacts (mock)', () {
    Map<String, Object?> contact({String channel = 'EMAIL', bool verified = false, bool optedOut = false}) =>
        {'id': 'c-$channel', 'channel': channel, 'address': 'd***@demo.local', 'verified': verified, 'opted_out': optedOut, 'consent_at': '2026-12-03T09:00:00+00:00'};

    testWidgets('an empty list says so; Add stays disabled until there is an address and consent', (tester) async {
      await open(tester);
      await settleRest(tester);
      expect(find.byKey(const Key('contacts-empty')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('contact-add')));
      expect(tester.widget<FilledButton>(find.byKey(const Key('contact-add'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('contact-address')), 'me@demo.local');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(const Key('contact-add'))).onPressed, isNull, reason: 'consent is required (the API answers CONSENT_REQUIRED)');
      await tester.tap(find.byKey(const Key('contact-consent')));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(const Key('contact-add'))).onPressed, isNotNull);
    });

    testWidgets('adding sends channel, address and consent, then lists the contact as not verified', (tester) async {
      final (me, _) = await open(tester);
      await settleRest(tester);
      await tester.ensureVisible(find.byKey(const Key('contact-address')));
      await tester.enterText(find.byKey(const Key('contact-address')), 'me@demo.local');
      await tester.tap(find.byKey(const Key('contact-consent')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('contact-add')));
      await tester.tap(find.byKey(const Key('contact-add')));
      await settleRest(tester);
      await settleRest(tester);
      expect(me.contacts.single['channel'], 'EMAIL');
      expect(find.text('Not verified'), findsOneWidget);
      expect(find.byKey(const Key('verify-EMAIL')), findsOneWidget);
    });

    testWidgets('verifying with the right code makes it active; a wrong code is refused with a message', (tester) async {
      final me = Me(contacts: [contact()]);
      await open(tester, me: me);
      await settleRest(tester);
      await tester.ensureVisible(find.byKey(const Key('verify-EMAIL')));
      await tester.tap(find.byKey(const Key('verify-EMAIL')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('code-field')), '000000');
      await tester.tap(find.byKey(const Key('code-submit')));
      await tester.pumpAndSettle();
      await settleRest(tester);
      expect(me.contacts.single['verified'], isFalse);
      expect(find.byKey(const Key('contacts-action-error')), findsOneWidget);

      await tester.tap(find.byKey(const Key('verify-EMAIL')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('code-field')), '123456');
      await tester.tap(find.byKey(const Key('code-submit')));
      await tester.pumpAndSettle();
      await settleRest(tester);
      await settleRest(tester);
      expect(me.contacts.single['verified'], isTrue);
      expect(find.text('Verified'), findsOneWidget);
    });

    testWidgets('a verified contact can be switched off and on (opt out), and removed', (tester) async {
      final me = Me(contacts: [contact(verified: true)]);
      await open(tester, me: me);
      await settleRest(tester);
      await tester.ensureVisible(find.byKey(const Key('notify-EMAIL')));
      await tester.tap(find.byKey(const Key('notify-EMAIL')));
      await settleRest(tester);
      await settleRest(tester);
      expect(me.contacts.single['opted_out'], isTrue);
      expect(find.text('Verified, notifications stopped'), findsOneWidget);
      await tester.tap(find.byKey(const Key('remove-EMAIL')));
      await settleRest(tester);
      await settleRest(tester);
      expect(me.contacts, isEmpty);
      expect(find.byKey(const Key('contacts-empty')), findsOneWidget);
    });

    testWidgets('an unverified contact has no notification switch (it cannot receive anything yet)', (tester) async {
      await open(tester, me: Me(contacts: [contact()]));
      await settleRest(tester);
      expect(find.byKey(const Key('notify-EMAIL')), findsNothing);
    });

    testWidgets('the page fits a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, me: Me(contacts: [contact(verified: true)]), size: phone);
      await settleRest(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Goldens: settings (mock)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('golden my settings desktop ${mode.name}', (tester) async {
        final key = GlobalKey();
        await open(tester, me: Me(contacts: [contact(verified: true), contact(channel: 'SMS')]), boundary: key, mode: mode);
        await settleRest(tester);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/settings_desktop_${mode.name}.png'));
      });
    }
  });
}

Map<String, Object?> contact({String channel = 'EMAIL', bool verified = false, bool optedOut = false}) =>
    {'id': 'c-$channel', 'channel': channel, 'address': 'd***@demo.local', 'verified': verified, 'opted_out': optedOut, 'consent_at': '2026-12-03T09:00:00+00:00'};
