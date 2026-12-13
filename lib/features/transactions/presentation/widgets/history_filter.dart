import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ledger/ledger_projection.dart';
import '../../../../core/money/money_formatter.dart';
import '../../domain/financial_transaction.dart';

/// الفترة الزمنية المعروضة في السجل.
enum HistoryPeriod {
  thisMonth('هذا الشهر'),
  thisWeek('هذا الأسبوع'),
  today('اليوم'),
  all('الكل'),
  custom('مخصص');

  const HistoryPeriod(this.label);
  final String label;
}

/// حالة تصفية شاشة السجل (تبقى محفوظة عند التنقل بين التبويبات).
@immutable
class HistoryFilter {
  const HistoryFilter({
    this.type,
    this.period = HistoryPeriod.thisMonth,
    this.customRange,
    this.categoryIds = const {},
    this.accountId,
    this.source,
    this.query = '',
  });

  final TransactionType? type;
  final HistoryPeriod period;
  final DateTimeRange? customRange;
  final Set<String> categoryIds;
  final String? accountId;
  final TransactionSource? source;
  final String query;

  bool get hasQuery => query.trim().isNotEmpty;

  /// هل يختلف الفلتر عن الافتراضي (هذا الشهر، كل الأنواع، دون بحث)؟
  bool get isCustomized =>
      type != null ||
      period != HistoryPeriod.thisMonth ||
      categoryIds.isNotEmpty ||
      accountId != null ||
      source != null ||
      hasQuery;

  HistoryFilter copyWith({
    TransactionType? Function()? type,
    HistoryPeriod? period,
    DateTimeRange? Function()? customRange,
    Set<String>? categoryIds,
    String? Function()? accountId,
    TransactionSource? Function()? source,
    String? query,
  }) {
    return HistoryFilter(
      type: type != null ? type() : this.type,
      period: period ?? this.period,
      customRange: customRange != null ? customRange() : this.customRange,
      categoryIds: categoryIds ?? this.categoryIds,
      accountId: accountId != null ? accountId() : this.accountId,
      source: source != null ? source() : this.source,
      query: query ?? this.query,
    );
  }

  /// حدود الفترة بالتوقيت المحلي: [start, end) — null يعني دون حد.
  (DateTime?, DateTime?) bounds(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case HistoryPeriod.today:
        return (today, today.add(const Duration(days: 1)));
      case HistoryPeriod.thisWeek:
        // الأسبوع يبدأ يوم السبت (العرف المحلي).
        final sinceSaturday = (today.weekday - DateTime.saturday) % 7;
        final start = today.subtract(Duration(days: sinceSaturday));
        return (start, start.add(const Duration(days: 7)));
      case HistoryPeriod.thisMonth:
        return (
          DateTime(now.year, now.month),
          DateTime(now.year, now.month + 1),
        );
      case HistoryPeriod.all:
        return (null, null);
      case HistoryPeriod.custom:
        final range = customRange;
        if (range == null) return (null, null);
        final s = range.start;
        final e = range.end;
        return (
          DateTime(s.year, s.month, s.day),
          DateTime(e.year, e.month, e.day).add(const Duration(days: 1)),
        );
    }
  }
}

class HistoryFilterNotifier extends Notifier<HistoryFilter> {
  @override
  HistoryFilter build() => const HistoryFilter();

  void setType(TransactionType? type) =>
      state = state.copyWith(type: () => type);

  void setPeriod(HistoryPeriod period, {DateTimeRange? range}) {
    state = state.copyWith(
      period: period,
      customRange: () => period == HistoryPeriod.custom ? range : null,
    );
  }

  void resetPeriod() => setPeriod(HistoryPeriod.thisMonth);

  void setCategories(Set<String> ids) =>
      state = state.copyWith(categoryIds: Set.unmodifiable(ids));

  void setAccount(String? id) => state = state.copyWith(accountId: () => id);

  void setSource(TransactionSource? source) =>
      state = state.copyWith(source: () => source);

  void setQuery(String query) => state = state.copyWith(query: query);

  void reset() => state = const HistoryFilter();
}

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, HistoryFilter>(
      HistoryFilterNotifier.new,
    );

/// نتيجة التصفية مع إجماليات الشريط العلوي.
class HistoryResult {
  const HistoryResult({
    required this.transactions,
    required this.incomeQirsh,
    required this.expenseQirsh,
    required this.usdIncome,
    required this.usdExpense,
  });

  final List<FinancialTransaction> transactions;
  final int incomeQirsh;
  final int expenseQirsh;
  final int usdIncome;
  final int usdExpense;

  int get netQirsh => incomeQirsh - expenseQirsh;
}

String _normalize(String input) => MoneyFormatter.toWesternDigits(
  input.toLowerCase(),
).replaceAll(RegExp(r'[,،٬\s]'), '');

/// يطبق الفلتر على الحركات النشطة (المرتبة تنازلياً) ويحسب الإجماليات.
HistoryResult applyHistoryFilter(
  LedgerReadModel model,
  HistoryFilter filter, {
  required DateTime now,
  Set<String> hiddenIds = const {},
}) {
  final (start, end) = filter.bounds(now);
  final query = _normalize(filter.query.trim());
  final result = <FinancialTransaction>[];
  var income = 0;
  var expense = 0;
  var usdIncome = 0;
  var usdExpense = 0;

  for (final tx in model.activeTransactions) {
    if (hiddenIds.contains(tx.id)) continue;
    if (filter.type != null && tx.type != filter.type) continue;
    if (filter.source != null && tx.source != filter.source) continue;
    if (filter.accountId != null &&
        tx.accountId != filter.accountId &&
        tx.toAccountId != filter.accountId) {
      continue;
    }
    if (filter.categoryIds.isNotEmpty &&
        !filter.categoryIds.contains(tx.categoryId)) {
      continue;
    }
    final local = tx.occurredAtUtc.toLocal();
    if (start != null && local.isBefore(start)) continue;
    if (end != null && !local.isBefore(end)) continue;

    if (query.isNotEmpty) {
      final fields = [
        tx.note ?? '',
        model.categories[tx.categoryId]?.name ?? '',
        model.accounts[tx.accountId]?.name ?? '',
        model.accounts[tx.toAccountId]?.name ?? '',
        tx.type.displayName,
        tx.displayCurrency.fullName,
        MoneyFormatter.format(amount: tx.amount, includeCurrency: false),
        tx.spokenOrEnteredAmount ?? '',
      ];
      if (!fields.any((field) => _normalize(field).contains(query))) {
        continue;
      }
    }

    result.add(tx);
    if (tx.currencyCode == 'USD') {
      if (tx.isIncome) usdIncome += tx.amountNewSypQirsh;
      if (tx.isExpense) usdExpense += tx.amountNewSypQirsh;
    } else {
      if (tx.isIncome) income += tx.amountNewSypQirsh;
      if (tx.isExpense) expense += tx.amountNewSypQirsh;
    }
  }

  return HistoryResult(
    transactions: result,
    incomeQirsh: income,
    expenseQirsh: expense,
    usdIncome: usdIncome,
    usdExpense: usdExpense,
  );
}
