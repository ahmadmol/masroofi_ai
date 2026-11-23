import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/transactions/domain/transaction_rules.dart';

void main() {
  final date = DateTime.utc(2026, 1, 15);
  late LocalEventStore store;
  late TransactionsRepository repository;
  late String originalId;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('masroofi-rules-');
    store = LocalEventStore(directory);
    addTearDown(() async {
      await store.dispose();
      await directory.delete(recursive: true);
    });
    for (final id in ['primary', 'destination', 'archived']) {
      await store.append(
        eventType: LedgerEventTypes.accountCreated,
        payload: {'accountId': id, 'name': id},
      );
    }
    await store.append(
      eventType: LedgerEventTypes.accountArchived,
      payload: {'accountId': 'archived'},
    );
    repository = EventSourcedTransactionsRepository(store);
    originalId = await repository.recordTransaction(
      type: TransactionType.expense,
      amountNewSypQirsh: 100,
      accountId: 'primary',
      categoryId: 'cat_food',
      occurredAtUtc: date,
    );
  });

  final cases =
      <
        (
          String,
          TransactionType,
          int,
          String,
          String?,
          String?,
          TransactionField,
        )
      >[
        (
          'zero',
          TransactionType.expense,
          0,
          'primary',
          null,
          'cat_food',
          TransactionField.amount,
        ),
        (
          'over the limit',
          TransactionType.expense,
          MoneyAmount.maxSafeQirsh + 1,
          'primary',
          null,
          'cat_food',
          TransactionField.amount,
        ),
        (
          'missing account',
          TransactionType.expense,
          100,
          'missing',
          null,
          'cat_food',
          TransactionField.account,
        ),
        (
          'new archived account',
          TransactionType.expense,
          100,
          'archived',
          null,
          'cat_food',
          TransactionField.account,
        ),
        (
          'missing category',
          TransactionType.expense,
          100,
          'primary',
          null,
          null,
          TransactionField.category,
        ),
        (
          'unknown category',
          TransactionType.expense,
          100,
          'primary',
          null,
          'missing',
          TransactionField.category,
        ),
        (
          'category with a different kind',
          TransactionType.income,
          100,
          'primary',
          null,
          'cat_food',
          TransactionField.category,
        ),
        (
          'same transfer account',
          TransactionType.transfer,
          100,
          'primary',
          'primary',
          null,
          TransactionField.destination,
        ),
        (
          'missing destination',
          TransactionType.transfer,
          100,
          'primary',
          'missing',
          null,
          TransactionField.destination,
        ),
        (
          'archived destination',
          TransactionType.transfer,
          100,
          'primary',
          'archived',
          null,
          TransactionField.destination,
        ),
        (
          'category on a transfer',
          TransactionType.transfer,
          100,
          'primary',
          'destination',
          'cat_food',
          TransactionField.category,
        ),
      ];
  for (final (name, type, amount, account, destination, category, field)
      in cases) {
    test('creation and amendment reject $name without appending', () async {
      final before = store.count;
      final error = throwsA(
        isA<TransactionValidationFailure>().having(
          (error) => error.field,
          'field',
          field,
        ),
      );
      await expectLater(
        repository.recordTransaction(
          type: type,
          amountNewSypQirsh: amount,
          accountId: account,
          toAccountId: destination,
          categoryId: category,
          occurredAtUtc: date,
        ),
        error,
      );
      await expectLater(
        repository.amendTransaction(
          transactionId: originalId,
          revision: 1,
          type: type,
          amountNewSypQirsh: amount,
          accountId: account,
          toAccountId: destination,
          categoryId: category,
          occurredAtUtc: date,
        ),
        error,
      );
      expect(store.count, before);
    });
  }

  test(
    'an amendment can retain its original archived account and category',
    () async {
      await store.append(
        eventType: LedgerEventTypes.accountArchived,
        payload: {'accountId': 'primary'},
      );
      await store.append(
        eventType: LedgerEventTypes.categoryArchived,
        payload: {'categoryId': 'cat_food'},
      );
      await repository.amendTransaction(
        transactionId: originalId,
        revision: 1,
        type: TransactionType.expense,
        amountNewSypQirsh: 200,
        accountId: 'primary',
        categoryId: 'cat_food',
        occurredAtUtc: date,
      );
      expect(
        (await store.readAll()).last.eventType,
        LedgerEventTypes.transactionAmended,
      );
    },
  );

  test(
    'concurrent amendments reject a stale revision and accept its exact retry',
    () async {
      Future<void> amend(int amount, String key) => repository.amendTransaction(
        transactionId: originalId,
        revision: 1,
        type: TransactionType.expense,
        amountNewSypQirsh: amount,
        accountId: 'primary',
        categoryId: 'cat_food',
        occurredAtUtc: date,
        idempotencyKey: key,
      );
      final before = store.count;
      final first = amend(200, 'form:first');
      final conflicting = expectLater(
        amend(300, 'form:conflict'),
        throwsA(
          isA<TransactionValidationFailure>().having(
            (error) => error.field,
            'field',
            TransactionField.revision,
          ),
        ),
      );
      await Future.wait([first, conflicting]);
      await amend(200, 'form:first');
      expect(store.count, before + 1);
    },
  );
}
