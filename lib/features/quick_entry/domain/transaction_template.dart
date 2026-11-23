import '../../transactions/domain/financial_transaction.dart';

/// قالب حركة سريعة (Quick Entry Template)
class TransactionTemplate {
  const TransactionTemplate({
    required this.id,
    required this.title,
    required this.type,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.amountNewSypQirsh,
    this.defaultNote,
    this.archived = false,
  });

  final String id;
  final String title;
  final TransactionType type;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final int? amountNewSypQirsh;
  final String? defaultNote;
  final bool archived;

  TransactionTemplate copyWith({
    String? id,
    String? title,
    TransactionType? type,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    int? amountNewSypQirsh,
    bool clearAmount = false,
    String? defaultNote,
    bool? archived,
  }) {
    return TransactionTemplate(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      categoryId: categoryId ?? this.categoryId,
      amountNewSypQirsh: clearAmount
          ? null
          : (amountNewSypQirsh ?? this.amountNewSypQirsh),
      defaultNote: defaultNote ?? this.defaultNote,
      archived: archived ?? this.archived,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.code,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'categoryId': categoryId,
        'amountNewSypQirsh': amountNewSypQirsh,
        'defaultNote': defaultNote,
        'archived': archived,
      };

  factory TransactionTemplate.fromJson(Map<String, dynamic> json) {
    return TransactionTemplate(
      id: json['id'] as String,
      title: json['title'] as String,
      type: TransactionType.fromCode(json['type'] as String?),
      accountId: json['accountId'] as String,
      toAccountId: json['toAccountId'] as String?,
      categoryId: json['categoryId'] as String?,
      amountNewSypQirsh: json['amountNewSypQirsh'] as int?,
      defaultNote: json['defaultNote'] as String?,
      archived: (json['archived'] as bool?) ?? false,
    );
  }
}
