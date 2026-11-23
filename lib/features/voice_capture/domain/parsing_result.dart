import 'extraction_candidate.dart';

/// نتيجة تحليل النص عبر المحلل المالي المحلي
class ParsingResult {
  const ParsingResult({
    required this.originalText,
    required this.candidates,
    this.unsupportedStatements = const [],
    this.warnings = const [],
  });

  /// النص الأصلي المدخل
  final String originalText;

  /// قائمة الحركات المستخرجة (1 إلى 10 مرشحات)
  final List<ExtractionCandidate> candidates;

  /// العبارات التي تحتوي جملاً غير مدعومة مالياً (ديون، استفسارات، نفي)
  final List<String> unsupportedStatements;

  /// التحذيرات والتنبيهات
  final List<String> warnings;

  /// هل تم استخراج مرشحات صالحة
  bool get hasCandidates => candidates.isNotEmpty;

  /// عدد المرشحات الجاهزة للحفظ
  int get readyCount => candidates.where((c) => c.canBeCommitted).length;
}
