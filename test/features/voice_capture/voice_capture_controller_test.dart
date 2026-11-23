import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:masroofi_ai/core/audio/audio_recorder_service.dart';
import 'package:masroofi_ai/core/audio/microphone_permission_status.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/core/audio/transcription_engine.dart';
import 'package:masroofi_ai/core/audio/transcription_result.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/voice_capture/domain/arabic_financial_parser.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';
import 'package:masroofi_ai/features/voice_capture/domain/confirm_voice_candidates_use_case.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';

/// مسجل وهمي للاختبار
class MockAudioRecorderService implements AudioRecorderService {
  MicrophonePermissionStatus permStatus = MicrophonePermissionStatus.granted;
  bool isRecording = false;
  String currentCaptureId = '';
  int starts = 0, stops = 0;

  @override
  Stream<double> get amplitudeStream => const Stream.empty();

  @override
  Future<MicrophonePermissionStatus> checkPermission() async => permStatus;

  @override
  Future<MicrophonePermissionStatus> requestPermissionOnUserAction() async =>
      permStatus;

  @override
  Future<RecordingSession> startCapture({required String captureId}) async {
    starts++;
    currentCaptureId = captureId;
    isRecording = true;
    return RecordingSession(
      captureId: captureId,
      filePath: '/mock/$captureId.m4a',
      startedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> pause() async {
    isRecording = false;
  }

  @override
  Future<void> resume() async {
    isRecording = true;
  }

  @override
  Future<RecordedAudio> stop() async {
    stops++;
    isRecording = false;
    return RecordedAudio(
      captureId: currentCaptureId,
      filePath: '/mock/cap_test.m4a',
      format: 'm4a',
      duration: Duration(seconds: 3),
      fileSizeBytes: 1024,
    );
  }

  @override
  Future<void> cancelAndDelete() async {
    isRecording = false;
  }

  bool deleteAudioFileCalled = false;
  String? deletedFilePath;

  @override
  Future<void> deleteAudioFile(String filePath) async {
    deleteAudioFileCalled = true;
    deletedFilePath = filePath;
  }

  @override
  Future<void> dispose() async {}
}

/// محرك تفريغ وهمي
class MockTranscriptionEngine implements SpeechTranscriptionEngine {
  OfflineModelStatus status = OfflineModelStatus.missingModel;
  TranscriptionResult mockResult = const TranscriptionResult(
    captureId: 'cap_test',
    transcript: '',
    engineName: 'mock',
    isOnDeviceVerified: true,
  );

  @override
  Future<OfflineModelStatus> getStatus() async => status;

  @override
  Future<TranscriptionResult> transcribe(
    RecordedAudio audio, {
    String localeHint = 'ar-SY',
  }) async => TranscriptionResult(
    captureId: audio.captureId,
    transcript: mockResult.transcript,
    rawTranscript: mockResult.rawTranscript,
    engineName: mockResult.engineName,
    isOnDeviceVerified: mockResult.isOnDeviceVerified,
    errorCode: mockResult.errorCode,
  );

  @override
  Future<void> dispose() async {}
}

class FixedCommitUseCase implements ConfirmVoiceCandidatesUseCase {
  FixedCommitUseCase(this.result);
  final VoiceCommitResult result;
  @override
  TransactionsRepository get transactionsRepository =>
      throw UnimplementedError();
  @override
  Future<VoiceCommitResult> execute({
    required String captureId,
    required List<ExtractionCandidate> approvedCandidates,
  }) async => result;
}

void main() {
  late MockAudioRecorderService mockRecorder;
  late MockTranscriptionEngine mockEngine;
  late ProviderContainer container;
  late bool autoDeleteAudio;

  setUp(() {
    autoDeleteAudio = true;
    mockRecorder = MockAudioRecorderService();
    mockEngine = MockTranscriptionEngine();
    container = ProviderContainer(
      overrides: [
        audioRecorderServiceProvider.overrideWithValue(mockRecorder),
        speechTranscriptionEngineProvider.overrideWithValue(mockEngine),
        settingsControllerProvider.overrideWith(
          () => _AudioSettings(() => autoDeleteAudio),
        ),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  group('VoiceCaptureController Unit Tests', () {
    test(
      'model status does not revert to missing across recording and reset',
      () async {
        mockEngine.status = OfflineModelStatus.ready;
        final controller = container.read(
          voiceCaptureControllerProvider.notifier,
        );
        expect(
          container.read(voiceCaptureControllerProvider).modelStatus,
          OfflineModelStatus.loading,
        );
        await controller.refreshEngineStatus();
        expect(
          container.read(voiceCaptureControllerProvider).modelStatus,
          OfflineModelStatus.ready,
        );
        controller.reset();
        await controller.startRecording();
        expect(
          container.read(voiceCaptureControllerProvider).modelStatus,
          OfflineModelStatus.ready,
        );
        await controller.stopRecording();
        expect(
          container.read(voiceCaptureControllerProvider).modelStatus,
          OfflineModelStatus.ready,
        );
      },
    );

    for (final (code, message) in <(String?, String)>[
      ('INFERENCE_FAILED', 'لم نتمكن من فهم التسجيل'),
      (null, 'لم نتمكن من فهم التسجيل'),
    ]) {
      test(
        'classifies empty transcription with $code and keeps audio',
        () async {
          mockEngine.status = OfflineModelStatus.ready;
          mockEngine.mockResult = TranscriptionResult(
            captureId: 'unused',
            transcript: '',
            engineName: 'mock',
            isOnDeviceVerified: true,
            errorCode: code,
          );
          final controller = container.read(
            voiceCaptureControllerProvider.notifier,
          );
          await controller.startRecording();
          await controller.stopRecording();
          final state = container.read(voiceCaptureControllerProvider);
          expect(state.stage, VoiceFlowStage.editingTranscript);
          expect(state.errorMessage, startsWith(message));
          expect(state.recordedAudio, isNotNull);
          expect(state.requiresAsrReview, isTrue);
        },
      );
    }
    test(
      'overlapping start and stop requests share one physical recording',
      () async {
        final controller = container.read(
          voiceCaptureControllerProvider.notifier,
        );
        await Future.wait([
          controller.startRecording(),
          controller.startRecording(),
        ]);
        expect(mockRecorder.starts, 1);
        await Future.wait([
          controller.stopRecording(),
          controller.stopRecording(),
        ]);
        expect(mockRecorder.stops, 1);
      },
    );
    test(
      'unconfirmed preview never opens the commit gate; edits clear cards',
      () async {
        final controller = container.read(
          voiceCaptureControllerProvider.notifier,
        );
        await controller.startRecording();
        await controller.stopRecording();
        controller.updateTranscript(
          'صرفت عشرين ألف قديمة قهوة وثلاثين ألف سرفيس',
        );
        controller.previewTranscript(
          ParsingContext(
            nowLocal: DateTime.now(),
            requireExplicitEraPerClause: true,
          ),
        );
        final state = container.read(voiceCaptureControllerProvider);
        expect(state.candidates, hasLength(2));
        expect(state.candidates.first.amountNewSypQirsh, 20000);
        expect(
          state.candidates.last.ambiguities,
          contains(AmbiguityReason.ambiguousEra),
        );
        expect(state.requiresAsrReview, isTrue);
        controller.updateTranscript('');
        expect(
          container.read(voiceCaptureControllerProvider).candidates,
          isEmpty,
        );
      },
    );
    test(
      'ASR review gate blocks extraction and commit and resets after edits',
      () async {
        mockEngine.status = OfflineModelStatus.ready;
        mockEngine.mockResult = const TranscriptionResult(
          captureId: 'cap_test',
          transcript: 'كلام خاطئ',
          rawTranscript: 'كلام خاطئ خام',
          engineName: 'mock',
          isOnDeviceVerified: true,
        );
        final controller = container.read(
          voiceCaptureControllerProvider.notifier,
        );
        await controller.startRecording();
        await controller.stopRecording();
        controller.parseTranscript(
          ParsingContext(
            nowLocal: DateTime.now(),
            activeAccounts: [],
            availableCategories: [],
          ),
        );
        expect(
          container.read(voiceCaptureControllerProvider).candidates,
          isEmpty,
        );
        final useCase = FixedCommitUseCase(
          const VoiceCommitResult(
            captureId: 'cap_test',
            committedCandidates: [],
            failedCandidates: [],
            savedTransactionIds: [],
          ),
        );
        await expectLater(
          controller.commitCandidates(useCase),
          throwsStateError,
        );
        controller.acknowledgeTranscript(true);
        expect(
          container.read(voiceCaptureControllerProvider).requiresAsrReview,
          false,
        );
        controller.updateTranscript('تصحيح يدوي لا يعد إثبات ASR');
        expect(
          container.read(voiceCaptureControllerProvider).requiresAsrReview,
          true,
        );
        expect(
          container.read(voiceCaptureControllerProvider).rawAsrTranscript,
          'كلام خاطئ خام',
        );
      },
    );
    for (final autoDelete in [true, false]) {
      test(
        'WAV is retained after failed commit; full commit honors auto-delete=$autoDelete',
        () async {
          autoDeleteAudio = autoDelete;
          final controller = container.read(
            voiceCaptureControllerProvider.notifier,
          );
          await controller.startRecording();
          await controller.stopRecording();
          controller.acknowledgeTranscript(true);
          final candidate = ExtractionCandidate(
            candidateId: 'c1',
            captureId: 'cap_test',
            rawFragment: '',
            normalizedText: '',
            intent: TransactionIntent.expense,
            occurredAtUtc: DateTime.utc(2026),
          );
          await controller.commitCandidates(
            FixedCommitUseCase(
              VoiceCommitResult(
                captureId: 'cap_test',
                committedCandidates: [],
                failedCandidates: [candidate],
                savedTransactionIds: [],
              ),
            ),
          );
          expect(mockRecorder.deleteAudioFileCalled, isFalse);
          await controller.commitCandidates(
            FixedCommitUseCase(
              VoiceCommitResult(
                captureId: 'cap_test',
                committedCandidates: [candidate],
                failedCandidates: [],
                savedTransactionIds: ['tx_test'],
              ),
            ),
          );
          expect(
            mockRecorder.deletedFilePath,
            autoDelete ? '/mock/cap_test.m4a' : null,
          );
        },
      );
    }
    test('1. الحالة الافتراضية تكون idle مع نموذج مفقود بأمانة', () async {
      final state = container.read(voiceCaptureControllerProvider);

      expect(state.stage, VoiceFlowStage.idle);
      expect(state.candidates, isEmpty);
      expect(state.transcript, isEmpty);
    });

    test(
      '2. التحويل إلى الإدخال اليدوي ينشئ معرف التقاط وينتقل إلى تحرير النص',
      () {
        final controller = container.read(
          voiceCaptureControllerProvider.notifier,
        );

        controller.switchToManualTextInput();
        final state = container.read(voiceCaptureControllerProvider);

        expect(state.stage, VoiceFlowStage.editingTranscript);
        expect(state.isTranscriptManuallyEntered, isTrue);
        expect(state.captureId, startsWith('cap_manual_'));
      },
    );

    test('3. تحديث النص وتحليله يستخرج المرشحات وينتقل للمراجعة', () {
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );

      controller.switchToManualTextInput();
      controller.updateTranscript('صرفت ميتين ليرة سورية أكل بالنقدي');

      final context = ParsingContext(
        nowLocal: DateTime.utc(2026, 3, 1),
        activeAccounts: [
          FinancialAccount(
            id: 'acc_cash',
            name: 'نقدي',
            type: AccountType.cash,
            createdAtUtc: DateTime.utc(2026, 1, 1),
          ),
        ],
        availableCategories: const [
          Category(
            id: 'cat_food',
            name: 'طعام ومشروبات',
            kind: CategoryKind.expense,
            iconKey: 'restaurant',
            colorToken: 'food',
            order: 1,
            isBuiltIn: true,
          ),
        ],
        defaultAccountId: 'acc_cash',
      );

      controller.parseTranscript(context);

      final state = container.read(voiceCaptureControllerProvider);
      expect(state.stage, VoiceFlowStage.reviewingCandidates);
      expect(state.candidates.length, 1);
      expect(
        state.candidates.first.amountNewSypQirsh,
        20000,
      ); // ميتين ليرة جديدة = 200 ليرة جديدة = 20,000 قرش
      expect(state.candidates.first.categoryId, 'cat_food');
    });

    test('4. تعديل واستبعاد وإضافة مرشح أثناء المراجعة', () {
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );
      final now = DateTime.utc(2026, 3, 1);

      final candidate1 = ExtractionCandidate(
        candidateId: 'c1',
        captureId: 'cap_1',
        rawFragment: 'أول حركة',
        normalizedText: 'اول حركه',
        intent: TransactionIntent.expense,
        amountNewSypQirsh: 50000,
        occurredAtUtc: now,
        reviewStatus: CandidateReviewStatus.ready,
      );
      final candidate2 = ExtractionCandidate(
        candidateId: 'c2',
        captureId: 'cap_1',
        rawFragment: 'ثاني حركة',
        normalizedText: 'ثاني حركه',
        intent: TransactionIntent.expense,
        amountNewSypQirsh: 80000,
        occurredAtUtc: now,
        reviewStatus: CandidateReviewStatus.ready,
      );

      controller.addCandidate(candidate1);
      controller.addCandidate(candidate2);

      var state = container.read(voiceCaptureControllerProvider);
      expect(state.candidates.length, 2);

      // تعديل الأول
      controller.updateCandidate(
        0,
        candidate1.copyWith(amountNewSypQirsh: 60000),
      );
      state = container.read(voiceCaptureControllerProvider);
      expect(state.candidates[0].amountNewSypQirsh, 60000);

      // استبعاد الثاني
      controller.removeCandidate(1);
      state = container.read(voiceCaptureControllerProvider);
      expect(state.candidates.length, 1);
      expect(state.candidates.first.candidateId, 'c1');
    });

    test('5. منع التسجيل عند رفض إذن الميكروفون', () async {
      mockRecorder.permStatus = MicrophonePermissionStatus.denied;
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );

      await controller.startRecording();
      final state = container.read(voiceCaptureControllerProvider);

      expect(state.stage, VoiceFlowStage.permissionDenied);
      expect(state.errorMessage, contains('إذن استخدام الميكروفون'));
    });

    test('6. بدء التسجيل بنجاح ثم إيقافه ينقل إلى شاشة مراجعة النص', () async {
      mockRecorder.permStatus = MicrophonePermissionStatus.granted;
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );

      await controller.startRecording();
      var state = container.read(voiceCaptureControllerProvider);
      expect(state.stage, VoiceFlowStage.recording);
      expect(mockRecorder.isRecording, isTrue);

      await controller.stopRecording();
      state = container.read(voiceCaptureControllerProvider);
      // لأن الموديل مفقود، ينتقل لـ editingTranscript مع إمكانية الكتابة اليدوية الصادقة
      expect(state.stage, VoiceFlowStage.editingTranscript);
      expect(mockRecorder.isRecording, isFalse);
    });

    test('7. إعادة التعيين reset ترجع الحالة للبداية', () {
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );

      controller.switchToManualTextInput();
      controller.updateTranscript('نص للاختبار');
      controller.reset();

      final state = container.read(voiceCaptureControllerProvider);
      expect(state.stage, VoiceFlowStage.idle);
      expect(state.transcript, isEmpty);
      expect(state.candidates, isEmpty);
    });

    test('8. إلغاء التسجيل بعد إيقافه يحذف الملف الصوتي المؤقت', () async {
      mockRecorder.permStatus = MicrophonePermissionStatus.granted;
      final controller = container.read(
        voiceCaptureControllerProvider.notifier,
      );

      await controller.startRecording();
      await controller.stopRecording();
      expect(
        container.read(voiceCaptureControllerProvider).recordedAudio,
        isNotNull,
      );

      await controller.cancelRecording();
      expect(mockRecorder.deleteAudioFileCalled, isTrue);
      expect(mockRecorder.deletedFilePath, '/mock/cap_test.m4a');
    });
  });
}

class _AudioSettings extends SettingsController {
  _AudioSettings(this.autoDelete);

  final bool Function() autoDelete;

  @override
  Future<AppSettings> build() async =>
      AppSettings(autoDeleteAudioAfterConfirmation: autoDelete());
}
