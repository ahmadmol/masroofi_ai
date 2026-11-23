import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/idempotency_keys.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/obligation_schedule.dart';
import '../domain/recurring_obligation.dart';

abstract class ObligationsRepository {
  Future<String> createObligation({
    required String title,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? categoryId,
    ObligationFrequency frequency = ObligationFrequency.monthly,
    int dueDay = 1,
    DateTime? anchorDateUtc,
    String? notes,
    String? idempotencyKey,
  });

  Future<void> updateObligation({
    required String obligationId,
    required String title,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? categoryId,
    ObligationFrequency frequency = ObligationFrequency.monthly,
    int dueDay = 1,
    DateTime? anchorDateUtc,
    String? notes,
    DateTime? lastPaidDateUtc,
    bool clearLastPaidDate = false,
    String? idempotencyKey,
  });

  Future<void> markObligationPaid({
    required String obligationId,
    required DateTime paidDateUtc,
    String? idempotencyKey,
    String? requiredExpenseId,
  });

  Future<void> archiveObligation(String obligationId, {String? idempotencyKey});
}

class EventSourcedObligationsRepository implements ObligationsRepository {
  const EventSourcedObligationsRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();

  @override
  Future<String> createObligation({
    required String title,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? categoryId,
    ObligationFrequency frequency = ObligationFrequency.monthly,
    int dueDay = 1,
    DateTime? anchorDateUtc,
    String? notes,
    String? idempotencyKey,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('عنوان الالتزام المالي لا يمكن أن يكون فارغاً');
    }
    if (amountNewSypQirsh <= 0 ||
        amountNewSypQirsh > MoneyAmount.maxSafeQirsh) {
      throw ArgumentError('مبلغ الالتزام خارج النطاق المدعوم');
    }
    if (dueDay < 1 || dueDay > 31) {
      throw ArgumentError('يوم الاستحقاق خارج النطاق المدعوم');
    }
    if (frequency != ObligationFrequency.monthly && anchorDateUtc == null) {
      throw ArgumentError('اختر تاريخ الاستحقاق لهذه الدورية');
    }

    final id = 'oblg_${_uuid.v4()}';
    final key = idempotencyKey ?? IdempotencyKeys.obligation(obligationId: id);
    final nowUtc = DateTime.now().toUtc();

    final payload = {
      'obligationId': id,
      'title': cleanTitle,
      'amountNewSypQirsh': amountNewSypQirsh,
      'currencyEra': currencyEra.code,
      'categoryId': categoryId,
      'frequency': frequency.code,
      'dueDay': dueDay,
      if (frequency != ObligationFrequency.monthly && anchorDateUtc != null)
        'anchorDateUtc': anchorDateUtc.toUtc().toIso8601String(),
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      'createdAtUtc': nowUtc.toIso8601String(),
      'archived': false,
      'lastPaidDateUtc': null,
    };

    final event = await eventStore.append(
      eventType: LedgerEventTypes.recurringObligationCreated,
      payload: payload,
      idempotencyKey: key,
      occurredAtUtc: nowUtc,
    );

    return (event.payload['obligationId'] as String?) ?? id;
  }

  @override
  Future<void> updateObligation({
    required String obligationId,
    required String title,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? categoryId,
    ObligationFrequency frequency = ObligationFrequency.monthly,
    int dueDay = 1,
    DateTime? anchorDateUtc,
    String? notes,
    DateTime? lastPaidDateUtc,
    bool clearLastPaidDate = false,
    String? idempotencyKey,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('عنوان الالتزام المالي لا يمكن أن يكون فارغاً');
    }
    if (amountNewSypQirsh <= 0 ||
        amountNewSypQirsh > MoneyAmount.maxSafeQirsh) {
      throw ArgumentError('مبلغ الالتزام خارج النطاق المدعوم');
    }
    if (dueDay < 1 || dueDay > 31) {
      throw ArgumentError('يوم الاستحقاق خارج النطاق المدعوم');
    }

    final key = idempotencyKey ?? 'req:oblg_upd:$obligationId:${_uuid.v4()}';
    final nowUtc = DateTime.now().toUtc();

    final payload = {
      'obligationId': obligationId,
      'title': cleanTitle,
      'amountNewSypQirsh': amountNewSypQirsh,
      'currencyEra': currencyEra.code,
      'categoryId': categoryId,
      'frequency': frequency.code,
      'dueDay': dueDay,
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      'createdAtUtc': nowUtc.toIso8601String(),
      'archived': false,
      'lastPaidDateUtc': clearLastPaidDate
          ? null
          : lastPaidDateUtc?.toUtc().toIso8601String(),
    };

    await eventStore.append(
      eventType: LedgerEventTypes.recurringObligationUpdated,
      payload: payload,
      idempotencyKey: key,
      occurredAtUtc: nowUtc,
      validate: (events) {
        final current = LedgerProjection.project(
          events,
        ).recurringObligations[obligationId];
        if (current == null || current.archived) {
          throw StateError('الالتزام غير متاح للتعديل');
        }
        if (frequency != ObligationFrequency.monthly) {
          final anchor =
              anchorDateUtc ??
              (current.frequency == frequency ? current.anchorDateUtc : null);
          if (anchor == null && current.frequency != frequency) {
            throw ArgumentError('اختر تاريخ الاستحقاق لهذه الدورية');
          }
          if (anchor != null) {
            payload['anchorDateUtc'] = anchor.toUtc().toIso8601String();
          }
        }
        payload['createdAtUtc'] = current.createdAtUtc.toIso8601String();
        if (!clearLastPaidDate && lastPaidDateUtc == null) {
          payload['lastPaidDateUtc'] = current.lastPaidDateUtc
              ?.toIso8601String();
        }
      },
    );
  }

  @override
  Future<void> markObligationPaid({
    required String obligationId,
    required DateTime paidDateUtc,
    String? idempotencyKey,
    String? requiredExpenseId,
  }) async {
    final key =
        idempotencyKey ??
        'req:oblg_paid:$obligationId:${paidDateUtc.year}:${paidDateUtc.month}';

    final updatedPayload = <String, dynamic>{};
    await eventStore.append(
      eventType: LedgerEventTypes.recurringObligationUpdated,
      payload: updatedPayload,
      idempotencyKey: key,
      occurredAtUtc: DateTime.now().toUtc(),
      validate: (events) {
        final ledger = LedgerProjection.project(events);
        final current = ledger.recurringObligations[obligationId];
        if (current == null || current.archived) {
          throw StateError('الالتزام غير متاح لتعليم الدفع');
        }
        final schedule = ObligationSchedule(current);
        if (schedule.needsReview) {
          throw StateError('راجع موعد الاستحقاق قبل تعليم الدفع');
        }
        if (requiredExpenseId != null) {
          final expense = ledger.transactions[requiredExpenseId];
          final expenseKey = key.replaceFirst(RegExp(r':mark$'), ':tx');
          if (expense == null ||
              expense.isDeleted ||
              expense.type != TransactionType.expense ||
              expense.occurredAtUtc != paidDateUtc ||
              !events.any(
                (event) =>
                    event.eventType == LedgerEventTypes.transactionRecorded &&
                    event.idempotencyKey == expenseKey &&
                    event.payload['transactionId'] == requiredExpenseId &&
                    event.payload['occurredAtUtc'] ==
                        paidDateUtc.toUtc().toIso8601String(),
              )) {
            throw StateError('مصروف الالتزام غير متاح');
          }
        } else {
          final expenseKey =
              'obligation-pay:$obligationId:${schedule.periodKey(paidDateUtc)}:tx';
          if (events.any((event) => event.idempotencyKey == expenseKey)) {
            throw StateError('أكمل تعليم المصروف المحفوظ من «سجّل الدفع».');
          }
        }
        // Start from the latest obligation while the write is serialized.
        final latest = events.lastWhere(
          (event) =>
              (event.eventType == LedgerEventTypes.recurringObligationCreated ||
                  event.eventType ==
                      LedgerEventTypes.recurringObligationUpdated) &&
              event.payload['obligationId'] == obligationId,
        );
        updatedPayload.addAll(latest.payload);
        final previous = current.lastPaidDateUtc;
        if (previous == null || paidDateUtc.isAfter(previous)) {
          updatedPayload['lastPaidDateUtc'] = paidDateUtc
              .toUtc()
              .toIso8601String();
        }
      },
    );
  }

  @override
  Future<void> archiveObligation(
    String obligationId, {
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? 'req:oblg_arch:$obligationId';

    await eventStore.append(
      eventType: LedgerEventTypes.recurringObligationArchived,
      payload: {'obligationId': obligationId},
      idempotencyKey: key,
    );
  }
}

final obligationsRepositoryProvider = Provider<ObligationsRepository>((ref) {
  final store = ref.watch(localEventStoreProvider);
  return EventSourcedObligationsRepository(store);
});
