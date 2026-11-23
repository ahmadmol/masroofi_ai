import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ImportedDocument {
  const ImportedDocument({required this.file, required this.displayName});

  final File file;
  final String displayName;

  Future<void> discard() async {
    try {
      await file.delete();
    } on FileSystemException {
      // Android's cache remains free to reclaim this staged file.
    }
  }
}

class AndroidDocuments {
  const AndroidDocuments();

  static const _channel = MethodChannel('masroofi/documents');
  static const maxDocumentBytes = 200 * 1024 * 1024;

  Future<String?> save({
    required File source,
    required String suggestedName,
    required String mimeType,
  }) async {
    if (await source.length() > maxDocumentBytes) {
      throw PlatformException(code: 'DOCUMENT_TOO_LARGE');
    }
    final cache = await getTemporaryDirectory();
    final staging = Directory(p.join(cache.path, 'masroofi-saf'));
    await staging.create(recursive: true);
    final operation = await staging.createTemp('save-');
    try {
      final copy = File(p.join(operation.path, 'document'));
      await source.openRead().pipe(copy.openWrite());
      return await _channel.invokeMethod<String>('createDocument', {
        'sourcePath': copy.path,
        'suggestedName': suggestedName,
        'mimeType': mimeType,
      });
    } finally {
      try {
        await operation.delete(recursive: true);
      } on FileSystemException {
        // Scoped to this operation's Android cache directory.
      }
    }
  }

  Future<ImportedDocument?> open({required List<String> mimeTypes}) async {
    final reply = await _channel.invokeMapMethod<String, String>(
      'openDocument',
      {'mimeTypes': mimeTypes},
    );
    if (reply == null) return null;
    return ImportedDocument(
      file: File(reply['path']!),
      displayName: reply['displayName']!,
    );
  }
}
