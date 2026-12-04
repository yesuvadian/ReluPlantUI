// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:file_saver/file_saver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'csv_export.dart';

/// Saves a downloaded file where the platform allows: a browser download on web, the Downloads or share sheet on
/// native. Behind an interface so tests never touch the file system or a platform channel.
abstract class FileSaverService {
  /// Returns where the file went (a path or a label), or null when the user cancelled.
  Future<String?> save(DownloadedFile file);
}

class PlatformFileSaver implements FileSaverService {
  @override
  Future<String?> save(DownloadedFile file) async {
    final dot = file.fileName.lastIndexOf('.');
    final name = dot > 0 ? file.fileName.substring(0, dot) : file.fileName;
    final ext = dot > 0 ? file.fileName.substring(dot + 1) : 'csv';
    return FileSaver.instance.saveFile(name: name, bytes: file.bytes, fileExtension: ext, mimeType: MimeType.csv);
  }
}

/// Records what would have been saved. For tests.
class MemoryFileSaver implements FileSaverService {
  final List<DownloadedFile> saved = [];

  @override
  Future<String?> save(DownloadedFile file) async {
    saved.add(file);
    return 'memory:${file.fileName}';
  }
}

final fileSaverProvider = Provider<FileSaverService>((ref) => PlatformFileSaver());
