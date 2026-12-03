import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'voice_analysis_service.dart';

/// حدث من جلسة التعرف المباشر.
class LiveSpeechUpdate {
  const LiveSpeechUpdate({
    required this.text,
    required this.level,
    this.stoppedByWord = false,
    this.ended = false,
    this.error,
  });

  /// النص المتراكم (النهائي + الجزئي الحالي).
  final String text;

  /// مستوى الصوت 0..1 لرسم الموجة.
  final double level;
  final bool stoppedByWord;
  final bool ended;
  final String? error;
}

final liveSpeechServiceProvider = Provider<LiveSpeechService>((ref) {
  final service = LiveSpeechService();
  ref.onDispose(service.dispose);
  return service;
});

/// غلاف حول التعرف على الكلام في Android (Google) مع:
/// - اختيار لهجة شامية تلقائياً (ar-SY ← ar-JO ← ar-LB ← ar-SA ← ar).
/// - إعادة التشغيل التلقائي بعد الوقفات القصيرة (Android ينهي الجلسة عند الصمت).
/// - إيقاف فوري عند قول «خلص» أو «وقف» أو «stop».
class LiveSpeechService {
  LiveSpeechService({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;
  String? _localeId;

  StreamController<LiveSpeechUpdate>? _controller;
  final List<String> _finals = [];
  String _partial = '';
  double _level = 0;
  bool _active = false;
  bool _stopWordEnabled = true;
  DateTime _lastSpeechAt = DateTime.now();
  DateTime _startedAt = DateTime.now();
  Timer? _watchdog;

  static const maxSession = Duration(seconds: 90);
  static const maxSilence = Duration(seconds: 6);

  static const List<String> _preferredLocales = [
    'ar_SY', 'ar-SY', 'ar_JO', 'ar-JO', 'ar_LB', 'ar-LB', 'ar_PS', 'ar-PS',
    'ar_SA', 'ar-SA', 'ar_EG', 'ar-EG', 'ar',
  ];

  /// كلمات يُفضّل أن يتعرف عليها المحرك (Android 13+).
  static const List<String> _bias = [
    'ألف', 'مية', 'ميتين', 'تلاتمية', 'ربع مليون', 'نص مليون', 'مليون',
    'قديمة', 'جديدة', 'ليرة', 'تكسي', 'سرفيس', 'شاورما', 'سمانة', 'خبز',
    'دخان', 'أمبيرات', 'مازوت', 'بنزين', 'رصيد', 'راتب', 'قبضت', 'دفعت',
    'صرفت', 'مبارح', 'خلص', 'وقف',
  ];

  String? get localeId => _localeId;

  /// هل التعرف على الكلام متاح على هذا الجهاز؟
  Future<bool> ensureReady() async {
    if (_initialized) return _speech.isAvailable;
    try {
      // بعض الهواتف (أو غياب خدمة Google) قد تعلّق التهيئة: لا ننتظر للأبد.
      _initialized = await _speech
          .initialize(
            onError: _onError,
            onStatus: _onStatus,
            finalTimeout: const Duration(milliseconds: 800),
          )
          .timeout(const Duration(seconds: 6), onTimeout: () => false);
    } catch (_) {
      _initialized = false;
    }
    if (_initialized) {
      try {
        final locales = await _speech.locales().timeout(
              const Duration(seconds: 3),
              onTimeout: () => const [],
            );
        final ids = locales.map((l) => l.localeId).toSet();
        _localeId = _preferredLocales.firstWhere(
          ids.contains,
          orElse: () => locales
              .map((l) => l.localeId)
              .firstWhere((id) => id.startsWith('ar'), orElse: () => 'ar_SY'),
        );
      } catch (_) {
        _localeId = 'ar_SY';
      }
    }
    return _initialized;
  }

  /// يبدأ جلسة ويعيد تدفق التحديثات. تنتهي الجلسة عند [stop] أو كلمة الإيقاف
  /// أو صمت طويل أو تجاوز المدة القصوى.
  Future<Stream<LiveSpeechUpdate>> start({bool stopWordEnabled = true}) async {
    final ready = await ensureReady();
    if (!ready) throw StateError('speech_unavailable');
    await _closeController();
    _controller = StreamController<LiveSpeechUpdate>.broadcast();
    _finals.clear();
    _partial = '';
    _level = 0;
    _active = true;
    _stopWordEnabled = stopWordEnabled;
    _startedAt = DateTime.now();
    _lastSpeechAt = DateTime.now();
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!_active) return;
      final now = DateTime.now();
      final hasText = _text.isNotEmpty;
      if (now.difference(_startedAt) > maxSession ||
          (hasText && now.difference(_lastSpeechAt) > maxSilence) ||
          (!hasText && now.difference(_startedAt) > const Duration(seconds: 12))) {
        unawaited(stop());
      }
    });
    await _listen();
    return _controller!.stream;
  }

  String get _text =>
      [..._finals, if (_partial.isNotEmpty) _partial].join(' ').trim();

  Future<void> _listen() async {
    if (!_active) return;
    try {
      await _speech.listen(
        onResult: _onResult,
        onSoundLevelChange: (level) {
          // Android: تقريباً -2..10 dB
          _level = ((level + 2) / 12).clamp(0.0, 1.0);
          if (_level > 0.35) _lastSpeechAt = DateTime.now();
          _emit();
        },
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          pauseFor: const Duration(seconds: 5),
          listenFor: const Duration(seconds: 60),
          contextualPhrases: _bias,
        ),
      );
    } catch (e) {
      _emit(error: 'تعذر بدء التعرف على الكلام.');
      await _finish();
    }
  }

  void _onResult(SpeechRecognitionResult result) {
    if (!_active) return;
    final words = result.recognizedWords.trim();
    _lastSpeechAt = DateTime.now();
    if (result.finalResult) {
      if (words.isNotEmpty) _finals.add(words);
      _partial = '';
    } else {
      _partial = words;
    }
    if (_stopWordEnabled && VoiceAnalysisService.endsWithStopWord(_text)) {
      _emit(stoppedByWord: true);
      unawaited(stop(byWord: true));
      return;
    }
    _emit();
  }

  void _onStatus(String status) {
    if (!_active) return;
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      // أنهى Android الجلسة بسبب وقفة: ثبّت الجزئي وأعد الاستماع.
      if (_partial.isNotEmpty) {
        _finals.add(_partial);
        _partial = '';
      }
      Future<void>.delayed(const Duration(milliseconds: 150), () {
        if (_active && !_speech.isListening) unawaited(_listen());
      });
    }
  }

  void _onError(SpeechRecognitionError error) {
    if (!_active) return;
    const benign = {'error_no_match', 'error_speech_timeout', 'error_busy'};
    if (benign.contains(error.errorMsg)) {
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (_active && !_speech.isListening) unawaited(_listen());
      });
      return;
    }
    final message = switch (error.errorMsg) {
      'error_network' || 'error_network_timeout' || 'error_server' =>
        'خدمة التعرف على الكلام تحتاج اتصالاً بالإنترنت.',
      'error_permission' || 'error_insufficient_permissions' =>
        'يحتاج التطبيق إذن الميكروفون.',
      'error_language_not_supported' || 'error_language_unavailable' =>
        'العربية غير مثبتة في خدمة التعرف على الكلام بهاتفك.',
      _ => 'تعذر التعرف على الكلام (${error.errorMsg}).',
    };
    _emit(error: message);
    unawaited(_finish());
  }

  void _emit({bool stoppedByWord = false, bool ended = false, String? error}) {
    final c = _controller;
    if (c == null || c.isClosed) return;
    c.add(LiveSpeechUpdate(
      text: _text,
      level: _level,
      stoppedByWord: stoppedByWord,
      ended: ended,
      error: error,
    ));
  }

  /// إيقاف الجلسة وإرجاع النص النهائي (بعد حذف كلمات الإيقاف).
  Future<String> stop({bool byWord = false}) async {
    if (!_active) return VoiceAnalysisService.stripStopWords(_text);
    _active = false;
    try {
      await _speech.stop();
    } catch (_) {}
    // انتظار قصير لوصول النتيجة النهائية بعد stop.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (_partial.isNotEmpty) {
      _finals.add(_partial);
      _partial = '';
    }
    final text = VoiceAnalysisService.stripStopWords(_text);
    _emit(ended: true, stoppedByWord: byWord);
    await _finish();
    return text;
  }

  Future<void> cancel() async {
    _active = false;
    try {
      await _speech.cancel();
    } catch (_) {}
    await _finish();
  }

  Future<void> _finish() async {
    _active = false;
    _watchdog?.cancel();
    await _closeController();
  }

  Future<void> _closeController() async {
    final c = _controller;
    _controller = null;
    if (c != null && !c.isClosed) await c.close();
  }

  void dispose() {
    _watchdog?.cancel();
    unawaited(cancel());
  }
}
