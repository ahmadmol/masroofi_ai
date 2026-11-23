import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/voice_capture/data/asr_model_manager.dart';

class _NoNetworkClient implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected HTTP call: ${invocation.memberName}');
}

void main() {
  late Directory tempDir;
  late AsrModelManager manager;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('asr_model_test_');
    manager = AsrModelManager(customModelDirectory: tempDir);
  });

  tearDown(() async {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('AsrModelManager — اختبارات توزيع النموذج وفحص النزاهة التشفيرية', () {
    test('1. كشف غياب النموذج عند عدم وجود الملفات', () async {
      final isInstalled = await manager.isModelInstalled();
      expect(isInstalled, isFalse);

      final isIntegrityValid = await manager.verifyModelIntegrity();
      expect(isIntegrityValid, isFalse);
    });

    test('2. التحقق من النزاهة ينجح فقط عند مطابقة بصمة SHA-256', () async {
      // Use the expected lengths to independently exercise the digest check.
      for (final spec in AsrModelManager.modelFiles) {
        final f = File('${tempDir.path}/${spec.fileName}');
        final handle = await f.open(mode: FileMode.write);
        await handle.truncate(spec.expectedSizeBytes);
        await handle.close();
      }

      final isInstalled = await manager.isModelInstalled();
      expect(isInstalled, isTrue);

      final isIntegrityValid = await manager.verifyModelIntegrity();
      // يجب أن يفشل لأن الهاش غير مطابق
      expect(isIntegrityValid, isFalse);
    });

    test('3. التحقق من تطابق أحجام وبصمات ملفات المشروع الفعلية', () async {
      final localProjectModelDir = Directory('models/arabic_asr');
      final projectManager = AsrModelManager(
        customModelDirectory: localProjectModelDir,
        customHttpClient: _NoNetworkClient(),
      );

      final isInstalled = await projectManager.isModelInstalled();
      expect(isInstalled, isTrue);

      final isIntegrityValid = await projectManager.verifyModelIntegrity();
      expect(isIntegrityValid, isTrue);
      final progress = await projectManager.downloadModel().toList();
      expect(progress.last.status, ModelDownloadStatus.completed);
      expect(
        progress.where((p) => p.status == ModelDownloadStatus.verifying),
        isEmpty,
      );
    });
  });
}
