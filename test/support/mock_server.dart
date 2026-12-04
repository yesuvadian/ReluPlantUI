// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:convert';
import 'dart:io';

import 'fixtures.dart';

/// A local HTTP server that imitates the parts of ReluPlantAPI the app uses, for offline integration tests.
/// Like the real API it issues short-lived access tokens and single-use rotating refresh tokens.
class MockApiServer {
  MockApiServer._(this._server);

  final HttpServer _server;
  final List<String> log = [];

  static const email = 'dev.author@demo.local';
  static const orgEmail = 'dev.orgadmin@demo.local';
  static const twoRoleEmail = 'dev.tworoles@demo.local';
  static const newUserEmail = 'new.user@demo.local';
  static const password = 'mock-Only-Passw0rd';
  static const temporaryPassword = 'TempPassw0rd!';
  String _userPassword = temporaryPassword;
  bool _mustChange = true;

  /// Successful `POST /auth/password` calls.
  int passwordChanges = 0;

  int _serial = 0;
  final Set<String> _validAccess = {};
  final Set<String> _validRefresh = {};
  final Set<String> _usedRefresh = {};
  bool _revoked = false;
  bool _platform = true;
  String _who = '';

  /// How many times `/auth/refresh` answered 200.
  int refreshes = 0;

  /// Equipment served by `GET /org/devices` and its detail answers.
  final List<Map<String, Object?>> devices = [];
  final Map<String, Map<String, Object?>> deviceDetails = {};
  final List<Map<String, String>> deviceRequests = [];
  final List<Map<String, Object?>> history = [];
  final List<Map<String, Object?>> alertRows = [];
  final List<Map<String, Object?>> healthRows = [];
  final List<Map<String, Object?>> logRows = [];
  final List<Map<String, String>> healthRequests = [];
  final List<Map<String, String>> logRequests = [];
  final List<String> alertActions = [];
  final List<Map<String, String>> alertRequests = [];
  final List<Map<String, Object?>> healthEvents = [];
  final List<Map<String, String>> historyRequests = [];
  Map<String, Object?> trendBody = {};

  /// Query parameters of every dashboard summary request, and what the next one answers.
  final List<Map<String, String>> summaryRequests = [];
  Map<String, Object?> summaryBody = {};
  int summaryStatus = 200;

  /// Acknowledge calls the server accepted.
  int acknowledged = 0;

  /// The display name last saved through `PATCH /me`.
  String? profileName;

  final List<Map<String, Object?>> contacts = [];

  /// Authenticated logouts that revoked the session.
  int loggedOut = 0;

  /// Query parameters of every report request, so tests can check the dates sent.
  final List<Map<String, String>> reportRequests = [];

  /// Access tokens the server has handed out; tests expire them with [expireAccessTokens].
  void expireAccessTokens() => _validAccess.clear();

  /// Makes the next refresh fail like a revoked session.
  void revokeSession() => _revoked = true;

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  int count(String method, String path) => log.where((l) => l == '$method $path').length;

  static Future<MockApiServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final mock = MockApiServer._(server);
    server.listen(mock._handle);
    return mock;
  }

  Map<String, Object?> _tokens() {
    final n = ++_serial;
    final access = 'access-$n', refresh = 'refresh-$n';
    _validAccess.add(access);
    _validRefresh.add(refresh);
    return {
      'access_token': access,
      'refresh_token': refresh,
      'expires_in': 900,
      'token_type': 'bearer',
      'password_change_required': _who == newUserEmail && _mustChange,
      'home_module': _platform ? 'SUPER_ADMIN_DASHBOARD' : 'ORG_ADMIN_DASHBOARD',
      'modules': _platform ? platformModulesJson : orgModulesJson,
      'roles': _platform ? adminRolesJson : (_who == twoRoleEmail ? twoRolesJson : orgRolesJson),
      'privileges': _platform ? <String>['AUDIT.VIEW'] : orgPrivileges.toList(),
    };
  }

  bool get _pending => _who == newUserEmail && _mustChange;

  Map<String, Object?> _error(String code) => {
        'success': false,
        'error': {'code': code, 'message': code, 'details': null, 'request_id': 'mock-${log.length}'},
      };

  // ---------------------------------------------------------------- inbox and socket
  final List<Map<String, Object?>> inbox = [];
  final List<WebSocket> _sockets = [];

  /// Sockets that authenticated with a valid access token.
  int socketsAuthenticated = 0;

  /// Frames received from clients, for assertions.
  final List<Map<String, dynamic>> socketReceived = [];
  int get openSockets => _sockets.where((s) => s.readyState == WebSocket.open).length;

  void addInboxItem(Map<String, Object?> item, {bool push = true}) {
    inbox.insert(0, item);
    if (push) {
      for (final s in _sockets) {
        if (s.readyState == WebSocket.open) s.add(jsonEncode({'type': 'notifications', 'unread': inbox.where((i) => i['read_at'] == null).length, 'items': [item]}));
      }
    }
  }

  /// Sends an alert state frame to every open socket.
  void sendAlertFrame(Map<String, Object?> frame) {
    for (final s in _sockets) {
      if (s.readyState == WebSocket.open) s.add(jsonEncode(frame));
    }
  }

  /// Closes every socket as the real server does when the token is no longer valid (4401) or a password change is due (4403).
  Future<void> closeSockets(int code, [String reason = '']) async {
    for (final s in List.of(_sockets)) {
      await s.close(code, reason);
    }
  }

  Future<void> _socket(HttpRequest request) async {
    final ws = await WebSocketTransformer.upgrade(request);
    _sockets.add(ws);
    log.add('WS ${request.uri.path}');
    var authed = false;
    ws.listen((dynamic data) {
      Map<String, dynamic>? msg;
      try {
        msg = jsonDecode(data as String) as Map<String, dynamic>;
      } catch (_) {
        ws.add(jsonEncode({'type': 'error', 'code': 'INVALID_MESSAGE'}));
        return;
      }
      socketReceived.add(msg);
      if (!authed) {
        final token = msg['type'] == 'auth' ? msg['token'] as String? : null;
        if (token == null || !_validAccess.contains(token)) {
          ws.close(4401, 'AUTHENTICATION_REQUIRED');
          return;
        }
        if (_pending) {
          ws.close(4403, 'PASSWORD_CHANGE_REQUIRED');
          return;
        }
        authed = true;
        socketsAuthenticated++;
        ws.add(jsonEncode({'type': 'ready', 'unread': inbox.where((i) => i['read_at'] == null).length, 'alert_events': !_platform}));
      } else if (msg['type'] == 'ping') {
        ws.add(jsonEncode({'type': 'pong'}));
      }
    }, onDone: () => _sockets.remove(ws));
  }

  Future<void> _handle(HttpRequest request) async {
    if (WebSocketTransformer.isUpgradeRequest(request) && request.uri.path.endsWith('/inbox/ws')) {
      await _socket(request);
      return;
    }
    final body = await utf8.decoder.bind(request).join();
    final path = request.uri.path;
    log.add('${request.method} $path');
    final response = request.response..headers.contentType = ContentType.json;
    response.headers.set('Access-Control-Allow-Origin', '*');
    Object? out;
    int status = 200;

    if (request.method == 'POST' && path == '/api/v1/auth/login') {
      final data = jsonDecode(body) as Map<String, dynamic>;
      final who = data['email'] as String?;
      final isAdmin = who == email;
      final ok = (isAdmin || who == orgEmail || who == twoRoleEmail) && data['password'] == password ||
          who == newUserEmail && data['password'] == _userPassword;
      if (ok) {
        _who = who!;
        _platform = isAdmin;
        _revoked = false;
        out = _tokens();
      } else {
        status = 401;
        out = _error('INVALID_CREDENTIALS');
      }
    } else if (request.method == 'POST' && path == '/api/v1/auth/refresh') {
      final token = (jsonDecode(body) as Map<String, dynamic>)['refresh_token'] as String?;
      if (_revoked) {
        status = 401;
        out = _error('SESSION_REVOKED');
      } else if (token != null && _usedRefresh.contains(token)) {
        // Reuse of a rotated token revokes the whole session, like the real API.
        _revoked = true;
        _validRefresh.clear();
        status = 401;
        out = _error('INVALID_REFRESH_TOKEN');
      } else if (token == null || !_validRefresh.remove(token)) {
        status = 401;
        out = _error('INVALID_REFRESH_TOKEN');
      } else {
        _usedRefresh.add(token);
        refreshes++;
        out = _tokens();
      }
    } else if (request.method == 'POST' && path == '/api/v1/auth/logout') {
      // Like the real API: an unauthenticated logout revokes nothing.
      final auth = request.headers.value('authorization') ?? '';
      if (auth.startsWith('Bearer ') && _validAccess.contains(auth.substring(7))) {
        _validAccess.clear();
        _validRefresh.clear();
        loggedOut++;
        status = 204;
      } else {
        status = 401;
        out = _error('AUTHENTICATION_REQUIRED');
      }
    } else if (path.startsWith('/api/v1/')) {
      final auth = request.headers.value('authorization') ?? '';
      final token = auth.startsWith('Bearer ') ? auth.substring(7) : '';
      if (token.isEmpty) {
        status = 401;
        out = _error('AUTHENTICATION_REQUIRED');
      } else if (!_validAccess.contains(token)) {
        status = 401;
        out = _error('TOKEN_EXPIRED');
      } else if (path == '/api/v1/auth/password' && request.method == 'POST') {
        final data = jsonDecode(body) as Map<String, dynamic>;
        if (data['current_password'] != _userPassword) {
          status = 401;
          out = _error('INVALID_CREDENTIALS');
        } else {
          _userPassword = data['new_password'] as String;
          _mustChange = false;
          passwordChanges++;
          status = 204;
        }
      } else if (_pending && path != '/api/v1/auth/me') {
        // Like the real API: everything except the password change, /auth/me and logout is refused.
        status = 403;
        out = _error('PASSWORD_CHANGE_REQUIRED');
      } else if (path == '/api/v1/auth/me') {
        out = {
          'email': _who,
          'home_module': _platform ? 'SUPER_ADMIN_DASHBOARD' : 'ORG_ADMIN_DASHBOARD',
          'modules': _platform ? platformModulesJson : orgModulesJson,
          'roles': _platform ? adminRolesJson : (_who == twoRoleEmail ? twoRolesJson : orgRolesJson),
          'privileges': _platform ? <String>['AUDIT.VIEW'] : orgPrivileges.toList(),
          'password_change_required': _pending,
        };
      } else if (path == '/api/v1/org/reports/alerts') {
        reportRequests.add(request.uri.queryParameters);
        final q = request.uri.queryParameters;
        final from = q['from'], to = q['to'];
        if (from == null || to == null) {
          status = 422;
          out = _error('REQUEST_INVALID');
        } else if (!RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(from)) {
          status = 422;
          out = _error('DATE_NEEDS_TIMEZONE');
        } else if (DateTime.parse(to).isBefore(DateTime.parse(from))) {
          status = 422;
          out = _error('INVALID_RANGE');
        } else if (DateTime.parse(to).difference(DateTime.parse(from)).inDays > 366) {
          status = 422;
          out = _error('RANGE_TOO_LONG');
        } else if (q['format'] == 'csv') {
          // Like the real API: a UTF-8 byte order mark, then a header row and the rows.
          response.headers.contentType = ContentType('text', 'csv', charset: 'utf-8');
          response.headers.set('content-disposition', 'attachment; filename="alert-report.csv"');
          response.add([0xEF, 0xBB, 0xBF]);
          response.add(utf8.encode('alert_id,device,severity,status\r\n1,Boiler \u00B01,CRITICAL,ACTIVE\r\n2,Boiler 02,HIGH,RESOLVED\r\n'));
          await response.close();
          return;
        } else {
          out = {'from': from, 'to': to, 'timezone': 'Asia/Kolkata', 'items': <Object?>[]};
        }
      } else if (path == '/api/v1/inbox' || path == '/api/v1/admin/inbox') {
        out = inbox;
      } else if (path.endsWith('/inbox/unread-count')) {
        out = {'unread': inbox.where((i) => i['read_at'] == null).length};
      } else if (RegExp(r'/inbox/[^/]+/(read|acknowledge)$').hasMatch(path) && request.method == 'POST') {
        final parts = path.split('/');
        final id = parts[parts.length - 2];
        final action = parts.last;
        final i = inbox.indexWhere((x) => x['delivery_id'] == id);
        if (i < 0) {
          status = 404;
          out = _error('NOTIFICATION_NOT_FOUND');
        } else {
          final now = DateTime.now().toUtc().toIso8601String();
          inbox[i] = {...inbox[i], 'read_at': inbox[i]['read_at'] ?? now, if (action == 'acknowledge') 'acknowledged_at': now};
          acknowledged += action == 'acknowledge' ? 1 : 0;
          out = inbox[i];
        }
      } else if (path == '/api/v1/me' && request.method == 'PATCH') {
        profileName = (jsonDecode(body) as Map<String, dynamic>)['name'] as String?;
        out = {'name': profileName};
      } else if (path == '/api/v1/me/contacts' && request.method == 'GET') {
        out = contacts;
      } else if (path == '/api/v1/org/devices' && request.method == 'GET') {
        deviceRequests.add(request.uri.queryParameters);
        final q = request.uri.queryParameters;
        var rows = devices.where((d) => (q['health'] == null || d['health'] == q['health']) && (q['q'] == null || (d['name'] as String).toLowerCase().contains(q['q']!.toLowerCase()))).toList();
        final page = int.tryParse(q['page'] ?? '');
        if (page == null) {
          out = rows;
        } else {
          final size = int.tryParse(q['page_size'] ?? '20') ?? 20;
          final start = (page - 1) * size;
          out = {'items': rows.skip(start).take(size).toList(), 'page': page, 'page_size': size, 'total': rows.length, 'has_more': start + size < rows.length};
        }
      } else if (RegExp(r'^/api/v1/org/devices/[^/]+/history$').hasMatch(path)) {
        historyRequests.add(request.uri.queryParameters);
        final cursor = request.uri.queryParameters['cursor'];
        out = cursor == null
            ? {'items': history.take(3).toList(), 'has_more': history.length > 3, 'next_cursor': history.length > 3 ? 'c2' : null}
            : {'items': history.skip(3).toList(), 'has_more': false, 'next_cursor': null};
      } else if (RegExp(r'^/api/v1/org/devices/[^/]+/health-events$').hasMatch(path)) {
        out = {'items': healthEvents, 'has_more': false, 'next_cursor': null};
      } else if (RegExp(r'^/api/v1/org/devices/[^/]+$').hasMatch(path) && request.method == 'GET') {
        final id = path.split('/').last;
        final row = devices.where((d) => d['id'] == id).toList();
        if (row.isEmpty) {
          status = 404;
          out = _error('DEVICE_NOT_FOUND');
        } else {
          out = deviceDetails[id] ?? {};
        }
      } else if (path == '/api/v1/org/reports/telemetry') {
        out = trendBody;
      } else if (path == '/api/v1/org/dashboard/summary') {
        summaryRequests.add(request.uri.queryParameters);
        if (summaryStatus != 200) {
          status = summaryStatus;
          out = _error('INTERNAL_ERROR');
        } else {
          out = summaryBody;
        }
      } else if (path == '/api/v1/org/health/devices') {
        healthRequests.add(request.uri.queryParameters);
        final q = request.uri.queryParameters;
        final rows = healthRows.where((d) => (q['status'] == null || d['health'] == q['status']) && (q['q'] == null || (d['name'] as String).toLowerCase().contains(q['q']!.toLowerCase()))).toList();
        out = {
          'scope': 'ORGANIZATION',
          'summary': {'status': rows.any((d) => d['health'] != 'HEALTHY') ? 'RED' : 'GREEN', 'active_devices': rows.length, 'healthy_devices': rows.where((d) => d['health'] == 'HEALTHY').length, 'unhealthy_devices': rows.where((d) => d['health'] != 'HEALTHY').length, 'uncertain_devices': 0},
          'items': rows,
          'page': 1,
          'page_size': 20,
          'total': rows.length,
          'has_more': false,
        };
      } else if (path == '/api/v1/org/logs') {
        logRequests.add(request.uri.queryParameters);
        final cursor = request.uri.queryParameters['cursor'];
        out = cursor == null
            ? {'items': logRows.take(3).toList(), 'has_more': logRows.length > 3, 'next_cursor': logRows.length > 3 ? 'c2' : null}
            : {'items': logRows.skip(3).toList(), 'has_more': false, 'next_cursor': null};
      } else if (path == '/api/v1/org/alerts' && request.method == 'GET' && alertRows.isNotEmpty) {
        // A test that supplies its own alerts gets a real filtering endpoint; otherwise the canned page below answers
        // (the shared-components tests rely on it).
        alertRequests.add(request.uri.queryParameters);
        final q = request.uri.queryParameters;
        var rows = alertRows.where((a) => (q['status'] == null || a['status'] == q['status']) && (q['severity'] == null || a['severity'] == q['severity']) && (q['q'] == null || (a['title'] as String).toLowerCase().contains(q['q']!.toLowerCase()))).toList();
        final page = int.tryParse(q['page'] ?? '1') ?? 1;
        final size = int.tryParse(q['page_size'] ?? '20') ?? 20;
        final start = (page - 1) * size;
        out = {'items': rows.skip(start).take(size).toList(), 'page': page, 'page_size': size, 'total': rows.length, 'has_more': start + size < rows.length};
      } else if (RegExp(r'^/api/v1/org/alerts/[^/]+/(acknowledge|resolve)$').hasMatch(path) && request.method == 'POST') {
        final parts = path.split('/');
        final id = parts[parts.length - 2];
        final action = parts.last;
        final i = alertRows.indexWhere((a) => a['id'] == id);
        final now = DateTime.now().toUtc().toIso8601String();
        if (i < 0) {
          status = 404;
          out = _error('ALERT_NOT_FOUND');
        } else if (alertRows[i]['status'] != 'ACTIVE') {
          status = 409;
          out = _error('ALERT_NOT_ACTIVE');
        } else if (action == 'acknowledge' && alertRows[i]['acknowledged_at'] != null) {
          status = 409;
          out = _error('ALERT_ALREADY_ACKNOWLEDGED');
        } else if (action == 'resolve' && alertRows[i]['critical'] == true) {
          status = 409;
          out = _error('CRITICAL_DISPOSITION_APPROVAL_REQUIRED');
        } else {
          alertRows[i] = action == 'acknowledge' ? {...alertRows[i], 'acknowledged_at': now, 'acknowledged_by': 'u1'} : {...alertRows[i], 'status': 'RESOLVED', 'resolved_at': now, 'resolution_reason': 'MANUAL'};
          alertActions.add('$action $id ${action == 'resolve' ? jsonDecode(body) : ''}');
          out = alertRows[i];
        }
      } else if (path == '/api/v1/org/alerts') {
        final page = int.tryParse(request.uri.queryParameters['page'] ?? '1') ?? 1;
        final size = int.tryParse(request.uri.queryParameters['page_size'] ?? '20') ?? 20;
        const total = 7;
        final start = (page - 1) * size;
        final items = [
          for (var i = start; i < start + size && i < total; i++) {'id': 'a$i', 'device': 'Boiler ${i + 1}', 'severity': i == 0 ? 'CRITICAL' : 'HIGH', 'status': 'ACTIVE'},
        ];
        out = {'items': items, 'page': page, 'page_size': size, 'total': total, 'has_more': start + size < total};
      } else {
        out = {'items': <Object?>[], 'page': 1, 'page_size': 20, 'total': 0, 'has_more': false};
      }
    } else {
      status = 404;
      out = {'success': false};
    }
    response.statusCode = status;
    if (out != null && status != 204) response.write(jsonEncode(out));
    await response.close();
  }

  Future<void> stop() => _server.close(force: true);
}
