import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/components/app_card.dart';
import '../../../../core/design_system/components/app_primitives.dart';
import '../../../../core/design_system/tokens/app_motion.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../../../core/ledger/ledger_projection.dart';
import '../../domain/report_aggregator.dart';
import 'report_common.dart';

/// توزيع مصاريف الفترة على التصنيفات: حلقة (اختيارية) + قائمة مرتبة بأشرطة الحصة.
class CategoryBreakdownCard extends StatelessWidget {
  const CategoryBreakdownCard({
    super.key,
    required this.report,
    required this.model,
    required this.display,
    this.showDonut = true,
  });

  final PeriodReport report;
  final LedgerReadModel model;
  final ReportDisplay display;
  final bool showDonut;

  static const _maxDonutSlices = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final shares = report.categories;
    final visuals = [
      for (var i = 0; i < shares.length; i++)
        CategoryVisual.resolve(context, model, shares[i].categoryId, index: i),
    ];

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDonut && shares.isNotEmpty) ...[
            SizedBox(
              height: 172,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sections: _sections(context, visuals),
                      centerSpaceRadius: 58,
                      sectionsSpace: shares.length > 1 ? 2 : 0,
                      startDegreeOffset: -90,
                      pieTouchData: PieTouchData(enabled: false),
                      borderData: FlBorderData(show: false),
                    ),
                    duration: AppMotion.of(context, AppMotion.slow),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'المصروف',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: f.textMuted,
                        ),
                      ),
                      SizedBox(
                        width: 100,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ReportAmount(
                            qirsh: report.expenseQirsh,
                            display: display,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                      Text(
                        '${shares.length} تصنيف',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: f.textFaint,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
          ],
          for (var i = 0; i < shares.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s16),
            FadeSlideIn(
              index: i,
              child: _CategoryRow(
                share: shares[i],
                visual: visuals[i],
                display: display,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<PieChartSectionData> _sections(
    BuildContext context,
    List<CategoryVisual> visuals,
  ) {
    final shares = report.categories;
    final f = context.finance;
    final result = <PieChartSectionData>[];
    var others = 0;
    for (var i = 0; i < shares.length; i++) {
      if (i < _maxDonutSlices) {
        result.add(
          PieChartSectionData(
            value: shares[i].amountQirsh.toDouble(),
            color: visuals[i].color,
            radius: 20,
            showTitle: false,
          ),
        );
      } else {
        others += shares[i].amountQirsh;
      }
    }
    if (others > 0) {
      result.add(
        PieChartSectionData(
          value: others.toDouble(),
          color: f.textFaint,
          radius: 20,
          showTitle: false,
        ),
      );
    }
    return result;
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.share,
    required this.visual,
    required this.display,
  });

  final CategoryShare share;
  final CategoryVisual visual;
  final ReportDisplay display;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final percent = share.share * 100;
    final percentText =
        '${percent >= 10 ? percent.round() : percent.toStringAsFixed(1)}%';
    return Row(
      children: [
        AppIconTile(icon: visual.icon, color: visual.color, size: 40),
        const SizedBox(width: AppSpacing.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      visual.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: ReportAmount(
                        qirsh: share.amountQirsh,
                        display: display,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Row(
                children: [
                  Expanded(
                    child: AppProgressBar(
                      value: share.share,
                      color: visual.color,
                      height: 6,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(
                    percentText,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: f.textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                share.transactionCount == 1
                    ? 'حركة واحدة'
                    : '${share.transactionCount} حركات',
                style: theme.textTheme.labelSmall?.copyWith(color: f.textFaint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
