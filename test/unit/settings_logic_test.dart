// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/appearance/theme_preference.dart';
import 'package:relu_plant/features/profile/data/profile_repository.dart';
import 'package:relu_plant/features/profile/presentation/my_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../support/app_harness.dart';
import '../support/scripted_adapter.dart';

void main() {
  group('Theme preference (mock)', () {
    test('Light is the default and invalid values fall back to Light', () {
      expect(ThemePreference.parse(null), ThemeMode.light);
      expect(ThemePreference.parse('purple'), ThemeMode.light);
      expect(ThemePreference.parse(''), ThemeMode.light);
    });

    test('valid values round trip', () {
      for (final m in ThemeMode.values) {
        expect(ThemePreference.parse(ThemePreference.encode(m)), m);
      }
    });

    test('the choice survives a restart (a new container reads what was saved)', () async {
      SharedPreferences.setMockInitialValues({});
      final a = ProviderContainer();
      await a.read(themeModeProvider.notifier).set(ThemeMode.dark);
      a.dispose();
      final b = ProviderContainer();
      addTearDown(b.dispose);
      b.read(themeModeProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(b.read(themeModeProvider), ThemeMode.dark);
    });

    test('an invalid stored value is ignored on start', () async {
      SharedPreferences.setMockInitialValues({ThemePreference.key: 'neon'});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(themeModeProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(themeModeProvider), ThemeMode.light);
    });

    test('switching applies at once, before it is saved', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final done = c.read(themeModeProvider.notifier).set(ThemeMode.system);
      expect(c.read(themeModeProvider), ThemeMode.system);
      await done;
    });
  });

  group('Name validation (mock)', () {
    test('1 to 200 characters after trimming, like the API', () {
      expect(MySettingsPageTestHook.validateName(''), 'Enter your name.');
      expect(MySettingsPageTestHook.validateName('   '), 'Enter your name.');
      expect(MySettingsPageTestHook.validateName('A'), isNull);
      expect(MySettingsPageTestHook.validateName('A' * 200), isNull);
      expect(MySettingsPageTestHook.validateName('A' * 201), 'Use at most 200 characters.');
    });
  });

  group('Contacts repository (mock)', () {
    Map<String, Object?> contact({String channel = 'EMAIL', bool verified = false, bool optedOut = false}) =>
        {'id': 'c-$channel', 'channel': channel, 'address': 'd***@demo.local', 'verified': verified, 'opted_out': optedOut, 'consent_at': '2026-12-03T09:00:00+00:00'};

    test('list maps masked addresses and states', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(200, [contact(verified: true), contact(channel: 'SMS', optedOut: true, verified: true)]));
      final list = await ProfileRepository(dioWith(a)).contacts();
      expect(list.first.active, isTrue);
      expect(list.last.active, isFalse, reason: 'opted out');
      expect(list.first.address, 'd***@demo.local');
    });

    test('an unverified contact is not active', () {
      expect(Contact.fromJson(contact()).active, isFalse);
    });

    test('add sends the channel, address and consent', () async {
      final a = ScriptedAdapter((o) => ScriptedReply(201, contact()));
      await ProfileRepository(dioWith(a)).addContact(channel: 'EMAIL', address: 'd@demo.local', consent: true);
      expect(a.requests.single.data, {'channel': 'EMAIL', 'address': 'd@demo.local', 'consent': true});
    });

    test('verify, opt out and remove call the right endpoints', () async {
      final a = ScriptedAdapter((o) => o.method == 'DELETE' ? const ScriptedReply(204) : ScriptedReply(200, contact(verified: true)));
      final repo = ProfileRepository(dioWith(a));
      await repo.verifyContact('c1', '123456');
      await repo.setOptOut('c1', optedOut: true);
      await repo.removeContact('c1');
      expect(a.requests.map((r) => '${r.method} ${r.path}'), ['POST /me/contacts/c1/verify', 'POST /me/contacts/c1/opt-out', 'DELETE /me/contacts/c1']);
      expect(a.requests[0].data, {'code': '123456'});
      expect(a.requests[1].data, {'opted_out': true});
    });

    test('API refusals are typed (wrong code, consent, channel not available)', () async {
      for (final code in ['WRONG_CODE', 'CONSENT_REQUIRED', 'CHANNEL_NOT_AVAILABLE', 'CODE_EXPIRED']) {
        final a = ScriptedAdapter((o) => ScriptedReply(422, envelope(code)));
        await expectLater(ProfileRepository(dioWith(a)).verifyContact('c', '000000'), throwsA(predicate((e) => e.toString().contains(code))), reason: code);
      }
    });

    test('push token registration returns the id used to revoke it at sign-out', () async {
      final a = ScriptedAdapter((o) => const ScriptedReply(201, {'id': 'pt-1', 'platform': 'ANDROID'}));
      final id = await ProfileRepository(dioWith(a)).registerPushToken(token: 'x' * 20, platform: 'ANDROID');
      expect(id, 'pt-1');
    });
  });
}
