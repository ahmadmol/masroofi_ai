/// تنسيق تواريخ السجل بأسماء الأشهر السورية (دون الاعتماد على بيانات intl المحلية).
class HistoryDates {
  const HistoryDates._();

  static const months = [
    'كانون الثاني',
    'شباط',
    'آذار',
    'نيسان',
    'أيار',
    'حزيران',
    'تموز',
    'آب',
    'أيلول',
    'تشرين الأول',
    'تشرين الثاني',
    'كانون الأول',
  ];

  /// DateTime.weekday: الاثنين = 1 … الأحد = 7.
  static const weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String weekday(DateTime d) => weekdays[d.weekday - 1];

  static String month(DateTime d) => months[d.month - 1];

  /// «2 كانون الأول» مع السنة إن اختلفت عن [now].
  static String shortDate(DateTime d, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final base = '${d.day} ${month(d)}';
    return d.year == ref.year ? base : '$base ${d.year}';
  }

  /// «اليوم» · «مبارح» · «الثلاثاء 2 كانون الأول».
  static String dayLabel(DateTime day, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    if (sameDay(day, ref)) return 'اليوم';
    if (sameDay(day, ref.subtract(const Duration(days: 1)))) return 'مبارح';
    return '${weekday(day)} ${shortDate(day, now: ref)}';
  }

  /// «الثلاثاء 2 كانون الأول 2026».
  static String fullDate(DateTime d) =>
      '${weekday(d)} ${d.day} ${month(d)} ${d.year}';

  /// «9:05 م».
  static String time(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour12:$minute ${d.hour < 12 ? 'ص' : 'م'}';
  }
}
