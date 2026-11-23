import 'dart:async';
import 'dart:io';

import '../audio/audio_capture_failure.dart';
import '../security/authenticated_cipher.dart';
import '../storage/storage_failure.dart';

class FailureMessages {
  const FailureMessages._();

  static String forUser(
    Object error, {
    required String fallback,
  }) => switch (error) {
    UnsupportedSchemaVersionFailure() || RequiresNewerAppVersionFailure() =>
      'تتطلب هذه البيانات إصداراً أحدث من مصروفي. حدّث التطبيق لقراءتها.',
    CorruptDataFailure() =>
      'تعذّر التحقق من سلامة البيانات. أعد المحاولة، أو راجع نسخك المشفرة من الإعدادات.',
    StorageFailure() || FileSystemException() =>
      'تعذّر الوصول إلى البيانات. تحقق من مساحة التخزين وحاول مجدداً.',
    BackupAuthenticationFailure() =>
      'تعذّر فتح النسخة المشفرة. تحقق من كلمة المرور وسلامة الملف.',
    MicrophonePermanentlyDeniedFailure() =>
      'فعّل إذن الميكروفون من إعدادات الهاتف ثم حاول مجدداً.',
    MicrophonePermissionDeniedFailure() =>
      'اسمح باستخدام الميكروفون لبدء التسجيل.',
    RecordingAlreadyActiveFailure() => 'أوقف التسجيل الحالي قبل بدء تسجيل آخر.',
    NoActiveRecordingFailure() => 'ابدأ تسجيلاً جديداً من زر الميكروفون.',
    AudioStorageFailure() =>
      'تعذّر حفظ التسجيل. تحقق من مساحة التخزين أو اكتب الحركة.',
    RecorderInitializationFailure() =>
      'تعذّر بدء التسجيل. أعد المحاولة أو اكتب الحركة.',
    TranscriptionEngineFailure() =>
      'تعذّر التعرّف على التسجيل. أعد المحاولة أو اكتب الحركة.',
    SocketException() || HttpException() || TimeoutException() =>
      'تعذّر الاتصال. تحقق من اتصال الإنترنت وأعد المحاولة.',
    _ => fallback,
  };
}
