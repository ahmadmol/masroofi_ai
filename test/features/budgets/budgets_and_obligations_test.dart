import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/idempotency_keys.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/notifications/local_notification_service.dart';
import 'package:masroofi_ai/core/notifications/push_notification_adapter.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/budgets/data/budgets_repository.dart';
import 'package:masroofi_ai/features/obligations/data/obligations_repository.dart';
import 'package:masroofi_ai/features/obligations/domain/recurring_obligation.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

void main() {
  group('Budgets & Recurring Obligations Integration Tests', () {
    late Directory tempDir;
    late LocalEventStore eventStore;
    late BudgetsRepository budgetsRepo;
    late ObligationsRepository obligationsRepo;
    late EventSourcedTransactionsRepository transactionsRepo;
    late EventSourcedAccountsRepository accountsRepo;
    late String testAccountId;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('budgets_oblg_test_');
      eventStore = LocalEventStore(tempDir);
      await eventStore.init();
      budgetsRepo = EventSourcedBudgetsRepository(eventStore);
      obligationsRepo = EventSourcedObligationsRepository(eventStore);
      transactionsRepo = EventSourcedTransactionsRepository(eventStore);
      accountsRepo = EventSourcedAccountsRepository(eventStore);

      await accountsRepo.createAccount(
        name: 'كاش التجربة',
        type: AccountType.cash,
        openingBalanceQirsh: 500000,
      );
      final events = await eventStore.readAll();
      final model = LedgerProjection.project(events);
      testAccountId = model.accounts.values.first.id;
    });

    tearDown(() async {
      await eventStore.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('January copy saves once across concurrent submission', () async {
      const category = 'cat_food';
      final december = await budgetsRepo.setBudget(
        categoryId: category,
        amountNewSypQirsh: 12500,
        year: 2026,
        month: 12,
      );
      final key = IdempotencyKeys.budgetCopy(
        year: 2027,
        month: 1,
        categoryId: category,
      );
      Future<String> copy() => budgetsRepo.setBudget(
        categoryId: category,
        amountNewSypQirsh: 13055,
        year: 2027,
        month: 1,
        idempotencyKey: key,
      );
      final ids = await Future.wait([copy(), copy()]);
      expect(ids.toSet(), hasLength(1));
      expect(ids.first, isNot(december));
      final events = await eventStore.readAll();
      final copyEvent = events
          .where((event) => event.idempotencyKey == key)
          .single;
      expect(key, 'budget-copy:2027-01:cat_food');
      expect(copyEvent.eventType, LedgerEventTypes.budgetCreated);
      final model = LedgerProjection.project(events);
      expect(
        model.getBudgetProgress(category, 2026, 12)?.budgetLimitQirsh,
        12500,
      );
      expect(
        model.getBudgetProgress(category, 2027, 1)?.budgetLimitQirsh,
        13055,
      );
      await expectLater(
        budgetsRepo.setBudget(
          categoryId: category,
          amountNewSypQirsh: 99999,
          year: 2027,
          month: 1,
        ),
        throwsA(isA<DuplicateMonthlyBudgetException>()),
      );
    });

    test(
      'archived budget stops alerting without changing expense history',
      () async {
        final date = DateTime(2026, 6, 15, 12).toUtc();
        final budgetId = await budgetsRepo.setBudget(
          categoryId: 'cat_food',
          amountNewSypQirsh: 1000,
          year: 2026,
          month: 6,
        );
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 1200,
          accountId: testAccountId,
          categoryId: 'cat_food',
          occurredAtUtc: date,
        );
        final service = LocalNotificationService(
          pushAdapter: const NoopPushNotificationAdapter(),
        );
        final before = LedgerProjection.project(await eventStore.readAll());
        expect(
          service.checkBudgetAlerts(
            ledger: before,
            settings: const AppSettings(),
            referenceDateUtc: date,
          ),
          hasLength(1),
        );

        await budgetsRepo.archiveBudget(budgetId);
        await budgetsRepo.archiveBudget(budgetId);
        final after = LedgerProjection.project(await eventStore.readAll());
        expect(after.getBudgetProgress('cat_food', 2026, 6), isNull);
        expect(
          after.transactions.values.single.toJson(),
          before.transactions.values.single.toJson(),
        );
        expect(
          service.checkBudgetAlerts(
            ledger: after,
            settings: const AppSettings(),
            referenceDateUtc: date,
          ),
          isEmpty,
        );
      },
    );

    test(
      'editing an obligation preserves payment and cannot undo archive',
      () async {
        final id = await obligationsRepo.createObligation(
          title: 'إيجار',
          amountNewSypQirsh: 15000,
        );
        final original = LedgerProjection.project(await eventStore.readAll());
        final paidDate = DateTime.utc(2026, 11, 12, 12);
        await Future.wait([
          obligationsRepo.markObligationPaid(
            obligationId: id,
            paidDateUtc: paidDate,
          ),
          obligationsRepo.updateObligation(
            obligationId: id,
            title: 'إيجار المنزل',
            amountNewSypQirsh: 20055,
          ),
        ]);
        await obligationsRepo.updateObligation(
          obligationId: id,
          title: 'إيجار المنزل الشهري',
          amountNewSypQirsh: 21055,
        );
        final updated = LedgerProjection.project(await eventStore.readAll());
        final obligation = updated.recurringObligations[id]!;
        expect(obligation.title, 'إيجار المنزل الشهري');
        expect(obligation.amountNewSypQirsh, 21055);
        expect(obligation.lastPaidDateUtc, paidDate);
        expect(
          obligation.createdAtUtc,
          original.recurringObligations[id]!.createdAtUtc,
        );
        expect(updated.transactions, isEmpty);

        await obligationsRepo.archiveObligation(id);
        await expectLater(
          obligationsRepo.markObligationPaid(
            obligationId: id,
            paidDateUtc: DateTime.utc(2026, 12, 12),
          ),
          throwsStateError,
        );
        await expectLater(
          obligationsRepo.updateObligation(
            obligationId: id,
            title: 'تعديل قديم',
            amountNewSypQirsh: 21055,
          ),
          throwsStateError,
        );
        final archived = LedgerProjection.project(await eventStore.readAll());
        expect(archived.activeObligations, isEmpty);
        expect(archived.recurringObligations[id]!.lastPaidDateUtc, paidDate);
      },
    );

    test(
      'تحديد ميزانية تصنيف ومراقبة الصرف ونسب الاقتراب من السقف والعجز',
      () async {
        const categoryId = 'cat_food';
        const year = 2026;
        const month = 11;

        // سقف الميزانية: 100,000 قرش (1,000 ليرة جديدة)
        await budgetsRepo.setBudget(
          categoryId: categoryId,
          amountNewSypQirsh: 100000,
          year: year,
          month: month,
        );

        var events = await eventStore.readAll();
        var model = LedgerProjection.project(events);
        var progress = model.getBudgetProgress(categoryId, year, month);
        expect(progress, isNotNull);
        expect(progress!.budgetLimitQirsh, 100000);
        expect(progress.spentAmountNewSypQirsh, 0);
        expect(progress.remainingAmountQirsh, 100000);
        expect(progress.isNearLimit, isFalse);
        expect(progress.isExceeded, isFalse);

        // تسجيل مصروف طعام بقيمة 50,000 قرش في شهر 11
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 50000,
          accountId: testAccountId,
          categoryId: categoryId,
          occurredAtUtc: DateTime.utc(2026, 11, 5),
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        progress = model.getBudgetProgress(categoryId, year, month);
        expect(progress!.spentAmountNewSypQirsh, 50000);
        expect(progress.remainingAmountQirsh, 50000);
        expect(progress.progressRatio, closeTo(0.5, 0.001));
        expect(progress.isNearLimit, isFalse);

        // تسجيل مصروف إضافي بقيمة 35,000 قرش (المجموع 85,000 أي 85% -> اقتراب من السقف)
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 35000,
          accountId: testAccountId,
          categoryId: categoryId,
          occurredAtUtc: DateTime.utc(2026, 11, 15),
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        progress = model.getBudgetProgress(categoryId, year, month);
        expect(progress!.spentAmountNewSypQirsh, 85000);
        expect(progress.progressRatio, closeTo(0.85, 0.001));
        expect(progress.isNearLimit, isTrue); // تجاوز عتبة 80%
        expect(progress.isExceeded, isFalse);

        // تجاوز السقف بمصروف 20,000 قرش إضافية (المجموع 105,000 -> عجز 5,000)
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 20000,
          accountId: testAccountId,
          categoryId: categoryId,
          occurredAtUtc: DateTime.utc(2026, 11, 20),
        );

        events = await eventStore.readAll();
        model = LedgerProjection.project(events);
        progress = model.getBudgetProgress(categoryId, year, month);
        expect(progress!.spentAmountNewSypQirsh, 105000);
        expect(progress.remainingAmountQirsh, -5000);
        expect(progress.isExceeded, isTrue);
      },
    );

    test(
      'صحة الميزانيات الشهرية: لا يجوز عرض ميزانية شهر آخر لمجرد تطابق التصنيف',
      () async {
        const categoryId = 'cat_food';

        // 1. تحديد ميزانية لشهر 10 بمبلغ 80,000 قرش
        await budgetsRepo.setBudget(
          categoryId: categoryId,
          amountNewSypQirsh: 80000,
          year: 2026,
          month: 10,
        );

        // 2. تحديد ميزانية لنفس التصنيف في شهر 11 بمبلغ 120,000 قرش
        await budgetsRepo.setBudget(
          categoryId: categoryId,
          amountNewSypQirsh: 120000,
          year: 2026,
          month: 11,
        );

        // إضافة مصروف في شهر 10 بقيمة 30,000 قرش
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 30000,
          accountId: testAccountId,
          categoryId: categoryId,
          occurredAtUtc: DateTime.utc(2026, 10, 15),
        );

        // إضافة مصروف في شهر 11 بقيمة 50,000 قرش
        await transactionsRepo.recordTransaction(
          type: TransactionType.expense,
          amountNewSypQirsh: 50000,
          accountId: testAccountId,
          categoryId: categoryId,
          occurredAtUtc: DateTime.utc(2026, 11, 10),
        );

        final events = await eventStore.readAll();
        final model = LedgerProjection.project(events);

        // التحقق من ميزانية شهر 10
        final progressOct = model.getBudgetProgress(categoryId, 2026, 10);
        expect(progressOct, isNotNull);
        expect(progressOct!.budgetLimitQirsh, 80000);
        expect(progressOct.spentAmountNewSypQirsh, 30000);
        expect(progressOct.remainingAmountQirsh, 50000);

        // التحقق من ميزانية شهر 11
        final progressNov = model.getBudgetProgress(categoryId, 2026, 11);
        expect(progressNov, isNotNull);
        expect(progressNov!.budgetLimitQirsh, 120000);
        expect(progressNov.spentAmountNewSypQirsh, 50000);
        expect(progressNov.remainingAmountQirsh, 70000);

        // حالة عدم وجود ميزانية للشهر المطلوب (شهر 12) -> يجب إرجاع null بدقة تامة وبلا أي تسريب
        final progressDec = model.getBudgetProgress(categoryId, 2026, 12);
        expect(
          progressDec,
          isNull,
          reason: 'يجب ألا يتم استعارة ميزانية شهر آخر لمجرد تطابق التصنيف',
        );

        // حالة شهر 9 (لا ميزانية له)
        final progressSep = model.getBudgetProgress(categoryId, 2026, 9);
        expect(progressSep, isNull);
      },
    );

    test(
      'صحة الميزانيات الشهرية: المحافظة على القروش والأجزاء الكسرية',
      () async {
        const categoryId = 'cat-precise';
        // ميزانية بمبلغ كسري: 125,50 قرش (1.255 ليرة جديدة مثلاً أو 12550 قرش = 125.50 ل.س.ج)
        await budgetsRepo.setBudget(
          categoryId: categoryId,
          amountNewSypQirsh: 12550,
          year: 2026,
          month: 11,
        );

        final events = await eventStore.readAll();
        final model = LedgerProjection.project(events);
        final progress = model.getBudgetProgress(categoryId, 2026, 11);
        expect(progress, isNotNull);
        expect(progress!.budgetLimitQirsh, 12550);

        // فحص أن المبلغ الكسري يظهر بدقة
        final whole = progress.budgetLimitQirsh ~/ 100;
        final qirsh = progress.budgetLimitQirsh % 100;
        expect(whole, 125);
        expect(qirsh, 50);
      },
    );

    test(
      'القاعدة الصارمة: إنشاء التزام متكرر لا ينشئ مصروفاً أو يقيد حركة مالية في الدفتر تلقائياً',
      () async {
        // إنشاء التزام إيجار شهري بقيمة 200,000 قرش يستحق يوم 1 من كل شهر
        final obligationId = await obligationsRepo.createObligation(
          title: 'إيجار المنزل',
          amountNewSypQirsh: 200000,
          frequency: ObligationFrequency.monthly,
          dueDay: 1,
          categoryId: 'cat-rent',
        );

        final events = await eventStore.readAll();
        final model = LedgerProjection.project(events);

        // تحقق من تسجيل الالتزام
        expect(model.recurringObligations.containsKey(obligationId), isTrue);
        final oblg = model.recurringObligations[obligationId]!;
        expect(oblg.title, 'إيجار المنزل');
        expect(oblg.isPaidForCycle(2026, 11), isFalse);

        // تحقق صارم: لا توجد أي حركة مالية مضافة في سجل الحركات المالية!
        expect(model.transactions, isEmpty);

        // تسجيل تسديد دورة شهر 11
        await obligationsRepo.markObligationPaid(
          obligationId: obligationId,
          paidDateUtc: DateTime.utc(2026, 11, 1),
        );

        final updatedEvents = await eventStore.readAll();
        final updatedModel = LedgerProjection.project(updatedEvents);
        expect(
          updatedModel.recurringObligations[obligationId]!.isPaidForCycle(
            2026,
            11,
          ),
          isTrue,
        );
      },
    );
  });
}
