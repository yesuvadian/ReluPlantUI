// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/appearance/theme_preference.dart';
import '../../../app/session/session_controller.dart';
import '../../../core/errors/api_error.dart';
import '../../../design_system/feedback/state_views.dart';
import '../../authentication/presentation/change_password_page.dart';
import '../data/profile_repository.dart';

final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final i = await PackageInfo.fromPlatform();
    return '${i.version} (${i.buildNumber})';
  } catch (_) {
    return 'unknown';
  }
});

final contactsProvider = FutureProvider.autoDispose<List<Contact>>((ref) => ref.watch(profileRepositoryProvider).contacts());

/// My settings (both apps): name, password, appearance and, for organization users, notification contacts.
/// There is no organization Settings screen: this page is personal only (section 4.2).
class MySettingsPage extends ConsumerStatefulWidget {
  const MySettingsPage({super.key});

  @override
  ConsumerState<MySettingsPage> createState() => _MySettingsPageState();
}

class _MySettingsPageState extends ConsumerState<MySettingsPage> {
  late final TextEditingController _name;
  bool _saving = false;
  String? _nameError;
  String? _nameSaved;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: ref.read(sessionProvider).name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// 1 to 200 characters after trimming, like the API.
  static String? validateName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter your name.';
    if (v.length > 200) return 'Use at most 200 characters.';
    return null;
  }

  Future<void> _saveName() async {
    final problem = validateName(_name.text);
    if (problem != null) {
      setState(() => _nameError = problem);
      return;
    }
    setState(() {
      _saving = true;
      _nameError = null;
      _nameSaved = null;
    });
    try {
      final name = _name.text.trim();
      await ref.read(profileRepositoryProvider).updateName(name);
      ref.read(sessionProvider.notifier).nameChanged(name); // only after the backend confirmed
      setState(() => _nameSaved = 'Saved.');
    } on ApiError catch (e) {
      setState(() => _nameError = e.userMessage);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final mode = ref.watch(themeModeProvider);
    final version = ref.watch(appVersionProvider);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(key: const Key('settings-list'), padding: const EdgeInsets.all(16), children: [
          Text('Profile', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(key: const Key('settings-email'), controller: TextEditingController(text: session.email ?? ''), readOnly: true, enabled: false, decoration: const InputDecoration(labelText: 'Email', helperText: 'Managed by your administrator')),
          const SizedBox(height: 12),
          TextField(key: const Key('settings-name'), controller: _name, decoration: InputDecoration(labelText: 'Name', errorText: _nameError, helperText: _nameSaved), onSubmitted: (_) => _saveName()),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: FilledButton(key: const Key('settings-name-save'), onPressed: _saving ? null : _saveName, child: Text(_saving ? 'Saving...' : 'Save name'))),
          const Divider(height: 32),
          Text('Password', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton(key: const Key('settings-change-password'), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChangePasswordPage(forced: false))), child: const Text('Change password'))),
          const Divider(height: 32),
          Text('Appearance', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            key: const Key('settings-theme'),
            segments: const [
              ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode)),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode)),
              ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.settings_suggest)),
            ],
            selected: {mode},
            onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
          ),
          if (!session.isPlatform) ...[
            const Divider(height: 32),
            Text('Notification contacts', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Alerts can also reach you by email, SMS or WhatsApp. A contact must be verified first.', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            const ContactsSection(),
          ],
          const Divider(height: 32),
          Text('About', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Version ${version.valueOrNull ?? '...'}', key: const Key('settings-version')),
        ]),
      ),
    );
  }
}

/// Add, verify, opt out of and remove notification contacts.
class ContactsSection extends ConsumerStatefulWidget {
  const ContactsSection({super.key});

  @override
  ConsumerState<ContactsSection> createState() => _ContactsSectionState();
}

class _ContactsSectionState extends ConsumerState<ContactsSection> {
  String _channel = 'EMAIL';
  final _address = TextEditingController();
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      ref.invalidate(contactsProvider);
    } on ApiError catch (e) {
      setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() => _run(() async {
        await ref.read(profileRepositoryProvider).addContact(channel: _channel, address: _address.text.trim(), consent: _consent);
        _address.clear();
        setState(() => _consent = false);
      });

  Future<void> _verify(Contact c) async {
    final code = await showDialog<String>(context: context, builder: (_) => const _CodeDialog());
    if (code == null) return;
    await _run(() => ref.read(profileRepositoryProvider).verifyContact(c.id, code));
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactsProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      contacts.when(
        loading: () => const LoadingView(),
        error: (e, _) => Text(e is ApiError ? e.userMessage : 'Could not load contacts.', key: const Key('contacts-error')),
        data: (list) => list.isEmpty
            ? const Text('No contacts yet.', key: Key('contacts-empty'))
            : Column(children: [
                for (final c in list)
                  ListTile(
                    key: Key('contact-${c.channel}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(switch (c.channel) { 'EMAIL' => Icons.email_outlined, 'SMS' => Icons.sms_outlined, _ => Icons.chat_outlined }),
                    title: Text('${c.channel}  ${c.address}'),
                    subtitle: Text(!c.verified ? 'Not verified' : c.optedOut ? 'Verified, notifications stopped' : 'Verified'),
                    trailing: Wrap(children: [
                      if (!c.verified) TextButton(key: Key('verify-${c.channel}'), onPressed: _busy ? null : () => _verify(c), child: const Text('Enter code')),
                      if (c.verified)
                        Switch(
                          key: Key('notify-${c.channel}'),
                          value: !c.optedOut,
                          onChanged: _busy ? null : (on) => _run(() => ref.read(profileRepositoryProvider).setOptOut(c.id, optedOut: !on)),
                        ),
                      IconButton(key: Key('remove-${c.channel}'), tooltip: 'Remove', icon: const Icon(Icons.delete_outline), onPressed: _busy ? null : () => _run(() => ref.read(profileRepositoryProvider).removeContact(c.id))),
                    ]),
                  ),
              ]),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        DropdownButton<String>(
          key: const Key('contact-channel'),
          value: _channel,
          items: const [DropdownMenuItem(value: 'EMAIL', child: Text('Email')), DropdownMenuItem(value: 'SMS', child: Text('SMS')), DropdownMenuItem(value: 'WHATSAPP', child: Text('WhatsApp'))],
          onChanged: (v) => setState(() => _channel = v ?? 'EMAIL'),
        ),
        SizedBox(width: 240, child: TextField(key: const Key('contact-address'), controller: _address, decoration: const InputDecoration(labelText: 'Address or number', isDense: true))),
      ]),
      CheckboxListTile(
        key: const Key('contact-consent'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _consent,
        onChanged: (v) => setState(() => _consent = v ?? false),
        title: const Text('I agree to receive notifications on this contact.'),
      ),
      if (_error != null) Text(_error!, key: const Key('contacts-action-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      Align(alignment: Alignment.centerLeft, child: FilledButton.tonal(key: const Key('contact-add'), onPressed: _busy || !_consent || _address.text.trim().isEmpty ? null : _add, child: Text(_busy ? 'Working...' : 'Add and send code'))),
    ]);
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Enter the 6-digit code'),
        content: TextField(key: const Key('code-field'), controller: _code, keyboardType: TextInputType.number, maxLength: 6, autofocus: true, decoration: const InputDecoration(labelText: 'Code')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(key: const Key('code-submit'), onPressed: () => Navigator.of(context).pop(_code.text.trim()), child: const Text('Verify')),
        ],
      );
}

/// Exposes name validation to tests.
abstract final class MySettingsPageTestHook {
  static String? validateName(String v) => _MySettingsPageState.validateName(v);
}
