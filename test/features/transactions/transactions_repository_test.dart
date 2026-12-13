import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/idempotency_keys.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

void main() {
  group('Transactions & Accounts Repositories Integration Tests', () {
    late Directory tempDir;
    late LocalEventStore eventStore;
    late EventSourcedAccountsRepository accountsRepo;
    late EventSourcedTransactionsRepository txRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tx_repo_test_');
      eventStore = LocalEventStore(tempDir);
      await eventStore.init();
      accountsRepo = EventSourcedAccountsRepository(eventStore);
      txRepo = EventSourcedTransactionsRepository(eventStore);
    });

    tearDown(() async {
      await eventStore.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'dollar income and spending stay separate from lira totals after replay',
      () async {
        await accountsRepo.createAccount(
          name: 'دولار',
          currencyCode: 'USD',
          openingBalanceQirsh: 0,
        );
        await accountsRepo.createAccount(
          name: 'ليرة',
          openingBalanceQirsh: 10000,
        );
        final initial = LedgerProjection.project(await eventStore.readAll());
        final usd = initial.accounts.values.singleWhere(
          (a) => a.currencyCode == 'USD',
        );
        final syp = initial.accounts.values.singleWhere(
          (a) => a.currencyCode == 'SYP',
        );
        final today = DateTime.utc(2026, 12, 4);
        await txRepo.recordTransaction(
          type: TransactionType.income,
          amountNewSypQirsh: 50001,
          accountId: usd.id,
          categoryId: 'cat_salary',
          occurredAtUtc: today,
          enteredCurrencyEra: CurrencyEra.usd,
        );
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 1234,
          accountId: usd.id,
          categoryId: 'cat_food',
          occurredAtUtc: today,
          enteredCurrencyEra: CurrencyEra.usd,
        );
        await expectLater(
          txRepo.recordTransaction(
            type: TransactionType.expense,
            amountNewSypQirsh: 1234,
            accountId: syp.id,
            categoryId: 'cat_food',
            occurredAtUtc: today,
            enteredCurrencyEra: CurrencyEra.usd,
          ),
          throwsArgumentError,
        );
        final ledger = LedgerProjection.project(await eventStore.readAll());
        expect(ledger.getTotalKnownBalanceQirsh(), 10000);
        expect(ledger.getTotalKnownBalanceQirsh(currencyCode: 'USD'), 48767);
        expect(ledger.totalIncomeQirsh, 0);
        expect(ledger.totalExpensesQirsh, 0);
        final dollars = ledger.summarizeCashFlow(
          today,
          DateTime.utc(2026, 12, 5),
          currencyCode: 'USD',
        );
        expect((dollars.incomeQirsh, dollars.expenseQirsh), (50001, 1234));
      },
    );

    test(
      'archive and restore keep history while protecting the default account',
      () async {
        await accountsRepo.createAccount(
          name: 'صندوق افتراضي',
          openingBalanceQirsh: 10000,
          isPrimary: true,
        );
        await accountsRepo.createAccount(
          name: 'خزينة تجريبية',
          openingBalanceQirsh: 5000,
        );
        final initial = LedgerProjection.project(await eventStore.readAll());
        final primary = initial.primaryAccount!.id;
        final account = initial.accounts.values
            .singleWhere((account) => !account.isPrimary)
            .id;
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 1000,
          accountId: account,
          categoryId: 'cat_food',
          occurredAtUtc: DateTime.utc(2026, 1, 1),
        );
        await expectLater(
          accountsRepo.archiveAccount(primary),
          throwsStateError,
        );

        await accountsRepo.archiveAccount(account);
        final archived = LedgerProjection.project(await eventStore.readAll());
        expect(archived.activeAccounts.map((account) => account.id), [primary]);
        expect(archived.getTotalKnownBalanceQirsh(), 10000);
        expect(archived.getAccountBalanceQirsh(account), 4000);
        expect(archived.totalExpensesQirsh, 1000);
        await expectLater(
          accountsRepo.setDefaultAccount(account),
          throwsStateError,
        );

        await accountsRepo.restoreAccount(account);
        final restored = LedgerProjection.project(await eventStore.readAll());
        expect(restored.getTotalKnownBalanceQirsh(), 14000);
        expect(restored.totalExpensesQirsh, 1000);
      },
    );

    test(
      'دورة حياة الحسابات والمعاملات: تسجيل، تعديل، إلغاء واستعادة مع إعادة بناء الإسقاط',
      () async {
        // 1. إنشاء حسابين
        await accountsRepo.createAccount(
          name: 'كاش الجيب',
          type: AccountType.cash,
          openingBalanceQirsh: 100000, // 1000 ل.س جديدة
          isPrimary: true,
        );

        await accountsRepo.createAccount(
          name: 'سيريتل كاش',
          type: AccountType.wallet,
          openingBalanceQirsh: 50000, // 500 ل.س جديدة
        );

        var events = await eventStore.readAll();
        var model = LedgerProjection.project(events);
        expect(model.accounts.length, 2);
        final cashAcc = model.accounts.values.firstWhere(
          (a) => a.name == 'كاش الجيب',
        );
        final walletAcc = model.accounts.values.firstWhere(
          (a) => a.name == 'سيريتل كاش',
        );

        // 2. تسجيل مصروف
        final now = DateTime.now().toUtc();
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 15000, // 150 ل.س
          accountId: cashAcc.id,
          categoryId: 'cat_food',
          note: 'شراء طعام',
          occurredAtUtc: now,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 1);
        final tx = model.activeTransactions.first;
        expect(tx.amountNewSypQirsh, 15000);
        expect(model.getAccountBalanceQirsh(cashAcc.id), 100000 - 15000);

        // 3. تعديل المعاملة (Amend)
        await txRepo.amendTransaction(
          transactionId: tx.id,
          revision: tx.revision,
          type: TransactionType.expense,
          amountNewSypQirsh: 20000, // أصبح 200 ل.س
          accountId: cashAcc.id,
          categoryId: 'cat_food',
          note: 'شراء طعام ومشروب',
          occurredAtUtc: now,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 1);
        final amendedTx = model.activeTransactions.first;
        expect(amendedTx.amountNewSypQirsh, 20000);
        expect(amendedTx.revision, 2);
        expect(model.getAccountBalanceQirsh(cashAcc.id), 100000 - 20000);

        // 4. تسجيل تحويل بين حسابين
        await txRepo.recordTransaction(
          type: TransactionType.transfer,
          amountNewSypQirsh: 30000, // 300 ل.س
          accountId: cashAcc.id,
          toAccountId: walletAcc.id,
          note: 'تغذية المحفظة',
          occurredAtUtc: now,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(
          model.getAccountBalanceQirsh(cashAcc.id),
          100000 - 20000 - 30000,
        ); // 50000
        expect(
          model.getAccountBalanceQirsh(walletAcc.id),
          50000 + 30000,
        ); // 80000
        expect(
          model.getTotalKnownBalanceQirsh(),
          130000,
        ); // 1300 ل.س ثابت الصافي

        // 5. إلغاء المعاملة (Soft Void)
        await txRepo.voidTransaction(tx.id);
        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 1); // بقي التحويل فقط
        expect(
          model.getAccountBalanceQirsh(cashAcc.id),
          100000 - 30000,
        ); // عاد رصيد المصروف

        // 6. استعادة المعاملة (Restore)
        await txRepo.restoreTransaction(tx.id);
        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 2);
        expect(
          model.getAccountBalanceQirsh(cashAcc.id),
          100000 - 20000 - 30000,
        );
      },
    );

    test(
      'التحقق من صحة المدخلات ورفض المبالغ السالبة والتحويل للحساب ذاته',
      () async {
        expect(
          () => txRepo.recordTransaction(
            type: TransactionType.expense,
            amountNewSypQirsh: 0,
            accountId: 'acc_1',
            categoryId: 'cat_food',
            occurredAtUtc: DateTime.now().toUtc(),
          ),
          throwsArgumentError,
        );

        expect(
          () => txRepo.recordTransaction(
            type: TransactionType.transfer,
            amountNewSypQirsh: 5000,
            accountId: 'acc_1',
            toAccountId: 'acc_1',
            occurredAtUtc: DateTime.now().toUtc(),
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'منع تكرار تسجيل الحركة وتعديلها وإلغائها عند الضغط المتكرر ومفتاح Idempotency (Regression Test)',
      () async {
        await accountsRepo.createAccount(
          name: 'حساب Idempotency',
          type: AccountType.cash,
          openingBalanceQirsh: 100000,
          isPrimary: true,
          idempotencyKey: 'idem:acc:1',
        );

        // استدعاء مكرر لإنشاء الحساب بنفس المفتاح
        await accountsRepo.createAccount(
          name: 'حساب Idempotency مكرر',
          type: AccountType.cash,
          openingBalanceQirsh: 100000,
          isPrimary: true,
          idempotencyKey: 'idem:acc:1',
        );

        var events = await eventStore.readAll();
        var model = LedgerProjection.project(events);
        expect(model.accounts.length, 1);
        final accId = model.accounts.keys.first;

        // تسجيل حركة مع مفتاح تكرار
        const txKey = 'idem:tx:record:1';
        final now = DateTime.now().toUtc();
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 10000,
          accountId: accId,
          categoryId: 'cat_bills',
          occurredAtUtc: now,
          idempotencyKey: txKey,
        );

        // نقر متكرر بنفس مفتاح التكرار
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 10000,
          accountId: accId,
          categoryId: 'cat_bills',
          occurredAtUtc: now,
          idempotencyKey: txKey,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 1);
        expect(model.getAccountBalanceQirsh(accId), 90000);

        // تعديل مكرر بنفس مفتاح التكرار
        final tx = model.activeTransactions.first;
        const amendKey = 'idem:tx:amend:1';
        await txRepo.amendTransaction(
          transactionId: tx.id,
          revision: tx.revision,
          type: TransactionType.expense,
          amountNewSypQirsh: 15000,
          accountId: accId,
          categoryId: 'cat_bills',
          occurredAtUtc: now,
          idempotencyKey: amendKey,
        );
        await txRepo.amendTransaction(
          transactionId: tx.id,
          revision: tx.revision,
          type: TransactionType.expense,
          amountNewSypQirsh: 15000,
          accountId: accId,
          categoryId: 'cat_bills',
          occurredAtUtc: now,
          idempotencyKey: amendKey,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 1);
        expect(model.activeTransactions.first.amountNewSypQirsh, 15000);
        expect(model.getAccountBalanceQirsh(accId), 85000);
      },
    );

    test(
      'عقد Idempotency للمرحلة الثالثة: تسجيل صوتي واحد يدعم استخراج حركات متعددة مع منع التكرار عند إعادة المحاولة (Phase 3 Voice Idempotency Contract)',
      () async {
        await accountsRepo.createAccount(
          name: 'كاش صوتي',
          type: AccountType.cash,
          openingBalanceQirsh: 5000000,
          isPrimary: true,
        );

        final eventsBefore = await eventStore.readAll();
        final modelBefore = LedgerProjection.project(eventsBefore);
        final accId = modelBefore.accounts.keys.first;

        const captureId = 'voice_session_20261115_abc';
        final candidate1Key = IdempotencyKeys.voiceTransaction(
          captureId: captureId,
          candidateId: 'cand_groceries',
        );
        final candidate2Key = IdempotencyKeys.voiceTransaction(
          captureId: captureId,
          candidateId: 'cand_meat',
        );

        final now = DateTime.now().toUtc();

        // تسجيل الحركة الأولى من التسجيل الصوتي
        final txId1 = await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 200000,
          accountId: accId,
          categoryId: 'cat_food',
          note: 'خضار وفواكه',
          occurredAtUtc: now,
          source: TransactionSource.voice,
          spokenOrEnteredAmount: 'ألفين جديدة خضرة',
          idempotencyKey: candidate1Key,
        );

        // تسجيل الحركة الثانية من نفس التسجيل الصوتي (مسموح ومستقل)
        final txId2 = await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 500000,
          accountId: accId,
          categoryId: 'cat_food',
          note: 'لحمة',
          occurredAtUtc: now,
          source: TransactionSource.voice,
          spokenOrEnteredAmount: 'خمس آلاف لحمة',
          idempotencyKey: candidate2Key,
        );

        expect(txId1, isNot(equals(txId2)));

        var events = await eventStore.readAll();
        var model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 2);
        expect(model.getAccountBalanceQirsh(accId), 5000000 - 200000 - 500000);

        // إعادة محاولة تسجيل المرشح الأول (Retry) بنفس المفتاح candidate1Key
        final retryTxId1 = await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 200000,
          accountId: accId,
          categoryId: 'cat_food',
          note: 'خضار وفواكه',
          occurredAtUtc: now,
          source: TransactionSource.voice,
          spokenOrEnteredAmount: 'ألفين جديدة خضرة',
          idempotencyKey: candidate1Key,
        );

        // يجب أن يعيد نفس معرف الحركة دون إضافة حدث مكرر
        expect(retryTxId1, equals(txId1));

        // إعادة محاولة تسجيل المرشح الثاني (Retry) بنفس المفتاح candidate2Key
        final retryTxId2 = await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 500000,
          accountId: accId,
          categoryId: 'cat_food',
          note: 'لحمة',
          occurredAtUtc: now,
          source: TransactionSource.voice,
          spokenOrEnteredAmount: 'خمس آلاف لحمة',
          idempotencyKey: candidate2Key,
        );

        expect(retryTxId2, equals(txId2));

        // التأكد التام من عدم زيادة الأحداث أو الحركات
        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        expect(model.activeTransactions.length, 2);
        expect(model.getAccountBalanceQirsh(accId), 5000000 - 200000 - 500000);
      },
    );

    test(
      'التحقق المالي من حالات العملة السورية الإلزامية وتعديل المبلغ وتغيير تفضيل العرض',
      () async {
        // 1. إنشاء حساب برصيد 20,000 جديدة (= 2,000,000 قرش جديد)
        final twentyThousandNew = MoneyAmount.fromNewSyp(20000);
        expect(twentyThousandNew.newSypQirsh, equals(2000000));

        await accountsRepo.createAccount(
          name: 'خزينة رئيسية',
          openingBalanceQirsh: twentyThousandNew.newSypQirsh,
          isPrimary: true,
        );

        var events = await eventStore.readAll();
        var model = LedgerProjection.project(events);
        final accId = model.accounts.keys.first;
        expect(model.getAccountBalanceQirsh(accId), equals(2000000));

        // 2. إدخال مبلغ بالعملة القديمة: 20,000 قديمة (= 20,000 قرش جديد = 200 جديدة)
        final twentyThousandOld = MoneyAmount.fromOldSyp(20000);
        expect(twentyThousandOld.newSypQirsh, equals(20000));
        expect(twentyThousandOld.newSypWhole, equals(200));

        final now = DateTime.now().toUtc();
        await txRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: twentyThousandOld.newSypQirsh,
          accountId: accId,
          categoryId: 'cat_food',
          occurredAtUtc: now,
          spokenOrEnteredAmount: '20000',
          enteredCurrencyEra: CurrencyEra.oldEra,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        var currentTx = model.activeTransactions.first;

        // القيمة المخزنة بالقروش هي 20,000 قرش
        expect(currentTx.amountNewSypQirsh, equals(20000));
        // عرضها بالليرة الجديدة
        expect(
          MoneyFormatter.format(
            amount: currentTx.amount,
            era: CurrencyEra.newEra,
          ),
          equals('200 ل.س جديدة'),
        );
        // تغيير تفضيل العرض للقديمة دون تغيير القيمة المخزنة
        expect(
          MoneyFormatter.format(
            amount: currentTx.amount,
            era: CurrencyEra.oldEra,
          ),
          equals('20,000 ل.س قديمة'),
        );
        expect(
          model.getAccountBalanceQirsh(accId),
          equals(2000000 - 20000),
        ); // 1,980,000 قرش

        // 3. تعديل مبلغ العملية إلى 800,000 قديمة (= 800,000 قرش = 8,000 جديدة)
        final eightHundredThousandOld = MoneyAmount.fromOldSyp(800000);
        expect(eightHundredThousandOld.newSypQirsh, equals(800000));
        expect(eightHundredThousandOld.newSypWhole, equals(8000));

        await txRepo.amendTransaction(
          transactionId: currentTx.id,
          revision: currentTx.revision,
          type: TransactionType.expense,
          amountNewSypQirsh: eightHundredThousandOld.newSypQirsh,
          accountId: accId,
          categoryId: 'cat_food',
          occurredAtUtc: now,
          spokenOrEnteredAmount: '800000',
          enteredCurrencyEra: CurrencyEra.oldEra,
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        currentTx = model.activeTransactions.first;

        expect(currentTx.amountNewSypQirsh, equals(800000));
        expect(
          MoneyFormatter.format(
            amount: currentTx.amount,
            era: CurrencyEra.newEra,
          ),
          equals('8,000 ل.س جديدة'),
        );
        expect(
          MoneyFormatter.format(
            amount: currentTx.amount,
            era: CurrencyEra.oldEra,
          ),
          equals('800,000 ل.س قديمة'),
        );
        // الرصيد: 2,000,000 - 800,000 = 1,200,000 قرش (= 12,000 جديدة)
        expect(model.getAccountBalanceQirsh(accId), equals(1200000));
      },
    );
  });
}
