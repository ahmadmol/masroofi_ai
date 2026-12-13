import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/audio/audio_capture_failure.dart';
import '../../../core/audio/microphone_permission_status.dart';
import '../../../core/audio/recording_session.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../categories/domain/category.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../data/gemini_client.dart';
import '../data/live_speech_service.dart';
import '../data/local_audio_recorder_service.dart';
import '../data/voice_analysis_service.dart';
import '../domain/confirm_voice_candidates_use_case.dart';
import '../domain/extraction_candidate.dart';
import 'voice_providers.dart';

/// مراحل جلسة الإدخال الصوتي.
enum VoicePhase {
  idle,
  preparing,
  listening,
  processing,
  review,
  saving,
  saved,
  error,
}

/// طريقة الالتقاط المستخدمة في الجلسة الحالية.
enum CaptureMode { aiAudio, liveText, typed }

class VoiceSessionState {
  const VoiceSessionState({
    this.phase = VoicePhase.idle,
    this.mode = CaptureMode.aiAudio,
    this.captureId = '',
    this.liveText = '',
    this.level = 0,
    this.levels = const [],
    this.elapsed = Duration.zero,
    this.transcript = '',
    this.candidates = const [],
    this.source,
    this.notice,
    this.error,
    this.canRetry = false,
    this.savedCount = 0,
    this.savedExpenseQirsh = 0,
    this.stoppedByWord = false,
  });

  final VoicePhase phase;
  final CaptureMode mode;
  final String captureId;
  final String liveText;
  final double level;

  /// آخر ~40 قراءة لمستوى الصوت لرسم الموجة.
  final List<double> levels;
  final Duration elapsed;
  final String transcript;
  final List<ExtractionCandidate> candidates;
  final AnalysisSource? source;
  final String? notice;
  final String? error;
  final bool canRetry;
  final int savedCount;
  final int savedExpenseQirsh;
  final bool stoppedByWord;

  List<ExtractionCandidate> get included => candidates
      .where((c) => c.reviewStatus != CandidateReviewStatus.excluded)
      .toList();

  bool get canConfirm =>
      included.isNotEmpty && included.every((c) => c.canBeCommitted);

  VoiceSessionState copyWith({
    VoicePhase? phase,
    CaptureMode? mode,
    String? captureId,
    String? liveText,
    double? level,
    List<double>? levels,
    Duration? elapsed,
    String? transcript,
    List<ExtractionCandidate>? candidates,
    AnalysisSource? source,
    String? notice,
    bool clearNotice = false,
    String? error,
    bool clearError = false,
    bool? canRetry,
    int? savedCount,
    int? savedExpenseQirsh,
    bool? stoppedByWord,
  }) => VoiceSessionState(
    phase: phase ?? this.phase,
    mode: mode ?? this.mode,
    captureId: captureId ?? this.captureId,
    liveText: liveText ?? this.liveText,
    level: level ?? this.level,
    levels: levels ?? this.levels,
    elapsed: elapsed ?? this.elapsed,
    transcript: transcript ?? this.transcript,
    candidates: candidates ?? this.candidates,
    source: source ?? this.source,
    notice: clearNotice ? null : notice ?? this.notice,
    error: clearError ? null : error ?? this.error,
    canRetry: canRetry ?? this.canRetry,
    savedCount: savedCount ?? this.savedCount,
    savedExpenseQirsh: savedExpenseQirsh ?? this.savedExpenseQirsh,
    stoppedByWord: stoppedByWord ?? this.stoppedByWord,
  );
}

final voiceSessionProvider =
    NotifierProvider.autoDispose<VoiceSessionController, VoiceSessionState>(
      VoiceSessionController.new,
    );

/// يدير دورة: استماع ← تحليل ← مراجعة ← حفظ.
class VoiceSessionController extends Notifier<VoiceSessionState> {
  static const _uuid = Uuid();
  static const maxDuration = Duration(seconds: 60);

  /// صمت بعد الكلام يُنهي التسجيل تلقائياً (بديل كلمة «خلص» في وضع الصوت).
  static const silenceAfterSpeech = Duration(milliseconds: 2200);

  StreamSubscription<double>? _ampSub;
  StreamSubscription<LiveSpeechUpdate>? _liveSub;
  Timer? _ticker;
  DateTime? _startedAt;
  DateTime? _lastLoudAt;
  bool _heardSpeech = false;
  RecordedAudio? _audio;
  bool _stopping = false;

  @override
  VoiceSessionState build() {
    ref.onDispose(_teardown);
    return const VoiceSessionState();
  }

  // ───────────────────────────── البدء ─────────────────────────────

  Future<void> start({CaptureMode? forceMode}) async {
    if (state.phase == VoicePhase.listening ||
        state.phase == VoicePhase.preparing) {
      return;
    }
    _teardown();
    final previousAudio = state.phase == VoicePhase.saved ? null : _audio;
    _audio = null;
    _stopping = false;
    final captureId = 'quick_${_uuid.v4()}';
    state = VoiceSessionState(
      phase: VoicePhase.preparing,
      captureId: captureId,
    );
    if (previousAudio != null) await _deleteAudio(previousAudio);
    if (!_isCurrentCapture(captureId)) return;

    final settings = await ref.read(settingsControllerProvider.future);
    final ctx = await buildVoiceContext(ref, captureId: captureId);
    if (!_isCurrentCapture(captureId)) return;
    final mode = forceMode ?? _pickMode(settings, ctx.hasAi);

    if (mode == CaptureMode.liveText) {
      await _startLive(
        settings,
        fallbackToAudio: ctx.hasAi && forceMode == null,
      );
    } else {
      await _startAudio();
    }
  }

  CaptureMode _pickMode(AppSettings s, bool hasAi) => switch (s.voiceEngine) {
    VoiceEngineMode.liveText => CaptureMode.liveText,
    VoiceEngineMode.aiAudio =>
      hasAi ? CaptureMode.aiAudio : CaptureMode.liveText,
    VoiceEngineMode.auto => hasAi ? CaptureMode.aiAudio : CaptureMode.liveText,
  };

  Future<void> _startAudio() async {
    final recorder = ref.read(audioRecorderServiceProvider);
    var permission = await recorder.checkPermission();
    if (permission != MicrophonePermissionStatus.granted) {
      permission = await recorder.requestPermissionOnUserAction();
    }
    if (!ref.mounted) return;
    if (permission != MicrophonePermissionStatus.granted) {
      _fail(
        'يحتاج التطبيق إذن الميكروفون لتسجيل صوتك. فعّله من إعدادات الهاتف.',
      );
      return;
    }
    try {
      await recorder.startCapture(captureId: state.captureId);
    } on AudioCaptureFailure catch (e) {
      _fail('تعذر بدء التسجيل: ${e.message}');
      return;
    } catch (_) {
      _fail('تعذر بدء التسجيل الصوتي.');
      return;
    }
    _startedAt = DateTime.now();
    _lastLoudAt = DateTime.now();
    _heardSpeech = false;
    _noiseFloor = 1;
    state = state.copyWith(
      phase: VoicePhase.listening,
      mode: CaptureMode.aiAudio,
    );
    _ampSub = recorder.amplitudeStream.listen(_onAmplitude);
    _startTicker();
  }

  /// أرضية الضجيج تتكيف مع المكان (مقهى، شارع، غرفة هادئة).
  double _noiseFloor = 1;

  void _onAmplitude(double a) {
    if (state.phase != VoicePhase.listening) return;
    final now = DateTime.now();
    // متوسط متحرك بطيء للأرضية: ينخفض بسرعة ويرتفع ببطء.
    _noiseFloor = a < _noiseFloor ? a : _noiseFloor * 0.98 + a * 0.02;
    final loud = a > math.max(0.42, _noiseFloor + 0.16);
    if (loud) {
      _heardSpeech = true;
      _lastLoudAt = now;
    }
    final levels = [...state.levels, a];
    state = state.copyWith(
      level: a,
      levels: levels.length > 40 ? levels.sublist(levels.length - 40) : levels,
    );
    if (_heardSpeech && now.difference(_lastLoudAt!) > silenceAfterSpeech) {
      unawaited(stop(auto: true));
    }
  }

  Future<void> _startLive(
    AppSettings settings, {
    required bool fallbackToAudio,
  }) async {
    final live = ref.read(liveSpeechServiceProvider);
    Stream<LiveSpeechUpdate> stream;
    try {
      stream = await live.start(stopWordEnabled: settings.voiceStopWordEnabled);
    } catch (_) {
      if (!ref.mounted) return;
      if (fallbackToAudio) {
        await _startAudio();
        return;
      }
      _fail(
        'التعرف على الكلام غير متاح على هذا الهاتف. أضف مفتاح Gemini المجاني '
        'من الإعدادات ليعمل التسجيل الصوتي بالذكاء الاصطناعي، أو اكتب العملية.',
      );
      return;
    }
    if (!ref.mounted) return;
    _startedAt = DateTime.now();
    state = state.copyWith(
      phase: VoicePhase.listening,
      mode: CaptureMode.liveText,
    );
    _startTicker();
    _liveSub = stream.listen(
      (u) {
        if (!ref.mounted) return;
        if (u.error != null && state.phase == VoicePhase.listening) {
          if (u.text.trim().isNotEmpty) {
            unawaited(_analyzeText(u.text, notice: u.error));
          } else {
            _fail(u.error!, canRetry: true);
          }
          return;
        }
        final levels = [...state.levels, u.level];
        state = state.copyWith(
          liveText: VoiceAnalysisService.stripStopWords(u.text),
          level: u.level,
          levels: levels.length > 40
              ? levels.sublist(levels.length - 40)
              : levels,
          stoppedByWord: u.stoppedByWord,
        );
        if ((u.ended || u.stoppedByWord) &&
            state.phase == VoicePhase.listening) {
          unawaited(_finishLive());
        }
      },
      onDone: () {
        if (ref.mounted && state.phase == VoicePhase.listening) {
          unawaited(_finishLive());
        }
      },
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!ref.mounted || state.phase != VoicePhase.listening) return;
      final elapsed = DateTime.now().difference(_startedAt!);
      state = state.copyWith(elapsed: elapsed);
      if (elapsed >= maxDuration) unawaited(stop(auto: true));
    });
  }

  // ───────────────────────────── الإيقاف ─────────────────────────────

  /// يوقف الاستماع ويبدأ التحليل (زر الإيقاف، الصمت، أو كلمة الإيقاف).
  Future<void> stop({bool auto = false}) async {
    if (state.phase != VoicePhase.listening || _stopping) return;
    _stopping = true;
    _ticker?.cancel();
    if (state.mode == CaptureMode.liveText) {
      await _finishLive();
      return;
    }
    final captureId = state.captureId;
    state = state.copyWith(phase: VoicePhase.processing, level: 0);
    unawaited(_ampSub?.cancel());
    _ampSub = null;
    try {
      final audio = await ref.read(audioRecorderServiceProvider).stop();
      if (!_isCurrentCapture(captureId)) {
        await _deleteAudio(audio);
        return;
      }
      _audio = audio;
    } catch (_) {
      if (_isCurrentCapture(captureId)) {
        _fail('تعذر حفظ التسجيل. حاول مرة أخرى.');
      }
      return;
    }
    if (_audio!.duration < const Duration(milliseconds: 700)) {
      await _discardAudio();
      if (!_isCurrentCapture(captureId)) return;
      _fail(
        'لم أسمع شيئاً واضحاً. اقترب من الميكروفون وتكلم بعد الضغط.',
        canRetry: true,
      );
      return;
    }
    await _analyzeAudio();
  }

  Future<void> _finishLive() async {
    if (state.phase != VoicePhase.listening) return;
    _ticker?.cancel();
    final captureId = state.captureId;
    state = state.copyWith(phase: VoicePhase.processing, level: 0);
    final sub = _liveSub;
    _liveSub = null;
    final text = await ref.read(liveSpeechServiceProvider).stop();
    await sub?.cancel();
    if (!_isCurrentCapture(captureId)) return;
    final finalText = text.isNotEmpty ? text : state.liveText;
    if (finalText.trim().isEmpty) {
      _fail(
        'لم أسمع شيئاً. اضغط وتكلم، مثلاً: «دفعت تكسي عشرين ألف».',
        canRetry: true,
      );
      return;
    }
    await _analyzeText(finalText);
  }

  /// إلغاء الجلسة دون حفظ.
  Future<void> cancel() async {
    final phase = state.phase;
    if (phase == VoicePhase.saving) return;
    final mode = state.mode;
    final audio = _audio;
    _audio = null;
    _teardown();
    state = const VoiceSessionState();
    if (phase == VoicePhase.listening && mode == CaptureMode.aiAudio) {
      try {
        await ref.read(audioRecorderServiceProvider).cancelAndDelete();
      } catch (_) {}
    } else if (phase == VoicePhase.listening) {
      await ref.read(liveSpeechServiceProvider).cancel();
    }
    if (phase != VoicePhase.saved && audio != null) await _deleteAudio(audio);
  }

  // ───────────────────────────── التحليل ─────────────────────────────

  Future<void> _analyzeAudio() async {
    final audio = _audio;
    if (audio == null) return;
    final captureId = state.captureId;
    state = state.copyWith(phase: VoicePhase.processing, clearError: true);
    try {
      final ctx = await buildVoiceContext(ref, captureId: captureId);
      if (!_isCurrentCapture(captureId)) return;
      final result = await ref
          .read(voiceAnalysisServiceProvider)
          .analyzeAudio(audio.filePath, ctx);
      if (!_isCurrentCapture(captureId)) return;
      _showReview(result);
    } on AiFailure catch (e) {
      if (!_isCurrentCapture(captureId)) return;
      _fail(e.message, canRetry: true);
    } catch (_) {
      if (!_isCurrentCapture(captureId)) return;
      _fail('حدث خطأ غير متوقع أثناء التحليل.', canRetry: true);
    }
  }

  Future<void> _analyzeText(String text, {String? notice}) async {
    final captureId = state.captureId;
    state = state.copyWith(
      phase: VoicePhase.processing,
      transcript: text,
      clearError: true,
    );
    final ctx = await buildVoiceContext(ref, captureId: captureId);
    if (!_isCurrentCapture(captureId)) return;
    final result = await ref
        .read(voiceAnalysisServiceProvider)
        .analyzeText(text, ctx);
    if (!_isCurrentCapture(captureId)) return;
    _showReview(result, extraNotice: notice);
  }

  /// تحليل جملة مكتوبة (بديل الصوت).
  Future<void> analyzeTyped(String text) async {
    if (text.trim().isEmpty) return;
    _teardown();
    state = VoiceSessionState(
      phase: VoicePhase.processing,
      mode: CaptureMode.typed,
      captureId: 'typed_${_uuid.v4()}',
      transcript: text,
    );
    await _analyzeText(text);
  }

  /// إعادة المحاولة بعد فشل (نفس الصوت إن وُجد).
  Future<void> retry() async {
    if (_audio != null && await File(_audio!.filePath).exists()) {
      await _analyzeAudio();
    } else {
      await start();
    }
  }

  void _showReview(VoiceAnalysisResult result, {String? extraNotice}) {
    final notices = [result.notice, extraNotice].whereType<String>();
    if (result.candidates.isEmpty) {
      state = state.copyWith(
        phase: VoicePhase.error,
        transcript: result.transcript,
        source: result.source,
        error: result.transcript.isEmpty
            ? 'لم أفهم الكلام. جرّب مثلاً: «اشتريت خبز بخمس تلاف ودفعت تكسي عشرين ألف».'
            : 'لم أجد مبلغاً أو عملية مالية في كلامك.',
        canRetry: true,
      );
      return;
    }
    state = state.copyWith(
      phase: VoicePhase.review,
      transcript: result.transcript,
      candidates: result.candidates,
      source: result.source,
      notice: notices.isEmpty ? null : notices.join(' '),
      clearNotice: notices.isEmpty,
    );
  }

  // ───────────────────────────── المراجعة ─────────────────────────────

  void updateCandidate(ExtractionCandidate updated) {
    state = state.copyWith(
      candidates: [
        for (final c in state.candidates)
          c.candidateId == updated.candidateId
              ? VoiceAnalysisService.recomputeAmbiguities(updated)
              : c,
      ],
    );
  }

  void removeCandidate(String candidateId) {
    final remaining = state.candidates
        .where((c) => c.candidateId != candidateId)
        .toList();
    state = state.copyWith(candidates: remaining);
  }

  Future<void> confirm() async {
    if (!state.canConfirm || state.phase == VoicePhase.saving) return;
    state = state.copyWith(phase: VoicePhase.saving);
    final ledger = await ref.read(ledgerReadModelProvider.future);
    final activeIds = ledger.activeAccounts.map((a) => a.id).toSet();
    final valid = state.included.every((c) {
      if (!activeIds.contains(c.accountId)) return false;
      final kind = ledger.categories[c.categoryId]?.kind;
      return switch (c.transactionType!) {
        TransactionType.expense => kind == CategoryKind.expense,
        TransactionType.income => kind == CategoryKind.income,
        TransactionType.transfer => activeIds.contains(c.toAccountId),
      };
    });
    if (!valid) {
      state = state.copyWith(
        phase: VoicePhase.review,
        notice: 'راجع الحساب أو التصنيف قبل الحفظ.',
      );
      return;
    }
    final useCase = ConfirmVoiceCandidatesUseCase(
      transactionsRepository: ref.read(transactionsRepositoryProvider),
    );
    final result = await useCase.execute(
      captureId: state.captureId,
      approvedCandidates: state.included,
    );
    if (!ref.mounted) return;
    if (result.failedCandidates.isNotEmpty) {
      final failedIds = result.failedCandidates
          .map((c) => c.candidateId)
          .toSet();
      state = state.copyWith(
        phase: VoicePhase.review,
        candidates: [
          for (final c in state.candidates)
            if (failedIds.contains(c.candidateId)) c,
        ],
        notice:
            'حُفظت ${result.committedCandidates.length} وتعذر حفظ '
            '${result.failedCandidates.length}. حاول مجدداً.',
      );
      return;
    }
    final expense = result.committedCandidates
        .where(
          (c) =>
              c.transactionType == TransactionType.expense &&
              c.enteredCurrencyEra.currencyCode == 'SYP',
        )
        .fold<int>(0, (s, c) => s + (c.amountNewSypQirsh ?? 0));
    state = state.copyWith(
      phase: VoicePhase.saved,
      savedCount: result.committedCandidates.length,
      savedExpenseQirsh: expense,
    );
    await _discardAudioIfAllowed();
  }

  // ───────────────────────────── أدوات ─────────────────────────────

  void _fail(String message, {bool canRetry = false}) {
    _teardown();
    if (!ref.mounted) return;
    state = state.copyWith(
      phase: VoicePhase.error,
      error: message,
      canRetry: canRetry,
      level: 0,
    );
  }

  Future<void> _discardAudioIfAllowed() async {
    try {
      final settings = await ref.read(settingsControllerProvider.future);
      if (settings.autoDeleteAudioAfterConfirmation) await _discardAudio();
    } catch (_) {}
  }

  bool _isCurrentCapture(String? captureId) =>
      ref.mounted && state.captureId == captureId;

  Future<void> _discardAudio() async {
    final audio = _audio;
    _audio = null;
    if (audio != null) await _deleteAudio(audio);
  }

  Future<void> _deleteAudio(RecordedAudio audio) async {
    try {
      final support = await getApplicationSupportDirectory();
      await LocalAudioRecorderService.deleteRecording(support, audio.filePath);
    } catch (_) {
      try {
        final f = File(audio.filePath);
        if (await f.exists() && p.basename(f.path) == 'recording.wav') {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  void _teardown() {
    _ticker?.cancel();
    _ticker = null;
    unawaited(_ampSub?.cancel());
    _ampSub = null;
    unawaited(_liveSub?.cancel());
    _liveSub = null;
  }
}
