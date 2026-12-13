import 'package:flutter/material.dart';

import '../../../../core/design_system/components/amount_text.dart';
import '../../../../core/design_system/components/app_card.dart';
import '../../../../core/design_system/components/app_primitives.dart';
import '../../../../core/design_system/tokens/app_radius.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/app_typography.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../../../core/ledger/ledger_projection.dart';
import '../../../../core/money/currency_era.dart';
import '../../../../core/money/money_amount.dart';
import '../../../../core/money/money_formatter.dart';
import '../../../categories/presentation/category_icons.dart';
import '../../domain/financial_transaction.dart';
import 'history_dates.dart';

const _masked = '••••';

/// لون ونغمة وأيقونة الحركة حسب النوع والتصنيف.
({Color color, IconData icon}) transactionVisual(
  BuildContext context,
  FinancialTransaction tx,
  LedgerReadModel model,
) {
  final f = context.finance;
  if (tx.type == TransactionType.transfer) {
    return (color: f.transfer, icon: Icons.swap_horiz_rounded);
  }
  final cat = model.categories[tx.categoryId];
  if (cat != null) {
    return (
      color: CategoryIcons.getColor(cat.colorToken, Theme.of(context)),
      icon: CategoryIcons.getIcon(cat.iconKey),
    );
  }
  return tx.type == TransactionType.income
      ? (color: f.income, icon: Icons.south_west_rounded)
      : (color: f.expense, icon: Icons.north_east_rounded);
}

/// لون نوع الحركة (مصروف/دخل/تحويل).
Color transactionTypeColor(BuildContext context, TransactionType type) {
  final f = context.finance;
  return switch (type) {
    TransactionType.expense => f.expense,
    TransactionType.income => f.income,
    TransactionType.transfer => f.transfer,
  };
}

/// شريط الملخص: دخل ↙ · مصروف ↗ · الصافي للفلتر الحالي.
class HistorySummaryStrip extends StatelessWidget {
  const HistorySummaryStrip({
    super.key,
    required this.caption,
    required this.incomeQirsh,
    required this.expenseQirsh,
    required this.masked,
    this.onToggleMask,
    this.era = CurrencyEra.newEra,
  });

  final String caption;
  final int incomeQirsh;
  final int expenseQirsh;
  final bool masked;
  final VoidCallback? onToggleMask;
  final CurrencyEra era;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final net = incomeQirsh - expenseQirsh;
    final netColor = net > 0
        ? f.income
        : net < 0
        ? f.expense
        : theme.colorScheme.onSurface;

    Widget divider() => Container(
      width: 1,
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
      color: theme.colorScheme.outlineVariant,
    );

    return AppCard(
      key: ValueKey(
        era == CurrencyEra.usd ? 'history-usd-summary' : 'history-summary',
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.eyebrow.copyWith(color: f.textMuted),
                ),
              ),
              if (onToggleMask != null)
                IconButton(
                  onPressed: onToggleMask,
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  color: f.textMuted,
                  tooltip: masked ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                  icon: Icon(
                    masked
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  label: 'دخل',
                  icon: Icons.south_west_rounded,
                  color: f.income,
                  value: masked
                      ? _masked
                      : _fmt(MoneyAmount.fromQirsh(incomeQirsh)),
                ),
              ),
              divider(),
              Expanded(
                child: _SummaryStat(
                  label: 'مصروف',
                  icon: Icons.north_east_rounded,
                  color: f.expense,
                  value: masked
                      ? _masked
                      : _fmt(MoneyAmount.fromQirsh(expenseQirsh)),
                ),
              ),
              divider(),
              Expanded(
                child: _SummaryStat(
                  label: 'الصافي',
                  icon: Icons.account_balance_wallet_rounded,
                  color: netColor,
                  value: masked
                      ? _masked
                      : _fmt(MoneyAmount.fromQirsh(net), showSign: true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmt(MoneyAmount amount, {bool showSign = false}) =>
      MoneyFormatter.format(
        amount: amount,
        era: era,
        showSign: showSign,
        abbreviateCurrency: true,
      );
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIconTile(icon: icon, color: color, size: 24, circle: true),
            const SizedBox(width: AppSpacing.s6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.finance.textMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            textDirection: TextDirection.rtl,
            maxLines: 1,
            style: AppTypography.moneyStat.copyWith(fontSize: 16, color: color),
          ),
        ),
      ],
    );
  }
}

/// ترويسة اليوم: «اليوم» / «مبارح» / «الثلاثاء 2 كانون الأول» + صافي اليوم.
class HistoryDayHeader extends StatelessWidget {
  const HistoryDayHeader({
    super.key,
    required this.day,
    required this.count,
    required this.nets,
    required this.masked,
    this.onTap,
  });

  final DateTime day;
  final int count;
  final Map<String, int> nets;
  final bool masked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final isToday = HistoryDates.sameDay(day, DateTime.now());

    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.s12,
        bottom: AppSpacing.s8,
      ),
      child: Material(
        color: theme.scaffoldBackgroundColor,
        borderRadius: AppRadius.br12,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.br12,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s4,
              vertical: AppSpacing.s4,
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: isToday
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    borderRadius: AppRadius.brPill,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Flexible(
                  child: Text(
                    HistoryDates.dayLabel(day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isToday ? theme.colorScheme.primary : null,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                AppStatusBadge(label: '$count', dense: true),
                const Spacer(),
                if (nets.isNotEmpty) ...[
                  Text(
                    'الصافي ',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: f.textFaint,
                    ),
                  ),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (masked)
                          const Text(_masked)
                        else
                          for (final entry in nets.entries)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                MoneyFormatter.format(
                                  amount: MoneyAmount.fromQirsh(entry.value),
                                  era: CurrencyEra.forCurrency(entry.key),
                                  showSign: true,
                                  abbreviateCurrency: true,
                                ),
                                style: AppTypography.moneyStat.copyWith(
                                  fontSize: 13,
                                  color: entry.value > 0
                                      ? f.income
                                      : entry.value < 0
                                      ? f.expense
                                      : f.textMuted,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
                if (onTap != null)
                  Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: f.textFaint,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// صف حركة في السجل: أيقونة التصنيف، العنوان، التفاصيل، المبلغ الملوّن.
class HistoryTransactionTile extends StatelessWidget {
  const HistoryTransactionTile({
    super.key,
    required this.tx,
    required this.model,
    this.onTap,
  });

  final FinancialTransaction tx;
  final LedgerReadModel model;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final visual = transactionVisual(context, tx, model);
    final category = model.categories[tx.categoryId];
    final account = model.accounts[tx.accountId]?.name ?? 'حساب غير معروف';
    final isTransfer = tx.type == TransactionType.transfer;
    final note = tx.note?.trim() ?? '';
    final title = note.isNotEmpty
        ? note
        : category?.name ??
              (isTransfer ? 'تحويل بين حساباتي' : tx.type.displayName);
    final accountPath = isTransfer
        ? '$account ← ${model.accounts[tx.toAccountId]?.name ?? 'حساب غير معروف'}'
        : account;
    final subtitle = [
      if (note.isNotEmpty && category != null) category.name,
      accountPath,
      HistoryDates.time(tx.occurredAtUtc.toLocal()),
    ].join(' · ');
    final amountStyle = theme.textTheme.titleSmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final Widget amount = switch (tx.type) {
      TransactionType.expense => AmountText(
        amount: -tx.amount,
        era: tx.displayCurrency,
        colorType: AmountColorType.expense,
        abbreviateCurrency: true,
        style: amountStyle,
      ),
      TransactionType.income => AmountText(
        amount: tx.amount,
        era: tx.displayCurrency,
        colorType: AmountColorType.income,
        showSign: true,
        abbreviateCurrency: true,
        style: amountStyle,
      ),
      TransactionType.transfer => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.swap_horiz_rounded, size: 16, color: f.transfer),
          const SizedBox(width: 2),
          Flexible(
            child: AmountText(
              amount: tx.amount,
              era: tx.displayCurrency,
              abbreviateCurrency: true,
              style: amountStyle?.copyWith(color: f.transfer),
            ),
          ),
        ],
      ),
    };

    return AppCard(
      onTap: onTap,
      borderRadius: AppRadius.br16,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AppIconTile(icon: visual.icon, color: visual.color, size: 44),
              if (tx.source == TransactionSource.voice)
                PositionedDirectional(
                  bottom: -3,
                  end: -3,
                  child: Container(
                    key: ValueKey('voice-badge-${tx.id}'),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: f.goldSoft,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.mic_rounded,
                      size: 11,
                      color: f.gold,
                      semanticLabel: 'مسجلة بالصوت',
                    ),
                  ),
                ),
            ],
          ),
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
                const SizedBox(height: 2),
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
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.38,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: amount,
            ),
          ),
        ],
      ),
    );
  }
}

/// خلفية السحب: أيقونة وتسمية بلون ناعم.
class HistorySwipeBackground extends StatelessWidget {
  const HistorySwipeBackground({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.alignment,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;
  final AlignmentDirectional alignment;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.br16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
