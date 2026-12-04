// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/core/errors/api_error.dart';
import 'package:relu_plant/infrastructure/files/csv_export.dart';

import '../support/app_harness.dart';
import '../support/scripted_adapter.dart';

/// Answers with raw bytes, like the real CSV endpoint.
class BytesAdapter implements HttpClientAdapter {
  BytesAdapter(this.status, this.bytes, this.headers);
  final int status;
  final List<int> bytes;
  final Map<String, List<String>> headers;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    return ResponseBody.fromBytes(bytes, status, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('CSV export (mock)', () {
    test('requests format=csv with the same filters as the list, as bytes', () async {
      final a = BytesAdapter(200, [0xEF, 0xBB, 0xBF, ...utf8.encode('a,b\n1,2\n')], {
        'content-type': ['text/csv; charset=utf-8'],
        'content-disposition': ['attachment; filename="alert-report.csv"'],
      });
      final file = await ExportService(dioWith(a)).downloadCsv('/org/reports/alerts', query: {'from': 'F', 'to': 'T', 'site_id': 's1'});
      expect(a.last!.queryParameters, {'from': 'F', 'to': 'T', 'site_id': 's1', 'format': 'csv'});
      expect(a.last!.responseType, ResponseType.bytes);
      expect(file.fileName, 'alert-report.csv');
    });

    test('the byte order mark is preserved for Excel and removed from the text', () async {
      final a = BytesAdapter(200, [0xEF, 0xBB, 0xBF, ...utf8.encode('device,severity\nBoiler 01,CRITICAL\n')], {});
      final file = await ExportService(dioWith(a)).downloadCsv('/x');
      expect(file.hasUtf8Bom, isTrue);
      expect(file.bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF], reason: 'the saved file keeps the BOM');
      expect(file.text, startsWith('device,severity'));
    });

    test('non-ASCII text survives (device names, units)', () async {
      final a = BytesAdapter(200, [0xEF, 0xBB, 0xBF, ...utf8.encode('Temperature,125.0 \u00B0C\n')], {});
      expect((await ExportService(dioWith(a)).downloadCsv('/x')).text, contains('\u00B0C'));
    });

    test('an error body (bytes) is decoded into the typed error with its request id', () async {
      final body = utf8.encode(jsonEncode(envelope('RANGE_TOO_LONG', requestId: 'r-9')));
      final a = BytesAdapter(422, body, {'content-type': ['application/json']});
      try {
        await ExportService(dioWith(a)).downloadCsv('/org/reports/alerts');
        fail('expected an error');
      } on ApiError catch (e) {
        expect(e.code, 'RANGE_TOO_LONG');
        expect(e.requestId, 'r-9');
        expect(e.userMessage, 'The date range is too long. Choose a shorter period.');
      }
    });

    test('file names: taken from the header, never able to leave the download folder', () {
      expect(fileNameFromDisposition('attachment; filename="alert-report.csv"'), 'alert-report.csv');
      expect(fileNameFromDisposition('attachment; filename=plain.csv'), 'plain.csv');
      expect(fileNameFromDisposition("attachment; filename*=UTF-8''report.csv"), 'report.csv');
      expect(fileNameFromDisposition(null), 'export.csv');
      expect(fileNameFromDisposition('attachment'), 'export.csv');
      expect(fileNameFromDisposition('attachment; filename="../../etc/passwd"'), 'passwd');
      expect(fileNameFromDisposition(r'attachment; filename="..\..\boot.ini"'), 'boot.ini');
      expect(fileNameFromDisposition('attachment; filename=".hidden"'), 'export.csv');
    });

    test('an empty export is still a valid file', () async {
      final a = BytesAdapter(200, [0xEF, 0xBB, 0xBF, ...utf8.encode('alert_id,device\n')], {});
      final file = await ExportService(dioWith(a)).downloadCsv('/x');
      expect(file.text.trim(), 'alert_id,device');
    });
  });
}
