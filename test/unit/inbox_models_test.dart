// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/features/notifications/domain/inbox_models.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_page.dart';

import '../support/fake_socket.dart';

void main() {
  group('Inbox models (mock)', () {
    test('an alert item carries alert_id and severity from the API', () {
      final i = InboxItem.fromJson(inboxItemJson(critical: true, alertId: 'a1', severity: 'CRITICAL'));
      expect(i.isAlert, isTrue);
      expect(i.alertId, 'a1');
      expect(i.needsAttention, isTrue);
    });

    test('a plain message has no alert id and does not need attention', () {
      final i = InboxItem.fromJson(inboxItemJson());
      expect(i.isAlert, isFalse);
      expect(i.needsAttention, isFalse);
    });

    test('read or acknowledged takes a critical item out of attention', () {
      expect(InboxItem.fromJson(inboxItemJson(critical: true, alertId: 'a', readAt: '2026-12-03T09:05:00+00:00')).needsAttention, isFalse);
      expect(InboxItem.fromJson(inboxItemJson(critical: true, alertId: 'a', acknowledgedAt: '2026-12-03T09:05:00+00:00')).needsAttention, isFalse);
    });

    test('missing optional fields do not crash', () {
      final i = InboxItem.fromJson({'delivery_id': 'd', 'created_at': '2026-12-03T09:00:00+00:00'});
      expect(i.title, '');
      expect(i.critical, isFalse);
      expect(i.readAt, isNull);
    });

    test('a missing delivery id is rejected (no silent bad row)', () {
      expect(() => InboxItem.fromJson({'created_at': '2026-12-03T09:00:00+00:00'}), throwsA(anything));
    });

    test('REGRESSION (found with live data): a recovery notification is critical but never needs attention', () {
      // The real API flags "Recovered: ..." items critical because the alert was critical.
      final i = InboxItem.fromJson({...inboxItemJson(critical: true, alertId: 'a1', severity: 'CRITICAL', title: 'Recovered: Boiler 1 water temperature high'), 'event_id': 'ALERT_RECOVERED:a1'});
      expect(i.critical, isTrue);
      expect(i.isRecovery, isTrue);
      expect(i.needsAttention, isFalse);
    });

    test('an opened or escalated alert is not a recovery', () {
      expect(InboxItem.fromJson(inboxItemJson(critical: true, alertId: 'a1')).isRecovery, isFalse);
      expect(InboxItem.fromJson({...inboxItemJson(critical: true, alertId: 'a1'), 'event_id': 'ALERT_ESCALATED:a1:2'}).needsAttention, isTrue);
    });

    test('relative time wording', () {
      final now = DateTime(2026, 12, 3, 12);
      expect(InboxPageTestHook.when(now.subtract(const Duration(seconds: 20)), now), 'just now');
      expect(InboxPageTestHook.when(now.subtract(const Duration(minutes: 12)), now), '12 min ago');
      expect(InboxPageTestHook.when(now.subtract(const Duration(hours: 5)), now), '5 h ago');
      expect(InboxPageTestHook.when(now.subtract(const Duration(days: 3)), now), '3 d ago');
    });
  });
}
