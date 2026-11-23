import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_formatter.dart';
import '../../budgets/presentation/budgets_and_obligations_tab_view.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../debts/presentation/debts_tab_view.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/event_sourced_accounts_repository.dart';
import '../domain/financial_account.dart';
import 'account_editor_sheet.dart';

/// شاشة «أموالي والحسابات والديون والميزانيات» في Script 04
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('أموالي والحسابات'),
          actions: [
            IconButton(
              onPressed: () => AccountEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded),
              tooltip: 'إضافة حساب جديد',
            ),
            IconButton(
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات',
            ),
            const SizedBox(width: AppSpacing.s8),
          ],
          bottom: const TabBar(
            isScrollable: false,
            tabs: [
              Tab(text: 'الحسابات'),
              Tab(text: 'الديون والسلف'),
              Tab(text: 'الميزانيات'),
            ],
          ),
        ),
        body: settingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(settingsControllerProvider),
          ),
          data: (settings) {
            return ledgerAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => AppErrorState.readFailure(
                error: err,
                onRetry: () => ref.invalidate(ledgerReadModelProvider),
              ),
              data: (model) {
                return TabBarView(
                  children: [
                    // التبويب الأول: الحسابات والمحافظ وصافي الثروة
                    _CashAccountsTab(settings: settings, model: model),

                    // التبويب الثاني: الديون والسلف
                    const DebtsTabView(),

                    // التبويب الثالث: الميزانيات والالتزامات المتكررة
                    const BudgetsAndObligationsTabView(),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CashAccountsTab extends ConsumerWidget {
  final AppSettings settings;
  final LedgerReadModel model;

  const _CashAccountsTab({required this.settings, required this.model});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    const era = CurrencyEra.newEra;
    final activeAccounts = model.activeAccounts;
    final archivedAccounts = model.accounts.values
        .where((account) => account.archived)
        .toList();
    final totalKnownCashQirsh = model.getTotalKnownBalanceQirsh();
    final totalReceivablesQirsh = model.getTotalReceivablesRemainingQirsh();
    final totalPayablesQirsh = model.getTotalPayablesRemainingQirsh();
    final totalNetWealthQirsh = model.getTotalNetWealthQirsh();
    final hasUnknownCash = activeAccounts.any(
      (a) => a.openingBalanceQirsh == null,
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.s16),
      children: [
        // بطاقة ملخص صافي الثروة الشاملة (النقد + الديون لي - الديون عليّ)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.s20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'إجمالي صافي الثروة',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  totalNetWealthQirsh != null
                      ? MoneyFormatter.format(
                          amount: MoneyAmount.fromQirsh(totalNetWealthQirsh),
                          era: era,
                          showSign: false,
                        )
                      : 'غير محدد بالكامل',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color:
                        totalNetWealthQirsh != null && totalNetWealthQirsh < 0
                        ? const Color(0xFFEF4444)
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasUnknownCash
                    ? 'توجد حسابات دون رصيد افتتاحي محدد'
                    : 'صافي النقد المتاح + المبالغ المستحقة لك - الديون المترتبة عليك',
                style: theme.textTheme.bodySmall,
              ),
              const Divider(height: 24),
              // تفاصيل المكونات
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'النقد المتاح',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            totalKnownCashQirsh != null
                                ? MoneyFormatter.format(
                                    amount: MoneyAmount.fromQirsh(
                                      totalKnownCashQirsh,
                                    ),
                                    era: era,
                                    showSign: false,
                                  )
                                : 'غير محدد',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'أموال لي (+)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(height: 2),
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
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ديون عليّ (-)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFEF4444),
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            MoneyFormatter.format(
                              amount: MoneyAmount.fromQirsh(totalPayablesQirsh),
                              era: era,
                              showSign: false,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s16),

        // قائمة الحسابات النقدية والمحافظ
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'الحسابات النقدية والمحافظ',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            TextButton.icon(
              onPressed: () => AccountEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('إضافة حساب'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),

        if (activeAccounts.isEmpty)
          AppEmptyState(
            iconData: Icons.account_balance_wallet_outlined,
            title: 'لا توجد حسابات بعد',
            description: 'أضف حسابك النقدي أو محفظتك لتتبع أموالك بدقة',
            actionLabel: 'إضافة حساب نقدي',
            onActionPressed: () => AccountEditorSheet.show(context),
          )
        else
          ...activeAccounts.map((account) {
            final balanceQirsh = model.getAccountBalanceQirsh(account.id);
            final movementQirsh = model.getAccountNetMovementQirsh(account.id);

            final String subtitle;
            if (balanceQirsh == null) {
              subtitle =
                  'صافي الحركة: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(movementQirsh), era: era, showSign: true)}';
            } else {
              subtitle = account.openingBalanceQirsh != null
                  ? 'بدأ بـ: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(account.openingBalanceQirsh!), era: era)}'
                  : 'بدون رصيد افتتاحي';
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
              child: AppCard(
                onTap: () =>
                    AccountEditorSheet.show(context, initialAccount: account),
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.s10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: AppRadius.br12,
                      ),
                      child: Icon(
                        account.type == AccountType.wallet
                            ? Icons.account_balance_wallet_rounded
                            : Icons.attach_money_rounded,
                        color: theme.colorScheme.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  account.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (account.isPrimary) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: AppRadius.br8,
                                  ),
                                  child: Text(
                                    'افتراضي',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(subtitle, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 100),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (balanceQirsh == null)
                            const Text('غير محدد')
                          else
                            AmountText(
                              amount: MoneyAmount.fromQirsh(balanceQirsh),
                              era: era,
                              abbreviateCurrency: true,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: balanceQirsh < 0
                                    ? theme.colorScheme.error
                                    : null,
                              ),
                            ),
                          const SizedBox(height: 4),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        if (archivedAccounts.isNotEmpty)
          Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              title: const Text('الحسابات المؤرشفة'),
              children: [
                for (final account in archivedAccounts)
                  ListTile(
                    title: Text(account.name),
                    trailing: TextButton(
                      onPressed: () async {
                        try {
                          await ref
                              .read(accountsRepositoryProvider)
                              .restoreAccount(account.id);
                        } catch (error) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                FailureMessages.forUser(
                                  error,
                                  fallback:
                                      'تعذّرت استعادة الحساب. حدّث القائمة وحاول مجدداً.',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('استعادة'),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.s20),

        // إدارة التصنيفات
        Text(
          'التصنيفات والقوالب',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.s8),
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  Icons.category_rounded,
                  color: theme.colorScheme.primary,
                ),
                title: const Text('إدارة التصنيفات'),
                subtitle: Text(
                  '${model.categories.length} تصنيف للمصاريف والدخل',
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
