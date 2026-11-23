import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/voice_capture/data/asr_model_manager.dart';

void main() {
  test(
    'optional real download into isolated directory, SHA-256, and reuse',
    () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'script03_download_',
      );
      final manager = AsrModelManager(customModelDirectory: sandbox);
      final result = <String, dynamic>{
        'startedAtUtc': DateTime.now().toUtc().toIso8601String(),
        'sandbox': sandbox.path,
        'phoneModelTouched': false,
      };
      try {
        final progress = await manager.downloadModel().toList();
        result['terminalStatus'] = progress.last.status.name;
        result['error'] = progress.last.errorMessage;
        expect(
          progress.last.status,
          ModelDownloadStatus.completed,
          reason: progress.last.errorMessage,
        );
        result['files'] = await Future.wait(
          AsrModelManager.modelFiles.map((spec) async {
            final file = File('${sandbox.path}/${spec.fileName}');
            final hash = (await sha256.bind(file.openRead()).first).toString();
            expect(hash.toUpperCase(), spec.expectedSha256);
            expect(await file.length(), spec.expectedSizeBytes);
            return {
              'file': spec.fileName,
              'url': spec.downloadUrl,
              'size': await file.length(),
              'sha256': hash,
              'matches': true,
            };
          }),
        );
        expect(await manager.verifyModelIntegrity(), isTrue);
        // A verified existing model must be reused with no verifying/download write.
        final reused = await manager.downloadModel().toList();
        expect(reused.last.status, ModelDownloadStatus.completed);
        expect(
          reused.any((p) => p.status == ModelDownloadStatus.verifying),
          isFalse,
        );
        result['verifiedReuse'] = true;
      } finally {
        result['finishedAtUtc'] = DateTime.now().toUtc().toIso8601String();
        final evidence = File('docs/evidence/script03/model_download.json');
        await evidence.parent.create(recursive: true);
        await evidence.writeAsString(
          const JsonEncoder.withIndent('  ').convert(result),
        );
        // Retain isolated downloads for review. Never delete the installed model.
      }
    },
    skip: !const bool.fromEnvironment('SCRIPT03_NETWORK_QA'),
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
