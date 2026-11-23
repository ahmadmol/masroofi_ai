import 'recurring_obligation.dart';

enum ObligationStatus { upcoming, dueSoon, due, overdue, paid }

typedef ObligationPeriod = ({DateTime start, DateTime end});

class ObligationSchedule {
  const ObligationSchedule(this.obligation);

  final RecurringObligation obligation;

  bool get needsReview =>
      obligation.frequency != ObligationFrequency.monthly &&
      obligation.anchorDateUtc == null;

  ObligationPeriod currentPeriod(DateTime now) {
    final local = now.toLocal();
    final year = local.year;
    final month = local.month;
    return switch (obligation.frequency) {
      ObligationFrequency.monthly => (
        start: DateTime(year, month),
        end: DateTime(year, month + 1),
      ),
      ObligationFrequency.weekly => (
        start: DateTime(year, month, local.day - local.weekday + 1),
        end: DateTime(year, month, local.day - local.weekday + 8),
      ),
      ObligationFrequency.yearly => (
        start: DateTime(year),
        end: DateTime(year + 1),
      ),
    };
  }

  String periodKey(DateTime now) {
    final start = currentPeriod(now).start;
    return '${start.year}-${start.month.toString().padLeft(2, '0')}'
        '-${start.day.toString().padLeft(2, '0')}';
  }

  DateTime dueDateFor(ObligationPeriod period) {
    final start = period.start;
    final anchor =
        obligation.anchorDateUtc?.toUtc() ?? obligation.createdAtUtc.toLocal();
    return switch (obligation.frequency) {
      ObligationFrequency.monthly => _clampDay(
        start.year,
        start.month,
        obligation.dueDay,
      ),
      ObligationFrequency.weekly => DateTime(
        start.year,
        start.month,
        start.day + anchor.weekday - 1,
      ),
      ObligationFrequency.yearly => _clampDay(
        start.year,
        anchor.month,
        anchor.day,
      ),
    };
  }

  ObligationStatus status(DateTime now, DateTime? lastPaidDateUtc) {
    final period = currentPeriod(now);
    if (lastPaidDateUtc != null &&
        !lastPaidDateUtc.isAfter(now) &&
        !lastPaidDateUtc.isBefore(period.start) &&
        lastPaidDateUtc.isBefore(period.end)) {
      return ObligationStatus.paid;
    }
    final today = now.toLocal();
    final due = dueDateFor(period);
    // Compare calendar days independently of daylight-saving offsets.
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (days < 0) return ObligationStatus.overdue;
    if (days == 0) return ObligationStatus.due;
    if (days <= 3) return ObligationStatus.dueSoon;
    return ObligationStatus.upcoming;
  }

  static DateTime _clampDay(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, lastDay));
  }
}
