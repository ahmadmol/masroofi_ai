import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/debts/data/debts_repository.dart';
import 'package:masroofi_ai/features/debts/domain/financial_debt.dart';

void main() {
  group('LedgerProjection Debt Accounting & Net Wealth', () {
    late Directory tempDir;
    late LocalEventStore eventStore;
    late EventSourcedAccountsRepository accountsRepo;
    late DebtsRepository debtsRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ledger_debts_');
      eventStore = LocalEventStore(tempDir);
      await eventStore.init();
      accountsRepo = EventSourcedAccountsRepository(eventStore);
      debtsRepo = EventSourcedDebtsRepository(eventStore);
    });

    tearDown(() async {
      await eventStore.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('فصل التدفق النقدي عن الذمم وحساب صافي الثروة بدقة رياضية', () async {
      // 1. إنشاء حساب نقدي (محفظة) برصيد افتتاحي 100,000 قرش (1,000 ليرة جديدة)
      await accountsRepo.createAccount(
        name: 'كاش الجيب',
        type: AccountType.wallet,
        openingBalanceQirsh: 100000,
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      final accountId = model.accounts.values.firstWhere((a) => a.name == 'كاش الجيب').id;

      expect(model.getAccountBalanceQirsh(accountId), 100000);
      expect(model.getTotalReceivablesRemainingQirsh(), 0);
      expect(model.getTotalPayablesRemainingQirsh(), 0);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // 2. إقراض أحمد 30,000 قرش (300 ليرة جديدة) نقداً من المحفظة
      // الأثر المحاسبي:
      // - ينقص نقد المحفظة بمقدار 30,000 (الرصيد يصبح 70,000)
      // - تزيد الذمم المدينة (Receivables) بمقدار 30,000
      // - صافي الثروة يبقى 100,000 (70,000 + 30,000 = 100,000) دون أن يُسجل الإقراض كمصروف استهلاك!
      final lendDebtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'أحمد',
        amountNewSypQirsh: 30000,
        occurredAtUtc: DateTime.utc(2026, 11, 2),
        accountId: accountId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accountId), 70000);
      expect(model.getTotalReceivablesRemainingQirsh(), 30000);
      expect(model.getTotalPayablesRemainingQirsh(), 0);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // 3. استلاف (اقتراض) 50,000 قرش كاش من محمد وإيداعها في المحفظة
      // الأثر المحاسبي:
      // - يزيد نقد المحفظة بمقدار 50,000 (الرصيد يصبح 120,000)
      // - تزيد الذمم الدائنة (Payables) بمقدار 50,000
      // - صافي الثروة يبقى 100,000 (120,000 نقد + 30,000 لي - 50,000 عليّ = 100,000) دون أن يُسجل الاقتراض كدخل!
      final borrowDebtId = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'محمد',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 3),
        accountId: accountId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accountId), 120000);
      expect(model.getTotalReceivablesRemainingQirsh(), 30000);
      expect(model.getTotalPayablesRemainingQirsh(), 50000);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // 4. أحمد يسدد دفعة جزئية قدرها 10,000 قرش نقداً إلى المحفظة
      // الأثر المحاسبي:
      // - يزيد نقد المحفظة بمقدار 10,000 (يصبح 130,000)
      // - تنقص ذمة أحمد المتبقية من 30,000 إلى 20,000
      // - صافي الثروة يبقى 100,000 (130,000 + 20,000 - 50,000 = 100,000) دون تسجيل دخل مكرر!
      await debtsRepo.recordPayment(
        debtId: lendDebtId,
        amountNewSypQirsh: 10000,
        paidAtUtc: DateTime.utc(2026, 11, 4),
        accountId: accountId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accountId), 130000);
      expect(model.getTotalReceivablesRemainingQirsh(), 20000);
      expect(model.debts[lendDebtId]!.remainingAmountNewSypQirsh, 20000);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // 5. سداد كامل دين محمد (50,000 قرش) نقداً من المحفظة
      // الأثر المحاسبي:
      // - ينقص نقد المحفظة بمقدار 50,000 (يصبح 80,000)
      // - تنقص ديون محمد إلى 0 (مسدد بالكامل)
      // - صافي الثروة يبقى 100,000 (80,000 + 20,000 - 0 = 100,000) دون تسجيل مصروف مكرر!
      await debtsRepo.recordPayment(
        debtId: borrowDebtId,
        amountNewSypQirsh: 50000,
        paidAtUtc: DateTime.utc(2026, 11, 5),
        accountId: accountId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accountId), 80000);
      expect(model.getTotalReceivablesRemainingQirsh(), 20000);
      expect(model.getTotalPayablesRemainingQirsh(), 0);
      expect(model.debts[borrowDebtId]!.isFullySettled, isTrue);
      expect(model.getTotalNetWealthQirsh(), 100000);
    });

    test('الرصيد الافتتاحي غير المعروف null لا يُعامل كصفر في صافي الثروة', () async {
      // حساب دون رصيد افتتاحي محدد (openingBalanceQirsh == null)
      await accountsRepo.createAccount(
        name: 'حساب غير معروف',
        type: AccountType.cash,
      );

      await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'باسم',
        amountNewSypQirsh: 25000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      final events = await eventStore.readAll();
      final model = LedgerProjection.project(events);
      expect(model.getTotalKnownBalanceQirsh(), isNull);
      expect(model.getTotalNetWealthQirsh(), isNull); // لا يتم افتراض 0 للرصيد المجهول
    });
  });
}
