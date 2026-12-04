// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/theme/app_theme.dart';

/// A themed host for one component at a given size and brightness, wrapped in a RepaintBoundary for goldens.
Widget host(Widget child, {ThemeMode mode = ThemeMode.light, GlobalKey? boundary, double? width}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      home: RepaintBoundary(
        key: boundary,
        child: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: width == null ? child : Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child)))),
      ),
    );

/// [animated] is for views with a spinner, which never settles.
Future<void> pumpAt(WidgetTester tester, Widget w, {Size size = const Size(1000, 700), bool animated = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(w);
  if (animated) {
    await tester.pump(const Duration(milliseconds: 200));
  } else {
    await tester.pumpAndSettle();
  }
}
