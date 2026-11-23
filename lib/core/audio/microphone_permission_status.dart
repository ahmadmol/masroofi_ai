/// الحالات الممكنة لإذن استخدام الميكروفون
enum MicrophonePermissionStatus {
  /// تم منح الإذن
  granted,

  /// تم رفض الإذن (يمكن طلبه مجدداً)
  denied,

  /// تم رفض الإذن بشكل دائم (يتطلب الذهاب للإعدادات)
  permanentlyDenied,

  /// لم يُطلب بعد
  undetermined,
}
