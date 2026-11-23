import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/debts/data/debts_repository.dart';
import 'package:masroofi_ai/features/debts/domain/financial_debt.dart';

void main() {
  group('P0 Debt Financial Integrity, Concurrency & Overpayment Prevention', () {
    late Directory tempDir;
    late LocalEventStore eventStore;
    late DebtsRepository debtsRepo;
    late EventSourcedAccountsRepository accountsRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('debts_p0_integrity_');
      eventStore = LocalEventStore(tempDir);
      await eventStore.init();
      debtsRepo = EventSourcedDebtsRepository(eventStore);
      accountsRepo = EventSourcedAccountsRepository(eventStore);
    });

    tearDown(() async {
      await eventStore.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('1. منع تجاوز السداد عند محاولتي سداد متزامنتين بمفتاحين مختلفين يتجاوز مجموعهما المتبقي', () async {
      // إنشاء دين بمبلغ إجمالي 40,000 قرش
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'طارق',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // محاولتا سداد تنطلقان في نفس الوقت بشكل متزامن تماماً عبر Future.wait
      // المحاولة الأولى بمبلغ 30,000 قرش
      // المحاولة الثانية بمبلغ 25,000 قرش
      // المجموع = 55,000 قرش > 40,000 المتبقي
      var errorCount = 0;
      var successCount = 0;

      Future<void> runPayment(int amount, String key) async {
        try {
          await debtsRepo.recordPayment(
            debtId: debtId,
            amountNewSypQirsh: amount,
            paidAtUtc: DateTime.utc(2026, 11, 5),
            idempotencyKey: key,
          );
          successCount++;
        } catch (e) {
          if (e is ArgumentError) {
            errorCount++;
          } else {
            rethrow;
          }
        }
      }

      await Future.wait([
        runPayment(30000, 'concurrent_payment_A'),
        runPayment(25000, 'concurrent_payment_B'),
      ]);

      // بفضل التسلسل الذري _synchronized، يجب أن تنجح عملية واحدة فقط وتفشل الأخرى
      expect(successCount, 1, reason: 'يجب أن تنجح عملية واحدة فقط');
      expect(errorCount, 1, reason: 'يجب أن تفشل العملية الثانية لمنع تجاوز المتبقي');

      final events = await eventStore.readAll();
      final model = LedgerProjection.project(events);
      final debt = model.debts[debtId]!;

      // التحقق الصارم: المسدد لا يتجاوز 40,000 أبداً، والمتبقي لا يقل عن الصفر
      expect(debt.settledAmountNewSypQirsh <= 40000, isTrue);
      expect(debt.remainingAmountNewSypQirsh >= 0, isTrue);
      expect(debt.payments.length, 1);
    });

    test('2. إعادة محاولة دفعة سابقة بنفس idempotencyKey بعد اكتمال سداد الدين لا تُرفض ولا تكرر السداد', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'مروان',
        amountNewSypQirsh: 20000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      const retryKey = 'fixed_payment_key_999';

      // سداد كامل الدين بمفتاح محدد (20,000 قرش)
      final originalPaymentId = await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
        idempotencyKey: retryKey,
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      expect(model.debts[debtId]!.isFullySettled, isTrue);
      expect(model.debts[debtId]!.remainingAmountNewSypQirsh, 0);

      // إعادة المحاولة بالدفعة نفسها والمفتاح نفسه بعد اكتمال الدين:
      // يجب ألا ترمي ArgumentError بدعوى تجاوز المتبقي، ويجب ألا تنشئ دفعة جديدة
      final retriedPaymentId = await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
        idempotencyKey: retryKey,
      );

      expect(retriedPaymentId, originalPaymentId);

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.debts[debtId]!.payments.length, 1);
      expect(model.debts[debtId]!.settledAmountNewSypQirsh, 20000);
      expect(model.debts[debtId]!.remainingAmountNewSypQirsh, 0);
    });

    test('3. تعديل دين متزامن برقم مراجعة revision قديم يُرفض بحزم (Optimistic Concurrency Control)', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'جمال',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // المراجعة الأولى تصبح revision = 2
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'جمال الدين',
        amountNewSypQirsh: 50000,
      );

      // محاولة تعديل ثانية تمرر revision القديمة (1): يجب أن تفشل
      expect(
        () => debtsRepo.amendDebt(
          debtId: debtId,
          revision: 1, // مراجعة قديمة متضاربة
          contactName: 'جمال القديم',
          amountNewSypQirsh: 55000,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('4. تعديل دين مرتبط بحساب نقدي ومراقبة توازن النقد والذمم وصافي الثروة', () async {
      await accountsRepo.createAccount(
        name: 'كاش رئيسي',
        type: AccountType.cash,
        openingBalanceQirsh: 100000,
      );
      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      final accId = model.accounts.values.first.id;

      // إقراض 40,000 من الكاش
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'هشام',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
        accountId: accId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accId), 60000);
      expect(model.getTotalReceivablesRemainingQirsh(), 40000);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // تعديل مبلغ الدين بالزيادة إلى 50,000
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'هشام',
        amountNewSypQirsh: 50000,
        accountId: accId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accId), 50000);
      expect(model.getTotalReceivablesRemainingQirsh(), 50000);
      expect(model.getTotalNetWealthQirsh(), 100000);

      // تعديل مبلغ الدين بالنقصان إلى 35,000
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 2,
        contactName: 'هشام',
        amountNewSypQirsh: 35000,
        accountId: accId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accId), 65000);
      expect(model.getTotalReceivablesRemainingQirsh(), 35000);
      expect(model.getTotalNetWealthQirsh(), 100000);
    });

    test('5. منع تعديل مبلغ الدين إلى أقل من المبلغ المسدد جزئياً', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'فادي',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // سداد 20,000 قرش
      await debtsRepo.recordPayment(
        debtId: debtId,
        amountNewSypQirsh: 20000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
      );

      // محاولة تعديل الدين ليصبح 15,000 (أقل من الـ 20,000 المسددة): يجب أن يفشل
      expect(
        () => debtsRepo.amendDebt(
          debtId: debtId,
          revision: 1,
          contactName: 'فادي',
          amountNewSypQirsh: 15000,
        ),
        throwsA(isA<ArgumentError>()),
      );

      // تعديل إلى 25,000 (أكبر من المسدد): يجب أن ينجح
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'فادي',
        amountNewSypQirsh: 25000,
      );

      final events = await eventStore.readAll();
      final model = LedgerProjection.project(events);
      expect(model.debts[debtId]!.amountNewSypQirsh, 25000);
      expect(model.debts[debtId]!.remainingAmountNewSypQirsh, 5000);
    });

    test('6. إلغاء دين مع حركة نقدية ومنع إلغاء دين عليه دفعات سداد سابقة', () async {
      await accountsRepo.createAccount(
        name: 'كاش محفظة',
        type: AccountType.cash,
        openingBalanceQirsh: 80000,
      );
      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      final accId = model.accounts.values.first.id;

      // دين أول: تم إنشاؤه بالخطأ مع حركة نقدية ولم يُسدد منه شيء
      final debt1Id = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'خاطئ',
        amountNewSypQirsh: 30000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
        accountId: accId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accId), 50000);
      expect(model.getTotalReceivablesRemainingQirsh(), 30000);
      expect(model.getTotalNetWealthQirsh(), 80000);

      // إلغاء الدين الخاطئ: يجب أن يعود الرصيد النقدي وتُلغى الذمة
      await debtsRepo.voidDebt(debt1Id);
      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accId), 80000);
      expect(model.getTotalReceivablesRemainingQirsh(), 0);
      expect(model.getTotalNetWealthQirsh(), 80000);

      // دين ثانٍ: مسجل عليه دفعة سداد حقيقية
      final debt2Id = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'دائن حقيقي',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      await debtsRepo.recordPayment(
        debtId: debt2Id,
        amountNewSypQirsh: 10000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
      );

      // محاولة إلغاء الدين الذي عليه دفعات: يجب أن تُمنع قطعياً بحكم المعايير المحاسبية
      expect(
        () => debtsRepo.voidDebt(debt2Id),
        throwsA(isA<StateError>()),
      );
    });

    test('7. إعادة فتح المتجر وإعادة بناء LedgerProjection من جميع الأحداث التاريخية (Replay Test)', () async {
      await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'أنس',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // إغلاق المتجر الحالي
      await eventStore.dispose();

      // فتح متجر جديد على نفس المسار
      final reloadedStore = LocalEventStore(tempDir);
      await reloadedStore.init();

      final reloadedEvents = await reloadedStore.readAll();
      final reloadedModel = LedgerProjection.project(reloadedEvents);

      expect(reloadedModel.activeReceivables.length, 1);
      expect(reloadedModel.activeReceivables.first.contactName, 'أنس');
      expect(reloadedModel.activeReceivables.first.amountNewSypQirsh, 50000);

      await reloadedStore.dispose();
    });

    test('8. التحقق الصارم من عدم تكرار recordPayment ورفض تعارض المفاتيح عبر العمليات أو البيانات المختلفة', () async {
      final debt1Id = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'زياد',
        amountNewSypQirsh: 50000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
        idempotencyKey: 'idemp_key_create_debt1',
      );

      final debt2Id = await debtsRepo.createDebt(
        type: DebtType.borrow,
        contactName: 'باسم',
        amountNewSypQirsh: 30000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      // محاولة استخدام مفتاح تم استخدامه لإنشاء دين في تسجيل سداد: يجب أن يُرفض لتعارض نوع الحدث
      expect(
        () => debtsRepo.recordPayment(
          debtId: debt1Id,
          amountNewSypQirsh: 10000,
          paidAtUtc: DateTime.utc(2026, 11, 2),
          idempotencyKey: 'idemp_key_create_debt1',
        ),
        throwsA(isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('مستخدم مسبقاً لعملية أخرى من نوع'),
        )),
      );

      // تسجيل سداد نظامي بمفتاح فريد
      const paymentKey = 'idemp_key_payment_valid_1';
      final p1 = await debtsRepo.recordPayment(
        debtId: debt1Id,
        amountNewSypQirsh: 15000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
        idempotencyKey: paymentKey,
      );
      expect(p1.isNotEmpty, isTrue);

      // إعادة المحاولة بالعملية نفسها والمفتاح نفسه: تعيد نفس المعرف بالضبط
      final p1Retry = await debtsRepo.recordPayment(
        debtId: debt1Id,
        amountNewSypQirsh: 15000,
        paidAtUtc: DateTime.utc(2026, 11, 2),
        idempotencyKey: paymentKey,
      );
      expect(p1Retry, p1);

      // محاولة استخدام نفس المفتاح لسداد دين آخر: يجب رفض التعارض
      expect(
        () => debtsRepo.recordPayment(
          debtId: debt2Id,
          amountNewSypQirsh: 15000,
          paidAtUtc: DateTime.utc(2026, 11, 2),
          idempotencyKey: paymentKey,
        ),
        throwsA(isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('مستخدم مسبقاً لسداد دين آخر'),
        )),
      );

      // محاولة استخدام نفس المفتاح لسداد نفس الدين ولكن بمبلغ مختلف: يجب رفض التعارض
      expect(
        () => debtsRepo.recordPayment(
          debtId: debt1Id,
          amountNewSypQirsh: 20000, // مبلغ مختلف
          paidAtUtc: DateTime.utc(2026, 11, 2),
          idempotencyKey: paymentKey,
        ),
        throwsA(isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('مستخدم بمبلغ مختلف'),
        )),
      );
    });

    test('9. تكرار amendDebt بالمفتاح نفسه بعد ارتفاع revision ينجح دون تعارض OCC ويرفض البيانات المتضاربة', () async {
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'سامي',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
      );

      const amendKey = 'idemp_key_amend_debt_1';

      // التعديل الأول: revision = 1، المفتاح amendKey، ترتفع المراجعة إلى 2
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'سامي الأحمد',
        amountNewSypQirsh: 45000,
        idempotencyKey: amendKey,
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      expect(model.debts[debtId]!.revision, 2);
      expect(model.debts[debtId]!.amountNewSypQirsh, 45000);
      expect(model.debts[debtId]!.contactName, 'سامي الأحمد');
      final eventCountAfterFirstAmend = events.length;

      // إعادة المحاولة بالتعديل نفسه بالضبط وبنفس المفتاح ومراجعة الطلب الأصلية (revision = 1)
      // رغم أن المراجعة الحالية أصبحت 2، يجب أن تنجح كإعادة محاولة لعملية غير مكررة دون خطأ OCC
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'سامي الأحمد',
        amountNewSypQirsh: 45000,
        idempotencyKey: amendKey,
      );

      events = await eventStore.readAll();
      expect(events.length, eventCountAfterFirstAmend, reason: 'يجب عدم تكرار الحدث في السجل');

      // محاولة استخدام نفس المفتاح لتعديل بيانات أخرى متضاربة: يجب رفض التعارض
      expect(
        () => debtsRepo.amendDebt(
          debtId: debtId,
          revision: 1,
          contactName: 'سامي المعارض',
          amountNewSypQirsh: 50000,
          idempotencyKey: amendKey,
        ),
        throwsA(isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('محاولة إعادة تعديل الدين ببيانات مختلفة بالمفتاح نفسه'),
        )),
      );
    });

    test('10. سلامة الحسابات عند تعديل الدين: تغيير accountId، وحذف ارتباطه، وتعديل المبلغ، مع Replay', () async {
      // 1. إنشاء حسابين نقدية: محفظة وبنك
      await accountsRepo.createAccount(
        name: 'محفظة كاش',
        type: AccountType.cash,
        openingBalanceQirsh: 100000,
      );
      await accountsRepo.createAccount(
        name: 'محفظة إلكترونية',
        type: AccountType.wallet,
        openingBalanceQirsh: 50000,
      );

      var events = await eventStore.readAll();
      var model = LedgerProjection.project(events);
      final accWalletId = model.accounts.values.firstWhere((a) => a.type == AccountType.cash).id;
      final accBankId = model.accounts.values.firstWhere((a) => a.type == AccountType.wallet).id;

      // صافي الثروة المبدئي = 150,000
      expect(model.getAccountBalanceQirsh(accWalletId), 100000);
      expect(model.getAccountBalanceQirsh(accBankId), 50000);
      expect(model.getTotalKnownBalanceQirsh(), 150000);
      expect(model.getTotalReceivablesRemainingQirsh(), 0);
      expect(model.getTotalPayablesRemainingQirsh(), 0);
      expect(model.getTotalNetWealthQirsh(), 150000);

      // 2. إنشاء دين إقراض 40,000 من المحفظة
      final debtId = await debtsRepo.createDebt(
        type: DebtType.lend,
        contactName: 'خلدون',
        amountNewSypQirsh: 40000,
        occurredAtUtc: DateTime.utc(2026, 11, 1),
        accountId: accWalletId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accWalletId), 60000);
      expect(model.getAccountBalanceQirsh(accBankId), 50000);
      expect(model.getTotalKnownBalanceQirsh(), 110000);
      expect(model.getTotalReceivablesRemainingQirsh(), 40000);
      expect(model.getTotalNetWealthQirsh(), 150000);

      // 3. الحالة أ: تغيير accountId إلى الحساب البنكي (تصحيح الحساب المرتبط بالدين)
      // لا يُعتبر تحويلاً مالياً حقيقياً، بل إعادة توجيه لحركة النقد المرتبطة بنشوء الدين
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 1,
        contactName: 'خلدون',
        amountNewSypQirsh: 40000,
        accountId: accBankId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accWalletId), 100000, reason: 'تعود المحفظة لرصيدها الأصلي');
      expect(model.getAccountBalanceQirsh(accBankId), 10000, reason: 'يُخصم من البنك بدلاً منها');
      expect(model.getTotalKnownBalanceQirsh(), 110000);
      expect(model.getTotalReceivablesRemainingQirsh(), 40000);
      expect(model.getTotalNetWealthQirsh(), 150000);
      expect(model.transactions.isEmpty, isTrue, reason: 'لا تولد حركات تحويل وهمية في سجل المعاملات');

      // 4. الحالة ب: حذف ارتباط الحساب النقدي تماماً (accountId = null)
      // يتحول الدين لذمة مدينة محضة دون حركة نقدية في الحسابات
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 2,
        contactName: 'خلدون',
        amountNewSypQirsh: 40000,
        accountId: null,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accWalletId), 100000);
      expect(model.getAccountBalanceQirsh(accBankId), 50000, reason: 'يعود البنك لرصيده كاملاً');
      expect(model.getTotalKnownBalanceQirsh(), 150000);
      expect(model.getTotalReceivablesRemainingQirsh(), 40000);
      // صافي الثروة = نقد معروف (150,000) + ذمم مدينة (40,000) = 190,000
      expect(model.getTotalNetWealthQirsh(), 190000);

      // 5. الحالة ج: إعادة ربط الحساب وتعديل المبلغ مع بقاء الحساب نفسه
      // ربطه بالمحفظة وتعديل المبلغ ليصبح 30,000 قرش
      await debtsRepo.amendDebt(
        debtId: debtId,
        revision: 3,
        contactName: 'خلدون',
        amountNewSypQirsh: 30000,
        accountId: accWalletId,
      );

      events = await eventStore.readAll();
      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh(accWalletId), 70000); // 100,000 - 30,000
      expect(model.getAccountBalanceQirsh(accBankId), 50000);
      expect(model.getTotalKnownBalanceQirsh(), 120000);
      expect(model.getTotalReceivablesRemainingQirsh(), 30000);
      expect(model.getTotalNetWealthQirsh(), 150000);

      // 6. التحقق من سلامة سجل الأحداث (Event Store Integrity)
      // جميع الأحداث هي أحداث دومين قياسية غير معدلة
      expect(events.length, 6); // 2 accountCreated + 1 debtCreated + 3 debtAmended
      for (final ev in events) {
        expect(ev.verifyChecksum(), isTrue);
      }

      // 7. التحقق من إعادة التشغيل الكامل من البداية (Replay Test)
      await eventStore.dispose();

      final reloadedStore = LocalEventStore(tempDir);
      await reloadedStore.init();
      final reloadedEvents = await reloadedStore.readAll();
      final reloadedModel = LedgerProjection.project(reloadedEvents);

      expect(reloadedModel.getAccountBalanceQirsh(accWalletId), 70000);
      expect(reloadedModel.getAccountBalanceQirsh(accBankId), 50000);
      expect(reloadedModel.getTotalKnownBalanceQirsh(), 120000);
      expect(reloadedModel.getTotalReceivablesRemainingQirsh(), 30000);
      expect(reloadedModel.getTotalNetWealthQirsh(), 150000);

      await reloadedStore.dispose();
    });
  });
}
