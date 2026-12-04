// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A handler decides the answer for one request. It may be async so a test can hold requests in flight.
typedef Handler = FutureOr<ScriptedReply> Function(RequestOptions options);

class ScriptedReply {
  const ScriptedReply(this.status, [this.body, this.headers = const {}]);
  final int status;
  final Object? body;
  final Map<String, List<String>> headers;
}

/// A dio adapter driven by a function. Records every request with the Authorization header it carried.
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handler);

  final Handler handler;
  final List<RequestOptions> requests = [];

  int count(String method, String path) => requests.where((r) => r.method == method && r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final reply = await handler(options);
    return ResponseBody.fromString(jsonEncode(reply.body), reply.status,
        headers: {Headers.contentTypeHeader: ['application/json'], ...reply.headers});
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> envelope(String code, {String? message, String requestId = 'req-1'}) => {
      'success': false,
      'error': {'code': code, 'message': message ?? code, 'details': null, 'request_id': requestId},
    };

Map<String, Object?> tokenBody({String access = 'access-1', String refresh = 'refresh-1', int expiresIn = 900}) => {
      'access_token': access,
      'refresh_token': refresh,
      'expires_in': expiresIn,
      'token_type': 'bearer',
      'password_change_required': false,
      'home_module': 'ORG_ADMIN_DASHBOARD',
      'modules': <Object?>[],
    };
