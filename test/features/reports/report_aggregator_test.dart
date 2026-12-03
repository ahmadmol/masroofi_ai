import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/features/reports/domain/report_aggregator.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

FinancialTransaction _tx(
  String id,
  DateTime local,
  int qirsh, {
  TransactionType type = TransactionType.expense,
  String? categoryId,
  bool deleted = false,
}) {
  return FinancialTransaction(
    id: id,
    revision: 1,
    type: type,
    amountNewSypQirsh: qirsh,
    accountId: 'cash',
    toAccountId: type == TransactionType.transfer ? 'bank' : null,
    categoryId: type == TransactionType.transfer ? null : categoryId,
    occurredAtUtc: local.toUtc(),
    createdAtUtc: local.toUtc(),
    isDeleted: deleted,
  );
}

void main() {
  // الأربعاء 2 كانون الأول 2026.
  final now = DateTime(2026, 12, 2, 15);

  group('ReportAggregator.rangeFor', () {
    test('day range spans local midnight to midnight', () {
      final r = ReportAggregator.rangeFor(ReportPeriod.day, now);
      expect(r.start, DateTime(2026, 12, 2));
      expect(r.end, DateTime(2026, 12, 3));
      expect(r.dayCount, 1);
    });

    test('week range honours week start day', () {
      final sat = ReportAggregator.rangeFor(
        ReportPeriod.week,
        now,
        weekStartsOn: DateTime.saturday,
      );
      expect(sat.start, DateTime(2026, 11, 28));
      expect(sat.end, DateTime(2026, 12, 5));
      expect(sat.dayCount, 7);

      final mon = ReportAggregator.rangeFor(
        ReportPeriod.week,
        now,
        weekStartsOn: DateTime.monday,
      );
      expect(mon.start, DateTime(2026, 11, 30));
      expect(mon.start.weekday, DateTime.monday);
    });

    test('month range covers the whole calendar month', () {
      final r = ReportAggregator.rangeFor(ReportPeriod.month, now);
      expect(r.start, DateTime(2026, 12, 1));
      expect(r.end, DateTime(2027, 1, 1));
      expect(r.dayCount, 31);
    });

    test('navigation never goes into future periods', () {
      expect(ReportAggregator.canGoNext(ReportPeriod.day, now, now), isFalse);
      expect(
        ReportAggregator.canGoNext(
          ReportPeriod.day,
          DateTime(2026, 12, 1),
          now,
        ),
        isTrue,
      );
      expect(ReportAggregator.canGoNext(ReportPeriod.month, now, now), isFalse);
      final lastMonth = ReportAggregator.shiftAnchor(
        ReportPeriod.month,
        DateTime(2026, 12, 31),
        -1,
      );
      expect(lastMonth, DateTime(2026, 11, 1));
      expect(
        ReportAggregator.canGoNext(ReportPeriod.month, lastMonth, now),
        isTrue,
      );
    });
  });

  group('ReportAggregator.aggregate', () {
    final txs = [
      _tx('today_food', DateTime(2026, 12, 2, 9), 10000, categoryId: 'food'),
      _tx('today_bus', DateTime(2026, 12, 2, 18), 2500, categoryId: 'bus'),
      _tx(
        'today_salary',
        DateTime(2026, 12, 2, 10),
        500000,
        type: TransactionType.income,
        categoryId: 'salary',
      ),
      _tx(
        'today_transfer',
        DateTime(2026, 12, 2, 11),
        999999,
        type: TransactionType.transfer,
      ),
      _tx('monday_food', DateTime(2026, 11, 30, 12), 20000, categoryId: 'food'),
      _tx('deleted', DateTime(2026, 12, 2, 12), 77777, deleted: true),
      _tx('prev_week', DateTime(2026, 11, 24, 12), 40000, categoryId: 'food'),
      _tx('october', DateTime(2026, 10, 15, 12), 80000, categoryId: 'food'),
      _tx('nov_1', DateTime(2026, 11, 1, 12), 6000, categoryId: 'food'),
    ];

    test('day aggregation sums expenses, income and buckets', () {
      final r = ReportAggregator.aggregate(
        transactions: txs,
        period: ReportPeriod.day,
        anchor: now,
        now: now,
      );
      expect(r.expenseQirsh, 12500);
      expect(r.incomeQirsh, 500000);
      expect(r.netQirsh, 487500);
      expect(r.transactionCount, 3);
      expect(r.transferCount, 1);
      // كل الحركات (بما فيها التحويل) تظهر في قائمة اليوم، والمحذوفة لا.
      expect(r.transactions.map((t) => t.id), [
        'today_bus',
        'today_transfer',
        'today_salary',
        'today_food',
      ]);
      expect(r.days.single.transactionCount, 4);
      expect(r.categories.first.categoryId, 'food');
      expect(r.categories.first.share, closeTo(0.8, 1e-9));
      expect(r.largestExpenseQirsh, 10000);
      expect(r.averageDailyExpenseQirsh, 12500);
    });

    test('transfers are excluded from income and expense totals', () {
      final onlyTransfer = [
        _tx(
          't',
          DateTime(2026, 12, 2, 8),
          123456,
          type: TransactionType.transfer,
        ),
      ];
      final r = ReportAggregator.aggregate(
        transactions: onlyTransfer,
        period: ReportPeriod.month,
        anchor: now,
        now: now,
      );
      expect(r.expenseQirsh, 0);
      expect(r.incomeQirsh, 0);
      expect(r.transactionCount, 0);
      expect(r.transferCount, 1);
      expect(r.categories, isEmpty);
      expect(r.isEmpty, isFalse);
    });

    test('week aggregation produces 7 day buckets and a fair comparison', () {
      final r = ReportAggregator.aggregate(
        transactions: txs,
        period: ReportPeriod.week,
        anchor: now,
        now: now,
        weekStartsOn: DateTime.monday,
      );
      expect(r.days, hasLength(7));
      expect(r.expenseQirsh, 32500);
      expect(r.days[0].expenseQirsh, 20000); // الاثنين 30 تشرين الثاني
      expect(r.days[2].expenseQirsh, 12500); // الأربعاء 2 كانون الأول
      expect(r.days[2].incomeQirsh, 500000);
      expect(r.days[1].hasTransactions, isFalse);
      // الأسبوع جارٍ: 3 أيام منقضية، والمقارنة مع أول 3 أيام من الأسبوع السابق.
      expect(r.elapsedDays, 3);
      expect(r.comparisonRange.start, DateTime(2026, 11, 23));
      expect(r.comparisonRange.end, DateTime(2026, 11, 26));
      expect(r.previousExpenseQirsh, 40000);
      expect(r.expenseDeltaPercent, closeTo(-18.75, 1e-9));
      expect(r.averageDailyExpenseQirsh, (32500 / 3).round());
    });

    test('month aggregation and previous month delta', () {
      final r = ReportAggregator.aggregate(
        transactions: txs,
        period: ReportPeriod.month,
        anchor: now,
        now: now,
      );
      expect(r.days, hasLength(31));
      expect(r.expenseQirsh, 12500);
      expect(r.incomeQirsh, 500000);
      expect(r.elapsedDays, 2);
      // المقارنة مع 1–2 تشرين الثاني فقط.
      expect(r.previousExpenseQirsh, 6000);
      expect(r.expenseDeltaPercent, closeTo(108.333, 1e-3));

      final nov = ReportAggregator.aggregate(
        transactions: txs,
        period: ReportPeriod.month,
        anchor: DateTime(2026, 11, 10),
        now: now,
      );
      expect(nov.expenseQirsh, 66000);
      expect(nov.elapsedDays, 30);
      expect(nov.comparisonRange.start, DateTime(2026, 10, 1));
      expect(nov.comparisonRange.end, DateTime(2026, 11, 1));
      expect(nov.previousExpenseQirsh, 80000);
    });

    test('no comparison base yields null delta', () {
      final r = ReportAggregator.aggregate(
        transactions: const [],
        period: ReportPeriod.week,
        anchor: now,
        now: now,
      );
      expect(r.isEmpty, isTrue);
      expect(r.expenseDeltaPercent, isNull);
      expect(r.averageDailyExpenseQirsh, 0);
    });
  });

  group('ArabicDates', () {
    test('formats Syrian month names and ranges', () {
      expect(
        ArabicDates.fullDay(DateTime(2026, 12, 1)),
        'الثلاثاء 1 كانون الأول',
      );
      expect(
        ArabicDates.weekRange(
          ReportRange(DateTime(2026, 11, 30), DateTime(2026, 12, 7)),
        ),
        '30 تشرين الثاني – 6 كانون الأول',
      );
      expect(
        ArabicDates.weekRange(
          ReportRange(DateTime(2026, 12, 7), DateTime(2026, 12, 14)),
        ),
        '7 – 13 كانون الأول',
      );
      expect(ArabicDates.monthYear(DateTime(2026, 12)), 'كانون الأول 2026');
      expect(ArabicDates.time(DateTime(2026, 1, 1, 15, 5)), '3:05 م');
    });

    test('compact amounts', () {
      expect(compactAmount(85000, CurrencyEra.newEra), '850');
      expect(compactAmount(1250000, CurrencyEra.newEra), '12.5k');
      expect(compactAmount(1240000, CurrencyEra.oldEra), '1.2M');
    });
  });
}
