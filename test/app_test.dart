import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/app.dart';

void main() {
  testWidgets('signed-out users see the sign-in page', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ReluPlantApp()));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });
}
