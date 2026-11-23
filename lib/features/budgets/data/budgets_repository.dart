import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/idempotency_keys.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';

abstract class BudgetsRepository {
  Future<String> setBudget({
    required String categoryId,
    required int amountNewSypQirsh,
    required int year,
    required int month,
    String? budgetId,
    String? idempotencyKey,
  });

  Future<void> archiveBudget(String budgetId, {String? idempotencyKey});
}

class EventSourcedBudgetsRepository implements BudgetsRepository {
  const EventSourcedBudgetsRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();

  @override
  Future<String> setBudget({
    required String categoryId,
    required int amountNewSypQirsh,
    required int year,
    required int month,
    String? budgetId,
    String? idempotencyKey,
  }) async {
    if (amountNewSypQirsh <= 0 ||
        amountNewSypQirsh > MoneyAmount.maxSafeQirsh) {
      throw ArgumentError('حد الميزانية خارج النطاق المدعوم');
    }
    if (month < 1 || month > 12) {
      throw ArgumentError('الشهر غير صالح ($month)');
    }

    final id = budgetId ?? 'budg_${_uuid.v4()}';
    final key =
        idempotencyKey ??
        (budgetId == null
            ? IdempotencyKeys.budget(budgetId: id, year: year, month: month)
            : 'req:budget_upd:$id:${_uuid.v4()}');
    final nowUtc = DateTime.now().toUtc();

    final payload = {
      'budgetId': id,
      'categoryId': categoryId,
      'amountNewSypQirsh': amountNewSypQirsh,
      'year': year,
      'month': month,
      'createdAtUtc': nowUtc.toIso8601String(),
      'archived': false,
    };

    final event = await eventStore.append(
      eventType: budgetId != null
          ? LedgerEventTypes.budgetUpdated
          : LedgerEventTypes.budgetCreated,
      payload: payload,
      idempotencyKey: key,
      occurredAtUtc: nowUtc,
      validate: (events) {
        final budgets = LedgerProjection.project(events).budgets;
        final previous = budgets[id];
        if (budgetId != null && (previous == null || previous.archived)) {
          throw StateError('الميزانية غير متاحة للتعديل');
        }
        if ((previous?.categoryId != categoryId ||
                previous?.year != year ||
                previous?.month != month) &&
            budgets.values.any(
              (budget) =>
                  !budget.archived &&
                  budget.categoryId == categoryId &&
                  budget.year == year &&
                  budget.month == month,
            )) {
          throw const DuplicateMonthlyBudgetException();
        }
        if (previous != null) {
          payload['createdAtUtc'] = previous.createdAtUtc.toIso8601String();
        }
      },
    );

    return (event.payload['budgetId'] as String?) ?? id;
  }

  @override
  Future<void> archiveBudget(String budgetId, {String? idempotencyKey}) async {
    final key = idempotencyKey ?? 'req:budget_arch:$budgetId';

    await eventStore.append(
      eventType: LedgerEventTypes.budgetArchived,
      payload: {'budgetId': budgetId},
      idempotencyKey: key,
    );
  }
}

class DuplicateMonthlyBudgetException implements Exception {
  const DuplicateMonthlyBudgetException();
}

final budgetsRepositoryProvider = Provider<BudgetsRepository>((ref) {
  final store = ref.watch(localEventStoreProvider);
  return EventSourcedBudgetsRepository(store);
});
