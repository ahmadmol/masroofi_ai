import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/audio/audio_recorder_service.dart';
import '../../../core/audio/microphone_permission_status.dart';
import '../../../core/audio/recording_session.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/audio/transcription_result.dart';
import '../../../core/errors/failure_messages.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/asr_model_manager.dart';
import '../data/local_audio_recorder_service.dart';
import '../data/on_device_speech_engine.dart';
import '../domain/arabic_financial_parser.dart';
import '../domain/confirm_voice_candidates_use_case.dart';
import '../domain/extraction_candidate.dart';
import '../domain/parsing_result.dart';

/// مراحل تدفق دورة حياة التسجيل والمعالجة الصوتية
enum VoiceFlowStage {
  /// في وضع الاستعداد
  idle,

  /// تم رفض إذن الميكروفون
  permissionDenied,

  /// تم رفض إذن الميكروفون بشكل دائم
  permissionPermanentlyDenied,

  /// جاري التسجيل الحي
  recording,

  /// التسجيل متوقف مؤقتاً
  paused,

  /// جاري تفريغ الصوت إلى نص
  transcribing,

  /// شاشة تحرير النص ومراجعته قبل التحليل
  editingTranscript,

  /// جاري التحليل المالي المستقل
  parsing,

  /// شاشة مراجعة الحركات المالية المستخرجة
  reviewingCandidates,

  /// جاري ترحيل وحفظ الحركات المؤكدة في الدفتر
  committing,

  /// تم حفظ الحركات بنجاح
  committed,

  /// حدث خطأ
  error,
}

/// حالة واجهة الصوت
class VoiceCaptureState {
  const VoiceCaptureState({
    this.stage = VoiceFlowStage.idle,
    this.captureId = '',
    this.recordingDuration = Duration.zero,
    this.amplitude = 0.0,
    this.transcript = '',
    this.isTranscriptManuallyEntered = false,
    this.modelStatus = OfflineModelStatus.loading,
    this.modelDownloadProgress,
    this.recordedAudio,
    this.parsingResult,
    this.candidates = const [],
    this.commitResult,
    this.errorMessage,
    this.rawAsrTranscript = '',
    this.postprocessedTranscript = '',
    this.asrDiagnostics = const {},
    this.transcriptReviewed = false,
    this.hasUnclearTranscript = false,
  });

  /// الحد الأقصى الآمن للتسجيل الصوتي (60 ثانية)
  static const Duration maxRecordingDuration = Duration(seconds: 60);

  final VoiceFlowStage stage;
  final String captureId;
  final Duration recordingDuration;
  final double amplitude;
  final String transcript;
  final bool isTranscriptManuallyEntered;
  final OfflineModelStatus modelStatus;
  final ModelDownloadProgress? modelDownloadProgress;
  final RecordedAudio? recordedAudio;
  final ParsingResult? parsingResult;
  final List<ExtractionCandidate> candidates;
  final VoiceCommitResult? commitResult;
  final String? errorMessage;
  final String rawAsrTranscript;
  final String postprocessedTranscript;
  final Map<String, dynamic> asrDiagnostics;
  final bool transcriptReviewed;
  final bool hasUnclearTranscript;
  bool get requiresAsrReview => recordedAudio != null && !transcriptReviewed;

  bool get isRecording => stage == VoiceFlowStage.recording;
  bool get isPaused => stage == VoiceFlowStage.paused;
  bool get isDownloadingModel =>
      modelDownloadProgress != null &&
      (modelDownloadProgress!.status == ModelDownloadStatus.downloading ||
          modelDownloadProgress!.status == ModelDownloadStatus.verifying);

  /// الوقت المتبقي قبل الإيقاف التلقائي
  Duration get remainingRecordingDuration {
    final rem = maxRecordingDuration - recordingDuration;
    return rem.isNegative ? Duration.zero : rem;
  }

  VoiceCaptureState copyWith({
    VoiceFlowStage? stage,
    String? captureId,
    Duration? recordingDuration,
    double? amplitude,
    String? transcript,
    bool? isTranscriptManuallyEntered,
    OfflineModelStatus? modelStatus,
    ModelDownloadProgress? modelDownloadProgress,
    bool clearModelDownloadProgress = false,
    bool clearErrorMessage = false,
    RecordedAudio? recordedAudio,
    ParsingResult? parsingResult,
    List<ExtractionCandidate>? candidates,
    VoiceCommitResult? commitResult,
    String? errorMessage,
    String? rawAsrTranscript,
    String? postprocessedTranscript,
    Map<String, dynamic>? asrDiagnostics,
    bool? transcriptReviewed,
    bool? hasUnclearTranscript,
  }) {
    return VoiceCaptureState(
      stage: stage ?? this.stage,
      captureId: captureId ?? this.captureId,
      recordingDuration: recordingDuration ?? this.recordingDuration,
      amplitude: amplitude ?? this.amplitude,
      transcript: transcript ?? this.transcript,
      isTranscriptManuallyEntered:
          isTranscriptManuallyEntered ?? this.isTranscriptManuallyEntered,
      modelStatus: modelStatus ?? this.modelStatus,
      modelDownloadProgress: clearModelDownloadProgress
          ? null
          : (modelDownloadProgress ?? this.modelDownloadProgress),
      recordedAudio: recordedAudio ?? this.recordedAudio,
      parsingResult: parsingResult ?? this.parsingResult,
      candidates: candidates ?? this.candidates,
      commitResult: commitResult ?? this.commitResult,
      errorMessage: clearErrorMessage
          ? null
          : errorMessage ?? this.errorMessage,
      rawAsrTranscript: rawAsrTranscript ?? this.rawAsrTranscript,
      postprocessedTranscript:
          postprocessedTranscript ?? this.postprocessedTranscript,
      asrDiagnostics: asrDiagnostics ?? this.asrDiagnostics,
      transcriptReviewed: transcriptReviewed ?? this.transcriptReviewed,
      hasUnclearTranscript: hasUnclearTranscript ?? this.hasUnclearTranscript,
    );
  }
}

/// موفر خدمة تسجيل الصوت
final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final service = LocalAudioRecorderService(retainCompletedAudio: true);
  ref.onDispose(() => service.dispose());
  return service;
});

/// موفر محرك التعرف الصوتي المحلي
final speechTranscriptionEngineProvider = Provider<SpeechTranscriptionEngine>((
  ref,
) {
  final engine = OnDeviceSpeechEngine();
  ref.onDispose(() => engine.dispose());
  return engine;
});

/// موفر مدير توزيع نموذج الذكاء الاصطناعي
final asrModelManagerProvider = Provider<AsrModelManager>((ref) {
  return AsrModelManager();
});

/// موفر المحلل المالي للهجة السورية
final arabicFinancialParserProvider = Provider<ArabicFinancialParser>((ref) {
  return const DeterministicArabicFinancialParser();
});

/// متحكم وموفر حالة التسجيل الصوتي والمراجعة
final voiceCaptureControllerProvider =
    NotifierProvider<VoiceCaptureController, VoiceCaptureState>(
      VoiceCaptureController.new,
    );

class VoiceCaptureController extends Notifier<VoiceCaptureState> {
  static const _uuid = Uuid();
  Timer? _timer;
  Future<void>? _starting;
  bool _stopping = false;
  bool _recorderStopInFlight = false;
  int _generation = 0;
  int _statusRequest = 0;
  Future<void>? _modelStatusProbe;
  bool _disposed = false;

  bool _current(int generation, String captureId) =>
      !_disposed && _generation == generation && state.captureId == captureId;
  StreamSubscription<double>? _amplitudeSub;
  StreamSubscription<ModelDownloadProgress>? _modelDownloadSub;

  AudioRecorderService get _recorderService =>
      ref.read(audioRecorderServiceProvider);
  SpeechTranscriptionEngine get _transcriptionEngine =>
      ref.read(speechTranscriptionEngineProvider);
  ArabicFinancialParser get _parser => ref.read(arabicFinancialParserProvider);
  AsrModelManager get _modelManager => ref.read(asrModelManagerProvider);

  @override
  VoiceCaptureState build() {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      _stopTimers();
      _modelDownloadSub?.cancel();
    });
    unawaited(Future.microtask(refreshEngineStatus));
    return const VoiceCaptureState();
  }

  Future<void> refreshEngineStatus() {
    if (_disposed || state.isDownloadingModel) return Future.value();
    return _modelStatusProbe ??= _refreshEngineStatus().whenComplete(() {
      _modelStatusProbe = null;
    });
  }

  Future<void> _refreshEngineStatus() async {
    final request = ++_statusRequest;
    late final OfflineModelStatus status;
    state = state.copyWith(modelStatus: OfflineModelStatus.loading);
    try {
      status = await _transcriptionEngine.getStatus();
    } catch (_) {
      if (!_disposed && request == _statusRequest) {
        state = state.copyWith(modelStatus: OfflineModelStatus.error);
      }
      return;
    }
    if (_disposed || request != _statusRequest) return;
    state = state.copyWith(modelStatus: status);
  }

  /// بدء تنزيل وتثبيت النموذج من داخل التطبيق بموافقة المستخدم
  void startModelDownload() {
    if (state.isDownloadingModel ||
        (state.modelStatus != OfflineModelStatus.missingModel &&
            state.modelStatus != OfflineModelStatus.invalidModel)) {
      return;
    }
    _statusRequest++;
    state = state.copyWith(
      clearErrorMessage: true,
      modelDownloadProgress: ModelDownloadProgress(
        status: ModelDownloadStatus.downloading,
        progress: 0.0,
        downloadedBytes: 0,
        totalBytes: AsrModelManager.totalModelSizeBytes,
        currentFileName: 'بدء الاتصال...',
      ),
    );

    _modelDownloadSub = _modelManager.downloadModel().listen(
      (progress) async {
        state = state.copyWith(modelDownloadProgress: progress);
        if (progress.isCompleted ||
            progress.status == ModelDownloadStatus.cancelled) {
          await refreshEngineStatus();
        } else if (progress.isFailed) {
          state = state.copyWith(
            errorMessage:
                progress.errorMessage ??
                'تعذر تجهيز الإضافة بالصوت. حاول مجدداً.',
          );
        }
      },
      onError: (_) {
        state = state.copyWith(
          errorMessage: 'تعذر تجهيز الإضافة بالصوت. حاول مجدداً.',
          clearModelDownloadProgress: true,
        );
      },
    );
  }

  /// إلغاء تنزيل النموذج الجاري
  void cancelModelDownload() {
    _modelManager.cancelDownload();
  }

  /// بدء التسجيل الصوتي الفعلي مع طلب الإذن بنقر المستخدم فقط
  Future<void> startRecording() {
    if (_starting != null) return _starting!;
    if (state.isRecording ||
        state.isPaused ||
        _stopping ||
        _recorderStopInFlight ||
        state.stage == VoiceFlowStage.transcribing ||
        state.stage == VoiceFlowStage.committing) {
      return Future.value();
    }
    final task = _startRecording();
    _starting = task;
    return task.whenComplete(() => _starting = null);
  }

  Future<void> _startRecording() async {
    final generation = ++_generation;
    final permStatus = await _recorderService.requestPermissionOnUserAction();
    if (_disposed || generation != _generation) return;
    if (permStatus == MicrophonePermissionStatus.denied) {
      state = state.copyWith(
        stage: VoiceFlowStage.permissionDenied,
        errorMessage: 'لا يمكن التسجيل دون إذن استخدام الميكروفون',
      );
      return;
    } else if (permStatus == MicrophonePermissionStatus.permanentlyDenied) {
      state = state.copyWith(
        stage: VoiceFlowStage.permissionPermanentlyDenied,
        errorMessage: 'يرجى تفعيل إذن الميكروفون من إعدادات الهاتف للمتابعة',
      );
      return;
    }

    final newCaptureId = 'cap_${_uuid.v4()}';

    try {
      final session = await _recorderService.startCapture(
        captureId: newCaptureId,
      );
      if (_disposed || generation != _generation) {
        await _recorderService.cancelAndDelete();
        return;
      }
      if (session.captureId != newCaptureId) {
        await _recorderService.cancelAndDelete();
        throw StateError('RECORDER_CAPTURE_ID_MISMATCH');
      }

      _timer?.cancel();
      _amplitudeSub?.cancel();

      state = VoiceCaptureState(
        stage: VoiceFlowStage.recording,
        captureId: newCaptureId,
        recordingDuration: Duration.zero,
        amplitude: 0.0,
        transcript: '',
        isTranscriptManuallyEntered: false,
        modelStatus: state.modelStatus,
        modelDownloadProgress: state.modelDownloadProgress,
      );

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!_current(generation, newCaptureId)) return;
        final newDuration = Duration(seconds: timer.tick);
        state = state.copyWith(recordingDuration: newDuration);

        // حد أمان صارم: الإيقاف التلقائي عند بلوغ 60 ثانية لحماية الذاكرة ومنع التسجيل غير المقصود
        if (newDuration >= VoiceCaptureState.maxRecordingDuration) {
          stopRecording();
        }
      });

      _amplitudeSub = _recorderService.amplitudeStream.listen((amp) {
        if (_current(generation, newCaptureId)) {
          state = state.copyWith(amplitude: amp);
        }
      });
    } catch (error) {
      _stopTimers();
      state = state.copyWith(
        stage: VoiceFlowStage.error,
        errorMessage: FailureMessages.forUser(
          error,
          fallback: 'تعذر بدء التسجيل. حاول مجدداً.',
        ),
      );
    }
  }

  /// إيقاف مؤقت للتسجيل
  Future<void> pauseRecording() async {
    final generation = _generation;
    final captureId = state.captureId;
    try {
      await _recorderService.pause();
      if (!_current(generation, captureId)) return;
      _stopTimers();
      state = state.copyWith(stage: VoiceFlowStage.paused);
    } catch (_) {
      state = state.copyWith(errorMessage: 'تعذر إيقاف التسجيل مؤقتاً.');
    }
  }

  /// استئناف التسجيل
  Future<void> resumeRecording() async {
    final generation = _generation;
    final newCaptureId = state.captureId;
    try {
      await _recorderService.resume();
      if (!_current(generation, newCaptureId)) return;
      state = state.copyWith(stage: VoiceFlowStage.recording);

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!_current(generation, newCaptureId)) return;
        final newDuration =
            state.recordingDuration + const Duration(seconds: 1);
        state = state.copyWith(recordingDuration: newDuration);

        if (newDuration >= VoiceCaptureState.maxRecordingDuration) {
          stopRecording();
        }
      });

      _amplitudeSub = _recorderService.amplitudeStream.listen((amp) {
        if (_current(generation, newCaptureId)) {
          state = state.copyWith(amplitude: amp);
        }
      });
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'تعذر استئناف التسجيل. حاول مجدداً.',
      );
    }
  }

  /// إيقاف التسجيل والانتقال لتفريغ الصوت أو التحرير
  Future<void> stopRecording() async {
    if (_stopping || (!state.isRecording && !state.isPaused)) return;
    final generation = _generation;
    final captureId = state.captureId;
    _stopping = true;
    _recorderStopInFlight = true;
    state = state.copyWith(stage: VoiceFlowStage.transcribing);
    _stopTimers();
    try {
      late final RecordedAudio audio;
      try {
        audio = await _recorderService.stop();
      } finally {
        _recorderStopInFlight = false;
      }
      if (!_current(generation, captureId)) return;
      if (audio.captureId != captureId) {
        throw StateError('RECORDED_AUDIO_CAPTURE_ID_MISMATCH');
      }
      await _transcribeAudio(audio, generation, captureId);
    } catch (_) {
      if (!_current(generation, captureId)) return;
      state = state.copyWith(
        stage: VoiceFlowStage.error,
        errorMessage: 'تعذر تجهيز التسجيل. حاول مجدداً أو اكتب المصروف.',
      );
    } finally {
      if (_generation == generation) _stopping = false;
    }
  }

  Future<void> _transcribeAudio(
    RecordedAudio audio,
    int generation,
    String captureId,
  ) async {
    state = state.copyWith(
      stage: VoiceFlowStage.transcribing,
      recordedAudio: audio,
    );

    // فحص حالة محرك ASR
    var modelStatus = state.isDownloadingModel
        ? OfflineModelStatus.loading
        : OfflineModelStatus.error;
    if (!state.isDownloadingModel) {
      try {
        modelStatus = await _transcriptionEngine.getStatus();
      } catch (_) {
        // The recording is still available for retry or manual editing.
      }
    }
    if (!_current(generation, captureId)) return;
    state = state.copyWith(modelStatus: modelStatus);

    if (modelStatus == OfflineModelStatus.ready) {
      final result = await _transcriptionEngine
          .transcribe(audio)
          .catchError(
            (Object _) => TranscriptionResult(
              captureId: captureId,
              transcript: '',
              engineName: 'local',
              isOnDeviceVerified: false,
              errorCode: 'INFERENCE_FAILED',
            ),
          );
      if (!_current(generation, captureId)) return;
      if (result.captureId != captureId) {
        throw StateError('ASR_RESULT_CAPTURE_ID_MISMATCH');
      }
      if (result.isSuccessful) {
        state = state.copyWith(
          stage: VoiceFlowStage.editingTranscript,
          transcript: result.transcript,
          rawAsrTranscript: result.rawTranscript ?? result.transcript,
          postprocessedTranscript: result.transcript,
          asrDiagnostics: result.diagnostics,
          transcriptReviewed: false,
          isTranscriptManuallyEntered: false,
          hasUnclearTranscript: false,
          clearErrorMessage: true,
        );
      } else {
        state = state.copyWith(
          stage: VoiceFlowStage.editingTranscript,
          transcript: '',
          isTranscriptManuallyEntered: false,
          hasUnclearTranscript: result.hasUnclearTranscript,
          errorMessage:
              'لم نتمكن من فهم التسجيل. يمكنك المحاولة مجدداً أو كتابة المصروف.',
        );
      }
    } else {
      // لا يوجد نموذج ASR محلي مثبت
      state = state.copyWith(
        stage: VoiceFlowStage.editingTranscript,
        transcript: '',
        isTranscriptManuallyEntered: false,
        errorMessage:
            'جهّز الإضافة بالصوت أو اكتب المصروف. يمكنك حفظ التسجيل كمسودة.',
      );
    }
  }

  /// Replays the selected original WAV through the actual production flow.
  /// Never creates or commits transactions.
  Future<void> transcribeExistingAudio(RecordedAudio audio) async {
    if (state.isRecording ||
        state.isPaused ||
        _starting != null ||
        _recorderStopInFlight ||
        state.stage == VoiceFlowStage.committing) {
      throw StateError('VOICE_CAPTURE_BUSY');
    }
    final generation = ++_generation;
    _stopping = false;
    state = VoiceCaptureState(
      captureId: audio.captureId,
      recordedAudio: audio,
      stage: VoiceFlowStage.transcribing,
      modelStatus: state.modelStatus,
      modelDownloadProgress: state.modelDownloadProgress,
    );
    try {
      await _transcribeAudio(audio, generation, audio.captureId);
    } catch (_) {
      if (_current(generation, audio.captureId)) {
        state = state.copyWith(
          stage: VoiceFlowStage.error,
          errorMessage:
              'لم نتمكن من فهم التسجيل. يمكنك المحاولة مجدداً أو كتابة المصروف.',
        );
      }
    }
  }

  /// إلغاء التسجيل وحذف الملف الصوتي المؤقت بأمان
  Future<void> cancelRecording() async {
    _generation++;
    await _starting;
    _stopTimers();
    if (state.recordedAudio != null) {
      await _recorderService.deleteAudioFile(state.recordedAudio!.filePath);
    }
    await _recorderService.cancelAndDelete();
    reset();
  }

  /// تفعيل الإدخال اليدوي للنص مباشرة دون تسجيل صوت
  void switchToManualTextInput() {
    _generation++;
    _stopping = false;
    _stopTimers();
    final newCaptureId = 'cap_manual_${_uuid.v4()}';
    state = VoiceCaptureState(
      modelStatus: state.modelStatus,
      stage: VoiceFlowStage.editingTranscript,
      captureId: newCaptureId,
      transcript: '',
      isTranscriptManuallyEntered: true,
      modelDownloadProgress: state.modelDownloadProgress,
    );
  }

  /// تحديث نص التفريغ عند تحريره بواسطة المستخدم
  void updateTranscript(String text) {
    state = state.copyWith(
      transcript: text,
      transcriptReviewed: false,
      candidates: [],
      stage: VoiceFlowStage.editingTranscript,
    );
  }

  void acknowledgeTranscript(bool reviewed) {
    state = state.copyWith(transcriptReviewed: reviewed);
  }

  /// تحليل النص عبر المحلل المالي المحلي (Syrian Dialect Parser)
  void parseTranscript(ParsingContext context) {
    if (state.requiresAsrReview) {
      state = state.copyWith(
        errorMessage:
            'راجع النص والأرقام وتأكد أنها تطابق كلامك، أو أعد التسجيل.',
      );
      return;
    }
    previewTranscript(context);
  }

  /// Preview never grants permission to commit financial transactions.
  void previewTranscript(ParsingContext context) {
    final textToParse = state.transcript.trim();
    if (textToParse.isEmpty) {
      state = state.copyWith(
        errorMessage: 'يرجى إدخال أو نطق جملة المصروف قبل التحليل',
      );
      return;
    }

    state = state.copyWith(stage: VoiceFlowStage.parsing);

    final result = _parser.parse(
      textToParse,
      context,
      captureId: state.captureId,
    );

    state = state.copyWith(
      stage: VoiceFlowStage.reviewingCandidates,
      parsingResult: result,
      candidates: result.candidates,
      clearErrorMessage: true,
    );
  }

  /// تعديل بيانات مرشح محدد أثناء المراجعة
  void updateCandidate(int index, ExtractionCandidate updated) {
    if (index < 0 || index >= state.candidates.length) return;
    final updatedList = List<ExtractionCandidate>.from(state.candidates);
    updatedList[index] = updated;
    state = state.copyWith(candidates: updatedList);
  }

  /// استبعاد أو حذف مرشح من الدفعة
  void removeCandidate(int index) {
    if (index < 0 || index >= state.candidates.length) return;
    final updatedList = List<ExtractionCandidate>.from(state.candidates);
    updatedList.removeAt(index);
    state = state.copyWith(candidates: updatedList);
  }

  /// إضافة مرشح جديد يدوياً إلى الدفعة
  void addCandidate(ExtractionCandidate newCandidate) {
    final updatedList = List<ExtractionCandidate>.from(state.candidates)
      ..add(newCandidate);
    state = state.copyWith(candidates: updatedList);
  }

  /// تأكيد وحفظ المرشحات في الدفتر المالي
  Future<VoiceCommitResult> commitCandidates(
    ConfirmVoiceCandidatesUseCase useCase,
  ) async {
    if (state.requiresAsrReview) {
      throw StateError('ASR_TRANSCRIPT_REVIEW_REQUIRED');
    }
    if (state.stage == VoiceFlowStage.committing) {
      throw StateError('VOICE_COMMIT_ALREADY_ACTIVE');
    }
    state = state.copyWith(stage: VoiceFlowStage.committing);

    final readyCandidates = state.candidates
        .where((c) => c.canBeCommitted)
        .toList();

    late final VoiceCommitResult result;
    try {
      result = await useCase.execute(
        captureId: state.captureId,
        approvedCandidates: readyCandidates,
      );
    } catch (_) {
      state = state.copyWith(
        stage: VoiceFlowStage.reviewingCandidates,
        errorMessage: 'تعذر الحفظ. راجع الحركات ثم أعد المحاولة.',
      );
      rethrow;
    }

    // حذف الملف الصوتي المؤقت بعد نجاح الحفظ لضمان الخصوصية وعدم تراكم المخلفات
    String? cleanupError;
    if (result.isFullSuccess && state.recordedAudio != null) {
      try {
        final audio = state.recordedAudio!;
        final settings = await ref.read(settingsControllerProvider.future);
        if (ref.mounted && settings.autoDeleteAudioAfterConfirmation) {
          await _recorderService.deleteAudioFile(audio.filePath);
        }
      } catch (_) {
        cleanupError = 'تم الحفظ، لكن تعذر حذف التسجيل المؤقت.';
      }
    }

    state = state.copyWith(
      stage: result.isFullSuccess
          ? VoiceFlowStage.committed
          : VoiceFlowStage.reviewingCandidates,
      candidates: result.isFullSuccess
          ? state.candidates
          : result.failedCandidates,
      errorMessage:
          cleanupError ??
          (result.isFullSuccess
              ? null
              : 'تعذر حفظ بعض الحركات. راجعها وأعد المحاولة؛ الحركات المحفوظة لن تتكرر.'),
      commitResult: result,
    );

    return result;
  }

  /// إعادة تعيين التدفق الصوتي بالكامل
  void reset() {
    _generation++;
    _stopping = false;
    _stopTimers();
    state = VoiceCaptureState(
      modelStatus: state.modelStatus,
      modelDownloadProgress: state.modelDownloadProgress,
    );
  }

  void _stopTimers() {
    _timer?.cancel();
    _timer = null;
    _amplitudeSub?.cancel();
    _amplitudeSub = null;
  }
}
