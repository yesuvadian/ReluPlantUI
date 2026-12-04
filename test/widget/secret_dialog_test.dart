// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/utilities/clipboard_secret.dart';
import 'package:relu_plant/design_system/feedback/secret_dialog.dart';

import '../support/component_harness.dart';

const secret = 'dev-Zk3Q9xT0aLm7UyB2';

/// A page with a button that opens the dialog, and a way to see whether it returned.
class Opener extends StatelessWidget {
  const Opener({super.key, this.onClosed, this.clipboard});
  final VoidCallback? onClosed;
  final SecretClipboard? clipboard;

  @override
  Widget build(BuildContext context) => ElevatedButton(
        key: const Key('open'),
        onPressed: () async {
          await showSecretOnceDialog(context, title: 'Device key', secret: secret, warning: 'This key is shown once. Copy it now.', clipboard: clipboard);
          onClosed?.call();
        },
        child: const Text('Register'),
      );
}

void main() {
  late List<String?> clipboard;

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String?);
        return null;
      }
      if (call.method == 'Clipboard.getData') return {'text': clipboard.isEmpty ? null : clipboard.last};
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  group('Copy-once secret dialog (mock)', () {
    testWidgets('SECURITY: the secret starts hidden and only shows on request', (tester) async {
      await pumpAt(tester, host(const Opener()));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsNothing);
      expect(find.byKey(const Key('secret-warning')), findsOneWidget);
      await tester.tap(find.byKey(const Key('secret-reveal')));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsOneWidget);
      await tester.tap(find.byKey(const Key('secret-reveal')));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsNothing, reason: 'it can be hidden again');
    });

    testWidgets('Copy puts the secret on the clipboard and says so', (tester) async {
      await pumpAt(tester, host(Opener(clipboard: SecretClipboard(clearAfter: const Duration(hours: 1)))));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('secret-copy')));
      await tester.pump();
      expect(clipboard, [secret]);
      expect(find.text('Copied'), findsOneWidget);
      // The clear timer is part of the behaviour: let it run so the test ends with nothing pending.
      await tester.pump(const Duration(hours: 1, seconds: 1));
    });

    testWidgets('SECURITY: the clipboard is cleared after the timeout if it still holds the secret', (tester) async {
      await tester.runAsync(() async {
        final c = SecretClipboard(clearAfter: const Duration(milliseconds: 50));
        await c.copy(secret);
        expect(clipboard.last, secret);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(clipboard.last, '', reason: 'the secret did not stay in the clipboard');
      });
    });

    testWidgets('SECURITY: if the user copied something else meanwhile, it is left alone', (tester) async {
      await tester.runAsync(() async {
        final c = SecretClipboard(clearAfter: const Duration(milliseconds: 50));
        await c.copy(secret);
        clipboard.add('something the user copied later');
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(clipboard.last, 'something the user copied later');
      });
    });

    testWidgets('Done stays disabled until the user confirms they saved the key', (tester) async {
      await pumpAt(tester, host(const Opener()));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('secret-done'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('secret-confirm')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('secret-done'))).onPressed, isNotNull);
    });

    testWidgets('SECURITY: tapping outside does not dismiss it, so the key cannot be lost by accident', (tester) async {
      await pumpAt(tester, host(const Opener()));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('secret-warning')), findsOneWidget);
    });

    testWidgets('SECURITY: after Done the secret is gone from the widget tree', (tester) async {
      var closed = false;
      await pumpAt(tester, host(Opener(onClosed: () => closed = true)));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('secret-reveal')));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsOneWidget);
      await tester.tap(find.byKey(const Key('secret-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('secret-done')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(find.text(secret), findsNothing);
      expect(find.byKey(const Key('secret-value')), findsNothing);
    });

    testWidgets('it fits a phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAt(tester, host(const Opener()), size: const Size(360, 640));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
