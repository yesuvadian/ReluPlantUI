// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// One inbox item (`GET /inbox`, and the `notifications` socket frame).
class InboxItem {
  const InboxItem({
    required this.deliveryId,
    required this.eventId,
    required this.title,
    required this.body,
    required this.critical,
    required this.createdAt,
    this.readAt,
    this.acknowledgedAt,
    this.alertId,
    this.severity,
  });

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        deliveryId: j['delivery_id'] as String,
        eventId: j['event_id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        critical: j['critical'] as bool? ?? false,
        createdAt: DateTime.parse(j['created_at'] as String),
        readAt: j['read_at'] == null ? null : DateTime.parse(j['read_at'] as String),
        acknowledgedAt: j['acknowledged_at'] == null ? null : DateTime.parse(j['acknowledged_at'] as String),
        alertId: j['alert_id'] as String?,
        severity: j['severity'] as String?,
      );

  final String deliveryId;
  final String eventId;
  final String title;
  final String body;
  final bool critical;
  final DateTime createdAt;
  final DateTime? readAt;
  final DateTime? acknowledgedAt;

  /// Set by the API on alert notifications, so the app opens the right alert without parsing [eventId].
  final String? alertId;
  final String? severity;

  bool get isRead => readAt != null;
  bool get isAcknowledged => acknowledgedAt != null;
  bool get isAlert => alertId != null;

  /// "Recovered: ..." notifications (event id ALERT_RECOVERED:<alert>). The API flags these critical too, because
  /// the alert was critical, but they report that the problem is over, so they must never raise the banner.
  bool get isRecovery => eventId.startsWith('ALERT_RECOVERED');

  /// A critical item that nobody has acknowledged and that is still unread keeps the banner up.
  bool get needsAttention => critical && !isAcknowledged && !isRead && !isRecovery;

  InboxItem copyWith({DateTime? readAt, DateTime? acknowledgedAt}) => InboxItem(
        deliveryId: deliveryId,
        eventId: eventId,
        title: title,
        body: body,
        critical: critical,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
        acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
        alertId: alertId,
        severity: severity,
      );
}

/// An alert state change from the socket: `{"type":"alert","event":"OPENED|ESCALATED|ACKNOWLEDGED|RESOLVED|UPDATED","alert":{...}}`.
class AlertEvent {
  const AlertEvent({required this.event, required this.alertId, required this.deviceName, required this.severity, required this.critical, required this.status, required this.title, this.at});

  factory AlertEvent.fromJson(Map<String, dynamic> j) {
    final alert = (j['alert'] as Map?)?.cast<String, dynamic>() ?? const {};
    return AlertEvent(
      event: j['event'] as String? ?? 'UPDATED',
      alertId: alert['id'] as String? ?? '',
      deviceName: alert['device_name'] as String? ?? '',
      severity: alert['severity'] as String? ?? '',
      critical: alert['critical'] as bool? ?? false,
      status: alert['status'] as String? ?? '',
      title: alert['title'] as String? ?? '',
      at: j['at'] is String ? DateTime.tryParse(j['at'] as String) : null,
    );
  }

  final String event;
  final String alertId;
  final String deviceName;
  final String severity;
  final bool critical;
  final String status;
  final String title;
  final DateTime? at;

  /// Opened or escalated critical alerts raise the banner; acknowledged or resolved ones take it down.
  bool get raisesBanner => critical && (event == 'OPENED' || event == 'ESCALATED');
  bool get clearsBanner => event == 'ACKNOWLEDGED' || event == 'RESOLVED';
}
