import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/debts/data/debts_repository.dart';
import 'package:masroofi_ai/features/debts/domain/financial_debt.dart';

void main() {
  group('FinancialDebt Domain Logic', () {
    test('حساب المتبقي ونسبة السداد وحالة الدين بشكل صارم', () {
      final debt = FinancialDebt(
        id: 'debt-1',
        type: DebtType.lend,
        contactName: 'أحمد',
        amountNewSypQirsh: 50000, // 500 ليرة جديدة
        createdAtUtc: DateTime.utc(2026, 11, 1),
        occurredAtUtc: DateTime.utc(2026, 11, 1),
        settledAmountNewSypQirsh: 20000, // سدد 200 ليرة جديدة
      );

      expect(debt.remainingAmountNewSypQirsh, 30000);
      expect(debt.status, DebtStatus.partiallySettled);
      expect(debt.isFullySettled, isFalse);
      expect(debt.settlementPercentage, closeTo(0.4, 0.001));

      // عند سداد كامل المبلغ
      final fullySettled = debt.copyWith(settledAmountNewSypQirsh: 50000);
      expect(fullySettled.remainingAmountNewSypQirsh, 0);
      expect(fullySettled.status, DebtStatus.fullySettled);
      expect(fullySettled.isFullySettled, isTrue);
      expect(fullySettled.settlementPercentage, 1.0);
    });

    test('فصل الذمم المدينة (Lend/Receivable) عن الدائنة (Borrow/Payable)', () {
      final lendDebt = FinancialDebt(
        id: 'debt-lend',
        type: DebtType.lend,
        contactName: 'عمر',
        amountNewSypQirsh: 100000,
        createdAtUtc: DateTime.utc(2026, 11, 1),
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      final borrowDebt = FinancialDebt(
        id: 'debt-borrow',
        type: DebtType.borrow,
        contactName: 'سعيد',
        amountNewSypQirsh: 100000,
        createdAtUtc: DateTime.utc(2026, 11, 1),
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      expect(lendDebt.type, DebtType.lend);
      expect(borrowDebt.type, DebtType.borrow);
      expect(lendDebt.status, DebtStatus.open);
      expect(borrowDebt.status, DebtStatus.open);
    });
  });

  group('EventSourcedDebtsRepository & Overpayment Protection', () {
    late Directory tempDir;
    late LocalEventStore eventStore;
    late DebtsRepository debtsRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('debts_test_');
      eventStore = LocalEventStore(tempDir);
      await eventStore.init();
      debtsRepo = EventSourcedDebtsRepository(eventStore);
    });

    tearDown(() async {
      await eventStore.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('إنشاء دين وإضافة دفعة جزئية ومنع السداد بأكثر من المبلغ المستحق', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'خالد',
        amountNewSypQirsh: 30000, // 300 ل.س جديدة
        occurredAtUtc: DateTime.utc(2026, 11, 10),
        currencyEra: CurrencyEra.newEra,
        note: 'سلفة مؤقتة',
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      expect(model.debts.containsKey(debtId), isTrue);
      var debt = model.debts[debtId]!;
      expect(debt.amountNewSypQirsh, 30000);
      expect(debt.remainingAmountNewSypQirsh, 30000);
      expect(debt.status, DebtStatus.open);

      // تسجيل دفعة أولى جزئية (100 ليرة جديدة = 10000 قرش)
      await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 10000,
        paidAtUtc: DateTime.utc(2026, 11, 12),
        note: 'الدفعة الأولى',
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      debt = model.debts[debtId]!;
      expect(debt.settledAmountNewSypQirsh, 10000);
      expect(debt.remainingAmountNewSypQirsh, 20000);
      expect(debt.status, DebtStatus.partiallySettled);
      expect(debt.payments.length, 1);

      // محاولة سداد أكثر من المتبقي (محاولة دفع 25000 والمتبقي 20000 فقط) -> يجب أن يفشل فوراً
      expect(
        () => debtsRepo.recordPayment(
          debtId: debtId,
          amountNewSypQirsh: 25000,
          paidAtUtc: DateTime.utc(2026, 11, 13),
        ),
        throwsA(isA<ArgumentError>()),
      );

      // سداد باقي الدين بدقة (20000 قرش)
      await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 14),
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      debt = model.debts[debtId]!;
      expect(debt.settledAmountNewSypQirsh, 30000);
      expect(debt.remainingAmountNewSypQirsh, 0);
      expect(debt.status, DebtStatus.fullySettled);
      expect(debt.isFullySettled, isTrue);
      expect(debt.payments.length, 2);
    });

    test('منع تكرار السداد عند استخدام نفس مفتاح عدم التكرار Idempotency Key', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'أبو محمد',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      const idempotencyKey = 'payment_attempt_123';

      // الدفعة الأولى
      await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 5),
        idempotencyKey: idempotencyKey,
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      expect(model.debts[debtId]!.settledAmountNewSypQirsh, 20000);
      expect(events.length, 2); // إنشاء + دفعة

      // إعادة المحاولة بنفس المفتاح (مثلاً نقر مزدوج أو انقطاع شبكة)
      await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 5),
        idempotencyKey: idempotencyKey,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      // يجب ألا يزيد عدد الأحداث أو يتضاعف المبلغ المسدد
      expect(events.length, 2);
      expect(model.debts[debtId]!.settledAmountNewSypQirsh, 20000);
      expect(model.debts[debtId]!.remainingAmountNewSypQirsh, 30000);
    });

    test('إلغاء الدين ناعماً Soft Void وتعديل بياناته مع تتبع النسخ', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'طارق',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // تعديل بيانات الدين
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'طارق العلي',
        amountNewSypQirsh: 45000,
        note: 'تعديل الاتفاق',
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      var debt = model.debts[debtId]!;
      expect(debt.contactName, 'طارق العلي');
      expect(debt.amountNewSypQirsh, 45000);
      expect(debt.revision, 2);

      // إلغاء الدين
      await debtsRepo.voidDebt(debtId);
      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.activeDebts.any((d) => d.id == debtId), isFalse);
      expect(model.debts[debtId]!.isDeleted, isTrue);
    });
  });
}
