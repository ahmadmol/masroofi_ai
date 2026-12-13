import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/presentation/day_details_screen.dart';
import '../../transactions/presentation/transaction_details_screen.dart';
import '../domain/report_aggregator.dart';
import 'widgets/category_breakdown_card.dart';
import 'widgets/month_report_cards.dart';
import 'widgets/report_common.dart';
import 'widgets/week_report_cards.dart';

export '../domain/report_aggregator.dart' show ReportPeriod;

/// تقارير يومية وأسبوعية وشهرية وسنوية مع التنقل بين الفترات،
/// وكل يوم فيه حركات قابل للنقر لعرض تفاصيله.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.now = DateTime.now});

  /// مصدر الوقت (قابل للحقن في الاختبارات).
  final DateTime Function() now;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.month;
  CurrencyEra _currency = CurrencyEra.newEra;
  late DateTime _anchor = ReportAggregator.dateOnly(widget.now());

  DateTime get _today => ReportAggregator.dateOnly(widget.now());

  void _setPeriod(ReportPeriod p) {
    if (p == _period) return;
    // المرساة تبقى كما هي: إن كانت الفترة الحالية معروضة فهي «اليوم» أصلاً،
    // وإلا ننتقل لبداية الفترة المعروضة بدقة الفترة الجديدة.
    setState(() => _period = p);
  }

  void _shift(int delta, int weekStartsOn) {
    setState(() {
      final next = ReportAggregator.shiftAnchor(_period, _anchor, delta);
      final range = ReportAggregator.rangeFor(
        _period,
        next,
        weekStartsOn: weekStartsOn,
      );
      _anchor = range.contains(_today) ? _today : next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider).asData?.value;
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    final weekStartsOn =
        (settings?.weekStartsOn ?? WeekStartDay.saturday).weekdayNumber;
    final era = switch (settings?.preferredCurrencyEra) {
      CurrencyEra.oldEra => CurrencyEra.oldEra,
      _ => CurrencyEra.newEra,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير المالية')),
      body: ledgerAsync.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) => _buildBody(
          context,
          model,
          era,
          weekStartsOn,
          settings?.maskAmountsOnDashboard ?? true,
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    LedgerReadModel model,
    CurrencyEra localEra,
    int weekStartsOn,
    bool masked,
  ) {
    final now = widget.now();
    final today = ReportAggregator.dateOnly(now);
    final hasUsd =
        model.accounts.values.any((a) => a.currencyCode == 'USD') ||
        model.activeTransactions.any((t) => t.currencyCode == 'USD');
    final isUsd = hasUsd && _currency == CurrencyEra.usd;
    final display = ReportDisplay(
      era: isUsd ? CurrencyEra.usd : localEra,
      masked: masked,
    );
    PeriodReport aggregate(String code) => ReportAggregator.aggregate(
      transactions: model.transactions.values,
      currencyCode: code,
      period: _period,
      anchor: _anchor,
      now: now,
      weekStartsOn: weekStartsOn,
    );
    final local = aggregate('SYP');
    final dollars = hasUsd ? aggregate('USD') : null;
    final report = isUsd ? dollars! : local;
    final range = report.range;
    final isCurrent = ReportAggregator.isCurrent(range, now);
    final canNext = ReportAggregator.canGoNext(
      _period,
      _anchor,
      now,
      weekStartsOn: weekStartsOn,
    );
    final contentKey = ValueKey((_period, range.start, display.era));

    return RefreshIndicator(
      onRefresh: () => ref.read(ledgerReadModelProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s8,
          AppSpacing.s16,
          AppSpacing.s24,
        ),
        children: [
          PeriodSegmentedControl(value: _period, onChanged: _setPeriod),
          const SizedBox(height: AppSpacing.s12),
          PeriodNavigator(
            label: ArabicDates.periodLabel(_period, range, now),
            caption: ArabicDates.relativeCaption(_period, range, now),
            onPrevious: () => _shift(-1, weekStartsOn),
            onNext: canNext ? () => _shift(1, weekStartsOn) : null,
            onJumpToCurrent: isCurrent
                ? null
                : () => setState(() => _anchor = today),
          ),
          const SizedBox(height: AppSpacing.s16),
          FadeSlideIn(
            child: ReportSummaryCard(
              report: report,
              display: display,
              comparisonLabel: _comparisonLabel(isCurrent),
              currencyOverview: dollars == null
                  ? null
                  : ReportCurrencyOverview(
                      local: local,
                      dollars: dollars,
                      localEra: localEra,
                      display: display,
                      onSelect: (era) => setState(() => _currency = era),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          if (report.isEmpty && dollars != null)
            _currencyEmptyState(isUsd, isUsd ? local : dollars, localEra)
          else
            KeyedSubtree(
              key: contentKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _periodSections(
                  context,
                  model,
                  report,
                  display,
                  today,
                  weekStartsOn,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _comparisonLabel(bool isCurrent) => switch (_period) {
    ReportPeriod.day => 'مقارنة بمصروف اليوم السابق',
    ReportPeriod.week =>
      isCurrent
          ? 'مقارنة بالفترة نفسها من الأسبوع السابق'
          : 'مقارنة بالأسبوع السابق',
    ReportPeriod.month =>
      isCurrent
          ? 'مقارنة بالفترة نفسها من الشهر السابق'
          : 'مقارنة بالشهر السابق',
    ReportPeriod.year =>
      isCurrent
          ? 'مقارنة بالفترة نفسها من السنة الماضية'
          : 'مقارنة بالسنة الماضية',
  };

  List<Widget> _periodSections(
    BuildContext context,
    LedgerReadModel model,
    PeriodReport report,
    ReportDisplay display,
    DateTime today,
    int weekStartsOn,
  ) {
    void openDay(DateTime day) => DayDetailsScreen.show(
      context,
      day,
      currencyCode: display.era.currencyCode,
    );
    if (report.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.s24),
          child: FadeSlideIn(index: 1, child: _emptyState()),
        ),
      ];
    }

    final categories = report.categories.isEmpty
        ? <Widget>[]
        : [
            const AppSectionHeader(
              title: 'توزيع المصاريف',
              subtitle: 'حسب التصنيف، من الأعلى إلى الأدنى',
              icon: Icons.donut_large_rounded,
            ),
            FadeSlideIn(
              index: 3,
              child: CategoryBreakdownCard(
                report: report,
                model: model,
                display: display,
                showDonut: _period != ReportPeriod.day,
              ),
            ),
          ];

    switch (_period) {
      case ReportPeriod.day:
        return [
          AppSectionHeader(
            title: 'حركات اليوم',
            subtitle: '${report.transactions.length} حركة · اضغط لعرض التفاصيل',
            icon: Icons.receipt_long_rounded,
          ),
          for (var i = 0; i < report.transactions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
              child: FadeSlideIn(
                index: i + 1,
                child: ReportTransactionTile(
                  transaction: report.transactions[i],
                  model: model,
                  display: display,
                  onTap: () => TransactionDetailsScreen.show(
                    context,
                    report.transactions[i].id,
                  ),
                ),
              ),
            ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s12),
            ...categories,
          ],
        ];
      case ReportPeriod.week:
        return [
          FadeSlideIn(
            index: 1,
            child: WeeklyBarChartCard(
              report: report,
              today: today,
              onDayTap: openDay,
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          const AppSectionHeader(
            title: 'أيام الأسبوع',
            subtitle: 'اضغط على يوم فيه حركات لعرض تفاصيله',
            icon: Icons.view_week_rounded,
          ),
          FadeSlideIn(
            index: 2,
            child: WeekDaysListCard(
              report: report,
              display: display,
              today: today,
              onDayTap: openDay,
            ),
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s20),
            ...categories,
          ],
        ];
      case ReportPeriod.year:
        final flows = <int, ({int income, int expense})>{};
        for (final day in report.days) {
          if (day.date.isAfter(today)) break;
          final month = day.date.month;
          final previous = flows[month];
          flows[month] = (
            income: (previous?.income ?? 0) + day.incomeQirsh,
            expense: (previous?.expense ?? 0) + day.expenseQirsh,
          );
        }
        return [
          const AppSectionHeader(title: 'الدخل والمصروف حسب الشهر'),
          for (final entry in flows.entries)
            ListTile(
              title: Text(ArabicDates.month(entry.key)),
              subtitle: Wrap(
                spacing: AppSpacing.s12,
                runSpacing: AppSpacing.s4,
                children: [
                  Text('دخل ${display.format(entry.value.income)}'),
                  Text('مصروف ${display.format(entry.value.expense)}'),
                ],
              ),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => setState(() {
                _anchor = DateTime(report.range.start.year, entry.key);
                _period = ReportPeriod.month;
              }),
            ),
          ...categories,
        ];
      case ReportPeriod.month:
        return [
          FadeSlideIn(
            index: 1,
            child: MonthHeatmapCard(
              report: report,
              display: display,
              today: today,
              weekStartsOn: weekStartsOn,
              onDayTap: openDay,
            ),
          ),
          if (report.expenseQirsh > 0) ...[
            const SizedBox(height: AppSpacing.s16),
            FadeSlideIn(
              index: 2,
              child: MonthTrendCard(
                report: report,
                display: display,
                today: today,
              ),
            ),
          ],
          if (categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s20),
            ...categories,
          ],
        ];
    }
  }

  Widget _currencyEmptyState(
    bool isUsd,
    PeriodReport other,
    CurrencyEra localEra,
  ) {
    final selectedName = isUsd ? 'بالدولار' : 'بالليرة السورية';
    final otherName = isUsd ? 'الليرة السورية' : 'الدولار';
    return AppEmptyState(
      iconData: Icons.currency_exchange_rounded,
      title: 'لا حركات $selectedName في هذه الفترة',
      description: other.isEmpty
          ? 'غيّر الفترة لعرض حركات أخرى.'
          : 'توجد حركات بعملة أخرى. اختر صف $otherName لعرض تفاصيلها.',
      actionLabel: other.isEmpty ? null : 'عرض حركات $otherName',
      onActionPressed: other.isEmpty
          ? null
          : () =>
                setState(() => _currency = isUsd ? localEra : CurrencyEra.usd),
    );
  }

  Widget _emptyState() => switch (_period) {
    ReportPeriod.day => const AppEmptyState(
      iconData: Icons.wb_sunny_outlined,
      title: 'يوم هادئ بلا حركات',
      description:
          'لم تُسجَّل أي حركة في هذا اليوم. تنقّل بالأسهم لرؤية أيام أخرى.',
    ),
    ReportPeriod.week => const AppEmptyState(
      iconData: Icons.event_available_outlined,
      title: 'أسبوع خالٍ من الحركات',
      description:
          'لا توجد مصاريف أو دخل في هذا الأسبوع بعد. سجّل حركتك الأولى لتظهر هنا.',
    ),
    ReportPeriod.year => const AppEmptyState(
      iconData: Icons.calendar_today_outlined,
      title: 'لا حركات في هذه السنة',
      description: 'تظهر هنا مقارنة الدخل والمصروف بين شهور السنة.',
    ),
    ReportPeriod.month => const AppEmptyState(
      iconData: Icons.calendar_month_outlined,
      title: 'لا حركات في هذا الشهر',
      description:
          'عندما تسجّل مصاريفك ودخلك ستظهر هنا خريطة الصرف وتوزيع التصنيفات.',
    ),
  };
}
