/// نتيجة عملية تفريغ الصوت إلى نص
class TranscriptionResult {
  const TranscriptionResult({
    required this.captureId,
    required this.transcript,
    required this.engineName,
    required this.isOnDeviceVerified,
    this.modelName,
    this.modelVersion,
    this.wasOnline = false,
    this.inferenceDurationMs,
    this.confidence,
    this.errorCode,
    this.segments = const [],
    this.rawTranscript,
    this.diagnostics = const {},
  });

  /// معرف جلسة التسجيل المرتبطة
  final String captureId;

  /// النص المستخرج من الصوت
  final String transcript;

  /// اسم المحرك المستخدم (مثل sherpa_onnx_local, android_speech_local, manual_fallback)
  final String engineName;

  /// هل تم التحقق من أن الاستدلال جرى محلياً 100% دون خوادم
  final bool isOnDeviceVerified;

  /// اسم النموذج إن وُجد
  final String? modelName;

  /// إصدار النموذج إن وُجد
  final String? modelVersion;

  /// هل أُرسل الصوت عبر شبكة الإنترنت
  final bool wasOnline;

  /// مدة الاستدلال بالملي ثانية
  final int? inferenceDurationMs;

  /// نسبة الثقة إذا كانت صادقة ومتاحة من المحرك
  final double? confidence;

  /// رمز الخطأ إن فشل التفريغ
  final String? errorCode;

  /// المقاطع الزمنية إن وجدت
  final List<String> segments;

  /// Unedited ASR output, before any text filter. Never written to Logcat.
  final String? rawTranscript;

  /// Local provenance only. Never printed or uploaded. Contains no reference text.
  final Map<String, dynamic> diagnostics;

  bool get isSuccessful => errorCode == null && transcript.trim().isNotEmpty;

  bool get hasUnclearTranscript => errorCode == null && !isSuccessful;
}
