import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../transactions/domain/financial_transaction.dart';

/// فترات التقارير المدعومة.
enum ReportPeriod {
  day('يومي'),
  week('أسبوعي'),
  month('شهري'),
  year('سنوي');

  const ReportPeriod(this.label);
  final String label;
}

/// نطاق زمني محلي نصف مفتوح `[start, end)` بحدود منتصف الليل.
class ReportRange {
  const ReportRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  /// عدد الأيام التقويمية في النطاق.
  int get dayCount => days.length;

  /// أيام النطاق (منتصف ليل كل يوم بالتوقيت المحلي).
  List<DateTime> get days {
    final result = <DateTime>[];
    var d = start;
    while (d.isBefore(end)) {
      result.add(d);
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return result;
  }

  bool contains(DateTime local) =>
      !local.isBefore(start) && local.isBefore(end);

  @override
  bool operator ==(Object other) =>
      other is ReportRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'ReportRange($start → $end)';
}

/// مجاميع يوم واحد.
class DayBucket {
  const DayBucket({
    required this.date,
    required this.expenseQirsh,
    required this.incomeQirsh,
    required this.transactionCount,
  });

  final DateTime date;
  final int expenseQirsh;
  final int incomeQirsh;

  /// يشمل كل الحركات بما فيها التحويلات (لتحديد قابلية فتح تفاصيل اليوم).
  final int transactionCount;

  bool get hasTransactions => transactionCount > 0;
}

/// حصة تصنيف من مصاريف الفترة.
class CategoryShare {
  const CategoryShare({
    required this.categoryId,
    required this.amountQirsh,
    required this.transactionCount,
    required this.share,
  });

  /// `null` = بدون تصنيف.
  final String? categoryId;
  final int amountQirsh;
  final int transactionCount;

  /// من 0 إلى 1.
  final double share;
}

/// تقرير فترة كامل ومحسوب مسبقاً للعرض.
class PeriodReport {
  const PeriodReport({
    required this.period,
    required this.range,
    required this.comparisonRange,
    required this.expenseQirsh,
    required this.incomeQirsh,
    required this.transactionCount,
    required this.transferCount,
    required this.elapsedDays,
    required this.previousExpenseQirsh,
    required this.days,
    required this.categories,
    required this.transactions,
    required this.largestExpenseQirsh,
  });

  final ReportPeriod period;
  final ReportRange range;

  /// الفترة السابقة المماثلة الطول المستخدمة للمقارنة.
  final ReportRange comparisonRange;

  final int expenseQirsh;
  final int incomeQirsh;

  /// حركات الدخل والمصروف فقط (التحويلات مستثناة).
  final int transactionCount;
  final int transferCount;

  /// الأيام المنقضية من الفترة حتى اليوم (للمتوسط اليومي).
  final int elapsedDays;
  final int previousExpenseQirsh;
  final List<DayBucket> days;
  final List<CategoryShare> categories;

  /// كل حركات الفترة (بما فيها التحويلات) مرتبة تنازلياً بالوقت.
  final List<FinancialTransaction> transactions;
  final int largestExpenseQirsh;

  int get netQirsh => incomeQirsh - expenseQirsh;

  bool get isEmpty => transactions.isEmpty;

  int get averageDailyExpenseQirsh =>
      elapsedDays <= 0 ? 0 : (expenseQirsh / elapsedDays).round();

  int get maxDailyExpenseQirsh =>
      days.fold(0, (m, d) => d.expenseQirsh > m ? d.expenseQirsh : m);

  /// نسبة تغير المصروف مقارنة بالفترة السابقة (null عند غياب أساس للمقارنة).
  double? get expenseDeltaPercent {
    if (previousExpenseQirsh <= 0) return null;
    return (expenseQirsh - previousExpenseQirsh) / previousExpenseQirsh * 100;
  }
}

/// دوال نقية لحساب نطاقات التقارير ومجاميعها (قابلة للاختبار دون Flutter).
class ReportAggregator {
  const ReportAggregator._();

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// النطاق الذي يحوي [anchor] للفترة المحددة.
  ///
  /// [weekStartsOn] رقم يوم بداية الأسبوع حسب [DateTime.weekday]
  /// (السبت = 6، الأحد = 7، الاثنين = 1).
  static ReportRange rangeFor(
    ReportPeriod period,
    DateTime anchor, {
    int weekStartsOn = DateTime.saturday,
  }) {
    final a = dateOnly(anchor);
    switch (period) {
      case ReportPeriod.day:
        return ReportRange(a, DateTime(a.year, a.month, a.day + 1));
      case ReportPeriod.week:
        final offset = (a.weekday - weekStartsOn) % 7;
        final start = DateTime(a.year, a.month, a.day - offset);
        return ReportRange(
          start,
          DateTime(start.year, start.month, start.day + 7),
        );
      case ReportPeriod.month:
        return ReportRange(
          DateTime(a.year, a.month),
          DateTime(a.year, a.month + 1),
        );
      case ReportPeriod.year:
        return ReportRange(DateTime(a.year), DateTime(a.year + 1));
    }
  }

  /// إزاحة المرساة بمقدار [delta] فترة (سالب = للخلف).
  static DateTime shiftAnchor(ReportPeriod period, DateTime anchor, int delta) {
    final a = dateOnly(anchor);
    switch (period) {
      case ReportPeriod.day:
        return DateTime(a.year, a.month, a.day + delta);
      case ReportPeriod.week:
        return DateTime(a.year, a.month, a.day + 7 * delta);
      case ReportPeriod.month:
        // نثبت اليوم الأول لتجنب القفز من 31 إلى الشهر التالي.
        return DateTime(a.year, a.month + delta);
      case ReportPeriod.year:
        return DateTime(a.year + delta);
    }
  }

  /// هل يمكن الانتقال للفترة التالية؟ (لا نعرض فترات مستقبلية بالكامل).
  static bool canGoNext(
    ReportPeriod period,
    DateTime anchor,
    DateTime now, {
    int weekStartsOn = DateTime.saturday,
  }) {
    final next = rangeFor(
      period,
      shiftAnchor(period, anchor, 1),
      weekStartsOn: weekStartsOn,
    );
    return !next.start.isAfter(dateOnly(now));
  }

  /// هل النطاق هو الفترة الحالية (يحتوي اليوم)؟
  static bool isCurrent(ReportRange range, DateTime now) =>
      range.contains(dateOnly(now));

  /// عدد الأيام المنقضية من النطاق حتى [now] (شاملاً اليوم).
  static int elapsedDays(ReportRange range, DateTime now) {
    final today = dateOnly(now);
    if (today.isBefore(range.start)) return 0;
    if (!today.isBefore(range.end)) return range.dayCount;
    return ReportRange(
      range.start,
      DateTime(today.year, today.month, today.day + 1),
    ).dayCount;
  }

  /// نطاق المقارنة: الفترة السابقة، مقصوصة لعدد الأيام المنقضية نفسه
  /// إن كانت الفترة الحالية جارية (مقارنة عادلة «حتى تاريخه»).
  static ReportRange comparisonRange(
    ReportPeriod period,
    ReportRange range,
    DateTime now, {
    int weekStartsOn = DateTime.saturday,
  }) {
    final previous = rangeFor(
      period,
      shiftAnchor(period, range.start, -1),
      weekStartsOn: weekStartsOn,
    );
    if (period == ReportPeriod.day || !isCurrent(range, now)) return previous;
    final elapsed = elapsedDays(range, now);
    final s = previous.start;
    final clippedEnd = DateTime(s.year, s.month, s.day + elapsed);
    return ReportRange(
      s,
      clippedEnd.isBefore(previous.end) ? clippedEnd : previous.end,
    );
  }

  /// مجموع المصاريف في نطاق (التحويلات مستثناة).
  static int expenseIn(
    Iterable<FinancialTransaction> transactions,
    ReportRange range, {
    String currencyCode = 'SYP',
  }) {
    var sum = 0;
    for (final tx in transactions) {
      if (tx.isDeleted || !tx.isExpense || tx.currencyCode != currencyCode) {
        continue;
      }
      if (range.contains(tx.occurredAtUtc.toLocal())) {
        sum += tx.amountNewSypQirsh;
      }
    }
    return sum;
  }

  /// بناء تقرير الفترة كاملاً.
  static PeriodReport aggregate({
    required Iterable<FinancialTransaction> transactions,
    required ReportPeriod period,
    required DateTime anchor,
    required DateTime now,
    int weekStartsOn = DateTime.saturday,
    String currencyCode = 'SYP',
  }) {
    final range = rangeFor(period, anchor, weekStartsOn: weekStartsOn);
    final comparison = comparisonRange(
      period,
      range,
      now,
      weekStartsOn: weekStartsOn,
    );

    final dayList = range.days;
    final dayIndex = <DateTime, int>{
      for (var i = 0; i < dayList.length; i++) dayList[i]: i,
    };
    final dayExpense = List<int>.filled(dayList.length, 0);
    final dayIncome = List<int>.filled(dayList.length, 0);
    final dayCount = List<int>.filled(dayList.length, 0);

    var expense = 0;
    var income = 0;
    var count = 0;
    var transfers = 0;
    var largest = 0;
    final catAmount = <String?, int>{};
    final catCount = <String?, int>{};
    final inRange = <FinancialTransaction>[];

    for (final tx in transactions) {
      if (tx.isDeleted || tx.currencyCode != currencyCode) continue;
      final local = tx.occurredAtUtc.toLocal();
      if (!range.contains(local)) continue;
      inRange.add(tx);
      final i = dayIndex[dateOnly(local)];
      if (i != null) dayCount[i]++;

      if (tx.isTransfer) {
        transfers++;
        continue;
      }
      count++;
      final amount = tx.amountNewSypQirsh;
      if (tx.isExpense) {
        expense += amount;
        if (amount > largest) largest = amount;
        if (i != null) dayExpense[i] += amount;
        catAmount.update(
          tx.categoryId,
          (v) => v + amount,
          ifAbsent: () => amount,
        );
        catCount.update(tx.categoryId, (v) => v + 1, ifAbsent: () => 1);
      } else if (tx.isIncome) {
        income += amount;
        if (i != null) dayIncome[i] += amount;
      }
    }

    inRange.sort((a, b) {
      final c = b.occurredAtUtc.compareTo(a.occurredAtUtc);
      if (c != 0) return c;
      final c2 = b.createdAtUtc.compareTo(a.createdAtUtc);
      return c2 != 0 ? c2 : b.id.compareTo(a.id);
    });

    final categories =
        catAmount.entries
            .map(
              (e) => CategoryShare(
                categoryId: e.key,
                amountQirsh: e.value,
                transactionCount: catCount[e.key] ?? 0,
                share: expense <= 0 ? 0 : e.value / expense,
              ),
            )
            .toList()
          ..sort((a, b) => b.amountQirsh.compareTo(a.amountQirsh));

    return PeriodReport(
      period: period,
      range: range,
      comparisonRange: comparison,
      expenseQirsh: expense,
      incomeQirsh: income,
      transactionCount: count,
      transferCount: transfers,
      elapsedDays: period == ReportPeriod.day ? 1 : elapsedDays(range, now),
      previousExpenseQirsh: expenseIn(
        transactions,
        comparison,
        currencyCode: currencyCode,
      ),
      days: [
        for (var i = 0; i < dayList.length; i++)
          DayBucket(
            date: dayList[i],
            expenseQirsh: dayExpense[i],
            incomeQirsh: dayIncome[i],
            transactionCount: dayCount[i],
          ),
      ],
      categories: categories,
      transactions: inRange,
      largestExpenseQirsh: largest,
    );
  }
}

/// تنسيقات التواريخ بالعربية (أسماء الأشهر السريانية المعتمدة في سوريا).
class ArabicDates {
  const ArabicDates._();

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

  /// مفهرسة حسب [DateTime.weekday] - 1 (الاثنين أولاً).
  static const weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const weekdaysShort = [
    'اثنين',
    'ثلاثاء',
    'أربعاء',
    'خميس',
    'جمعة',
    'سبت',
    'أحد',
  ];

  /// حرف واحد لرؤوس أعمدة التقويم.
  static const weekdaysLetter = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  static String month(int m) => months[m - 1];
  static String weekday(DateTime d) => weekdays[d.weekday - 1];
  static String weekdayShort(DateTime d) => weekdaysShort[d.weekday - 1];

  /// «الثلاثاء 2 كانون الأول» (+ السنة إن اختلفت عن [now]).
  static String fullDay(DateTime d, {DateTime? now}) {
    final base = '${weekday(d)} ${d.day} ${month(d.month)}';
    return now != null && now.year != d.year ? '$base ${d.year}' : base;
  }

  /// «30 تشرين الثاني – 6 كانون الأول» أو «1 – 7 كانون الأول».
  static String weekRange(ReportRange r, {DateTime? now}) {
    final s = r.start;
    final e = DateTime(r.end.year, r.end.month, r.end.day - 1);
    final showYear = now != null && (s.year != now.year || e.year != now.year);
    final endLabel =
        '${e.day} ${month(e.month)}${showYear ? ' ${e.year}' : ''}';
    if (s.month == e.month && s.year == e.year) return '${s.day} – $endLabel';
    final startLabel =
        '${s.day} ${month(s.month)}${showYear && s.year != e.year ? ' ${s.year}' : ''}';
    return '$startLabel – $endLabel';
  }

  /// «كانون الأول 2026».
  static String monthYear(DateTime d) => '${month(d.month)} ${d.year}';

  /// «3:45 م».
  static String time(DateTime local) {
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m ${local.hour < 12 ? 'ص' : 'م'}';
  }

  static String periodLabel(ReportPeriod p, ReportRange r, DateTime now) =>
      switch (p) {
        ReportPeriod.day => fullDay(r.start, now: now),
        ReportPeriod.week => weekRange(r, now: now),
        ReportPeriod.month => monthYear(r.start),
        ReportPeriod.year => '${r.start.year}',
      };

  /// وصف نسبي مختصر: «اليوم»، «أمس»، «هذا الأسبوع»…
  static String? relativeCaption(ReportPeriod p, ReportRange r, DateTime now) {
    final today = ReportAggregator.dateOnly(now);
    switch (p) {
      case ReportPeriod.day:
        if (r.start == today) return 'اليوم';
        if (r.start == DateTime(today.year, today.month, today.day - 1)) {
          return 'أمس';
        }
        return null;
      case ReportPeriod.week:
        if (r.contains(today)) return 'هذا الأسبوع';
        if (r.contains(DateTime(today.year, today.month, today.day - 7))) {
          return 'الأسبوع الماضي';
        }
        return null;
      case ReportPeriod.month:
        if (r.contains(today)) return 'هذا الشهر';
        if (r.contains(DateTime(today.year, today.month - 1, 1))) {
          return 'الشهر الماضي';
        }
        return null;
      case ReportPeriod.year:
        if (r.contains(today)) return 'هذه السنة';
        if (r.start.year == today.year - 1) return 'السنة الماضية';
        return null;
    }
  }
}

/// تنسيق رقمي مختصر للخلايا الضيقة (850 · 12.5k · 1.2M) وفق الحقبة.
String compactAmount(int qirsh, CurrencyEra era) {
  final amount = MoneyAmount.fromQirsh(qirsh);
  final value = era == CurrencyEra.oldEra
      ? amount.oldSypValue
      : amount.newSypWhole;
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  String trim(double v) {
    final s = v.toStringAsFixed(v >= 100 ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (abs >= 1000000000) return '$sign${trim(abs / 1000000000)}B';
  if (abs >= 1000000) return '$sign${trim(abs / 1000000)}M';
  if (abs >= 1000) return '$sign${trim(abs / 1000)}k';
  if (abs == 0 && qirsh != 0) return '<1';
  return '$sign$abs';
}
