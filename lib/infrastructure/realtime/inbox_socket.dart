// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../features/notifications/domain/inbox_models.dart';

/// What the socket tells the app. REST stays the source of truth: every reconnect is followed by a re-read.
sealed class SocketEvent {
  const SocketEvent();
}

class SocketReady extends SocketEvent {
  const SocketReady({required this.unread, required this.alertEvents});
  final int unread;
  final bool alertEvents;
}

class SocketNotifications extends SocketEvent {
  const SocketNotifications({required this.items, required this.unread});
  final List<InboxItem> items;
  final int unread;
}

class SocketAlert extends SocketEvent {
  const SocketAlert(this.event);
  final AlertEvent event;
}

/// The connection went down; [reason] is for diagnostics only.
class SocketDown extends SocketEvent {
  const SocketDown({this.code, this.reason});
  final int? code;
  final String? reason;
}

/// The server closed with 4401 (token expired or session revoked): refresh the token, then reconnect.
class SocketNeedsFreshToken extends SocketEvent {
  const SocketNeedsFreshToken();
}

/// The server closed with 4403: a password change is required, so do not reconnect until it is done.
class SocketBlocked extends SocketEvent {
  const SocketBlocked();
}

typedef ChannelFactory = WebSocketChannel Function(Uri uri);

/// Parses one text frame. Pure, so every frame type is unit-tested. Unknown frames are ignored, never fatal.
SocketEvent? parseFrame(Object? raw) {
  if (raw is! String) return null;
  final Object? json;
  try {
    json = jsonDecode(raw);
  } catch (_) {
    return null;
  }
  if (json is! Map<String, dynamic>) return null;
  try {
    return _frame(json);
  } catch (_) {
    // A frame with a missing or mistyped field is dropped. One bad frame must never end the stream: REST is the
    // source of truth and the next reconnect re-reads it.
    return null;
  }
}

SocketEvent? _frame(Map<String, dynamic> json) {
  switch (json['type']) {
    case 'ready':
      return SocketReady(unread: (json['unread'] as num?)?.toInt() ?? 0, alertEvents: json['alert_events'] == true);
    case 'notifications':
      return SocketNotifications(
        items: [for (final i in (json['items'] as List? ?? const [])) InboxItem.fromJson(i as Map<String, dynamic>)],
        unread: (json['unread'] as num?)?.toInt() ?? 0,
      );
    case 'alert':
      return SocketAlert(AlertEvent.fromJson(json));
    default:
      return null; // pong, error and future frame types
  }
}

/// Backoff for reconnects: 1 s, 2 s, 4 s ... capped, with jitter so many clients do not reconnect in step.
Duration backoffFor(int attempt, {Random? random, Duration cap = const Duration(seconds: 60)}) {
  final base = Duration(seconds: 1 << min(attempt, 6));
  final capped = base > cap ? cap : base;
  final jitter = (random ?? Random()).nextInt(capped.inMilliseconds ~/ 4 + 1);
  return capped + Duration(milliseconds: jitter);
}

/// One socket per session. Authenticates with `{"type":"auth","token":...}` as the first frame, keeps alive with
/// ping, and reconnects with exponential backoff. It never holds the token longer than a connect: the token comes
/// from [tokenProvider] each time.
class InboxSocket {
  InboxSocket({
    required this.url,
    required this.tokenProvider,
    ChannelFactory? connect,
    this.pingEvery = const Duration(seconds: 25),
    Random? random,
    this.maxBackoff = const Duration(seconds: 60),
  })  : _connect = connect ?? WebSocketChannel.connect,
        _random = random;

  final Uri url;
  final String? Function() tokenProvider;
  final ChannelFactory _connect;
  final Duration pingEvery;
  final Duration maxBackoff;
  final Random? _random;

  final _events = StreamController<SocketEvent>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _ping;
  Timer? _retry;
  int _attempts = 0;
  bool _stopped = true;
  bool _blocked = false;

  Stream<SocketEvent> get events => _events.stream;
  bool get isRunning => !_stopped;

  /// How many reconnect attempts have been made since the last good connection (for tests and diagnostics).
  int get attempts => _attempts;

  void start() {
    if (!_stopped) return;
    _stopped = false;
    _blocked = false;
    _open();
  }

  void _open() {
    if (_stopped || _blocked) return;
    final token = tokenProvider();
    if (token == null) {
      _scheduleRetry();
      return;
    }
    try {
      final channel = _connect(url);
      _channel = channel;
      channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
      _sub = channel.stream.listen(_onData, onError: (Object e) => _down(null, '$e'), onDone: () => _down(channel.closeCode, channel.closeReason));
      _ping?.cancel();
      _ping = Timer.periodic(pingEvery, (_) => _send({'type': 'ping'}));
    } catch (e) {
      _down(null, '$e');
    }
  }

  void _send(Map<String, Object?> frame) {
    try {
      _channel?.sink.add(jsonEncode(frame));
    } catch (_) {}
  }

  void _onData(dynamic raw) {
    final event = parseFrame(raw);
    if (event == null) return;
    if (event is SocketReady) _attempts = 0;
    _events.add(event);
  }

  void _down(int? code, String? reason) {
    _ping?.cancel();
    _sub?.cancel();
    _channel = null;
    if (_stopped) return;
    if (code == 4403) {
      _blocked = true;
      _events.add(const SocketBlocked());
      return;
    }
    if (code == 4401) {
      _events.add(const SocketNeedsFreshToken());
    } else {
      _events.add(SocketDown(code: code, reason: reason));
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_stopped || _blocked) return;
    _retry?.cancel();
    final wait = backoffFor(_attempts, random: _random, cap: maxBackoff);
    _attempts++;
    _retry = Timer(wait, _open);
  }

  /// Reconnects at once with whatever token is current (after a refresh or after a password change).
  void reconnectNow() {
    if (_stopped) return;
    _blocked = false;
    _retry?.cancel();
    _ping?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _open();
  }

  /// Logout: close the socket, stop pings and retries. Safe to call twice.
  Future<void> stop() async {
    _stopped = true;
    _retry?.cancel();
    _ping?.cancel();
    // Close the connection FIRST. On logout the socket must be shut whatever the subscription does: awaiting a
    // cancel before closing could leave an authenticated connection open for a signed-out user.
    final channel = _channel;
    final sub = _sub;
    _channel = null;
    _sub = null;
    try {
      unawaited(channel?.sink.close().catchError((Object _) {}) ?? Future<void>.value());
    } catch (_) {}
    try {
      unawaited(sub?.cancel() ?? Future<void>.value());
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
  }
}
