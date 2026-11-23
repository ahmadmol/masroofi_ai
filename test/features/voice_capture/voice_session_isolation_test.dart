import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/core/audio/transcription_engine.dart';
import 'package:masroofi_ai/core/audio/transcription_result.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'voice_capture_controller_test.dart' as fixtures;

class DelayedEngine extends fixtures.MockTranscriptionEngine {
  DelayedEngine() {
    status = OfflineModelStatus.ready;
  }
  final pending = <Completer<TranscriptionResult>>[];
  final inputs = <RecordedAudio>[];
  @override
  Future<TranscriptionResult> transcribe(
    RecordedAudio audio, {
    String localeHint = 'ar-SY',
  }) {
    inputs.add(audio);
    final completer = Completer<TranscriptionResult>();
    pending.add(completer);
    return completer.future;
  }

  void finish(int index, String text, {String? wrongId}) {
    pending[index].complete(
      TranscriptionResult(
        captureId: wrongId ?? inputs[index].captureId,
        transcript: text,
        rawTranscript: text,
        engineName: 'controlled_test_double',
        isOnDeviceVerified: true,
      ),
    );
  }
}

const replay = RecordedAudio(
  captureId: 'same_wav_session',
  filePath: '/test/same_wav_session/recording.wav',
  duration: Duration(seconds: 4),
  fileSizeBytes: 128000,
  format: 'wav',
);
Future<void> waitForInputs(DelayedEngine engine, int count) async {
  for (var i = 0; i < 30 && engine.inputs.length < count; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(engine.inputs, hasLength(count));
}

void main() {
  late DelayedEngine engine;
  late fixtures.MockAudioRecorderService recorder;
  late ProviderContainer container;
  late VoiceCaptureController controller;
  setUp(() {
    engine = DelayedEngine();
    recorder = fixtures.MockAudioRecorderService();
    container = ProviderContainer(
      overrides: [
        audioRecorderServiceProvider.overrideWithValue(recorder),
        speechTranscriptionEngineProvider.overrideWithValue(engine),
      ],
    );
    controller = container.read(voiceCaptureControllerProvider.notifier);
  });
  tearDown(() => container.dispose());
  test(
    'two recorded sessions completing in reverse order cannot exchange text',
    () async {
      await controller.startRecording();
      final a = controller.stopRecording();
      await waitForInputs(engine, 1);
      controller.reset();
      await controller.startRecording();
      final b = controller.stopRecording();
      await waitForInputs(engine, 2);
      expect(engine.inputs[0].captureId, isNot(engine.inputs[1].captureId));
      engine.finish(1, 'الجلسة الثانية ثلاثين ألف');
      await b;
      engine.finish(0, 'الجلسة الأولى ألفين');
      await a;
      final state = container.read(voiceCaptureControllerProvider);
      expect(state.captureId, engine.inputs[1].captureId);
      expect(state.recordedAudio!.captureId, state.captureId);
      expect(state.transcript, 'الجلسة الثانية ثلاثين ألف');
      expect(state.rawAsrTranscript, state.transcript);
    },
  );
  test('replays of the same captureId use generation, not just ID', () async {
    final first = controller.transcribeExistingAudio(replay);
    await waitForInputs(engine, 1);
    final second = controller.transcribeExistingAudio(replay);
    await waitForInputs(engine, 2);
    engine.finish(1, 'ثلاثين ألف');
    await second;
    engine.finish(0, 'ألفين');
    await first;
    expect(
      container.read(voiceCaptureControllerProvider).transcript,
      'ثلاثين ألف',
    );
    expect(engine.inputs.every((a) => a.filePath == replay.filePath), isTrue);
    expect(recorder.starts, 0);
  });
  test('foreign capture result is rejected instead of displayed', () async {
    final task = controller.transcribeExistingAudio(replay);
    await waitForInputs(engine, 1);
    engine.finish(0, 'نتيجة تخص جلسة أخرى', wrongId: 'foreign');
    await task;
    final state = container.read(voiceCaptureControllerProvider);
    expect(state.stage, VoiceFlowStage.error);
    expect(state.transcript, isEmpty);
    expect(state.rawAsrTranscript, isEmpty);
  });
  test(
    'late ASR cannot overwrite manual input or inject repaired amounts',
    () async {
      final task = controller.transcribeExistingAudio(replay);
      await waitForInputs(engine, 1);
      controller.switchToManualTextInput();
      controller.updateTranscript('نص المستخدم');
      engine.finish(0, 'صرفت عشرين ألف قديمة قهوة وألفين سرفيس');
      await task;
      expect(
        container.read(voiceCaptureControllerProvider).transcript,
        'نص المستخدم',
      );
      expect(
        container.read(voiceCaptureControllerProvider).recordedAudio,
        isNull,
      );
    },
  );
  test(
    'production displays the actual engine error in numbers without silently fixing it',
    () async {
      const actual = 'صرفت عشرين ألف قديمة قهوة وألفين سرفيس';
      final task = controller.transcribeExistingAudio(replay);
      await waitForInputs(engine, 1);
      engine.finish(0, actual);
      await task;
      final state = container.read(voiceCaptureControllerProvider);
      expect(state.rawAsrTranscript, actual);
      expect(state.postprocessedTranscript, actual);
      expect(state.transcript, actual);
      expect(state.candidates, isEmpty);
      expect(state.requiresAsrReview, isTrue);
    },
  );
}
