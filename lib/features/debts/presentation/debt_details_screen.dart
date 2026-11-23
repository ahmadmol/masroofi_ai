import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../data/debts_repository.dart';
import '../domain/financial_debt.dart';
import 'debt_editor_sheet.dart';
import 'debt_payment_sheet.dart';

/// شاشة تفاصيل الدين وسجل دفعات السداد
class DebtDetailsScreen extends ConsumerWidget {
  const DebtDetailsScreen({super.key, required this.debtId});

  final String debtId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    const era = CurrencyEra.newEra;
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;

    final debt = ledgerModel?.debts[debtId];

    if (debt == null || debt.isDeleted) {
      return Scaffold(
        appBar: AppBar(title: const Text('تفاصيل الدين')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 48, color: Colors.grey),
              const SizedBox(height: AppSpacing.s16),
              const Text('هذا الدين غير موجود أو تم إلغاؤه'),
              const SizedBox(height: AppSpacing.s16),
              AppButton.outlined(
                label: 'العودة',
                onPressed: () => context.pop(),
              ),
            ],
          ),
        ),
      );
    }

    final isLend = debt.type == DebtType.lend;
    final remainingQirsh = debt.remainingAmountNewSypQirsh;
    final settledQirsh = debt.settledAmountNewSypQirsh;
    final totalQirsh = debt.amountNewSypQirsh;
    final linkedAccount = debt.accountId != null
        ? ledgerModel?.accounts[debt.accountId!]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(debt.contactName),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'تعديل بيانات الدين',
            onPressed: () => DebtEditorSheet.show(context, initialDebt: debt),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
            tooltip: 'إلغاء الدين',
            onPressed: () => _confirmVoidDebt(context, ref, debt),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: AppButton.filled(
            label: isLend ? 'تسجيل دفعة مستلمة' : 'تسجيل دفعة مسددة',
            icon: const Icon(Icons.payments_outlined),
            onPressed: debt.isFullySettled
                ? () {}
                : () => DebtPaymentSheet.show(context, debt),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.s16),
        children: [
          // بطاقة الحالة ونوع الدين
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // شارة النوع
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isLend
                            ? const Color(0xFF10B981).withValues(alpha: 0.12)
                            : const Color(0xFFEF4444).withValues(alpha: 0.12),
                        borderRadius: AppRadius.br8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLend
                                ? Icons.arrow_upward_rounded
                                : Icons.arrow_downward_rounded,
                            size: 16,
                            color: isLend
                                ? const Color(0xFF10B981)
                                : const Color(0xFFEF4444),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isLend ? 'مستحق لي (سلفة)' : 'مستحق عليّ (دين)',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isLend
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFEF4444),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // شارة حالة السداد
                    _buildStatusBadge(theme, debt),
                  ],
                ),
                const SizedBox(height: AppSpacing.s16),

                // المبالغ المالية
                Text('المبلغ المتبقي', style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(
                  MoneyFormatter.format(
                    amount: MoneyAmount.fromQirsh(remainingQirsh),
                    era: era,
                    showSign: false,
                  ),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: isLend
                        ? const Color(0xFF10B981)
                        : const Color(0xFFEF4444),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),

                // شريط التقدم
                ClipRRect(
                  borderRadius: AppRadius.br8,
                  child: LinearProgressIndicator(
                    value: debt.settlementPercentage,
                    minHeight: 8,
                    backgroundColor: theme.dividerColor.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation(
                      debt.isFullySettled
                          ? const Color(0xFF10B981)
                          : theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),

                // تفصيل المسدد والأصلي
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'المسدد: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(settledQirsh), era: era, showSign: false)} (${(debt.settlementPercentage * 100).toStringAsFixed(0)}%)',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      'الإجمالي: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(totalQirsh), era: era, showSign: false)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),

          // تفاصيل إضافية (تاريخ النشوء، الاستحقاق، الحساب، الملاحظات)
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Column(
              children: [
                _buildInfoRow(
                  theme,
                  label: 'تاريخ النشوء',
                  value: DateFormat(
                    'yyyy/MM/dd',
                  ).format(debt.occurredAtUtc.toLocal()),
                  icon: Icons.calendar_today_outlined,
                ),
                if (debt.dueDateUtc != null) ...[
                  const Divider(height: AppSpacing.s20),
                  _buildInfoRow(
                    theme,
                    label: 'تاريخ الاستحقاق',
                    value: DateFormat(
                      'yyyy/MM/dd',
                    ).format(debt.dueDateUtc!.toLocal()),
                    icon: Icons.event_available_outlined,
                    isWarning: debt.isOverdue,
                  ),
                ],
                if (linkedAccount != null) ...[
                  const Divider(height: AppSpacing.s20),
                  _buildInfoRow(
                    theme,
                    label: 'الحساب المرتبط',
                    value: linkedAccount.name,
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                ],
                if (debt.note != null && debt.note!.isNotEmpty) ...[
                  const Divider(height: AppSpacing.s20),
                  _buildInfoRow(
                    theme,
                    label: 'ملاحظات',
                    value: debt.note!,
                    icon: Icons.notes_outlined,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s20),

          // سجل الدفعات المسددة
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'سجل دفعات السداد (${debt.payments.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!debt.isFullySettled)
                TextButton.icon(
                  onPressed: () => DebtPaymentSheet.show(context, debt),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('إضافة دفعة'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),

          if (debt.payments.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.s24),
              alignment: Alignment.center,
              child: Text(
                'لم يتم تسجيل أي دفعات سداد لهذا الدين بعد',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
            )
          else
            ...debt.payments.reversed.map((payment) {
              final payAccount = payment.accountId != null
                  ? ledgerModel?.accounts[payment.accountId!]
                  : null;

              return AppCard(
                margin: const EdgeInsets.only(bottom: AppSpacing.s8),
                padding: const EdgeInsets.all(AppSpacing.s12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.s8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Color(0xFF10B981),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            MoneyFormatter.format(
                              amount: MoneyAmount.fromQirsh(
                                payment.amountNewSypQirsh,
                              ),
                              era: era,
                              showSign: false,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat(
                              'yyyy/MM/dd – HH:mm',
                            ).format(payment.paidAtUtc.toLocal()),
                            style: theme.textTheme.bodySmall,
                          ),
                          if (payment.note != null && payment.note!.isNotEmpty)
                            Text(
                              payment.note!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (payAccount != null)
                      Chip(
                        label: Text(
                          payAccount.name,
                          style: theme.textTheme.bodySmall,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(ThemeData theme, FinancialDebt debt) {
    String text;
    Color color;

    if (debt.isFullySettled) {
      text = 'مسدد بالكامل';
      color = const Color(0xFF10B981);
    } else if (debt.isOverdue) {
      text = 'متأخر عن الاستحقاق';
      color = const Color(0xFFEF4444);
    } else if (debt.status == DebtStatus.partiallySettled) {
      text = 'مسدد جزئياً';
      color = const Color(0xFFF59E0B);
    } else {
      text = 'مفتوح';
      color = theme.colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.br8,
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildInfoRow(
    ThemeData theme, {
    required String label,
    required String value,
    required IconData icon,
    bool isWarning = false,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: isWarning
              ? const Color(0xFFEF4444)
              : theme.textTheme.bodySmall?.color,
        ),
        const SizedBox(width: AppSpacing.s8),
        Text(label, style: theme.textTheme.bodyMedium),
        const Spacer(),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: isWarning ? const Color(0xFFEF4444) : null,
          ),
        ),
      ],
    );
  }

  void _confirmVoidDebt(
    BuildContext context,
    WidgetRef ref,
    FinancialDebt debt,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الدين'),
        content: Text(
          'هل أنت متأكد من إلغاء الدين المسجل مع ${debt.contactName}؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(debtsRepositoryProvider).voidDebt(debt.id);
              if (context.mounted) {
                context.pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم إلغاء الدين بنجاح')),
                );
              }
            },
            child: const Text('إلغاء الدين'),
          ),
        ],
      ),
    );
  }
}
