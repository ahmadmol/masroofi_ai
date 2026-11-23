import '../../../core/money/currency_era.dart';
import '../../voice_capture/presentation/voice_capture_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_balance_card.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_loading_state.dart';
import '../../../core/design_system/components/finance_metric_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../app/router/route_names.dart';
import '../../categories/presentation/category_icons.dart';
import '../../settings/presentation/notifications_sheet.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/day_details_screen.dart';
import '../../transactions/presentation/transaction_details_screen.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';

/// الشاشة الرئيسية ولوحة التحكم الحية في المرحلة الثانية (Script 02)
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.s8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: AppRadius.br12,
              ),
              child: Icon(
                Icons.wallet_rounded,
                color: theme.colorScheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'مصروفي',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _getFormattedTodayArabic(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final unreadCount = ref.watch(unreadNotificationCountProvider);
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    onPressed: () => NotificationsSheet.show(context),
                    icon: const Icon(Icons.notifications_outlined),
                    tooltip: 'مركز الإشعارات والتنبيهات',
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.error,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          unreadCount > 9 ? '+9' : '$unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            height: 1,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            onPressed: () => context.push(RouteNames.settings),
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'الإعدادات',
          ),
          const SizedBox(width: AppSpacing.s8),
        ],
      ),
      body: settingsAsync.when(
        loading: () => const AppLoadingState(),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(settingsControllerProvider),
        ),
        data: (settings) {
          const era = CurrencyEra.newEra;

          return ledgerAsync.when(
            loading: () => const AppLoadingState(),
            error: (err, _) => AppErrorState.readFailure(
              error: err,
              onRetry: () => ref.invalidate(ledgerReadModelProvider),
            ),
            data: (model) {
              final nowLocal = DateTime.now();

              // حساب حدود اليوم المحلي
              final startTodayLocal = DateTime(
                nowLocal.year,
                nowLocal.month,
                nowLocal.day,
              );
              final endTodayLocal = startTodayLocal.add(
                const Duration(days: 1),
              );
              final startTodayUtc = startTodayLocal.toUtc();
              final endTodayUtc = endTodayLocal.toUtc();

              // حساب حدود الشهر المحلي
              final startMonthLocal = DateTime(
                nowLocal.year,
                nowLocal.month,
                1,
              );
              final endMonthLocal = DateTime(
                nowLocal.year,
                nowLocal.month + 1,
                1,
              );
              final startMonthUtc = startMonthLocal.toUtc();
              final endMonthUtc = endMonthLocal.toUtc();

              // المؤشرات الحسابية الدقيقة
              final expensesTodayQirsh = model.getExpensesInWindowQirsh(
                startTodayUtc,
                endTodayUtc,
              );
              final incomeTodayQirsh = model.getIncomeInWindowQirsh(
                startTodayUtc,
                endTodayUtc,
              );
              final month = model.summarizeCashFlow(startMonthUtc, endMonthUtc);
              final elapsedDays = nowLocal.day - 1;
              final previousMonth = DateTime(nowLocal.year, nowLocal.month - 1);
              final previousDays = DateTime(
                nowLocal.year,
                nowLocal.month,
                0,
              ).day;
              int? trend;
              if (!settings.maskAmountsOnDashboard &&
                  elapsedDays > 0 &&
                  elapsedDays <= previousDays) {
                final current = model.summarizeCashFlow(
                  startMonthUtc,
                  startTodayUtc,
                );
                final prior = model.summarizeCashFlow(
                  previousMonth.toUtc(),
                  DateTime(
                    previousMonth.year,
                    previousMonth.month,
                    nowLocal.day,
                  ).toUtc(),
                );
                if (current.movementCount > 0 && prior.movementCount > 0) {
                  trend =
                      (current.incomeQirsh - current.expenseQirsh) -
                      (prior.incomeQirsh - prior.expenseQirsh);
                }
              }

              final totalKnownQirsh = model.getTotalKnownBalanceQirsh();
              final recentTxs = model.activeTransactions.take(5).toList();
              final isMasked = settings.maskAmountsOnDashboard;

              return ListView(
                padding: const EdgeInsets.all(AppSpacing.s16),
                children: [
                  // بطاقة الرصيد الرئيسية المشتقة حياً من دفتر الحسابات
                  AppBalanceCard(
                    preferredCurrencyEra: era,
                    totalKnownBalanceQirsh: totalKnownQirsh,
                    isMasked: isMasked,
                    monthIncomeQirsh: month.incomeQirsh,
                    monthExpenseQirsh: month.expenseQirsh,
                    comparableNetChangeQirsh: trend,
                    onSettingsTap: () => context.push(RouteNames.settings),
                    onAddAccountTap: () => context.go(RouteNames.accounts),
                  ),
                  const SizedBox(height: AppSpacing.s16),

                  // أزرار الإضافة السريعة الثلاثة (مصروف | دخل | تحويل)
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickActionButton(
                          label: 'إضافة مصروف',
                          icon: Icons.remove_circle_outline_rounded,
                          color: const Color(0xFFEF4444),
                          onTap: () => TransactionEditorScreen.show(
                            context,
                            initialType: TransactionType.expense,
                          ),
                          theme: theme,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildQuickActionButton(
                          label: 'إضافة دخل',
                          icon: Icons.add_circle_outline_rounded,
                          color: theme.colorScheme.primary,
                          onTap: () => TransactionEditorScreen.show(
                            context,
                            initialType: TransactionType.income,
                          ),
                          theme: theme,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildQuickActionButton(
                          label: 'تحويل',
                          icon: Icons.swap_horiz_rounded,
                          color: const Color(0xFF3B82F6),
                          onTap: () => TransactionEditorScreen.show(
                            context,
                            initialType: TransactionType.transfer,
                          ),
                          theme: theme,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  OutlinedButton.icon(
                    onPressed: () =>
                        showVoiceCaptureSheet(context, startWithText: true),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: const Text('إضافة بجملة'),
                  ),
                  const SizedBox(height: AppSpacing.s16),

                  // المقاييس الأربعة الحقيقية
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              DayDetailsScreen.show(context, DateTime.now()),
                          child: FinanceMetricCard(
                            title: 'مصروف اليوم',
                            iconData: Icons.shopping_bag_outlined,
                            valueText: isMasked
                                ? '••••••'
                                : (expensesTodayQirsh > 0
                                      ? MoneyFormatter.format(
                                          amount: MoneyAmount.fromQirsh(
                                            expensesTodayQirsh,
                                          ),
                                          era: era,
                                        )
                                      : '0'),
                            subtitle: 'اضغط لعرض يومياتك',
                            iconColor: const Color(0xFFEF4444),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              DayDetailsScreen.show(context, DateTime.now()),
                          child: FinanceMetricCard(
                            title: 'دخل اليوم',
                            iconData: Icons.arrow_downward_rounded,
                            valueText: isMasked
                                ? '••••••'
                                : (incomeTodayQirsh > 0
                                      ? MoneyFormatter.format(
                                          amount: MoneyAmount.fromQirsh(
                                            incomeTodayQirsh,
                                          ),
                                          era: era,
                                        )
                                      : '0'),
                            subtitle: 'حركات الدخل اليوم',
                            iconColor: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s20),

                  // عنوان آخر الحركات
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'آخر المعاملات',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (recentTxs.isNotEmpty)
                        TextButton(
                          onPressed: () => context.go(RouteNames.transactions),
                          child: const Text('عرض الكل'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s8),

                  if (recentTxs.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.s20),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 40,
                            color: theme.textTheme.bodySmall?.color,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'لا توجد حركات مسجلة بعد',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'سجل مصروفك اليومي أو دخلك بسهولة عبر أزرار الإضافة السريعة أعلاه.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    )
                  else
                    ...recentTxs.map((tx) {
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
                                              : 'حركة مالية'),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${acc?.name ?? ''} ${tx.note != null && tx.note!.isNotEmpty ? '• ${tx.note}' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s8),
                              Flexible(
                                child: Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: isMasked
                                      ? const Text(
                                          '••••••',
                                          semanticsLabel: 'المبلغ مخفي',
                                        )
                                      : AmountText(
                                          amount: isExpense
                                              ? -tx.amount
                                              : tx.amount,
                                          era: era,
                                          showSign: isIncome,
                                          abbreviateCurrency: true,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(color: color),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: AppSpacing.s16),

                  // بطاقة توجيه نحو التسجيل الصوتي
                  AppCard(
                    onTap: () => context.push(RouteNames.voiceCapture),
                    padding: const EdgeInsets.all(AppSpacing.s16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.s10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: AppRadius.br12,
                          ),
                          child: Icon(
                            Icons.mic_none_rounded,
                            color: theme.colorScheme.primary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الإدخال الصوتي باللهجة السورية',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'تكلّم بلهجتك وراجع الحركة قبل حفظها.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                      ],
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildQuickActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.br16,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: AppRadius.br16,
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getFormattedTodayArabic() {
    try {
      final now = DateTime.now();
      return DateFormat('EEEE، d MMMM', 'ar_SY').format(now);
    } catch (_) {
      return 'اليوم';
    }
  }
}
