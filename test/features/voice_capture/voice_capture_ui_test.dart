import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:masroofi_ai/core/audio/audio_recorder_service.dart';
import 'package:masroofi_ai/core/audio/microphone_permission_status.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/core/audio/transcription_engine.dart';
import 'package:masroofi_ai/core/audio/transcription_result.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_screen.dart';

class DummyAudioRecorderService implements AudioRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();

  @override
  Future<MicrophonePermissionStatus> checkPermission() async =>
      MicrophonePermissionStatus.granted;

  @override
  Future<MicrophonePermissionStatus> requestPermissionOnUserAction() async =>
      MicrophonePermissionStatus.granted;

  @override
  Future<RecordingSession> startCapture({required String captureId}) async {
    return RecordingSession(
      captureId: captureId,
      filePath: '/mock/$captureId.m4a',
      startedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<RecordedAudio> stop() async {
    return const RecordedAudio(
      captureId: 'cap_dummy',
      filePath: '/mock/cap_dummy.m4a',
      format: 'm4a',
      duration: Duration(seconds: 2),
      fileSizeBytes: 512,
    );
  }

  @override
  Future<void> cancelAndDelete() async {}

  @override
  Future<void> deleteAudioFile(String filePath) async {}

  @override
  Future<void> dispose() async {}
}

class DummyTranscriptionEngine implements SpeechTranscriptionEngine {
  @override
  Future<OfflineModelStatus> getStatus() async =>
      OfflineModelStatus.missingModel;

  @override
  Future<TranscriptionResult> transcribe(
    RecordedAudio audio, {
    String localeHint = 'ar-SY',
  }) async =>
      const TranscriptionResult(
        captureId: 'cap_dummy',
        transcript: '',
        engineName: 'dummy',
        isOnDeviceVerified: true,
      );

  @override
  Future<void> dispose() async {}
}

void main() {
  Widget buildTestableWidget() {
    return ProviderScope(
      overrides: [
        audioRecorderServiceProvider.overrideWithValue(DummyAudioRecorderService()),
        speechTranscriptionEngineProvider.overrideWithValue(DummyTranscriptionEngine()),
      ],
      child: const MaterialApp(
        home: VoiceCaptureScreen(),
      ),
    );
  }

  group('VoiceCaptureScreen UI & Flow Tests', () {
    testWidgets('1. تظهر شاشة التسجيل الصوتي في الحالة المبدئية مع خيارات التسجيل والكتابة اليدوية',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('التسجيل الصوتي الذكي'), findsOneWidget);
      expect(find.text('ابدأ التسجيل الصوتي'), findsOneWidget);
      expect(find.text('أو اكتب النص يدوياً بدون تسجيل'), findsOneWidget);
    });

    testWidgets('2. النقر على الكتابة اليدوية ينقل الشاشة إلى مرحلة مراجعة النص',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final manualBtn = find.text('أو اكتب النص يدوياً بدون تسجيل');
      expect(manualBtn, findsOneWidget);

      await tester.tap(manualBtn);
      await tester.pumpAndSettle();

      expect(find.text('مراجعة النص والتفريغ'), findsOneWidget);
      expect(find.text('حلّل النص واستخرج الحركات المالية'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('3. كتابة نص وتحليله يعرض شاشة مراجعة الحركات المالية',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // الانتقال للإدخال اليدوي
      await tester.tap(find.text('أو اكتب النص يدوياً بدون تسجيل'));
      await tester.pumpAndSettle();

      // كتابة نص
      await tester.enterText(
        find.byType(TextField),
        'صرفت خمسين ألف جديدة بنزين وخمسة وعشرين ألف أكل',
      );
      await tester.pumpAndSettle();

      // النقر على تحليل النص
      await tester.tap(find.text('حلّل النص واستخرج الحركات المالية'));
      await tester.pumpAndSettle();

      // التحقق من ظهور خطوة مراجعة وتأكيد الحركات
      expect(find.text('مراجعة وتأكيد الحركات'), findsOneWidget);
      expect(find.text('الملخص قبل التأكيد'), findsOneWidget);
      expect(find.textContaining('جاهزة'), findsOneWidget);
    });
  });
}
