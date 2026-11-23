import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/obligations/domain/obligation_schedule.dart';
import 'package:masroofi_ai/features/obligations/domain/recurring_obligation.dart';

void main() {
  ObligationSchedule schedule(
    ObligationFrequency frequency, {
    int dueDay = 1,
    DateTime? anchor,
    DateTime? created,
  }) {
    return ObligationSchedule(
      RecurringObligation(
        id: 'fixture',
        title: 'التزام اختبار',
        amountNewSypQirsh: 12300,
        createdAtUtc: (created ?? DateTime(2024, 2, 29)).toUtc(),
        frequency: frequency,
        dueDay: dueDay,
        anchorDateUtc: anchor,
      ),
    );
  }

  test('monthly due day clamps to the end of leap and regular months', () {
    final monthly = schedule(ObligationFrequency.monthly, dueDay: 31);
    final examples = [
      (DateTime(2024, 2, 1), DateTime(2024, 2, 29)),
      (DateTime(2025, 2, 1), DateTime(2025, 2, 28)),
      (DateTime(2026, 4, 1), DateTime(2026, 4, 30)),
      (DateTime(2027, 1, 1), DateTime(2027, 1, 31)),
    ];
    for (final (now, expected) in examples) {
      expect(monthly.dueDateFor(monthly.currentPeriod(now)), expected);
    }
  });

  test('weekly recurrence keeps the selected weekday across New Year', () {
    final weekly = schedule(
      ObligationFrequency.weekly,
      anchor: DateTime.utc(2026, 12, 4),
    );
    final newYear = DateTime(2027, 1, 1, 12);
    final period = weekly.currentPeriod(newYear);
    expect(period.start, DateTime(2026, 12, 28));
    expect(period.end, DateTime(2027, 1, 4));
    expect(weekly.periodKey(newYear), '2026-12-28');
    expect(weekly.dueDateFor(period), DateTime(2027, 1, 1));
    expect(
      weekly.status(newYear, DateTime(2026, 12, 30).toUtc()),
      ObligationStatus.paid,
    );
    expect(
      weekly.status(newYear, DateTime(2026, 12, 27, 23, 59).toUtc()),
      ObligationStatus.due,
    );
  });

  test('yearly February 29 remains February 29 in leap years', () {
    final yearly = schedule(
      ObligationFrequency.yearly,
      anchor: DateTime.utc(2024, 2, 29),
    );
    expect(
      yearly.dueDateFor(yearly.currentPeriod(DateTime(2026))),
      DateTime(2026, 2, 28),
    );
    expect(
      yearly.dueDateFor(yearly.currentPeriod(DateTime(2028))),
      DateTime(2028, 2, 29),
    );
    expect(yearly.needsReview, isFalse);
  });

  test(
    'legacy anchors are provisional and preserve their original payload',
    () {
      final legacy = schedule(
        ObligationFrequency.yearly,
        created: DateTime(2024, 2, 29, 12),
        dueDay: 3,
      );
      final payload = legacy.obligation.toPayload();
      expect(payload.containsKey('anchorDateUtc'), isFalse);
      final reread = ObligationSchedule(
        RecurringObligation.fromPayload(payload),
      );
      expect(reread.needsReview, isTrue);
      expect(
        reread.dueDateFor(reread.currentPeriod(DateTime(2026))),
        DateTime(2026, 2, 28),
      );
      expect(reread.obligation.dueDay, 3);
      expect(reread.obligation.toPayload(), payload);
    },
  );

  test('statuses distinguish early and late payment from other cycles', () {
    final monthly = schedule(ObligationFrequency.monthly, dueDay: 15);
    final cases = [
      (10, null, ObligationStatus.upcoming),
      (12, null, ObligationStatus.dueSoon),
      (15, null, ObligationStatus.due),
      (16, null, ObligationStatus.overdue),
      (12, DateTime(2026, 6, 10).toUtc(), ObligationStatus.paid),
      (16, DateTime(2026, 6, 16).toUtc(), ObligationStatus.paid),
      (16, DateTime(2026, 5, 16).toUtc(), ObligationStatus.overdue),
      (16, DateTime(2026, 6, 17).toUtc(), ObligationStatus.overdue),
    ];
    for (final (day, paidAt, status) in cases) {
      expect(monthly.status(DateTime(2026, 6, day, 12), paidAt), status);
    }
  });
}
