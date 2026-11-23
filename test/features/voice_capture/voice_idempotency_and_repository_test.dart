import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/voice_capture/domain/confirm_voice_candidates_use_case.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';
import 'package:masroofi_ai/features/voice_capture/domain/arabic_financial_parser.dart';

void main() {
  late Directory tempDir;
  late LocalEventStore eventStore;
  late EventSourcedTransactionsRepository transactionsRepo;
  late ConfirmVoiceCandidatesUseCase useCase;

  final fixedTime = DateTime.utc(2026, 11, 16, 12, 0, 0);

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('voice_idempotency_test_');
    eventStore = LocalEventStore(tempDir);
    await eventStore.init();

    // تهيئة حساب نقدي ومحفظة وتصنيف للاختبار في دفتر الأحداث
    await eventStore.append(
      eventType: LedgerEventTypes.accountCreated,
      idempotencyKey: 'init_cash',
      payload: {
        'accountId': 'acc_cash',
        'name': 'نقدي',
        'type': 'cash',
        'currencyCode': 'SYP',
        'openingBalanceQirsh': 5000000, // 50,000 جديدة
        'createdAtUtc': fixedTime.toIso8601String(),
        'isPrimary': true,
      },
    );

    await eventStore.append(
      eventType: LedgerEventTypes.accountCreated,
      idempotencyKey: 'init_wallet',
      payload: {
        'accountId': 'acc_wallet',
        'name': 'محفظة',
        'type': 'wallet',
        'currencyCode': 'SYP',
        'openingBalanceQirsh': 2000000, // 20,000 جديدة
        'createdAtUtc': fixedTime.toIso8601String(),
      },
    );

    await eventStore.append(
      eventType: LedgerEventTypes.categoryCreated,
      idempotencyKey: 'init_cat_food',
      payload: {
        'categoryId': 'cat_food',
        'name': 'طعام ومشروبات',
        'kind': 'expense',
        'iconKey': 'restaurant',
        'colorToken': 'food',
        'order': 1,
      },
    );

    await eventStore.append(
      eventType: LedgerEventTypes.categoryCreated,
      idempotencyKey: 'init_cat_salary',
      payload: {
        'categoryId': 'cat_salary',
        'name': 'راتب ودخل',
        'kind': 'income',
        'iconKey': 'payments',
        'colorToken': 'income',
        'order': 2,
      },
    );

    transactionsRepo = EventSourcedTransactionsRepository(eventStore);
    useCase = ConfirmVoiceCandidatesUseCase(
      transactionsRepository: transactionsRepo,
    );
  });

  tearDown(() async {
    await eventStore.dispose();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Voice Idempotency & Repository Commit — الأمان المالي الصارم', () {
    test('السلفة المنطوقة لا تنشئ أي حدث مالي', () async {
      final before = await eventStore.readAll();
      final parsed = const DeterministicArabicFinancialParser().parse(
        'أخدت سلفة خمسين ألف قديمة نقدي',
        ParsingContext(
          nowLocal: fixedTime,
          activeAccounts: [],
          availableCategories: [],
        ),
        captureId: 'cap_loan',
      );
      final result = await useCase.execute(
        captureId: 'cap_loan',
        approvedCandidates: parsed.candidates,
      );
      expect(result.savedTransactionIds, isEmpty);
      expect(
        result.failedCandidates.single.intent,
        TransactionIntent.debtUnsupported,
      );
      final after = await eventStore.readAll();
      expect(after.length, before.length);
      expect(LedgerProjection.project(after).transactions, isEmpty);
    });
    test('1. تسجيل 3 حركات من نفس جلسة الصوت بمفاتيح فريدة مستقلة', () async {
      const captureId = 'cap_session_001';

      final candidates = [
        ExtractionCandidate(
          candidateId: 'cand_1',
          captureId: captureId,
          rawFragment: 'صرفت عشرين ألف جديدة مواصلات',
          normalizedText: 'صرفت عشرين الف جديده مواصلات',
          intent: TransactionIntent.expense,
          transactionType: TransactionType.expense,
          amountNewSypQirsh: 2000000,
          enteredCurrencyEra: CurrencyEra.newEra,
          accountId: 'acc_cash',
          categoryId: 'cat_food',
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.ready,
        ),
        ExtractionCandidate(
          candidateId: 'cand_2',
          captureId: captureId,
          rawFragment: 'عشرة آلاف جديدة أكل',
          normalizedText: 'عشره الاف جديده اكل',
          intent: TransactionIntent.expense,
          transactionType: TransactionType.expense,
          amountNewSypQirsh: 1000000,
          enteredCurrencyEra: CurrencyEra.newEra,
          accountId: 'acc_cash',
          categoryId: 'cat_food',
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.ready,
        ),
        ExtractionCandidate(
          candidateId: 'cand_3',
          captureId: captureId,
          rawFragment: 'قبضت خمسين ألف جديدة',
          normalizedText: 'قبضت خمسين الف جديده',
          intent: TransactionIntent.income,
          transactionType: TransactionType.income,
          amountNewSypQirsh: 5000000,
          enteredCurrencyEra: CurrencyEra.newEra,
          accountId: 'acc_cash',
          categoryId: 'cat_salary',
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.ready,
        ),
      ];

      final result = await useCase.execute(
        captureId: captureId,
        approvedCandidates: candidates,
      );

      expect(result.isFullSuccess, isTrue);
      expect(result.committedCount, 3);
      expect(result.savedTransactionIds.length, 3);

      // التحقق من مفاتيح عدم التكرار المطابقة للعقد
      expect(candidates[0].idempotencyKey, 'voice:cap_session_001:cand_1');
      expect(candidates[1].idempotencyKey, 'voice:cap_session_001:cand_2');
      expect(candidates[2].idempotencyKey, 'voice:cap_session_001:cand_3');

      // التحقق من الدفتر المالي بعد الحفظ
      final events = await eventStore.readAll();
      final ledger = LedgerProjection.project(events);

      expect(ledger.transactions.length, 3);
      for (final tx in ledger.transactions.values) {
        expect(tx.source, TransactionSource.voice);
      }
    });

    test(
      '2. إعادة محاولة الحفظ لنفس الجلسة تمنع التكرار (Idempotency Replay)',
      () async {
        const captureId = 'cap_replay_session';

        final candidates = [
          ExtractionCandidate(
            candidateId: 'cand_x',
            captureId: captureId,
            rawFragment: 'صرفت خمسة آلاف جديدة',
            normalizedText: 'صرفت خمسه الاف جديده',
            intent: TransactionIntent.expense,
            transactionType: TransactionType.expense,
            amountNewSypQirsh: 500000,
            enteredCurrencyEra: CurrencyEra.newEra,
            accountId: 'acc_cash',
            categoryId: 'cat_food',
            occurredAtUtc: fixedTime,
            reviewStatus: CandidateReviewStatus.ready,
          ),
        ];

        // الضغطة الأولى: حفظ
        final result1 = await useCase.execute(
          captureId: captureId,
          approvedCandidates: candidates,
        );
        expect(result1.committedCount, 1);
        final initialTxCount = (await eventStore.readAll()).length;

        // الضغطة الثانية المتكررة بنفس المعرفات
        final result2 = await useCase.execute(
          captureId: captureId,
          approvedCandidates: candidates,
        );

        // لم تتم إضافة أي حدث جديد في المتجر
        final afterTxCount = (await eventStore.readAll()).length;
        expect(afterTxCount, initialTxCount);
        expect(
          result2.savedTransactionIds.first,
          result1.savedTransactionIds.first,
        );
      },
    );

    test('3. النجاح الجزئي: الحركة غير الصالحة تفشل والصالحة تنجح', () async {
      const captureId = 'cap_partial';

      final candidates = [
        // مرشح صالح
        ExtractionCandidate(
          candidateId: 'cand_valid',
          captureId: captureId,
          rawFragment: 'صرفت ألف جديدة',
          normalizedText: 'صرفت الف جديده',
          intent: TransactionIntent.expense,
          transactionType: TransactionType.expense,
          amountNewSypQirsh: 100000,
          enteredCurrencyEra: CurrencyEra.newEra,
          accountId: 'acc_cash',
          categoryId: 'cat_food',
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.ready,
        ),
        // مرشح غير مكتمل (بدون تصنيف)
        ExtractionCandidate(
          candidateId: 'cand_invalid',
          captureId: captureId,
          rawFragment: 'عشرة آلاف',
          normalizedText: 'عشره الاف',
          intent: TransactionIntent.expense,
          transactionType: TransactionType.expense,
          amountNewSypQirsh: 1000000,
          enteredCurrencyEra: CurrencyEra.newEra,
          accountId: 'acc_cash',
          categoryId: null, // مفقود
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.needsReview,
          ambiguities: const [AmbiguityReason.missingCategory],
        ),
      ];

      final result = await useCase.execute(
        captureId: captureId,
        approvedCandidates: candidates,
      );

      expect(result.isPartialSuccess, isTrue);
      expect(result.committedCandidates.length, 1);
      expect(result.failedCandidates.length, 1);
      expect(result.committedCandidates.first.candidateId, 'cand_valid');
      expect(result.failedCandidates.first.candidateId, 'cand_invalid');
    });

    test('4. حركات الديون والالتزامات تمنع من الوصول للدفتر المالي', () async {
      const captureId = 'cap_debt';

      final candidates = [
        ExtractionCandidate(
          candidateId: 'cand_debt',
          captureId: captureId,
          rawFragment: 'أحمد رجعلي نص الدين',
          normalizedText: 'احمد رجعلي نص الدين',
          intent: TransactionIntent.debtUnsupported,
          occurredAtUtc: fixedTime,
          reviewStatus: CandidateReviewStatus.needsReview,
          ambiguities: const [AmbiguityReason.debtUnsupported],
        ),
      ];

      final result = await useCase.execute(
        captureId: captureId,
        approvedCandidates: candidates,
      );

      expect(result.committedCandidates, isEmpty);
      expect(result.failedCandidates.length, 1);

      // التأكد أن الدفتر لم يستقبل أي حركة
      final events = await eventStore.readAll();
      final ledger = LedgerProjection.project(events);
      expect(ledger.transactions, isEmpty);
    });

    test('5. حركة تحويل بين الحسابات لا تؤثر على صافي ثروة المستخدم', () async {
      const captureId = 'cap_transfer';

      final initialEvents = await eventStore.readAll();
      final initialLedger = LedgerProjection.project(initialEvents);
      final initialCash = initialLedger.getAccountBalanceQirsh('acc_cash')!;
      final initialWallet = initialLedger.getAccountBalanceQirsh('acc_wallet')!;
      final initialTotal = initialCash + initialWallet;

      final transferCandidate = ExtractionCandidate(
        candidateId: 'cand_trans',
        captureId: captureId,
        rawFragment: 'حولت عشرة آلاف جديدة من نقدي لمحفظة',
        normalizedText: 'حولت عشره الاف جديده من نقدي لمحفظه',
        intent: TransactionIntent.transfer,
        transactionType: TransactionType.transfer,
        amountNewSypQirsh: 1000000, // 10,000 جديدة
        enteredCurrencyEra: CurrencyEra.newEra,
        accountId: 'acc_cash',
        toAccountId: 'acc_wallet',
        occurredAtUtc: fixedTime,
        reviewStatus: CandidateReviewStatus.ready,
      );

      final result = await useCase.execute(
        captureId: captureId,
        approvedCandidates: [transferCandidate],
      );

      expect(result.isFullSuccess, isTrue);

      final finalEvents = await eventStore.readAll();
      final finalLedger = LedgerProjection.project(finalEvents);
      final finalCash = finalLedger.getAccountBalanceQirsh('acc_cash')!;
      final finalWallet = finalLedger.getAccountBalanceQirsh('acc_wallet')!;
      final finalTotal = finalCash + finalWallet;

      // الأثر على إجمالي الأرصدة = صفر
      expect(finalTotal, equals(initialTotal));
      expect(finalLedger.getAccountBalanceQirsh('acc_cash'), 5000000 - 1000000);
      expect(
        finalLedger.getAccountBalanceQirsh('acc_wallet'),
        2000000 + 1000000,
      );
    });
  });
}
