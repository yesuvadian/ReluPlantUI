// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One canned answer for [FakeAdapter]. Mock tests never touch the network.
class FakeReply {
  const FakeReply(this.status, this.body);
  final int status;
  final Object? body;
}

/// A dio adapter that answers from a table keyed by "METHOD /path" and records every request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.replies);

  final Map<String, FakeReply> replies;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final reply = replies['${options.method} ${options.path}'] ?? const FakeReply(404, {'success': false});
    return ResponseBody.fromString(jsonEncode(reply.body), reply.status,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

/// The error envelope the backend returns: {"success": false, "error": {"code", "message", "details"}}.
Map<String, Object?> errorEnvelope(String code, String message) => {
      'success': false,
      'error': {'code': code, 'message': message, 'details': null},
    };
