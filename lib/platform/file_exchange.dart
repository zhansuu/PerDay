import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

abstract class FileExchange {
  Future<bool> save(String content, String name, String extension);
  Future<String?> pick(String extension);
}

class PlatformFileExchange implements FileExchange {
  static const int maxImportBytes = 20 * 1024 * 1024;

  static String _mimeTypeFor(String extension) =>
      switch (extension.toLowerCase()) {
        'json' => 'application/json',
        'csv' => 'text/csv',
        _ => 'application/octet-stream',
      };

  @override
  Future<bool> save(String content, String name, String extension) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    final destination = await FilePicker.saveFile(
      dialogTitle: '保存 PerDay 文件',
      fileName: name,
      bytes: bytes,
      mimeType: _mimeTypeFor(extension),
    );
    return destination != null;
  }

  @override
  Future<String?> pick(String extension) async {
    final file = await FilePicker.pickFile(
      dialogTitle: '导入 PerDay 文件',
      type: FileType.custom,
      allowedExtensions: [extension],
    );
    if (file == null) return null;
    final size = file.lengthSync() ?? await file.length();
    if (size != null && size > maxImportBytes) {
      throw const FormatException('导入文件不能超过 20 MB。');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > maxImportBytes) {
      throw const FormatException('导入文件不能超过 20 MB。');
    }
    return utf8.decode(bytes);
  }
}
