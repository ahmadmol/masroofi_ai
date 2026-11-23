import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../categories/presentation/category_icons.dart';
import '../domain/financial_transaction.dart';
import 'transaction_details_screen.dart';
import 'transaction_editor_screen.dart';

/// شاشة تفاصيل يوم محدد (Day Details)
class DayDetailsScreen extends ConsumerWidget {
  const DayDetailsScreen({super.key, required this.date});

  final DateTime date;

  static void show(BuildContext context, DateTime date) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (ctx) => DayDetailsScreen(date: date)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    const era = CurrencyEra.newEra;

    final dateFormatted = DateFormat('EEEE، d MMMM yyyy', 'ar_SY').format(date);

    return Scaffold(
      appBar: AppBar(title: Text(dateFormatted)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            TransactionEditorScreen.show(context, initialDate: date),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة حركة لهذا اليوم'),
      ),
      body: ledgerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) {
          final txs = model.getTransactionsForLocalDate(date);

          // حساب ملخص اليوم
          var dayExpense = 0;
          var dayIncome = 0;
          for (final tx in txs) {
            if (tx.type == TransactionType.expense) {
              dayExpense += tx.amountNewSypQirsh;
            } else if (tx.type == TransactionType.income) {
              dayIncome += tx.amountNewSypQirsh;
            }
          }
          final dayNet = dayIncome - dayExpense;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            children: [
              // بطاقة ملخص اليوم
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildSummaryItem(
                      title: 'المصروف',
                      amountQirsh: dayExpense,
                      color: const Color(0xFFEF4444),
                      era: era,
                      theme: theme,
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    _buildSummaryItem(
                      title: 'الدخل',
                      amountQirsh: dayIncome,
                      color: theme.colorScheme.primary,
                      era: era,
                      theme: theme,
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    _buildSummaryItem(
                      title: 'الصافي',
                      amountQirsh: dayNet,
                      color: dayNet >= 0
                          ? theme.colorScheme.primary
                          : const Color(0xFFEF4444),
                      era: era,
                      theme: theme,
                      showSign: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              Text(
                'حركات اليوم (${txs.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),

              if (txs.isEmpty)
                const AppEmptyState(
                  iconData: Icons.receipt_long_outlined,
                  title: 'لا توجد حركات مسجلة في هذا التاريخ',
                  description:
                      'يمكنك إضافة مصروف أو دخل أو تحويل بالضغط على زر الإضافة أدناه.',
                )
              else
                ...txs.map((tx) {
                  final cat = tx.categoryId != null
                      ? model.categories[tx.categoryId]
                      : null;
                  final acc = model.accounts[tx.accountId];
                  final isExpense = tx.type == TransactionType.expense;
                  final isIncome = tx.type == TransactionType.income;
                  final color = isExpense
                      ? const Color(0xFFEF4444)
                      : (isIncome
                            ? theme.colorScheme.primary
                            : const Color(0xFF3B82F6));
                  final sign = isExpense ? '-' : (isIncome ? '+' : '⇄');

                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: AppCard(
                      onTap: () =>
                          TransactionDetailsScreen.show(context, tx.id),
                      padding: const EdgeInsets.all(AppSpacing.s12),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.s8),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: AppRadius.br12,
                            ),
                            child: Icon(
                              cat != null
                                  ? CategoryIcons.getIcon(cat.iconKey)
                                  : (tx.type == TransactionType.transfer
                                        ? Icons.swap_horiz_rounded
                                        : Icons.attach_money),
                              color: color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cat?.name ??
                                      (tx.type == TransactionType.transfer
                                          ? 'تحويل داخلي'
                                          : 'بدون تصنيف'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${acc?.name ?? ''} ${tx.note != null ? '• ${tx.note}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$sign ${MoneyFormatter.format(amount: tx.amount, era: era)}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 80),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummaryItem({
    required String title,
    required int amountQirsh,
    required Color color,
    required CurrencyEra era,
    required ThemeData theme,
    bool showSign = false,
  }) {
    final amount = MoneyAmount.fromQirsh(amountQirsh);
    return Column(
      children: [
        Text(
          title,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.textTheme.bodySmall?.color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          MoneyFormatter.format(amount: amount, era: era, showSign: showSign),
          style: theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
