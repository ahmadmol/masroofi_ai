import '../domain/financial_debt.dart';

/// اصطلاح «سلفة من العمل» دون تعديل نموذج الدين:
/// دين عليّ (borrow) تبدأ ملاحظته بالوسم [workAdvanceMarker].
class DebtTags {
  const DebtTags._();

  static const String workAdvanceMarker = '[سلفة عمل]';

  /// هل الدين سلفة من العمل (سلفة على الراتب).
  static bool isWorkAdvance(FinancialDebt debt) =>
      debt.type == DebtType.borrow && hasWorkAdvanceMarker(debt.note);

  static bool hasWorkAdvanceMarker(String? note) =>
      note != null && note.contains(workAdvanceMarker);

  /// الملاحظة كما يكتبها المستخدم (دون الوسم).
  static String? userNote(String? note) {
    if (note == null) return null;
    final cleaned = note.replaceAll(workAdvanceMarker, '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  /// بناء الملاحظة المخزنة من ملاحظة المستخدم ونوع الدين.
  static String? compose({required bool workAdvance, String? userNote}) {
    final note = userNote?.trim();
    if (!workAdvance) return (note == null || note.isEmpty) ? null : note;
    if (note == null || note.isEmpty) return workAdvanceMarker;
    return '$workAdvanceMarker $note';
  }
}
