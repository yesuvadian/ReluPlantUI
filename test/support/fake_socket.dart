// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';
import 'dart:convert';

import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A WebSocketChannel driven by the test: it records what the client sends and lets the test push server frames
/// and close the connection with a code. No network.
class FakeSocket extends StreamChannelMixin<dynamic> implements WebSocketChannel {
  FakeSocket() {
    _sink = _FakeSink(this);
  }

  final _incoming = StreamController<dynamic>();
  final List<Map<String, dynamic>> sent = [];
  late final _FakeSink _sink;
  int? _closeCode;
  String? _closeReason;
  bool closedByClient = false;

  /// A server frame, as JSON text.
  void server(Map<String, Object?> frame) => _incoming.add(jsonEncode(frame));

  /// A frame that is not JSON.
  void serverRaw(Object raw) => _incoming.add(raw);

  /// The server closes the connection.
  Future<void> serverClose(int code, [String reason = '']) async {
    _closeCode = code;
    _closeReason = reason;
    await _incoming.close();
  }

  Iterable<String> get sentTypes => sent.map((m) => m['type'] as String);

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => Future.value();
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this._socket);
  final FakeSocket _socket;

  @override
  void add(dynamic data) {
    if (data is String) _socket.sent.add(jsonDecode(data) as Map<String, dynamic>);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) => stream.drain();

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    _socket.closedByClient = true;
    if (!_socket._incoming.isClosed) await _socket._incoming.close();
  }

  @override
  Future<void> get done => Future.value();
}

/// Hands out a new [FakeSocket] per connection attempt and remembers them all, so a test can see reconnects.
class FakeSocketFactory {
  final List<FakeSocket> sockets = [];
  final List<Uri> urls = [];

  FakeSocket get latest => sockets.last;

  WebSocketChannel call(Uri url) {
    urls.add(url);
    final s = FakeSocket();
    sockets.add(s);
    return s;
  }
}

Map<String, Object?> inboxItemJson({
  String id = 'd1',
  String title = 'High Steam Temperature',
  bool critical = false,
  String? alertId,
  String? severity,
  String createdAt = '2026-12-03T09:00:00+00:00',
  String? readAt,
  String? acknowledgedAt,
}) =>
    {
      'delivery_id': id,
      'organization_id': 'org-1',
      'event_id': alertId == null ? 'MESSAGE:$id' : 'ALERT_GENERATED:$alertId',
      'title': title,
      'body': 'Water temperature is 123.6 C',
      'critical': critical,
      'selected_audience': 'ORGANIZATION_ROLE',
      'created_at': createdAt,
      'read_at': readAt,
      'acknowledged_at': acknowledgedAt,
      'alert_id': alertId,
      'severity': severity,
    };

Map<String, Object?> alertFrame(String event, {String id = 'a1', bool critical = true, String severity = 'CRITICAL', String status = 'ACTIVE', String title = 'High Steam Temperature'}) => {
      'type': 'alert',
      'event': event,
      'at': '2026-12-03T09:00:00+00:00',
      'alert': {'id': id, 'device_id': 'dev1', 'device_name': 'Boiler B-02', 'severity': severity, 'critical': critical, 'status': status, 'title': title},
    };
