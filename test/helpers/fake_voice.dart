import 'dart:async';

import 'package:masroofi_ai/core/audio/audio_recorder_service.dart';
import 'package:masroofi_ai/core/audio/microphone_permission_status.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';

/// مسجل صوت وهمي للاختبارات: يمنح الإذن ولا يلمس الميكروفون أو الملفات.
class FakeAudioRecorderService implements AudioRecorderService {
  FakeAudioRecorderService({
    this.permission = MicrophonePermissionStatus.granted,
  });

  MicrophonePermissionStatus permission;
  final _amplitude = StreamController<double>.broadcast();
  RecordingSession? _session;
  int starts = 0;

  void emitAmplitude(double value) => _amplitude.add(value);

  @override
  Stream<double> get amplitudeStream => _amplitude.stream;

  @override
  Future<MicrophonePermissionStatus> checkPermission() async => permission;

  @override
  Future<MicrophonePermissionStatus> requestPermissionOnUserAction() async =>
      permission;

  @override
  Future<RecordingSession> startCapture({required String captureId}) async {
    starts++;
    return _session = RecordingSession(
      captureId: captureId,
      filePath: '/fake/$captureId/recording.wav',
      startedAt: DateTime.now(),
      isPaused: false,
    );
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<RecordedAudio> stop() async {
    final s = _session!;
    _session = null;
    return RecordedAudio(
      captureId: s.captureId,
      filePath: s.filePath,
      duration: const Duration(seconds: 2),
      fileSizeBytes: 0,
      format: 'wav',
    );
  }

  @override
  Future<void> cancelAndDelete() async => _session = null;

  @override
  Future<void> deleteAudioFile(String filePath) async {}

  @override
  Future<void> dispose() async => _amplitude.close();
}
