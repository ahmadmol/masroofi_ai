import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:path/path.dart' as p;

void main() {
  test('golden ledger: accounting example and transaction history', () async {
    await _checkLedger(
      'composite-2026-06',
      months: [6],
      checkpoints: [4, 5, 6, 7, 8, 9, 10, 11],
    );
  });

  test('golden ledger: legacy fields and month boundaries', () async {
    await _checkLedger('legacy-month-boundaries', months: [1, 2, 3]);
  });
}

Future<void> _checkLedger(
  String name, {
  required List<int> months,
  List<int> checkpoints = const [],
}) async {
  final fixture = Directory(p.join('test', 'fixtures', 'golden_ledgers', name));
  final temp = await Directory.systemTemp.createTemp('masroofi-golden-');
  final store = LocalEventStore(temp);
  addTearDown(() async {
    await store.dispose();
    await temp.delete(recursive: true);
  });

  const filename = 'segment-000001.jsonl';
  final source = File(p.join(fixture.path, filename));
  final segment = await source.copy(p.join(temp.path, filename));
  final original = await segment.readAsBytes();
  final events = await store.readAll();
  expect(events, hasLength((await source.readAsLines()).length));
  expect(await segment.readAsBytes(), original);

  final model = LedgerProjection.project(events);
  var incremental = LedgerProjection.project(const []);
  for (var index = 0; index < events.length; index++) {
    final event = events[index];
    incremental = LedgerProjection.apply(incremental, event);
    final replay = LedgerProjection.project(events.sublist(0, index + 1));
    expect(
      incremental.hasSameContent(replay),
      isTrue,
      reason: 'Event ${event.sequence}',
    );
  }
  expect(incremental.hasSameContent(model), isTrue);
  final actual = {
    'eventCount': events.length,
    'primaryAccountId': model.primaryAccount?.id,
    'totals': _totals(model),
    'accounts': {
      for (final account in model.accounts.values)
        account.id: {
          'type': account.type.code,
          'openingBalance': account.openingBalanceQirsh,
          'balance': model.getAccountBalanceQirsh(account.id),
          'movement': model.getAccountNetMovementQirsh(account.id),
        },
    },
    'transactions': {
      for (final tx in model.transactions.values)
        tx.id: {
          'type': tx.type.code,
          'amount': tx.amountNewSypQirsh,
          'account': tx.accountId,
          'destination': tx.toAccountId,
          'category': tx.categoryId,
          'revision': tx.revision,
          'deleted': tx.isDeleted,
          'source': tx.source.code,
          'era': tx.enteredCurrencyEra.code,
          'originalAmount': tx.spokenOrEnteredAmount,
          'conversionRule': tx.conversionRuleVersion,
        },
    },
    'debts': {
      for (final debt in model.debts.values)
        debt.id: {
          'type': debt.type.code,
          'account': debt.accountId,
          'status': debt.status.code,
          'outstanding': debt.remainingAmountNewSypQirsh,
          'payments': {
            for (final payment in debt.payments)
              payment.paymentId: {
                'account': payment.accountId,
                'amount': payment.amountNewSypQirsh,
              },
          },
        },
    },
    'categories': {
      for (final category in model.categories.values.where((c) => !c.isBuiltIn))
        category.id: {
          'name': category.name,
          'archived': category.archived,
          'selectable': model
              .getActiveCategories(category.kind)
              .any((active) => active.id == category.id),
        },
    },
    'budgetsByMonth': {
      for (final month in months)
        '2026-${month.toString().padLeft(2, '0')}': _budgets(model, month),
    },
    'reportsByMonth': {
      for (final month in months)
        '2026-${month.toString().padLeft(2, '0')}': _report(model, month),
    },
    'obligations': {
      for (final obligation in model.activeObligations)
        obligation.id: {
          'frequency': obligation.frequency.code,
          'amount': obligation.amountNewSypQirsh,
          'dueDay': obligation.dueDay,
          'paidByMonth': [
            for (final month in months) obligation.isPaidForCycle(2026, month),
          ],
        },
    },
    'checkpoints': {
      for (final sequence in checkpoints)
        '$sequence': _checkpoint(
          LedgerProjection.project(events.take(sequence).toList()),
          months.single,
        ),
    },
  };

  final expected = File(p.join(fixture.path, 'expected.json'));
  expect(actual, jsonDecode(await expected.readAsString()));
}

Map<String, int?> _totals(LedgerReadModel model) => {
  'cashBalance': model.getTotalKnownBalanceQirsh(),
  'netWealth': model.getTotalNetWealthQirsh(),
  'income': model.totalIncomeQirsh,
  'expenses': model.totalExpensesQirsh,
  'receivables': model.getTotalReceivablesRemainingQirsh(),
  'payables': model.getTotalPayablesRemainingQirsh(),
};

Map<String, Object?> _checkpoint(LedgerReadModel model, int month) => {
  'balances': {
    for (final id in model.accounts.keys) id: model.getAccountBalanceQirsh(id),
  },
  'totals': _totals(model),
  'budget': _budgets(model, month),
};

Map<String, Object?> _budgets(LedgerReadModel model, int month) => {
  for (final categoryId
      in model.budgets.values.map((b) => b.categoryId).toSet())
    categoryId: switch (model.getBudgetProgress(categoryId, 2026, month)) {
      final progress? => {
        'limit': progress.budgetLimitQirsh,
        'spent': progress.spentAmountNewSypQirsh,
        'remaining': progress.remainingAmountQirsh,
        'nearLimit': progress.isNearLimit,
        'exceeded': progress.isExceeded,
      },
      null => null,
    },
};

Map<String, Object?> _report(LedgerReadModel model, int month) {
  final start = DateTime.utc(2026, month);
  final end = DateTime.utc(2026, month + 1);
  final summary = model.summarizeCashFlow(start, end);
  return {
    'income': summary.incomeQirsh,
    'expenses': summary.expenseQirsh,
    'net': model.getNetMovementInWindowQirsh(start, end),
    'movementCount': summary.movementCount,
    'expensesByCategory': {
      for (final entry in summary.expensesByCategory.entries)
        entry.key ?? '<unassigned>': entry.value,
    },
  };
}
