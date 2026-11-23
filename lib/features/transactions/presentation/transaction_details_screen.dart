import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_formatter.dart';
import '../../categories/presentation/category_icons.dart';
import '../data/event_sourced_transactions_repository.dart';
import '../domain/financial_transaction.dart';
import 'transaction_editor_screen.dart';

/// شاشة تفاصيل الحركة المالية مع إمكانية التعديل والحذف المنطقي والتراجع
class TransactionDetailsScreen extends ConsumerWidget {
  const TransactionDetailsScreen({super.key, required this.transactionId});

  final String transactionId;

  static void show(BuildContext context, String transactionId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TransactionDetailsScreen(transactionId: transactionId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    const era = CurrencyEra.newEra;

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.r28),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ledgerAsync.when(
          loading: () => const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(ledgerReadModelProvider),
          ),
          data: (model) {
            final tx = model.transactions[transactionId];
            if (tx == null || tx.isDeleted) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.s24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 48,
                      color: Colors.orange,
                    ),
                    const SizedBox(height: 12),
                    const Text('هذه الحركة غير موجودة أو تم حذفها'),
                    const SizedBox(height: 16),
                    AppButton.outlined(
                      label: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              );
            }

            final account = model.accounts[tx.accountId];
            final toAccount = tx.toAccountId != null
                ? model.accounts[tx.toAccountId]
                : null;
            final category = tx.categoryId != null
                ? model.categories[tx.categoryId]
                : null;

            final isExpense = tx.type == TransactionType.expense;
            final isIncome = tx.type == TransactionType.income;
            final isTransfer = tx.type == TransactionType.transfer;

            final typeColor = isExpense
                ? const Color(0xFFEF4444)
                : (isIncome
                      ? theme.colorScheme.primary
                      : const Color(0xFF3B82F6));

            final sign = isExpense ? '-' : (isIncome ? '+' : '⇄');

            final formattedDate = DateFormat(
              'EEEE، d MMMM yyyy - hh:mm a',
              'ar_SY',
            ).format(tx.occurredAtUtc.toLocal());

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // شريط العنوان
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'تفاصيل الحركة',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s16),

                  // بطاقة المبلغ والنوع البارزة
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.s20),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.1),
                      borderRadius: AppRadius.br24,
                      border: Border.all(
                        color: typeColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: typeColor.withValues(alpha: 0.2),
                            borderRadius: AppRadius.br8,
                          ),
                          child: Text(
                            tx.type.displayName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: typeColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s12),
                        Text(
                          '$sign ${MoneyFormatter.format(amount: tx.amount, era: era)}',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: typeColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // القيمة المعادلة بالعصر الآخر
                        Text(
                          'المعادل: ${MoneyFormatter.format(amount: tx.amount, era: CurrencyEra.oldEra)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s20),

                  // تفاصيل الحساب والتصنيف والتاريخ
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.s16),
                    child: Column(
                      children: [
                        _buildDetailRow(
                          title: isTransfer ? 'من حساب' : 'الحساب',
                          value: account?.name ?? 'حساب غير معروف',
                          icon: Icons.account_balance_wallet_outlined,
                          theme: theme,
                        ),
                        if (isTransfer) ...[
                          const Divider(height: AppSpacing.s20),
                          _buildDetailRow(
                            title: 'إلى حساب',
                            value: toAccount?.name ?? 'حساب غير معروف',
                            icon: Icons.subdirectory_arrow_right_rounded,
                            theme: theme,
                          ),
                        ],
                        if (category != null) ...[
                          const Divider(height: AppSpacing.s20),
                          _buildDetailRow(
                            title: 'التصنيف',
                            value: category.name,
                            icon: CategoryIcons.getIcon(category.iconKey),
                            theme: theme,
                          ),
                        ],
                        const Divider(height: AppSpacing.s20),
                        _buildDetailRow(
                          title: 'تاريخ الحركة',
                          value: formattedDate,
                          icon: Icons.calendar_today_rounded,
                          theme: theme,
                        ),
                        if (tx.note != null && tx.note!.isNotEmpty) ...[
                          const Divider(height: AppSpacing.s20),
                          _buildDetailRow(
                            title: 'ملاحظة',
                            value: tx.note!,
                            icon: Icons.notes_rounded,
                            theme: theme,
                          ),
                        ],
                        const Divider(height: AppSpacing.s20),
                        _buildDetailRow(
                          title: 'المصدر والإصدار',
                          value:
                              '${tx.source.displayName} (إصدار ${tx.revision})',
                          icon: Icons.info_outline,
                          theme: theme,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s24),

                  // أزرار التعديل والحذف
                  Row(
                    children: [
                      Expanded(
                        child: AppButton.outlined(
                          label: 'تعديل الحركة',
                          onPressed: () {
                            Navigator.of(context).pop();
                            TransactionEditorScreen.show(
                              context,
                              initialTransaction: tx,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: AppButton.danger(
                          label: 'حذف الحركة',
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('تأكيد الحذف'),
                                content: const Text(
                                  'هل أنت متأكد من حذف هذه الحركة؟ سيتم تعديل الأرصدة تلقائياً ويمكنك التراجع فوراً.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text('إلغاء'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: const Text(
                                      'نعم، احذف',
                                      style: TextStyle(color: Colors.red),
                                    ),
                                  ),
                                ],
                              ),
                            );

                            if (confirm == true) {
                              await ref
                                  .read(transactionsRepositoryProvider)
                                  .voidTransaction(tx.id);
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: const Text('تم حذف الحركة'),
                                    action: SnackBarAction(
                                      label: 'تراجع (Undo)',
                                      onPressed: () async {
                                        await ref
                                            .read(
                                              transactionsRepositoryProvider,
                                            )
                                            .restoreTransaction(tx.id);
                                      },
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required String title,
    required String value,
    required IconData icon,
    required ThemeData theme,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.s12),
        Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.textTheme.bodySmall?.color,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
