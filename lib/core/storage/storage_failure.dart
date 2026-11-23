/// أخطاء التخزين المحلي الآمن
class StorageFailure implements Exception {
  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  const StorageFailure(this.message, {this.cause, this.stackTrace});

  @override
  String toString() =>
      'StorageFailure: $message ${cause != null ? '($cause)' : ''}';
}

/// خطأ عدم توافق إصدار المخطط (Schema Version)
class UnsupportedSchemaVersionFailure extends StorageFailure {
  final int storedVersion;
  final int supportedVersion;

  UnsupportedSchemaVersionFailure({
    required this.storedVersion,
    required this.supportedVersion,
  }) : super(
         'إصدار الملف المخزن ($storedVersion) أحدث من الإصدار المدعوم ($supportedVersion). لا يمكن المتابعة لمنع فقدان البيانات.',
       );
}

/// خطأ فساد البيانات أو عدم تطابق Checksum
class CorruptDataFailure extends StorageFailure {
  final String path;

  CorruptDataFailure(this.path, {super.cause})
    : super(
        'الملف $path يحتوي على بيانات تالفة أو غير متطابقة مع التحقق الرياضي (Checksum).',
      );
}

class RequiresNewerAppVersionFailure extends StorageFailure {
  const RequiresNewerAppVersionFailure()
    : super('تتطلب هذه البيانات إصداراً أحدث من مصروفي.');
}
