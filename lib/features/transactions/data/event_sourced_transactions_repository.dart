import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_rules.dart';

abstract class TransactionsRepository {
  Future<String> recordTransaction({
    required TransactionType type,
    required int amountNewSypQirsh,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    required DateTime occurredAtUtc,
    TransactionSource source = TransactionSource.manual,
    String? spokenOrEnteredAmount,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
    String? idempotencyKey,
    void Function(LedgerReadModel ledger)? validateLedger,
  });

  Future<void> amendTransaction({
    required String transactionId,
    required int revision,
    required TransactionType type,
    required int amountNewSypQirsh,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    required DateTime occurredAtUtc,
    String? spokenOrEnteredAmount,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
    String? idempotencyKey,
  });

  Future<void> voidTransaction(String transactionId, {String? idempotencyKey});

  Future<void> restoreTransaction(
    String transactionId, {
    String? idempotencyKey,
  });
}

class EventSourcedTransactionsRepository implements TransactionsRepository {
  const EventSourcedTransactionsRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();

  @override
  Future<String> recordTransaction({
    required TransactionType type,
    required int amountNewSypQirsh,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    required DateTime occurredAtUtc,
    TransactionSource source = TransactionSource.manual,
    String? spokenOrEnteredAmount,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
    String? idempotencyKey,
    void Function(LedgerReadModel ledger)? validateLedger,
  }) async {
    final txId = 'tx_${_uuid.v4()}';
    final key = idempotencyKey ?? 'req:record:$txId';

    final event = await eventStore.append(
      eventType: LedgerEventTypes.transactionRecorded,
      idempotencyKey: key,
      validate: (events) {
        final ledger = LedgerProjection.project(events);
        validateLedger?.call(ledger);
        TransactionRules.validate(
          ledger: ledger,
          type: type,
          amount: amountNewSypQirsh,
          enteredCurrencyEra: enteredCurrencyEra,
          accountId: accountId,
          destinationId: toAccountId,
          categoryId: categoryId,
        );
      },
      payload: {
        'transactionId': txId,
        'revision': 1,
        'type': type.code,
        'amountNewSypQirsh': amountNewSypQirsh,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'categoryId': categoryId,
        'note': note?.trim(),
        'occurredAtUtc': occurredAtUtc.toUtc().toIso8601String(),
        'source': source.code,
        'spokenOrEnteredAmount': spokenOrEnteredAmount,
        'enteredCurrencyEra': enteredCurrencyEra.code,
        'conversionRuleVersion': MoneyAmount.defaultConversionRuleVersion,
      },
    );

    return (event.payload['transactionId'] as String?) ?? txId;
  }

  @override
  Future<void> amendTransaction({
    required String transactionId,
    required int revision,
    required TransactionType type,
    required int amountNewSypQirsh,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    required DateTime occurredAtUtc,
    String? spokenOrEnteredAmount,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
    String? idempotencyKey,
  }) async {
    final key =
        idempotencyKey ?? 'req:amend:$transactionId:rev:${revision + 1}';

    await eventStore.append(
      eventType: LedgerEventTypes.transactionAmended,
      idempotencyKey: key,
      validate: (events) {
        final ledger = LedgerProjection.project(events);
        final original = ledger.transactions[transactionId];
        if (original == null ||
            original.isDeleted ||
            original.revision != revision) {
          throw TransactionValidationFailure(
            TransactionField.revision,
            'تغيّرت الحركة منذ فتح المحرر. افتحها من السجل وحاول مجدداً.',
          );
        }
        TransactionRules.validate(
          ledger: ledger,
          type: type,
          amount: amountNewSypQirsh,
          enteredCurrencyEra: enteredCurrencyEra,
          accountId: accountId,
          destinationId: toAccountId,
          categoryId: categoryId,
          original: original,
        );
      },
      payload: {
        'transactionId': transactionId,
        'revision': revision + 1,
        'type': type.code,
        'amountNewSypQirsh': amountNewSypQirsh,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'categoryId': categoryId,
        'note': note?.trim(),
        'occurredAtUtc': occurredAtUtc.toUtc().toIso8601String(),
        'spokenOrEnteredAmount': spokenOrEnteredAmount,
        'enteredCurrencyEra': enteredCurrencyEra.code,
        'conversionRuleVersion': MoneyAmount.defaultConversionRuleVersion,
      },
    );
  }

  @override
  Future<void> voidTransaction(
    String transactionId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.transactionVoided,
      idempotencyKey: idempotencyKey,
      payload: {'transactionId': transactionId},
    );
  }

  @override
  Future<void> restoreTransaction(
    String transactionId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.transactionRestored,
      idempotencyKey: idempotencyKey,
      payload: {'transactionId': transactionId},
    );
  }
}

final transactionsRepositoryProvider = Provider<TransactionsRepository>((ref) {
  final eventStore = ref.watch(localEventStoreProvider);
  return EventSourcedTransactionsRepository(eventStore);
});
