import 'package:flutter/material.dart';

import '../../../../core/design_system/components/amount_text.dart';
import '../../../../core/design_system/components/app_card.dart';
import '../../../../core/design_system/components/app_primitives.dart';
import '../../../../core/design_system/tokens/app_motion.dart';
import '../../../../core/design_system/tokens/app_radius.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../../../core/ledger/ledger_projection.dart';
import '../../../../core/money/currency_era.dart';
import '../../../../core/money/money_amount.dart';
import '../../../../core/money/money_formatter.dart';
import '../../../categories/presentation/category_icons.dart';
import '../../../transactions/domain/financial_transaction.dart';
import '../../domain/report_aggregator.dart';

/// نص الإخفاء الموحّد للمبالغ.
const kMaskedAmount = '••••';

/// إعدادات العرض المشتركة بين ودجات التقارير.
@immutable
class ReportDisplay {
  const ReportDisplay({required this.era, required this.masked});

  final CurrencyEra era;
  final bool masked;

  String format(int minorUnits) => masked
      ? kMaskedAmount
      : MoneyFormatter.format(
          amount: MoneyAmount.fromQirsh(minorUnits),
          era: era,
          abbreviateCurrency: true,
        );
}

/// مبلغ يحترم إعداد الإخفاء ويعتمد [AmountText] عند الإظهار.
class ReportAmount extends StatelessWidget {
  const ReportAmount({
    super.key,
    required this.qirsh,
    required this.display,
    this.style,
    this.color,
    this.showSign = false,
    this.abbreviate = true,
  });

  final int qirsh;
  final ReportDisplay display;
  final TextStyle? style;
  final Color? color;
  final bool showSign;
  final bool abbreviate;

  @override
  Widget build(BuildContext context) {
    final base = (style ?? Theme.of(context).textTheme.titleSmall)?.copyWith(
      color: color,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (display.masked) {
      return Text(kMaskedAmount, style: base, semanticsLabel: 'المبلغ مخفي');
    }
    return AmountText(
      amount: MoneyAmount.fromQirsh(qirsh),
      era: display.era,
      showSign: showSign,
      abbreviateCurrency: abbreviate,
      style: base,
    );
  }
}

/// مظهر التصنيف (اسم + أيقونة + لون) مع بدائل آمنة للتصنيفات المحذوفة.
@immutable
class CategoryVisual {
  const CategoryVisual(this.name, this.icon, this.color);

  final String name;
  final IconData icon;
  final Color color;

  static const _knownTokens = {
    'teal',
    'amber',
    'indigo',
    'rose',
    'red',
    'cyan',
    'purple',
    'blue',
    'emerald',
  };
  static const _rotation = [
    'teal',
    'amber',
    'indigo',
    'rose',
    'cyan',
    'purple',
    'blue',
    'emerald',
  ];

  static CategoryVisual resolve(
    BuildContext context,
    LedgerReadModel model,
    String? categoryId, {
    int index = 0,
  }) {
    final theme = Theme.of(context);
    final f = context.finance;
    if (categoryId == null) {
      return CategoryVisual(
        'بدون تصنيف',
        Icons.label_off_outlined,
        f.textMuted,
      );
    }
    final cat = model.categories[categoryId];
    if (cat == null) {
      return CategoryVisual('أخرى', Icons.category_rounded, f.textMuted);
    }
    final token = _knownTokens.contains(cat.colorToken)
        ? cat.colorToken
        : _rotation[index % _rotation.length];
    return CategoryVisual(
      cat.name,
      CategoryIcons.getIcon(cat.iconKey),
      CategoryIcons.getColor(token, theme),
    );
  }
}

/// مفتاح التبديل بين الفترات على شكل كبسولة.
class PeriodSegmentedControl extends StatelessWidget {
  const PeriodSegmentedControl({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: AppRadius.brPill,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: f.cardShadow,
      ),
      child: TweenAnimationBuilder<double>(
        duration: AppMotion.of(context, AppMotion.normal),
        curve: AppMotion.curveEnter,
        tween: Tween(end: value.index.toDouble()),
        builder: (context, position, _) => Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: AlignmentDirectional(
                  -1 + 2 * position / (ReportPeriod.values.length - 1),
                  0,
                ),
                child: FractionallySizedBox(
                  widthFactor: 1 / ReportPeriod.values.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: AppRadius.brPill,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final p in ReportPeriod.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: p == value,
                      child: InkWell(
                        borderRadius: AppRadius.brPill,
                        onTap: () => onChanged(p),
                        child: Container(
                          alignment: Alignment.center,
                          constraints: const BoxConstraints(minHeight: 46),
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              p.label,
                              maxLines: 1,
                              style: theme.textTheme.labelLarge!.copyWith(
                                color: position.round() == p.index
                                    ? theme.colorScheme.onPrimary
                                    : f.textMuted,
                                fontWeight: p == value
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// شريط التنقل بين الفترات: ‹ السابق | العنوان | التالي ›
class PeriodNavigator extends StatelessWidget {
  const PeriodNavigator({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
    this.caption,
    this.onJumpToCurrent,
  });

  final String label;
  final String? caption;
  final VoidCallback onPrevious;

  /// `null` = معطل (فترة مستقبلية).
  final VoidCallback? onNext;

  /// يظهر زر «العودة للفترة الحالية» عند تمريره.
  final VoidCallback? onJumpToCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s4,
        vertical: AppSpacing.s8,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'الفترة السابقة',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (caption != null)
                  Text(
                    caption!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (onJumpToCurrent != null) ...[
                  const SizedBox(height: AppSpacing.s4),
                  InkWell(
                    onTap: onJumpToCurrent,
                    borderRadius: AppRadius.brPill,
                    child: const AppStatusBadge(
                      label: 'العودة للفترة الحالية',
                      tone: BadgeTone.brand,
                      icon: Icons.today_rounded,
                      dense: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'الفترة التالية',
            onPressed: onNext,
            disabledColor: f.textFaint.withValues(alpha: 0.5),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// تعرض الحركات الفعلية لكل عملة. اختيار صف يغيّر التفاصيل أسفله فقط.
class ReportCurrencyOverview extends StatelessWidget {
  const ReportCurrencyOverview({
    super.key,
    required this.local,
    required this.dollars,
    required this.localEra,
    required this.display,
    required this.onSelect,
  });

  final PeriodReport local;
  final PeriodReport dollars;
  final CurrencyEra localEra;
  final ReportDisplay display;
  final ValueChanged<CurrencyEra> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final finance = context.finance;
    Widget cell(Widget child) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
    Widget row(CurrencyEra era, String label, PeriodReport report) {
      final selected = display.era == era;
      Widget figure(String metric, int qirsh, Color color) {
        final amount = MoneyAmount.fromQirsh(qirsh);
        return cell(
          Text(
            display.masked
                ? kMaskedAmount
                : MoneyFormatter.format(
                    amount: amount,
                    era: era,
                    includeCurrency: false,
                  ),
            textDirection: TextDirection.ltr,
            semanticsLabel: display.masked
                ? '$metric، المبلغ مخفي'
                : '$metric، ${MoneyFormatter.format(amount: amount, era: era, spellOutCurrency: true)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
      }

      return Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? colors.primaryContainer : Colors.transparent,
          borderRadius: AppRadius.br12,
          child: InkWell(
            key: ValueKey('report-${era.currencyCode}'),
            borderRadius: AppRadius.br12,
            onTap: selected ? null : () => onSelect(era),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  cell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                        Text(label, style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ),
                  figure('الدخل', report.incomeQirsh, finance.income),
                  figure('المصروف', report.expenseQirsh, finance.expense),
                  figure('الصافي', report.netQirsh, colors.onSurface),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (final label in ['العملة', 'الدخل', 'المصروف', 'الصافي'])
              cell(Text(label, style: theme.textTheme.labelMedium)),
          ],
        ),
        const SizedBox(height: 6),
        row(
          localEra,
          localEra == CurrencyEra.oldEra ? 'ليرة قديمة' : 'الليرة',
          local,
        ),
        row(CurrencyEra.usd, 'الدولار', dollars),
        const Divider(height: 20),
        Text(
          display.era == CurrencyEra.usd
              ? 'تفاصيل الدولار'
              : 'تفاصيل الليرة السورية',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// بطاقة ملخص الفترة: المصروف، المقارنة، الدخل، الصافي، العدد، المتوسط.
class ReportSummaryCard extends StatelessWidget {
  const ReportSummaryCard({
    super.key,
    required this.report,
    required this.display,
    required this.comparisonLabel,
    this.currencyOverview,
  });

  final PeriodReport report;
  final ReportDisplay display;
  final String comparisonLabel;
  final ReportCurrencyOverview? currencyOverview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final net = report.netQirsh;
    final isDay = report.period == ReportPeriod.day;

    return AppCard(
      padding: EdgeInsets.all(currencyOverview == null ? 20 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (currencyOverview != null)
            currencyOverview!
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIconTile(
                  icon: Icons.north_east_rounded,
                  color: f.expense,
                  size: 40,
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إجمالي المصروف',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: f.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: ReportAmount(
                          qirsh: report.expenseQirsh,
                          display: display,
                          style: theme.textTheme.headlineSmall,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                _DeltaBadge(percent: report.expenseDeltaPercent),
              ],
            ),
          const SizedBox(height: AppSpacing.s6),
          Row(
            children: [
              Expanded(
                child: Text(
                  comparisonLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: f.textFaint,
                  ),
                ),
              ),
              if (currencyOverview != null)
                _DeltaBadge(percent: report.expenseDeltaPercent),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
            child: Divider(height: 1, color: theme.colorScheme.outlineVariant),
          ),
          if (currencyOverview == null) ...[
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    icon: Icons.south_west_rounded,
                    color: f.income,
                    label: 'الدخل',
                    value: ReportAmount(
                      qirsh: report.incomeQirsh,
                      display: display,
                      color: f.income,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: _Metric(
                    icon: Icons.account_balance_wallet_outlined,
                    color: net >= 0 ? f.income : f.expense,
                    label: 'الصافي',
                    value: ReportAmount(
                      qirsh: net,
                      display: display,
                      showSign: true,
                      color: net >= 0 ? f.income : f.expense,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
          ],
          Row(
            children: [
              Expanded(
                child: _Metric(
                  icon: Icons.receipt_long_outlined,
                  color: theme.colorScheme.primary,
                  label: 'عدد الحركات',
                  value: Text(
                    '${report.transactionCount}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  footnote: report.transferCount > 0
                      ? '+ ${report.transferCount} تحويل'
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: _Metric(
                  icon: isDay
                      ? Icons.trending_up_rounded
                      : Icons.calendar_today_outlined,
                  color: f.gold,
                  label: isDay ? 'أكبر مصروف' : 'متوسط الصرف اليومي',
                  value: ReportAmount(
                    qirsh: isDay
                        ? report.largestExpenseQirsh
                        : report.averageDailyExpenseQirsh,
                    display: display,
                  ),
                  footnote: isDay || report.elapsedDays <= 0
                      ? null
                      : 'على ${report.elapsedDays} يوم',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.footnote,
  });

  final IconData icon;
  final Color color;
  final String label;
  final Widget value;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIconTile(icon: icon, color: color, size: 32, iconSize: 17),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: f.textMuted),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: value,
              ),
              if (footnote != null)
                Text(
                  footnote!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textFaint,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeltaBadge extends StatelessWidget {
  const _DeltaBadge({required this.percent});

  final double? percent;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    if (p == null) {
      return const AppStatusBadge(label: 'لا مقارنة', dense: true);
    }
    final abs = p.abs();
    final text = abs >= 10 ? abs.round().toString() : abs.toStringAsFixed(1);
    if (abs < 0.5) {
      return const AppStatusBadge(label: '= 0%', dense: true);
    }
    // ارتفاع المصروف سلبي (أحمر)، وانخفاضه إيجابي (أخضر).
    return Semantics(
      label: p > 0
          ? 'المصروف أعلى بنسبة $text بالمئة'
          : 'المصروف أقل بنسبة $text بالمئة',
      child: ExcludeSemantics(
        child: AppStatusBadge(
          label: '${p > 0 ? '▲' : '▼'} $text%',
          tone: p > 0 ? BadgeTone.expense : BadgeTone.income,
        ),
      ),
    );
  }
}

/// بطاقة حركة واحدة: أيقونة التصنيف، الاسم، الحساب والملاحظة، الوقت والمبلغ.
class ReportTransactionTile extends StatelessWidget {
  const ReportTransactionTile({
    super.key,
    required this.transaction,
    required this.model,
    required this.display,
    this.onTap,
  });

  final FinancialTransaction transaction;
  final LedgerReadModel model;
  final ReportDisplay display;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final tx = transaction;
    final account = model.accounts[tx.accountId]?.name;
    final String title;
    final IconData icon;
    final Color tileColor;
    final Color amountColor;
    final String subtitle;

    if (tx.isTransfer) {
      final to = model.accounts[tx.toAccountId]?.name;
      title = 'تحويل داخلي';
      icon = Icons.swap_horiz_rounded;
      tileColor = f.transfer;
      amountColor = f.transfer;
      subtitle = [
        if (account != null && to != null) 'من $account إلى $to',
        if (tx.note?.trim().isNotEmpty ?? false) tx.note!.trim(),
      ].join(' • ');
    } else {
      final visual = CategoryVisual.resolve(context, model, tx.categoryId);
      title = visual.name;
      icon = visual.icon;
      tileColor = visual.color;
      amountColor = tx.isExpense ? f.expense : f.income;
      subtitle = [
        if (tx.note?.trim().isNotEmpty ?? false) tx.note!.trim(),
        ?account,
      ].join(' • ');
    }

    final time = ArabicDates.time(tx.occurredAtUtc.toLocal());
    final signedQirsh = tx.isExpense
        ? -tx.amountNewSypQirsh
        : tx.amountNewSypQirsh;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.s12),
      child: Row(
        children: [
          AppIconTile(icon: icon, color: tileColor, size: 44),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: f.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ReportAmount(
                    qirsh: signedQirsh,
                    display: display,
                    showSign: tx.isIncome,
                    color: amountColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textFaint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
