// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/services.dart';

/// Copies a secret to the clipboard and schedules it to be cleared, because a device key must not sit in the
/// clipboard indefinitely. The clipboard is cleared only if it still holds this secret (the user may have copied
/// something else since).
class SecretClipboard {
  SecretClipboard({this.clearAfter = const Duration(seconds: 60)});

  final Duration clearAfter;

  Future<void> copy(String secret) async {
    await Clipboard.setData(ClipboardData(text: secret));
    Future<void>.delayed(clearAfter, () async {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == secret) await Clipboard.setData(const ClipboardData(text: ''));
    });
  }
}
