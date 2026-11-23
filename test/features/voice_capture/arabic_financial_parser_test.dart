import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/voice_capture/domain/arabic_financial_parser.dart';
import 'package:masroofi_ai/features/voice_capture/domain/asr_evaluation.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';

void main() {
  late ArabicFinancialParser parser;
  late ParsingContext testContext;

  final fixedNow = DateTime.utc(2026, 11, 16, 10, 0, 0); // Monday

  final testAccounts = [
    FinancialAccount(
      id: 'acc_cash',
      name: 'نقدي',
      type: AccountType.cash,
      createdAtUtc: fixedNow,
      isPrimary: true,
    ),
    FinancialAccount(
      id: 'acc_wallet',
      name: 'محفظة',
      type: AccountType.wallet,
      createdAtUtc: fixedNow,
    ),
  ];

  final testCategories = [
    const Category(
      id: 'cat_food',
      name: 'طعام ومشروبات',
      kind: CategoryKind.expense,
      iconKey: 'restaurant',
      colorToken: 'food',
    ),
    const Category(
      id: 'cat_transport',
      name: 'مواصلات ونقل',
      kind: CategoryKind.expense,
      iconKey: 'directions_bus',
      colorToken: 'transport',
    ),
    const Category(
      id: 'cat_shopping',
      name: 'تسوق وشراء',
      kind: CategoryKind.expense,
      iconKey: 'shopping_bag',
      colorToken: 'shopping',
    ),
    const Category(
      id: 'cat_bills',
      name: 'فواتير والتزامات',
      kind: CategoryKind.expense,
      iconKey: 'receipt',
      colorToken: 'bills',
    ),
    const Category(
      id: 'cat_health',
      name: 'صحة وعناية',
      kind: CategoryKind.expense,
      iconKey: 'medical_services',
      colorToken: 'health',
    ),
    const Category(
      id: 'cat_salary',
      name: 'راتب ودخل',
      kind: CategoryKind.income,
      iconKey: 'payments',
      colorToken: 'income',
    ),
  ];

  setUp(() {
    parser = const DeterministicArabicFinancialParser();
    testContext = ParsingContext(
      nowLocal: fixedNow,
      activeAccounts: testAccounts,
      defaultAccountId: 'acc_cash',
      availableCategories: testCategories,
      preferredCurrencyEra: CurrencyEra.newEra,
    );
  });

  test('Syrian references preserve exact qirsh and mark a missing era', () {
    final context = ParsingContext(
      nowLocal: fixedNow,
      activeAccounts: testAccounts,
      defaultAccountId: 'acc_cash',
      availableCategories: testCategories,
      requireExplicitEraPerClause: true,
    );
    const cases = <(String, List<int?>)>[
      ('دفعت ألفين قديمة خبز', [2000]),
      ('دفعت عشرين ألف قديمة قهوة', [20000]),
      ('دفعت تلاتين ألف قديمة سرفيس', [30000]),
      ('دفعت ميتين ألف قديمة فواتير', [200000]),
      ('صرفت عشرين ألف قديمة قهوة وثلاثين ألف سرفيس', [20000, 3000000]),
      ('قبضت خمسين ألف جديدة من الشغل', [5000000]),
      ('حولت عشرة آلاف جديدة من نقدي لمحفظة', [1000000]),
      ('دفعت ١٫٥٠ جديدة حق الخبز', [150]),
      ('دفعت ٢٠٬٠٠٠ قديمة عالسرفيس', [20000]),
      ('دفعت ١٫٢٣٤ جديدة خبز', [null]),
      ('دفعت صفر جديدة خبز', [null]),
      ('دفعت -١٠ جديدة خبز', [null]),
    ];
    for (final (text, expected) in cases) {
      final result = parser.parse(text, context);
      expect(
        result.candidates.map((c) => c.amountNewSypQirsh),
        orderedEquals(expected),
        reason: text,
      );
    }
    final ambiguous = parser.parse(cases[4].$1, context).candidates.last;
    expect(ambiguous.ambiguities, contains(AmbiguityReason.ambiguousEra));
    expect(ambiguous.canBeCommitted, isFalse);
  });

  test('explicit symbols, corrections and unresolved amount boundaries', () {
    final context = ParsingContext(
      nowLocal: DateTime(2026, 11, 19),
      requireExplicitEraPerClause: true,
      activeAccounts: testContext.activeAccounts,
      availableCategories: testCategories,
    );
    ExtractionCandidate one(String text) =>
        parser.parse(text, context).candidates.single;

    final reference = one('دفعت ميتين ألف قديمة مواصلات');
    expect(reference.amountNewSypQirsh, 200000);
    expect(reference.enteredCurrencyEra, CurrencyEra.oldEra);
    expect(reference.categoryId, 'cat_transport');
    expect(one('صرفت خمسمية ق').amountNewSypQirsh, 500);
    expect(one('استلمت ۲۰۰ج').amountNewSypQirsh, 20000);
    expect(one('دفعت مية وخمسين ألف قديمة مواصلات').amountNewSypQirsh, 150000);

    final corrected = one('دفعت خمسين ألف، لا قصدي ثلاثين ألف جديدة');
    expect(corrected.transactionType, TransactionType.expense);
    expect(corrected.amountNewSypQirsh, 3000000);
    expect(corrected.enteredCurrencyEra, CurrencyEra.newEra);

    final multi = parser
        .parse('دفعت خمسين ألف جديدة وبعدين عشرين ألف قديمة مواصلات', context)
        .candidates;
    expect(multi.map((item) => item.amountNewSypQirsh), [5000000, 20000]);
    expect(multi.last.categoryId, 'cat_transport');
    expect(
      one('اشتريت كنزة جديدة بخمسين ألف').ambiguities,
      contains(AmbiguityReason.ambiguousEra),
    );
    expect(one('دفعت عشرين ألف خمسين ألف جديدة').canBeCommitted, isFalse);
    expect(one('دفعت 10 و20 ج').amountNewSypQirsh, isNull);
    expect(one('دفعت عشرين ألف ج ق').canBeCommitted, isFalse);
    expect(one('دفعت عشرين ألف ق لبنت خالي').categoryId, isNull);
    expect(one('دفعت عشرين ألف ق للنت').categoryId, 'cat_bills');
    expect(
      one('دفعت مواصلات').ambiguities,
      contains(AmbiguityReason.missingAmount),
    );
  });

  test('only typed plain digits default to new SYP', () {
    final typed = ParsingContext(
      nowLocal: testContext.nowLocal,
      activeAccounts: testAccounts,
      defaultAccountId: testAccounts.first.id,
      availableCategories: testCategories,
      requireExplicitEraPerClause: true,
      assumeNewSypForTypedDigits: true,
    );
    final parser = const DeterministicArabicFinancialParser();
    final expense = parser.parse('دفعت ٢٥٠٠ مواصلات', typed).candidates.single;
    expect(expense.amountNewSypQirsh, 250000);
    expect(expense.enteredCurrencyEra, CurrencyEra.newEra);
    expect(expense.canBeCommitted, isTrue);
    for (final text in ['قبضت ثلاثين ألف', 'دفعت مية ألف على سيارة جديدة']) {
      final candidate = parser.parse(text, typed).candidates.single;
      expect(candidate.ambiguities, contains(AmbiguityReason.ambiguousEra));
      expect(candidate.canBeCommitted, isFalse);
    }
    final voice = parser
        .parse('دفعت 2500 مواصلات', testContext)
        .candidates
        .single;
    expect(voice.ambiguities, contains(AmbiguityReason.ambiguousEra));
  });

  test('a recorded-text substitution counts as a critical amount mismatch', () {
    const reference = 'دفعت ثلاثين ألف قديمة سرفيس';
    const fixtureOutput = 'دفعت ألفين قديمة سرفيس';
    final actual = parser.parse(fixtureOutput, testContext).candidates.single;
    final metrics = summarizeAsrTrials([
      {
        'wordError': asrWordError(reference, fixtureOutput),
        'amountsMatch': actual.amountNewSypQirsh == 30000,
        'erasMatch': actual.enteredCurrencyEra == CurrencyEra.oldEra,
        'intentsMatch': actual.intent == TransactionIntent.expense,
        'financialCriticalError': actual.amountNewSypQirsh != 30000,
      },
    ]);
    expect(actual.amountNewSypQirsh, 2000);
    expect(metrics['referenceWords'], 5);
    expect(metrics['wordEdits'], 2);
    expect(metrics['corpusWer'], 0.4);
    expect(metrics['exactAmountMatchRate'], 0.0);
    expect(metrics['sentencesWithCriticalFinancialErrors'], 1);
  });

  group('ArabicFinancialParser — اختبارات النواة الإلزامية (35+ سيناريو سوري)', () {
    test('السلفة دين محظور الترحيل في Script 03', () {
      final result = parser.parse(
        'أخدت سلفة خمسين ألف قديمة نقدي',
        testContext,
      );
      final candidate = result.candidates.single;
      expect(candidate.intent, TransactionIntent.debtUnsupported);
      expect(candidate.transactionType, isNull);
      expect(candidate.ambiguities, contains(AmbiguityReason.debtUnsupported));
      expect(candidate.canBeCommitted, isFalse);
    });
    test('1. استخراج حركات متعددة: مصروفين ودخل بالجديد', () {
      const text =
          'اليوم صرفت عشرين ألف جديدة مواصلات، وعشرة آلاف جديدة أكل، وقبضت خمسين ألف جديدة من الشغل';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 3);

      // الحركة الأولى: مواصلات 20,000 جديدة = 2,000,000 قرش
      final c1 = result.candidates[0];
      expect(c1.intent, TransactionIntent.expense);
      expect(c1.transactionType, TransactionType.expense);
      expect(c1.amountNewSypQirsh, 2000000);
      expect(c1.enteredCurrencyEra, CurrencyEra.newEra);
      expect(c1.categoryId, 'cat_transport');
      expect(c1.accountId, 'acc_cash');

      // الحركة الثانية: أكل 10,000 جديدة = 1,000,000 قرش
      final c2 = result.candidates[1];
      expect(c2.intent, TransactionIntent.expense);
      expect(c2.transactionType, TransactionType.expense);
      expect(c2.amountNewSypQirsh, 1000000);
      expect(c2.enteredCurrencyEra, CurrencyEra.newEra);
      expect(c2.categoryId, 'cat_food');

      // الحركة الثالثة: دخل 50,000 جديدة = 5,000,000 قرش
      final c3 = result.candidates[2];
      expect(c3.intent, TransactionIntent.income);
      expect(c3.transactionType, TransactionType.income);
      expect(c3.amountNewSypQirsh, 5000000);
      expect(c3.enteredCurrencyEra, CurrencyEra.newEra);
      expect(c3.categoryId, 'cat_salary');
    });

    test('2. ليرة قديمة: ثمانمية ألف قديمة = 800,000 قرش = 8,000 جديدة', () {
      const text = 'دفعت ثمانمية ألف قديمة فواتير';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.intent, TransactionIntent.expense);
      expect(c.amountNewSypQirsh, 800000); // 800,000 قرش = 8,000 جديدة
      expect(c.enteredCurrencyEra, CurrencyEra.oldEra);
      expect(c.categoryId, 'cat_bills');
    });

    test('3. حركتان مع ألفاظ شائعة: اشتريت خضرة بألفين ولحمة بخمس آلاف', () {
      const text = 'اشتريت خضرة بألفين ولحمة بخمس آلاف جديدة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 2);
      expect(result.candidates[0].categoryId, 'cat_food');
      expect(result.candidates[1].categoryId, 'cat_food');
      expect(result.candidates[1].amountNewSypQirsh, 500000); // 5000 * 100
    });

    test('4. التصحيح الذاتي: لا مو ثلاثين ألف، عشرين ألف جديدة مواصلات', () {
      const text = 'صرفت لا مو ثلاثين ألف، عشرين ألف جديدة مواصلات';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 2000000); // اعتمد 20,000 جديدة وألغى 30,000
      expect(c.categoryId, 'cat_transport');
    });

    test('5. التصحيح الذاتي البيني: دفعت عشرة... لا خمسة آلاف جديدة أكل', () {
      const text = 'دفعت عشرة لا خمسة آلاف جديدة أكل';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 500000); // 5,000 جديدة = 500,000 قرش
    });

    test('6. تحويل داخلي بين نقدي ومحفظة', () {
      const text = 'حولت عشرة آلاف جديدة من نقدي لمحفظة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.intent, TransactionIntent.transfer);
      expect(c.transactionType, TransactionType.transfer);
      expect(c.amountNewSypQirsh, 1000000);
      expect(c.accountId, 'acc_cash');
      expect(c.toAccountId, 'acc_wallet');
      expect(c.canBeCommitted, isTrue);
    });

    test('7. الديون غير المدعومة: أحمد رجعلي نص الدين -> debtUnsupported', () {
      const text = 'أحمد رجعلي نص الدين';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.intent, TransactionIntent.debtUnsupported);
      expect(c.ambiguities, contains(AmbiguityReason.debtUnsupported));
      expect(c.canBeCommitted, isFalse);
    });

    test('8. استلاف وقرض: استلفت مية ألف جديدة -> debtUnsupported', () {
      const text = 'استلفت مية ألف جديدة من رفيقي';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.intent, TransactionIntent.debtUnsupported);
      expect(c.canBeCommitted, isFalse);
    });

    test('9. تاريخ الأمس (مبارح)', () {
      const text = 'مبارح صرفت خمسة آلاف جديدة مواصلات';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      final expectedDate = fixedNow.subtract(const Duration(days: 1));
      expect(c.occurredAtUtc.day, expectedDate.day);
      expect(c.amountNewSypQirsh, 500000);
    });

    test('10. النفي التام: ما صرفت ولا ليرة اليوم -> 0 مرشحات', () {
      const text = 'ما صرفت ولا ليرة اليوم';
      final result = parser.parse(text, testContext);

      expect(result.candidates, isEmpty);
      expect(result.unsupportedStatements, isNotEmpty);
    });

    test('11. النفي التام: ما صرفت شي', () {
      const text = 'ما صرفت شي';
      final result = parser.parse(text, testContext);

      expect(result.candidates, isEmpty);
    });

    test('12. مبلغ مجرد دون سياق: عشرين ألف -> يحتاج مراجعة والتباس حقبة', () {
      const text = 'عشرين ألف';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.ambiguities, contains(AmbiguityReason.ambiguousEra));
      expect(c.canBeCommitted, isFalse);
    });

    test('13. عملة أجنبية: دفعت عشرين ألف دولار -> غير مدعوم في حساب SYP', () {
      const text = 'دفعت عشرين ألف دولار';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.ambiguities, contains(AmbiguityReason.unsupportedCurrency));
      expect(c.canBeCommitted, isFalse);
    });

    test(
      '14. التزام مستقبلي: بكرا لازم أدفع 15 ألف للكورس -> futureObligation',
      () {
        const text = 'بكرا لازم ادفع 15 ألف للكورس';
        final result = parser.parse(text, testContext);

        expect(result.candidates.length, 1);
        final c = result.candidates.first;
        expect(c.intent, TransactionIntent.futureObligation);
        expect(c.canBeCommitted, isFalse);
      },
    );

    test('15. أرقام مشرقية وفواصل: دفعْت ١٢٬٥٠٠ جديدة مواصلات', () {
      const text = 'دفعْت ١٢٬٥٠٠ جديدة مواصلات';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 1250000); // 12,500 * 100
      expect(c.categoryId, 'cat_transport');
    });

    test('16. نصف ليرة جديدة = 50 قرش جديد', () {
      const text = 'دفعت نص ليرة جديدة علكة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 50); // 50 قروش جديدة
    });

    test('17. نصف مليون قديمة: 500,000 قديمة = 500,000 قرش = 5,000 جديدة', () {
      const text = 'صرفت نص مليون قديمة فواتير';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 500000);
      expect(c.enteredCurrencyEra, CurrencyEra.oldEra);
    });

    test('18. ربع مليون جديدة: 250,000 جديدة = 25,000,000 قرش', () {
      const text = 'قبضت ربع مليون جديدة من الشغل';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 25000000);
      expect(c.intent, TransactionIntent.income);
    });

    test(
      '19. تاريخ أول مبارح وأرقام مركبة: أول مبارح صرفت ألفين وخمسمية جديدة بنزين',
      () {
        const text = 'أول مبارح صرفت ألفين وخمسمية جديدة بنزين';
        final result = parser.parse(text, testContext);

        expect(result.candidates.length, 1);
        final c = result.candidates.first;
        expect(c.amountNewSypQirsh, 250000); // 2,500 * 100
        final expectedDate = fixedNow.subtract(const Duration(days: 2));
        expect(c.occurredAtUtc.day, expectedDate.day);
        expect(c.categoryId, 'cat_transport');
      },
    );

    test('20. قبل يومين دفعت مية وخمسين ألف قديمة فواتير', () {
      const text = 'قبل يومين دفعت مية وخمسين ألف قديمة فواتير';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 150000); // 150,000 قديمة = 150,000 قرش
      expect(c.enteredCurrencyEra, CurrencyEra.oldEra);
      expect(c.categoryId, 'cat_bills');
    });

    test('21. تاريخ السبت الماضي', () {
      const text = 'السبت الماضي صرفت عشرين ألف جديدة مواصلات';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.occurredAtUtc.weekday, DateTime.saturday);
    });

    test('22. استفسار: ايش صرفت هالأسبوع؟ -> 0 مرشحات', () {
      const text = 'ايش صرفت هالأسبوع؟';
      final result = parser.parse(text, testContext);

      expect(result.candidates, isEmpty);
      expect(result.unsupportedStatements, isNotEmpty);
    });

    test('23. عدد مركب: ثلاثة وعشرين ألف جديدة', () {
      const text = 'دفعت ثلاثة وعشرين ألف جديدة مواصلات';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 2300000); // 23,000 * 100
    });

    test('24. عدد مركب: خمسة وسبعين ألف جديدة', () {
      const text = 'صرفت خمسة وسبعين ألف جديدة تسوق';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 7500000);
      expect(c.categoryId, 'cat_shopping');
    });

    test('25. لهجة سورية: عشر تالاف قديمة', () {
      const text = 'دفعت عشر تالاف قديمة أكل';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 10000);
      expect(c.enteredCurrencyEra, CurrencyEra.oldEra);
    });

    test('26. مئات الآلاف بالجديد: تلتامية ألف جديدة', () {
      const text = 'قبضت تلتامية ألف جديدة راتب';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 30000000); // 300,000 * 100
      expect(c.categoryId, 'cat_salary');
    });

    test('27. ألفين ليرة قديمة = 2,000 قرش = 20 جديدة', () {
      const text = 'اشتريت خبز بألفين ليرة قديمة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 2000);
      expect(c.categoryId, 'cat_food');
    });

    test('28. مليون ليرة قديمة = 1,000,000 قرش = 10,000 جديدة', () {
      const text = 'دفعت مليون ليرة قديمة فواتير';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 1000000);
    });

    test('29. مليونين جديدة = 200,000,000 قرش', () {
      const text = 'قبضت مليونين جديدة من التصميم';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 200000000);
    });

    test('30. وراثة الحقبة في الجمل المتتابعة', () {
      const text = 'صرفت عشرين ألف جديدة مواصلات وخمسين ألف أكل';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 2);
      expect(result.candidates[0].enteredCurrencyEra, CurrencyEra.newEra);
      expect(result.candidates[1].enteredCurrencyEra, CurrencyEra.newEra);
      expect(result.candidates[1].amountNewSypQirsh, 5000000);
    });

    test('31. سقف المرشحات الأقصى لا يتجاوز 10 في تسجيل واحد', () {
      const text =
          'صرفت ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة و ألف جديدة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, lessThanOrEqualTo(10));
      expect(result.warnings, isNotEmpty);
    });

    test('32. نص فارغ', () {
      final result = parser.parse('   ', testContext);
      expect(result.candidates, isEmpty);
    });

    test('33. تصنيف الصحة: دوا من الصيدلية', () {
      const text = 'صرفت عشرين ألف جديدة دوا من الصيدلية';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      expect(result.candidates.first.categoryId, 'cat_health');
    });

    test('34. تصنيف التسوق: اشتريت ثياب بميتين ألف جديدة', () {
      const text = 'اشتريت ثياب بميتين ألف جديدة';
      final result = parser.parse(text, testContext);

      expect(result.candidates.length, 1);
      final c = result.candidates.first;
      expect(c.amountNewSypQirsh, 20000000); // 200,000 * 100
      expect(c.categoryId, 'cat_shopping');
    });

    test(
      '35. تحويل 800,000 قديمة لا ينتج 80,000 جديدة بل 8,000 جديدة بالضبط',
      () {
        const text = 'دفعت ثمانمية ألف قديمة';
        final result = parser.parse(text, testContext);

        final c = result.candidates.first;
        expect(c.amountNewSypQirsh, 800000); // 800,000 قروش
        final newSypEquivalent = c.amountNewSypQirsh! ~/ 100;
        expect(newSypEquivalent, 8000);
        expect(newSypEquivalent, isNot(80000));
      },
    );
  });
}
