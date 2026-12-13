import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';

/// نوع الحركة المالية (مصروف | دخل | تحويل داخلي)
enum TransactionType {
  expense('expense', 'مصروف'),
  income('income', 'دخل'),
  transfer('transfer', 'تحويل');

  const TransactionType(this.code, this.displayName);
  final String code;
  final String displayName;

  static TransactionType fromCode(String? code) {
    switch (code) {
      case 'income':
        return TransactionType.income;
      case 'transfer':
        return TransactionType.transfer;
      case 'expense':
      default:
        return TransactionType.expense;
    }
  }
}

/// مصدر إنشاء الحركة (يدوي حالياً | صوتي في Script 03)
enum TransactionSource {
  manual('manual', 'إدخال يدوي'),
  voice('voice', 'إدخال صوتي');

  const TransactionSource(this.code, this.displayName);
  final String code;
  final String displayName;

  static TransactionSource fromCode(String? code) {
    switch (code) {
      case 'voice':
        return TransactionSource.voice;
      case 'manual':
      default:
        return TransactionSource.manual;
    }
  }
}

/// كيان الحركة المالية (FinancialTransaction)
///
/// قاعدة صارمة:
/// - [amountNewSypQirsh] موجب دائماً كعدد صحيح int.
/// - التحويل [TransactionType.transfer] يتطلب [toAccountId] مختلفاً عن [accountId].
/// - التحويل لا يمتلك تصنيفاً [categoryId = null] ولا يدخل في حساب دخل/مصروف المجموع الكلي.
class FinancialTransaction {
  const FinancialTransaction({
    required this.id,
    required this.revision,
    required this.type,
    required this.amountNewSypQirsh,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.note,
    required this.occurredAtUtc,
    required this.createdAtUtc,
    this.updatedAtUtc,
    this.source = TransactionSource.manual,
    this.spokenOrEnteredAmount,
    this.enteredCurrencyEra = CurrencyEra.newEra,
    this.conversionRuleVersion = MoneyAmount.defaultConversionRuleVersion,
    this.isDeleted = false,
  });

  final String id;
  final int revision;
  final TransactionType type;

  /// المبلغ بالوحدة الصغرى للعملة (قروش سورية جديدة أو سنتات دولار).
  final int amountNewSypQirsh;

  /// الحساب المصدر (للمصروف/الدخل أو الحساب المسحوب منه في التحويل)
  final String accountId;

  /// الحساب الوجهة (مطلوب فقط للتحويل)
  final String? toAccountId;

  /// التصنيف (مطلوب للمصروف والدخل؛ null للتحويل)
  final String? categoryId;

  final String? note;
  final DateTime occurredAtUtc;
  final DateTime createdAtUtc;
  final DateTime? updatedAtUtc;
  final TransactionSource source;
  final String? spokenOrEnteredAmount;
  final CurrencyEra enteredCurrencyEra;
  final String conversionRuleVersion;
  final bool isDeleted;

  String get currencyCode => enteredCurrencyEra.currencyCode;
  CurrencyEra get displayCurrency => CurrencyEra.forCurrency(currencyCode);

  MoneyAmount get amount => MoneyAmount.fromQirsh(amountNewSypQirsh);

  bool get isExpense => type == TransactionType.expense;
  bool get isIncome => type == TransactionType.income;
  bool get isTransfer => type == TransactionType.transfer;

  FinancialTransaction copyWith({
    String? id,
    int? revision,
    TransactionType? type,
    int? amountNewSypQirsh,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    DateTime? occurredAtUtc,
    DateTime? createdAtUtc,
    DateTime? updatedAtUtc,
    TransactionSource? source,
    String? spokenOrEnteredAmount,
    CurrencyEra? enteredCurrencyEra,
    String? conversionRuleVersion,
    bool? isDeleted,
  }) {
    return FinancialTransaction(
      id: id ?? this.id,
      revision: revision ?? this.revision,
      type: type ?? this.type,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      occurredAtUtc: occurredAtUtc ?? this.occurredAtUtc,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      source: source ?? this.source,
      spokenOrEnteredAmount:
          spokenOrEnteredAmount ?? this.spokenOrEnteredAmount,
      enteredCurrencyEra: enteredCurrencyEra ?? this.enteredCurrencyEra,
      conversionRuleVersion:
          conversionRuleVersion ?? this.conversionRuleVersion,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'revision': revision,
    'type': type.code,
    'amountNewSypQirsh': amountNewSypQirsh,
    'accountId': accountId,
    'toAccountId': toAccountId,
    'categoryId': categoryId,
    'note': note,
    'occurredAtUtc': occurredAtUtc.toUtc().toIso8601String(),
    'createdAtUtc': createdAtUtc.toUtc().toIso8601String(),
    'updatedAtUtc': updatedAtUtc?.toUtc().toIso8601String(),
    'source': source.code,
    'spokenOrEnteredAmount': spokenOrEnteredAmount,
    'enteredCurrencyEra': enteredCurrencyEra.code,
    'conversionRuleVersion': conversionRuleVersion,
    'isDeleted': isDeleted,
  };

  factory FinancialTransaction.fromJson(Map<String, dynamic> json) {
    return FinancialTransaction(
      id: json['id'] as String,
      revision: (json['revision'] as int?) ?? 1,
      type: TransactionType.fromCode(json['type'] as String?),
      amountNewSypQirsh: json['amountNewSypQirsh'] as int,
      accountId: json['accountId'] as String,
      toAccountId: json['toAccountId'] as String?,
      categoryId: json['categoryId'] as String?,
      note: json['note'] as String?,
      occurredAtUtc: DateTime.parse(json['occurredAtUtc'] as String).toUtc(),
      createdAtUtc: DateTime.parse(json['createdAtUtc'] as String).toUtc(),
      updatedAtUtc: json['updatedAtUtc'] != null
          ? DateTime.parse(json['updatedAtUtc'] as String).toUtc()
          : null,
      source: TransactionSource.fromCode(json['source'] as String?),
      spokenOrEnteredAmount: json['spokenOrEnteredAmount'] as String?,
      enteredCurrencyEra: CurrencyEra.fromCode(
        json['enteredCurrencyEra'] as String?,
      ),
      conversionRuleVersion:
          (json['conversionRuleVersion'] as String?) ??
          MoneyAmount.defaultConversionRuleVersion,
      isDeleted: (json['isDeleted'] as bool?) ?? false,
    );
  }
}
