// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/utilities/idempotency_key.dart';

void main() {
  group('Idempotency-Key (mock)', () {
    test('is a version 4 UUID', () {
      final k = newIdempotencyKey();
      expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(k), isTrue, reason: k);
    });

    test('each call is different', () {
      expect({for (var i = 0; i < 200; i++) newIdempotencyKey()}.length, 200);
    });
  });
}
