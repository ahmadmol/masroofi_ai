import 'package:flutter/material.dart';

import '../../money/currency_era.dart';
import '../../money/money_amount.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import 'amount_text.dart';

class AppBalanceCard extends StatelessWidget {
  const AppBalanceCard({
    super.key,
    required this.preferredCurrencyEra,
    this.totalKnownBalanceQirsh,
    this.hasUnknownBalanceAccounts = false,
    this.onSettingsTap,
    this.onAddAccountTap,
    this.isMasked = false,
    this.monthIncomeQirsh,
    this.monthExpenseQirsh,
    this.comparableNetChangeQirsh,
  });

  final CurrencyEra preferredCurrencyEra;
  final int? totalKnownBalanceQirsh;
  final bool hasUnknownBalanceAccounts;
  final bool isMasked;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onAddAccountTap;
  final int? monthIncomeQirsh;
  final int? monthExpenseQirsh;
  final int? comparableNetChangeQirsh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final balance = totalKnownBalanceQirsh;
    final income = monthIncomeQirsh;
    final expense = monthExpenseQirsh;
    final trend = comparableNetChangeQirsh;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: dark
              ? const [Color(0xFF173837), Color(0xFF162C25)]
              : const [Color(0xFFE4F5F3), Color(0xFFEAF7ED)],
        ),
        borderRadius: AppRadius.br24,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.s8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  balance == null ? 'صافي الأموال' : 'إجمالي أرصدة الحسابات',
                  style: theme.textTheme.titleSmall,
                ),
                TextButton(
                  onPressed: onSettingsTap,
                  child: Text(preferredCurrencyEra.fullName),
                ),
              ],
            ),
            if (balance == null)
              Text('غير محدد بدقة', style: theme.textTheme.headlineSmall)
            else
              _amount(balance, theme.textTheme.headlineMedium),
            if (balance == null || hasUnknownBalanceAccounts) ...[
              Text(
                'بعض الأرصدة الافتتاحية غير محددة.',
                style: theme.textTheme.bodySmall,
              ),
              if (onAddAccountTap != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: onAddAccountTap,
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('مراجعة أرصدة الحسابات'),
                  ),
                ),
            ],
            if (income != null && expense != null) ...[
              const Divider(height: AppSpacing.s24),
              Text('هذا الشهر', style: theme.textTheme.labelLarge),
              _flowRow(theme, 'الدخل', income, Icons.south_west_rounded),
              _flowRow(theme, 'المصروف', expense, Icons.north_east_rounded),
              _flowRow(
                theme,
                'صافي الحركة',
                income - expense,
                Icons.balance_rounded,
                showSign: true,
              ),
              if (!isMasked && trend != null) ...[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  'تغيّر صافي الأيام المكتملة مقابل الأيام المماثلة من الشهر الماضي',
                  style: theme.textTheme.bodySmall,
                ),
                _amount(trend, theme.textTheme.labelLarge, showSign: true),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _flowRow(
    ThemeData theme,
    String label,
    int qirsh,
    IconData icon, {
    bool showSign = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.s8),
          Expanded(child: Text(label)),
          const SizedBox(width: AppSpacing.s8),
          Flexible(
            child: _amount(
              qirsh,
              theme.textTheme.titleSmall,
              showSign: showSign,
            ),
          ),
        ],
      ),
    );
  }

  Widget _amount(int qirsh, TextStyle? style, {bool showSign = false}) =>
      isMasked
      ? Text('••••••', style: style, semanticsLabel: 'المبلغ مخفي')
      : AmountText(
          amount: MoneyAmount.fromQirsh(qirsh),
          era: preferredCurrencyEra,
          style: style,
          showSign: showSign,
          abbreviateCurrency: true,
        );
}
