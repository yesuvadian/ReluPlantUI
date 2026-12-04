// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../core/utilities/clipboard_secret.dart';

/// Shows a secret exactly once (device keys from registration, key rotation and Excel import). The secret is
/// held only by this dialog: it is never stored, cached or logged, and it is dropped when the dialog closes.
/// Returns after the user confirms they saved it; closing without confirming asks for confirmation first.
Future<void> showSecretOnceDialog(
  BuildContext context, {
  required String title,
  required String secret,
  required String warning,
  SecretClipboard? clipboard,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SecretDialog(title: title, secret: secret, warning: warning, clipboard: clipboard ?? SecretClipboard()),
  );
}

class _SecretDialog extends StatefulWidget {
  const _SecretDialog({required this.title, required this.secret, required this.warning, required this.clipboard});

  final String title;
  final String secret;
  final String warning;
  final SecretClipboard clipboard;

  @override
  State<_SecretDialog> createState() => _SecretDialogState();
}

class _SecretDialogState extends State<_SecretDialog> {
  bool _revealed = false;
  bool _copied = false;
  bool _confirmed = false;

  String get _masked => '\u2022' * 24;

  Future<void> _copy() async {
    await widget.clipboard.copy(widget.secret);
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      // Scrolls, so the warning, key and confirmation stay reachable on a small screen or with large text.
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: theme.colorScheme.errorContainer, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Icon(Icons.warning_amber, color: theme.colorScheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(child: Text(widget.warning, key: const Key('secret-warning'), style: TextStyle(color: theme.colorScheme.onErrorContainer))),
            ]),
          ),
          const SizedBox(height: 16),
          SelectableText(_revealed ? widget.secret : _masked, key: const Key('secret-value'), style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(key: const Key('secret-reveal'), onPressed: () => setState(() => _revealed = !_revealed), icon: Icon(_revealed ? Icons.visibility_off : Icons.visibility), label: Text(_revealed ? 'Hide' : 'Show')),
            FilledButton.tonalIcon(key: const Key('secret-copy'), onPressed: _copy, icon: Icon(_copied ? Icons.check : Icons.copy), label: Text(_copied ? 'Copied' : 'Copy')),
          ]),
          const SizedBox(height: 8),
          CheckboxListTile(
            key: const Key('secret-confirm'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _confirmed,
            onChanged: (v) => setState(() => _confirmed = v ?? false),
            title: const Text('I have saved this key. It cannot be shown again.'),
          ),
        ])),
      ),
      actions: [
        FilledButton(key: const Key('secret-done'), onPressed: _confirmed ? () => Navigator.of(context).pop() : null, child: const Text('Done')),
      ],
    );
  }
}
