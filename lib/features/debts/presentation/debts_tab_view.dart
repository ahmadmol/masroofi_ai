import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../domain/financial_debt.dart';
import 'debt_editor_sheet.dart';

enum DebtFilter {
  all('الكل'),
  receivables('لي عند الناس'),
  payables('عليّ للناس'),
  settled('المسددة');

  const DebtFilter(this.label);
  final String label;
}

/// عرض تبويب الديون والسلف
class DebtsTabView extends ConsumerStatefulWidget {
  const DebtsTabView({super.key});

  @override
  ConsumerState<DebtsTabView> createState() => _DebtsTabViewState();
}

class _DebtsTabViewState extends ConsumerState<DebtsTabView> {
  DebtFilter _filter = DebtFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const era = CurrencyEra.newEra;
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;

    final activeDebts = ledgerModel?.activeDebts ?? [];
    final totalReceivablesQirsh =
        ledgerModel?.getTotalReceivablesRemainingQirsh() ?? 0;
    final totalPayablesQirsh =
        ledgerModel?.getTotalPayablesRemainingQirsh() ?? 0;
    final netDebtsQirsh = totalReceivablesQirsh - totalPayablesQirsh;

    // تصفية القائمة
    final filteredDebts = activeDebts.where((d) {
      switch (_filter) {
        case DebtFilter.all:
          return !d.isFullySettled;
        case DebtFilter.receivables:
          return d.type == DebtType.lend && !d.isFullySettled;
        case DebtFilter.payables:
          return d.type == DebtType.borrow && !d.isFullySettled;
        case DebtFilter.settled:
          return d.isFullySettled;
      }
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ledgerReadModelProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.s16),
        children: [
          // بطاقة ملخص الذمم والديون
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ملخص الذمم والديون',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                Row(
                  children: [
                    // أموال لي عند الآخرين (Receivables)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.s12),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: 0.08),
                          borderRadius: AppRadius.br12,
                          border: Border.all(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 16,
                                  color: Color(0xFF10B981),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'لي عند الناس',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: const Color(0xFF10B981),
                                          fontWeight: FontWeight.bold,
                                        ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                MoneyFormatter.format(
                                  amount: MoneyAmount.fromQirsh(
                                    totalReceivablesQirsh,
                                  ),
                                  era: era,
                                  showSign: false,
                                ),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF10B981),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s12),

                    // أموال عليّ للآخرين (Payables)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.s12),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFEF4444,
                          ).withValues(alpha: 0.08),
                          borderRadius: AppRadius.br12,
                          border: Border.all(
                            color: const Color(
                              0xFFEF4444,
                            ).withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 16,
                                  color: Color(0xFFEF4444),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'عليّ للناس',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: const Color(0xFFEF4444),
                                          fontWeight: FontWeight.bold,
                                        ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                MoneyFormatter.format(
                                  amount: MoneyAmount.fromQirsh(
                                    totalPayablesQirsh,
                                  ),
                                  era: era,
                                  showSign: false,
                                ),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFFEF4444),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s12),

                // صافي أثر الذمم
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: AppRadius.br8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'صافي الذمم المستحقة:',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        MoneyFormatter.format(
                          amount: MoneyAmount.fromQirsh(netDebtsQirsh.abs()),
                          era: era,
                          showSign: false,
                        ),
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: netDebtsQirsh >= 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),

          // شريط التصفية وأزرار الإضافة
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: DebtFilter.values.map((f) {
                      final isSelected = _filter == f;
                      return Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.s8),
                        child: FilterChip(
                          label: Text(f.label),
                          selected: isSelected,
                          onSelected: (_) {
                            setState(() {
                              _filter = f;
                            });
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              IconButton.filledTonal(
                onPressed: () => DebtEditorSheet.show(context),
                icon: const Icon(Icons.add_rounded),
                tooltip: 'تسجيل دين أو سلفة',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),

          // قائمة الديون
          if (filteredDebts.isEmpty)
            AppEmptyState(
              iconData: Icons.handshake_outlined,
              title: _filter == DebtFilter.settled
                  ? 'لا توجد ديون مسددة حالياً'
                  : 'لا توجد ديون مسجلة',
              description:
                  'سجّل الأموال التي سلفتها للآخرين أو استلفتها بدقة تامة',
            )
          else
            ...filteredDebts.map((debt) {
              return _buildDebtCard(context, theme, debt, era);
            }),
        ],
      ),
    );
  }

  Widget _buildDebtCard(
    BuildContext context,
    ThemeData theme,
    FinancialDebt debt,
    CurrencyEra era,
  ) {
    final isLend = debt.type == DebtType.lend;
    final remainingQirsh = debt.remainingAmountNewSypQirsh;

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      padding: const EdgeInsets.all(AppSpacing.s16),
      onTap: () => context.push('/debts/${debt.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // أيقونة النوع
              Container(
                padding: const EdgeInsets.all(AppSpacing.s10),
                decoration: BoxDecoration(
                  color: isLend
                      ? const Color(0xFF10B981).withValues(alpha: 0.12)
                      : const Color(0xFFEF4444).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isLend
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  color: isLend
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444),
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),

              // اسم الطرف ونوع الدين
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.contactName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isLend ? 'سلفة لي عنده' : 'دين له عندي',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isLend
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                  ],
                ),
              ),

              // المبلغ المتبقي
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AmountText(
                      amount: MoneyAmount.fromQirsh(remainingQirsh),
                      era: era,
                      abbreviateCurrency: true,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: isLend
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                    if (debt.isOverdue)
                      Text(
                        'متأخر',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFEF4444),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),

          // شريط التقدم الصغير
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: debt.settlementPercentage,
              minHeight: 4,
              backgroundColor: theme.dividerColor.withValues(alpha: 0.3),
              valueColor: AlwaysStoppedAnimation(
                debt.isFullySettled
                    ? const Color(0xFF10B981)
                    : theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),

          Wrap(
            spacing: AppSpacing.s12,
            runSpacing: AppSpacing.s6,
            children: [
              Text(
                'مسدد ${(debt.settlementPercentage * 100).toStringAsFixed(0)}%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
              Text(
                'الإجمالي: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(debt.amountNewSypQirsh), era: era, showSign: false)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
