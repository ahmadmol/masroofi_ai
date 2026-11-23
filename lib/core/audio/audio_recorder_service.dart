import 'microphone_permission_status.dart';
import 'recording_session.dart';

/// واجهة خدمة تسجيل الصوت وإدارة دورة حياته
abstract interface class AudioRecorderService {
  /// التحقق من إذن الميكروفون دون طلبه تلقائياً
  Future<MicrophonePermissionStatus> checkPermission();

  /// طلب إذن الميكروفون عند قيام المستخدم بفعل صريح فقط
  Future<MicrophonePermissionStatus> requestPermissionOnUserAction();

  /// بدء التسجيل لجلسة محددة
  Future<RecordingSession> startCapture({required String captureId});

  /// إيقاف التسجيل مؤقتاً
  Future<void> pause();

  /// استئناف التسجيل
  Future<void> resume();

  /// إنهاء التسجيل وإرجاع ملف الصوت المسجل
  Future<RecordedAudio> stop();

  /// إلغاء التسجيل وحذف الملف المؤقت بأمان
  Future<void> cancelAndDelete();

  /// حذف ملف صوتي مؤقت محدد بالمسار بأمان
  Future<void> deleteAudioFile(String filePath);

  /// تدفق قراءات سعة الصوت اللحظية للرسم التفاعلي (0.0 إلى 1.0)
  Stream<double> get amplitudeStream;

  /// تحرير الموارد
  Future<void> dispose();
}
