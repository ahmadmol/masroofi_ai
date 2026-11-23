import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import 'debt_payment.dart';
export 'debt_payment.dart';

/// نوع الدين (سلفت شخص / استلفت من شخص)
enum DebtType {
  /// سلفت شخصاً (ذمة مدينة / أموال لي عند الآخرين - Receivable)
  lend('lend', 'لي عند الآخرين (سلفة/إقراض)'),

  /// استلفت من شخص (ذمة دائنة / أموال عليّ للآخرين - Payable)
  borrow('borrow', 'عليّ للآخرين (دين/اقتراض)');

  const DebtType(this.code, this.displayName);
  final String code;
  final String displayName;

  static DebtType fromCode(String? code) {
    switch (code) {
      case 'borrow':
        return DebtType.borrow;
      case 'lend':
      default:
        return DebtType.lend;
    }
  }
}

/// حالة سداد الدين
enum DebtStatus {
  /// مفتوح بالكامل (لم يُسدد منه شيء)
  open('open', 'مفتوح'),

  /// مسدد جزئياً
  partiallySettled('partiallySettled', 'مسدد جزئياً'),

  /// مسدد بالكامل
  fullySettled('fullySettled', 'مسدد بالكامل');

  const DebtStatus(this.code, this.displayName);
  final String code;
  final String displayName;

  static DebtStatus fromCode(String? code) {
    switch (code) {
      case 'partiallySettled':
        return DebtStatus.partiallySettled;
      case 'fullySettled':
        return DebtStatus.fullySettled;
      case 'open':
      default:
        return DebtStatus.open;
    }
  }
}

/// كيان الدين المالي الصارم (FinancialDebt)
///
/// القواعد المحاسبية الصارمة:
/// 1. إقراض شخص مبلغاً لا يُعتبر مصروفاً استهلاكياً، بل تحويلاً إلى أصل مدين (Receivable Asset).
/// 2. استلام سلفة أو قرض لا يُعتبر دخلاً عادياً، بل التزاماً مالياً دائناً (Liability).
/// 3. سداد أصل الدين لا يُسجل مرتين كدخل أو مصروف، بل تسوية للأصل أو الالتزام.
/// 4. المبالغ تُخزن بالقروش الجديدة `newSypQirsh` (int) ويُمنع `double`.
@immutable
class FinancialDebt {
  const FinancialDebt({
    required this.id,
    required this.type,
    required this.contactName,
    required this.amountNewSypQirsh,
    required this.createdAtUtc,
    required this.occurredAtUtc,
    this.settledAmountNewSypQirsh = 0,
    this.currencyEra = CurrencyEra.newEra,
    this.spokenOrEnteredAmount,
    this.conversionRuleVersion = MoneyAmount.defaultConversionRuleVersion,
    this.accountId,
    this.dueDateUtc,
    this.note,
    DebtStatus status = DebtStatus.open,
    this.isDeleted = false,
    this.payments = const [],
    this.revision = 1,
  }) : _explicitStatus = status;

  /// المعرف الفريد للدين
  final String id;

  /// رقم المراجعة لتعديلات الدين
  final int revision;

  /// نوع الدين (مستحق لي / مستحق عليّ)
  final DebtType type;

  /// اسم الشخص أو الجهة المعنية
  final String contactName;

  /// المبلغ الأصلي للدين بالقروش الجديدة
  final int amountNewSypQirsh;

  /// إجمالي المبلغ المسدد حتى الآن بالقروش الجديدة
  final int settledAmountNewSypQirsh;

  /// الحقبة التي أُدخل بها الدين (قديمة / جديدة)
  final CurrencyEra currencyEra;

  /// النص المنطوق أو المدخل الأصلي للمبلغ
  final String? spokenOrEnteredAmount;

  /// إصدار قاعدة التحويل المالي
  final String conversionRuleVersion;

  /// الحساب المالي المرتبط بالصرف أو الاستلام النقدي الابتدائي (اختياري)
  final String? accountId;

  /// تاريخ ووقت تسجيل الدين في النظام بالتوقيت العالمي
  final DateTime createdAtUtc;

  /// تاريخ نشوء الدين الفعلي بالتوقيت العالمي
  final DateTime occurredAtUtc;

  /// تاريخ استحقاق الدين (اختياري)
  final DateTime? dueDateUtc;

  /// ملاحظات وتفاصيل إضافية
  final String? note;

  final DebtStatus _explicitStatus;

  /// حالة الدين الحالية المحسوبة بدقة رياضية صارمة
  DebtStatus get status {
    if (settledAmountNewSypQirsh >= amountNewSypQirsh && amountNewSypQirsh > 0) {
      return DebtStatus.fullySettled;
    }
    if (settledAmountNewSypQirsh > 0) {
      return DebtStatus.partiallySettled;
    }
    return _explicitStatus;
  }

  /// هل تم إلغاء/حذف الدين ناعماً
  final bool isDeleted;

  /// سجل الدفعات المسددة لهذا الدين
  final List<DebtPayment> payments;

  /// المبلغ المتبقي غير المسدد بالقروش الجديدة بدقة متناهية
  int get remainingAmountNewSypQirsh =>
      math.max(0, amountNewSypQirsh - settledAmountNewSypQirsh);

  /// نسبة السداد المئوية بين 0.0 و 1.0
  double get settlementPercentage {
    if (amountNewSypQirsh <= 0) return 0.0;
    return (settledAmountNewSypQirsh / amountNewSypQirsh).clamp(0.0, 1.0);
  }

  /// هل تجاوز الدين تاريخ الاستحقاق وهو غير مسدد بالكامل
  bool get isOverdue {
    if (dueDateUtc == null || status == DebtStatus.fullySettled || isDeleted) {
      return false;
    }
    return DateTime.now().toUtc().isAfter(dueDateUtc!);
  }

  /// هل الدين مسدد بالكامل
  bool get isFullySettled =>
      status == DebtStatus.fullySettled || remainingAmountNewSypQirsh == 0;

  Map<String, dynamic> toPayload() {
    return {
      'debtId': id,
      'revision': revision,
      'type': type.code,
      'contactName': contactName,
      'amountNewSypQirsh': amountNewSypQirsh,
      'settledAmountNewSypQirsh': settledAmountNewSypQirsh,
      'currencyEra': currencyEra.code,
      'spokenOrEnteredAmount': spokenOrEnteredAmount,
      'conversionRuleVersion': conversionRuleVersion,
      'accountId': accountId,
      'createdAtUtc': createdAtUtc.toIso8601String(),
      'occurredAtUtc': occurredAtUtc.toIso8601String(),
      'dueDateUtc': dueDateUtc?.toIso8601String(),
      'note': note,
      'status': status.code,
      'isDeleted': isDeleted,
      'payments': payments.map((p) => p.toPayload()).toList(),
    };
  }

  factory FinancialDebt.fromPayload(Map<String, dynamic> payload) {
    final paymentsList = (payload['payments'] as List<dynamic>?)
            ?.map((p) => DebtPayment.fromPayload(p as Map<String, dynamic>))
            .toList() ??
        const [];

    return FinancialDebt(
      id: payload['debtId'] as String,
      revision: (payload['revision'] as int?) ?? 1,
      type: DebtType.fromCode(payload['type'] as String?),
      contactName: payload['contactName'] as String,
      amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
      settledAmountNewSypQirsh:
          (payload['settledAmountNewSypQirsh'] as int?) ?? 0,
      currencyEra: CurrencyEra.fromCode(payload['currencyEra'] as String?),
      spokenOrEnteredAmount: payload['spokenOrEnteredAmount'] as String?,
      conversionRuleVersion: (payload['conversionRuleVersion'] as String?) ??
          MoneyAmount.defaultConversionRuleVersion,
      accountId: payload['accountId'] as String?,
      createdAtUtc: DateTime.parse(payload['createdAtUtc'] as String).toUtc(),
      occurredAtUtc: DateTime.parse(payload['occurredAtUtc'] as String).toUtc(),
      dueDateUtc: payload['dueDateUtc'] != null
          ? DateTime.parse(payload['dueDateUtc'] as String).toUtc()
          : null,
      note: payload['note'] as String?,
      status: DebtStatus.fromCode(payload['status'] as String?),
      isDeleted: (payload['isDeleted'] as bool?) ?? false,
      payments: paymentsList,
    );
  }

  FinancialDebt copyWith({
    String? id,
    int? revision,
    DebtType? type,
    String? contactName,
    int? amountNewSypQirsh,
    int? settledAmountNewSypQirsh,
    CurrencyEra? currencyEra,
    String? spokenOrEnteredAmount,
    String? conversionRuleVersion,
    String? accountId,
    bool clearAccountId = false,
    DateTime? createdAtUtc,
    DateTime? occurredAtUtc,
    DateTime? dueDateUtc,
    bool clearDueDate = false,
    String? note,
    DebtStatus? status,
    bool? isDeleted,
    List<DebtPayment>? payments,
  }) {
    return FinancialDebt(
      id: id ?? this.id,
      revision: revision ?? this.revision,
      type: type ?? this.type,
      contactName: contactName ?? this.contactName,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      settledAmountNewSypQirsh:
          settledAmountNewSypQirsh ?? this.settledAmountNewSypQirsh,
      currencyEra: currencyEra ?? this.currencyEra,
      spokenOrEnteredAmount:
          spokenOrEnteredAmount ?? this.spokenOrEnteredAmount,
      conversionRuleVersion:
          conversionRuleVersion ?? this.conversionRuleVersion,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      occurredAtUtc: occurredAtUtc ?? this.occurredAtUtc,
      dueDateUtc: clearDueDate ? null : (dueDateUtc ?? this.dueDateUtc),
      note: note ?? this.note,
      status: status ?? this.status,
      isDeleted: isDeleted ?? this.isDeleted,
      payments: payments ?? this.payments,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FinancialDebt &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          revision == other.revision &&
          type == other.type &&
          contactName == other.contactName &&
          amountNewSypQirsh == other.amountNewSypQirsh &&
          settledAmountNewSypQirsh == other.settledAmountNewSypQirsh &&
          currencyEra == other.currencyEra &&
          accountId == other.accountId &&
          occurredAtUtc == other.occurredAtUtc &&
          dueDateUtc == other.dueDateUtc &&
          status == other.status &&
          isDeleted == other.isDeleted &&
          listEquals(payments, other.payments);

  @override
  int get hashCode => Object.hash(
        id,
        revision,
        type,
        contactName,
        amountNewSypQirsh,
        settledAmountNewSypQirsh,
        currencyEra,
        accountId,
        occurredAtUtc,
        dueDateUtc,
        status,
        isDeleted,
      );
}
