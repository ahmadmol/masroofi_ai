import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/components/app_card.dart';
import '../../../../core/design_system/tokens/app_motion.dart';
import '../../../../core/design_system/tokens/app_radius.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../domain/report_aggregator.dart';
import 'report_common.dart';

/// مخطط أعمدة لأيام الأسبوع السبعة (مصروف + دخل)، النقر على يوم يفتح تفاصيله.
class WeeklyBarChartCard extends StatelessWidget {
  const WeeklyBarChartCard({
    super.key,
    required this.report,
    required this.today,
    required this.onDayTap,
  });

  final PeriodReport report;
  final DateTime today;
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final days = report.days;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final showIncome = days.any((d) => d.incomeQirsh > 0);
    final maxValue = days.fold<int>(
      0,
      (m, d) => math.max(m, math.max(d.expenseQirsh, d.incomeQirsh)),
    );
    final maxY = maxValue <= 0 ? 1.0 : maxValue * 1.12;

    // في RTL يبدأ الأسبوع من اليمين.
    DayBucket dayAtX(int x) => days[isRtl ? days.length - 1 - x : x];

    final groups = <BarChartGroupData>[
      for (var x = 0; x < days.length; x++)
        _group(context, x, dayAtX(x), maxY, showIncome),
    ];

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s16,
        AppSpacing.s16,
        AppSpacing.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChartCardHeader(
            title: 'حركة الأسبوع يوماً بيوم',
            trailing: [
              ChartLegendDot(color: f.expense, label: 'مصروف'),
              if (showIncome) ChartLegendDot(color: f.income, label: 'دخل'),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                minY: 0,
                alignment: BarChartAlignment.spaceAround,
                barGroups: groups,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.6,
                    ),
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  topTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      getTitlesWidget: (value, meta) {
                        final day = dayAtX(value.toInt());
                        final isToday = day.date == today;
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  ArabicDates.weekdayShort(day.date),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: isToday
                                        ? theme.colorScheme.primary
                                        : f.textMuted,
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  '${day.date.day}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: isToday
                                        ? theme.colorScheme.primary
                                        : f.textFaint,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  handleBuiltInTouches: false,
                  touchExtraThreshold: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 200,
                  ),
                  allowTouchBarBackDraw: true,
                  touchCallback: (event, response) {
                    if (event is! FlTapUpEvent) return;
                    final spot = response?.spot;
                    if (spot == null) return;
                    final day = dayAtX(spot.touchedBarGroup.x);
                    if (day.hasTransactions) onDayTap(day.date);
                  },
                ),
              ),
              duration: AppMotion.of(context, AppMotion.slow),
            ),
          ),
        ],
      ),
    );
  }

  BarChartGroupData _group(
    BuildContext context,
    int x,
    DayBucket day,
    double maxY,
    bool showIncome,
  ) {
    final theme = Theme.of(context);
    final f = context.finance;
    final isFuture = day.date.isAfter(today);
    const width = 11.0;
    const radius = BorderRadius.vertical(top: Radius.circular(6));
    return BarChartGroupData(
      x: x,
      barsSpace: 3,
      barRods: [
        BarChartRodData(
          toY: day.expenseQirsh.toDouble(),
          color: f.expense,
          width: width,
          borderRadius: radius,
          backDrawRodData: BackgroundBarChartRodData(
            show: !showIncome,
            toY: maxY,
            color: isFuture
                ? theme.colorScheme.surface.withValues(alpha: 0)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        if (showIncome)
          BarChartRodData(
            toY: day.incomeQirsh.toDouble(),
            color: f.income,
            width: width,
            borderRadius: radius,
          ),
      ],
    );
  }
}

/// قائمة أيام الأسبوع مع مجموع كل يوم؛ النقر على يوم فيه حركات يفتح تفاصيله.
class WeekDaysListCard extends StatelessWidget {
  const WeekDaysListCard({
    super.key,
    required this.report,
    required this.display,
    required this.today,
    required this.onDayTap,
  });

  final PeriodReport report;
  final ReportDisplay display;
  final DateTime today;
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final days = report.days;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: Column(
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: AppSpacing.s16,
                endIndent: AppSpacing.s16,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            _DayRow(
              day: days[i],
              display: display,
              isToday: days[i].date == today,
              isFuture: days[i].date.isAfter(today),
              onTap: days[i].hasTransactions
                  ? () => onDayTap(days[i].date)
                  : null,
              mutedColor: f.textMuted,
            ),
          ],
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.display,
    required this.isToday,
    required this.isFuture,
    required this.onTap,
    required this.mutedColor,
  });

  final DayBucket day;
  final ReportDisplay display;
  final bool isToday;
  final bool isFuture;
  final VoidCallback? onTap;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final primary = theme.colorScheme.primary;
    final count = day.transactionCount;
    final faded = isFuture || count == 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s16,
          vertical: AppSpacing.s10,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isToday
                    ? f.surfaceMint
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                borderRadius: AppRadius.br12,
                border: isToday ? Border.all(color: primary, width: 1.5) : null,
              ),
              alignment: Alignment.center,
              child: Text(
                '${day.date.day}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isToday
                      ? primary
                      : (faded ? f.textFaint : theme.colorScheme.onSurface),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? '${ArabicDates.weekday(day.date)} · اليوم'
                        : ArabicDates.weekday(day.date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: faded ? f.textMuted : null,
                    ),
                  ),
                  Text(
                    isFuture
                        ? 'لم يأتِ بعد'
                        : count == 0
                        ? 'لا حركات'
                        : count == 1
                        ? 'حركة واحدة'
                        : '$count حركات',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: f.textFaint,
                    ),
                  ),
                ],
              ),
            ),
            if (day.expenseQirsh > 0 || day.incomeQirsh > 0)
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (day.expenseQirsh > 0)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ReportAmount(
                          qirsh: -day.expenseQirsh,
                          display: display,
                          color: f.expense,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    if (day.incomeQirsh > 0)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ReportAmount(
                          qirsh: day.incomeQirsh,
                          display: display,
                          showSign: true,
                          color: f.income,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                  ],
                ),
              ),
            if (onTap != null) ...[
              const SizedBox(width: AppSpacing.s4),
              Icon(Icons.chevron_right_rounded, size: 20, color: mutedColor),
            ],
          ],
        ),
      ),
    );
  }
}

/// نقطة وسيلة إيضاح صغيرة للمخططات.
class ChartLegendDot extends StatelessWidget {
  const ChartLegendDot({super.key, required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.s4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: context.finance.textMuted,
          ),
        ),
      ],
    );
  }
}

/// ترويسة بطاقة مخطط: عنوان + عناصر ثانوية تلتف لسطر جديد عند ضيق المساحة.
class ChartCardHeader extends StatelessWidget {
  const ChartCardHeader({
    super.key,
    required this.title,
    this.trailing = const [],
  });

  final String title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s12,
      runSpacing: AppSpacing.s4,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (trailing.isNotEmpty)
          Wrap(
            spacing: AppSpacing.s12,
            runSpacing: AppSpacing.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: trailing,
          ),
      ],
    );
  }
}
