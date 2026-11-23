/// استثناءات وأخطاء عملية التقاط ومعالجة الصوت
sealed class AudioCaptureFailure implements Exception {
  const AudioCaptureFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// تم رفض إذن الميكروفون
class MicrophonePermissionDeniedFailure extends AudioCaptureFailure {
  const MicrophonePermissionDeniedFailure([
    super.message = 'تم رفض إذن الوصول إلى الميكروفون',
  ]);
}

/// تم رفض إذن الميكروفون بشكل دائم
class MicrophonePermanentlyDeniedFailure extends AudioCaptureFailure {
  const MicrophonePermanentlyDeniedFailure([
    super.message = 'تم رفض إذن الميكروفون بشكل دائم، يرجى تفعيله من إعدادات الهاتف',
  ]);
}

/// يوجد تسجيل نشط بالفعل
class RecordingAlreadyActiveFailure extends AudioCaptureFailure {
  const RecordingAlreadyActiveFailure([
    super.message = 'يوجد تسجيل صوتي نشط بالفعل',
  ]);
}

/// لا يوجد تسجيل نشط لإيقافه أو تعليقه
class NoActiveRecordingFailure extends AudioCaptureFailure {
  const NoActiveRecordingFailure([
    super.message = 'لا يوجد تسجيل صوتي نشط حالياً',
  ]);
}

/// تعذر تهيئة أو بدء مسجل الصوت
class RecorderInitializationFailure extends AudioCaptureFailure {
  const RecorderInitializationFailure(super.message);
}

/// تعذر الوصول إلى مسار التخزين الخاص أو امتلاء المساحة
class AudioStorageFailure extends AudioCaptureFailure {
  const AudioStorageFailure(super.message);
}

/// فشل في محرك التعرف الصوتي المحلي
class TranscriptionEngineFailure extends AudioCaptureFailure {
  const TranscriptionEngineFailure(super.message);
}
