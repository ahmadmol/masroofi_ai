import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/amount_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../categories/domain/category.dart';
import '../../obligations/data/obligation_payments.dart';
import '../../obligations/data/obligations_repository.dart';
import '../../obligations/domain/obligation_schedule.dart';
import '../../obligations/domain/recurring_obligation.dart';
import '../../obligations/presentation/obligation_editor_sheet.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';
import 'budget_editor_sheet.dart';
import 'budget_copy_sheet.dart';
import '../domain/category_budget.dart';

/// عرض تبويب الميزانيات والالتزامات المتكررة
class BudgetsAndObligationsTabView extends ConsumerStatefulWidget {
  const BudgetsAndObligationsTabView({super.key, this.initialBudgetMonth});

  final DateTime? initialBudgetMonth;

  @override
  ConsumerState<BudgetsAndObligationsTabView> createState() =>
      _BudgetsAndObligationsTabViewState();
}

class _BudgetsAndObligationsTabViewState
    extends ConsumerState<BudgetsAndObligationsTabView> {
  late DateTime _budgetMonth = widget.initialBudgetMonth ?? DateTime.now();
  bool _openingPayment = false;

  void _changeMonth(int offset) {
    setState(() {
      _budgetMonth = DateTime(_budgetMonth.year, _budgetMonth.month + offset);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const era = CurrencyEra.newEra;
    final ledger = ref.watch(ledgerReadModelProvider);
    final ledgerModel = ledger.asData?.value;

    final now = DateTime.now();
    final previousMonth = DateTime(_budgetMonth.year, _budgetMonth.month - 1);
    final previousBudgets = <String, CategoryBudget>{};
    final categoryNames = <String, String>{};
    final activeBudgets = <CategoryBudget>[];
    final archivedTargetCategories = <String>{};

    if (ledgerModel != null) {
      for (final budget in ledgerModel.budgets.values) {
        if (budget.year == _budgetMonth.year &&
            budget.month == _budgetMonth.month) {
          if (budget.archived) {
            archivedTargetCategories.add(budget.categoryId);
          } else {
            activeBudgets.add(budget);
          }
        }
        if (!budget.archived &&
            budget.year == previousMonth.year &&
            budget.month == previousMonth.month) {
          final category = ledgerModel.categories[budget.categoryId];
          if (category != null &&
              category.kind == CategoryKind.expense &&
              !category.archived) {
            previousBudgets.putIfAbsent(category.id, () => budget);
            categoryNames[category.id] = category.name;
          }
        }
      }
      // A copied budget keeps its original idempotency key after archival.
      previousBudgets.removeWhere(
        (categoryId, _) => archivedTargetCategories.contains(categoryId),
      );
    }
    final activeObligations = ledgerModel?.activeObligations ?? [];
    void addBudget() => BudgetEditorSheet.show(context, month: _budgetMonth);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ledgerReadModelProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.s16),
        children: [
          // -------------------------------------------------------------
          // القسم الأول: الميزانيات الشهرية للتصنيفات
          // -------------------------------------------------------------
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'الميزانيات الشهرية للتصنيفات',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: ledgerModel == null ? null : addBudget,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('تحديد ميزانية'),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: () => _changeMonth(-1),
                tooltip: 'الشهر السابق',
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  DateFormat.yMMMM('ar_SY').format(_budgetMonth),
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                onPressed: () => _changeMonth(1),
                tooltip: 'الشهر التالي',
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
              TextButton(
                onPressed:
                    _budgetMonth.year == now.year &&
                        _budgetMonth.month == now.month
                    ? null
                    : () => setState(() => _budgetMonth = now),
                child: const Text('الحالي'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),

          if (ledger.hasError)
            Text(
              FailureMessages.forUser(
                ledger.error!,
                fallback: 'تعذّر قراءة الميزانيات والالتزامات.',
              ),
            )
          else if (ledgerModel == null)
            const Center(child: CircularProgressIndicator())
          else if (activeBudgets.isEmpty && previousBudgets.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: OutlinedButton(
                onPressed: () {
                  final month = _budgetMonth;
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    isDismissible: false,
                    enableDrag: false,
                    builder: (_) => BudgetCopySheet(
                      month: month,
                      source: previousBudgets.values.toList(),
                      categoryNames: categoryNames,
                    ),
                  );
                },
                child: Text(
                  'انسخ ميزانيات الشهر الماضي (${previousBudgets.length} تصنيف)',
                ),
              ),
            )
          else if (activeBudgets.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: AppEmptyState(
                iconData: Icons.pie_chart_outline_rounded,
                title: 'لم تحدد ميزانية لأي تصنيف بعد',
                description:
                    'حدد سقفاً شهرياً لمصاريفك لتلقي تنبيهات عند الاقتراب منه',
                actionLabel: 'تحديد ميزانية الآن',
                onActionPressed: addBudget,
              ),
            )
          else
            ...activeBudgets.map((budget) {
              final progress = ledgerModel.getBudgetProgress(
                budget.categoryId,
                _budgetMonth.year,
                _budgetMonth.month,
              );
              final category = ledgerModel.categories[budget.categoryId];
              final categoryName = category?.name ?? 'تصنيف';

              return _buildBudgetCard(
                theme,
                budget,
                progress,
                categoryName,
                era,
                () => BudgetEditorSheet.show(context, initialBudget: budget),
              );
            }),

          const SizedBox(height: AppSpacing.s24),

          // -------------------------------------------------------------
          // القسم الثاني: المصاريف والالتزامات المتكررة
          // -------------------------------------------------------------
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'المصاريف والالتزامات المتكررة',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: ledgerModel == null
                    ? null
                    : () => ObligationEditorSheet.show(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إضافة التزام'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'تتبع الفواتير والاشتراكات الدورية. لا تُخصم تلقائياً حتى تسجل دفعها صراحة.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.s12),

          if (ledgerModel != null && activeObligations.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: AppEmptyState(
                iconData: Icons.event_repeat_rounded,
                title: 'لا توجد التزامات متكررة مسجلة',
                description:
                    'أضف إيجار المنزل، الفواتير، أو الاشتراكات لتتبع مواعيدها',
                actionLabel: 'إضافة التزام الآن',
                onActionPressed: () => ObligationEditorSheet.show(context),
              ),
            )
          else
            ...activeObligations.map((oblg) {
              final category = oblg.categoryId != null
                  ? ledgerModel?.categories[oblg.categoryId!]
                  : null;

              return _buildObligationCard(
                context,
                theme,
                oblg,
                category?.name,
                era,
                now,
              );
            }),
        ],
      ),
    );
  }

  Widget _buildBudgetCard(
    ThemeData theme,
    CategoryBudget budget,
    BudgetProgress? progress,
    String categoryName,
    CurrencyEra era,
    VoidCallback onEdit,
  ) {
    final limitQirsh = budget.amountNewSypQirsh;
    final spentQirsh = progress?.spentAmountNewSypQirsh ?? 0;
    final remainingQirsh = limitQirsh - spentQirsh;
    final ratio = progress?.progressRatio ?? 0.0;
    final isExceeded = progress?.isExceeded ?? false;
    final isNear = progress?.isNearLimit ?? false;

    Color progressColor = theme.colorScheme.primary;
    if (isExceeded) {
      progressColor = const Color(0xFFEF4444);
    } else if (isNear) {
      progressColor = const Color(0xFFF59E0B);
    }

    return AppCard(
      onTap: onEdit,
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s6,
            children: [
              Text(
                categoryName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isExceeded)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                    borderRadius: AppRadius.br8,
                  ),
                  child: Text(
                    'تجاوز الميزانية',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFEF4444),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else if (isNear)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: AppRadius.br8,
                  ),
                  child: Text(
                    'اقتراب من الحد',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFF59E0B),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),

          // شريط التقدم
          ClipRRect(
            borderRadius: AppRadius.br8,
            child: LinearProgressIndicator(
              semanticsLabel: 'نسبة استخدام الميزانية',
              semanticsValue: '${(ratio * 100).toStringAsFixed(0)}%',
              value: ratio.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: theme.dividerColor.withValues(alpha: 0.3),
              valueColor: AlwaysStoppedAnimation(progressColor),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),

          Text('الاستخدام ${(ratio * 100).toStringAsFixed(0)}%'),
          _amountRow(theme, 'المصروف', spentQirsh, era),
          _amountRow(theme, 'السقف', limitQirsh, era),
          _amountRow(
            theme,
            isExceeded ? 'التجاوز' : 'المتبقي',
            remainingQirsh.abs(),
            era,
            color: isExceeded ? theme.colorScheme.error : null,
          ),
        ],
      ),
    );
  }

  Widget _amountRow(
    ThemeData theme,
    String label,
    int amount,
    CurrencyEra era, {
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: AppSpacing.s8),
          Flexible(
            child: AmountText(
              amount: MoneyAmount.fromQirsh(amount),
              era: era,
              abbreviateCurrency: true,
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildObligationCard(
    BuildContext context,
    ThemeData theme,
    RecurringObligation oblg,
    String? categoryName,
    CurrencyEra era,
    DateTime now,
  ) {
    final schedule = ObligationSchedule(oblg);
    final period = schedule.currentPeriod(now);
    final dueDate = schedule.dueDateFor(period);
    final status = schedule.status(now, oblg.lastPaidDateUtc);
    final paid = !schedule.needsReview && status == ObligationStatus.paid;
    final late = !schedule.needsReview && status == ObligationStatus.overdue;
    final dateFormat = DateFormat.yMMMd('ar_SY');
    final dateLabel = schedule.needsReview ? 'موعد تقديري' : 'الاستحقاق';
    final dueLabel =
        '${oblg.frequency.displayName} · $dateLabel ${dateFormat.format(dueDate)}';
    return AppCard(
      onTap: () => ObligationEditorSheet.show(context, obligation: oblg),
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.s10),
                decoration: BoxDecoration(
                  color: paid
                      ? const Color(0xFF10B981).withValues(alpha: 0.12)
                      : theme.colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  paid
                      ? Icons.check_circle_outline_rounded
                      : Icons.calendar_today_rounded,
                  color: paid
                      ? const Color(0xFF10B981)
                      : theme.colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      oblg.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$dueLabel${categoryName != null ? ' · $categoryName' : ''}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: AppSpacing.s8),
              Flexible(
                child: AmountText(
                  amount: MoneyAmount.fromQirsh(oblg.amountNewSypQirsh),
                  era: era,
                  abbreviateCurrency: true,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),

          if (schedule.needsReview)
            TextButton(
              onPressed: () =>
                  ObligationEditorSheet.show(context, obligation: oblg),
              child: const Text('راجع موعد هذا الالتزام'),
            )
          else
            Text(
              switch (status) {
                ObligationStatus.paid => 'معلّم كمدفوع لهذه الدورة',
                ObligationStatus.overdue => 'متأخر',
                ObligationStatus.due => 'يستحق اليوم',
                ObligationStatus.dueSoon => 'اقترب موعد الاستحقاق',
                ObligationStatus.upcoming => 'بانتظار الدفع',
              },
              style: theme.textTheme.labelLarge?.copyWith(
                color: late
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurface,
              ),
            ),
          Wrap(
            spacing: AppSpacing.s8,
            children: [
              if (!paid && !schedule.needsReview) ...[
                OutlinedButton.icon(
                  onPressed: () => _payObligation(oblg),
                  icon: const Icon(Icons.payment_rounded, size: 16),
                  label: const Text('سجّل الدفع'),
                ),
                PopupMenuButton<void>(
                  tooltip: 'خيارات الدفع',
                  itemBuilder: (_) => [
                    PopupMenuItem<void>(
                      onTap: () => _markPaidOutside(oblg, schedule),
                      child: const Text('تعليم كمدفوع دون تسجيل مصروف'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _payObligation(RecurringObligation obligation) async {
    if (_openingPayment) return;
    _openingPayment = true;
    try {
      final payments = ref.read(obligationPaymentsProvider);
      final pending = await payments.findPending(obligation.id);
      if (!mounted) return;
      if (pending == null) {
        await TransactionEditorScreen.show(
          context,
          paymentObligation: obligation,
          initialCategoryId: obligation.categoryId,
          initialAmount: MoneyAmount.fromQirsh(obligation.amountNewSypQirsh),
        );
        return;
      }
      if (pending.expense.isDeleted ||
          pending.expense.type != TransactionType.expense) {
        _showPaymentMessage(
          'راجع الحركة المحفوظة في السجل لإكمال تعليم الدفع.',
        );
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('إكمال تعليم الدفع'),
          content: const Text(
            'حُفظ مصروف سابق لهذا الالتزام. هل تريد إكمال تعليم الدفع؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('إكمال'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await payments.finish(pending);
      _showPaymentMessage('تم إكمال تعليم الدفع.');
    } catch (error) {
      _showPaymentMessage(
        FailureMessages.forUser(
          error,
          fallback: 'تعذّر فتح الدفع أو إكماله. حاول مجدداً.',
        ),
      );
    } finally {
      _openingPayment = false;
    }
  }

  Future<void> _markPaidOutside(
    RecurringObligation obligation,
    ObligationSchedule schedule,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعليم كمدفوع'),
        content: const Text(
          'استخدم هذا الخيار إذا دُفع الالتزام من خارج حساباتك في مصروفي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final paidAt = DateTime.now();
    try {
      if (await ref
              .read(obligationPaymentsProvider)
              .findPending(obligation.id) !=
          null) {
        _showPaymentMessage('أكمل تعليم المصروف المحفوظ من «سجّل الدفع».');
        return;
      }
      if (!mounted) return;
      await ref
          .read(obligationsRepositoryProvider)
          .markObligationPaid(
            obligationId: obligation.id,
            paidDateUtc: paidAt.toUtc(),
            idempotencyKey:
                'req:oblg_paid:${obligation.id}:${schedule.periodKey(paidAt)}',
          );
      _showPaymentMessage('تم تعليم الالتزام كمدفوع.');
    } catch (error) {
      _showPaymentMessage(
        FailureMessages.forUser(
          error,
          fallback: 'تعذّر تعليم الالتزام كمدفوع.',
        ),
      );
    }
  }

  void _showPaymentMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
