import 'package:flutter/foundation.dart';
import '../../../core/money/currency_era.dart';

/// دورية الالتزام المالي
enum ObligationFrequency {
  monthly('monthly', 'شهري'),
  weekly('weekly', 'أسبوعي'),
  yearly('yearly', 'سنوي');

  const ObligationFrequency(this.code, this.displayName);
  final String code;
  final String displayName;

  static ObligationFrequency fromCode(String? code) {
    switch (code) {
      case 'weekly':
        return ObligationFrequency.weekly;
      case 'yearly':
        return ObligationFrequency.yearly;
      case 'monthly':
      default:
        return ObligationFrequency.monthly;
    }
  }
}

/// كيان الالتزام المالي المتكرر (المصاريف الدورية الثابتة)
///
/// قاعدة أساسية إلزامية:
/// وجود الالتزام أو حلول موعده لا يعني دفعه تلقائياً ولا ينشئ أي قيد مالي في الدفتر
/// ما لم يقم المستخدم صراحةً بتسجيل دفعة حقيقية.
@immutable
class RecurringObligation {
  const RecurringObligation({
    required this.id,
    required this.title,
    required this.amountNewSypQirsh,
    required this.createdAtUtc,
    this.currencyEra = CurrencyEra.newEra,
    this.categoryId,
    this.frequency = ObligationFrequency.monthly,
    this.dueDay = 1,
    this.anchorDateUtc,
    this.notes,
    this.archived = false,
    this.lastPaidDateUtc,
  });

  /// المعرف الفريد للالتزام
  final String id;

  /// اسم الالتزام (مثال: إيجار الشقة، فاتورة النت، اشتراك المولدة)
  final String title;

  /// المبلغ الدوري بالقروش السورية الجديدة
  final int amountNewSypQirsh;

  /// تاريخ إنشاء الالتزام
  final DateTime createdAtUtc;

  /// الحقبة المحددة للمبلغ
  final CurrencyEra currencyEra;

  /// التصنيف المرتبط (اختياري)
  final String? categoryId;

  /// التكرار
  final ObligationFrequency frequency;

  /// يوم الاستحقاق من الشهر (1-31)
  final int dueDay;

  /// Calendar date stored at UTC midnight for weekly and yearly recurrence.
  final DateTime? anchorDateUtc;

  /// تفاصيل وملاحظات
  final String? notes;

  /// هل الالتزام مؤرشف
  final bool archived;

  /// تاريخ آخر دفعة مسجلة للالتزام بالتوقيت العالمي
  final DateTime? lastPaidDateUtc;

  /// هل تم دفع الالتزام لشهر محدد وسنة محددة
  bool isPaidForCycle(int year, int month) {
    if (lastPaidDateUtc == null) return false;
    final localPaid = lastPaidDateUtc!.toLocal();
    return localPaid.year == year && localPaid.month == month;
  }

  Map<String, dynamic> toPayload() {
    return {
      'obligationId': id,
      'title': title,
      'amountNewSypQirsh': amountNewSypQirsh,
      'currencyEra': currencyEra.code,
      'categoryId': categoryId,
      'frequency': frequency.code,
      'dueDay': dueDay,
      if (anchorDateUtc != null)
        'anchorDateUtc': anchorDateUtc!.toUtc().toIso8601String(),
      'notes': notes,
      'createdAtUtc': createdAtUtc.toIso8601String(),
      'archived': archived,
      'lastPaidDateUtc': lastPaidDateUtc?.toIso8601String(),
    };
  }

  factory RecurringObligation.fromPayload(Map<String, dynamic> payload) {
    return RecurringObligation(
      id: payload['obligationId'] as String,
      title: payload['title'] as String,
      amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
      currencyEra: CurrencyEra.fromCode(payload['currencyEra'] as String?),
      categoryId: payload['categoryId'] as String?,
      frequency: ObligationFrequency.fromCode(payload['frequency'] as String?),
      dueDay: (payload['dueDay'] as int?) ?? 1,
      anchorDateUtc: switch (payload['anchorDateUtc']) {
        final String date => DateTime.tryParse(date)?.toUtc(),
        _ => null,
      },
      notes: payload['notes'] as String?,
      createdAtUtc: DateTime.parse(payload['createdAtUtc'] as String).toUtc(),
      archived: (payload['archived'] as bool?) ?? false,
      lastPaidDateUtc: payload['lastPaidDateUtc'] != null
          ? DateTime.parse(payload['lastPaidDateUtc'] as String).toUtc()
          : null,
    );
  }

  RecurringObligation copyWith({
    String? id,
    String? title,
    int? amountNewSypQirsh,
    CurrencyEra? currencyEra,
    String? categoryId,
    ObligationFrequency? frequency,
    int? dueDay,
    DateTime? anchorDateUtc,
    String? notes,
    DateTime? createdAtUtc,
    bool? archived,
    DateTime? lastPaidDateUtc,
    bool clearLastPaidDate = false,
  }) {
    return RecurringObligation(
      id: id ?? this.id,
      title: title ?? this.title,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      currencyEra: currencyEra ?? this.currencyEra,
      categoryId: categoryId ?? this.categoryId,
      frequency: frequency ?? this.frequency,
      dueDay: dueDay ?? this.dueDay,
      anchorDateUtc: anchorDateUtc ?? this.anchorDateUtc,
      notes: notes ?? this.notes,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      archived: archived ?? this.archived,
      lastPaidDateUtc: clearLastPaidDate
          ? null
          : (lastPaidDateUtc ?? this.lastPaidDateUtc),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecurringObligation &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          amountNewSypQirsh == other.amountNewSypQirsh &&
          currencyEra == other.currencyEra &&
          categoryId == other.categoryId &&
          frequency == other.frequency &&
          dueDay == other.dueDay &&
          anchorDateUtc == other.anchorDateUtc &&
          archived == other.archived &&
          lastPaidDateUtc == other.lastPaidDateUtc;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    amountNewSypQirsh,
    currencyEra,
    categoryId,
    frequency,
    dueDay,
    anchorDateUtc,
    archived,
    lastPaidDateUtc,
  );
}
