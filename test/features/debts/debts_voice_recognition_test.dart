import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/features/voice_capture/domain/arabic_financial_parser.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';

void main() {
  group('Voice Recognition & Debt Extraction Safeguards', () {
    const parser = DeterministicArabicFinancialParser();
    final context = ParsingContext(
      nowLocal: DateTime(2026, 11, 17, 10, 0),
      activeAccounts: const [],
      availableCategories: const [],
      preferredCurrencyEra: CurrencyEra.newEra,
    );

    test('التعرف على عبارة «سلفت أحمد خمسين ألف قديمة» واستخراج الطرف والمبلغ دون ترحيل تلقائي', () {
      final result = parser.parse('سلفت أحمد خمسين ألف قديمة', context);
      final candidate = result.candidates.single;

      expect(candidate.intent, TransactionIntent.debtUnsupported);
      expect(candidate.canBeCommitted, isFalse); // أمان مالي صارم: منع الترحيل التلقائي
      expect(candidate.contactName, 'أحمد');
      expect(candidate.rawAmountText, 'خمسين الف');
      expect(candidate.enteredCurrencyEra, CurrencyEra.oldEra);
      // 50,000 قديمة = 500 جديدة = 50000 قرش
      expect(candidate.amountNewSypQirsh, 50000);
    });

    test('التعرف على عبارة «استلفت من محمد مية ألف جديدة» واستخراج الطرف والمبلغ', () {
      final result = parser.parse('استلفت من محمد مية ألف جديدة', context);
      final candidate = result.candidates.single;

      expect(candidate.intent, TransactionIntent.debtUnsupported);
      expect(candidate.canBeCommitted, isFalse);
      expect(candidate.contactName, 'محمد');
      expect(candidate.rawAmountText, 'ميه الف');
      expect(candidate.enteredCurrencyEra, CurrencyEra.newEra);
      // 100,000 جديدة = 10,000,000 قرش
      expect(candidate.amountNewSypQirsh, 10000000);
    });

    test('التعرف على عبارة «رجعلي أحمد عشرين ألف قديمة من الدين»', () {
      final result = parser.parse('رجعلي أحمد عشرين ألف قديمة من الدين', context);
      final candidate = result.candidates.single;

      expect(candidate.intent, TransactionIntent.debtUnsupported);
      expect(candidate.canBeCommitted, isFalse);
      expect(candidate.contactName, 'أحمد');
      expect(candidate.rawAmountText, 'عشرين الف');
      expect(candidate.enteredCurrencyEra, CurrencyEra.oldEra);
      // 20,000 قديمة = 200 جديدة = 20000 قرش
      expect(candidate.amountNewSypQirsh, 20000);
    });
  });
}
