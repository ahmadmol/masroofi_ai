import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/currency_era.dart';
import '../../categories/domain/category.dart';
import 'financial_transaction.dart';

enum TransactionField { amount, account, destination, category, revision }

class TransactionValidationFailure extends ArgumentError {
  TransactionValidationFailure(this.field, this.userMessage)
    : super(userMessage);

  final TransactionField field;
  final String userMessage;
}

class TransactionRules {
  const TransactionRules._();

  static void validate({
    required LedgerReadModel ledger,
    required TransactionType type,
    required int amount,
    required String? accountId,
    String? destinationId,
    String? categoryId,
    FinancialTransaction? original,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
  }) {
    if (amount <= 0 || amount > MoneyAmount.maxSafeQirsh) {
      throw TransactionValidationFailure(
        TransactionField.amount,
        'أدخل مبلغاً موجباً ضمن الحد المالي المدعوم.',
      );
    }
    final account = ledger.accounts[accountId];
    if (account == null ||
        (account.archived && accountId != original?.accountId)) {
      throw TransactionValidationFailure(
        TransactionField.account,
        'اختر حساباً نشطاً للحركة.',
      );
    }

    if (account.currencyCode != enteredCurrencyEra.currencyCode) {
      throw TransactionValidationFailure(
        TransactionField.account,
        'اختر حساباً بعملة الحركة نفسها.',
      );
    }

    if (type == TransactionType.transfer) {
      final destination = ledger.accounts[destinationId];
      if (destinationId == accountId ||
          destination == null ||
          (destination.archived && destinationId != original?.toAccountId)) {
        throw TransactionValidationFailure(
          TransactionField.destination,
          'اختر حساب وجهة مختلفاً للتحويل.',
        );
      }
      if (destination.currencyCode != account.currencyCode) {
        throw TransactionValidationFailure(
          TransactionField.destination,
          'اختر حساب وجهة بالعملة نفسها.',
        );
      }
      if (categoryId != null) {
        throw TransactionValidationFailure(
          TransactionField.category,
          'يُحفظ التحويل دون تصنيف.',
        );
      }
      return;
    }

    if (destinationId != null) {
      throw TransactionValidationFailure(
        TransactionField.destination,
        'اختر حساب وجهة للتحويل فقط.',
      );
    }
    final category = ledger.categories[categoryId];
    final expectedKind = type == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final historicalCategory =
        original?.categoryId == categoryId && original?.type == type;
    if (categoryId == null ||
        categoryId.trim().isEmpty ||
        (category == null && !historicalCategory) ||
        (category != null &&
            (category.kind != expectedKind ||
                (category.archived && !historicalCategory)))) {
      throw TransactionValidationFailure(
        TransactionField.category,
        'اختر تصنيفاً مناسباً لنوع الحركة.',
      );
    }
  }
}
