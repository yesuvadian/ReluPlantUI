// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';

/// A downloaded export: the bytes exactly as the server sent them, and a file name.
class DownloadedFile {
  const DownloadedFile({required this.bytes, required this.fileName, required this.contentType});

  final Uint8List bytes;
  final String fileName;
  final String contentType;

  static const _bom = [0xEF, 0xBB, 0xBF];

  /// CSV exports start with a UTF-8 byte order mark so Excel opens them correctly (section 8).
  bool get hasUtf8Bom => bytes.length >= 3 && bytes[0] == _bom[0] && bytes[1] == _bom[1] && bytes[2] == _bom[2];

  /// Text without the byte order mark.
  String get text => utf8.decode(hasUtf8Bom ? bytes.sublist(3) : bytes, allowMalformed: true);
}

/// `attachment; filename="alert-report.csv"` -> `alert-report.csv`. Anything unusable falls back to [fallback].
String fileNameFromDisposition(String? header, {String fallback = 'export.csv'}) {
  if (header == null) return fallback;
  final match = RegExp(r'filename\*?=(?:UTF-8\x27\x27)?"?([^";]+)"?', caseSensitive: false).firstMatch(header);
  final raw = match?.group(1)?.trim();
  if (raw == null || raw.isEmpty) return fallback;
  // Never let a server-supplied name walk out of the download folder.
  final safe = raw.split(RegExp(r'[\\/]')).last.replaceAll(RegExp(r'[^\w.\- ]'), '_');
  return safe.isEmpty || safe.startsWith('.') ? fallback : safe;
}

class ExportService {
  ExportService(this._dio);

  final Dio _dio;

  /// Downloads `path` with `format=csv` added. Filters are passed exactly as for the on-screen list, so the file
  /// matches what the user is looking at.
  Future<DownloadedFile> downloadCsv(String path, {Map<String, dynamic> query = const {}}) async {
    try {
      final r = await _dio.get<List<int>>(
        path,
        queryParameters: {...query, 'format': 'csv'},
        options: Options(responseType: ResponseType.bytes, headers: {'Accept': 'text/csv'}),
      );
      return DownloadedFile(
        bytes: Uint8List.fromList(r.data ?? const []),
        fileName: fileNameFromDisposition(r.headers.value('content-disposition')),
        contentType: r.headers.value('content-type') ?? 'text/csv',
      );
    } on DioException catch (e) {
      // Error bodies arrive as bytes here; decode the envelope so the user gets the real reason.
      throw ApiError.fromDio(_withDecodedBody(e));
    }
  }

  static DioException _withDecodedBody(DioException e) {
    final data = e.response?.data;
    if (data is List<int>) {
      try {
        e.response!.data = jsonDecode(utf8.decode(data));
      } catch (_) {
        // Not JSON: leave the bytes; the status code still maps to a typed error.
      }
    }
    return e;
  }
}

final exportServiceProvider = Provider<ExportService>((ref) => ExportService(ref.watch(dioProvider)));
