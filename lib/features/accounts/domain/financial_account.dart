/// أنواع الحسابات المالية المدعومة في التطبيق
enum AccountType {
  cash('cash', 'نقدي'),
  wallet('wallet', 'محفظة إلكترونية'),
  other('other', 'حساب آخر');

  const AccountType(this.code, this.displayName);
  final String code;
  final String displayName;

  static AccountType fromCode(String? code) {
    switch (code) {
      case 'wallet':
        return AccountType.wallet;
      case 'other':
        return AccountType.other;
      case 'cash':
      default:
        return AccountType.cash;
    }
  }
}

/// كيان الحساب المالي (FinancialAccount) — immutable
///
/// قاعدة صارمة: [openingBalanceQirsh] اختياري؛ `null` يعني غير محدد (لا نختلق صفراً مزيفاً).
/// العملة في هذا الإصدار دائماً الليرة السورية [currencyCode = 'SYP'].
class FinancialAccount {
  const FinancialAccount({
    required this.id,
    required this.name,
    this.type = AccountType.cash,
    this.currencyCode = 'SYP',
    this.openingBalanceQirsh,
    required this.createdAtUtc,
    this.archived = false,
    this.isPrimary = false,
  });

  final String id;
  final String name;
  final AccountType type;
  final String currencyCode;

  /// الرصيد الافتتاحي بالقروش الجديدة؛ null تعني غير محدد.
  final int? openingBalanceQirsh;
  final DateTime createdAtUtc;
  final bool archived;
  final bool isPrimary;

  bool get hasKnownOpeningBalance => openingBalanceQirsh != null;

  FinancialAccount copyWith({
    String? id,
    String? name,
    AccountType? type,
    String? currencyCode,
    int? openingBalanceQirsh,
    bool clearOpeningBalance = false,
    DateTime? createdAtUtc,
    bool? archived,
    bool? isPrimary,
  }) {
    return FinancialAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      currencyCode: currencyCode ?? this.currencyCode,
      openingBalanceQirsh: clearOpeningBalance
          ? null
          : (openingBalanceQirsh ?? this.openingBalanceQirsh),
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      archived: archived ?? this.archived,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.code,
        'currencyCode': currencyCode,
        'openingBalanceQirsh': openingBalanceQirsh,
        'createdAtUtc': createdAtUtc.toUtc().toIso8601String(),
        'archived': archived,
        'isPrimary': isPrimary,
      };

  factory FinancialAccount.fromJson(Map<String, dynamic> json) {
    return FinancialAccount(
      id: json['id'] as String,
      name: json['name'] as String,
      type: AccountType.fromCode(json['type'] as String?),
      currencyCode: (json['currencyCode'] as String?) ?? 'SYP',
      openingBalanceQirsh: json['openingBalanceQirsh'] as int?,
      createdAtUtc: DateTime.parse(json['createdAtUtc'] as String).toUtc(),
      archived: (json['archived'] as bool?) ?? false,
      isPrimary: (json['isPrimary'] as bool?) ?? false,
    );
  }
}
