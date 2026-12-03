import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../data/debts_repository.dart';
import '../domain/financial_debt.dart';
import 'debt_editor_sheet.dart';
import 'debt_payment_sheet.dart';
import 'debt_tags.dart';

/// شاشة تفاصيل الدين وسجل دفعات السداد
class DebtDetailsScreen extends ConsumerWidget {
  const DebtDetailsScreen({super.key, required this.debtId});

  final String debtId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    const era = CurrencyEra.newEra;
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;

    final debt = ledgerModel?.debts[debtId];

    if (debt == null || debt.isDeleted) {
      return Scaffold(
        appBar: AppBar(title: const Text('تفاصيل الدين')),
        body: AppEmptyState(
          iconData: Icons.info_outline_rounded,
          title: 'هذا الدين غير موجود أو تم إلغاؤه',
          description: 'ارجع لقائمة الديون وتأكد من السجل.',
          actionLabel: 'العودة',
          onActionPressed: () => context.pop(),
        ),
      );
    }

    final isLend = debt.type == DebtType.lend;
    final isWork = DebtTags.isWorkAdvance(debt);
    final tone = isLend ? f.income : f.expense;
    final linkedAccount = debt.accountId != null
        ? ledgerModel?.accounts[debt.accountId!]
        : null;
    final userNote = DebtTags.userNote(debt.note);
    final dateFormat = DateFormat('yyyy/MM/dd');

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
            icon: Icon(Icons.delete_outline_rounded, color: f.expense),
            tooltip: 'إلغاء الدين',
            onPressed: () => _confirmVoidDebt(context, ref, debt),
          ),
        ],
      ),
      bottomNavigationBar: debt.isFullySettled
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: AppButton.filled(
                  isFullWidth: true,
                  label: isLend ? 'تسجيل دفعة مستلمة' : 'تسجيل دفعة مسددة',
                  icon: Icon(
                    Icons.payments_outlined,
                    color: theme.colorScheme.onPrimary,
                  ),
                  onPressed: () => DebtPaymentSheet.show(context, debt),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s16,
          AppSpacing.s16,
          AppSpacing.s32,
        ),
        children: [
          FadeSlideIn(
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      debtKindIcon(context, debt),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            AppStatusBadge(
                              label: isWork
                                  ? 'سلفة من الشغل'
                                  : isLend
                                  ? 'مستحق لي'
                                  : 'مستحق عليّ',
                              tone: isWork
                                  ? BadgeTone.warning
                                  : isLend
                                  ? BadgeTone.income
                                  : BadgeTone.expense,
                            ),
                            _statusBadge(debt),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  Text(
                    'المبلغ المتبقي',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: f.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: AmountText(
                      amount: MoneyAmount.fromQirsh(
                        debt.remainingAmountNewSypQirsh,
                      ),
                      era: era,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: tone,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  AppProgressBar(
                    value: debt.settlementPercentage,
                    color: debt.isFullySettled ? f.income : tone,
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Row(
                    children: [
                      Expanded(
                        child: _miniAmount(
                          context,
                          'المسدد (${(debt.settlementPercentage * 100).round()}%)',
                          debt.settledAmountNewSypQirsh,
                        ),
                      ),
                      Expanded(
                        child: _miniAmount(
                          context,
                          'الإجمالي',
                          debt.amountNewSypQirsh,
                          end: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          FadeSlideIn(
            index: 1,
            child: AppCard(
              child: Column(
                children: [
                  _infoRow(
                    context,
                    label: 'تاريخ الدين',
                    value: dateFormat.format(debt.occurredAtUtc.toLocal()),
                    icon: Icons.calendar_today_outlined,
                  ),
                  if (debt.dueDateUtc != null) ...[
                    const Divider(height: AppSpacing.s20),
                    _infoRow(
                      context,
                      label: 'موعد السداد',
                      value: dateFormat.format(debt.dueDateUtc!.toLocal()),
                      icon: Icons.event_available_outlined,
                      isWarning: debt.isOverdue,
                    ),
                  ],
                  if (linkedAccount != null) ...[
                    const Divider(height: AppSpacing.s20),
                    _infoRow(
                      context,
                      label: 'الحساب المرتبط',
                      value: linkedAccount.name,
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                  ],
                  if (userNote != null) ...[
                    const Divider(height: AppSpacing.s20),
                    _infoRow(
                      context,
                      label: 'ملاحظات',
                      value: userNote,
                      icon: Icons.notes_outlined,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          AppSectionHeader(
            title: 'سجل الدفعات',
            subtitle: '${debt.payments.length} دفعة',
            icon: Icons.receipt_long_rounded,
            actionLabel: debt.isFullySettled ? null : 'إضافة دفعة',
            onAction: () => DebtPaymentSheet.show(context, debt),
          ),
          if (debt.payments.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s24),
              child: Text(
                'لسا ما في دفعات مسجلة لهالدين',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: f.textMuted,
                ),
              ),
            )
          else
            for (final (i, payment) in debt.payments.reversed.indexed)
              FadeSlideIn(
                index: i + 2,
                child: AppCard(
                  margin: const EdgeInsets.only(bottom: AppSpacing.s8),
                  padding: const EdgeInsets.all(AppSpacing.s12),
                  child: Row(
                    children: [
                      AppIconTile(
                        icon: Icons.check_circle_outline_rounded,
                        color: f.income,
                        size: 38,
                        circle: true,
                      ),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AmountText(
                              amount: MoneyAmount.fromQirsh(
                                payment.amountNewSypQirsh,
                              ),
                              era: era,
                              style: theme.textTheme.titleSmall,
                            ),
                            Text(
                              DateFormat(
                                'yyyy/MM/dd – HH:mm',
                              ).format(payment.paidAtUtc.toLocal()),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: f.textMuted,
                              ),
                            ),
                            if (payment.note != null &&
                                payment.note!.isNotEmpty)
                              Text(
                                payment.note!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (payment.accountId != null &&
                          ledgerModel?.accounts[payment.accountId!] != null)
                        AppStatusBadge(
                          label: ledgerModel!.accounts[payment.accountId!]!.name,
                          icon: Icons.account_balance_wallet_outlined,
                          dense: true,
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _miniAmount(
    BuildContext context,
    String label,
    int qirsh, {
    bool end = false,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: context.finance.textMuted,
          ),
        ),
        AmountText(
          amount: MoneyAmount.fromQirsh(qirsh),
          abbreviateCurrency: true,
          style: theme.textTheme.titleSmall,
        ),
      ],
    );
  }

  Widget _statusBadge(FinancialDebt debt) {
    if (debt.isFullySettled) {
      return const AppStatusBadge(
        label: 'مسدد بالكامل',
        tone: BadgeTone.income,
        icon: Icons.task_alt_rounded,
      );
    }
    if (debt.isOverdue) {
      return const AppStatusBadge(
        label: 'متأخر عن موعده',
        tone: BadgeTone.expense,
        icon: Icons.error_outline_rounded,
      );
    }
    if (debt.status == DebtStatus.partiallySettled) {
      return const AppStatusBadge(label: 'مسدد جزئياً', tone: BadgeTone.warning);
    }
    return const AppStatusBadge(label: 'مفتوح', tone: BadgeTone.brand);
  }

  Widget _infoRow(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    bool isWarning = false,
  }) {
    final theme = Theme.of(context);
    final f = context.finance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: isWarning ? f.expense : f.textMuted),
        const SizedBox(width: AppSpacing.s8),
        Text(label, style: theme.textTheme.bodyMedium),
        const SizedBox(width: AppSpacing.s12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: isWarning ? f.expense : null,
            ),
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
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الدين'),
        content: Text(
          'متأكد بدك تلغي الدين المسجل مع ${debt.contactName}؟ رح يختفي من الأرصدة والتقارير.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تراجع'),
          ),
          AppButton.danger(
            height: 44,
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                await ref.read(debtsRepositoryProvider).voidDebt(debt.id);
                if (context.mounted) {
                  context.pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم إلغاء الدين بنجاح')),
                  );
                }
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      FailureMessages.forUser(
                        error,
                        fallback: 'تعذّر إلغاء الدين. حاول مجدداً.',
                      ),
                    ),
                  ),
                );
              }
            },
            label: 'إلغاء الدين',
          ),
        ],
      ),
    );
  }
}
