import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/storage/event_envelope.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/obligation_schedule.dart';
import '../domain/recurring_obligation.dart';
import 'obligations_repository.dart';

class ObligationPaymentPeriodException implements Exception {
  const ObligationPaymentPeriodException();
}

class ObligationPaymentIncomplete implements Exception {
  const ObligationPaymentIncomplete();
}

class PendingObligationPayment {
  const PendingObligationPayment({
    required this.obligationId,
    required this.key,
    required this.expense,
  });

  final String obligationId;
  final String key;
  final FinancialTransaction expense;
}

class ObligationPayments {
  const ObligationPayments(this._store, this._transactions, this._obligations);

  final LocalEventStore _store;
  final TransactionsRepository _transactions;
  final ObligationsRepository _obligations;

  Future<PendingObligationPayment?> findPending(
    String obligationId, {
    String? periodKey,
  }) async {
    final events = await _store.readAll();
    return _findPending(events, obligationId, periodKey: periodKey);
  }

  PendingObligationPayment? _findPending(
    List<EventEnvelope> events,
    String obligationId, {
    String? periodKey,
  }) {
    final keys = events.map((event) => event.idempotencyKey).toSet();
    final prefix = 'obligation-pay:$obligationId:';
    LedgerReadModel? ledger;
    for (final event in events.reversed) {
      final key = event.idempotencyKey;
      if (event.eventType != LedgerEventTypes.transactionRecorded ||
          key == null ||
          !key.startsWith(prefix) ||
          !key.endsWith(':tx') ||
          (periodKey != null && key != '$prefix$periodKey:tx')) {
        continue;
      }
      final paymentKey = key.substring(0, key.length - ':tx'.length);
      if (keys.contains('$paymentKey:mark')) continue;
      ledger ??= LedgerProjection.project(events);
      final tx = ledger.transactions[event.payload['transactionId']];
      if (tx != null) {
        return PendingObligationPayment(
          obligationId: obligationId,
          key: paymentKey,
          expense: tx,
        );
      }
    }
    return null;
  }

  Future<void> record({
    required RecurringObligation obligation,
    required DateTime openedAt,
    required DateTime occurredAt,
    required String accountId,
    required String? categoryId,
    required int amountQirsh,
    required String? note,
    required String amountText,
    required CurrencyEra enteredEra,
  }) async {
    final schedule = ObligationSchedule(obligation);
    final period = schedule.periodKey(openedAt);
    final local = openedAt.toLocal();
    final tomorrow = DateTime(local.year, local.month, local.day + 1);
    if (schedule.needsReview ||
        schedule.periodKey(occurredAt) != period ||
        !occurredAt.isBefore(tomorrow)) {
      throw const ObligationPaymentPeriodException();
    }
    final key = 'obligation-pay:${obligation.id}:$period';
    final cycle = schedule.currentPeriod(openedAt);
    await _transactions.recordTransaction(
      type: TransactionType.expense,
      amountNewSypQirsh: amountQirsh,
      accountId: accountId,
      categoryId: categoryId,
      note: note,
      occurredAtUtc: occurredAt.toUtc(),
      spokenOrEnteredAmount: amountText,
      enteredCurrencyEra: enteredEra,
      idempotencyKey: '$key:tx',
      validateLedger: (ledger) {
        final current = ledger.recurringObligations[obligation.id];
        if (current == null ||
            current.archived ||
            current.frequency != obligation.frequency ||
            current.dueDay != obligation.dueDay ||
            current.anchorDateUtc != obligation.anchorDateUtc) {
          throw StateError('تغيّر الالتزام منذ فتح محرر الدفع');
        }
        final lastPaid = current.lastPaidDateUtc;
        if (lastPaid != null &&
            !lastPaid.isBefore(cycle.start) &&
            lastPaid.isBefore(cycle.end)) {
          throw StateError('سُجّل سداد هذه الدورة مسبقاً');
        }
      },
    );
    try {
      await resume(obligation.id, period);
    } catch (_) {
      throw const ObligationPaymentIncomplete();
    }
  }

  Future<void> resume(String obligationId, String periodKey) async {
    final events = await _store.readAll();
    final markKey = 'obligation-pay:$obligationId:$periodKey:mark';
    if (events.any((event) => event.idempotencyKey == markKey)) return;
    final pending = _findPending(events, obligationId, periodKey: periodKey);
    if (pending == null) {
      throw StateError('لم يعد المصروف المحفوظ موجوداً في الدفتر الحالي');
    }
    await finish(pending);
  }

  Future<void> finish(PendingObligationPayment payment) =>
      _obligations.markObligationPaid(
        obligationId: payment.obligationId,
        paidDateUtc: payment.expense.occurredAtUtc,
        idempotencyKey: '${payment.key}:mark',
        requiredExpenseId: payment.expense.id,
      );
}

final obligationPaymentsProvider = Provider<ObligationPayments>((ref) {
  return ObligationPayments(
    ref.watch(localEventStoreProvider),
    ref.watch(transactionsRepositoryProvider),
    ref.watch(obligationsRepositoryProvider),
  );
});
