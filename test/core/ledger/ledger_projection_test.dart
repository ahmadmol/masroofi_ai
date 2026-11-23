import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/event_envelope.dart';

void main() {
  group('LedgerProjection & LedgerReadModel — الحسابات المالية الدقيقة والسيناريوهات الإلزامية', () {
    test('سيناريو 1: رصيد افتتاحي 80,000 جديدة + مصروف 20,000 + مصروف 10,000 + دخل 50,000 = 100,000 جديدة', () {
      final now = DateTime.utc(2026, 11, 15, 10, 0);

      final events = [
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-acc-1',
          sequence: 1,
          eventType: LedgerEventTypes.accountCreated,
          occurredAtUtc: now,
          payload: {
            'accountId': 'acc_cash',
            'name': 'نقدي',
            'type': 'cash',
            'openingBalanceQirsh': 8000000,
            'isPrimary': true,
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-tx-1',
          sequence: 2,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now.add(const Duration(hours: 1)),
          payload: {
            'transactionId': 'tx-1',
            'type': 'expense',
            'amountNewSypQirsh': 2000000,
            'accountId': 'acc_cash',
            'categoryId': 'cat_transport',
            'occurredAtUtc': now.add(const Duration(hours: 1)).toIso8601String(),
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-tx-2',
          sequence: 3,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now.add(const Duration(hours: 2)),
          payload: {
            'transactionId': 'tx-2',
            'type': 'expense',
            'amountNewSypQirsh': 1000000,
            'accountId': 'acc_cash',
            'categoryId': 'cat_food',
            'occurredAtUtc': now.add(const Duration(hours: 2)).toIso8601String(),
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-tx-3',
          sequence: 4,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now.add(const Duration(hours: 3)),
          payload: {
            'transactionId': 'tx-3',
            'type': 'income',
            'amountNewSypQirsh': 5000000,
            'accountId': 'acc_cash',
            'categoryId': 'cat_salary',
            'occurredAtUtc': now.add(const Duration(hours: 3)).toIso8601String(),
          },
        ),
      ];

      final model = LedgerProjection.project(events);

      final balance = model.getAccountBalanceQirsh('acc_cash');
      expect(balance, equals(10000000));
      expect(model.getTotalKnownBalanceQirsh(), equals(10000000));

      final windowStart = now.subtract(const Duration(days: 1));
      final windowEnd = now.add(const Duration(days: 1));
      final totalExpenses = model.getExpensesInWindowQirsh(windowStart, windowEnd);
      expect(totalExpenses, equals(3000000));

      final totalIncome = model.getIncomeInWindowQirsh(windowStart, windowEnd);
      expect(totalIncome, equals(5000000));

      final netMovement = model.getNetMovementInWindowQirsh(windowStart, windowEnd);
      expect(netMovement, equals(2000000));
    });

    test('سيناريو 3: التحويل الداخلي بين حسابين يوازن الأرصدة دون التأثير على إجمالي الأموال ودون احتسابه كدخل أو مصروف', () {
      final now = DateTime.utc(2026, 11, 15, 12, 0);

      final events = [
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-acc-cash',
          sequence: 1,
          eventType: LedgerEventTypes.accountCreated,
          occurredAtUtc: now,
          payload: {
            'accountId': 'acc_cash',
            'name': 'نقدي',
            'openingBalanceQirsh': 10000000,
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-acc-wallet',
          sequence: 2,
          eventType: LedgerEventTypes.accountCreated,
          occurredAtUtc: now,
          payload: {
            'accountId': 'acc_wallet',
            'name': 'محفظة',
            'openingBalanceQirsh': 1000000,
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-tx-transfer',
          sequence: 3,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now.add(const Duration(minutes: 10)),
          payload: {
            'transactionId': 'tx-transfer-1',
            'type': 'transfer',
            'amountNewSypQirsh': 2500000,
            'accountId': 'acc_cash',
            'toAccountId': 'acc_wallet',
            'occurredAtUtc': now.add(const Duration(minutes: 10)).toIso8601String(),
          },
        ),
      ];

      final model = LedgerProjection.project(events);

      expect(model.getAccountBalanceQirsh('acc_cash'), equals(7500000));
      expect(model.getAccountBalanceQirsh('acc_wallet'), equals(3500000));
      expect(model.getTotalKnownBalanceQirsh(), equals(11000000));

      final start = now.subtract(const Duration(days: 1));
      final end = now.add(const Duration(days: 1));
      expect(model.getExpensesInWindowQirsh(start, end), equals(0));
      expect(model.getIncomeInWindowQirsh(start, end), equals(0));
      expect(model.getNetMovementInWindowQirsh(start, end), equals(0));
    });

    test('سيناريو 4: تعديل الحركة، الحذف المنطقي، والتراجع (Undo) يعيد الحالة بدقة متناهية', () {
      final now = DateTime.utc(2026, 11, 15, 12, 0);

      final events = [
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-1',
          sequence: 1,
          eventType: LedgerEventTypes.accountCreated,
          occurredAtUtc: now,
          payload: {'accountId': 'acc_1', 'name': 'نقدي', 'openingBalanceQirsh': 1000000},
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-2',
          sequence: 2,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now,
          payload: {
            'transactionId': 'tx-mod',
            'type': 'expense',
            'amountNewSypQirsh': 500000,
            'accountId': 'acc_1',
            'occurredAtUtc': now.toIso8601String(),
          },
        ),
      ];

      var model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh('acc_1'), equals(500000));

      events.add(
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-3',
          sequence: 3,
          eventType: LedgerEventTypes.transactionAmended,
          occurredAtUtc: now.add(const Duration(minutes: 5)),
          payload: {
            'transactionId': 'tx-mod',
            'revision': 2,
            'type': 'expense',
            'amountNewSypQirsh': 300000,
            'accountId': 'acc_1',
            'occurredAtUtc': now.toIso8601String(),
          },
        ),
      );

      model = LedgerProjection.project(events);
      expect(model.getAccountBalanceQirsh('acc_1'), equals(700000));
      expect(model.activeTransactions.first.revision, equals(2));

      events.add(
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-4',
          sequence: 4,
          eventType: LedgerEventTypes.transactionVoided,
          occurredAtUtc: now.add(const Duration(minutes: 10)),
          payload: {'transactionId': 'tx-mod'},
        ),
      );

      model = LedgerProjection.project(events);
      expect(model.activeTransactions, isEmpty);
      expect(model.getAccountBalanceQirsh('acc_1'), equals(1000000));

      events.add(
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-5',
          sequence: 5,
          eventType: LedgerEventTypes.transactionRestored,
          occurredAtUtc: now.add(const Duration(minutes: 15)),
          payload: {'transactionId': 'tx-mod'},
        ),
      );

      model = LedgerProjection.project(events);
      expect(model.activeTransactions.length, equals(1));
      expect(model.getAccountBalanceQirsh('acc_1'), equals(700000));
    });

    test('سيناريو 5: حساب بلا رصيد افتتاحي معروف لا يخترع صفراً ولا يعطي إجمالي أموال كاذباً', () {
      final now = DateTime.utc(2026, 11, 15, 12, 0);

      final events = [
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-unknown',
          sequence: 1,
          eventType: LedgerEventTypes.accountCreated,
          occurredAtUtc: now,
          payload: {
            'accountId': 'acc_unknown',
            'name': 'حساب تجريبي',
            'openingBalanceQirsh': null,
          },
        ),
        EventEnvelope.create(
          schemaVersion: 1,
          eventId: 'ev-tx-unknown',
          sequence: 2,
          eventType: LedgerEventTypes.transactionRecorded,
          occurredAtUtc: now,
          payload: {
            'transactionId': 'tx-u1',
            'type': 'income',
            'amountNewSypQirsh': 200000,
            'accountId': 'acc_unknown',
            'occurredAtUtc': now.toIso8601String(),
          },
        ),
      ];

      final model = LedgerProjection.project(events);

      expect(model.getAccountBalanceQirsh('acc_unknown'), isNull);
      expect(model.getTotalKnownBalanceQirsh(), isNull);
      expect(model.getAccountNetMovementQirsh('acc_unknown'), equals(200000));
    });
  });
}
