import 'recording_session.dart';
import 'transcription_result.dart';

/// حالة نموذج التعرف الصوتي المحلي على الجهاز
enum OfflineModelStatus {
  /// النموذج جاهز ومثبت ومفحوص محلياً
  ready,

  /// النموذج غير موجود أو يحتاج للتثبيت
  missingModel,

  /// الملفات موجودة لكن الحجم أو بصمة SHA-256 غير مطابقة.
  invalidModel,

  /// جاري تحميل النموذج للذاكرة
  loading,

  /// العتاد أو النظام غير مدعوم
  unsupported,

  /// حدث خطأ في تهيئة النموذج
  error,
}

/// العقد الأساسي لمحرك تفريغ الصوت
abstract interface class SpeechTranscriptionEngine {
  /// الاستعلام عن حالة النموذج المحلي
  Future<OfflineModelStatus> getStatus();

  /// تفريغ الملف الصوتي إلى نص
  Future<TranscriptionResult> transcribe(
    RecordedAudio audio, {
    String localeHint = 'ar-SY',
  });

  /// تحرير الموارد والذاكرة
  Future<void> dispose();
}
