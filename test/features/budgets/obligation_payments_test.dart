import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/obligations/data/obligation_payments.dart';
import 'package:masroofi_ai/features/obligations/data/obligations_repository.dart';
import 'package:masroofi_ai/features/obligations/domain/recurring_obligation.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';

class _UnavailablePaymentMark implements ObligationsRepository {
  @override
  Future<void> markObligationPaid({
    required String obligationId,
    required DateTime paidDateUtc,
    String? idempotencyKey,
    String? requiredExpenseId,
  }) async {
    throw const FileSystemException('synthetic failure writing payment mark');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late LocalEventStore store;
  late EventSourcedTransactionsRepository transactions;
  late EventSourcedObligationsRepository obligations;
  late RecurringObligation obligation;
  late String accountId;
  late Directory directory;
  final today = DateTime(2026, 11, 21, 12);
  final paidAt = DateTime(2026, 11, 20, 17);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('obligation-payment-');
    store = LocalEventStore(directory);
    final accounts = EventSourcedAccountsRepository(store);
    transactions = EventSourcedTransactionsRepository(store);
    obligations = EventSourcedObligationsRepository(store);
    addTearDown(() async {
      await store.dispose();
      await directory.delete(recursive: true);
    });
    await accounts.createAccount(name: 'نقدي', openingBalanceQirsh: 30000);
    final id = await obligations.createObligation(
      title: 'الإنترنت',
      amountNewSypQirsh: 3450,
      dueDay: 25,
      categoryId: 'cat_bills',
    );
    final model = LedgerProjection.project(await store.readAll());
    accountId = model.accounts.keys.single;
    obligation = model.recurringObligations[id]!;
  });

  Future<void> record(ObligationPayments payments, {DateTime? expenseDate}) =>
      payments.record(
        obligation: obligation,
        openedAt: today,
        occurredAt: expenseDate ?? paidAt,
        accountId: accountId,
        categoryId: 'cat_bills',
        amountQirsh: 3450,
        note: 'الإنترنت',
        amountText: '34.50',
        enteredEra: CurrencyEra.newEra,
      );

  test(
    'after a failed mark and a torn UTF-8 tail, reopening retries exactly once',
    () async {
      final firstAttempt = ObligationPayments(
        store,
        transactions,
        _UnavailablePaymentMark(),
      );
      await expectLater(
        record(firstAttempt),
        throwsA(isA<ObligationPaymentIncomplete>()),
      );

      final segment = File('${directory.path}/segment-000001.jsonl');
      final committed = await segment.readAsBytes();
      await segment.writeAsBytes(
        [...utf8.encode('{"title":"'), utf8.encode('د').first],
        mode: FileMode.append,
        flush: true,
      );
      await store.dispose();
      store = LocalEventStore(directory);
      transactions = EventSourcedTransactionsRepository(store);
      obligations = EventSourcedObligationsRepository(store);
      final resumed = ObligationPayments(store, transactions, obligations);
      final pending = await resumed.findPending(obligation.id);
      expect(pending, isNotNull);
      expect(pending!.expense.amountNewSypQirsh, 3450);
      expect(pending.expense.occurredAtUtc, paidAt.toUtc());
      expect(await segment.readAsBytes(), committed);
      final unfinished = LedgerProjection.project(await store.readAll());
      expect(
        unfinished.recurringObligations[obligation.id]!.lastPaidDateUtc,
        isNull,
      );

      await Future.wait([resumed.finish(pending), record(resumed)]);
      await resumed.resume(obligation.id, '2026-11-01');
      final events = await store.readAll();
      final model = LedgerProjection.project(events);
      expect(model.transactions.keys, [pending.expense.id]);
      expect(
        model.recurringObligations[obligation.id]!.lastPaidDateUtc,
        paidAt.toUtc(),
      );
      final baseKey = 'obligation-pay:${obligation.id}:2026-11-01';
      expect(
        events.where((event) => event.idempotencyKey == '$baseKey:tx'),
        hasLength(1),
      );
      expect(
        events.where((event) => event.idempotencyKey == '$baseKey:mark'),
        hasLength(1),
      );
      expect(await resumed.findPending(obligation.id), isNull);
    },
  );

  test('retry reports a payment missing from the restored ledger', () async {
    final before = await store.readAll();
    final firstAttempt = ObligationPayments(
      store,
      transactions,
      _UnavailablePaymentMark(),
    );
    await expectLater(
      record(firstAttempt),
      throwsA(isA<ObligationPaymentIncomplete>()),
    );
    await store.replaceAllEvents(before);
    final resumed = ObligationPayments(store, transactions, obligations);
    await expectLater(
      resumed.resume(obligation.id, '2026-11-01'),
      throwsStateError,
    );
    expect(await store.readAll(), hasLength(before.length));
  });

  test('outside mark and expense confirmation cannot both commit', () async {
    final payments = ObligationPayments(store, transactions, obligations);
    Future<void> markOutside() => obligations.markObligationPaid(
      obligationId: obligation.id,
      paidDateUtc: paidAt.toUtc(),
    );
    final before = await store.readAll();
    for (final (first, second, expenses) in [
      (markOutside, () => record(payments), 0),
      (() => record(payments), markOutside, 1),
    ]) {
      await store.replaceAllEvents(before);
      final committed = first();
      await expectLater(second(), throwsStateError);
      await committed;
      final events = await store.readAll();
      expect(events.skip(before.length), hasLength(expenses + 1));
      expect(
        LedgerProjection.project(events).transactions,
        hasLength(expenses),
      );
    }
  });

  for (final frequency in [
    ObligationFrequency.weekly,
    ObligationFrequency.yearly,
  ]) {
    test(
      'legacy ${frequency.code} payments require an explicit date',
      () async {
        await store.append(
          eventType: LedgerEventTypes.recurringObligationUpdated,
          payload: {...obligation.toPayload(), 'frequency': frequency.code},
        );
        obligation = LedgerProjection.project(
          await store.readAll(),
        ).recurringObligations[obligation.id]!;
        final payments = ObligationPayments(store, transactions, obligations);
        final before = await store.readAll();
        await expectLater(
          record(payments, expenseDate: today),
          throwsA(isA<ObligationPaymentPeriodException>()),
        );
        await expectLater(
          obligations.markObligationPaid(
            obligationId: obligation.id,
            paidDateUtc: paidAt.toUtc(),
          ),
          throwsStateError,
        );
        expect(await store.readAll(), hasLength(before.length));
        await obligations.updateObligation(
          obligationId: obligation.id,
          title: obligation.title,
          amountNewSypQirsh: obligation.amountNewSypQirsh,
          frequency: frequency,
          anchorDateUtc: DateTime.utc(2026, 11, 20),
        );
        obligation = LedgerProjection.project(
          await store.readAll(),
        ).recurringObligations[obligation.id]!;
        await record(payments, expenseDate: today);
        final model = LedgerProjection.project(await store.readAll());
        expect(model.transactions.values.single.amountNewSypQirsh, 3450);
        expect(
          model.recurringObligations[obligation.id]!.lastPaidDateUtc,
          today.toUtc(),
        );
      },
    );
  }

  test(
    'an expense outside the selected cycle or after today is rejected',
    () async {
      final payments = ObligationPayments(store, transactions, obligations);
      for (final date in [DateTime(2026, 10, 31), DateTime(2026, 11, 22)]) {
        await expectLater(
          record(payments, expenseDate: date),
          throwsA(isA<ObligationPaymentPeriodException>()),
        );
      }
      final model = LedgerProjection.project(await store.readAll());
      expect(model.transactions, isEmpty);
    },
  );

  test('finishing a voided expense leaves the obligation unpaid', () async {
    final firstAttempt = ObligationPayments(
      store,
      transactions,
      _UnavailablePaymentMark(),
    );
    await expectLater(
      record(firstAttempt),
      throwsA(isA<ObligationPaymentIncomplete>()),
    );
    final resumed = ObligationPayments(store, transactions, obligations);
    final pending = (await resumed.findPending(obligation.id))!;
    await transactions.voidTransaction(pending.expense.id);
    await expectLater(resumed.finish(pending), throwsStateError);
    final model = LedgerProjection.project(await store.readAll());
    expect(model.recurringObligations[obligation.id]!.lastPaidDateUtc, isNull);
  });
}
