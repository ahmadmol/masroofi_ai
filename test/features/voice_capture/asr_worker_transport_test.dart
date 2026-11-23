import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/features/voice_capture/data/on_device_speech_engine.dart';

void main() {
  test(
    'status Future must never be captured by inference worker message',
    () async {
      final engine = OnDeviceSpeechEngine(
        modelDirectoryPath: '/missing/asr_transport_fixture',
      );
      final probe = engine.getStatus();
      final result = await engine.transcribe(
        const RecordedAudio(
          captureId: 'transport',
          filePath: '/missing/transport.wav',
          duration: Duration(seconds: 1),
          fileSizeBytes: 32044,
          format: 'wav',
        ),
      );
      await probe;
      expect(result.isSuccessful, isFalse);
      expect(result.errorCode, isNotNull);
      await engine.dispose();
    },
  );
}
