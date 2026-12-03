import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/components/app_card.dart';
import '../../../../core/design_system/tokens/app_motion.dart';
import '../../../../core/design_system/tokens/app_radius.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../../../core/money/money_amount.dart';
import '../../../../core/money/money_formatter.dart';
import '../../domain/report_aggregator.dart';
import 'report_common.dart';
import 'week_report_cards.dart' show ChartCardHeader, ChartLegendDot;

const _minHeatAlpha = 0.10;
const _maxHeatAlpha = 0.55;

double _heatAlpha(int expense, int max) {
  if (expense <= 0 || max <= 0) return 0;
  // الجذر يوزّع الشدة بشكل أوضح عندما يطغى يوم واحد على الشهر.
  final t = math.sqrt(expense / max).clamp(0.0, 1.0);
  return _minHeatAlpha + (_maxHeatAlpha - _minHeatAlpha) * t;
}

/// تقويم حراري للشهر: كل خلية تُظهر رقم اليوم والمبلغ المختصر، ولونها بشدة الصرف.
class MonthHeatmapCard extends StatelessWidget {
  const MonthHeatmapCard({
    super.key,
    required this.report,
    required this.display,
    required this.today,
    required this.weekStartsOn,
    required this.onDayTap,
  });

  final PeriodReport report;
  final ReportDisplay display;
  final DateTime today;

  /// حسب [DateTime.weekday].
  final int weekStartsOn;
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final days = report.days;
    final max = report.maxDailyExpenseQirsh;
    final leading = (days.first.date.weekday - weekStartsOn) % 7;
    final cellCount = ((leading + days.length) / 7).ceil() * 7;

    final headerDays = [
      for (var i = 0; i < 7; i++) ((weekStartsOn - 1 + i) % 7),
    ];

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.s4,
              end: AppSpacing.s4,
              bottom: AppSpacing.s12,
              top: AppSpacing.s4,
            ),
            child: ChartCardHeader(
              title: 'خريطة الصرف اليومية',
              trailing: [
                Text(
                  'اضغط على يوم لعرض تفاصيله',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textFaint,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              for (final wd in headerDays)
                Expanded(
                  child: Center(
                    child: Text(
                      ArabicDates.weekdaysLetter[wd],
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: f.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          for (var row = 0; row < cellCount ~/ 7; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(child: _cell(context, row * 7 + col - leading, max)),
              ],
            ),
          const SizedBox(height: AppSpacing.s12),
          _Legend(today: today),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, int dayIndex, int max) {
    if (dayIndex < 0 || dayIndex >= report.days.length) {
      return const AspectRatio(aspectRatio: 0.8, child: SizedBox.shrink());
    }
    final day = report.days[dayIndex];
    return _HeatCell(
      day: day,
      alpha: _heatAlpha(day.expenseQirsh, max),
      isToday: day.date == today,
      isFuture: day.date.isAfter(today),
      display: display,
      onTap: day.hasTransactions ? () => onDayTap(day.date) : null,
    );
  }
}

class _HeatCell extends StatelessWidget {
  const _HeatCell({
    required this.day,
    required this.alpha,
    required this.isToday,
    required this.isFuture,
    required this.display,
    required this.onTap,
  });

  final DayBucket day;
  final double alpha;
  final bool isToday;
  final bool isFuture;
  final ReportDisplay display;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final hasSpend = day.expenseQirsh > 0;
    final bg = hasSpend
        ? f.expense.withValues(alpha: alpha)
        : theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isFuture ? 0.18 : 0.45,
          );
    final semantic = StringBuffer(
      '${ArabicDates.weekday(day.date)} ${day.date.day} ${ArabicDates.month(day.date.month)}',
    );
    if (hasSpend && !display.masked) {
      semantic.write('، مصروف ');
      semantic.write(
        MoneyFormatter.format(
          amount: MoneyAmount.fromQirsh(day.expenseQirsh),
          era: display.era,
          spellOutCurrency: true,
        ),
      );
    }
    if (day.incomeQirsh > 0) semantic.write('، يوجد دخل');

    return Semantics(
      button: onTap != null,
      label: semantic.toString(),
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 0.8,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.br12,
              side: isToday
                  ? BorderSide(color: theme.colorScheme.primary, width: 1.6)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${day.date.day}',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isToday
                                    ? theme.colorScheme.primary
                                    : isFuture
                                    ? f.textFaint
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              hasSpend
                                  ? (display.masked
                                        ? '•••'
                                        : compactAmount(
                                            day.expenseQirsh,
                                            display.era,
                                          ))
                                  : ' ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.78,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (day.incomeQirsh > 0)
                    PositionedDirectional(
                      top: 5,
                      end: 5,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: f.income,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.today});

  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(color: f.textMuted);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: AppSpacing.s8,
      spacing: AppSpacing.s12,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('أقل', style: labelStyle),
            const SizedBox(width: AppSpacing.s4),
            for (var i = 0; i < 5; i++)
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: f.expense.withValues(
                    alpha:
                        _minHeatAlpha + (_maxHeatAlpha - _minHeatAlpha) * i / 4,
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const SizedBox(width: AppSpacing.s4),
            Text('أكثر', style: labelStyle),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChartLegendDot(color: f.income, label: 'يوم فيه دخل'),
            const SizedBox(width: AppSpacing.s12),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: theme.colorScheme.primary,
                  width: 1.5,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s4),
            Text('اليوم', style: labelStyle),
          ],
        ),
      ],
    );
  }
}

/// منحنى الصرف اليومي عبر الشهر مع خط المتوسط.
class MonthTrendCard extends StatelessWidget {
  const MonthTrendCard({
    super.key,
    required this.report,
    required this.display,
    required this.today,
  });

  final PeriodReport report;
  final ReportDisplay display;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final n = report.days.length;
    final visible = report.days.where((d) => !d.date.isAfter(today)).toList();
    double xFor(int dayIndex) =>
        (isRtl ? n - 1 - dayIndex : dayIndex).toDouble();

    final spots = [
      for (var i = 0; i < visible.length; i++)
        FlSpot(xFor(i), visible[i].expenseQirsh.toDouble()),
    ]..sort((a, b) => a.x.compareTo(b.x));
    final maxValue = report.maxDailyExpenseQirsh;
    final maxY = maxValue <= 0 ? 1.0 : maxValue * 1.15;
    final avg = report.averageDailyExpenseQirsh.toDouble();
    final labelDays = {1, 8, 15, 22, 29};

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
            title: 'اتجاه الصرف خلال الشهر',
            trailing: [
              ChartLegendDot(color: f.expense, label: 'الصرف اليومي'),
              ChartLegendDot(
                color: theme.colorScheme.primary,
                label: 'المتوسط',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          SizedBox(
            height: 150,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (n - 1).toDouble(),
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 3,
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
                      interval: 1,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        if (value != value.roundToDouble()) {
                          return const SizedBox.shrink();
                        }
                        final x = value.toInt();
                        final dayIndex = isRtl ? n - 1 - x : x;
                        final dayNumber = dayIndex + 1;
                        if (!labelDays.contains(dayNumber)) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 4,
                          child: Text(
                            '$dayNumber',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: f.textFaint,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    if (avg > 0)
                      HorizontalLine(
                        y: avg,
                        color: theme.colorScheme.primary.withValues(alpha: 0.7),
                        strokeWidth: 1.2,
                        dashArray: const [6, 4],
                      ),
                  ],
                ),
                lineTouchData: LineTouchData(
                  enabled: !display.masked,
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBorderRadius: AppRadius.br12,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => theme.colorScheme.inverseSurface,
                    getTooltipItems: (touched) => [
                      for (final s in touched)
                        LineTooltipItem(
                          '${isRtl ? n - s.x.toInt() : s.x.toInt() + 1} '
                          '${ArabicDates.month(report.range.start.month)}\n'
                          '${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(s.y.round()), era: display.era, abbreviateCurrency: true)}',
                          theme.textTheme.labelSmall!.copyWith(
                            color: theme.colorScheme.onInverseSurface,
                            fontWeight: FontWeight.w700,
                          ),
                          textDirection: TextDirection.rtl,
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: f.expense,
                    barWidth: 2.4,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          f.expense.withValues(alpha: 0.22),
                          f.expense.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              duration: AppMotion.of(context, AppMotion.slow),
            ),
          ),
        ],
      ),
    );
  }
}
