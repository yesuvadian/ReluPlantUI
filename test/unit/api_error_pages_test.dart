// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';
import 'package:relu_plant/shared/pages/error_page.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('Error, offline and access-denied pages (mock)', () {
    testWidgets('a server error shows text, the request reference and a working retry', (tester) async {
      var retried = 0;
      await tester.pumpWidget(host(ErrorPage(
        error: const ApiError(status: 500, code: 'INTERNAL_ERROR', message: 'INTERNAL_ERROR', requestId: 'req-42'),
        onRetry: () => retried++,
      )));
      expect(find.byKey(const Key('error-message')), findsOneWidget);
      expect(find.text('The server had a problem. Try again shortly.'), findsOneWidget);
      expect(find.text('Reference: req-42'), findsOneWidget);
      await tester.tap(find.byKey(const Key('error-retry')));
      expect(retried, 1);
    });

    testWidgets('a network error becomes the offline page', (tester) async {
      await tester.pumpWidget(host(ErrorPage(error: const ApiError(status: 0, code: 'NETWORK_ERROR', message: ''), onRetry: () {})));
      expect(find.byKey(const Key('offline-title')), findsOneWidget);
      expect(find.byKey(const Key('offline-retry')), findsOneWidget);
      expect(find.textContaining('out of date'), findsNothing, reason: 'the specific network text is shown instead');
    });

    testWidgets('a timeout is also offline', (tester) async {
      await tester.pumpWidget(host(const ErrorPage(error: ApiError(status: 0, code: 'TIMEOUT', message: ''))));
      expect(find.byKey(const Key('offline-title')), findsOneWidget);
    });

    testWidgets('403 shows access denied, not a crash', (tester) async {
      await tester.pumpWidget(host(const ErrorPage(error: ApiError(status: 403, code: 'PRIVILEGE_REQUIRED', message: 'X'))));
      expect(find.byKey(const Key('access-denied')), findsOneWidget);
    });

    testWidgets('404 reads as "not available to you"', (tester) async {
      await tester.pumpWidget(host(const ErrorPage(error: ApiError(status: 404, code: 'DEVICE_NOT_FOUND', message: 'DEVICE_NOT_FOUND'))));
      expect(find.text('This is not available to you.'), findsOneWidget);
    });

    testWidgets('no retry button when no retry is given', (tester) async {
      await tester.pumpWidget(host(const ErrorPage(error: ApiError(status: 500, code: 'X', message: 'X'))));
      expect(find.byKey(const Key('error-retry')), findsNothing);
    });

    testWidgets('offline page never claims data is current', (tester) async {
      await tester.pumpWidget(host(const OfflinePage()));
      expect(find.textContaining('may be out of date'), findsOneWidget);
    });
  });
}
