// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../app/session/session_controller.dart';
import '../../../infrastructure/api/api_client.dart';
import '../../../infrastructure/realtime/inbox_socket.dart';
import '../data/inbox_repository.dart';
import '../domain/inbox_models.dart';

/// State of the inbox: items, the unread count, the critical items that keep the banner up, socket health, and
/// which acknowledgements are in flight.
class InboxState {
  const InboxState({
    this.items = const [],
    this.unread = 0,
    this.connected = false,
    this.loaded = false,
    this.error,
    this.pendingAcknowledge = const {},
    this.alertEvents = const [],
    this.lastUpdated,
  });

  final List<InboxItem> items;
  final int unread;

  /// True while the socket is open and authenticated. When false the app polls as a fallback.
  final bool connected;
  final bool loaded;
  final ApiError? error;

  /// Delivery ids whose acknowledge request is running (buttons show a pending state and cannot double submit).
  final Set<String> pendingAcknowledge;

  /// The most recent alert state frames (bounded), for the alert list and dashboard to apply.
  final List<AlertEvent> alertEvents;
  final DateTime? lastUpdated;

  /// Critical items awaiting attention, newest first. The banner shows while this is not empty.
  List<InboxItem> get critical {
    // An alert that has since recovered is over: its earlier "opened" notification must not keep the banner up.
    final recovered = {for (final i in items) if (i.isRecovery && i.alertId != null) i.alertId!};
    return [for (final i in items) if (i.needsAttention && !recovered.contains(i.alertId)) i];
  }

  InboxState copyWith({
    List<InboxItem>? items,
    int? unread,
    bool? connected,
    bool? loaded,
    ApiError? error,
    bool clearError = false,
    Set<String>? pendingAcknowledge,
    List<AlertEvent>? alertEvents,
    DateTime? lastUpdated,
  }) =>
      InboxState(
        items: items ?? this.items,
        unread: unread ?? this.unread,
        connected: connected ?? this.connected,
        loaded: loaded ?? this.loaded,
        error: clearError ? null : (error ?? this.error),
        pendingAcknowledge: pendingAcknowledge ?? this.pendingAcknowledge,
        alertEvents: alertEvents ?? this.alertEvents,
        lastUpdated: lastUpdated ?? this.lastUpdated,
      );
}

/// Acknowledges an alert on the platform. A provider so the inbox does not depend on the alerts feature, and so
/// tests can replace it.
final alertAcknowledgerProvider = Provider<Future<void> Function(String alertId)>((ref) {
  final dio = ref.watch(dioProvider);
  return (alertId) async {
    try {
      await dio.post<void>('/org/alerts/$alertId/acknowledge');
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  };
});

/// Builds the socket. Overridden in tests with a fake; null in production means "build the real one".
final inboxSocketFactoryProvider = Provider<InboxSocket Function(Uri url, String? Function() token)?>((ref) => null);

/// Whether the shell starts the inbox automatically. Tests that do not care about notifications turn it off.
final inboxAutoStartProvider = Provider<bool>((ref) => true);

/// Keeps one socket per session, re-reads REST after every (re)connect, falls back to polling while the socket is
/// down, and stops everything on sign-out.
class InboxController extends Notifier<InboxState> {
  InboxSocket? _socket;
  StreamSubscription<SocketEvent>? _sub;
  Timer? _poll;
  bool _refreshing = false;

  /// Bound on stored alert frames: a long-running screen must not grow without limit.
  static const maxAlertEvents = 100;

  /// How often REST is read while the socket is down.
  Duration pollEvery = const Duration(seconds: 30);

  @override
  InboxState build() {
    ref.onDispose(_shutdown);
    // Sign-out (or session loss) tears the socket down and forgets the inbox.
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (was, now) {
      if (!now) {
        _shutdown();
        state = const InboxState();
      }
    });
    return const InboxState();
  }

  /// Starts the socket and the first REST read. Safe to call again.
  Future<void> start({InboxSocket? socket}) async {
    if (_socket != null) return;
    final config = ref.read(appConfigProvider);
    final platform = ref.read(sessionProvider).isPlatform;
    final url = Uri.parse(config.socketUrl(platform ? '/admin/inbox/ws' : '/inbox/ws'));
    String? token() => ref.read(sessionProvider).accessToken;
    final factory = ref.read(inboxSocketFactoryProvider);
    final s = socket ?? (factory != null ? factory(url, token) : InboxSocket(url: url, tokenProvider: token));
    _socket = s;
    _sub = s.events.listen(_onEvent);
    s.start();
    await refresh();
    _startPollingFallback();
  }

  /// Re-reads the inbox over REST (the source of truth). Never runs two reads at once.
  Future<void> refresh() async {
    if (_refreshing || !ref.read(sessionProvider).isSignedIn) return;
    _refreshing = true;
    // Notifications the socket delivers WHILE this read is running are not in its answer (the server built the answer
    // earlier). They are remembered and merged in, so a slow read can never erase a critical alert that already arrived.
    _deliveredDuringRefresh = {};
    try {
      final repo = ref.read(inboxRepositoryProvider);
      final items = await repo.list();
      final unread = await repo.unreadCount();
      if (!ref.read(sessionProvider).isSignedIn) return; // signed out while loading: drop the answer
      // Newest first whatever order the server used: the banner shows the newest critical item.
      final known = {for (final i in items) i.deliveryId};
      final merged = [...items, for (final i in state.items) if (_deliveredDuringRefresh.contains(i.deliveryId) && !known.contains(i.deliveryId)) i];
      final sorted = merged..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = state.copyWith(items: sorted, unread: unread, loaded: true, clearError: true, lastUpdated: DateTime.now());
    } on ApiError catch (e) {
      state = state.copyWith(error: e); // keep what is shown; the view marks it stale
    } finally {
      _refreshing = false;
      _deliveredDuringRefresh = {};
    }
  }

  Set<String> _deliveredDuringRefresh = {};

  void _onEvent(SocketEvent e) {
    switch (e) {
      case SocketReady():
        state = state.copyWith(connected: true, unread: e.unread, clearError: true);
        // A reconnect may have missed frames: REST is the source of truth.
        unawaited(refresh());
      case SocketNotifications():
        final known = {for (final i in state.items) i.deliveryId};
        final fresh = [for (final i in e.items) if (!known.contains(i.deliveryId)) i];
        if (_refreshing) _deliveredDuringRefresh = {..._deliveredDuringRefresh, for (final i in fresh) i.deliveryId};
        state = state.copyWith(items: [...fresh, ...state.items]..sort((a, b) => b.createdAt.compareTo(a.createdAt)), unread: e.unread, lastUpdated: DateTime.now());
      case SocketAlert():
        final events = [e.event, ...state.alertEvents];
        state = state.copyWith(alertEvents: events.length > maxAlertEvents ? events.sublist(0, maxAlertEvents) : events);
      case SocketDown():
        state = state.copyWith(connected: false);
      case SocketNeedsFreshToken():
        state = state.copyWith(connected: false);
        unawaited(_refreshTokenThenReconnect());
      case SocketBlocked():
        state = state.copyWith(connected: false);
    }
  }

  Future<void> _refreshTokenThenReconnect() async {
    final ok = await ref.read(tokenRefresherProvider).refresh();
    if (ok) _socket?.reconnectNow();
  }

  void _startPollingFallback() {
    _poll?.cancel();
    _poll = Timer.periodic(pollEvery, (_) {
      if (!state.connected) unawaited(refresh());
    });
  }

  /// Marks an item read. Local state changes only after the backend confirms.
  Future<void> markRead(String deliveryId) async {
    try {
      final updated = await ref.read(inboxRepositoryProvider).markRead(deliveryId);
      _replace(updated);
    } on ApiError catch (e) {
      state = state.copyWith(error: e);
    }
  }

  /// Acknowledges an item. Shows a pending state, prevents a second submission, and reports success only after
  /// the backend confirms. Returns the error, or null on success.
  ///
  /// An alert notification is acknowledged on the ALERT (`POST /org/alerts/{id}/acknowledge`), because that is what
  /// tells the platform someone is handling it. Acknowledging only the inbox item would clear the banner while the
  /// alert stayed unacknowledged (found with a real alert). The notification is then marked read. A notification
  /// that is not about an alert is acknowledged in the inbox.
  Future<ApiError?> acknowledge(String deliveryId) async {
    if (state.pendingAcknowledge.contains(deliveryId)) return null;
    final item = state.items.where((i) => i.deliveryId == deliveryId).firstOrNull;
    state = state.copyWith(pendingAcknowledge: {...state.pendingAcknowledge, deliveryId});
    try {
      final alertId = item?.alertId;
      if (alertId != null) {
        await ref.read(alertAcknowledgerProvider)(alertId);
        // Only now, with the alert acknowledged, is the notification handled.
        final updated = await ref.read(inboxRepositoryProvider).acknowledge(deliveryId);
        _replace(updated);
      } else {
        _replace(await ref.read(inboxRepositoryProvider).acknowledge(deliveryId));
      }
      return null;
    } on ApiError catch (e) {
      // ALERT_ALREADY_ACKNOWLEDGED: someone else handled it. The banner can come down, so mark the item read.
      if (e.code == 'ALERT_ALREADY_ACKNOWLEDGED' && item != null) {
        try {
          _replace(await ref.read(inboxRepositoryProvider).acknowledge(deliveryId));
        } on ApiError catch (_) {}
      }
      return e;
    } finally {
      state = state.copyWith(pendingAcknowledge: {...state.pendingAcknowledge}..remove(deliveryId));
    }
  }

  void _replace(InboxItem updated) {
    final items = [for (final i in state.items) i.deliveryId == updated.deliveryId ? updated : i];
    state = state.copyWith(items: items, unread: items.where((i) => !i.isRead).length);
  }

  /// Stops the socket, the poll timer and every subscription. Called on sign-out and when the provider is
  /// disposed; tests call it at the end so no timer outlives them.
  void stop() => _shutdown();

  void _shutdown() {
    _poll?.cancel();
    _poll = null;
    _sub?.cancel();
    _sub = null;
    final s = _socket;
    _socket = null;
    if (s != null) unawaited(s.dispose());
  }
}

final inboxProvider = NotifierProvider<InboxController, InboxState>(InboxController.new);
