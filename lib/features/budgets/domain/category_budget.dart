import 'package:flutter/foundation.dart';

/// ميزانية شهرية مخصصة لتصنيف محدد
@immutable
class CategoryBudget {
  const CategoryBudget({
    required this.id,
    required this.categoryId,
    required this.amountNewSypQirsh,
    required this.year,
    required this.month,
    required this.createdAtUtc,
    this.archived = false,
  });

  /// المعرف الفريد للميزانية
  final String id;

  /// معرف التصنيف المالي المرتبط
  final String categoryId;

  /// الحد الأقصى المخصص للميزانية بالقروش السورية الجديدة
  final int amountNewSypQirsh;

  /// السنة (مثلاً 2026)
  final int year;

  /// الشهر (1-12)
  final int month;

  /// تاريخ الإنشاء بالتوقيت العالمي
  final DateTime createdAtUtc;

  /// هل تمت أرشفة/تعطيل الميزانية
  final bool archived;

  Map<String, dynamic> toPayload() {
    return {
      'budgetId': id,
      'categoryId': categoryId,
      'amountNewSypQirsh': amountNewSypQirsh,
      'year': year,
      'month': month,
      'createdAtUtc': createdAtUtc.toIso8601String(),
      'archived': archived,
    };
  }

  factory CategoryBudget.fromPayload(Map<String, dynamic> payload) {
    return CategoryBudget(
      id: payload['budgetId'] as String,
      categoryId: payload['categoryId'] as String,
      amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
      year: payload['year'] as int,
      month: payload['month'] as int,
      createdAtUtc: DateTime.parse(payload['createdAtUtc'] as String).toUtc(),
      archived: (payload['archived'] as bool?) ?? false,
    );
  }

  CategoryBudget copyWith({
    String? id,
    String? categoryId,
    int? amountNewSypQirsh,
    int? year,
    int? month,
    DateTime? createdAtUtc,
    bool? archived,
  }) {
    return CategoryBudget(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      year: year ?? this.year,
      month: month ?? this.month,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      archived: archived ?? this.archived,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryBudget &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          categoryId == other.categoryId &&
          amountNewSypQirsh == other.amountNewSypQirsh &&
          year == other.year &&
          month == other.month &&
          archived == other.archived;

  @override
  int get hashCode => Object.hash(
        id,
        categoryId,
        amountNewSypQirsh,
        year,
        month,
        archived,
      );
}

/// نموذج حساب التقدم والإنفاق الفعلي للميزانية
@immutable
class BudgetProgress {
  const BudgetProgress({
    required this.budget,
    required this.spentAmountNewSypQirsh,
  });

  final CategoryBudget budget;
  final int spentAmountNewSypQirsh;

  /// الحد الأقصى للميزانية
  int get budgetLimitQirsh => budget.amountNewSypQirsh;

  /// المبلغ المتبقي من الميزانية (قد يكون سالباً إذا تجاوز الحد)
  int get remainingAmountQirsh => budgetLimitQirsh - spentAmountNewSypQirsh;

  /// نسبة الصرف بين 0.0 وتتجاوز 1.0 عند العجز
  double get progressRatio {
    if (budgetLimitQirsh <= 0) return 0.0;
    return spentAmountNewSypQirsh / budgetLimitQirsh;
  }

  /// نسبة الصرف محصورة لشرائط التقدم المرئية بين 0.0 و 1.0
  double get visualClampedRatio => progressRatio.clamp(0.0, 1.0);

  /// هل تم تجاوز حد الميزانية
  bool get isExceeded => spentAmountNewSypQirsh > budgetLimitQirsh;

  /// هل أوشك المستخدم على الوصول للحد الأقصى (80% أو أكثر)
  bool get isNearLimit => progressRatio >= 0.8 && !isExceeded;
}
