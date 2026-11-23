import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/core/audio/transcription_engine.dart';
import 'package:masroofi_ai/core/audio/transcription_result.dart';
import 'package:masroofi_ai/features/voice_capture/data/asr_model_manager.dart';
import 'package:masroofi_ai/features/voice_capture/data/on_device_speech_engine.dart';

void main() {
  test(
    'a later probe distinguishes a complete corrupt bundle from missing files',
    () async {
      final directory = await Directory.systemTemp.createTemp('asr_probe_test');
      final engine = OnDeviceSpeechEngine(modelDirectoryPath: directory.path);
      addTearDown(() async {
        await engine.dispose();
        await directory.delete(recursive: true);
      });
      expect(await engine.getStatus(), OfflineModelStatus.missingModel);
      for (final spec in AsrModelManager.modelFiles) {
        await File(
          '${directory.path}/${spec.fileName}',
        ).writeAsString('invalid');
      }
      expect(await engine.getStatus(), OfflineModelStatus.invalidModel);
    },
  );

  group('OnDeviceSpeechEngine Unit Tests', () {
    test(
      '1. عند عدم وجود ملفات النموذج يعلن بأمانة عن missingModel ويرفض الاستدلال',
      () async {
        final engine = OnDeviceSpeechEngine(
          modelDirectoryPath: '/non/existent/path/models',
        );

        final status = await engine.getStatus();
        expect(status, OfflineModelStatus.missingModel);

        final result = await engine.transcribe(
          const RecordedAudio(
            captureId: 'cap_missing',
            filePath: '/mock/recording.wav',
            duration: Duration(seconds: 2),
            fileSizeBytes: 1024,
            format: 'wav',
          ),
        );

        expect(result.isSuccessful, isFalse);
        expect(result.errorCode, isNotNull);
        expect(result.transcript, isEmpty);

        await engine.dispose();
      },
    );

    test(
      '2. عند حقن customTranscriber يعيد حالة ready وينفذ الاستدلال بنجاح',
      () async {
        final engine = OnDeviceSpeechEngine(
          customTranscriber: (audio) async => TranscriptionResult(
            captureId: audio.captureId,
            transcript: 'صرفت خمسين ألف جديدة أكل',
            engineName: 'mock_custom',
            isOnDeviceVerified: true,
            wasOnline: false,
          ),
        );

        final status = await engine.getStatus();
        expect(status, OfflineModelStatus.ready);

        final result = await engine.transcribe(
          const RecordedAudio(
            captureId: 'cap_custom',
            filePath: '/mock/recording.wav',
            duration: Duration(seconds: 3),
            fileSizeBytes: 2048,
            format: 'wav',
          ),
        );

        expect(result.isSuccessful, isTrue);
        expect(result.transcript, 'صرفت خمسين ألف جديدة أكل');
        expect(result.isOnDeviceVerified, isTrue);
        expect(result.wasOnline, isFalse);

        await engine.dispose();
      },
    );

    test('3. عند تحرير المحرك dispose() يعيد رمز ENGINE_DISPOSED', () async {
      final engine = OnDeviceSpeechEngine();
      await engine.dispose();

      final status = await engine.getStatus();
      expect(status, OfflineModelStatus.error);

      final result = await engine.transcribe(
        const RecordedAudio(
          captureId: 'cap_disposed',
          filePath: '/mock/recording.wav',
          duration: Duration(seconds: 1),
          fileSizeBytes: 512,
          format: 'wav',
        ),
      );

      expect(result.errorCode, 'ENGINE_DISPOSED');
    });

    test(
      '4. لا يعلن حالة ready إذا كانت ملفات ONNX غير مكتملة أو فارغة',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('dummy_models');
        try {
          // إنشاء ملف وهمي فارغ
          File(
            '${tempDir.path}/tiny-encoder.int8.onnx',
          ).writeAsStringSync('dummy');

          final engine = OnDeviceSpeechEngine(modelDirectoryPath: tempDir.path);

          final status = await engine.getStatus();
          // الملفات غير مكتملة (ينقص decoder و tokens) والحجم أقل من 1MB
          expect(status, OfflineModelStatus.missingModel);

          await engine.dispose();
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
