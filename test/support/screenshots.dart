// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Directory for screenshots: pass --dart-define=SHOT_DIR=<absolute path>. Empty disables capture.
const shotDir = String.fromEnvironment('SHOT_DIR');

/// Saves the widget tree under [boundary] as a PNG named [name]. The Word reports embed these files.
Future<void> shot(WidgetTester tester, GlobalKey boundary, String name) async {
  if (shotDir.isEmpty) return;
  await tester.pump(const Duration(milliseconds: 100));
  await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 1.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$shotDir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}
