/// كائن يمثل جلسة تسجيل صوتي نشطة
class RecordingSession {
  const RecordingSession({
    required this.captureId,
    required this.filePath,
    required this.startedAt,
    this.isPaused = false,
  });

  /// معرف الجلسة الفريد والثابت لعملية التسجيل الحالية
  final String captureId;

  /// المسار المعزول داخل التخزين الخاص بالتطبيق
  final String filePath;

  /// وقت بدء التسجيل
  final DateTime startedAt;

  /// هل التسجيل متوقف مؤقتاً
  final bool isPaused;

  RecordingSession copyWith({
    bool? isPaused,
  }) {
    return RecordingSession(
      captureId: captureId,
      filePath: filePath,
      startedAt: startedAt,
      isPaused: isPaused ?? this.isPaused,
    );
  }
}

/// كائن يمثل ملف الصوت المكتمل والمسجل بنجاح
class RecordedAudio {
  const RecordedAudio({
    required this.captureId,
    required this.filePath,
    required this.duration,
    required this.fileSizeBytes,
    required this.format,
  });

  final String captureId;
  final String filePath;
  final Duration duration;
  final int fileSizeBytes;
  final String format;
}
